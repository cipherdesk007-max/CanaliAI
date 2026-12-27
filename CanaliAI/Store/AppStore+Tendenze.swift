import Foundation

/// Lo studio delle tendenze di ogni canale: una volta al giorno, solo dall'API ufficiale. Costa al massimo 3 ricerche e 3 unita' al giorno per canale.
/// Si salva il riassunto (conti, parole) e i titoli dei primi 10, per 30 giorni al massimo: sono dati di altri.
struct TendenzeLette: Codable {
    var date: Date
    var videos: [YouTubeAPI.TopVideo]
    var studio: StudioTendenze? = nil
    /// I telefoni aggiornati hanno le letture di prima, senza studio.
    var completa: Bool? = nil
}

@MainActor
extension AppStore {
    private static var provati: [UUID: Date] = [:]
    /// Ricerche tenute da parte per quello che chiedi tu: gli studi automatici si fermano prima.
    static let ricercheAutomatiche = 80

    private func chiave(_ id: UUID) -> String { "trending-\(id.uuidString)" }
    /// Quello che c'e' gia' sul telefono, senza spendere quota.
    func tendenzeLette(_ id: UUID) -> TendenzeLette? {
        guard let d = UserDefaults.standard.data(forKey: chiave(id)), let t = try? JSONDecoder().decode(TendenzeLette.self, from: d), Date().timeIntervalSince(t.date) < 30 * 86_400 else { return nil }
        return t
    }

    /// Lo studio di oggi; se quota o rete non ci sono resta l'ultimo letto. `force`: chiesto da te, ma non piu' di una volta all'ora.
    @discardableResult func studiaTendenze(_ canale: Channel, force: Bool = false) async -> StudioTendenze? {
        let c = channel(canale.id) ?? canale, vecchio = tendenzeLette(c.id), adesso = Date()
        if let v = vecchio {
            ScheduleStudy.segnaViste(c.id, v.studio?.ore ?? [:])
            if v.completa == true, adesso.timeIntervalSince(v.date) < (force ? 3_600 : 20 * 3_600) { return v.studio }
        }
        // andata male da poco: non si ritenta a ogni video
        if let q = Self.provati[c.id], adesso.timeIntervalSince(q) < (force ? 60 : 3_600) { return vecchio?.studio }
        guard c.isConnected, quotaBlockedUntil.map({ $0 < adesso }) ?? true, Quota.oggi.cerca < (force ? Quota.ricerche - 3 : Self.ricercheAutomatiche) else { return vecchio?.studio }
        Self.provati[c.id] = adesso
        guard let token = try? await GoogleAuth.shared.accessToken(for: c) else { return vecchio?.studio }
        let domande = Nicchia.domande(c)
        guard let prima = domande.first else { return vecchio?.studio }
        var trovati: [YouTubeAPI.VideoVisto] = [], cerca = prima, risposto = false
        func leggi(_ q: String, _ durata: String?) async {
            if let v = try? await YouTubeAPI.piuVisti(q, lingua: c.language, durata: durata, token: token) { trovati += v; risposto = true }
        }
        await leggi(prima, "short")
        if c.contentMix != .shorts { await leggi(prima, "medium") }
        // si tiene solo quello che parla davvero della nicchia: ordinate per viste, le ricerche portano anche altro
        func pertinenti(_ q: String) -> [YouTubeAPI.VideoVisto] { trovati.filter { StudioTendenze.nellaLingua($0, c.language) && ScriptParser.overlap(q, $0.titolo + " " + $0.tag.joined(separator: " ") + " " + $0.descrizione) } }
        var buoni = pertinenti(prima)
        if risposto, buoni.count < 12, domande.count > 1 { await leggi(domande[1], c.contentMix == .long ? "medium" : "short"); cerca = domande.joined(separator: " "); buoni = pertinenti(cerca) }
        guard risposto else { return vecchio?.studio }
        let mio = c.title, altri = buoni.filter { $0.canale != mio }
        let studio = StudioTendenze.fai(altri, cerca: cerca, lingua: c.language, adesso: adesso)
        var visti = Set<String>()
        let primi = altri.filter { visti.insert($0.id).inserted }.sorted { $0.alGiorno(adesso) > $1.alGiorno(adesso) }.prefix(10)
        let nuovo = TendenzeLette(date: adesso, videos: primi.map { .init(id: $0.id, title: $0.titolo, channel: $0.canale, views: $0.viste) }, studio: studio, completa: true)
        if let d = try? JSONEncoder().encode(nuovo) { UserDefaults.standard.set(d, forKey: chiave(c.id)) }
        Self.provati[c.id] = nil
        ScheduleStudy.segnaViste(c.id, studio?.ore ?? [:])
        log("Analista", studio.map { $0.righe.joined(separator: ". ") } ?? "sulla nicchia \"\(prima)\" ho trovato pochi video di questo mese: niente studio, vado avanti con le regole di sempre")
        return studio
    }

    /// Titolo, descrizione, tag e hashtag pronti per YouTube, controllati sul copione. Le regole dell'utente passano dopo (segnaRegole).
    func scriviTesti(_ p: inout VideoProject, canale c: Channel, studio: StudioTendenze?) -> [String] {
        var fatto = TestiYouTube.sistema(&p, canale: c)
        fatto += DescrizioneStudiata.studia(&p, canale: c, studio: studio)
        // mai il titolo di un altro, a meno che l'argomento l'abbia scritto cosi' l'utente
        if p.fiction != true, let v = tendenzeLette(c.id)?.videos.first(where: { AntiCopia.titoloCopiato(p.youtubeTitle, $0.title) && !AntiCopia.titoloCopiato(p.topic, $0.title) }),
           let t = AntiCopia.titolo(p.shots.map(\.narration), tema: p.topic, non: v.title) {
            p.youtubeTitle = t + (p.youtubeTitle.lowercased().contains("#shorts") ? " #Shorts" : "")
            fatto.append("titolo rifatto: somigliava troppo a quello di un altro video")
        }
        if let n = hashtagVoluti(c.id) {
            let h = HashtagMigliori.metti(&p, canale: c, studio: studio, massimo: min(HashtagMigliori.massimo, n))
            if !h.isEmpty { fatto.append("hashtag: " + h.map { "#" + $0 }.joined(separator: " ")) }
        }
        return fatto
    }
    /// Quanti hashtag vogliono le tue regole; nil = la regola di serie e' spenta e non ne hai data un'altra: l'app non ne aggiunge.
    func hashtagVoluti(_ canale: UUID) -> Int? {
        let r = RegoleVive.di(canale)
        for v in r.voci { for k in v.letta.controlli { if case .hashtag(let n, _) = k { return n } } }
        return r.ferme.contains(.hashtag) ? nil : HashtagMigliori.massimo
    }
}
