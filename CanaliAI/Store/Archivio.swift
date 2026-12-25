import Foundation

/// canaliai.json: canali, copioni, piano e statistiche. Un pezzo rovinato (o scritto da una versione piu' nuova) non fa perdere il resto,
/// e l'originale si mette da parte prima che l'app ci salvi sopra.
struct Archivio: Codable {
    var channels: [Channel] = []
    var projects: [VideoProject] = []

    private struct Largo: Decodable { var channels: [Tollerante<Channel>]; var projects: [Tollerante<VideoProject>] }
    struct Letto { var dati = Archivio(); var siSalva = true; var avviso: String? = nil }

    static func leggi(_ file: URL) -> Letto {
        guard FileManager.default.fileExists(atPath: file.path) else { return Letto() }
        let mai = "fino ad allora non salvo niente, cosi' non si perdono."
        guard let d = try? Data(contentsOf: file) else {
            return Letto(siSalva: false, avviso: "Adesso non riesco a leggere i tuoi canali. Chiudi l'app e riaprila: \(mai)")
        }
        if let a = try? JSONDecoder().decode(Archivio.self, from: d) { return Letto(dati: a) }
        let copia = metti(d, daParte: file), dove = copia.map { " L'originale e' in File, con il nome \($0)." } ?? ""
        guard let l = try? JSONDecoder().decode(Largo.self, from: d) else {
            return Letto(siSalva: false, avviso: "Il file dei canali e' rovinato, o l'ha scritto una versione piu' nuova dell'app: aggiornala. I tuoi dati sono ancora li': \(mai)" + dove)
        }
        let a = Archivio(channels: l.channels.compactMap(\.valore), projects: l.projects.compactMap(\.valore))
        let c = l.channels.count - a.channels.count, v = l.projects.count - a.projects.count
        let persi = [c > 0 ? "\(c) canali" : nil, v > 0 ? "\(v) video" : nil].compactMap { $0 }.joined(separator: " e ")
        // senza la copia al sicuro non si scrive sopra
        guard copia != nil else { return Letto(dati: a, siSalva: false, avviso: "Non riesco a leggere \(persi) e nemmeno a farne una copia (spazio finito?). Libera spazio e riapri l'app: \(mai)") }
        return Letto(dati: a, avviso: "Non riesco a leggere \(persi): il resto c'e' tutto." + dove)
    }

    /// "canaliai.rotta.json"; se ce n'e' gia' una diversa resta anche quella. nil = la copia non e' riuscita.
    private static func metti(_ d: Data, daParte file: URL) -> String? {
        let cartella = file.deletingLastPathComponent(), base = file.deletingPathExtension().lastPathComponent
        for n in 0..<200 {
            let nome = "\(base).rotta\(n == 0 ? "" : "-\(n)").json", u = cartella.appendingPathComponent(nome)
            if let gia = try? Data(contentsOf: u) { if gia == d { return nome }; continue }
            if FileManager.default.fileExists(atPath: u.path) { continue }
            return (try? d.write(to: u, options: .atomic)) != nil && (try? Data(contentsOf: u)) == d ? nome : nil
        }
        return nil
    }
}
