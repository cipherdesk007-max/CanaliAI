import Foundation
import SwiftUI
import UIKit

/// Il modello grande (Qwen3.5 4B a 4 bit, Apache 2.0): 3 GB da Hugging Face, una volta sola e solo se lo chiede l'utente.
/// Stesse garanzie di BaseModel: revisione fissa, SHA-256 di ogni file, ripresa da dove si era fermato, controllo dello
/// spazio, niente rete cellulare senza permesso. Il 2B resta sul telefono come paracadute.
@MainActor
final class BigModel: ObservableObject {
    static let shared = BigModel()
    typealias Pezzo = BaseModel.Pezzo

    nonisolated static let pezzi: [Pezzo] = [
        Pezzo(nome: "config.json", byte: 3_366, sha: "f3efc81b2ea8d96a45301037d3ccccbcccdef44a961845c87f286aaddbc6eaaa"),
        Pezzo(nome: "preprocessor_config.json", byte: 390, sha: "27225450ac9c6529872ee1924fcb0962ff5634834f817040f444118116f4e516"),
        Pezzo(nome: "processor_config.json", byte: 1_300, sha: "14932921ca485d458a04dafd8069fbb0a4505622a48208d19ed247115801385b"),
        Pezzo(nome: "video_preprocessor_config.json", byte: 385, sha: "7768af27c1fafa9cc9011c1dc20067e03f8915e03b63504550e11d5066986d13"),
        Pezzo(nome: "chat_template.jinja", byte: 7_756, sha: "a4aee8afcf2e0711942cf848899be66016f8d14a889ff9ede07bca099c28f715"),
        Pezzo(nome: "tokenizer_config.json", byte: 1_139, sha: "e98f1901ac6f0adff67b1d540bfa0c36ac1a0cf59eb72ed78146ef89aafa1182"),
        Pezzo(nome: "model.safetensors.index.json", byte: 101_944, sha: "52e534c41f7b97708329c85f762e5882bf48bd5955a422c6ae74eba321e6048a"),
        Pezzo(nome: "vocab.json", byte: 6_722_759, sha: "ce99b4cb2983d118806ce0a8b777a35b093e2000a503ebde25853284c9dfa003"),
        Pezzo(nome: "tokenizer.json", byte: 19_989_343, sha: "87a7830d63fcf43bf241c3c5242e96e62dd3fdc29224ca26fed8ea333db72de4"),
        Pezzo(nome: "model.safetensors", byte: 3_034_300_695, sha: "5fb9acd0246866381cf8c5c354c6db1019f6498eec4ccb4f5edcc71ffeacb2db"),
    ]
    nonisolated static let totale: Int64 = pezzi.reduce(0) { $0 + $1.byte }
    nonisolated private static var indirizzo: String {
        "https://huggingface.co/\(ModelTier.q4b.repo)/resolve/\(ModelTier.q4b.revisione)/"
    }

    nonisolated static var dir: URL {
        BaseModel.dir.deletingLastPathComponent().appendingPathComponent("Qwen3.5-4B-MLX-4bit", isDirectory: true)
    }
    nonisolated static func presente(_ p: Pezzo) -> Bool { misura(dir.appendingPathComponent(p.nome)) == p.byte }
    nonisolated static var pronto: Bool { pezzi.allSatisfy { presente($0) } }
    nonisolated private static func misura(_ u: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? -1
    }
    nonisolated private static func provvisorio(_ p: Pezzo) -> URL { dir.appendingPathComponent("." + p.nome + ".parte") }
    nonisolated private static func gia() -> Int64 {
        pezzi.reduce(0) { $0 + (presente($1) ? $1.byte : max(0, min($1.byte, misura(provvisorio($1))))) }
    }

    @Published private(set) var fase: BaseModel.Fase = BigModel.pronto ? .pronto : .manca
    @Published private(set) var fatti: Int64 = BigModel.gia()
    var attivo: Bool { [.cerco, .scarico, .controllo].contains(fase) }
    var progresso: Double { min(1, Double(fatti) / Double(Self.totale)) }

    private var lavoro: Task<Void, Never>?
    private var giro = 0
    private static let chiaveVoluto = "modelloGrandeVoluto"
    private static let chiaveCellulare = "modelloGrandeCellulare"

    private init() {}

    /// Quando l'app torna davanti: riprende un download gia' chiesto. Non comincia mai da solo.
    func riprendi() {
        if Self.pronto { fase = .pronto; return }
        guard UserDefaults.standard.bool(forKey: Self.chiaveVoluto), !attivo, BaseModel.pronto else { return }
        avvia(ancheCellulare: UserDefaults.standard.bool(forKey: Self.chiaveCellulare))
    }

    func avvia(ancheCellulare: Bool) {
        guard !Self.pronto else { fase = .pronto; return }
        UserDefaults.standard.set(true, forKey: Self.chiaveVoluto)
        UserDefaults.standard.set(ancheCellulare, forKey: Self.chiaveCellulare)
        giro += 1
        let mio = giro
        let prima = lavoro
        prima?.cancel()
        fase = .cerco
        lavoro = Task { [weak self] in
            await prima?.value
            await self?.scarica(mio, ancheCellulare)
        }
    }

    func pausa() {
        UserDefaults.standard.set(false, forKey: Self.chiaveVoluto)
        giro += 1
        lavoro?.cancel()
        fase = Self.pronto ? .pronto : .pausa
    }

    func elimina() {
        pausa()
        let prima = lavoro
        Task {
            await prima?.value
            if Livelli.caricato == .q4b { await MLXEngine.shared.unload() }
            try? FileManager.default.removeItem(at: Self.dir)
            fatti = 0
            fase = .manca
            AppStore.diary("Modello 4B: eliminato")
            PerformanceCenter.shared.aggiorna()
        }
    }

    private func passa(_ mio: Int, _ f: BaseModel.Fase) { if mio == giro { fase = f } }

    private func scarica(_ mio: Int, _ cellulare: Bool) async {
        guard mio == giro else { return }
        var cartella = Self.dir
        do {
            try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
            var v = URLResourceValues()
            v.isExcludedFromBackup = true
            try? cartella.setResourceValues(v)
        } catch { passa(mio, .errore("Non riesco a creare la cartella del modello: \(error.localizedDescription)")); return }
        await Task.detached(priority: .utility) { Self.copiaUguali() }.value
        guard mio == giro else { return }
        fatti = Self.gia()

        let serve = Self.totale - fatti + 500 * MiB
        if let libero = BaseModel.spazioLibero(), libero < serve {
            passa(mio, .errore(String(format: "Spazio insufficiente: servono %.1f GB liberi e ce ne sono %.1f. Libera spazio e riprova.",
                                      Double(serve) / 1e9, Double(libero) / 1e9)))
            return
        }
        AppStore.diary(String(format: "Modello 4B: scarico (%.0f%% gia' fatto)", progresso * 100))
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }

        for p in Self.pezzi where !Self.presente(p) {
            var falliti = 0
            while !Self.presente(p) {
                guard mio == giro, !Task.isCancelled else { return }
                let prima = fatti
                do { try await scaricaPezzo(p, mio, cellulare) } catch {
                    guard mio == giro, !Task.isCancelled else { return }
                    AppStore.diary("Modello 4B: \(p.nome): \(error)")
                    if let m = (error as? URLError)?.networkUnavailableReason, m == .expensive || m == .cellular || m == .constrained {
                        passa(mio, .attesa("Il telefono usa la rete cellulare (o il risparmio dati): aspetto il Wi-Fi per non consumare 3 GB."))
                        return
                    }
                    if let e = error as? Trasferimento.Errore, e.definitivo { passa(mio, .errore(e.localizedDescription)); return }
                    falliti = fatti > prima + 1_000_000 ? 1 : falliti + 1
                    if falliti >= 6 {
                        passa(mio, .errore("La rete non funziona o Hugging Face non risponde. Quello gia' scaricato resta: tocca Riprova quando vuoi."))
                        return
                    }
                    passa(mio, .attesa("Rete interrotta: riprovo tra poco…"))
                    try? await Task.sleep(nanoseconds: UInt64(min(30, 2 << falliti)) * 1_000_000_000)
                }
            }
        }
        guard mio == giro else { return }
        fatti = Self.totale
        fase = .pronto
        AppStore.diary("Modello 4B: pronto")
        PerformanceCenter.shared.aggiorna()
    }

    private func scaricaPezzo(_ p: Pezzo, _ mio: Int, _ cellulare: Bool) async throws {
        let parte = Self.provvisorio(p)
        var gia = max(0, Self.misura(parte))
        if gia > p.byte { try? FileManager.default.removeItem(at: parte); gia = 0 }
        let altri = Self.pezzi.reduce(Int64(0)) { $0 + ($1.nome != p.nome && Self.presente($1) ? $1.byte : 0) }
        if gia < p.byte {
            guard let u = URL(string: Self.indirizzo + p.nome) else { return }
            passa(mio, .scarico)
            var r = URLRequest(url: u)
            r.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
            r.allowsExpensiveNetworkAccess = cellulare
            r.allowsConstrainedNetworkAccess = cellulare
            try await Trasferimento(parte, da: gia, a: p.byte) { n in
                Task { @MainActor in BigModel.shared.segna(mio, altri + n) }
            }.esegui(r)
        }
        passa(mio, .controllo)
        let ok = await Task.detached(priority: .userInitiated) { (try? BaseModel.impronta(parte)) == p.sha }.value
        guard mio == giro, !Task.isCancelled else { throw CancellationError() }
        guard ok else {
            try? FileManager.default.removeItem(at: parte)
            throw Trasferimento.Errore.rovinato
        }
        let dest = Self.dir.appendingPathComponent(p.nome)
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.moveItem(at: parte, to: dest)
    }

    private func segna(_ mio: Int, _ n: Int64) { if mio == giro, attivo { fatti = n } }

    /// Il vocabolario e' identico a quello del 2B (stessa impronta, gia' controllata): si copia invece di riscaricarlo.
    nonisolated private static func copiaUguali() {
        for p in pezzi where !presente(p) {
            guard let q = BaseModel.pezzi.first(where: { $0.nome == p.nome && $0.sha == p.sha }), BaseModel.presente(q) else { continue }
            let parte = provvisorio(p)
            try? FileManager.default.removeItem(at: parte)
            guard (try? FileManager.default.copyItem(at: BaseModel.dir.appendingPathComponent(q.nome), to: parte)) != nil else { continue }
            try? FileManager.default.moveItem(at: parte, to: dir.appendingPathComponent(p.nome))
        }
    }
}
