import SwiftUI
import UniformTypeIdentifiers
import UIKit

/// Importa a mano, senza Mac, quello che si riceve come file:
///  - parti ".canaliai": "CANALIAI" + UInt64 LE lunghezza intestazione + JSON + byte dei file. Possono contenere un modello
///    intero (va in Documents/Models/<nome>) o un adattatore (va in Documents/Adattatori/<nome>);
///  - i file di un adattatore sciolti: adapter_config.json + adapters.safetensors (e canaliai.json, se c'e').
/// Finche' non ci sono tutte le parti non si usa niente.
struct ModelImportSection: View {
    @State private var picking = false
    @State private var working = false
    @State private var message: String?
    @State private var ok = false

    var body: some View {
        Section {
            Button { picking = true } label: {
                Label("Importa modello", systemImage: "square.and.arrow.down.on.square")
            }
            .disabled(working)
            Button { scan(manual: true) } label: {
                Label("Cerca nella cartella dell'app", systemImage: "magnifyingglass")
            }
            .disabled(working)
            if working { ProgressView("Importo…") }
            if let m = message {
                Text(m).font(.caption).foregroundStyle(ok ? .green : .orange)
            }
        } header: {
            Text("Importa da file")
        } footer: {
            Text("Serve solo se non usi il cavo. Scegli i file \".canaliai\" ricevuti (anche uno alla volta), oppure insieme adapter_config.json e adapters.safetensors di un adattatore. Se il selettore non li prende (succede con LiveContainer), spostali con l'app File in \(ModelImporter.docsHint) e tocca Cerca.")
        }
        .sheet(isPresented: $picking) {
            PartPicker { urls in
                picking = false
                if !urls.isEmpty { run { ModelImporter.importa(urls) } }
            }
                .ignoresSafeArea()
        }
        .onAppear { scan(manual: false) }
    }

    private func run(_ job: @escaping @Sendable () -> (Bool, String)) {
        working = true; message = nil
        Task.detached(priority: .userInitiated) {
            let (good, text) = job()
            await MainActor.run { working = false; ok = good; message = text; USBLink.shared.cambiato() }
        }
    }

    private func scan(manual: Bool) {
        let found = ModelImporter.partsInDocuments()
        if found.isEmpty {
            if manual { ok = false; message = "Nessun file da importare in \(ModelImporter.docsHint). Spostalo li' con l'app File e riprova." }
            return
        }
        run { ModelImporter.importParts(found, deleteAfter: true) }
    }
}

/// Selettore di iOS in modalita' "copia": iOS copia i file nella cartella temporanea dell'app, piu' affidabile
/// dentro LiveContainer del selettore di SwiftUI (che apre i file sul posto).
struct PartPicker: UIViewControllerRepresentable {
    var tipi: [UTType] = [.item, .data, .content]
    let done: ([URL]) -> Void
    func makeCoordinator() -> Coord { Coord(done: done) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let p = UIDocumentPickerViewController(forOpeningContentTypes: tipi, asCopy: true)
        p.allowsMultipleSelection = true
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIDocumentPickerViewController, context: Context) {}
    final class Coord: NSObject, UIDocumentPickerDelegate {
        let done: ([URL]) -> Void
        init(done: @escaping ([URL]) -> Void) { self.done = done }
        func documentPicker(_ c: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { done(urls) }
        func documentPickerWasCancelled(_ c: UIDocumentPickerViewController) { done([]) }
    }
}

enum ModelImporter {
    struct Header: Decodable {
        struct F: Decodable { let nome: String; let byte: UInt64 }
        let modello: String; let parte: Int; let parti: Int; let file: [F]
    }

    static var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    /// Dove l'utente trova la cartella nell'app File (diversa se l'app gira dentro LiveContainer).
    static var docsHint: String {
        let p = docs.path
        if p.contains("LiveContainer") || Bundle.main.bundlePath.contains("LiveContainer") {
            return "File > Sul mio iPhone > LiveContainer > Data > Application > (cartella di CanaliAI) > Documents"
        }
        return "File > Sul mio iPhone > CanaliAI"
    }

    /// Parti .canaliai nella cartella dell'app (anche Inbox, dove finiscono i file aperti con "Apri in…").
    static func partsInDocuments() -> [URL] {
        let fm = FileManager.default
        var out: [URL] = []
        for dir in [docs, docs.appendingPathComponent("Inbox"), docs.appendingPathComponent("Models"),
                    fm.temporaryDirectory] {
            for n in (try? fm.contentsOfDirectory(atPath: dir.path)) ?? [] where n.lowercased().hasSuffix(".canaliai") {
                out.append(dir.appendingPathComponent(n))
            }
        }
        return out
    }

    /// File scelti a mano: parti .canaliai oppure i file sciolti di un adattatore.
    static func importa(_ urls: [URL]) -> (Bool, String) {
        let nomi = Dictionary(urls.map { ($0.lastPathComponent, $0) }, uniquingKeysWith: { a, _ in a })
        if nomi[AdapterStore.pesiFile] != nil || nomi[AdapterStore.configFile] != nil { return importaAdattatore(nomi) }
        if nomi["adapter_model.safetensors"] != nil {
            return (false, "Questo e' un adattatore nel formato del Mac, non ancora convertito: servono adapter_config.json e adapters.safetensors.")
        }
        return importParts(urls)
    }

    private static func importaAdattatore(_ nomi: [String: URL]) -> (Bool, String) {
        let fm = FileManager.default
        let prep = AdapterStore.dir.appendingPathComponent(".importo", isDirectory: true)
        defer { try? fm.removeItem(at: prep) }
        do {
            try? fm.removeItem(at: prep)
            try fm.createDirectory(at: prep, withIntermediateDirectories: true)
            for n in [AdapterStore.configFile, AdapterStore.pesiFile, "canaliai.json", "canaliai-versione.txt"] {
                guard let u = nomi[n] else { continue }
                let scoped = u.startAccessingSecurityScopedResource()
                defer { if scoped { u.stopAccessingSecurityScopedResource() } }
                try fm.copyItem(at: u, to: prep.appendingPathComponent(n))
            }
            return pronto(try AdapterStore.importa(cartella: prep, nome: "importato-" + AdapterStore.timbro(Date())))
        } catch { return (false, "Adattatore non importato: \(error.localizedDescription).") }
    }

    private static func pronto(_ a: Adapter) -> (Bool, String) {
        let usato = AdapterStore.daUsare()?.chiave == a.chiave
        if usato { UserDefaults.standard.set(a.chiave, forKey: USBLink.chiaveAnnuncio) }   // gia' detto qui
        return (true, usato ? "Adattatore importato: lo uso dalla prossima risposta."
                : "Adattatore importato, ma ne hai gia' uno piu' recente e resta quello in uso.")
    }

    static func importParts(_ urls: [URL], deleteAfter: Bool = false) -> (Bool, String) {
        let fm = FileManager.default
        var lastModel = "", errors: [String] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                lastModel = try importOne(url)
                // copie temporanee del selettore e parti nella cartella dell'app: non servono piu'
                if deleteAfter || url.path.hasPrefix(FileManager.default.temporaryDirectory.path) || url.path.contains("/Inbox/") {
                    try? FileManager.default.removeItem(at: url)
                }
            } catch {
                errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        guard !lastModel.isEmpty else { return (false, errors.first ?? "Nessun file valido") }
        // tutte le parti arrivate? (si possono importare anche in momenti diversi)
        let staging = MLXEngine.modelsDir.appendingPathComponent(".\(lastModel)-import", isDirectory: true)
        let have = ((try? fm.contentsOfDirectory(atPath: staging.path)) ?? []).filter { $0.hasPrefix(".parte-") }
        let total = (try? String(contentsOf: staging.appendingPathComponent(".parti"), encoding: .utf8)).flatMap { Int($0) } ?? 0
        if total > 0 && have.count >= total {
            for m in have { try? fm.removeItem(at: staging.appendingPathComponent(m)) }
            try? fm.removeItem(at: staging.appendingPathComponent(".parti"))
            let scarti = errors.isEmpty ? "" : " (\(errors.count) file scartati)"
            if fm.fileExists(atPath: staging.appendingPathComponent(AdapterStore.pesiFile).path) {
                do {
                    let (ok, testo) = pronto(try AdapterStore.importa(cartella: staging, nome: lastModel))
                    return (ok, testo + scarti)
                } catch { return (false, "Adattatore non importato: \(error.localizedDescription).") }
            }
            let dest = MLXEngine.localDir(lastModel)
            try? fm.removeItem(at: dest)
            do { try fm.moveItem(at: staging, to: dest) } catch { return (false, "Non riesco a finire: \(error.localizedDescription)") }
            return (true, "Modello \(lastModel) pronto\(scarti). " + (BaseModel.pronto
                ? "In automatico resta in uso il modello base col suo addestramento: per usare questo sceglilo in Modelli importati."
                : "Lo uso da subito."))
        }
        let missing = total > 0 ? (1...total).filter { !have.contains(".parte-\($0)") }.map(String.init).joined(separator: ", ") : "?"
        return (false, "Ricevute \(have.count) parti su \(total). Mancano: \(missing)." + (errors.isEmpty ? "" : " Errori: " + errors.joined(separator: "; ")))
    }

    enum ImportError: LocalizedError {
        case notPart, bad(String)
        var errorDescription: String? {
            switch self {
            case .notPart: return "non e' un file di CanaliAI"
            case .bad(let s): return s
            }
        }
    }

    /// Scrive i file di una parte nella cartella temporanea del modello. Restituisce il nome del modello.
    static func importOne(_ url: URL) throws -> String {
        let fm = FileManager.default
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        guard let magic = try h.read(upToCount: 8), magic == Data("CANALIAI".utf8) else { throw ImportError.notPart }
        guard let lenData = try h.read(upToCount: 8), lenData.count == 8 else { throw ImportError.notPart }
        let len = lenData.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }.littleEndian
        guard len > 0, len < 1_000_000, let hd = try h.read(upToCount: Int(len)), hd.count == Int(len) else { throw ImportError.notPart }
        let head = try JSONDecoder().decode(Header.self, from: hd)
        // nomi semplici soltanto: niente cartelle o ".."
        func safe(_ s: String) -> Bool { !s.isEmpty && !s.contains("/") && !s.contains("\\") && !s.hasPrefix(".") }
        guard safe(head.modello), head.file.allSatisfy({ safe($0.nome) }) else { throw ImportError.bad("nomi non validi") }
        let staging = MLXEngine.modelsDir.appendingPathComponent(".\(head.modello)-import", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        for f in head.file {
            let dst = staging.appendingPathComponent(f.nome)
            try? fm.removeItem(at: dst)
            fm.createFile(atPath: dst.path, contents: nil)
            let out = try FileHandle(forWritingTo: dst)
            defer { try? out.close() }
            var left = f.byte
            while left > 0 {
                try autoreleasepool {
                    let n = Int(min(left, 8 << 20))
                    guard let chunk = try h.read(upToCount: n), chunk.count == n else { throw ImportError.bad("parte incompleta (scaricala di nuovo)") }
                    try out.write(contentsOf: chunk)
                    left -= UInt64(n)
                }
            }
        }
        try String(head.parti).write(to: staging.appendingPathComponent(".parti"), atomically: true, encoding: .utf8)
        try Data().write(to: staging.appendingPathComponent(".parte-\(head.parte)"))
        return head.modello
    }
}
