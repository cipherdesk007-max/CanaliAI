import Foundation

/// Il disegnatore si e' fermato perche' il telefono era ancora caldo dopo una lunga attesa: queste sono le figure fatte, le prime dell'elenco. Vanno tenute.
struct FermatoDalCaldo: LocalizedError {
    let foto: [Data]
    var errorDescription: String? { "Il telefono era ancora caldo dopo una lunga attesa: ho disegnato solo le figure piu' importanti." }
}

/// Un disegno dell'AI che in un video manca, e perche'. Sta nel lavoro del video: la scheda lo dice e lo fa rifare a telefono fresco.
struct DisegnoSaltato: Codable, Hashable, Sendable {
    enum Genere: String, Codable, Sendable { case figura, tondo, posto }
    enum Perche: String, Codable, Sendable {
        case caldo, memoria, riuscita, guasto
        /// Com'e' scritto nel rapporto: parole fisse, senza dire quale disegno.
        var dice: String {
            switch self {
            case .caldo: "telefono caldo"
            case .memoria: "memoria poca"
            case .riuscita: "venuto male"
            case .guasto: "errore del disegnatore"
            }
        }
        static func di(_ e: Error) -> Perche { e.localizedDescription.lowercased().contains("memoria") ? .memoria : .guasto }
    }
    var cosa: String, genere: Genere, perche: Perche

    /// Quelli che mancano ancora: l'ultimo motivo vale, e chi intanto e' stato disegnato si toglie. `tonde`: le figure gia' in 3D; `posti`: i nomi dei posti con lo sfondo disegnato.
    static func restano(_ tutti: [DisegnoSaltato], disegnate: Set<String>, tonde: Set<String>, posti: Set<String>) -> [DisegnoSaltato]? {
        var out: [DisegnoSaltato] = []
        for s in tutti {
            out.removeAll { $0.cosa == s.cosa && $0.genere == s.genere }
            switch s.genere {
            case .figura: if disegnate.contains(s.cosa) || tonde.contains(s.cosa) { continue }
            case .tondo: if tonde.contains(s.cosa) || !disegnate.contains(s.cosa) { continue }      // senza figura non c'e' niente da fare in 3D
            case .posto: if posti.contains(s.cosa) { continue }
            }
            out.append(s)
        }
        return out.isEmpty ? nil : out
    }
    /// Per la scheda e la chat. nil = non manca niente.
    static func frase(_ l: [DisegnoSaltato]?) -> String? {
        guard let l, !l.isEmpty else { return nil }
        func gruppo(_ p: Perche) -> String? {
            let n = l.filter { $0.perche == p }.map { $0.cosa + ($0.genere == .tondo ? " in 3D" : $0.genere == .posto ? " (sfondo)" : "") }
            guard !n.isEmpty else { return nil }
            let motivo: String
            switch p {
            case .caldo: motivo = "il telefono era ancora caldo dopo una lunga attesa"
            case .memoria: motivo = "la memoria libera non bastava"
            case .riuscita: motivo = "il disegno non è venuto bene"
            case .guasto: motivo = "il disegnatore si è fermato"
            }
            return n.joined(separator: ", ") + " (" + motivo + ")"
        }
        return "Disegni saltati: " + [Perche.caldo, .memoria, .riuscita, .guasto].compactMap(gruppo).joined(separator: "; ") + "."
    }
    /// Che cosa si vede al loro posto, guardando quello che c'e' davvero nel video. Le foto libere sono dei video di prima: adesso un disegno saltato non diventa una foto.
    static func alPosto(_ l: [DisegnoSaltato]?, creati: [SoggettoCreato]) -> String {
        guard let l, !l.isEmpty else { return "" }
        let foto = l.filter { s in s.genere == .figura && creati.contains { $0.nome == s.cosa && $0.via == .foto && !$0.generata } }.map(\.cosa)
        var out: [String] = []
        if !foto.isEmpty { out.append("Al posto di \(foto.joined(separator: ", ")) c'è una foto.") }
        if l.contains(where: { $0.genere == .figura && !foto.contains($0.cosa) }) { out.append("Il video è fatto con le altre figure.") }
        if l.contains(where: { $0.genere == .tondo }) { out.append("Le figure senza 3D restano disegni piatti.") }
        if l.contains(where: { $0.genere == .posto }) { out.append("Gli sfondi li fa il motore.") }
        return out.joined(separator: " ")
    }
}

extension Giro.Lavoro {
    /// Aggiunge quelli appena saltati e toglie quelli che intanto ci sono.
    mutating func segnaSaltati(_ nuovi: [DisegnoSaltato]) {
        let c = Array((creati ?? [:]).values).filter { $0.generata }
        saltati = DisegnoSaltato.restano((saltati ?? []) + nuovi, disegnate: Set(c.map(\.nome)), tonde: Set(c.filter { $0.via == .macchie }.map(\.nome)),
                                         posti: Set((posti?.voci ?? [:]).values.filter { $0.immagine != nil }.map(\.dice)))
    }
}
