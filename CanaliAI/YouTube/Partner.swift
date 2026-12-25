import Foundation

/// Le soglie ufficiali del Programma partner di YouTube e a che punto e' un canale. Solo conti e testi: niente promesse di guadagno.
/// Soglie prese dalla guida di YouTube (answer/72851 e answer/12843009) il 25 dicembre 2026. Se cambiano, si aggiornano qui.
enum Partner {
    static let lette = "25 dicembre 2026"

    struct Soglia: Equatable { var iscritti: Int; var ore: Int; var short: Int; var recenti: Int }
    /// Primo livello: abbonamenti, Super grazie e shopping. Niente pubblicita'.
    static let primo = Soglia(iscritti: 500, ore: 3_000, short: 3_000_000, recenti: 3)
    /// Dal 1 febbraio 2027 chi fa domanda per la pubblicita' ha bisogno del doppio. Chi e' gia' dentro resta.
    static let cambio = Date(timeIntervalSince1970: 1_801_468_800)       // 1 febbraio 2027, mezzanotte in California
    static func pubblicita(_ quando: Date = Date()) -> Soglia {
        quando < cambio ? Soglia(iscritti: 1_000, ore: 4_000, short: 10_000_000, recenti: 0) : Soglia(iscritti: 1_000, ore: 8_000, short: 20_000_000, recenti: 0)
    }

    /// Quello che ha detto YouTube. nil = non lo sappiamo (mai zero al posto di "non so").
    struct Dati: Codable, Equatable {
        var quando = Date()
        var iscritti: Int? = nil
        var video: Int? = nil
        var viste: Int? = nil
        /// Video pubblici usciti negli ultimi 90 giorni (al massimo 50 letti).
        var recenti: Int? = nil
        /// Ore guardate in 365 giorni senza gli Shorts, e visualizzazioni volute degli Shorts in 90 giorni: servono i permessi di Analytics.
        var ore: Double? = nil
        var short: Int? = nil
        var perche: String? = nil
    }

    struct Voce: Equatable {
        var nome: String; var valore: Int?; var soglia: Int
        var frazione: Double { valore.map { min(1, Double($0) / Double(max(1, soglia))) } ?? 0 }
        var fatto: Bool { (valore ?? 0) >= soglia }
        var manca: Int? { valore.map { max(0, soglia - $0) } }
        var testo: String { (valore.map { Partner.cifre($0) } ?? "?") + " di " + Partner.cifre(soglia) }
    }
    enum Esito: Equatable { case raggiunto, manca, nonSo }

    struct Livello: Equatable {
        var nome: String; var cosa: String
        var iscritti: Voce, ore: Voce, short: Voce, recenti: Voce?
        /// Iscritti (e video recenti) E una delle due strade: ore oppure Shorts.
        var esito: Esito {
            if iscritti.valore != nil, !iscritti.fatto { return .manca }
            if let r = recenti, r.valore != nil, !r.fatto { return .manca }
            if iscritti.valore == nil || recenti.map({ $0.valore == nil }) == true { return .nonSo }
            if ore.fatto || short.fatto { return .raggiunto }
            return ore.valore == nil || short.valore == nil ? .nonSo : .manca
        }
        var mancano: [String] {
            var r: [String] = []
            if let m = iscritti.manca, m > 0 { r.append("\(Partner.cifre(m)) iscritti") }
            if let m = recenti?.manca, m > 0 { r.append(m == 1 ? "1 video pubblico entro 90 giorni" : "\(m) video pubblici entro 90 giorni") }
            if !ore.fatto && !short.fatto {
                if let o = ore.manca, let s = short.manca { r.append("\(Partner.cifre(o)) ore guardate oppure \(Partner.cifre(s)) visualizzazioni degli Shorts") }
                else { r.append("le ore guardate o le visualizzazioni degli Shorts, che qui non si vedono ancora") }
            }
            return r
        }
    }

    static func livelli(_ d: Dati, adesso: Date = Date()) -> [Livello] {
        func fai(_ nome: String, _ cosa: String, _ s: Soglia) -> Livello {
            Livello(nome: nome, cosa: cosa, iscritti: Voce(nome: "Iscritti", valore: d.iscritti, soglia: s.iscritti),
                    ore: Voce(nome: "Ore guardate in 12 mesi, senza gli Shorts", valore: d.ore.map { Int($0) }, soglia: s.ore),
                    short: Voce(nome: "Visualizzazioni degli Shorts in 90 giorni", valore: d.short, soglia: s.short),
                    recenti: s.recenti > 0 ? Voce(nome: "Video pubblici negli ultimi 90 giorni", valore: d.recenti, soglia: s.recenti) : nil)
        }
        return [fai("Primo livello", "Abbonamenti, Super grazie e shopping, dove disponibili. Niente pubblicita'.", primo),
                fai("Pubblicita'", "Entrate dagli annunci e da YouTube Premium.", pubblicita(adesso))]
    }

    static func avvisoCambio(_ adesso: Date = Date()) -> String {
        adesso < cambio
            ? "Dal 1 febbraio 2027 per la pubblicita' servono 8.000 ore oppure 20 milioni di visualizzazioni degli Shorts (oggi 4.000 e 10 milioni). Vale per chi fa domanda da quel giorno: chi e' gia' nel programma resta."
            : "Dal 1 febbraio 2027 le soglie della pubblicita' sono raddoppiate per chi fa domanda da quel giorno."
    }

    /// Consigli concreti, dai dati di questo canale. `simili`: video caricati che somigliano troppo ad altri.
    static func consigli(_ d: Dati?, canale c: Channel, miei: [VideoProject], simili: Int, adesso: Date = Date()) -> [String] {
        var r: [String] = []
        let su = miei.filter(Originalita.pubblicato), lunghi = su.filter(\.isLong).count
        if simili > 0 { r.append("\(simili) \(simili == 1 ? "video somiglia" : "video somigliano") troppo ad altri del canale: prima di fare domanda rifalli o toglili. I canali con contenuti ripetitivi o fatti in serie non vengono accettati.") }
        if c.contentMix == .shorts {
            r.append("Il canale fa solo Shorts: le ore guardate nel feed degli Shorts non contano per la soglia delle ore. Resta la strada delle visualizzazioni, che e' lunga: aggiungi qualche video lungo (Canale > Che video fa).")
        } else if lunghi == 0, su.count >= 3 { r.append("Ancora nessun video lungo pubblicato: sono quelli che fanno le ore.") }
        if c.privacy != .public { r.append("Il canale carica i video come \"\(c.privacy.label.lowercased())\": contano solo quelli pubblici.") }
        if let n = d?.recenti, n < primo.recenti { r.append("Pubblica almeno \(primo.recenti) video in 90 giorni: e' richiesto per il primo livello.") }
        if c.videosPerDay >= Originalita.ritmo.0 { r.append("\(c.videosPerDay) video al giorno sembrano una produzione in serie: meglio uno al giorno, guardato da te prima di uscire.") }
        let daLeggere = miei.filter { $0.status == .rendered && Pubblicazione.daGuardare($0) == .fatti }.count
        if daLeggere > 0 { r.append("\(daLeggere) video pronti non hanno i fatti controllati: leggili prima di caricarli.") }
        let visti = su.compactMap { p in p.views.map { (p, $0) } }.sorted { $0.1 > $1.1 }
        if visti.count >= 4, let m = visti.first, m.1 > 0 { r.append("Il video che va meglio e' \"\(m.0.youtubeTitle)\": fanne uno collegato, con un'idea nuova e non lo stesso copione.") }
        if delicato(c.niche + " " + (c.brief ?? "")) { r.append("Salute, soldi, leggi o politica: non presentare la voce dell'app come un esperto. YouTube non fa guadagnare i personaggi AI che danno consigli su questi temi.") }
        r.append("Metti qualcosa di tuo in ogni video: un'opinione, un esempio vissuto, una prova fatta da te. E' quello che distingue un canale vero da un modello ripetuto.")
        r.append("Attiva la verifica in due passaggi sull'account Google e tieni il canale senza avvertimenti: servono per la domanda.")
        return r
    }

    private static let temi = ["salute", "medic", "malatt", "diet", "farmac", "finanz", "invest", "trading", "crypto", "bitcoin", "borsa", "soldi", "legge", "legal", "avvocat", "politic", "elezion", "health", "money"]
    static func delicato(_ s: String) -> Bool { Originalita.parole(s).contains { p in temi.contains { p.hasPrefix($0) } } }

    static func cifre(_ n: Int) -> String {
        var s = "", c = 0
        for x in String(abs(n)).reversed() { if c > 0, c % 3 == 0 { s = "." + s }; s = String(x) + s; c += 1 }
        return (n < 0 ? "-" : "") + s
    }

    static let regole = URL(string: "https://support.google.com/youtube/answer/72851?hl=it")!
    static let cambiamenti = URL(string: "https://support.google.com/youtube/answer/12843009?hl=it")!
    static let autentici = URL(string: "https://support.google.com/youtube/answer/1311392?hl=it")!
    static let sintetici = URL(string: "https://support.google.com/youtube/answer/14328491?hl=it")!
    static let attivaAnalytics = URL(string: "https://console.cloud.google.com/apis/library/youtubeanalytics.googleapis.com")!
    static func guadagna(_ id: String) -> URL { URL(string: id.isEmpty ? "https://studio.youtube.com" : "https://studio.youtube.com/channel/\(id)/monetization")! }
}
