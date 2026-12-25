import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Un lavoro su YouTube chiesto in chat: si propone, si conferma una volta, si vede avanzare, si riprende.
struct LavoroYT: Codable, Identifiable, Hashable {
    enum Tipo: String, Codable { case rifai, canale, copertine, lingue, audio }
    enum Stato: String, Codable { case proposto, inCorso, aspettaTe, fatto, fermato, annullato }
    /// Una cosa sola da mandare a YouTube (o da fare a mano).
    struct Voce: Codable, Hashable, Identifiable {
        enum Stato: String, Codable { case daFare, fatta, saltata, fallita }
        var id = UUID()
        var testo: String
        var stato = Stato.daFare
        /// L'esito vero: quello che ha risposto l'API.
        var nota: String? = nil
        var video: UUID? = nil
        var youtube: String? = nil
        /// "copertina", "testi", "sottotitoli:en", "audio:en"
        var cosa = ""
        var file: String? = nil
        var lingua: String? { cosa.contains(":") ? cosa.components(separatedBy: ":").last : nil }
    }
    var id = UUID()
    var tipo: Tipo
    var stato = Stato.proposto
    var titolo: String
    var conversazione: UUID
    /// L'ultimo messaggio della chat che parla di questo lavoro: un "si'" vale solo se e' anche l'ultima cosa detta dall'app.
    var messaggio: UUID? = nil
    var righe: [String] = []
    var voci: [Voce] = []
    var lingue: [String] = []
    var canaleId: UUID? = nil
    var video: VideoPubblico? = nil
    var piano: PianoRifacimento? = nil
    /// Cosa si e' visto dell'esempio (solo misure) e la scaletta che ne viene fuori. Vedi RifaiStore.
    var visione: Visione? = nil
    var scaletta: Scaletta? = nil
    /// Titoli degli altri video mandati insieme: aiutano a capire il tipo, la sequenza viene dal primo.
    var altri: [String]? = nil
    var nuovo: CanaleGuidato? = nil
    var progetto: UUID? = nil
    /// Video rifatto: cosa somiglia ancora a quello di partenza. Finche' non lo confermi tu non si pubblica.
    var avviso: String? = nil
    /// Quello che sta facendo adesso.
    var adesso: String? = nil
    var link: String? = nil
    var riprendiDal: Date? = nil
    var creato = Date()
    var aggiornato = Date()

    var aperto: Bool { [.proposto, .inCorso, .aspettaTe, .fermato].contains(stato) }
    var fatte: Int { voci.filter { $0.stato != .daFare }.count }
    var restano: Bool { voci.contains { $0.stato == .daFare } }
    var conAPI: Bool { tipo != .rifai && (tipo != .audio) }
}

struct ArchivioLavori: Codable {
    var lavori: [LavoroYT] = []
    static func leggi(_ d: Data) -> [LavoroYT] {
        struct A: Decodable { var lavori: [Tollerante<LavoroYT>] }
        return (try? JSONDecoder().decode(A.self, from: d))?.lavori.compactMap(\.valore) ?? []
    }
    static func leggibile(_ d: Data) -> Bool { (try? JSONDecoder().decode(ArchivioLavori.self, from: d)) != nil }
}

enum LavoriYouTube {
    /// Un video gia' su YouTube, come serve per scegliere.
    struct Online: Hashable { var progetto: UUID; var youtube: String; var titolo: String; var data: Date; var canale: UUID }
    /// Quello che dice YouTube di un video nostro (videos.list, 1 unita' ogni 50).
    struct Stato: Equatable { var copertina = false; var lingue: Set<String> = []; var visibile = false }

    static let costoCopertina = 51, costoTesti = 52, costoSottotitoli = 400, alGiorno = 10_000
    static func costo(_ voci: [LavoroYT.Voce]) -> Int {
        voci.filter { $0.stato == .daFare }.reduce(0) { $0 + ($1.cosa == "copertina" ? costoCopertina : $1.cosa == "testi" ? costoTesti : $1.cosa.hasPrefix("sottotitoli") ? costoSottotitoli : 0) }
    }
    static func spiegaQuota(_ voci: [LavoroYT.Voce]) -> String? {
        let n = costo(voci)
        guard n > 0 else { return nil }
        return "Quota di YouTube: circa \(n) unita' su \(alGiorno) al giorno" + (n > alGiorno ? ". Non basta un giorno: faccio quello che posso e riprendo quando si azzera (di solito alle 9)." : ".")
    }

    /// I video scelti, dal piu' nuovo.
    static func scegli(_ q: Quali, da tutti: [Online]) -> [Online] {
        let v = tutti.sorted { $0.data > $1.data }
        switch q {
        case .tutti, .daFare: return v
        case .ultimi(let n): return Array(v.prefix(n))
        case .id(let id): return v.filter { $0.youtube == id }
        case .titolo(let t):
            if let x = v.first(where: { ScriptParser.fold($0.titolo) == ScriptParser.fold(t) }) { return [x] }
            let c = ScriptParser.content(t)
            guard !c.isEmpty else { return [] }
            let r = v.filter { o in let w = ScriptParser.content(o.titolo); return c.allSatisfy { x in w.contains { ScriptParser.sameWord(x, $0) } } }
            return r
        }
    }

    static func stati(_ ids: [String], token: String) async throws -> [String: Stato] {
        var out: [String: Stato] = [:]
        for i in stride(from: 0, to: ids.count, by: 50) {
            var r = URLRequest(url: URL(string: "\(YouTubeExtra.base)/youtube/v3/videos?part=contentDetails,localizations,status&maxResults=50&id=\(ids[i..<min(ids.count, i + 50)].joined(separator: ","))")!, timeoutInterval: 30)
            r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            for v in try await elementi(r) {
                guard let id = v["id"] as? String else { continue }
                let st = v["status"] as? [String: Any]
                out[id] = Stato(copertina: (v["contentDetails"] as? [String: Any])?["hasCustomThumbnail"] as? Bool ?? false,
                                lingue: Set((v["localizations"] as? [String: Any] ?? [:]).keys.map { String($0.prefix(2)).lowercased() }), visibile: st?["privacyStatus"] as? String == "public")
            }
        }
        return out
    }
    private static func elementi(_ r: URLRequest) async throws -> [[String: Any]] {
        let (d, resp) = try await URLSession.shared.data(for: r)
        Quota.segna(resp)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw YouTubeAPI.APIError.http(code, String(data: d, encoding: .utf8) ?? "") }
        return (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["items"] as? [[String: Any]] ?? []
    }

    /// C'e' gia' un canale con questo @? (channels.list con forHandle, 1 unita'). nil = non si riesce a sapere.
    /// Dice solo se il @ e' preso: i nomi dei canali invece possono essere uguali.
    static func occupato(_ handle: String, token: String) async -> Bool? {
        guard !handle.isEmpty else { return nil }
        var r = URLRequest(url: URL(string: "\(YouTubeExtra.base)/youtube/v3/channels?part=id&forHandle=\(handle)")!, timeoutInterval: 15)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return (try? await elementi(r)).map { !$0.isEmpty }
    }
    /// Quando e' nato un canale.
    static func nascita(_ id: String, token: String) async -> Date? {
        var r = URLRequest(url: URL(string: "\(YouTubeExtra.base)/youtube/v3/channels?part=snippet&id=\(id)")!, timeoutInterval: 15)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        guard let s = ((try? await elementi(r))?.first?["snippet"] as? [String: Any])?["publishedAt"] as? String else { return nil }
        let f = ISO8601DateFormatter()
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s)
    }

    /// Le voci da fare: cio' che su YouTube c'e' gia' non si rimanda, salvo che l'abbia chiesto proprio l'utente.
    static func copertine(_ v: [Online], _ q: Quali, stato: [String: Stato]) -> [LavoroYT.Voce] {
        v.filter { q != .daFare || stato[$0.youtube]?.copertina != true }.map { LavoroYT.Voce(testo: $0.titolo, video: $0.progetto, youtube: $0.youtube, cosa: "copertina") }
    }
    static func lingue(_ v: [Online], _ q: Quali, cosa: Set<ComandoYouTube.Cosa>, lingue: (Online) -> [String], base: (Online) -> String, stato: [String: Stato], mandati: (Online, String) -> Bool = { _, _ in false }) -> [LavoroYT.Voce] {
        v.flatMap { o -> [LavoroYT.Voce] in
            let l = lingue(o).filter { $0 != base(o) }
            var out: [LavoroYT.Voce] = []
            func voce(_ t: String, _ c: String) { out.append(LavoroYT.Voce(testo: "\(o.titolo) · \(t)", video: o.progetto, youtube: o.youtube, cosa: c)) }
            if cosa.contains(.testi), !l.isEmpty, q != .daFare || !Set(l).isSubset(of: stato[o.youtube]?.lingue ?? []) { voce("titolo e descrizione", "testi") }
            // i sottotitoli nella lingua del video servono sempre: YouTube li usa anche per tradurre da solo
            if cosa.contains(.sottotitoli) { for x in (l.isEmpty || cosa.contains(.testi) || q == .daFare ? [base(o)] : []) + l where q != .daFare || !mandati(o, x) { voce("sottotitoli \(Traduttore.lingua(x)?.nome.lowercased() ?? x)", "sottotitoli:" + x) } }
            return out
        }
    }
    /// Il testo dei sottotitoli in una lingua, com'e' adesso; nil = traduzione non pronta.
    static func srt(_ p: VideoProject, _ c: Channel, _ lingua: String) -> String? {
        if lingua == String(c.language.prefix(2)).lowercased() { return Sottotitoli.srt(Sottotitoli.pezzi(p.shots, lingua: lingua)) }
        return Traduttore.buone(p, c).first { $0.lingua == lingua }.map { Sottotitoli.srt(Sottotitoli.pezzi(p.shots, tradotte: $0.righe, lingua: lingua)) }
    }
    static func firma(_ s: String) -> String { String(s.utf8.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }, radix: 16) }
    static func giaMandati(_ p: VideoProject, _ c: Channel, _ lingua: String) -> Bool { p.sottotitoliSu?[lingua].map { f in srt(p, c, lingua).map(firma) == f } ?? false }
    static func audio(_ v: [Online], lingue: (Online) -> [String], base: (Online) -> String) -> [LavoroYT.Voce] {
        v.flatMap { o in lingue(o).filter { $0 != base(o) }.map { LavoroYT.Voce(testo: "\(o.titolo) · \(Traduttore.lingua($0)?.nome.lowercased() ?? $0)", video: o.progetto, youtube: o.youtube, cosa: "audio:" + $0) } }
    }

    static func studioLingue(_ id: String) -> String { "https://studio.youtube.com/video/\(id)/translations" }
    static func studioVideo(_ id: String) -> String { "https://studio.youtube.com/video/\(id)/edit" }
    static func pubblica(_ id: String) -> String { "https://m.youtube.com/watch?v=\(id)" }

    /// Passi dalla guida ufficiale (support.google.com/youtube/answer/13338784): vuole un file solo audio, lungo circa come il video,
    /// e un canale con le funzionalita' avanzate. Google la descrive per il computer.
    static func guidaAudio(_ x: LavoroYT.Voce) -> [GuidaPasso] {
        let lingua = x.lingua.flatMap { Traduttore.lingua($0)?.nome } ?? "la lingua"
        return [GuidaPasso(titolo: "Prepara il file", spiega: "Tocca Salva o condividi e scegli \"Salva su File\". Se fai questa parte dal computer, mandatelo con AirDrop.", file: x.file),
                GuidaPasso(titolo: "Apri le lingue del video", spiega: "Si apre YouTube Studio sul video giusto. Google fa fare questo passo dal computer: sul telefono apri la pagina in Safari, tocca il tasto a sinistra dell'indirizzo e scegli \"Richiedi sito desktop\".", pagina: x.youtube.map(studioLingue)),
                GuidaPasso(titolo: "Aggiungi \(lingua)", spiega: "Tocca Aggiungi lingua e scegli \(lingua). Se c'e' gia', passa oltre."),
                GuidaPasso(titolo: "Carica il doppiaggio", spiega: "Nella riga di \(lingua), alla voce Doppiaggio, tocca Aggiungi, scegli il file e poi tocca tu Pubblica. Se la voce Doppiaggio non c'e', il canale deve prima avere le funzionalita' avanzate (Impostazioni, Canale, Idoneita'). Se c'e' un doppiaggio automatico in questa lingua, prima va tolto."),
                GuidaPasso(titolo: "Torna qui e scrivi \"fatto\"", spiega: "Lo segno come caricato e passo al prossimo file.")]
    }

    /// I dati presi da YouTube su video di altri si tengono al massimo 30 giorni; i lavori finiti da tanto si dimenticano.
    static func pulisci(_ l: [LavoroYT], adesso: Date = Date()) -> [LavoroYT] {
        l.compactMap { x in
            var x = x
            if adesso.timeIntervalSince(x.creato) > 29 * 86_400, x.video != nil {
                x.video = nil; x.visione = nil; x.scaletta = nil; x.altri = nil
                x.righe = ["I dati del video di partenza sono scaduti dopo 30 giorni: rimandami il link."]
                if x.aperto { x.stato = .annullato }
            }
            if !x.aperto, adesso.timeIntervalSince(x.aggiornato) > 60 * 86_400 { return nil }
            if x.stato == .inCorso { x.stato = .fermato }
            x.adesso = nil
            return x
        }
    }
}

extension AppStore {
    /// YouTube ha questi sottotitoli (accettati adesso o gia' li'): 400 unita' l'uno, non si rimandano finche' il testo e' lo stesso.
    func segnaSottotitoli(_ id: UUID, _ lingua: String) {
        guard var p = projects.first(where: { $0.id == id }), let c = channel(p.channelId), let s = LavoriYouTube.srt(p, c, lingua) else { return }
        p.sottotitoliSu = (p.sottotitoliSu ?? [:]).merging([lingua: LavoriYouTube.firma(s)]) { $1 }
        update(p)
    }
}
