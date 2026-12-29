import Foundation
/// Il testo per far disegnare un posto. Vale per qualsiasi argomento: solo le parole del contratto (tipo, ora, materia, nome inglese), niente scritto per un posto solo.
/// Sempre in positivo: nominare quello che non si vuole lo fa comparire.
struct Posto: Codable { var id: String, tipo: String, ora: String, materia: String, inglese: String }
enum Fondale {
    static let largo = 448, alto = 672
    private static let terra = ["sabbia": "sand", "erba": "grass", "roccia": "rocky ground", "neve": "snow", "terriccio": "earth", "asfalto": "concrete floor", "legno": "wooden floor", "piastrelle": "tiled floor", "acqua": "water surface"]
    /// Che cosa c'e' in basso, dove staranno le figure.
    static func sotto(_ p: Posto) -> String {
        let m = terra[p.materia] ?? "ground"
        switch p.tipo {
        case "terra": return "open flat clear \(m) across the whole lower half of the picture"
        case "acqua": return "open water across the whole lower half of the picture"
        case "sottacqua": return "open flat \(m) seabed across the lower third of the picture, clear blue water above"
        case "stanza": return "wide empty \(m) across the whole lower half of the picture"
        default: return "wide open space in the middle of the picture"        // cielo, spazio, dentro: non c'e' un pavimento
        }
    }
    static func luce(_ p: Posto) -> String {
        if p.tipo == "stanza" { return p.ora == "notte" ? "warm lamp light" : p.ora == "tramonto" ? "golden light through a window" : "bright daylight through a window" }
        if ["spazio", "dentro"].contains(p.tipo) { return "glowing colorful light" }
        return p.ora == "notte" ? "blue moonlight" : p.ora == "tramonto" ? "golden sunset light" : "bright daylight"
    }
    /// Lo stile delle figure senza la parte sul fondo bianco: "Polished 3D render, smooth detailed materials, rich natural colors".
    static let stile = FiguraGenerata.stile.components(separatedBy: ", plain blank")[0]
    static func luogo(_ p: Posto) -> String { p.tipo == "dentro" ? "the inside of a huge \(p.inglese), seen from within" : p.inglese }
    private static func orizzonte(_ p: Posto) -> String { ["terra", "acqua"].contains(p.tipo) ? ", horizon slightly above the middle" : "" }
    /// A: lo stesso stile 3D delle figure, prima il posto poi com'e' messo il quadro.
    static func a(_ p: Posto) -> String {
        let capo = p.tipo == "dentro" ? "View of \(luogo(p))" : p.tipo == "stanza" ? "An empty spacious \(p.inglese)" : "A vast deserted \(p.inglese)"
        return "\(capo), \(luce(p)), \(sotto(p))\(orizzonte(p)), deep perspective with far away details. \(stile), vertical composition."
    }
    /// B: come una ripresa di cinema: la macchina bassa, tre distanze, aria in mezzo.
    static func b(_ p: Posto) -> String {
        "Cinematic wide-angle establishing shot of \(luogo(p)), low camera, \(luce(p))\(orizzonte(p)). Foreground: \(sotto(p)). Middle and far distance: rich detail fading into atmospheric haze. Volumetric light, vivid saturated colors, sharp realistic textures, film still."
    }
    /// C: le tre distanze e la macchina bassa di B con lo stile 3D pulito di A: "film still" e la nebbia di B avevano portato grana, bianchi bruciati e una sagoma di persona.
    static func c(_ p: Posto) -> String {
        let capo = p.tipo == "dentro" ? "Wide view of \(luogo(p))" : p.tipo == "stanza" ? "Wide view of an empty spacious \(p.inglese)" : "Wide view of a vast deserted \(p.inglese)"
        return "\(capo), low camera, \(luce(p))\(orizzonte(p)). Foreground: \(sotto(p)). Middle and far distance: rich crisp detail in clear air. \(stile), vivid saturated colors, vertical composition."
    }
}
