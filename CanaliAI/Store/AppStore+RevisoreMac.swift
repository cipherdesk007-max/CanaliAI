import Foundation

/// Che cosa ha trovato il Mac in una scheda. `prima`: la frase o la figura com'era, cosi' un'osservazione su una cosa gia' cambiata sparisce da sola.
struct RiletturaMac: Codable, Sendable {
    struct Voce: Codable, Sendable { var rilievo: RilievoMac, prima: String }
    var scena: String, voci: [Voce]
    static let file = "revisore.json"

    /// Figura -> che cosa non va.
    var figure: [String: String] { Dictionary(voci.filter { $0.rilievo.tipo == "figura" }.map { ($0.rilievo.dove, $0.rilievo.problema) }) { a, _ in a } }
    /// Quelle che valgono ancora per questa frase e la sua figura.
    func su(_ f: Scena.Frase, _ m: Scena.Immagine) -> [RilievoMac] {
        voci.filter { ($0.rilievo.dove == f.id && $0.prima == f.testo) || ($0.rilievo.dove == m.id && $0.prima == m.dopo) }.map(\.rilievo)
    }
}

/// La seconda AI: mentre l'iPhone disegna le figure, il Mac collegato rilegge la scheda. Senza Mac, o se non risponde in tempo, si va avanti da soli.
/// Le frasi non le cambia nessuno al posto tuo: la correzione si propone nella scheda. Per le figure inventate vale come un difetto visto dal regista.
@MainActor
extension AppStore {
    nonisolated static func perIlRevisore(_ l: Giro.Lavoro, _ s: Scena) -> MacLavoro.Revisione {
        MacLavoro.Revisione(domanda: String(l.domanda.prefix(500)), secondi: MacRevisore.tetto, frasi: s.frasi.prefix(40).filter { !$0.testo.isEmpty }.map { f in
            .init(id: f.id, testo: String(f.testo.prefix(600)), figure: f.immagini.prefix(8).filter { !$0.dopo.isEmpty }.map { m in
                .init(id: m.id, mostra: String("\(m.dopo) (\(Compilatore.nome(piano: m.vista.piano)))".prefix(200)))
            })
        })
    }

    /// nil = il Mac non c'e', non ha risposto, o questa scena l'ha gia' riletta.
    func rileggeIlMac(_ c: CartellaGiro) async -> RiletturaMac? {
        guard let l = c.lavoro, let s = l.scena, let j = try? s.json() else { return nil }
        let i = CartellaGiro.impronta(j)
        if c.leggi(RiletturaMac.self, RiletturaMac.file)?.scena == i { return nil }
        guard let r = await MacStudio.shared.rileggi(Self.perIlRevisore(l, s)) else { return nil }
        let prima = Dictionary(s.frasi.map { ($0.id, $0.testo) } + s.immagini.map { ($0.id, $0.dopo) }) { a, _ in a }
        let x = RiletturaMac(scena: i, voci: r.compactMap { v in prima[v.dove].map { .init(rilievo: v, prima: $0) } })
        try? c.scrivi(x, RiletturaMac.file)
        log("Revisore", x.voci.isEmpty ? "il Mac ha riletto la scheda: niente di grave" : "il Mac ha riletto la scheda: " + x.voci.map { "\($0.rilievo.dove): \($0.rilievo.problema)" }.joined(separator: "; "))
        return x
    }
}
