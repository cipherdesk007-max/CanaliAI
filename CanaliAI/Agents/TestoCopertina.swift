import Foundation

/// Le parole della copertina: 2-4, enormi, e soprattutto vere. Le propone il modello, le controlla il codice: ogni parola che conta
/// deve stare nella STESSA frase del copione (o nel titolo), cosi' la copertina promette solo quello che il video dice davvero.
enum TestoCopertina {
    static let massimoLettere = 28

    /// Parole che cambiano la promessa: se ci sono, devono esserci anche nella frase.
    private static let assolute: Set<String> = Set("""
    non no mai sempre nessuno nessun nessuna tutti tutte tutto solo unico unica primo prima ultimo ultima senza gratis morto morte vietato segreto piu meno meglio peggio contro \
    not never always nobody none all only first last without free dead banned secret more less best worst no nunca siempre nadie todos solo gratis jamais toujours rien nie immer nur kein keine nao sempre
    """.split(whereSeparator: { $0.isWhitespace }).map(String.init))
    private static let negazioni: Set<String> = ["non", "mai", "nessuno", "nessun", "nessuna", "senza", "not", "never", "no", "without", "nunca", "sin", "jamais", "sans", "nicht", "kein", "keine", "ohne", "nao", "sem"]
    /// Frasi da esca, vietate sempre.
    private static let esche = #"\b(?:shock|choc|omg|wow|clicca\w*|click|guarda (?:fino|subito|qui)|non (?:ci )?crede\w*|incredibil\w*|pazzesc\w*|assurd\w*|urgente|you won'?t believe|insane|iscriv\w*|subscribe)\b"#

    private static func numeri(_ s: String) -> [String] {
        ScriptParser.words(s.replacingOccurrences(of: #"(?<=\d)[.,' ](?=\d{3}\b)"#, with: "", options: .regularExpression)).filter { $0.contains(where: \.isNumber) }
    }

    /// nil = va bene; altrimenti il motivo, in parole semplici.
    static func problema(_ testo: String, righe: [String], titolo: String) -> String? {
        let ps = ScriptParser.spoken(testo).filter { $0.contains { $0.isLetter || $0.isNumber } }
        if ps.isEmpty { return "manca il testo" }
        if ps.count > 4 { return "piu' di 4 parole" }
        if testo.count > massimoLettere { return "troppo lungo: in piccolo non si legge" }
        if ScriptParser.find(esche, in: ScriptParser.fold(testo)) != nil && ScriptParser.find(esche, in: ScriptParser.fold(righe.joined(separator: " "))) == nil { return "parole da esca: il video non le dice" }
        if ScriptParser.content(testo).isEmpty { return "non dice niente" }
        if let w = straniera(testo, righe: righe, titolo: titolo) { return "\"\(w)\" non e' una parola italiana" }
        return frase(testo, righe: righe, titolo: titolo) == nil ? "promette qualcosa che il video non dice" : nil
    }

    /// Parole inglesi in -ing che in italiano si usano davvero.
    private static let prestiti: Set<String> = Set("marketing trading streaming gaming phishing hacking shopping training coaching ranking rating branding learning computing camping parking jogging casting leasing banking bowling zapping doping piercing lifting peeling brainstorming mining staking crowdfunding fracking bullying stalking mobbing restyling smishing spoofing ghosting overthinking multitasking networking screening clustering spamming ring king ping".split(separator: " ").map(String.init))
    /// In un video in italiano: la parola che italiana non e' ("PROVING VECCHIE"), o nil. Sta scritta uguale nel video? Allora va bene, tranne una forma inglese in -ing detta una volta sola.
    /// Se no il modello l'ha cambiata, e una forma italiana di una parola del video finisce per vocale e non ha j, k, w, x, y.
    static func straniera(_ testo: String, righe: [String], titolo: String) -> String? {
        let tutto = ([titolo] + righe).joined(separator: " ")
        guard ScriptParser.language(tutto) == "it" else { return nil }
        let dette = ScriptParser.words(tutto), nelTitolo = Set(ScriptParser.words(titolo)), nomi = Set(righe.flatMap { ScriptParser.spoken($0).dropFirst() }.filter { $0.first?.isUppercase == true }.flatMap { ScriptParser.words($0) })
        return ScriptParser.words(testo).first { w in
            guard w.count >= 4, !w.contains(where: \.isNumber), !ScriptParser.stopWords.contains(w), !assolute.contains(w) else { return false }
            guard dette.contains(w) else { return !"aeiou".contains(w.last ?? "a") || w.contains { "jkwxy".contains($0) } }
            return w.hasSuffix("ing") && !prestiti.contains(w) && !nelTitolo.contains(w) && !nomi.contains(w) && dette.filter { $0 == w }.count < 2
        }
    }

    /// Indice della frase che mantiene la promessa (-1 = il titolo); nil = nessuna.
    static func frase(_ testo: String, righe: [String], titolo: String) -> Int? {
        let w = ScriptParser.words(testo), n = numeri(testo)
        func regge(_ r: String) -> Bool {
            let fonte = ScriptParser.words(r), nf = Set(numeri(r))
            guard ScriptParser.allFrom(testo.replacingOccurrences(of: #"\d[\d.,']*"#, with: " ", options: .regularExpression), r), n.allSatisfy({ nf.contains($0) }),
                  w.allSatisfy({ !assolute.contains($0) || fonte.contains($0) }) else { return false }
            // "Non e' tossico" non puo' diventare "E' tossico": la negazione vicina alle parole usate non si perde
            guard !w.contains(where: { negazioni.contains($0) }) else { return true }
            let usate = fonte.indices.filter { i in ScriptParser.content(testo).contains { ScriptParser.sameWord($0, fonte[i]) } }
            return !usate.contains { i in fonte[max(0, i - 3)..<i].contains { negazioni.contains($0) } }
        }
        if let i = righe.firstIndex(where: { !Grounding.isInvite($0) && regge($0) }) { return i }
        return regge(titolo) ? -1 : nil
    }

    /// Scena da cui prendere il soggetto: quella della frase, o la prima se la promessa sta nel titolo.
    static func pronto(_ testo: String, righe: [String], titolo: String) -> Copertina.Testo? {
        guard problema(testo, righe: righe, titolo: titolo) == nil, let f = frase(testo, righe: righe, titolo: titolo) else { return nil }
        return .init(parole: pulisci(testo), scena: max(0, f))
    }

    static func pulisci(_ s: String) -> String {
        ScriptParser.replace(#"\s+"#, in: s.replacingOccurrences(of: #"#\w+"#, with: "", options: .regularExpression), with: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: " .,;:\"\u{201C}\u{201D}«»*|-–—"))
    }

    /// Senza AI: pezzi veri di titolo e frasi. C'e' sempre almeno un testo.
    static func riserva(righe: [String], titolo: String, argomento: String, quanti: Int = 3) -> [Copertina.Testo] {
        let t = pulisci(titolo)
        var out: [Copertina.Testo] = []
        func metti(_ s: String) {
            guard out.count < quanti, let x = pronto(s, righe: righe, titolo: t), !out.contains(where: { ScriptParser.similar($0.parole, x.parole) }) else { return }
            out.append(x)
        }
        if (2...4).contains(ScriptParser.spoken(t).count) { metti(t) }
        // un numero con la sua cosa ("nove cervelli", "1.250 grammi") e' la copertina piu' forte: prima il titolo, poi le frasi
        for r in [t] + righe where !Grounding.isInvite(r) {
            let w = ScriptParser.spoken(r)
            for i in w.indices where w[i].first?.isNumber == true || (i > 0 && Grounding.numbers(w[i]).count == 1 && w[i].count > 2) {
                // "Super Mario 64" e' un nome e "nel 1996" una data: da soli non dicono niente
                if w[i].count == 4, let anno = Int(w[i]), (1000...2100).contains(anno) { continue }
                if i > 0, w[i].first?.isNumber == true, w[i - 1].first?.isUppercase == true, !ScriptParser.content(w[i - 1]).isEmpty { continue }
                // "un milione di euro": si arriva fino alla parola che dice di cosa si parla
                guard let f = w.indices.first(where: { $0 > i && $0 < i + 4 && !ScriptParser.content(w[$0]).isEmpty && Grounding.numbers(w[$0]).isEmpty }) else { continue }
                metti(w[i...f].joined(separator: " ")); break
            }
        }
        // prima i pezzi con un numero o un nome, poi il resto, sempre nell'ordine del video
        let pezzi = ([t] + righe.filter { !Grounding.isInvite($0) }).map { ScriptParser.keyPhrase($0) }.filter { ScriptParser.spoken($0).count >= 2 }
        for p in pezzi.filter({ $0.contains(where: \.isNumber) }) + pezzi { metti(p) }
        if out.isEmpty { metti(ScriptParser.keyPhrase(t)); metti(ScriptParser.keyPhrase(argomento)) }
        if out.isEmpty { // argomento corto o lingua senza spazi: le prime parole del titolo, che e' gia' controllato
            let p = ScriptParser.spoken(t.isEmpty ? argomento : t)
            out = [.init(parole: String((p.count > 4 ? p.prefix(4).joined(separator: " ") : p.joined(separator: " ")).prefix(massimoLettere)), scena: 0)]
        }
        return out
    }

    /// Righe della risposta: "1. NOVE CERVELLI" -> "NOVE CERVELLI".
    static func leggi(_ risposta: String) -> [String] {
        risposta.split(whereSeparator: \.isNewline).map(String.init).compactMap { r in
            guard let q = ScriptParser.find(#"^\s*(?:\d+\s*[.):|-]|[-*•])\s*"#, in: r) else { return nil }
            let s = pulisci(String(r[q.upperBound...])); return s.isEmpty ? nil : s
        }
    }

    static func domanda(righe: [String], titolo: String, lingua: String) -> (system: String, prompt: String) {
        ("Scrivi le parole grandi delle copertine di YouTube. Poche parole, forti e VERE: solo cose dette nel video. Rispondi solo con le righe richieste.", """
        Titolo: \(titolo)
        Frasi del video:
        \(righe.filter { !Grounding.isInvite($0) }.prefix(14).map { "- \($0)" }.joined(separator: "\n"))

        Scrivi 5 testi diversi per la copertina, lingua \(lingua), uno per riga, numerati.
        Ogni testo: da 2 a 4 parole prese da UNA sola frase qui sopra, con la cosa piu' curiosa (un numero, un nome, un contrasto). Niente esagerazioni, niente punti esclamativi. Copia le parole come sono scritte: non tradurle e non inventarne.
        Esempio per la frase "Il polpo ha tre cuori e nove cervelli.": 1. NOVE CERVELLI
        """)
    }
}

extension AgentTeam {
    /// 5b. COPERTINISTA: tre testi per la copertina. Il modello e' gia' in memoria; se tace o esagera si usano pezzi del copione.
    func copertinista(_ p: inout VideoProject, channel: Channel) async {
        let righe = p.shots.map(\.narration), titolo = TestoCopertina.pulisci(p.youtubeTitle)
        var testi: [Copertina.Testo] = []
        if let engine {
            let q = TestoCopertina.domanda(righe: righe, titolo: titolo, lingua: channel.language)
            if let r = try? await chiedi(engine, q.system, q.prompt, tetto: 150) {
                for s in TestoCopertina.leggi(r) where testi.count < 3 {
                    if let perche = TestoCopertina.problema(s, righe: righe, titolo: titolo) { await log("Copertinista", "scartato \"\(s.prefix(60))\": \(perche)"); continue }
                    if let t = TestoCopertina.pronto(s, righe: righe, titolo: titolo), !testi.contains(where: { ScriptParser.similar($0.parole, t.parole) }) { testi.append(t) }
                }
            }
        }
        for t in TestoCopertina.riserva(righe: righe, titolo: titolo, argomento: p.topic) where testi.count < 3 && !testi.contains(where: { ScriptParser.similar($0.parole, t.parole) }) { testi.append(t) }
        p.copertina = Copertina(testi: testi)
        await log("Copertinista", "testi: " + testi.map(\.parole).joined(separator: " · "))
    }
}
