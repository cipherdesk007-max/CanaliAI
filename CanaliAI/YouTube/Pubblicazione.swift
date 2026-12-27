import Foundation

/// Cosa c'e' da guardare in un video prima di metterlo su YouTube. Qui si elencano i motivi; chi decide e' solo Regia.decidi.
enum Pubblicazione {
    /// PROGETTO 3.1 bis: il pilota automatico non pubblica da solo gli Short spiegati finche' P1 e i falsi (al massimo 1 copione su 20, letti alla cieca) non passano. Poi: true.
    static let giroProvato = false

    enum Motivo: Equatable {
        case modello, bocciato, fantasia, immagini, fatti, semplici, delicato, creato, inProva, aMano
        var testo: String {
            switch self {
            case .modello: "il testo e' quello fisso di prova, non un copione vero"
            case .bocciato: "gli hai messo il pollice in giu'"
            case .fantasia: "e' una storia o un'ipotesi di fantasia"
            case .immagini: "contiene immagini scelte da te"
            case .fatti: "i fatti non sono stati controllati"
            case .semplici: "alcune immagini sono semplici e non fanno vedere la cosa mentre succede"
            case .delicato: "parla di salute, soldi, legge o politica: lo guardi sempre tu"
            case .creato: "un soggetto l'ho creato apposta e non l'hai ancora guardato"
            case .inProva: "e' uno Short spiegato: finche' non e' misurato che dice sempre il vero, lo guardi tu e tocchi Pubblica"
            case .aMano: "l'hai mandato tu al Mac e aspetta che lo pubblichi tu"
            }
        }
    }

    /// Quello che si sa dal video stesso, dal piu' importante. Una storia non ha fatti da controllare: basta dire che e' una storia.
    static func motivi(_ p: VideoProject) -> [Motivo] {
        var m: [Motivo] = []
        if ScriptParser.isTemplateScript(p.shots.map(\.narration)) { m.append(.modello) }
        if p.voto == -1 { m.append(.bocciato) }
        if p.fiction == true { m.append(.fantasia) }
        if p.shots.contains(where: { $0.media != nil }) { m.append(.immagini) }
        if p.immaginiSemplici == true { m.append(.semplici) }
        if p.creato == true { m.append(.creato) }
        if p.factsChecked != true, p.fiction != true { m.append(.fatti) }
        if p.fiction != true, Fiducia.delicata(p.topic) != nil { m.append(.delicato) }
        if p.giro == true, !giroProvato, m.isEmpty { m.append(.inProva) }
        if p.soloAMano == true { m.append(.aMano) }
        return m
    }
    static func daGuardare(_ p: VideoProject) -> Motivo? { motivi(p).first }

    /// Per l'Editor. nil = niente da dire.
    static func consiglio(_ p: VideoProject) -> String? {
        switch daGuardare(p) {
        case nil: nil
        case .fatti?: "I fatti di questo video non sono stati controllati: leggi il testo prima di caricarlo. L'autopilota non lo carica da solo."
        case .modello?: "Il testo e' quello fisso di prova: riscrivilo prima di caricarlo."
        case let m?: "L'autopilota non lo carica da solo: \(m.testo). Se ti piace, caricalo tu."
        }
    }
}
