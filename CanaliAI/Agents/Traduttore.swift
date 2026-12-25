import Foundation

/// Traduzioni di un video fatte dal modello sul telefono. Un modello piccolo puo' saltare righe, cambiare numeri o rispondere nella
/// lingua sbagliata: qui si controlla tutto riga per riga e si richiedono solo le righe sbagliate. Se alla fine qualcosa non torna,
/// quella lingua NON si carica.
enum Traduttore {
    struct Lingua: Identifiable, Hashable {
        var id: String
        /// Nome in italiano (per l'app) e nella lingua stessa (nome della traccia su YouTube).
        var nome: String
        var proprio: String
        /// Parole piccole frequenti, senza accenti; per gli alfabeti non latini basta l'alfabeto.
        var spie: Set<String> = []
        var alfabeto: ClosedRange<UInt32>? = nil
        /// "Capitoli" nella descrizione.
        var capitoli: String
    }
    private static func p(_ s: String) -> Set<String> { Set(s.split(separator: " ").map(String.init)) }
    /// Le lingue che parlano sia il modello sia la voce naturale.
    static let lingue: [Lingua] = [
        Lingua(id: "it", nome: "Italiano", proprio: "Italiano", spie: p("il lo gli di che sono della del nel perche non piu una un per come ogni e la si ma con questo anche i degli dei alla al"), capitoli: "Capitoli"),
        Lingua(id: "en", nome: "Inglese", proprio: "English", spie: p("the of and is are to in it that you how why what a this with for on was has have but not from its your he they"), capitoli: "Chapters"),
        Lingua(id: "es", nome: "Spagnolo", proprio: "Español", spie: p("el los las que y es por una un como mas del en la se de con para pero no su este tiene al sus lo hay muy"), capitoli: "Capítulos"),
        Lingua(id: "fr", nome: "Francese", proprio: "Français", spie: p("le les des et est une un que pourquoi dans pour du la de il ne pas qui sur avec ce son sont mais plus vous au"), capitoli: "Chapitres"),
        Lingua(id: "de", nome: "Tedesco", proprio: "Deutsch", spie: p("der die das und ist nicht wie warum ein eine den mit im zu auf von sich es dem aber hat fur auch sie er sind"), capitoli: "Kapitel"),
        Lingua(id: "pt", nome: "Portoghese", proprio: "Português", spie: p("o os as que e em uma um por como nao mais do da de para com no na se seu mas ele tem ao foi sao dos"), capitoli: "Capítulos"),
        Lingua(id: "nl", nome: "Olandese", proprio: "Nederlands", spie: p("de het een en van is dat niet in op te zijn met voor maar ook je die er aan heeft hoe waarom"), capitoli: "Hoofdstukken"),
        Lingua(id: "pl", nome: "Polacco", proprio: "Polski", spie: p("i w nie na jest to sie z do ze jak ale co tak o za dla od przez ktory sa jego czy"), capitoli: "Rozdziały"),
        Lingua(id: "ro", nome: "Rumeno", proprio: "Română", spie: p("si in de la cu nu este un o care pe din ca mai sunt pentru dar ce sau lui a au"), capitoli: "Capitole"),
        Lingua(id: "tr", nome: "Turco", proprio: "Türkçe", spie: p("bir ve bu da de icin ile ne cok daha ama gibi var en o mi olarak kadar her sonra"), capitoli: "Bölümler"),
        Lingua(id: "id", nome: "Indonesiano", proprio: "Bahasa Indonesia", spie: p("yang dan di ini itu dengan untuk dari tidak dalam ke pada adalah akan bisa ada juga lebih karena"), capitoli: "Bab"),
        Lingua(id: "ru", nome: "Russo", proprio: "Русский", alfabeto: 0x400...0x4FF, capitoli: "Главы"),
        Lingua(id: "ar", nome: "Arabo", proprio: "العربية", alfabeto: 0x600...0x6FF, capitoli: "الفصول"),
        Lingua(id: "hi", nome: "Hindi", proprio: "हिन्दी", alfabeto: 0x900...0x97F, capitoli: "अध्याय"),
        Lingua(id: "ja", nome: "Giapponese", proprio: "日本語", alfabeto: 0x3040...0x30FF, capitoli: "チャプター"),
        Lingua(id: "ko", nome: "Coreano", proprio: "한국어", alfabeto: 0xAC00...0xD7AF, capitoli: "챕터"),
    ]
    static func lingua(_ codice: String) -> Lingua? { let c = String(codice.prefix(2)).lowercased(); return lingue.first { $0.id == c } }
    /// Le lingue in piu' di un canale, senza la sua e senza doppioni.
    static func richieste(_ c: Channel) -> [Lingua] {
        var viste = Set([String(c.language.prefix(2)).lowercased()])
        return (c.lingueExtra ?? []).compactMap { lingua($0) }.filter { viste.insert($0.id).inserted }
    }

    // MARK: - Di che lingua e'

    /// La lingua piu' probabile di un testo; nil se e' troppo corto o in dubbio.
    static func riconosci(_ testo: String) -> String? {
        let lettere = testo.unicodeScalars.filter { $0.properties.isAlphabetic }
        guard !lettere.isEmpty else { return nil }
        for l in lingue { if let a = l.alfabeto, Double(lettere.filter { a.contains($0.value) }.count) / Double(lettere.count) > (l.id == "ja" ? 0.25 : 0.5) { return l.id } }
        if lettere.filter({ $0.value > 0x24F }).count * 2 > lettere.count { return nil }
        let w = ScriptParser.words(testo)
        let voti = lingue.filter { !$0.spie.isEmpty }.map { l in (l.id, w.filter { l.spie.contains($0) }.count) }.sorted { $0.1 > $1.1 }
        return voti[0].1 >= 2 && voti[0].1 > voti[1].1 ? voti[0].0 : nil
    }

    // MARK: - Numeri e nomi

    /// "1.250", "1,250" e "1 250" sono lo stesso numero; "3,5" e "3.5" pure.
    static func numeri(_ s: String) -> [String] {
        let re = try! NSRegularExpression(pattern: #"\d+(?:[.,'\u00A0\u202F ]\d{3}(?!\d))+(?:[.,]\d+)?|\d+(?:[.,:]\d+)?"#)
        // cifre di altri alfabeti (arabo, hindi) riportate alle nostre
        let t = String(s.map { c in c.isWholeNumber && !c.isASCII ? c.wholeNumberValue.map { Character(String($0 % 10)) } ?? c : c }), ns = t as NSString
        return re.matches(in: t, range: NSRange(location: 0, length: ns.length)).map { m in
            var x = ns.substring(with: m.range)
            if let r = x.range(of: #"[.,'\u00A0\u202F ]\d{3}(?!\d)"#, options: .regularExpression), !r.isEmpty { x = x.replacingOccurrences(of: #"[.,'\u00A0\u202F ](?=\d{3}(?!\d))"#, with: "", options: .regularExpression) }
            return x.replacingOccurrences(of: ",", with: ".")
        }
    }

    /// Nomi che cambiano da una lingua all'altra: una riga = la stessa cosa.
    private static let nomiUguali: [Set<String>] = [
        "terra earth tierra terre erde aarde ziemia pamant dunya bumi", "luna moon lune mond lua maan ksiezyc ay bulan", "sole sun sol soleil sonne zon slonce soare gunes matahari", "marte mars marzo", "venere venus wenus", "giove jupiter jowisz",
        "saturno saturn saturne satürn", "mercurio mercury mercure merkur merkurius", "nettuno neptune neptuno neptun", "urano uranus", "italia italy italie italien italië wlochy italya", "roma rome rom rzym", "francia france frankreich franca frankrijk francja",
        "germania germany alemania allemagne deutschland alemanha duitsland niemcy", "spagna spain espana espagne spanien espanha spanje hiszpania", "inghilterra england inglaterra angleterre", "londra london londres", "parigi paris", "giappone japan japon japao japonia",
        "cina china chine chiny", "russia rusia russie russland", "america americas amerique amerika", "europa europe europi", "africa afrique afrika", "asia asie asien azja", "egitto egypt egipto egypte agypten egito egipt", "grecia greece grece griechenland grecja",
        "stati states estados etats staaten staten", "uniti united unidos unis vereinigte verenigde", "regno kingdom reino royaume konigreich", "ai ia ki", "dna adn dns", "onu un uno", "ue eu", "usa eeuu eua", "medioevo middle medieval media moyen mittelalter",
        "natale christmas navidad noel weihnachten natal", "new nuova nueva nouvelle neue nova", "san saint sao sankt", "monte mount mont", "oceano ocean ozean oceaan", "guerra war guerre krieg", "mondiale world mundial weltkrieg", "seconda second segunda zweite zweiter", "prima first primera premiere erste erster",
    ].map { Set($0.split(separator: " ").map { ScriptParser.fold(String($0)) }) }

    static func nomeRimasto(_ nome: String, in testo: String) -> Bool {
        let n = ScriptParser.fold(nome), ws = ScriptParser.words(testo)
        if ws.contains(n) || ScriptParser.fold(testo).replacingOccurrences(of: " ", with: "").contains(n) { return true }
        if let g = nomiUguali.first(where: { $0.contains(n) }), ws.contains(where: { g.contains($0) }) { return true }
        // Beethovens, Einstein's, Pitagora/Pythagoras: stessa radice o quasi le stesse consonanti
        return ws.contains { w in
            let k = zip(w, n).prefix { $0.0 == $0.1 }.count
            return (n.count >= 4 && k >= max(4, n.count - 2)) || (n.count >= 5 && k >= 3 && abs(w.count - n.count) <= 3 && Set(w).intersection(Set(n)).count * 10 >= Set(n).count * 7)
        }
    }

    // MARK: - Controllo di una riga

    static func problemi(_ fonte: String, _ tradotta: String, da: Lingua, a: Lingua) -> [String] {
        let t = tradotta.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return fonte.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : ["riga vuota"] }
        var out: [String] = []
        var restano = numeri(t)
        for n in numeri(fonte) { if let i = restano.firstIndex(of: n) { restano.remove(at: i) } else { out.append("manca il numero \(n)") } }
        // numeri in piu': solo se nella frase erano scritti a parole ("due" -> "2")
        let aParole = Grounding.numbers(fonte).map { q -> Double in switch q.what { case .value(let v): return v; case .century(let c): return Double(c) } }
        func detto(_ n: String) -> Bool { Double(n).map { x in aParole.contains { v in x == v || (v >= 1000 && (x * 1e3 == v || x * 1e6 == v || x * 1e9 == v)) } } ?? false }
        for n in restano where !detto(n) { out.append("numero inventato \(n)") }
        // in un altro alfabeto i nomi si scrivono in un altro modo: si guardano solo negli alfabeti latini
        if a.alfabeto == nil { for n in Set(Grounding.names(fonte)).sorted() where !nomeRimasto(n, in: t) { out.append("manca il nome \(n)") } }
        for m in marcatori(fonte) where !t.contains(m) { out.append("manca \(m)") }
        let k = Double(t.count) / Double(max(1, fonte.count)), corta = a.id == "ja" || a.id == "ko"
        if fonte.count >= 20 && (k < (corta ? 0.15 : 0.4) || k > 2.3) { out.append(k < 1 ? "traduzione troppo corta" : "traduzione troppo lunga") }
        let x = ScriptParser.words(fonte), y = Set(ScriptParser.words(t))
        if x.count >= 4 && Double(x.filter { y.contains($0) }.count) / Double(x.count) >= 0.8 { out.append("non tradotta") }
        else if let l = riconosci(t), l != a.id, l == da.id || ScriptParser.words(t).count >= 8 { out.append("lingua sbagliata (\(l))") }
        if t.contains("<") || t.contains(">") || t.contains("|") { out.append("simboli non ammessi") }
        return out
    }
    private static func marcatori(_ s: String) -> [String] {
        let re = try! NSRegularExpression(pattern: #"https?://\S+|#[\p{L}\p{N}_]+"#)
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range, in: s).map { String(s[$0]) } }
    }

    // MARK: - Domanda e risposta

    static func domanda(_ righe: [(n: Int, testo: String)], da: Lingua, a: Lingua, note: [Int: [String]] = [:]) -> (system: String, prompt: String) {
        let nomi = Set(righe.flatMap { Grounding.names($0.testo) }).sorted()
        var q = "Traduci in \(a.nome.lowercased()) (\(a.proprio)) queste righe di un video. Una riga di risposta per ogni riga, con lo stesso numero davanti.\n"
            + "Non cambiare numeri, date e nomi. Frasi naturali e corte, da leggere ad alta voce.\n"
        if !nomi.isEmpty { q += "Nomi da tenere: \(nomi.prefix(12).joined(separator: ", "))\n" }
        for r in righe { if let p = note[r.n], !p.isEmpty { q += "Attenzione alla riga \(r.n): \(p.joined(separator: ", ")).\n" } }
        q += "\n" + righe.map { "\($0.n)| \($0.testo)" }.joined(separator: "\n")
        return ("Sei un traduttore. Lingua di partenza: \(da.nome.lowercased()). Lingua di arrivo: \(a.nome.lowercased()). Rispondi solo con le righe tradotte, nel formato numero| testo.", q)
    }

    static func leggi(_ risposta: String) -> [Int: String] {
        var out: [Int: String] = [:]
        for r in risposta.split(whereSeparator: \.isNewline).map(String.init) {
            guard let m = r.range(of: #"^\s*\d+\s*[|.):]\s*"#, options: .regularExpression), let n = Int(r[m].filter(\.isASCII).filter(\.isNumber)) else { continue }
            let t = r[m.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " |").union(.whitespaces))
            if out[n] == nil && !t.isEmpty { out[n] = t }   // riga ripetuta: vale la prima
        }
        return out
    }

    // MARK: - Un video intero

    /// Cambia se cambia anche solo una parola del testo di partenza (FNV-1a: uguale a ogni avvio, a differenza di hashValue).
    static func impronta(_ p: VideoProject) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in ([p.youtubeTitle, p.descriptionWithoutChapters] + (p.chapters ?? []) + p.shots.map(\.narration)).joined(separator: "\u{1}").utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return String(h, radix: 16)
    }
    /// Traduzioni che si possono usare adesso: controlli passati e testo non cambiato.
    static func buone(_ p: VideoProject, _ c: Channel) -> [Traduzione] {
        let i = impronta(p), volute = Set(richieste(c).map(\.id))
        return (p.traduzioni ?? []).filter { $0.problemi.isEmpty && $0.impronta == i && volute.contains($0.lingua) && $0.righe.count == p.shots.count }
    }
    static func mancanti(_ p: VideoProject, _ c: Channel) -> [Lingua] {
        // una lingua gia' provata e non riuscita su questo stesso testo non si riprova a ogni giro
        let i = impronta(p), fatte = Set((p.traduzioni ?? []).filter { $0.impronta == i }.map(\.lingua))
        return richieste(c).filter { !fatte.contains($0.id) }
    }

    /// Hashtag in coda: non si traducono, si rimettono uguali.
    static func separaHashtag(_ s: String) -> (testo: String, coda: String) {
        guard let r = s.range(of: #"(?:\s*#[\p{L}\p{N}_]+)+\s*$"#, options: .regularExpression) else { return (s, "") }
        return (String(s[..<r.lowerBound]).trimmingCharacters(in: .whitespaces), s[r].trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static let gruppo = 8
    /// `chiedi` = il modello. Restituisce sempre una Traduzione: con `problemi` pieni se non e' utilizzabile.
    static func traduci(_ p: VideoProject, da: Lingua, a: Lingua, chiedi: (String, String) async throws -> String) async throws -> Traduzione {
        var t = Traduzione(lingua: a.id, impronta: impronta(p))
        let (titolo, codaTitolo) = separaHashtag(p.youtubeTitle)
        let paragrafi = p.descriptionWithoutChapters.components(separatedBy: "\n").map { separaHashtag($0) }
        let capitoli = p.chapters ?? []
        let fonte = [titolo] + paragrafi.map(\.testo) + capitoli + p.shots.map { $0.narration.replacingOccurrences(of: "\n", with: " ") }
        var fatto = [String?](repeating: nil, count: fonte.count), guai = [Int: [String]](), uguale = Set<Int>()
        // vuote, solo simboli o solo un indirizzo: restano com'erano
        for i in fonte.indices where !fonte[i].contains(where: \.isLetter) || fonte[i].range(of: #"^\s*https?://\S+\s*$"#, options: .regularExpression) != nil { fatto[i] = fonte[i]; uguale.insert(i) }
        for giro in 0..<3 {
            let da_fare = fonte.indices.filter { fatto[$0] == nil }
            if da_fare.isEmpty { break }
            let n = giro == 0 ? gruppo : giro == 1 ? 3 : 1   // le righe difficili si richiedono in pochi pezzi
            for s in stride(from: 0, to: da_fare.count, by: n) {
                try Task.checkCancellation()
                let blocco = da_fare[s..<min(da_fare.count, s + n)]
                let q = domanda(blocco.map { ($0 + 1, fonte[$0]) }, da: da, a: a, note: guai.reduce(into: [:]) { $0[$1.key + 1] = $1.value })
                let r = leggi(try await chiedi(q.system, q.prompt))
                for i in blocco {
                    guard let x = r[i + 1] else { guai[i] = ["riga mancante"]; continue }
                    let g = problemi(fonte[i], x, da: da, a: a)
                    if g.isEmpty { fatto[i] = x; guai[i] = nil } else { guai[i] = g }
                }
            }
        }
        for i in guai.keys.sorted() { t.problemi.append("\(dove(i, paragrafi.count, capitoli.count)): \((guai[i] ?? []).joined(separator: ", "))") }
        let v = fatto.map { $0 ?? "" }, dopo = 1 + paragrafi.count
        t.titolo = pulito([v[0], codaTitolo].filter { !$0.isEmpty }.joined(separator: " "))
        t.descrizione = pulito(zip(v[1..<dopo], paragrafi).map { x, y in [x, y.coda].filter { !$0.isEmpty }.joined(separator: " ") }.joined(separator: "\n"))
        t.capitoli = Array(v[dopo..<(dopo + capitoli.count)])
        t.righe = Array(v[(dopo + capitoli.count)...])
        if t.titolo.count > 100 {
            // si puo' togliere solo la coda di hashtag, mai tagliare il titolo a meta'
            if v[0].count <= 100 { t.titolo = pulito(v[0]) } else { t.problemi.append("titolo: oltre 100 caratteri") }
        }
        // la lingua si riconosce bene solo su tanto testo: ultimo controllo su tutto insieme
        let tutto = t.righe.joined(separator: " ")
        if t.problemi.isEmpty, ScriptParser.words(tutto).count >= 12 || a.alfabeto != nil, riconosci(tutto) != a.id { t.problemi.append("la lingua non sembra \(a.nome.lowercased())") }
        return t
    }
    private static func dove(_ i: Int, _ paragrafi: Int, _ capitoli: Int) -> String {
        if i == 0 { return "titolo" }
        if i <= paragrafi { return "descrizione" }
        if i <= paragrafi + capitoli { return "capitolo \(i - paragrafi)" }
        return "frase \(i - paragrafi - capitoli)"
    }
    private static func pulito(_ s: String) -> String { s.replacingOccurrences(of: "<", with: "").replacingOccurrences(of: ">", with: "") }

    /// Descrizione finale in un'altra lingua: capitoli con gli stessi minuti e nota sulla voce AI.
    static func descrizione(_ t: Traduzione, _ p: VideoProject) -> String {
        var q = p
        q.description = t.descrizione
        q.chapters = t.capitoli.isEmpty ? nil : t.capitoli
        let testo = p.isLong ? RuleBook.withChapters(q).replacingOccurrences(of: VideoProject.chaptersMarker, with: "\n\n\(lingua(t.lingua)?.capitoli ?? "Chapters"):\n") : t.descrizione
        return VoiceDisclosure.description(testo, language: t.lingua)
    }
}

extension AgentTeam {
    /// 5c. TRADUTTORE: le lingue in piu' del canale. Va chiamato con il modello gia' in memoria.
    func traduttore(_ p: inout VideoProject, channel: Channel) async {
        let voglio = Traduttore.mancanti(p, channel)
        guard let engine, !voglio.isEmpty, let da = Traduttore.lingua(channel.language) else { return }
        for a in voglio {
            await log("Traduttore", "traduco in \(a.nome.lowercased())")
            do {
                let t = try await Traduttore.traduci(p, da: da, a: a) { try await engine.complete(system: $0, prompt: $1) }
                p.traduzioni = (p.traduzioni ?? []).filter { $0.lingua != a.id } + [t]
                await log("Traduttore", t.problemi.isEmpty ? "\(a.nome): \(t.righe.count) frasi, controlli passati" : "\(a.nome): non la carico, \(t.problemi.count) righe non vanno (\(t.problemi.prefix(3).joined(separator: "; ")))")
            } catch {
                await log("Traduttore", "\(a.nome): fermato (\(error.localizedDescription))")
                return
            }
        }
    }
}
