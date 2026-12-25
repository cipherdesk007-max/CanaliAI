import Foundation

/// Un passo che fa l'utente con le sue dita: cosa toccare, il testo pronto da copiare, il file da scegliere, la pagina che si apre.
struct GuidaPasso: Codable, Hashable, Identifiable {
    var id: String { titolo }
    var titolo: String
    var spiega: String
    var copia: String? = nil
    /// Percorso dentro Documents.
    var file: String? = nil
    var pagina: String? = nil
}

/// Il canale nuovo, una domanda alla volta. Solo dati e regole: si salva a ogni passo, quindi si riprende da qui anche dopo aver chiuso l'app.
/// L'API di YouTube NON crea canali (documento "youtube v3" rev. 20261222: channels ha solo list e update) e non cambia nome e foto:
/// quei tocchi li fa il proprietario, con i testi gia' pronti.
struct CanaleGuidato: Codable, Hashable {
    enum Passo: String, Codable { case tema, pubblico, nome, riassunto, crea, collega, verifica, applica, finito }
    var passo = Passo.tema
    var tema = ""
    var pubblico = "tutti"
    var lingua = "it-IT"
    var nome = ""
    var proposte: [String] = []
    /// Nomi per cui YouTube ha gia' un canale con lo stesso @.
    var occupati: [String]? = nil
    var descrizione = ""
    var parole: [String] = []
    var tono = "chiaro e curioso"
    var colori = 0
    var idee: [String] = []
    var foto: String? = nil
    var copertina: String? = nil
    /// Il canale dentro l'app e quelli YouTube che c'erano gia'.
    var locale: UUID? = nil
    var giaMiei: [String] = []
    var inizio = Date()
    var youtube: String? = nil
    var fatti: [String] = []

    static let lingue: [(String, String, String)] = [("italian", "it-IT", "italiano"), ("ingles", "en-US", "inglese"), ("spagnol", "es-ES", "spagnolo"), ("frances", "fr-FR", "francese"), ("tedesc", "de-DE", "tedesco"), ("portoghes", "pt-BR", "portoghese")]
    var nomeLingua: String { Self.lingue.first { $0.1 == lingua }?.2 ?? lingua }

    /// Si parte da quello che l'utente ha gia' detto: si chiede solo il resto.
    init(tema: String?, nome: String?, detto: String = "") {
        if let tema { self.tema = Self.bello(tema) }
        if let nome { self.nome = Self.nomePulito(nome) }
        let t = ScriptParser.fold(detto)
        if let l = Self.lingue.first(where: { t.contains("in \($0.0)") }) { lingua = l.1 }
        for (k, v) in [("simpatic", "simpatico e leggero"), ("divertent", "divertente"), ("serio", "serio e preciso"), ("epic", "epico"), ("misterios", "misterioso"), ("calm", "calmo e caldo")] where t.contains(k) { tono = v }
        if t.range(of: #"\bper (?:i )?bambini\b"#, options: .regularExpression) != nil { pubblico = "bambini (con i genitori)" }
        passo = self.tema.isEmpty ? .tema : .pubblico
    }

    static func bello(_ s: String) -> String {
        let x = s.trimmingCharacters(in: CharacterSet(charactersIn: " .,;:!?\"“”«»\n"))
        return x.prefix(1).uppercased() + x.dropFirst()
    }
    static func nomePulito(_ s: String) -> String {
        String(s.replacingOccurrences(of: "<", with: "").replacingOccurrences(of: ">", with: "").replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: CharacterSet(charactersIn: " .,;:\"“”«»")).prefix(50))
    }
    /// Il @nome: 3-30 lettere e numeri, senza accenti.
    static func handle(_ nome: String) -> String { String(ScriptParser.fold(nome).filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(30)) }

    var domanda: String {
        switch passo {
        case .tema: "Di cosa parla il canale nuovo? Bastano poche parole, per esempio \"storia di Roma\" o \"ricette veloci\"."
        case .pubblico: "Canale su **\(tema)**. A chi parla, e in che lingua? Per esempio \"ragazzi, in italiano\". Se va bene per tutti e in \(nomeLingua) scrivi \"decidi tu\"."
        case .nome: "Come lo chiamiamo?\n" + proposte.enumerated().map { "\($0.offset + 1). \($0.element)" + ((occupati ?? []).contains($0.element) ? " (su YouTube c'e' gia' un canale con questo @)" : "") }.joined(separator: "\n") + "\nScrivi il numero, oppure un nome tuo. Con \"altri nomi\" te ne propongo di nuovi."
        case .riassunto: "Va bene cosi'? Scrivi \"si'\" oppure cosa cambiare: \"cambia nome: …\", \"cambia descrizione: …\", \"cambia tono: …\", \"cambia colori\"."
        case .crea: "Crealo tu su YouTube con la guida (Google lo fa fare solo a te), poi scrivi \"fatto\"."
        case .collega: "Adesso lo collego all'app: si apre l'accesso di Google, scegli l'account e il canale **\(nome)**."
        case .verifica: "E' questo il canale nuovo?"
        case .applica: "Metto online descrizione, parole chiave e copertina? Scrivi \"si'\"."
        case .finito: "Il canale e' pronto."
        }
    }

    /// "cambia nome: Dino Facile" -> ("nome", "Dino Facile"). Le frasi sui video ("cambia la descrizione dell'ultimo video") non c'entrano.
    static func correzione(_ s: String) -> (che: String, testo: String)? {
        guard let m = try? NSRegularExpression(pattern: #"^\s*(?:no,?\s+)?(?:cambia|modifica|metti|correggi)\s+(?:il |la |i |gli )?(nome|descrizione|tono|colori|colore|pubblico|tema)(?=[\s:=]|$)\s*(:|=)?\s*(.*)$"#, options: [.caseInsensitive, .dotMatchesLineSeparators]).firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let k = Range(m.range(at: 1), in: s), let v = Range(m.range(at: 3), in: s) else { return nil }
        var x = s[v].trimmingCharacters(in: .whitespacesAndNewlines)
        if m.range(at: 2).location == NSNotFound {
            if ScriptParser.fold(x).range(of: #"^(?:d|a)(?:el|ell[aoe']|ei|egli|i|gli|l|ll[aoe']|d)?'? ?.*\b(?:video|short|shorts|tutti)\b"#, options: .regularExpression) != nil { return nil }
            x = ScriptParser.replace(#"^(?:in|con)\s+"#, in: x, with: "")
        }
        return (s[k].lowercased(), x)
    }

    enum Esito: Equatable { case avanti, altriNomi, aggiorna, annulla, chiedi(String) }

    /// La risposta dell'utente al passo di adesso.
    mutating func rispondi(_ messaggio: String) -> Esito {
        let s = messaggio.trimmingCharacters(in: .whitespacesAndNewlines), t = ScriptParser.fold(s).trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        func e(_ p: String) -> Bool { t.range(of: "^(?:\(p))$", options: .regularExpression) != nil }
        if e(#"annulla(?: tutto)?|lascia (?:stare|perdere)|non (?:lo )?voglio piu.*|basta|esci|niente canale"#) { return .annulla }
        let decidi = e(#"(?:decidi|scegli|fai|pensaci) tu|quello che vuoi|come vuoi|va bene|ok|si|per tutti|tutti|boh|non (?:lo )?so"#)
        if e(#"(?:torna )?indietro"#) {
            passo = passo == .riassunto ? .nome : passo == .nome ? .pubblico : .tema
            return .chiedi(domanda)
        }
        // le correzioni valgono a ogni passo, non solo davanti al riassunto
        if [.pubblico, .nome, .riassunto].contains(passo), let (che, x) = Self.correzione(s) {
            if che.hasPrefix("color") { colori += 1; return .aggiorna }
            guard x.count >= 2 else { return .chiedi("Scrivi anche il testo nuovo, per esempio \"cambia \(che): …\".") }
            switch che {
            case "nome": nome = Self.nomePulito(x); if passo == .nome { passo = .riassunto }
            case "descrizione": descrizione = String(x.prefix(1_000))
            case "tono": tono = String(x.prefix(80)); descrizione = ""
            case "pubblico": pubblico = String(x.prefix(80)); descrizione = ""; if passo == .pubblico { passo = nome.isEmpty ? .nome : .riassunto }
            default: tema = String(Self.bello(x).prefix(120)); descrizione = ""; idee = []; proposte = []
            }
            return .aggiorna
        }
        switch passo {
        case .tema:
            if decidi { return .chiedi("Il tema devi dirmelo tu: di cosa ti piacerebbe parlare?") }
            let x = ScriptParser.replace(#"^(?:di |su |sul |sulla |sui |sulle |sugli |sullo |sull'|parla di |che parla di |vorrei parlare di |voglio parlare di |un canale (?:di|su) )+"#, in: s, with: "")
            guard x.count >= 3, !ScriptParser.content(x).isEmpty else { return .chiedi(domanda) }
            tema = String(Self.bello(x).prefix(120)); passo = .pubblico
            return .avanti
        case .pubblico:
            if !decidi {
                if let l = Self.lingue.first(where: { t.contains($0.0) }) { lingua = l.1 }
                let x = ScriptParser.replace(#"[,;]?\s*(?:e )?(?:tutto )?(?:in (?:lingua )?)?(?:italiano|inglese|spagnolo|francese|tedesco|portoghese)\b"#, in: s, with: "").trimmingCharacters(in: CharacterSet(charactersIn: " ,.;"))
                let y = ScriptParser.replace(#"^(?:parla )?(?:a |ai |agli |alle |per )"#, in: x, with: "")
                if y.count >= 3 { pubblico = String(y.prefix(80)) }
            }
            passo = nome.isEmpty ? .nome : .riassunto
            return .avanti
        case .nome:
            if e(#"(?:altri|dammi altri|proponi altri|altre)(?: nomi| proposte)?|nessuno|non mi piac\w+"#) { return .altriNomi }
            let num = ["primo": 1, "prima": 1, "secondo": 2, "seconda": 2, "terzo": 3, "terza": 3, "quarto": 4, "quarta": 4, "ultimo": proposte.count, "ultima": proposte.count]
            if let r = t.range(of: #"^(?:il |la |numero |n |il numero )*(\d|primo|secondo|terzo|quarto|ultimo|prima|seconda|terza|quarta|ultima)(?: va bene| mi piace)?$"#, options: .regularExpression) {
                let w = t[r].split(separator: " ").map(String.init)
                if let k = w.compactMap({ Int($0) ?? num[$0] }).first, proposte.indices.contains(k - 1) { nome = proposte[k - 1] } else { return .chiedi("Il numero va da 1 a \(proposte.count), oppure scrivi un nome tuo.") }
            } else if decidi { nome = proposte.first { !(occupati ?? []).contains($0) } ?? proposte.first ?? Self.nomePulito(tema) }
            else {
                let x = Self.nomePulito(ChatBrain.quotedOrCalled(s) ?? ScriptParser.replace(#"^(?:chiamiamolo|lo chiamiamo|chiamalo|mi piace|voglio|facciamo|usa|metti)\s+"#, in: s, with: ""))
                guard x.count >= 2, x.contains(where: \.isLetter) else { return .chiedi("Il nome deve avere almeno due lettere.") }
                nome = x
            }
            passo = .riassunto
            return .avanti
        case .riassunto:
            return .chiedi(domanda)
        case .crea, .collega, .verifica, .applica, .finito: return .chiedi(domanda)
        }
    }

    // MARK: testi di riserva, senza modello

    /// Nomi corti dal tema: parole vere, nessuno gia' proposto.
    static func nomi(_ tema: String, gia: [String] = [], giro: Int = 0) -> [String] {
        let w = tema.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !ScriptParser.content($0).isEmpty }
        let a = (w.max { $0.count < $1.count } ?? "Idee"), b = w.prefix(2).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " "), A = a.prefix(1).uppercased() + a.dropFirst()
        let forme = ["\(b) in Breve", "\(A) Facile", "Pillole di \(A)", "\(b) 3D", "Dentro \(A)", "\(A) da Vicino", "Un Minuto di \(A)", "Mondo \(A)", "\(A) Svelato", "Atlante \(A)", "\(A) Lampo", "Zoom \(A)"]
        return Array((forme[(giro * 4 % forme.count)...] + forme[..<(giro * 4 % forme.count)]).filter { x in !gia.contains(x) }.prefix(4))
    }
    /// Nomi scritti dal modello: puliti, corti, tutti diversi.
    static func nomiBuoni(_ l: [String], gia: [String]) -> [String] {
        l.map(nomePulito).reduce(into: []) { o, x in if (3...30).contains(x.count), handle(x).count >= 3, !(gia + o).contains(where: { handle($0) == handle(x) }) { o.append(x) } }
    }
    var descrizioneDiRiserva: String { "\(nome): \(tema.lowercased()), con video 3D brevi e spiegati bene. Per \(pubblico). Video fatti con immagini 3D e voce sintetica.\n\nIscriviti per non perdere il prossimo." }
    var paroleDiRiserva: [String] { Array(([nome, tema] + ScriptParser.content(tema)).reduce(into: [String]()) { o, x in if !o.contains(where: { $0.lowercased() == x.lowercased() }) { o.append(x) } }.prefix(10)) }

    func scheda(voce: String) -> [String] {
        ["Nome: \(nome)", "Tema: \(tema)", "Pubblico: \(pubblico) · lingua: \(nomeLingua)", "Tono: \(tono)", "Colori: \(Palette.all[colori % Palette.all.count].0) · voce: \(voce)",
         "Descrizione: \(descrizione)", "Parole chiave: \(parole.joined(separator: ", "))"]
            + (idee.isEmpty ? ["Primi video: li decidiamo dopo (serve il modello AI)"] : ["Primi \(idee.count) video: " + idee.enumerated().map { "\($0.offset + 1)) \($0.element)" }.joined(separator: "  ")])
    }

    // MARK: quello che tocca all'utente

    /// Passi dalla guida ufficiale "Create a YouTube channel" (support.google.com/youtube/answer/1646861).
    var guida: [GuidaPasso] {
        [GuidaPasso(titolo: "Salva la foto profilo", spiega: "Tocca Salva o condividi e poi \"Salva immagine\": su YouTube la scegli dal rullino.", file: foto),
         GuidaPasso(titolo: "Entra in YouTube", spiega: "Si apre la pagina dei tuoi canali. Se chiede l'accesso, entra con il tuo account Google: la password la scrivi solo li', l'app non la vede.", pagina: "https://www.youtube.com/channel_switcher"),
         GuidaPasso(titolo: "Tocca \"Crea un canale\"", spiega: "Se non lo vedi: tocca la tua foto, Impostazioni, Account, \"Aggiungi o gestisci i tuoi canali\", poi \"Crea un canale\".", pagina: "https://www.youtube.com/account"),
         GuidaPasso(titolo: "Incolla il nome", spiega: "Tocca Copia, poi tieni premuto sul campo Nome e scegli Incolla.", copia: nome),
         GuidaPasso(titolo: "Scegli il @nome", spiega: "YouTube ne propone uno. Se questo e' libero usa questo, altrimenti aggiungi un numero.", copia: "@" + Self.handle(nome)),
         GuidaPasso(titolo: "Metti la foto e conferma", spiega: "Tocca la foto, scegli quella salvata, poi tocca tu il bottone per creare il canale."),
         GuidaPasso(titolo: "Torna qui e scrivi \"fatto\"", spiega: "Descrizione, parole chiave e copertina le metto io con l'API ufficiale, dopo che le hai approvate.")]
    }

    enum Riconosciuto: Equatable { case nuovo, dubbio(String), vecchio }
    /// Il canale appena collegato e' davvero quello creato adesso?
    func riconosci(id: String, titolo: String, creato: Date?) -> Riconosciuto {
        if giaMiei.contains(id) { return .vecchio }
        let stesso = Self.handle(titolo) == Self.handle(nome)
        guard let creato else { return stesso ? .nuovo : .dubbio("si chiama \"\(titolo)\"") }
        if creato >= inizio.addingTimeInterval(-86_400) { return stesso ? .nuovo : .dubbio("e' nuovo ma si chiama \"\(titolo)\" invece di \"\(nome)\"") }
        let f = DateFormatter(); f.locale = Locale(identifier: "it_IT"); f.dateFormat = "d MMMM yyyy"
        return .dubbio("\"\(titolo)\" esiste dal \(f.string(from: creato))")
    }
}
