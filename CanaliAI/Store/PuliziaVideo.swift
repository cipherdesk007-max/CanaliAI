import Foundation

/// Finito un video si toglie quello che e' servito solo per farlo. Ogni video ha la SUA cartella di lavoro, quindi non si tocca niente di altri.
/// Restano video, copertina, sottotitoli, copione, fonti e licenze (sono nel progetto e nelle cartelle del canale).
/// Prima si sposta tutto in un cestino col nome del video, poi si cancella: se l'app si chiude a meta', al giro dopo si finisce.
struct PuliziaVideo {
    /// Quello che serve sapere del video prima di toccare un file.
    struct Stato {
        var finito = false            // girato o gia' su YouTube
        var file: URL?
        /// Si apre e si legge davvero (lo dice AVFoundation; nelle prove una funzione finta).
        var leggibile = false
        var inCorrezione = false      // qualcuno lo sta riscrivendo o rigirando
        var inCaricamento = false
        var alMac = false
    }
    struct Esito: Equatable { var byte: Int64 = 0; var file = 0; var rimasti = 0; var perche: String? = nil }

    var videos: URL
    /// Documents/../Caches/LavoroVideo
    var lavoro: URL
    var fm = FileManager.default

    static let tettoVideo: Int64 = 300_000_000, tettoFile: Int64 = 80_000_000

    static func perche(_ s: Stato) -> String? {
        if !s.finito { return "il video non e' finito" }
        if s.inCorrezione { return "lo stai correggendo" }
        if s.inCaricamento { return "lo sto caricando su YouTube" }
        if s.alMac { return "ci sta lavorando il Mac" }
        if s.file == nil || !s.leggibile { return "il file del video non si legge" }
        return nil
    }

    func cartella(_ id: UUID) -> URL { lavoro.appendingPathComponent(id.uuidString, isDirectory: true) }
    func nomi(_ id: UUID) -> [String] { (try? fm.contentsOfDirectory(atPath: cartella(id).path)) ?? [] }
    private func cestino(_ id: UUID) -> URL { lavoro.appendingPathComponent(id.uuidString + ".via", isDirectory: true) }

    /// Mette un file scaricato nella cartella del suo video. Serve la licenza (la controlla chi lo ha trovato: v3-qualita, LicenzaImmagine)
    /// e il contenuto deve essere quello che dice di essere. nil = messo; altrimenti perche' no.
    func metti(_ d: Data, nome: String, licenza: String?, video id: UUID) -> String? {
        guard let l = licenza, !l.trimmingCharacters(in: .whitespaces).isEmpty else { return "licenza non verificata" }
        let est = (nome as NSString).pathExtension.lowercased()
        guard nome == (nome as NSString).lastPathComponent, !nome.hasPrefix("."), nome.count <= 120, Self.tipo(d).contains(est) else { return "tipo di file non permesso" }
        guard Int64(d.count) <= Self.tettoFile, peso(cartella(id)) + Int64(d.count) <= Self.tettoVideo else { return "troppo pesante" }
        do {
            try fm.createDirectory(at: cartella(id), withIntermediateDirectories: true)
            try d.write(to: cartella(id).appendingPathComponent(nome), options: .atomic)
            return nil
        } catch { return "non c'e' spazio" }
    }
    /// Dai primi byte, non dal nome: niente pagine, archivi o programmi travestiti.
    static func tipo(_ d: Data) -> Set<String> {
        let b = [UInt8](d.prefix(16))
        func c(_ x: [UInt8], _ da: Int = 0) -> Bool { b.count >= da + x.count && Array(b[da..<(da + x.count)]) == x }
        if c([0xFF, 0xD8, 0xFF]) { return ["jpg", "jpeg"] }
        if c([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return ["png"] }
        if c(Array("RIFF".utf8)), c(Array("WEBP".utf8), 8) { return ["webp"] }
        if c(Array("RIFF".utf8)), c(Array("WAVE".utf8), 8) { return ["wav"] }
        if c(Array("ftyp".utf8), 4) { return ["mp4", "mov", "m4v", "m4a", "heic"] }
        if c([0x1A, 0x45, 0xDF, 0xA3]) { return ["webm"] }
        return []
    }

    /// Toglie la cartella di lavoro, i pezzi del rendering di questo video e gli `altri` file dati da chi li ha scaricati.
    /// Mai il video, la copertina o un file fuori dalle due cartelle (`altri` deve stare sotto Caches).
    func pulisci(_ id: UUID, _ s: Stato, tieni: Set<String> = [], altri: [URL] = []) -> Esito {
        if let p = Self.perche(s) { return Esito(perche: p) }
        var e = svuotaCestino(id)
        let radice = lavoro.deletingLastPathComponent().standardizedFileURL.path + "/", nomeVideo = s.file?.lastPathComponent
        var via: [URL] = []
        // `tieni`: quello che le scene usano ancora resta al suo posto, se ne va il resto
        if tieni.isDisjoint(with: nomi(id)) { if fm.fileExists(atPath: cartella(id).path) { via.append(cartella(id)) } }
        else { via += nomi(id).filter { !tieni.contains($0) }.map { cartella(id).appendingPathComponent($0) } }
        via += ((try? fm.contentsOfDirectory(atPath: videos.path)) ?? []).filter { n in
            n.hasPrefix(id.uuidString) && n != nomeVideo && !tieni.contains(n) && n.range(of: #"^[0-9A-Fa-f-]{36}\.(?:video\.mp4|caf|m4a|music\.tmp)$"#, options: .regularExpression) != nil
        }.map { videos.appendingPathComponent($0) }
        via += altri.filter { $0.standardizedFileURL.path.hasPrefix(radice) && !tieni.contains($0.lastPathComponent) && fm.fileExists(atPath: $0.path) }
        guard !via.isEmpty else { return e }
        try? fm.createDirectory(at: cestino(id), withIntermediateDirectories: true)
        for (i, u) in via.enumerated() {
            // spostare e' un attimo solo: o e' ancora al suo posto o e' nel cestino, mai a meta'
            do { try fm.moveItem(at: u, to: cestino(id).appendingPathComponent("\(i)-\(UUID().uuidString.prefix(6))-\(u.lastPathComponent)")) } catch { e.rimasti += 1 }
        }
        let t = svuotaCestino(id)
        e.byte += t.byte; e.file += t.file; e.rimasti += t.rimasti
        return e
    }
    private func svuotaCestino(_ id: UUID) -> Esito { svuota(cestino(id)) }
    private func svuota(_ c: URL) -> Esito {
        guard fm.fileExists(atPath: c.path) else { return Esito() }
        let b = peso(c), n = quanti(c)
        do { try fm.removeItem(at: c); return Esito(byte: b, file: n) } catch { return Esito(byte: b - peso(c), file: n - quanti(c), rimasti: quanti(c)) }
    }
    /// All'avvio: cestini lasciati a meta', e cartelle di video che non ci sono piu'. Le cartelle dei video ancora da finire restano.
    func finisci(video vivi: Set<UUID>, elencoLetto: Bool) -> Esito {
        var e = Esito()
        for n in (try? fm.contentsOfDirectory(atPath: lavoro.path)) ?? [] {
            let id = UUID(uuidString: String(n.prefix(36)))
            guard let id, n == id.uuidString + ".via" || (n == id.uuidString && elencoLetto && !vivi.contains(id)) else { continue }
            let t = svuota(lavoro.appendingPathComponent(n)); e.byte += t.byte; e.file += t.file; e.rimasti += t.rimasti
        }
        return e
    }

    private func foglie(_ u: URL) -> [URL] {
        var d: ObjCBool = false
        guard fm.fileExists(atPath: u.path, isDirectory: &d) else { return [] }
        if !d.boolValue { return [u] }
        return (fm.enumerator(at: u, includingPropertiesForKeys: [.isRegularFileKey]) ?? FileManager.DirectoryEnumerator()).compactMap { $0 as? URL }.filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
    }
    private func peso(_ u: URL) -> Int64 { foglie(u).reduce(0) { $0 + (((try? fm.attributesOfItem(atPath: $1.path))?[.size] as? NSNumber)?.int64Value ?? 0) } }
    private func quanti(_ u: URL) -> Int { foglie(u).count }

    static func dillo(_ e: Esito) -> String? {
        guard e.byte > 0 else { return nil }
        return "Ho tolto \(e.file) file di lavoro e liberato \(leggibile(e.byte)): restano video, copertina, copione, sottotitoli e fonti."
    }
    static func leggibile(_ b: Int64) -> String { b >= 1_000_000 ? String(format: "%.1f MB", Double(b) / 1e6).replacingOccurrences(of: ".", with: ",") : "\(max(1, b / 1000)) KB" }
}
