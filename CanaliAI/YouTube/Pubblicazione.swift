import Foundation

/// L'unico posto che decide se un video puo' andare su YouTube SENZA che una persona lo guardi (autopilota e video rimasti in attesa).
/// Quando lo chiedi tu (Editor, chat) si carica sempre: qui si spiega solo cosa conviene guardare prima.
enum Pubblicazione {
    enum Motivo: Equatable {
        case modello, bocciato, fantasia, immagini, fatti, aMano, simile(String)
        var testo: String {
            switch self {
            case .modello: "il testo e' quello fisso di prova, non un copione vero"
            case .bocciato: "gli hai messo il pollice in giu'"
            case .fantasia: "e' una storia o un'ipotesi di fantasia"
            case .immagini: "contiene immagini tue"
            case .fatti: "i fatti non sono stati controllati"
            case .aMano: "l'hai mandato tu al Mac e aspetta che lo pubblichi tu"
            case .simile(let s): s
            }
        }
    }

    /// Quello che si sa dal video stesso, senza confrontarlo con gli altri.
    static func daGuardare(_ p: VideoProject) -> Motivo? {
        if ScriptParser.isTemplateScript(p.shots.map(\.narration)) { return .modello }
        if p.voto == -1 { return .bocciato }
        if p.fiction == true { return .fantasia }
        if p.shots.contains(where: { $0.media != nil }) { return .immagini }
        if p.factsChecked != true { return .fatti }
        return p.soloAMano == true ? .aMano : nil
    }

    struct Decisione: Equatable {
        /// nil = si puo' caricare da solo.
        var fermo: Motivo?
        /// Si carica, ma vale la pena dirlo.
        var avviso: String?
        var daSolo: Bool { fermo == nil }
    }
    static func decidi(_ p: VideoProject, tutti: [VideoProject], adesso: Date = Date()) -> Decisione {
        if let m = daGuardare(p) { return Decisione(fermo: m) }
        let g = Originalita.valuta(p, tutti: tutti, adesso: adesso)
        if !g.daSolo { return Decisione(fermo: .simile(g.testo)) }
        return Decisione(avviso: g.livello > .bene ? g.testo : nil)
    }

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
