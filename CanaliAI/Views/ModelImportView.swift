import SwiftUI
import UniformTypeIdentifiers

/// Importa il modello addestrato che Claude manda in chat in piu' parti ("CanaliAI-modello-parteXdiN.canaliai",
/// sotto i 500 MB l'una). Ogni parte: "CANALIAI" + UInt64 LE lunghezza intestazione + JSON + byte dei file.
/// I file finiscono in File > CanaliAI > Models/<modello>; finche' non ci sono tutte le parti il modello non si usa.
struct ModelImportSection: View {
    @State private var picking = false
    @State private var working = false
    @State private var message: String?
    @State private var ok = false

    var body: some View {
        Section {
            Button { picking = true } label: {
                Label("Importa modello (file da Claude)", systemImage: "square.and.arrow.down.on.square")
            }
            .disabled(working)
            if working { ProgressView("Ricompongo il modello…") }
            if let m = message {
                Text(m).font(.caption).foregroundStyle(ok ? .green : .orange)
            }
        } header: {
            Text("Modello addestrato sul PC")
        } footer: {
            Text("Salva in File tutte le parti \"CanaliAI-modello-parte…\" che ti manda Claude, poi toccale tutte insieme qui. Puoi anche importarle una alla volta: il modello si attiva quando ci sono tutte. Dopo puoi cancellare le parti da File.")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.data, .item], allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            working = true; message = nil
            Task.detached(priority: .userInitiated) {
                let (good, text) = ModelImporter.importParts(urls)
                await MainActor.run { working = false; ok = good; message = text }
            }
        }
    }
}

enum ModelImporter {
    struct Header: Decodable {
        struct F: Decodable { let nome: String; let byte: UInt64 }
        let modello: String; let parte: Int; let parti: Int; let file: [F]
    }

    static func importParts(_ urls: [URL]) -> (Bool, String) {
        let fm = FileManager.default
        var lastModel = "", errors: [String] = []
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                lastModel = try importOne(url)
            } catch {
                errors.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        guard !lastModel.isEmpty else { return (false, errors.first ?? "nessuna parte valida") }
        // tutte le parti arrivate? (si possono importare anche in momenti diversi)
        let staging = MLXEngine.modelsDir.appendingPathComponent(".\(lastModel)-import", isDirectory: true)
        let have = ((try? fm.contentsOfDirectory(atPath: staging.path)) ?? []).filter { $0.hasPrefix(".parte-") }
        let total = (try? String(contentsOf: staging.appendingPathComponent(".parti"), encoding: .utf8)).flatMap { Int($0) } ?? 0
        if total > 0 && have.count >= total {
            let dest = MLXEngine.modelsDir.appendingPathComponent(lastModel, isDirectory: true)
            try? fm.removeItem(at: dest)
            for m in have { try? fm.removeItem(at: staging.appendingPathComponent(m)) }
            try? fm.removeItem(at: staging.appendingPathComponent(".parti"))
            do { try fm.moveItem(at: staging, to: dest) } catch { return (false, "non riesco a finire: \(error.localizedDescription)") }
            UserDefaults.standard.set("local:" + lastModel, forKey: "mlxModel")
            return (true, "Modello \(lastModel) pronto e scelto: lo usano chat e video." + (errors.isEmpty ? "" : " (\(errors.count) file scartati)"))
        }
        let missing = total > 0 ? (1...total).filter { !have.contains(".parte-\($0)") }.map(String.init).joined(separator: ", ") : "?"
        return (false, "Ricevute \(have.count) parti su \(total). Mancano: \(missing)." + (errors.isEmpty ? "" : " Errori: " + errors.joined(separator: "; ")))
    }

    enum ImportError: LocalizedError {
        case notPart, bad(String)
        var errorDescription: String? {
            switch self {
            case .notPart: return "non e' una parte del modello CanaliAI"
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
