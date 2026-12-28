import Foundation
import SwiftUI
import UIKit

/// Un modello grande (Qwen3.5 4B di mlx-community o Ternary Bonsai 2 9B di Prism ML, tutti e due Apache 2.0): 3-3,5 GB, una
/// volta sola e solo se lo chiede l'utente. Il 4B dal nostro progetto (Specchio.swift), il 9B da Hugging Face.
/// Stesse garanzie di BaseModel: revisione fissa, SHA-256 di ogni file, ripresa da dove si era fermato, controllo dello
/// spazio, niente rete cellulare senza permesso. Il 2B resta sul telefono come paracadute.
@MainActor
final class BigModel: ObservableObject {
    typealias Pezzo = BaseModel.Pezzo
    static let tutti: [ModelTier: BigModel] = Dictionary(uniqueKeysWithValues: ModelTier.grandi.map { ($0, BigModel($0)) })
    static var attivo: Bool { tutti.values.contains { $0.attivo } }
    static func riprendiTutti() { for t in ModelTier.grandi { tutti[t]?.riprendi() }; ScaricoPittore.shared.riprendi(); ScaricoScultore.shared.riprendi() }

    nonisolated static func pezzi(_ t: ModelTier) -> [Pezzo] {
        switch t {
        case .q2b: return BaseModel.pezzi
        case .q4b: return AINostra.inUso?.pezzi.map { Pezzo(nome: $0.nome, byte: $0.byte, sha: $0.sha) } ?? pezzi4B
        case .q9b: return pezzi9B
        }
    }
    nonisolated private static let pezzi4B: [Pezzo] = [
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
    /// Senza mtp/ (la testa che indovina piu' parole insieme): non conviene, vedi docs/motore.md.
    nonisolated private static let pezzi9B: [Pezzo] = [
        Pezzo(nome: "LICENSE", byte: 10_174, sha: "69849221bfb90053de2134ef5e6d540287b4b98062326492f1f96f5da685524b"),
        Pezzo(nome: "NOTICE.txt", byte: 409, sha: "362344de30a17813fed132eab01825641835fdee55b5101a7c0ffbf8760424ba"),
        Pezzo(nome: "config.json", byte: 30_202, sha: "b028784e087316b7ce0fb7ae3d2d6eaeb0b15144dd3f234da4c5d57ef1ffbacb"),
        Pezzo(nome: "generation_config.json", byte: 201, sha: "a3345cadb9d63a91a11c2c12135da7eadc3d0c820e3287b04682b51cad1b12d2"),
        Pezzo(nome: "chat_template.jinja", byte: 7_756, sha: "a4aee8afcf2e0711942cf848899be66016f8d14a889ff9ede07bca099c28f715"),
        Pezzo(nome: "tokenizer_config.json", byte: 16_710, sha: "316230d6a809701f4db5ea8f8fc862bc3a6f3229c937c174e674ff3ca0a64ac8"),
        Pezzo(nome: "tokenizer.json", byte: 12_807_982, sha: "5f9e4d4901a92b997e463c1f46055088b6cca5ca61a6522d1b9f64c4bb81cb42"),
        Pezzo(nome: "model.safetensors", byte: 3_462_149_260, sha: "b8ebd13459dcd53504432a4a0a797287c3a4c00d80835466dbb499f05b7512bb"),
    ]
    nonisolated static func totale(_ t: ModelTier) -> Int64 { pezzi(t).reduce(0) { $0 + $1.byte } }

    nonisolated static func cartella(_ t: ModelTier) -> String { t == .q4b && AINostra.inUso != nil ? AINostra.inUso!.cartella : t.repo.split(separator: "/").last.map(String.init) ?? t.rawValue }
    nonisolated static func dir(_ t: ModelTier) -> URL {
        BaseModel.dir.deletingLastPathComponent().appendingPathComponent(cartella(t), isDirectory: true)
    }
    nonisolated static func scaricato(_ t: ModelTier) -> Bool { pezzi(t).allSatisfy { presente(t, $0) } }
    nonisolated static func pronto(_ t: ModelTier) -> Bool { ModelloIncluso.base(t) || scaricato(t) }
    nonisolated private static func presente(_ t: ModelTier, _ p: Pezzo) -> Bool { misura(dir(t).appendingPathComponent(p.nome)) == p.byte }
    nonisolated private static func misura(_ u: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.int64Value ?? -1
    }
    nonisolated private static func provvisorio(_ t: ModelTier, _ p: Pezzo) -> URL { dir(t).appendingPathComponent("." + p.nome + ".parte") }
    nonisolated private static func gia(_ t: ModelTier) -> Int64 {
        pezzi(t).reduce(0) { $0 + (presente(t, $1) ? $1.byte : max(0, min($1.byte, misura(provvisorio(t, $1))))) }
    }

    let livello: ModelTier
    private var totale: Int64 { Self.totale(livello) }
    @Published private(set) var fase: BaseModel.Fase
    @Published private(set) var fatti: Int64
    var attivo: Bool { [.cerco, .scarico, .controllo].contains(fase) }
    var progresso: Double { min(1, Double(fatti) / Double(totale)) }

    private var lavoro: Task<Void, Never>?
    private var giro = 0
    private var chiaveVoluto: String { "modelloVoluto" + livello.rawValue }
    private var chiaveCellulare: String { "modelloCellulare" + livello.rawValue }

    private init(_ t: ModelTier) {
        livello = t
        fase = Self.pronto(t) ? .pronto : .manca
        fatti = Self.gia(t)
    }

    /// Quando l'app torna davanti: riprende un download gia' chiesto. Non comincia mai da solo.
    func riprendi() {
        if Self.pronto(livello) { fase = .pronto; return }
        guard UserDefaults.standard.bool(forKey: chiaveVoluto), !attivo else { return }
        avvia(ancheCellulare: UserDefaults.standard.bool(forKey: chiaveCellulare))
    }

    func avvia(ancheCellulare: Bool) {
        guard !Self.pronto(livello) else { fase = .pronto; return }
        UserDefaults.standard.set(true, forKey: chiaveVoluto)
        UserDefaults.standard.set(ancheCellulare, forKey: chiaveCellulare)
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
        UserDefaults.standard.set(false, forKey: chiaveVoluto)
        giro += 1
        lavoro?.cancel()
        fase = Self.pronto(livello) ? .pronto : .pausa
    }

    func elimina() {
        pausa()
        let prima = lavoro
        Task {
            await prima?.value
            if Livelli.caricato == livello { await MLXEngine.shared.unload() }
            try? FileManager.default.removeItem(at: Self.dir(livello))
            fatti = 0
            fase = Self.pronto(livello) ? .pronto : .manca
            AppStore.diary("Modello \(livello.rawValue): eliminato")
            PerformanceCenter.shared.aggiorna()
        }
    }

    private func passa(_ mio: Int, _ f: BaseModel.Fase) { if mio == giro { fase = f } }

    private func scarica(_ mio: Int, _ cellulare: Bool) async {
        guard mio == giro else { return }
        let t = livello
        var cartella = Self.dir(t)
        do {
            try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
            var v = URLResourceValues()
            v.isExcludedFromBackup = true
            try? cartella.setResourceValues(v)
        } catch { passa(mio, .errore("Non riesco a scrivere sul telefono: controlla lo spazio libero.")); return }
        await Task.detached(priority: .utility) { Self.copiaUguali(t) }.value
        guard mio == giro else { return }
        fatti = Self.gia(t)

        // il 2B, se sta arrivando insieme, si prende il suo posto
        let serve = totale - fatti + 500 * MiB + (BaseModel.shared.attivo ? max(0, BaseModel.totale - BaseModel.shared.fatti) : 0)
        if let libero = BaseModel.spazioLibero(), libero < serve {
            passa(mio, .errore(String(format: "Spazio insufficiente: servono %.1f GB liberi e ce ne sono %.1f. Libera spazio e riprova.",
                                      Double(serve) / 1e9, Double(libero) / 1e9)))
            return
        }
        AppStore.diary(String(format: "Modello \(livello.rawValue): scarico (%.0f%% gia' fatto)", progresso * 100))
        let elenco = t == .q4b && AINostra.inUso == nil ? await Specchio.scarica(BaseModel.richiesta(cellulare)) : nil
        guard mio == giro else { return }
        SchermoAcceso.tieni("scarico")
        defer { SchermoAcceso.lascia("scarico") }

        for p in Self.pezzi(t) where !Self.presente(t, p) {
            var falliti = 0, rovinati = 0
            let pezzi = Specchio.pezzi(elenco, byte: p.byte, sha: p.sha)
            var strade = Strade(nostra: pezzi != nil)
            while !Self.presente(t, p) {
                guard mio == giro, !Task.isCancelled else { return }
                let prima = fatti
                do { try await scaricaPezzo(p, mio, cellulare, nostra: strade.nostra, pezzi) } catch {
                    guard mio == giro, !Task.isCancelled else { return }
                    fatti = Self.gia(t)
                    AppStore.diary("Modello \(livello.rawValue): \(p.nome): \(BaseModel.nota(error))")
                    if let m = (error as? URLError)?.networkUnavailableReason, m == .expensive || m == .cellular || m == .constrained {
                        passa(mio, .attesa("Il telefono usa la rete cellulare (o il risparmio dati): aspetto il Wi-Fi per non consumare \(totale / 1_000_000_000) GB."))
                        return
                    }
                    if strade.cambia(error, avanzato: fatti > prima + 1_000_000) { continue }
                    if let e = error as? Trasferimento.Errore, e.definitivo { passa(mio, .errore(e.localizedDescription)); return }
                    if case .rovinato? = error as? Trasferimento.Errore { rovinati += 1; if rovinati >= 2 { passa(mio, .errore(BaseModel.rovinatoDueVolte)); return } }
                    falliti = fatti > prima + 1_000_000 ? 1 : falliti + 1
                    if falliti >= 6 {
                        passa(mio, .errore("La rete non funziona. Quello gia' scaricato resta: tocca Riprova quando vuoi."))
                        return
                    }
                    passa(mio, .attesa("Rete interrotta: riprovo tra poco…"))
                    try? await Task.sleep(nanoseconds: UInt64(min(30, 2 << falliti)) * 1_000_000_000)
                }
            }
        }
        guard mio == giro else { return }
        fatti = totale
        fase = .pronto
        AppStore.diary("Modello \(livello.rawValue): pronto")
        PerformanceCenter.shared.aggiorna()
    }

    private func scaricaPezzo(_ p: Pezzo, _ mio: Int, _ cellulare: Bool, nostra: Bool, _ pezzi: [Specchio.Pezzo]?) async throws {
        let t = livello, parte = Self.provvisorio(t, p), altri = Self.pezzi(t).reduce(Int64(0)) { $0 + ($1.nome != p.nome && Self.presente(t, $1) ? $1.byte : 0) }
        // una versione nostra (AggiornaAI) sta solo nella sua release
        let versione = t == .q4b ? AINostra.inUso?.pezzi.first { $0.nome == p.nome }?.url : nil
        if Self.misura(parte) != p.byte { passa(mio, .scarico) }
        try await BaseModel.scarico(parte, p.byte, p.sha, pezzi, URL(string: versione ?? "https://huggingface.co/\(t.repo)/resolve/\(t.revisione)/\(p.nome)"), cellulare).esegui(nostra: nostra, avanza: { [weak self] n in
            Task { @MainActor in self?.segna(mio, altri + n) }
        }, controllo: { [weak self] in await self?.passa(mio, .controllo) })
        guard mio == giro, !Task.isCancelled else { throw CancellationError() }
        let dest = Self.dir(t).appendingPathComponent(p.nome)
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.moveItem(at: parte, to: dest)
    }

    private func segna(_ mio: Int, _ n: Int64) { if mio == giro, attivo { fatti = n } }

    /// Il vocabolario e' identico a quello del 2B (stessa impronta, gia' controllata): si copia invece di riscaricarlo.
    nonisolated private static func copiaUguali(_ t: ModelTier) {
        for p in pezzi(t) where !presente(t, p) {
            guard let q = BaseModel.pezzi.first(where: { $0.nome == p.nome && $0.sha == p.sha }), BaseModel.presente(q) || ModelloIncluso.base(.q2b) else { continue }
            let parte = provvisorio(t, p)
            try? FileManager.default.removeItem(at: parte)
            guard (try? FileManager.default.copyItem(at: (BaseModel.presente(q) ? BaseModel.dir : ModelloIncluso.cartella).appendingPathComponent(q.nome), to: parte)) != nil else { continue }
            try? FileManager.default.moveItem(at: parte, to: dir(t).appendingPathComponent(p.nome))
        }
    }
}
