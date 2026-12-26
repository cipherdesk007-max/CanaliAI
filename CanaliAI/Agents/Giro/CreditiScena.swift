import Foundation

/// Un pezzo 3D fatto da altri dentro un costruttore (catalogo.json). `eventi`: si vede solo quando succedono questi; vuoto = si vede sempre.
struct CreditoPezzo: Codable, Hashable, Sendable {
    var id: String, titolo: String, autore: String, licenza: String, archivio: String, pagina: String, eventi: [String]
    /// nil = licenza che non sappiamo citare: la prova del catalogo la ferma prima della consegna.
    var credito: CreditoImmagine? {
        LicenzaImmagine(licenza).map { CreditoImmagine(id: id, titolo: titolo, autore: autore, licenza: $0, archivio: archivio, pagina: pagina) }
    }
}
extension Catalogo {
    /// Quello che va citato nella descrizione di questo video.
    func crediti(_ s: Scena) -> [CreditoImmagine] {
        var fatti: [String: Set<String>] = [:]
        for m in s.immagini { for (p, e) in [(m.parte, m.evento)] + m.insieme.map({ ($0.parte, $0.evento) }) { fatti[String(p.prefix { $0 != "." }), default: []].insert(e) } }
        var out: [CreditoImmagine] = []
        for (n, eventi) in fatti.sorted(by: { $0.key < $1.key }) {
            for c in s.soggetti[n].flatMap({ costruttori[$0.costruttore]?.crediti }) ?? [] where c.eventi.isEmpty || !eventi.isDisjoint(with: c.eventi) {
                if let x = c.credito, !out.contains(x) { out.append(x) }
            }
        }
        return out
    }
    /// Per la pagina "Crediti e licenze".
    var tuttiICrediti: [CreditoImmagine] {
        costruttori.sorted { $0.key < $1.key }.flatMap { $0.value.crediti ?? [] }.compactMap(\.credito).reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
}
