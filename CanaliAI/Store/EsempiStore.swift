import Combine
import Foundation

/// Gli esempi fatti bene, vivi: quelli dell'app e quelli tenuti dalla persona. Il file canaliai-esempi.json non lo tocca nessuna pulizia: un esempio lo toglie solo la persona.
@MainActor final class EsempiStore: ObservableObject {
    static let shared = EsempiStore()
    @Published private(set) var raccolta: RaccoltaEsempi
    /// Il file non si legge: non ci si scrive sopra.
    @Published private(set) var rovinato = false
    private let file: URL
    private var fileTolti: URL { file.deletingLastPathComponent().appendingPathComponent("canaliai-esempi-tolti.json") }
    private var scelti: [String: String] = [:]      // domanda -> esempio chiesto dalla persona

    init(cartella: URL? = nil) {
        file = (cartella ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]).appendingPathComponent(RaccoltaEsempi.file)
        let a = RaccoltaEsempi.dellApp(Self.risorsa), m = RaccoltaEsempi.mieiDa(file)
        raccolta = .init(ricette: a.ricette, dentro: a.esempi, miei: m ?? [])
        rovinato = m == nil
        raccolta.tolti = Set((try? Data(contentsOf: fileTolti)).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? [])
    }
    nonisolated static func risorsa(_ nome: String) -> Data? {
        // le risorse semplici stanno in cima all'app; con LiveContainer l'app e' il bundle di questa classe
        for b in [Bundle.main, Bundle(for: EsempiStore.self)] { if let d = b.resourceURL.flatMap({ try? Data(contentsOf: $0.appendingPathComponent(nome)) }) { return d } }
        return nil
    }
    func foto(_ e: EsempioVideo) -> Data? { e.mio == true ? raccolta.miei.first { $0.esempio.id == e.id }?.foto : Self.risorsa("esempio-\(e.id).jpg") }
    func copione(_ e: EsempioVideo) -> [String] { raccolta.ricettario.esempi.first { $0.esempio.id == e.id }?.scena.frasi.map(\.testo) ?? [] }

    func tenuto(_ video: UUID) -> Bool { raccolta.miei.contains { $0.video == video } }
    /// nil = fatto. Se no, il motivo da dire.
    func tieni(_ s: Scena, tempi: TempiScena?, titolo: String, fonti: [String], foto: Data?, video: UUID) -> String? {
        guard !rovinato else { return "L'elenco dei tuoi esempi non si legge: non ci scrivo sopra per non perderli." }
        guard tenuto(video) || raccolta.miei.count < RaccoltaEsempi.massimo else { return "Hai gia' \(RaccoltaEsempi.massimo) esempi: togline uno da Impostazioni, Esempi fatti bene." }
        return scrivi([raccolta.nuovo(s, tempi: tempi, titolo: titolo, fonti: fonti, foto: foto, video: video)] + raccolta.miei.filter { $0.video != video })
    }
    /// Uno dell'app: si toglie dall'elenco e l'AI non lo usa piu'. `id` nil = si rimettono tutti.
    func nascondi(_ id: String?) -> String? {
        let n = id.map { raccolta.tolti.union([$0]) } ?? []
        do { try JSONEncoder().encode(n.sorted()).write(to: fileTolti, options: .atomic); raccolta.tolti = n; return nil } catch { return "Non riesco a salvarlo: \(error.localizedDescription)" }
    }
    func togli(_ id: String) -> String? { raccolta.dentro.contains { $0.esempio.id == id } ? nascondi(id) : rovinato ? "L'elenco dei tuoi esempi non si legge." : scrivi(raccolta.miei.filter { $0.esempio.id != id }) }
    private func scrivi(_ m: [RaccoltaEsempi.Mio]) -> String? {
        do { try JSONEncoder().encode(m).write(to: file, options: .atomic); raccolta.miei = m; return nil } catch { return "Non riesco a salvarlo: \(error.localizedDescription)" }
    }

    // la persona ha detto "come quello": vale per quella domanda, anche se il video aspetta in coda
    func scegli(_ esempio: String, per tema: String) { scelti[ScriptParser.fold(tema)] = esempio }
    func scelto(_ tema: String) -> String? { scelti[ScriptParser.fold(tema)].flatMap { id in raccolta.tutti.contains { $0.id == id } ? id : nil } }
}

extension ChatStore {
    /// "Fanne uno come quello del finestrino, sui vulcani". true = ci ho pensato io.
    func comeEsempio(_ t: String, store: AppStore) async -> Bool {
        switch EsempiStore.shared.raccolta.leggi(t) {
        case .fallo(let e, let tema)?:
            EsempiStore.shared.scegli(e, per: tema)
            post("Va bene: faccio \"\(tema)\" con le inquadrature e il ritmo di \"\(EsempiStore.shared.raccolta.tutti.first { $0.id == e }?.titolo ?? e)\". Parole e fatti sono nuovi.")
            await perform(.init(name: "crea_short", topic: tema), store: store)
        case .manca(_, let titolo)?: post("Su che cosa lo faccio? Scrivi per esempio: fanne uno come \"\(titolo)\": perche' il mare e' salato")
        case .nonTrovato?, nil: return false        // "come quello di ieri": decide il modello, come prima
        }
        return true
    }
}
