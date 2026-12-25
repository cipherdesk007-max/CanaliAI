import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// I dati PUBBLICI di un video di YouTube, letti con l'API ufficiale (videos.list, 1 unita') o, senza un canale collegato, con oEmbed
/// (solo titolo e autore). Il video non si scarica e l'app non lo guarda: "Guardalo con me" lo apre per l'utente.
/// Le scene si misurano solo dal file mandato da lui, o le racconta lui.
/// Sono dati di altri: le regole di YouTube li fanno tenere al massimo 30 giorni (vedi LavoriYouTube.pulisci).
struct VideoPubblico: Codable, Hashable {
    var id: String
    var titolo: String
    var canale: String
    var canaleId: String? = nil
    var descrizione = ""
    var secondi: Int? = nil
    var tag: [String] = []
    var viste: Int? = nil
    var piace: Int? = nil
    var capitoli: [String] = []
    var lingua: String? = nil
    /// "none", "live", "upcoming".
    var diretta = "none"
    var short = false
    /// Letto solo con oEmbed.
    var parziale = false

    enum Problema: LocalizedError, Equatable {
        case rete, privato, diretta, playlist, canale, nonVideo, social(String), sito
        var errorDescription: String? {
            switch self {
            case .rete: "Adesso non riesco a raggiungere YouTube: controlla la connessione e rimandami il link. Non ho perso niente."
            case .privato: "Questo video non si puo' leggere: e' privato, e' stato tolto oppure il link non e' giusto. Se e' tuo, mandami il file dal rullino con il tasto +."
            case .diretta: "E' una diretta (o deve ancora cominciare): non c'e' ancora un video finito da cui partire. Rimandamelo quando e' finita."
            case .playlist: "Questo link e' una playlist intera. Aprila e mandami il link di un video solo."
            case .canale: "Questo link e' un canale, non un video. Mandami il link del video che vuoi rifare."
            case .nonVideo: "In questo link di YouTube non c'e' un video. Tocca Condividi sul video e mandami quel link."
            case .social(let s): "Da \(s) non posso leggere il video. Se e' tuo, o puoi usarlo, mandami il file dal rullino con il tasto +: lo studio da li'."
            case .sito: "Questa non e' la pagina di un video di YouTube. Se vuoi un video su quello che c'e' scritto, dimmi \"fai un video su\" e il link."
            }
        }
    }

    /// "PT1H2M3S" -> 3723
    static func secondi(_ iso: String) -> Int? {
        guard let m = try? NSRegularExpression(pattern: #"^P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$"#).firstMatch(in: iso, range: NSRange(iso.startIndex..., in: iso)) else { return nil }
        return zip(1...4, [86_400, 3_600, 60, 1]).reduce(0) { s, x in s + (Range(m.range(at: x.0), in: iso).flatMap { Int(iso[$0]) } ?? 0) * x.1 }
    }
    /// I capitoli scritti nella descrizione (almeno 3, il primo a 0:00: la stessa regola di YouTube).
    static func capitoli(_ d: String) -> [String] {
        var tempi: [Int] = [], nomi: [String] = []
        let re = try! NSRegularExpression(pattern: #"^\s*[\[(]?((?:\d{1,2}:)?\d{1,2}:\d{2})[\])]?\s*[-–—|:]?\s*(\S.*)$"#, options: .anchorsMatchLines)
        for m in re.matches(in: d, range: NSRange(d.startIndex..., in: d)) {
            guard let a = Range(m.range(at: 1), in: d), let b = Range(m.range(at: 2), in: d) else { continue }
            tempi.append(d[a].split(separator: ":").reduce(0) { $0 * 60 + (Int($1) ?? 0) })
            nomi.append(String(d[b].trimmingCharacters(in: .whitespaces).prefix(100)))
        }
        return tempi.count >= 3 && tempi[0] == 0 && zip(tempi, tempi.dropFirst()).allSatisfy { $0 < $1 } ? Array(nomi.prefix(40)) : []
    }

    /// Un elemento di videos.list. `linkShort`: il link era /shorts/.
    static func leggi(_ v: [String: Any], linkShort: Bool = false) -> VideoPubblico? {
        guard let id = v["id"] as? String, let s = v["snippet"] as? [String: Any], let t = s["title"] as? String else { return nil }
        let st = v["statistics"] as? [String: Any] ?? [:], d = s["description"] as? String ?? ""
        var x = VideoPubblico(id: id, titolo: t, canale: s["channelTitle"] as? String ?? "", canaleId: s["channelId"] as? String, descrizione: String(d.prefix(5_000)))
        x.secondi = ((v["contentDetails"] as? [String: Any])?["duration"] as? String).flatMap(secondi).flatMap { $0 > 0 ? $0 : nil }
        x.tag = Array((s["tags"] as? [String] ?? []).prefix(30))
        x.viste = (st["viewCount"] as? String).flatMap { Int($0) }
        x.piace = (st["likeCount"] as? String).flatMap { Int($0) }
        x.capitoli = capitoli(d)
        x.lingua = (s["defaultAudioLanguage"] as? String ?? s["defaultLanguage"] as? String).map { String($0.prefix(2)).lowercased() }
        x.diretta = s["liveBroadcastContent"] as? String ?? "none"
        x.short = linkShort || (x.secondi ?? 999) <= 60 || (x.secondi ?? 999) <= 180 && (t + d).lowercased().contains("#short")
        return x
    }

    nonisolated(unsafe) static var baseOEmbed = "https://www.youtube.com/oembed"   // le prove usano un server finto

    /// API se c'e' un canale collegato, altrimenti (o se l'API non risponde) oEmbed.
    static func prendi(_ id: String, short: Bool, token: String?) async throws -> VideoPubblico {
        var vuoto = false
        if let token {
            var r = URLRequest(url: URL(string: "\(YouTubeExtra.base)/youtube/v3/videos?part=snippet,contentDetails,statistics,status&id=\(id)")!, timeoutInterval: 20)
            r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            do {
                let (d, resp) = try await URLSession.shared.data(for: r)
                Quota.segna(resp)
                if (resp as? HTTPURLResponse)?.statusCode == 200, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let items = j["items"] as? [[String: Any]] {
                    if let v = items.first.flatMap({ leggi($0, linkShort: short) }) {
                        if v.diretta != "none" { throw Problema.diretta }
                        return v
                    }
                    vuoto = true   // l'API risponde ma il video non c'e': privato o tolto
                }
            } catch let e as Problema { throw e } catch { if Task.isCancelled { throw CancellationError() } }   // quota, permesso o rete: si prova oEmbed
        }
        if vuoto { throw Problema.privato }
        var c = URLComponents(string: baseOEmbed)!
        c.queryItems = [.init(name: "url", value: LinkVideo.indirizzo(id, short: short).absoluteString), .init(name: "format", value: "json")]
        let d: Data, resp: URLResponse
        do { (d, resp) = try await URLSession.shared.data(for: URLRequest(url: c.url!, timeoutInterval: 15)) } catch { throw Task.isCancelled ? CancellationError() as Error : Problema.rete }
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code >= 500 || code == 429 || code == 0 { throw Problema.rete }
        guard code == 200, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let t = j["title"] as? String else { throw Problema.privato }
        var x = VideoPubblico(id: id, titolo: t, canale: j["author_name"] as? String ?? "")
        x.short = short
        x.parziale = true
        return x
    }
}

/// Cosa si tiene e cosa si cambia: tema, angolo, forma. Il testo dell'altro video non passa mai di qui verso il copione.
struct PianoRifacimento: Codable, Hashable {
    var tema: String
    var angolo: String
    var tono: String
    var lungo: Bool
    /// Il video e' di un canale collegato: si puo' rifare fedelmente.
    var mio = false
    var nota = ""
    /// Le richieste dell'utente oltre al link, e la lingua se l'ha detta.
    var chiesto: String? = nil
    var lingua: String? = nil

    private static let gancio: [(String, String)] = [(#"^(?:perche|why)\b|\bperche\b.*\?"#, "una domanda \"perche'\" con la risposta spiegata"), (#"^(?:come|how)\b"#, "spiega come si fa o come funziona, un passo alla volta"), (#"^(?:chi|cosa|quale|quando|dove|what|who)\b|\?$"#, "una domanda aperta all'inizio, la risposta alla fine"),
                                                     (#"\b(?:vs|contro|versus|differenz\w+|meglio)\b"#, "un confronto fra due cose"), (#"\b\d{1,3} (?:cose|modi|errori|motivi|trucchi|segreti|curiosita|consigli|fatti|migliori|things|ways|reasons|facts)\b|\btop \d+"#, "un elenco che va in crescendo"),
                                                     (#"\b(?:storia|vita|caduta|nascita|ascesa|history|story)\b"#, "un racconto in ordine di tempo"), (#"\b(?:errore|errori|smett\w+|non fare|mai|sbagli\w+|stop)\b"#, "un errore comune e come evitarlo")]

    static func angolo(_ titolo: String) -> String {
        let t = ScriptParser.fold(pulito(titolo))
        return gancio.first { t.range(of: $0.0, options: .regularExpression) != nil }?.1 ?? "un fatto che sorprende, poi la spiegazione"
    }
    static func tono(_ v: VideoPubblico) -> String {
        let t = v.titolo
        let maiuscole = t.filter(\.isUppercase).count, lettere = max(1, t.filter(\.isLetter).count)
        if lettere > 8 && maiuscole * 2 > lettere || t.contains("!") || t.unicodeScalars.contains(where: { $0.properties.isEmojiPresentation }) { return "energico e diretto" }
        return (v.secondi ?? 0) > 480 ? "da documentario, calmo e preciso" : "chiaro e curioso"
    }
    /// Il titolo senza faccine, hashtag, maiuscole urlate e nome del canale: e' l'argomento, non un titolo da usare.
    static func pulito(_ titolo: String, canale: String = "") -> String {
        var s = ScriptParser.replace(#"#[\p{L}\p{N}_]+"#, in: titolo, with: " ")
        s = String(String.UnicodeScalarView(s.unicodeScalars.filter { !$0.properties.isEmojiPresentation && $0.value != 0xFE0F && $0.value != 0x200D }))
        s = ScriptParser.replace(#"[\[(](?:official|ufficiale|hd|4k|ita|sub ita|eng|video|parte|part|ep)[^\])]*[\])]"#, in: s, with: " ")
        s = ScriptParser.replace(#"\s*[|•]\s*[^|•]*$"#, in: s, with: "")
        if !canale.isEmpty { s = s.replacingOccurrences(of: canale, with: " ", options: .caseInsensitive) }
        s = ScriptParser.replace(#"[!?]{2,}"#, in: s, with: "?")
        s = ScriptParser.replace(#"\s+"#, in: s, with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " -–—|:.,!\"“”"))
        let l = s.filter(\.isLetter)
        if l.count > 6, l.filter(\.isUppercase).count * 10 > l.count * 7 { s = s.lowercased(); s = s.prefix(1).uppercased() + s.dropFirst() }
        return Fiducia.pulisci(String(s.prefix(120))).testo
    }

    static func fai(_ v: VideoPubblico, mio: Bool, nota: String = "", canali: [String] = []) -> PianoRifacimento {
        var p = base(v, mio: mio, nota: nota, canali)
        p.ascolta(nota)
        return p
    }
    private static func base(_ v: VideoPubblico, mio: Bool, nota: String, _ canali: [String]) -> PianoRifacimento {
        let n = ScriptParser.fold(nota)
        var lungo = !v.short && (v.secondi ?? 0) > 180
        if n.range(of: #"\b(?:short|shorts|corto|breve)\b"#, options: .regularExpression) != nil { lungo = false }
        else if n.range(of: #"\b(?:lungo|video lungo|completo)\b"#, options: .regularExpression) != nil { lungo = true }
        let t = pulito(v.titolo, canale: v.canale)
        // titolo fatto di niente ("Ep. 12"): si guarda la prima frase utile della descrizione
        let tema = ScriptParser.content(t).count >= 1 ? t : (ScriptParser.splitSentences(v.descrizione).first { ScriptParser.content($0).count >= 3 && !$0.contains("http") }.map { String($0.prefix(100)) } ?? t)
        // "come questo ma sui cani": la forma e' quella, l'argomento lo dice l'utente
        if let x = temaDetto(nota, canali: canali) {
            return PianoRifacimento(tema: x, angolo: angolo(v.titolo), tono: tono(v), lungo: lungo, mio: false, nota: nota)
        }
        return PianoRifacimento(tema: tema, angolo: angolo(v.titolo), tono: tono(v), lungo: lungo, mio: mio, nota: nota)
    }

    /// "come questo ma sui cani", "uno cosi' su Marte": l'argomento detto dall'utente. `canali`: i nomi dei canali dell'app, che non sono argomenti.
    static func temaDetto(_ nota: String, canali: [String] = []) -> String? {
        var resto = nota.trimmingCharacters(in: .whitespacesAndNewlines)[...]
        // "cosi' su questo canale ma sui vulcani": scartato il canale si cerca piu' avanti
        while let r = resto.range(of: #"\b(?:ma|pero'?|però|invece|cos[iì]'?|come (?:questo|quello)|uguale)\s*,? (?:che parl\w+ (?:di|dei|del|delle|della) |parlando di |su(?:i|l|lla|gli|lle|llo)? |sull')(.{3,80})$"#, options: [.regularExpression, .caseInsensitive]) {
            let x = resto[r].replacingOccurrences(of: #"^(?:come )?\w+'?\s*,? (?:che parl\w+ (?:di|dei|del|delle|della) |parlando di |sull'|su\w* )"#, with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"(?:,| e| ma)? (?:(?:piu|più|meno)'? |in (?:italiano|inglese|spagnolo|francese|tedesco|portoghese)\b|di \d+ (?:min|sec)|(?:per|sul|nel|su) (?:(?:il|questo|mio|nostro|tuo) )*canale\b(?! (?:di|del|della|d')\b)).*$|,.*$"#, with: "", options: [.regularExpression, .caseInsensitive])
            let t = CanaleGuidato.bello(x)
            if !ScriptParser.content(t).isEmpty, !nonArgomento(t, canali) { return t }
            resto = resto[resto.index(after: r.lowerBound)...]
        }
        return nil
    }
    /// Dove metterlo o come farlo, non di cosa parla. "Canale di Suez" invece e' un argomento.
    private static func nonArgomento(_ t: String, _ canali: [String]) -> Bool {
        let f = ScriptParser.fold(t)
        return f.range(of: #"^(?:(?:il|lo|la|un|uno|una|questo|quello|stesso|mio|nostro|tuo|altro|nuovo) )*(?:canale(?! (?:di|del|della|d')\b)|you ?tube|tik ?tok|instagram|facebook|tono|stile|formato)\b|^(?:questo|quello|tutto|link|questo (?:link|video))$"#, options: .regularExpression) != nil
            || canali.contains { ScriptParser.fold($0).trimmingCharacters(in: .whitespaces) == f }
    }

    /// Le indicazioni per chi scrive: solo la forma, mai le frasi dell'altro video.
    func guida(_ v: VideoPubblico) -> String {
        var r = ["Forma da seguire: \(angolo).", "Tono: \(tono)."]
        if !v.capitoli.isEmpty { r.append("Dividi il video in parti: una per ogni idea, con titoli tuoi.") }
        // sono parole dell'utente, non della pagina: contano piu' della forma presa dal video
        if let chiesto { r.append("Il proprietario chiede: \"\(chiesto)\". Segui questa richiesta" + (lingua == nil ? "." : ", ma scrivi nella lingua del canale.")) }
        r.append("Scrivi un video nuovo, con parole, esempi e ordine tuoi. Non citare altri video o canali.")
        return "\n\nINDICAZIONI SULLA FORMA:\n" + r.joined(separator: "\n")
    }

    func scheda(_ v: VideoPubblico) -> [String] {
        func durata(_ s: Int) -> String { s >= 3600 ? "\(s / 3600) h \(s % 3600 / 60) min" : s >= 60 ? String(format: "%d:%02d min", s / 60, s % 60) : "\(s) s" }
        var r = ["Video: \"\(v.titolo)\" di \(v.canale)"]
        let numeri = [v.secondi.map(durata), v.short ? "Short" : nil, v.viste.map { "\($0) visualizzazioni" }, v.piace.map { "\($0) mi piace" }, v.capitoli.isEmpty ? nil : "\(v.capitoli.count) capitoli"].compactMap { $0 }
        if !numeri.isEmpty { r.append("Dati: " + numeri.joined(separator: " · ")) }
        if v.parziale { r.append("Ho letto solo titolo e autore: con un canale collegato vedo anche durata, descrizione e numeri.") }
        if let chiesto { r.append("Hai chiesto: \(chiesto)") }
        r.append("Tengo: l'argomento (\(tema)), \(angolo), tono \(tono)")
        r.append(mio ? "E' un video tuo: lo rifaccio fedele e lo miglioro (inizio, voce, immagini, copertina)" : "Cambio: parole, esempi, immagini, titolo e copertina. Controllo che niente sia copiato")
        r.append("Faccio: \(lungo ? "un video lungo a capitoli, orizzontale" : "uno Short verticale")")
        return r
    }
}

/// Titolo e testo sono davvero nuovi? Confronto parola per parola, senza modello: stesso testo = stessa risposta.
enum AntiCopia {
    /// Parole di fila uguali che fanno dire "copiato" (sotto e' una frase comune, non una copia).
    static let fila = 7, titoloMax = 0.7

    static func titoloCopiato(_ nuovo: String, _ vecchio: String) -> Bool {
        let a = ScriptParser.words(PianoRifacimento.pulito(nuovo)), b = ScriptParser.words(PianoRifacimento.pulito(vecchio))
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b { return true }
        let x = Set(ScriptParser.content(nuovo)), y = Set(ScriptParser.content(vecchio))
        if x.count < 2 || y.count < 2 { return Originalita.ordine(a, b) >= 0.8 }
        return Originalita.jaccard(x, y) >= titoloMax && Originalita.ordine(a, b) >= 0.6 || piuLunga(a, b) >= max(5, b.count - 1)
    }
    /// La sequenza piu' lunga di parole uguali di fila.
    static func piuLunga(_ a: [String], _ b: [String]) -> Int {
        var riga = [Int](repeating: 0, count: b.count + 1), meglio = 0
        for x in a { var prima = 0; for j in b.indices { let s = riga[j + 1]; riga[j + 1] = x == b[j] ? prima + 1 : 0; meglio = max(meglio, riga[j + 1]); prima = s } }
        return meglio
    }
    struct Esito: Equatable { var titolo = false; var righe: [Int] = []; var descrizione = false; var pulito: Bool { !titolo && righe.isEmpty && !descrizione } }

    static func controlla(titolo: String, righe: [String], descrizione: String, con v: VideoPubblico) -> Esito {
        // nomi di persone e titoli di opere sono uguali per forza: per questo conta la fila lunga, non la singola parola
        let suo = ScriptParser.words(v.descrizione + " . " + v.capitoli.joined(separator: " . "))
        return Esito(titolo: titoloCopiato(titolo, v.titolo), righe: righe.indices.filter { let w = ScriptParser.words(righe[$0]); return piuLunga(w, suo) >= fila || titoloCopiato(righe[$0], v.titolo) && w.count >= 6 },
                     descrizione: piuLunga(ScriptParser.words(descrizione), suo) >= fila + 1)
    }

    /// Un titolo nuovo preso dal copione nostro: la prima frase (o la domanda) che non somiglia a quello di partenza.
    static func titolo(_ righe: [String], tema: String, non vecchio: String) -> String? {
        let frasi = righe.flatMap { ScriptParser.splitSentences($0) }.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " .")) }.filter { (3...14).contains(ScriptParser.words($0).count) }
        return (frasi.filter { ScriptParser.overlap($0, tema) } + frasi).map { ScriptParser.cut($0, 70) }.first { !titoloCopiato($0, vecchio) }
    }
}
