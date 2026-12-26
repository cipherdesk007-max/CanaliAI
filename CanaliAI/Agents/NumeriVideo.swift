import Foundation

/// Cosa dicono i numeri veri: tre righe a 48 ore e a 7 giorni, una modifica per volta, e la risposta di YouTube Studio messa a confronto.
/// Con pochi dati lo si dice e non si conclude niente. Le soglie le abbiamo scelte noi.
enum Numeri {
    static let minimoConfronto = 4, minimoViste = 100, minimoProva = 3, massimoProva = 6

    static func mediana(_ v: [Double]) -> Double? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted(), m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }
    static func uscito(_ p: VideoProject) -> Date { p.publishAt ?? p.createdAt }
    static func eta(_ p: VideoProject, _ adesso: Date) -> Double { adesso.timeIntervalSince(uscito(p)) / 3600 }

    /// Quale racconto tocca adesso. Per i video vecchi (app aggiornata, canale appena collegato) nessuno: si segnano e basta.
    static func traguardo(_ p: VideoProject, adesso: Date = Date()) -> Int? {
        let e = eta(p, adesso), gia = p.raccontati ?? []
        guard p.youtubeVideoId != nil else { return nil }
        if e >= 168, e < 24 * 14 { return gia.contains(168) ? nil : 168 }
        return e >= 48 && e < 168 && !gia.contains(48) ? 48 : nil
    }

    private static func intero(_ n: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "it_IT"); f.usesGroupingSeparator = true
        return f.string(from: NSNumber(value: n)) ?? "\(n)"
    }
    static func riga(_ p: VideoProject, permesso: Bool) -> String {
        let n = p.numeri
        var r = [n?.viste.map { "\(intero($0)) visualizzazioni" } ?? "visualizzazioni non lette"]
        if let x = n?.percento { r.append("in media ne guardano il \(Int(x.rounded()))%") }
        if let i = n?.iscritti { r.append("\(i) iscritti in piu'") }
        if n?.percento == nil { r.append(permesso ? "quanto lo guardano YouTube non l'ha ancora detto" : "per sapere quanto lo guardano serve il permesso delle statistiche (Canali > Monetizza > Leggi anche le ore)") }
        return r.joined(separator: ", ") + "."
    }
    /// Il secondo e la frase dove smettono di piu'.
    static func dove(_ p: VideoProject) -> String? {
        guard let c = p.numeri?.calo, let q = p.numeri?.perde, q >= 0.05, p.totalDuration > 0 else { return nil }
        let t = c * p.totalDuration
        var a = 0.0
        for s in p.shots { if t < a + s.duration { return "Smettono soprattutto al secondo \(Int(t)), su \"\(s.narration.prefix(60))\"." }; a += s.duration }
        return nil
    }

    /// Le tre righe: i numeri, il confronto con gli altri video del canale, cosa si fa adesso.
    static func treRighe(_ p: VideoProject, ore: Int, miei: [VideoProject], permesso: Bool, poi: String) -> String {
        let testa = "**\(p.youtubeTitle)**, \(ore == 48 ? "dopo 48 ore" : "dopo 7 giorni")"
        let altri = miei.filter { $0.id != p.id && $0.channelId == p.channelId && $0.isLong == p.isLong && uscito($0) < uscito(p) }.sorted { uscito($0) > uscito($1) }.prefix(10)
        var due: String
        let pc = altri.compactMap { $0.numeri?.percento }, vv = altri.compactMap { $0.numeri?.viste }.map(Double.init)
        if (p.numeri?.viste ?? 0) < minimoViste { due = "Pochi dati: con meno di \(minimoViste) visualizzazioni non si capisce ancora cosa ha funzionato." }
        else if let x = p.numeri?.percento, pc.count >= minimoConfronto, let m = mediana(pc) {
            due = x >= m * 1.1 ? "Lo guardano piu' del solito (di solito \(Int(m.rounded()))%): questo ha funzionato." : x <= m * 0.9 ? "Lo guardano meno del solito (di solito \(Int(m.rounded()))%)." : "E' nella media del canale."
        } else if let v = p.numeri?.viste, vv.count >= minimoConfronto, let m = mediana(vv), m > 0 {
            due = Double(v) >= m * 1.2 ? "Visto piu' del solito (di solito \(intero(Int(m))))." : Double(v) <= m * 0.8 ? "Visto meno del solito (di solito \(intero(Int(m))))." : "E' nella media del canale."
            if ore == 48 { due += " Gli altri sono fuori da piu' tempo: il confronto giusto e' a 7 giorni." }
        } else { due = "Pochi dati: per un confronto servono almeno \(minimoConfronto) video dello stesso tipo." }
        if let d = dove(p) { due += " " + d }
        return [testa, "1. " + riga(p, permesso: permesso), "2. " + due, "3. " + poi].joined(separator: "\n")
    }

    // MARK: una modifica per volta

    private static func misura(_ l: LevaCanale, _ p: VideoProject) -> Double? { l == .titolo ? p.numeri?.viste.map(Double.init) : p.numeri?.percento }
    /// Contano solo i video fuori da almeno 7 giorni e visti abbastanza.
    private static func validi(_ v: [VideoProject], _ l: LevaCanale, _ adesso: Date) -> [Double] {
        v.filter { eta($0, adesso) >= 168 && ($0.numeri?.viste ?? 0) >= minimoViste }.compactMap { misura(l, $0) }
    }
    /// Short e lunghi non si mescolano: di un lungo si guarda sempre una parte piu' piccola. Conta il tipo che ne ha di piu'.
    private static func delTipo(_ v: [VideoProject]) -> [VideoProject] { let l = v.filter(\.isLong), s = v.filter { !$0.isLong }; return l.count > s.count ? l : s }
    /// Cosa provare. nil = nessun motivo nei dati, o dati pochi.
    static func proponi(_ miei: [VideoProject], fatti: [Esperimento] = [], adesso: Date = Date()) -> (leva: LevaCanale, perche: String)? {
        let v = delTipo(miei.filter { eta($0, adesso) >= 168 && ($0.numeri?.viste ?? 0) >= minimoViste }).sorted { uscito($0) > uscito($1) }.prefix(10)
        guard v.count >= minimoConfronto else { return nil }
        let gia = Set(fatti.map(\.leva)), cali = v.compactMap { $0.numeri?.calo }, pc = v.compactMap { $0.numeri?.percento }
        let presto = cali.filter { $0 < 0.2 }.count
        if !gia.contains(LevaCanale.gancio.rawValue), cali.count >= minimoConfronto, presto * 3 >= cali.count * 2 { return (.gancio, "in \(presto) video su \(cali.count) smettono di piu' proprio all'inizio") }
        if pc.count >= minimoConfronto, let m = mediana(pc) {
            if !gia.contains(LevaCanale.durata.rawValue), m < 50 { return (.durata, "in media guardano il \(Int(m.rounded()))% dei video") }
            let viste = v.compactMap { $0.numeri?.viste }.map(Double.init)
            if !gia.contains(LevaCanale.titolo.rawValue), m >= 70, let mv = mediana(viste), mv < 1_000 { return (.titolo, "chi li apre li guarda (\(Int(m.rounded()))%), ma li aprono in pochi") }
        }
        return nil
    }
    enum Verdetto: Equatable { case aspetta(Int), tieni(String), lascia(String) }
    static func giudica(_ e: Esperimento, _ miei: [VideoProject], adesso: Date = Date()) -> Verdetto {
        guard let l = LevaCanale(rawValue: e.leva) else { return .lascia("non e' piu' una modifica che so provare") }
        let fuori = miei.filter { $0.youtubeVideoId != nil }
        let provati = delTipo(fuori.filter { $0.esperimento == e.id }), lungo = provati.first?.isLong
        let prima = fuori.filter { $0.esperimento == nil && uscito($0) < e.inizio && (lungo == nil || $0.isLong == lungo) }.sorted { uscito($0) > uscito($1) }.prefix(10).map { $0 }
        let con = validi(provati, l, adesso), senza = validi(prima, l, adesso)
        // se il confronto non potra' mai esserci si chiude, invece di aspettare per sempre
        if lungo != nil, senza.count < minimoProva, prima.filter({ eta($0, adesso) < 168 }).count + senza.count < minimoProva { return .lascia("non ho abbastanza video di prima, con i loro numeri, per un confronto") }
        if con.count < minimoProva, provati.filter({ eta($0, adesso) >= 168 }).count >= massimoProva { return .lascia("i video provati hanno troppo poche visualizzazioni, o YouTube non da' quel numero") }
        guard con.count >= minimoProva, senza.count >= minimoProva, let a = mediana(con), let b = mediana(senza), b > 0 else { return .aspetta(max(1, minimoProva - con.count)) }
        let meglio = con.filter { $0 > b }.count, u = l == .titolo ? " visualizzazioni" : "%"
        let conto = "\(Int(a.rounded()))\(u) contro \(Int(b.rounded()))\(u), meglio in \(meglio) video su \(con.count)"
        if a >= b * 1.1, meglio * 3 >= con.count * 2 { return .tieni(conto) }
        if a <= b || con.count >= massimoProva { return .lascia(conto) }
        return .aspetta(1)
    }

    // MARK: l'AI di YouTube Studio

    /// La domanda pronta da incollare. L'app non scrive e non tocca niente in Studio.
    static func domandaStudio(_ c: Channel, _ ultimo: VideoProject?) -> String {
        "Il mio canale parla di \(c.niche.prefix(120)). Guarda gli ultimi 28 giorni" + (ultimo.map { " e il video \"\($0.youtubeTitle)\"" } ?? "")
            + ". Dimmi con i numeri: 1) in che punto le persone smettono di guardare, 2) quali video portano iscritti, 3) con quali parole cercate mi trovano, 4) una sola cosa da cambiare nei prossimi video e perche'."
    }
    /// La risposta incollata e' un dato: se ne leggono percentuali e tema, le frasi non diventano mai ordini ne' regole.
    static func confronta(_ risposta: String, _ miei: [VideoProject], permesso: Bool) -> (testo: String, leva: LevaCanale?) {
        let t = ScriptParser.fold(String(risposta.prefix(6_000)))
        func c(_ m: String) -> Bool { t.range(of: m, options: .regularExpression) != nil }
        let leva: LevaCanale? = c(#"\b(?:primi (?:\d+ )?second|inizio|apertura|gancio|introduzion|hook)"#) ? .gancio : c(#"\b(?:titol|miniatur|copertin|clic|ctr)"#) ? .titolo : c(#"\b(?:durata|piu' cort|piu' brev|troppo lung|accorcia)"#) ? .durata : nil
        let re = try! NSRegularExpression(pattern: #"(\d{1,3}(?:[.,]\d+)?)\s?%"#)
        let detti = re.matches(in: t, range: NSRange(t.startIndex..., in: t)).prefix(8).compactMap { Range($0.range(at: 1), in: t).flatMap { Double(t[$0].replacingOccurrences(of: ",", with: ".")) } }
        let pc = miei.compactMap { $0.numeri?.percento }, cali = miei.compactMap { $0.numeri?.calo }
        var r = ["Ho letto la risposta di Studio come un consiglio, non come un ordine."]
        if let m = mediana(pc), pc.count >= minimoConfronto {
            r.append("I numeri letti da me: in media guardano il \(Int(m.rounded()))% dei video." + (detti.isEmpty ? "" : detti.contains { abs($0 - m) <= 5 } ? " Lo dice anche Studio." : " Le percentuali di Studio (\(detti.prefix(3).map { "\(Int($0.rounded()))%" }.joined(separator: ", "))) sono altre: possono misurare altro."))
        } else { r.append(permesso ? "Non ho ancora abbastanza numeri miei per controllarla: servono almeno \(minimoConfronto) video." : "Non posso controllarla: mi manca il permesso delle statistiche (Canali > Monetizza > Leggi anche le ore).") }
        guard let leva else { r.append("Non ci trovo una modifica che so provare e misurare (inizio, durata, titolo). Se vuoi una regola scrivimela con parole tue: \"da adesso...\"."); return (r.joined(separator: "\n"), nil) }
        if leva == .gancio, cali.count >= minimoConfronto { let n = cali.filter { $0 < 0.2 }.count; r.append("Smettono all'inizio in \(n) video su \(cali.count): " + (n * 2 >= cali.count ? "i miei numeri dicono lo stesso." : "i miei numeri non lo confermano.")) }
        r.append("Regola proposta: \"\(leva.istruzione)\". La provo sui prossimi \(minimoProva) video e la tengo solo se va meglio? Scrivi \"si'\" o \"no\".")
        return (r.joined(separator: "\n"), leva)
    }
}
