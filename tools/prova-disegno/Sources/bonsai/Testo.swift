import Foundation
enum FiguraGenerata {
    struct Descrizione: Hashable, Sendable { var cosa: String, inglese: String, dentro = false, aspetto = "", parti: [String] = [] }
    static let stile = "Polished 3D render, smooth detailed materials, rich natural colors, plain blank surfaces, soft even studio lighting, isolated on a pure white seamless background"
    static let intera = "the entire object centered and fully visible with white margin on every side, slight three-quarter view"
    static func testo(_ d: Descrizione, piu: String? = nil) -> String {
        ["A single \(d.inglese), \(intera)", piu, d.dentro ? "Cutaway view: the front half is cleanly sliced away to reveal the internal structure" : nil, d.aspetto.isEmpty ? nil : d.aspetto, stile]
            .compactMap { $0.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .")) } }.joined(separator: ". ") + "."
    }
}
