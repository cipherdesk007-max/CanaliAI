import Foundation

/// L'anteprima di uno Short prima di farlo: le figure ferme gia' disegnate, una dopo l'altra, coi tempi della voce (o quelli stimati).
/// Qui c'e' solo il conto di che cosa si vede a ogni istante: niente schermo, niente file. Si prova in tools/prove/animatico.
struct Animatico: Equatable, Sendable {
    /// Una figura sullo schermo, da `da` ad `a` secondi.
    struct Quadro: Equatable, Sendable, Identifiable { var id: String, frase: Int, da: Double, a: Double }
    struct Parola: Equatable, Sendable { var testo: String, da: Double }
    struct Frase: Equatable, Sendable { var id: String, testo: String, da: Double, parole: [Parola] }
    /// Quello che serve per ogni frase. `quando` = a quale parola entra la figura (posto in `parole`), nil = dall'inizio della frase.
    struct Entra: Equatable, Sendable { var id: String, quando: Int? }

    private(set) var quadri: [Quadro] = [], frasi: [Frase] = [], durata = 0.0
    static let minimo = 0.4, dissolvenza = 0.25

    init() {}
    /// Senza buchi: ogni figura resta finche' entra la prossima, la prima parte da zero e l'ultima arriva in fondo.
    init(_ dati: [(frase: Frase, figure: [Entra])], durata d: Double) {
        durata = max(0, d)
        frasi = dati.map(\.frase)
        for (n, x) in dati.enumerated() {
            for (i, e) in x.figure.enumerated() {
                let parola = e.quando.flatMap { x.frase.parole.indices.contains($0) ? x.frase.parole[$0].da : nil }
                let vuole = i == 0 ? x.frase.da : parola ?? x.frase.da
                // due figure sulla stessa parola, o una parola coi tempi sbagliati: si vedono comunque tutte, in ordine
                let da = quadri.last.map { max(vuole, $0.da + Self.minimo) } ?? 0
                quadri.append(.init(id: e.id, frase: n, da: da, a: da))
            }
        }
        if let u = quadri.last { durata = max(durata, u.da + Self.minimo) }
        for i in quadri.indices { quadri[i].a = i + 1 < quadri.count ? quadri[i + 1].da : durata }
    }

    /// Il posto della figura che si vede a `t`. nil = non ce ne sono.
    func quadro(a t: Double) -> Int? { quadri.isEmpty ? nil : quadri.lastIndex { $0.da <= t } ?? 0 }
    /// La frase che si sente a `t`: resta fino all'inizio di quella dopo.
    func frase(a t: Double) -> Int? { frasi.isEmpty ? nil : frasi.lastIndex { $0.da <= t } ?? 0 }
    /// Da 0 a 1: quanto e' gia' entrata la figura di adesso sopra quella di prima.
    func entrata(a t: Double) -> Double {
        guard let i = quadro(a: t), i > 0 else { return 1 }
        return min(1, max(0, (t - quadri[i].da) / Self.dissolvenza))
    }
    /// Da 0 a 1: a che punto e' la figura di adesso, per il movimento lento.
    func avanti(a t: Double) -> Double {
        guard let i = quadro(a: t), quadri[i].a > quadri[i].da else { return 0 }
        return min(1, max(0, (t - quadri[i].da) / (quadri[i].a - quadri[i].da)))
    }
    /// La frase di adesso spezzata in due: quello che e' gia' stato detto (compresa la parola di adesso) e quello che manca.
    func detto(a t: Double) -> (prima: String, dopo: String) {
        guard let i = frase(a: t) else { return ("", "") }
        let f = frasi[i]
        var fin = f.testo.startIndex
        for p in f.parole where p.da <= t {
            guard let r = f.testo.range(of: p.testo, range: fin..<f.testo.endIndex) else { continue }
            fin = r.upperBound
        }
        return (String(f.testo[..<fin]), String(f.testo[fin...]))
    }
    /// Dove andare per vedere bene una figura: appena finita di entrare.
    func istante(di id: String) -> Double? { quadri.first { $0.id == id }.map { min($0.da + Self.dissolvenza, max($0.da, $0.a - 0.05)) } }
    /// "0:07"
    static func orologio(_ t: Double) -> String { let s = max(0, Int(t)); return "\(s / 60):" + (s % 60 < 10 ? "0" : "") + "\(s % 60)" }
}

/// Il tasto grande in fondo all'Editor: uno solo, quello che serve adesso.
enum TastoVideo: Equatable, Sendable {
    case aspetta, fallo, pubblica, condividi, apri
    static func adesso(lavora: Bool, pronto: Bool, file: Bool, suYouTube: Bool, collegato: Bool) -> TastoVideo {
        if suYouTube { return .apri }
        if lavora { return .aspetta }
        return pronto && file ? (collegato ? .pubblica : .condividi) : .fallo
    }
}
