import Foundation
import SwiftUI

/// Una versione nuova della nostra AI: la cerca sul progetto GitHub, la scarica se lo dici tu, la prova, e solo se scrive davvero prende il
/// posto di quella di prima. Se qualcosa va storto resta quella di prima. In rete va solo la richiesta del file: niente dati tuoi.
@MainActor
final class AggiornaAI: ObservableObject {
    static let shared = AggiornaAI()
    enum Fase: Equatable { case ferma, cerco, aggiornata, scarico, provo, attesa(String), errore(String) }
    @Published private(set) var fase = Fase.ferma
    @Published private(set) var nuova: AINostra.Scheda?
    @Published private(set) var fatti: Int64 = 0
    var attivo: Bool { [.scarico, .provo].contains(fase) }
    private var lavoro: Task<Void, Never>?

    /// La cartella della versione che si sta scaricando: la pulizia non la tocca.
    var inArrivo: String? { nuova?.cartella }
    nonisolated private static func cartella(_ s: AINostra.Scheda) -> URL { BaseModel.dir.deletingLastPathComponent().appendingPathComponent(s.cartella, isDirectory: true) }
    nonisolated private static func misura(_ u: URL) -> Int64 { ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? -1 }

    /// Una volta al giorno, all'apertura: guarda e basta, e se c'e' lo dice una volta in chat.
    func controllaOgniTanto() {
        let k = "aiNostra.guardata", ora = Date().timeIntervalSince1970
        guard !attivo, ora - UserDefaults.standard.double(forKey: k) > 86_400 else { return }
        UserDefaults.standard.set(ora, forKey: k)
        Task {
            await cerca()
            guard let n = nuova, UserDefaults.standard.string(forKey: "aiNostra.detta") != n.versione else { return }
            UserDefaults.standard.set(n.versione, forKey: "aiNostra.detta")
            ContestoChat.$conversazione.withValue(Conversazione.generale) {
                ChatStore.shared.post("C'e' una versione nuova della mia AI, la \(n.versione)\(n.note.map { ": \($0)" } ?? ".") La scarichi in Impostazioni > Chip e prestazioni.")
            }
        }
    }

    /// "Cancella i modelli che non servono": una volta sola, quando il 4B e' sul telefono e ha scritto davvero, il 9B se ne va e la scelta
    /// torna automatica. Se dopo lo riscarichi, resta. Memorie, regole e canali non c'entrano.
    func togliInutili() {
        let k = "modelli.inutiliTolti", u = UserDefaults.standard
        guard !u.bool(forKey: k), pulizia == nil else { return }
        pulizia = Task {
            defer { pulizia = nil }
            for _ in 0..<240 {
                try? await Task.sleep(nanoseconds: 60_000_000_000)      // prima la pulizia dell'aggiornamento, e mai mentre lavora
                guard BigModel.pronto(.q4b), !Aggiornamento.daFare, Pulizia.shared.impegno == nil else { continue }
                let cartella = BigModel.dir(.q9b)
                guard FileManager.default.fileExists(atPath: cartella.path) else { u.set(true, forKey: k); return }
                switch await MLXEngine.shared.prova(Livelli.dir(.q4b), .q4b, pesi: nil) {
                case .some(true):
                    if Livelli.aMano == .q9b { u.removeObject(forKey: Livelli.chiaveScelta) }
                    BigModel.tutti[.q9b]?.elimina()
                    u.set(true, forKey: k)
                    ContestoChat.$conversazione.withValue(Conversazione.generale) {
                        ChatStore.shared.post("Ho tolto il modello 9B, che non serve piu': uso il 4B, provato adesso. Memorie, regole e canali sono rimasti.")
                    }
                    return
                case .some(false): return      // il 4B non scrive: il 9B resta
                case .none: continue
                }
            }
        }
    }
    private var pulizia: Task<Void, Never>?

    func cerca() async {
        guard !attivo, fase != .cerco else { return }
        fase = .cerco
        var r = URLRequest(url: AINostra.scheda, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        r.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (d, x) = try? await URLSession.shared.data(for: r), (x as? HTTPURLResponse)?.statusCode == 200 else { fase = .errore("Non riesco a guardare il progetto su GitHub: riprova con la rete."); return }
        guard let s = AINostra.leggi(d) else { fase = .errore("La scheda dell'AI su GitHub non torna: resto con questa."); return }
        let c = !s.pezzi.isEmpty && AINostra.piuNuova(s.versione, di: AINostra.versione) && UserDefaults.standard.string(forKey: "aiNostra.scartata") != s.versione
        nuova = c ? s : nil
        fase = c ? .ferma : .aggiornata
    }

    func scarica(ancheCellulare: Bool = false) {
        guard let s = nuova, !attivo else { return }
        fase = .scarico
        lavoro = Task { await self.esegui(s, ancheCellulare) }
    }
    func ferma() { lavoro?.cancel(); lavoro = nil; fase = .ferma }

    private func esegui(_ s: AINostra.Scheda, _ cellulare: Bool) async {
        var dir = Self.cartella(s)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var v = URLResourceValues(); v.isExcludedFromBackup = true
            try? dir.setResourceValues(v)
            var pronti: Int64 = 0
            for p in s.pezzi where Self.misura(dir.appendingPathComponent(p.nome)) == p.byte { pronti += p.byte }
            fatti = pronti
            if let l = BaseModel.spazioLibero(), l < s.byte - pronti + 500 * MiB {
                fase = .errore(String(format: "Servono %.1f GB liberi e ce ne sono %.1f.", Double(s.byte - pronti + 500 * MiB) / 1e9, Double(l) / 1e9)); return
            }
            SchermoAcceso.tieni("scarico AI")
            defer { SchermoAcceso.lascia("scarico AI") }
            for p in s.pezzi where Self.misura(dir.appendingPathComponent(p.nome)) != p.byte {
                try await pezzo(p, dir, prima: pronti, cellulare)
                pronti += p.byte
                fatti = pronti
            }
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            AppStore.diary("AI nuova \(s.versione): \(Diario.errore(error))")
            let rete = (error as? URLError)?.networkUnavailableReason != nil
            fase = rete ? .attesa("Serve il Wi-Fi: riprova quando ci sei. Quello gia' scaricato resta.") : .errore("Mi sono fermata: \(error.localizedDescription) Quello gia' scaricato resta, tocca di nuovo Scarica.")
            return
        }
        guard !Task.isCancelled else { return }
        fase = .provo
        let esito = await MLXEngine.shared.prova(dir, .q4b, pesi: nil)
        guard !Task.isCancelled else { return }
        switch esito {
        case .some(true):
            let prima = BigModel.dir(.q4b)
            AINostra.usa(s)
            await MLXEngine.shared.unload()
            if prima != BigModel.dir(.q4b) { try? FileManager.default.removeItem(at: prima) }      // la nuova scrive: quella vecchia non serve piu'
            BigModel.tutti[.q4b]?.riprendi()
            PerformanceCenter.shared.aggiorna()
            nuova = nil
            fase = .aggiornata
            AppStore.diary("AI nuova \(s.versione): provata, la uso")
        case .some(false):
            try? FileManager.default.removeItem(at: dir)
            UserDefaults.standard.set(s.versione, forKey: "aiNostra.scartata")
            nuova = nil
            fase = .errore("La versione \(s.versione) non funziona su questo telefono: l'ho tolta e resto con quella di prima.")
        case .none:
            fase = .attesa("Scaricata. Adesso non c'e' abbastanza memoria per provarla: chiudi le altre app e tocca di nuovo Scarica.")
        }
    }

    private func pezzo(_ p: AINostra.Pezzo, _ dir: URL, prima: Int64, _ cellulare: Bool) async throws {
        guard let u = URL(string: p.url) else { throw URLError(.badURL) }
        let parte = dir.appendingPathComponent("." + p.nome + ".parte")
        for giro in 0..<4 {
            try Task.checkCancellation()
            var gia = max(0, Self.misura(parte))
            if gia > p.byte { try? FileManager.default.removeItem(at: parte); gia = 0 }
            do {
                if gia < p.byte {
                    var r = URLRequest(url: u)
                    r.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
                    r.allowsExpensiveNetworkAccess = cellulare
                    r.allowsConstrainedNetworkAccess = cellulare
                    try await Trasferimento(parte, da: gia, a: p.byte) { [weak self] n in Task { @MainActor in if self?.fase == .scarico { self?.fatti = prima + n } } }.esegui(r)
                }
                guard await Task.detached(priority: .utility, operation: { (try? BaseModel.impronta(parte)) == p.sha }).value else {
                    try? FileManager.default.removeItem(at: parte)
                    throw Trasferimento.Errore.rovinato
                }
                let dest = dir.appendingPathComponent(p.nome)
                try? FileManager.default.removeItem(at: dest)
                try FileManager.default.moveItem(at: parte, to: dest)
                return
            } catch {
                if Task.isCancelled || giro == 3 || (error as? URLError)?.networkUnavailableReason != nil || (error as? Trasferimento.Errore)?.definitivo == true { throw error }
                try await Task.sleep(nanoseconds: UInt64(2 << giro) * 1_000_000_000)
            }
        }
    }
}

/// In Chip e prestazioni: la versione in uso e il tasto per quella nuova.
struct AggiornaAISection: View {
    @ObservedObject private var a = AggiornaAI.shared
    var body: some View {
        Section {
            LabeledContent("Versione", value: AINostra.versione)
            if let n = a.nuova {
                Text("C'e' la \(n.versione) (\(String(format: "%.1f", Double(n.byte) / 1e9)) GB)\(n.note.map { ": \($0)" } ?? "")").font(.callout)
                if a.fase == .scarico {
                    ProgressView(value: min(1, Double(a.fatti) / Double(max(1, n.byte))))
                    Button("Ferma") { a.ferma() }
                } else if a.fase == .provo {
                    HStack { ProgressView(); Text("La provo prima di usarla…") }
                } else {
                    Button { a.scarica() } label: { Label("Scarica la versione \(n.versione)", systemImage: "arrow.down.circle") }
                }
            } else {
                Button { Task { await a.cerca() } } label: { Label(a.fase == .cerco ? "Guardo…" : "Cerca una versione nuova", systemImage: "arrow.triangle.2.circlepath") }.disabled(a.fase == .cerco)
            }
            switch a.fase {
            case .aggiornata: Text("Hai gia' l'ultima.").font(.caption).foregroundStyle(.secondary)
            case .attesa(let s): Text(s).font(.caption).foregroundStyle(.orange)
            case .errore(let s): Text(s).font(.caption).foregroundStyle(.red)
            default: EmptyView()
            }
        } header: { Text("La tua AI") } footer: {
            Text("Le versioni nuove arrivano dal tuo progetto su GitHub, col Wi-Fi e solo se tocchi Scarica. Quella di prima si toglie quando la nuova ha scritto davvero. E' basata su Qwen3.5, un modello aperto con licenza Apache 2.0.")
        }
    }
}
