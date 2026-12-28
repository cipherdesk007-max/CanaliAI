import Foundation

/// I caricamenti lasciati a meta'. Google tiene aperta la "sessione" di un caricamento per qualche giorno: se l'app viene chiusa,
/// si chiede a che punto era e si riparte da li'. Se il video era gia' arrivato tutto, si prende il suo ID: mai due copie sul canale.
enum RipresaCaricamento {
    struct Sessione: Codable, Equatable { var url: URL; var impronta: String; var testi: String; var quando: Date }
    static let giorni = 6.0
    private static let chiave = "caricamenti.aperti"

    private static var tutte: [String: Sessione] {
        get { UserDefaults.standard.data(forKey: chiave).flatMap { try? JSONDecoder().decode([String: Sessione].self, from: $0) } ?? [:] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: chiave) }
    }
    /// Cambia se il file viene rifatto: allora si carica da capo.
    static func impronta(_ file: URL) -> String {
        let a = try? FileManager.default.attributesOfItem(atPath: file.path)
        return "\((a?[.size] as? NSNumber)?.intValue ?? 0)-\(Int((a?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0))"
    }
    static func trova(_ id: UUID, file: URL, adesso: Date = Date()) -> Sessione? {
        guard let s = tutte[id.uuidString], s.impronta == impronta(file), adesso.timeIntervalSince(s.quando) < giorni * 86_400 else { return nil }
        return s
    }
    static func segna(_ id: UUID, url: URL, file: URL, testi: String) { tutte[id.uuidString] = Sessione(url: url, impronta: impronta(file), testi: testi, quando: Date()) }
    static func dimentica(_ id: UUID) { tutte[id.uuidString] = nil }
    /// Google la tiene ancora aperta: dopo qualche giorno non e' piu' un caricamento in corso.
    static func aperto(_ id: UUID, adesso: Date = Date()) -> Bool { tutte[id.uuidString].map { adesso.timeIntervalSince($0.quando) < giorni * 86_400 } ?? false }
    /// All'avvio: restano solo quelle di video ancora da caricare.
    static func pulisci(tieni: Set<UUID>, adesso: Date = Date()) {
        tutte = tutte.filter { k, s in UUID(uuidString: k).map { tieni.contains($0) } == true && adesso.timeIntervalSince(s.quando) < giorni * 86_400 }
    }

    enum Punto: Equatable { case fatto(String), da(Int), scaduta, riprova }
    /// Cosa vuol dire la risposta di YouTube a "dove eri arrivato?".
    static func punto(_ codice: Int, range: String?, corpo: Data) -> Punto {
        switch codice {
        case 200..<300:
            guard let id = ((try? JSONSerialization.jsonObject(with: corpo)) as? [String: Any])?["id"] as? String else { return .riprova }
            return .fatto(id)
        case 308: return .da(range.flatMap { $0.split(separator: "-").last }.flatMap { Int($0) }.map { $0 + 1 } ?? 0)
        case 404, 410: return .scaduta
        default: return .riprova
        }
    }
}
