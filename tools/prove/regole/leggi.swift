import Foundation
@testable import App

/// Cosa ne capisce l'app, in una riga: "!" = non puo' valere, "AI" = la segue solo l'AI, "+AI" = una parte.
func descrivi(_ s: String) -> String {
    let r = RegolaLetta.leggi(s)
    if r.vietata != nil { return "!" }
    func o(_ s: some Sequence<Int>) -> String { let l = s.sorted(); return l.count > 3 && l.last! - l[0] == l.count - 1 ? "\(l[0])-\(l.last!)" : l.map(String.init).joined(separator: ",") }
    let c = r.controlli.map { c -> String in
        switch c {
        case .parole(let l): "parole " + l.joined(separator: "/")
        case .temi(let l): "temi " + l.joined(separator: "/")
        case .nonIniziare(let l): "nonIniziare " + l.joined(separator: "/")
        case .frase(let f, let d): "\(d.rawValue) \"\(f)\""
        case .durata(let a, let b, let l): "durata \(a.map(String.init) ?? "")-\(b.map(String.init) ?? "")\(l == nil ? "" : l! ? " lunghi" : " short")"
        case .parolePerFrase(let n): "frase \(n)"
        case .paroleGancio(let n, _): "gancio \(n)"
        case .paroleCartello(let n): "cartello \(n)"
        case .caratteriTitolo(let n): "titolo \(n)"
        case .hashtag(let n, _): "hashtag \(n)"
        case .domanda(let d): "domanda \(d.rawValue)"
        case .musica(let m): m ? "musica" : "senzaMusica"
        case .atmosfera(let m): "atmosfera \(m.rawValue)"
        case .look(let l): "look \(l.rawValue)"
        case .senzaLook(let l): "senzaLook " + l.map(\.rawValue).joined(separator: "/")
        case .colori(let a, let b): "colori" + (a.isEmpty ? "" : " " + a.map(\.rawValue).joined(separator: "/")) + (b.isEmpty ? "" : " no " + b.map(\.rawValue).joined(separator: "/"))
        case .ore(let h): "ore " + o(h)
        case .orari(let m): "orari " + m.sorted().map(PaginaRegole.ora).joined(separator: ",")
        case .figure(let f): f.rawValue
        case .passo(let x): "passo \(x)"
        case .senzaGiorni(let g): "senzaGiorni " + o(g)
        case .aSettimana(let n): "aSettimana \(n)"
        case .alGiorno(let n): "alGiorno \(n)"
        case .lingua(let l): "lingua \(l)"
        default: "\(c)"
        }
    }.joined(separator: " + ")
    return c.isEmpty ? "AI" : c + (r.anchAI ? " +AI" : "")
}
func comando(_ s: String) -> String {
    func d(_ x: ComandoRegole.Dove?) -> String { x.map { $0 == .tutti ? " [tutti]" : " [canale]" } ?? "" }
    switch ComandoRegole.leggi(s) {
    case nil: return "-"
    case .elenca?: return "elenca"
    case .aggiungi(let l, let x)?: return "+ " + l.joined(separator: " | ") + d(x)
    case .incerta(let r, let x)?: return "? " + r + d(x)
    case .togli(let q, let x)?: return "togli " + q + d(x)
    case .togliTutte?: return "togliTutte"
    case .riaccendi(let q, let x)?: return "riaccendi " + q + d(x)
    case .cambia(let a, let b)?: return "cambia \(a) -> \(b)"
    }
}

/// Il punto d'arrivo di una regola: che cosa ne capisce l'app, quali agenti la leggono, com'e' segnata su uno Short nuovo finito, che cosa dice la pagina Regole.
func arrivo(_ s: String) -> String {
    var l = LibroRegole(); l.aggiungi(s); let v = RegoleVive(l, canale: nil)
    var p = VideoProject(channelId: UUID(), topic: "Perché il cielo è blu?"); p.kind = .short; p.giro = true; p.youtubeTitle = "Perché il cielo è blu?"; p.tags = ["cielo", "luce", "aria", "sole", "colori"]
    p.shots = ["Perché il cielo è blu?", "La luce del sole contiene tutti i colori.", "Le molecole dell'aria deviano di più il blu.", "Così il blu arriva da ogni parte.", "Ecco perché vedi il cielo blu."].map { Shot(style: .reveal, narration: $0, duration: 9) }
    p.shots += v.chiusure(seme: 7).map { Shot(style: .reveal, narration: $0, duration: 2) }
    p.setLook(.neon, variant: 0, brand: nil); v.segni(&p)
    let t = v.tinteVolute, e = v.esiti(p, disegno: .init(tinta: t.si.first ?? "ciano", passo: v.passo)).first
    let chi = RegoleVive.Ruolo.allCases.filter { !v.per($0).dentro.isEmpty }.map(\.rawValue).joined(separator: ",")
    return [s, descrivi(s), chi.isEmpty ? "nessuno" : chi, e.map { PaginaRegole.stato($0) + ($0.nota.map { ": " + $0 } ?? "") } ?? "non riguarda uno Short", PaginaRegole.chi(s).testo].joined(separator: " | ")
}
