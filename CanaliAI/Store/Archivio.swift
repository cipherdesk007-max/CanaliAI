import Foundation

/// canaliai.json: canali, copioni, piano e statistiche. L'UNICO posto che lo legge. Un pezzo rovinato (o scritto da una versione piu' nuova)
/// non fa perdere il resto. Mettere da parte l'originale e rimettere la copia di riserva e' compito di Migrazione.
struct Archivio: Codable {
    var channels: [Channel] = []
    var projects: [VideoProject] = []

    private struct Largo: Decodable { var channels: [Tollerante<Channel>]?; var projects: [Tollerante<VideoProject>]? }

    /// Si legge tutto, senza perdere niente?
    static func leggibile(_ d: Data) -> Bool { (try? JSONDecoder().decode(Archivio.self, from: d)) != nil }
    /// Un elemento alla volta: quelli rovinati si saltano e si contano.
    static func leggi(_ d: Data) -> (dati: Archivio, canali: Int, video: Int) {
        if let a = try? JSONDecoder().decode(Archivio.self, from: d) { return (a, 0, 0) }
        let l = try? JSONDecoder().decode(Largo.self, from: d), c = l?.channels ?? [], v = l?.projects ?? []
        let a = Archivio(channels: c.compactMap(\.valore), projects: v.compactMap(\.valore))
        return (a, c.count - a.channels.count, v.count - a.projects.count)
    }
    /// Quanti canali e video si salvano da un elenco rovinato.
    static func salvabili(_ d: Data) -> Int { let x = leggi(d).dati; return x.channels.count + x.projects.count }

    struct Letto {
        var dati = Archivio()
        /// false = salvarci sopra cancellerebbe qualcosa: finche' l'app resta aperta non si scrive.
        var siSalva = true
        var avviso: String? = nil
    }
    /// `recupera`: mette da parte l'originale e, se non si salva niente, rimette la copia di riserva. Dice se l'originale e' al sicuro.
    static func apri(_ file: URL, recupera: () -> Bool) -> Letto {
        let prima = try? Data(contentsOf: file), salvo = prima.map(leggibile) == true || recupera()
        let mai = "fino ad allora non salvo niente, cosi' non si perdono."
        guard let d = (try? Data(contentsOf: file)) ?? prima else {
            return FileManager.default.fileExists(atPath: file.path) ? Letto(siSalva: false, avviso: "Adesso non riesco a leggere i tuoi canali. Chiudi l'app e riaprila: \(mai)") : Letto()
        }
        let x = leggi(d)
        let persi = [x.canali > 0 ? "\(x.canali) canali" : nil, x.video > 0 ? "\(x.video) video" : nil].compactMap { $0 }.joined(separator: " e ")
        let cosa = persi.isEmpty ? leggibile(d) ? nil : "Il file dei canali e' rovinato, o l'ha scritto una versione piu' nuova dell'app." : "Non riesco a leggere \(persi): il resto c'e' tutto."
        guard salvo else { return Letto(dati: x.dati, siSalva: false, avviso: [cosa, "Non riesco nemmeno a farne una copia (spazio finito?). Libera spazio e riapri l'app: \(mai)"].compactMap { $0 }.joined(separator: " ")) }
        return Letto(dati: x.dati, avviso: cosa.map { $0 + " L'originale e' in File, con un nome che comincia per canaliai-rotto." })
    }

    /// Dalla copia torna solo quello che manca. Un canale ricollegato nel frattempo ha un altro numero: i suoi video vecchi passano a lui.
    static func unisci(_ ora: Archivio, copia: Archivio) -> Archivio {
        var out = ora, altri: [UUID: UUID] = [:]
        for c in copia.channels where !ora.channels.contains(where: { $0.id == c.id }) {
            if !c.youtubeChannelId.isEmpty, let g = ora.channels.first(where: { $0.youtubeChannelId == c.youtubeChannelId }) { altri[c.id] = g.id } else { out.channels.append(c) }
        }
        for var p in copia.projects where !ora.projects.contains(where: { $0.id == p.id }) {
            p.channelId = altri[p.channelId] ?? p.channelId
            out.projects.append(p)
        }
        return out
    }
}
