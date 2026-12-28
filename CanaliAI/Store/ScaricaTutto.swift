import Foundation

/// I modelli che servono per fare i video, visti come una cosa sola: un tasto, un totale, un avanzamento. Qui i conti e le frasi (si provano senza
/// telefono, tools/prove/scarica-tutto); chi li mette in fila e' ScaricoTutto, sotto. Ognuno si scarica come prima: BaseModel, BigModel, ScaricoPittore, ScaricoScultore.
enum ScaricaTutto {
    enum Cosa: String, CaseIterable, Sendable {
        case riserva, testo, disegno, scultura       // in quest'ordine: prima quello che fa gia' rispondere la chat
        var nome: String {
            switch self {
            case .riserva: "l'AI per la chat e le foto"
            case .testo: "l'AI che scrive i video"
            case .disegno: "l'AI che disegna gli oggetti"
            case .scultura: "l'AI che li fa in 3D"
            }
        }
    }
    struct Voce: Equatable, Sendable {
        var cosa: Cosa, totale: Int64, fatti: Int64
        var pronto = false, attivo = false
        /// Perche' e' fermo, gia' scritto per la persona.
        var fermo: String?
        var manca: Int64 { pronto ? 0 : max(0, totale - fatti) }
    }
    /// Spazio che deve restare libero alla fine: uno solo per tutti, non uno per modello.
    static let margine: Int64 = 500 * 1_048_576

    static func restano(_ v: [Voce]) -> Int64 { v.reduce(0) { $0 + $1.manca } }
    static func totale(_ v: [Voce]) -> Int64 { v.reduce(0) { $0 + $1.totale } }
    static func fatti(_ v: [Voce]) -> Int64 { totale(v) - restano(v) }
    static func finito(_ v: [Voce]) -> Bool { v.allSatisfy(\.pronto) }
    /// Il prossimo da far partire. nil = ce n'e' gia' uno che scarica, o ci sono tutti.
    static func prossimo(_ v: [Voce]) -> Cosa? { v.contains(where: \.attivo) ? nil : v.first { !$0.pronto }?.cosa }

    /// Quanti byte deve liberare la persona. nil = c'e' posto per tutti, o il telefono non lo dice.
    static func daLiberare(_ v: [Voce], libero: Int64?) -> Int64? {
        guard let libero, !finito(v), libero < restano(v) + margine else { return nil }
        return restano(v) + margine - libero
    }

    // MARK: frasi

    static func gb(_ b: Int64) -> String { String(format: "%.1f", Double(b) / 1e9).replacingOccurrences(of: ".", with: ",") + " GB" }
    /// Per eccesso: chi libera quello che c'e' scritto deve avere posto davvero.
    static func gbInSu(_ b: Int64) -> String { gb((b + 99_999_999) / 100_000_000 * 100_000_000) }
    static func elenco(_ s: [String]) -> String { s.count < 2 ? s.joined() : s.dropLast().joined(separator: ", ") + " e " + s.last! }
    static func mancano(_ v: [Voce]) -> [String] { v.filter { !$0.pronto }.map(\.cosa.nome) }

    /// Prima di toccare: che cosa, quanto pesa, e se ci sta.
    static func avviso(_ v: [Voce], libero: Int64?) -> String {
        let cosa = elenco(v.filter { !$0.pronto }.map { "\($0.cosa.nome) (\(gb($0.manca)))" })
        let testa = cosa.prefix(1).uppercased() + cosa.dropFirst() + ". Una volta sola, col Wi-Fi; poi funziona tutto senza rete."
        guard let libero else { return testa }
        if let d = daLiberare(v, libero: libero) {
            return testa + " Manca spazio: servono \(gbInSu(restano(v) + margine)) liberi e ne hai \(gb(libero)). Libera almeno \(gbInSu(d)): foto e video del telefono, o Impostazioni > Spazio e pulizia."
        }
        return testa + " Spazio libero: \(gb(libero)), basta."
    }
    static func tasto(_ v: [Voce]) -> String { v.contains { !$0.pronto && !$0.attivo && $0.fatti > 0 } ? "Riprendi (mancano \(gb(restano(v))))" : "Scarica tutto (\(gb(restano(v))))" }
    static func avanzamento(_ v: [Voce], alSecondo: Double) -> String { "\(gb(fatti(v))) di \(gb(totale(v)))" + tempo(restano(v), alSecondo: alSecondo) }
    /// Solo una velocita' misurata; se non c'e' non si promette niente.
    static func tempo(_ b: Int64, alSecondo v: Double) -> String {
        guard v > 50_000 else { return "" }
        let m = Double(b) / v / 60
        return m < 1.5 ? " · circa un minuto" : m < 90 ? " · circa \(Int(m.rounded())) minuti" : String(format: " · circa %.0f ore", max(2, (m / 60).rounded()))
    }
    static func adesso(_ v: [Voce]) -> String? {
        guard let i = v.firstIndex(where: \.attivo) else { return nil }
        return "Scarico \(v[i].cosa.nome)" + (v.count > 1 ? " (\(i + 1) di \(v.count))" : "")
    }

    /// Hai chiesto un video e non c'e' ancora tutto. `siPuo`: si puo' fare lo stesso, piu' semplice, se lo dici tu. nil = c'e' tutto.
    static func primaDelVideo(_ v: [Voce], siPuo: Bool, scarica: Bool) -> (testo: String, siPuo: Bool)? {
        let m = Set(v.filter { !$0.pronto }.map(\.cosa))
        guard !siPuo || !m.isDisjoint(with: [.testo, .disegno, .scultura]) else { return nil }
        let dove = scarica ? "Sta arrivando: \(gb(fatti(v))) di \(gb(totale(v)))." : "Si scarica una volta sola col tasto in cima alla chat (\(gb(restano(v))), col Wi-Fi)."
        guard siPuo else { return ("Per fare il video mi serve l'AI, che non e' ancora sul telefono. \(dove) Quando c'e', richiedimelo.", false) }
        let peggio = [m.contains(.testo) ? "il testo lo scrive l'AI piccola" : nil, m.contains(.disegno) ? "le cose che non ho pronte non le disegno" : m.contains(.scultura) ? "gli oggetti disegnati restano piatti, non in 3D" : nil].compactMap { $0 }
        return ("Non ho ancora \(elenco(mancano(v.filter { $0.cosa != .riserva }))). \(dove) Se lo faccio adesso il video viene peggio: \(elenco(peggio)). Ti consiglio di aspettare. Lo faccio lo stesso adesso?", true)
    }
}

#if canImport(UIKit)
import Combine
import UIKit

/// Li scarica tutti, uno dopo l'altro. Comincia solo dal tasto; poi riprende da solo quando riapri l'app o torna il Wi-Fi.
@MainActor
final class ScaricoTutto: ObservableObject {
    static let shared = ScaricoTutto()
    typealias T = ScaricaTutto
    static let chiaveDopo = "modelliPiuTardi", chiaveVoluto = "scaricaTuttoVoluto"
    private static let chiaveCellulare = "scaricaTuttoCellulare"

    @Published private(set) var voci: [T.Voce] = []
    @Published private(set) var libero: Int64?
    @Published private(set) var alSecondo = 0.0
    @Published private(set) var voluto = UserDefaults.standard.bool(forKey: ScaricoTutto.chiaveVoluto) { didSet { UserDefaults.standard.set(voluto, forKey: Self.chiaveVoluto) } }
    var attivo: Bool { voci.contains(where: \.attivo) }

    private var osserva: Set<AnyCancellable> = []
    private var inArrivo = false
    private var corrente: T.Cosa?
    private var campioni: [(quando: Date, fatti: Int64)] = []

    private init() {
        func senti<O: ObservableObject>(_ o: O) where O.ObjectWillChangePublisher == ObservableObjectPublisher {
            o.objectWillChange.sink { [weak self] _ in Task { @MainActor in self?.cambiato() } }.store(in: &osserva)
        }
        senti(BaseModel.shared); senti(Self.quattro); senti(ScaricoPittore.shared); senti(ScaricoScultore.shared)
        voci = leggi()
        libero = BaseModel.spazioLibero()
    }
    private static var quattro: BigModel { BigModel.tutti[.q4b]! }   // tutti contiene ogni ModelTier.grandi

    /// L'avanzamento arriva tre volte al secondo da ognuno: qui basta due.
    private func cambiato() {
        guard !inArrivo else { return }
        inArrivo = true
        Task { try? await Task.sleep(nanoseconds: 500_000_000); inArrivo = false; guarda() }
    }

    // MARK: cosa serve

    /// Il 4B si chiede solo se questo telefono lo regge e non hai scelto tu il 2B. Si guarda la memoria concessa in tutto, non quella libera adesso: mentre l'app disegna non deve sparire dall'elenco.
    private var serveTesto: Bool {
        let q = Self.quattro
        if BigModel.pronto(.q4b) || q.attivo || q.fatti > 0 { return true }
        return Livelli.aMano != .q2b && Livelli.inPausa == nil && ModelloIncluso.attivo?.tipo != .specializzato
            && Livelli.liberiOra > 0 && Livelli.occupati + Livelli.liberiOra - 300 * MiB >= BudgetMemoria.calcola(.q4b, regime: Livelli.regime, adattatore: 0).minimo
    }
    private func voce(_ c: T.Cosa, _ totale: Int64, _ fatti: Int64, _ f: BaseModel.Fase) -> T.Voce {
        var v = T.Voce(cosa: c, totale: totale, fatti: min(fatti, totale), pronto: f == .pronto, attivo: [.cerco, .scarico, .controllo].contains(f))
        if case .attesa(let m) = f { v.fermo = m } else if case .errore(let m) = f { v.fermo = m }
        return v
    }
    private func leggi() -> [T.Voce] {
        guard EngineKind.available.contains(.mlx), BaseModel.importatoAMano == nil else { return [] }
        let b = BaseModel.shared, q = Self.quattro, d = ScaricoPittore.shared, s = ScaricoScultore.shared
        var v: [T.Voce] = []
        // il 2B messo in pausa da te, con un altro modello che scrive gia', non serve per forza
        if b.serve, b.fase == .pronto || !(b.fase == .pausa && MLXEngine.scelta() != nil) { v.append(voce(.riserva, BaseModel.totale, b.fatti, b.fase)) }
        if serveTesto { v.append(voce(.testo, BigModel.totale(.q4b), q.fatti, q.fase)) }
        v.append(voce(.disegno, PittoreModello.byteTotali, d.fatti, d.fase))
        // un file e' in comune fra chi disegna e chi scolpisce: si conta una volta
        let comune = d.fase != .pronto && ScultoreModello.pezzi.contains(ScultoreModello.lente) ? ScultoreModello.lente.byte : 0
        v.append(voce(.scultura, ScultoreModello.byteTotali - comune, s.fatti, s.fase))
        return v
    }

    // MARK: la fila

    private func guarda() {
        let v = leggi()
        if v != voci { voci = v }
        misura()
        guard voluto else { return }
        if T.finito(v) { finito(); return }
        // "Pausa" o "Elimina" toccato in Impostazioni su quello che stava scaricando: vale per tutti
        if let c = corrente, [.pausa, .manca].contains(fase(c)) { voluto = false; corrente = nil; return }
        if let a = v.first(where: \.attivo) { corrente = a.cosa; return }
        // chi si e' fermato per la rete o per un errore lo dice, e sa ripartire da solo: non lo si scavalca
        if let p = T.prossimo(v), v.first(where: { $0.cosa == p })?.fermo == nil { parti(p) }
    }
    private func misura() {
        guard attivo else { campioni = []; if alSecondo != 0 { alSecondo = 0 }; return }
        let ora = Date(), n = T.fatti(voci)
        if let u = campioni.last, n < u.fatti { campioni = [] }
        campioni.append((ora, n))
        campioni.removeAll { ora.timeIntervalSince($0.quando) > 30 }
        if let p = campioni.first, ora.timeIntervalSince(p.quando) > 5 { alSecondo = Double(n - p.fatti) / ora.timeIntervalSince(p.quando) }
    }
    private func fase(_ c: T.Cosa) -> BaseModel.Fase {
        switch c {
        case .riserva: BaseModel.shared.fase
        case .testo: Self.quattro.fase
        case .disegno: ScaricoPittore.shared.fase
        case .scultura: ScaricoScultore.shared.fase
        }
    }
    private func parti(_ c: T.Cosa) {
        let cellulare = UserDefaults.standard.bool(forKey: Self.chiaveCellulare)
        corrente = c
        switch c {
        case .riserva: BaseModel.shared.avvia(ancheCellulare: cellulare)
        case .testo: Self.quattro.avvia(ancheCellulare: cellulare)
        case .disegno: ScaricoPittore.shared.avvia(ancheCellulare: cellulare)
        case .scultura: ScaricoScultore.shared.avvia(ancheCellulare: cellulare)
        }
    }

    /// Il tasto. Se non c'e' posto per tutti non comincia: la schermata dice quanto liberare.
    func avvia(ancheCellulare: Bool) {
        voci = leggi()
        libero = BaseModel.spazioLibero()
        guard T.daLiberare(voci, libero: libero) == nil else { return }
        UserDefaults.standard.set(ancheCellulare, forKey: Self.chiaveCellulare)
        UserDefaults.standard.set(false, forKey: Self.chiaveDopo)
        voluto = true
        corrente = nil
        if let p = T.prossimo(voci) { parti(p) }
    }
    func pausa() {
        voluto = false
        corrente = nil
        func ferma(_ f: BaseModel.Fase) -> Bool { if case .attesa = f { return true } else { return [.cerco, .scarico, .controllo].contains(f) } }
        if ferma(BaseModel.shared.fase) { BaseModel.shared.pausa() }
        if ferma(Self.quattro.fase) { Self.quattro.pausa() }
        if ferma(ScaricoPittore.shared.fase) { ScaricoPittore.shared.pausa() }
        if ferma(ScaricoScultore.shared.fase) { ScaricoScultore.shared.pausa() }
        guarda()
    }
    /// All'apertura e quando l'app torna davanti: lo spazio puo' essere cambiato, e la fila riparte.
    func riprendi() {
        ChatStore.modelliMancanti = { ScaricoTutto.shared.primaDelVideo() }
        ChatStore.modelliInArrivo = { ScaricoTutto.shared.voluto && ScaricoTutto.shared.attivo }
        libero = BaseModel.spazioLibero()
        cambiato()
    }
    private func finito() {
        voluto = false
        corrente = nil
        UserDefaults.standard.set(false, forKey: Self.chiaveCellulare)
        ContestoChat.$conversazione.withValue(Conversazione.generale) { ChatStore.shared.post("L'AI e' tutta sul telefono: adesso i video vengono al meglio.") }
        Avvisi.shared.manda("AI pronta", "Ho finito di scaricare: puoi chiedere un video.")
    }

    /// Un video chiesto prima che ci sia tutto. Il tasto torna in cima alla chat anche se avevi detto "Piu' tardi".
    private func primaDelVideo() -> (testo: String, siPuo: Bool)? {
        guard AppStore.sharedForUSB?.engineKind == .mlx else { return nil }
        voci = leggi()
        guard let r = T.primaDelVideo(voci, siPuo: MLXEngine.scelta() != nil, scarica: attivo) else { return nil }
        if !attivo { UserDefaults.standard.set(false, forKey: Self.chiaveDopo) }
        return r
    }
}
#endif
