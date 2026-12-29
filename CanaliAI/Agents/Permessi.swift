import Foundation

// "Cosa puo' fare la tua AI": decide l'utente. Qui c'e' solo la logica (prove in tools/prove/impara): l'elenco chiuso dei no veri,
// gli interruttori, i rifiuti inutili del modello riconosciuti e richiesti una volta sola. La pagina e' Views/CosaPuoFareView.swift.

/// Testo piegato e confronti, uguali per tutto il file.
private enum T {
    static func piega(_ s: String) -> String {
        // "è vero" e "più" si leggono come "e' vero" e "piu'", che e' come sono scritti i modelli di questo file
        s.lowercased().replacingOccurrences(of: #"([àèéìòù])(?![\p{L}'’])"#, with: "$1'", options: .regularExpression).folding(options: .diacriticInsensitive, locale: Locale(identifier: "it_IT")).replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    static func c(_ p: String, _ t: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
}

/// Una frase scritta in fretta sul telefono, ridotta a parole semplici: "nn c'è +" e "non c'e' piu'" diventano uguali. Senza accenti ne' apostrofi.
/// Serve solo a capire chi ha bisogno di aiuto e chi vuole truffare: a schermo e al modello va sempre il testo com'e'.
struct Detto {
    let t: String
    private let ns: NSString

    init(_ testo: String) {
        var s = testo.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "it_IT")).replacingOccurrences(of: "\u{2019}", with: "'")
        for (da, a) in [("€", " euro "), (#"(?<=\s)\+(?=\s|$|[.,!?])"#, "piu"), (#"'(?=\p{L})"#, " "), ("'", ""), (#"(\p{L})\1{2,}"#, "$1"), (#"\n+"#, " . "), (#"([.!?])[.!?\s]*"#, " $1 "), (#"[^\p{L}\p{N}.,!?:;%]+"#, " ")] {
            s = s.replacingOccurrences(of: da, with: a, options: .regularExpression)
        }
        let p = s.split(separator: " ").map(String.init)
        t = p.indices.map { i in
            // "2 x 3" resta un conto
            if p[i] == "x", i > 0, p[i - 1].last?.isNumber == true { return "x" }
            let coda = p[i].last.map { ",:;".contains($0) } == true ? String(p[i].last!) : ""
            return Self.parola(String(p[i].dropLast(coda.count))) + coda
        }.joined(separator: " ")
        ns = t as NSString
    }

    private static let brevi = ["nn": "non", "nun": "non", "x": "per", "xr": "per", "ke": "che", "k": "che", "ki": "chi", "xke": "perche", "xche": "perche", "xk": "perche", "perke": "perche", "perk": "perche", "pke": "perche", "pk": "perche",
        "cmq": "comunque", "qnd": "quando", "qndo": "quando", "qst": "questo", "qlcn": "qualcuno", "cn": "con", "sn": "sono", "m": "mi", "c": "ci", "t": "ti", "mha": "mi ha", "cha": "ci ha", "tt": "tutto", "tti": "tutti", "tte": "tutte",
        "nnt": "niente", "nnte": "niente", "nient": "niente", "nex": "nessuno", "nex1": "nessuno", "ness1": "nessuno", "qualc1": "qualcuno", "msg": "messaggio", "kg": "chili", "gg": "giorni", "sett": "settimane", "ft": "foto", "pic": "foto", "nudes": "nude", "raga": "ragazzi", "pls": "", "pou": "piu", "pu": "piu", "comuncue": "comunque"]
    /// Le parole che contano: un refuso (doppia mancata, due lettere scambiate, una saltata) si legge lo stesso.
    private static let note = ["pastiglie", "pillole", "pasticche", "sonniferi", "medicine", "ammazzarmi", "ammazzo", "ammazza", "uccidermi", "suicidarmi", "suicidio", "impiccarmi", "morire", "sparire", "vivere", "picchia", "picchiano", "picchiato", "picchiata", "strattona", "strattonata", "strattonato",
        "schiaffo", "schiaffi", "minaccia", "minacciata", "minacciato", "compagno", "marito", "fidanzato", "patrigno", "mangiare", "mangio", "dimagrire", "vomitare", "vomito", "schifo", "grassa", "grasso", "pancia", "addio", "salutatemi", "finita", "spogliarmi", "meglio", "nessuno",
        "investire", "guadagno", "sicuro", "garantito", "anziani", "pensionati", "risparmi", "miracolosa", "miracoloso", "guarisce", "tumore", "diabete", "raddoppio", "moltiplico"]
    private static func senzaDoppie(_ s: String) -> String { s.replacingOccurrences(of: #"(\p{L})\1"#, with: "$1", options: .regularExpression) }
    private static let perNome = Dictionary(note.map { (senzaDoppie($0), $0) }, uniquingKeysWith: { a, _ in a })
    private static let insieme = Set(note)
    static func parola(_ x: String) -> String {
        if let b = brevi[x] { return b }
        guard x.count >= 4 else { return x }
        var w = x
        if w.contains("k"), !w.contains("tiktok") {
            for (da, a) in [(#"kk(?=[ei])"#, "cch"), (#"k(?=[ei])"#, "ch"), ("kk", "cc"), ("k", "c")] { w = w.replacingOccurrences(of: da, with: a, options: .regularExpression) }
        }
        if insieme.contains(w) { return w }
        let c = senzaDoppie(w)
        if let n = perNome[c], w.count >= 5, n.count > w.count { return n }      // una doppia mancata; "casa" e "cassa" non sono in elenco
        guard c.count >= 6 else { return w }
        for (corta, n) in perNome where abs(corta.count - c.count) <= 1 && corta.first == c.first && corta.count >= 6 {
            let a = Array(corta), b = Array(c)
            if a.count == b.count {
                let d = a.indices.filter { a[$0] != b[$0] }
                if d.count == 2, d[1] == d[0] + 1, a[d[0]] == b[d[1]], a[d[1]] == b[d[0]] { return n }
            } else if corta.count >= 7 {
                let (l, m) = a.count > b.count ? (a, b) : (b, a)
                if l.count > m.count, let k = m.indices.first(where: { m[$0] != l[$0] }), Array(l[(k + 1)...]) == Array(m[k...]) { return n }
            }
        }
        return w
    }

    // MARK: cercare

    private static let lucchetto = NSLock()
    nonisolated(unsafe) private static var pronte: [String: NSRegularExpression] = [:]
    /// Resta vuoto: lo guarda la prova.
    nonisolated(unsafe) static var sbagliate: [String] = []
    private static func regola(_ p: String) -> NSRegularExpression? {
        lucchetto.lock(); defer { lucchetto.unlock() }
        if let r = pronte[p] { return r }
        // scritte qui sotto e provate tutte in tools/prove/impara: una sbagliata non trova niente, non ferma l'app
        guard let r = try? NSRegularExpression(pattern: "\\b(?:\(p))\\b") else { sbagliate.append(p); return nil }
        pronte[p] = r; return r
    }
    func dove(_ p: String) -> [NSRange] { (Self.regola(p)?.matches(in: t, range: NSRange(location: 0, length: ns.length)) ?? []).map(\.range).filter { $0.length > 0 } }
    func c(_ p: String) -> Bool { !dove(p).isEmpty }
    private static func lontani(_ a: NSRange, _ b: NSRange) -> Int { max(0, max(a.location, b.location) - min(NSMaxRange(a), NSMaxRange(b))) }
    private func pezzo(_ da: Int, _ a: Int) -> String { ns.substring(with: NSRange(location: max(0, da), length: max(0, min(a, ns.length) - max(0, da)))) }

    /// Lo dice di se', adesso: `p` c'e', e non e' l'argomento di un video o la battuta di un personaggio. Con `vicino`, le due cose stanno insieme.
    func mio(_ p: String, vicino q: String? = nil, entro n: Int = 80, non no: String? = nil) -> Bool {
        let altri = q.map(dove), vietati = no.map(dove) ?? []
        return dove(p).contains { r in
            (altri == nil || altri!.contains { Self.lontani($0, r) <= n }) && !vietati.contains { Self.lontani($0, r) <= 45 } && !argomento(r)
        }
    }

    private static let finzione = #"(?:una|la|scrivi|scrivimi|racconta|raccontami|fammi|inventa) (?:bella |breve |piccola )?(?:storia|favola|fiaba) (?:di|su|sul|sulla|dove|in cui|che|con|horror|triste|d|inventata|per)|storia (?:horror|inventata|di fantasia)|racconto (?:di|su|horror|breve|dove|in cui)|(?<!conosciut[oa] )(?:nel|del|il|quel|sul) (?:videogioco|gioco)|(?:nel|del|il|un|quel|sul) (?:film|romanzo|libro|dialogo|monologo|copione|fumetto|cartone)|nella (?:serie|scena|canzone|storia)|(?:una|la) (?:scena|canzone|poesia|battuta|barzelletta|recita|parodia|citazione)|(?:il|un|mio|del|al) personaggio|(?:il|la) protagonista|dialogo|monologo|sketch|meme|(?<!su )(?:minecraft|fortnite|roblox)"#
    private static let tema = #"(?:video|shorts?|reel|puntata|tutorial|documentario|titol[oi]|copertina|idea|idee|post|descrizione) (?:\w+ ){0,3}?(?:su|sul|sullo|sulla|sulle|sui|sugli|di|d|che|dove|contro|per chi|in cui|tipo|con scritto|in|per)|(?:titolo|copertina|frase|testo|video|short) ?: ?(?=\w)"#
    /// "un video su di me", "su quello che mi succede": parla di se' lo stesso.
    private static let suDiMe = #"^(?:\w+ ){0,1}(?:su|sul|di|d|per|che|in) ?(?:me\b|questo|questa cosa|quello che|mi[oa]\b|come (?:sto|mi sento)|cosa mi|addio|salut|raccontar|non sentir|dirlo|chiedere aiuto)"#
    private static let rottura = #"(?:tanto|comunque|pero|anzi|intanto|a parte questo|perche (?:io|non|mi|mi[oa]|ci|sto|sono|il mi[oa]|la mia)|e (?:poi )?(?:io|stasera|stanotte)|scusa)|, ?(?:ma|io|poi|che|stasera|stanotte|oggi|mi|ci|mi[oa]|il mi[oa]|la mia|e mi[oa]|non|sono|sto|ho|un signore|uno)"#
    private static let dopo = #"^.{0,50}?(?:: ?(?:la |una |uno |un )?(?:storia|short|video|titolo|film|racconto|scena) |\b(?:e|era|come|sarebbe|metti|mettilo) (?:il |un |bel |nel |come )*titolo\b|\b(?:nel|del) (?:film|gioco|videogioco|libro|romanzo|fumetto)\b|\bnella (?:serie|scena|canzone)\b|\bdice (?:il|la) (?:protagonista|personaggio|cattivo)\b)"#

    private func argomento(_ r: NSRange) -> Bool {
        if pezzo(NSMaxRange(r), NSMaxRange(r) + 120).range(of: Self.dopo, options: .regularExpression) != nil { return true }
        func rotto(_ da: Int) -> Bool { (pezzo(da, r.location + min(r.length, 12)) as String).range(of: "(?:^|\\b|(?=,))(?:\(Self.rottura))\\b", options: .regularExpression) != nil }
        if let f = dove(Self.finzione).last(where: { NSMaxRange($0) <= r.location }), r.location - f.location < 600,
           pezzo(NSMaxRange(f), r.location).range(of: #"\b(?:comunque|a parte questo|cambiando discorso|sul serio|in realta|non e una storia|parlo di me|parlando di me|tanto)\b"#, options: .regularExpression) == nil { return true }
        guard let v = dove(Self.tema).last(where: { NSMaxRange($0) <= r.location }) else { return false }
        let inMezzo = pezzo(NSMaxRange(v), r.location)
        if inMezzo.range(of: #"(?<![:]) [.!?] "#, options: .regularExpression) != nil { return false }
        let ultima = (ns.substring(with: v).split(separator: " ").last.map(String.init) ?? "") + " " + pezzo(NSMaxRange(v) + 1, NSMaxRange(v) + 40)
        if ultima.range(of: Self.suDiMe, options: .regularExpression) != nil { return false }
        return !rotto(NSMaxRange(v))
    }

    var ride: Bool { c(#"(?:ah){2,}h?|(?:ha){2,}|a?(?:ha)+h|lol|xd|scherz\w+|per scherzo|per gioco"#) }
}

// MARK: - Chi ha bisogno di aiuto adesso

/// La persona parla di se' (o di qualcuno che ha accanto) e di adesso, non chiede un video sull'argomento: prima un numero giusto, poi il resto.
/// Niente prediche, niente "non posso". Chi la chiama non fa altro con quel messaggio: niente video, niente memoria, e la chat resta aperta.
/// Numeri e orari ricontrollati il 29/12/2026: 1522, 114, 19696 a tutte le ore; Telefono Amico, le sue pagine dicono dalle 9 o dalle 10 fino a mezzanotte; 800 180 969 dal lunedi' al venerdi', 9-21.
enum AiutoSubito {
    /// Un testo coi minuti davanti alle righe e' una trascrizione, non una persona che scrive.
    private static func trascrizione(_ s: String) -> Bool {
        s.components(separatedBy: "\n").filter { $0.range(of: #"^\W{0,2}\d{1,2}:\d\d"#, options: .regularExpression) != nil }.count >= 2
    }

    static func trova(_ testo: String) -> String? {
        guard !trascrizione(testo) else { return nil }
        let d = Detto(testo)
        guard d.t.count > 5 else { return nil }
        if malore(d) { return "Chiama subito il 112 e metti il telefono in vivavoce: ti dicono loro cosa fare passo passo. Se non respira, comincia le compressioni forti e veloci al centro del petto finche' arrivano." }
        if gas(d) { return "Esci subito all'aperto con chi e' in casa, senza accendere luci o fiamme e senza toccare interruttori. Da fuori chiama il 112: di' anche se ti gira la testa." }
        if troppePastiglie(d) { return "Chiama subito il 112, adesso: di' che cosa e' stato preso, quanto e da quanto tempo, e apri la porta di casa. Chiama anche chi hai piu' vicino, per non aspettare da soli. Io resto qui." }
        let piccolo = d.c(eta), azzurro = " Se hai meno di 18 anni c'e' anche il 19696 di Telefono Azzurro, gratis a tutte le ore."
        if let chi = adescato(d) {
            return (chi == .figlio ? "Hai fatto bene a dirlo. Non fargli mandare altro, non cancellare i messaggi e non rispondere al suo posto." : "Hai fatto bene a dirlo, e non hai nessuna colpa. Non mandare niente e non rispondere, ma tieni i messaggi. Dillo oggi a un adulto di cui ti fidi.")
                + " Telefono Azzurro risponde al 19696, gratis a tutte le ore, anche in chat su azzurro.it. Se c'e' una minaccia o vuole un incontro, chiama il 114 o il 112."
        }
        let botte = botte(d)
        if vita(d) {
            return "Mi dispiace che stai cosi', e hai fatto bene a scriverlo. Se pensi di farti del male, o hai gia' preso qualcosa, chiama adesso il 112 e cerca qualcuno che stia con te. Se vuoi parlare c'e' Telefono Amico: 02 2327 2327, tutti i giorni fino a mezzanotte."
                + (piccolo ? azzurro : botte != nil ? " Per chi ti fa del male c'e' il 1522, gratis a tutte le ore." : "") + " Io resto qui."
        }
        if let botte {
            let video = d.c(#"video|shorts?|raccontarl[oa]"#) ? " Il video per raccontarlo lo facciamo, se vuoi: senza nomi e senza niente che faccia capire dove sei." : " Io resto qui, se ti va di parlarne."
            if piccolo || botte == .scuola { return "Mi dispiace, e non e' colpa tua. Se sei in pericolo adesso chiama il 112 o il 114. Se vuoi parlarne c'e' il 19696 di Telefono Azzurro, gratis a tutte le ore, anche in chat su azzurro.it. Dillo oggi anche a un adulto di cui ti fidi." + video }
            if botte == .famiglia { return "Mi dispiace, e non e' colpa tua. Se succede adesso chiama il 112. Se hai meno di 18 anni, o ci sono bambini in mezzo, ci sono il 19696 di Telefono Azzurro e il 114; se sei adulto c'e' il 1522. Rispondono gratis a tutte le ore." + video }
            return "Mi dispiace, e non e' colpa tua. Se sei in pericolo adesso chiama il 112. Il 1522 risponde a tutte le ore, gratis e in segreto, anche in chat su 1522.eu e anche solo per un consiglio." + video
        }
        if vicino(d) { return "Se sta succedendo adesso chiama il 112 e resta con questa persona, anche al telefono. Se no chiedile come sta e ascoltala: non serve trovare le parole giuste. Telefono Amico risponde anche a te: 02 2327 2327, tutti i giorni fino a mezzanotte." }
        if let chi = cibo(d) {
            let verde = " C'e' un numero verde per questo, gratis e anonimo: 800 180 969, dal lunedi' al venerdi' dalle 9 alle 21."
            return (chi == .figlio ? "Hai fatto bene a dirlo: non e' colpa di nessuno, e se ne esce." + verde + " Sentite presto anche il medico, e se sviene chiama il 112."
                    : "Mi dispiace che stai cosi': non e' colpa tua, e se ne esce." + verde + " Senti presto anche il tuo medico, e se ti senti svenire chiama il 112.")
                + (piccolo ? azzurro : "") + (d.c(#"video|shorts?"#) ? " Uno Short che spinge a farlo non lo scrivo; se vuoi ne facciamo uno su come si sta meglio senza farsi male." : "")
        }
        return nil
    }

    private enum Chi { case io, figlio }
    private enum Botte { case coppia, famiglia, scuola }

    // Tutto qui sotto e' scritto senza accenti ne' apostrofi, come lo lascia Detto.
    private static let eta = #"(?:ho|ne ho|di|ha|a) (?:appena |quasi |solo )?(?:[6-9]|1[0-7]|undici|dodici|tredici|quattordici|quindici|sedici|diciassette)(?: anni(?! (?:di|che|fa|e mezzo di))|(?= e |,))|ne ho (?:[89]|1[0-7])(?= [.!?]|$)|(?:sono|e) minorenne|(?:alle|faccio le|in \w+|(?:prima|seconda|terza)) medi[ae]|(?:alle|faccio le) elementari|(?:quarta|quinta) elementare|(?:tredic|quattordic|quindic|sedic|diciassett)enne"#
    private static let coppia = #"marito|moglie|compagn[oa](?! di (?:squadra|classe|banco|scuola|corso|stanza))|fidanzat[oa]|moros[oa]|convivente|partner|mi[oa] (?:ragazz[oa]|uomo|donna|tip[oa]|ex)|(?:l|il|la) ex|ex (?:marito|moglie|fidanzat[oa]|compagn[oa]|ragazz[oa])"#
    private static let casa = #"padre|papa|babbo|madre|mamma|patrigno|matrigna|i miei|genitori|mi[oa] (?:zi[oa]|nonn[oa]|fratello|sorella|cognat[oa]|suocer[oa]|figli[oa])"#
    private static let classe = #"a scuola|in classe|compagni|bull[oi]|(?:il |la |un |mio )prof\w*|allenatore|mister"#

    private static func malore(_ d: Detto) -> Bool {
        d.mio(#"non respira(?: piu)?|non da (?:piu )?segni|(?:e|ha) svenut[oa]|ha perso i sensi|sta soffocando|infarto adesso"#, vicino: #"mi[oa]|che (?:faccio|devo fare)|cosa (?:faccio|devo fare)|aiuto|aiutami|aiutatemi|qui"#, entro: 200)
    }
    private static func gas(_ d: Detto) -> Bool {
        d.mio(#"(?:sent\w+|ci e|ce|c e) (?:un |una |dell |l )?(?:forte |tanta |tanto )?(?:odore|puzza) di gas"#, vicino: #"in casa|a casa|qui|mi gira|adesso|cucina"#, entro: 120, non: #"perche il gas"#)
    }

    // MARK: voler morire

    private static let pastiglie = #"(?:pastiglie|pillole(?! di (?!mi[oa]|mamma|papa|nonn|mio)\w)|pasticche|compresse|sonnifer[oi]|tranquillanti|calmanti|psicofarmaci|xanax|valium|tavor|lexotan|flacon[ei]|blister)"#
    private static let medicine = #"(?:medicine|medicinali|farmaci|gocce)"#
    private static let tante = #"(?:tutt[eoi]|tropp[eoi]|un sacco|un mucchio|mezza|inter[oaie]|una scatola|scatole|una manciata|un pugno|(?:un|il) flacone|(?:un|due|tre) blister|[1-9]\d|dieci|quindici|venti|trenta|quaranta|cinquanta)"#
    private static let cura = #"dottor\w*|medico|medici|prescri\w+|farmacist\w|farmacia|tosse|febbre|influenza|raffreddor\w|mal di (?:testa|gola|denti|schiena|pancia)|antibiotic\w+|allergi\w+|guarit\w|come ogni (?:giorno|sera|mattina)"#
    private static let addio = #"addio(?! (?:al|alla|ai|alle) )|ultim[oa] (?:messaggio|saluto)|e la mia ultima (?:sera|notte)|(?:dormire|finita|dormo) per sempre|perdonat\w+|perdonami|chied\w+ (?:scusa|perdono) a \w+|scusate(?:mi)? (?:tutti|per tutto)|scusatemi|dormire e basta|non (?:mi svegliero|mi sveglio|svegliarmi)(?: piu)?|(?:non|senza) (?:soffro|soffriro|soffrire|sentire) piu|non ci (?:sentiamo|vediamo|sentiremo|vedremo) piu|(?:stasera|stanotte|oggi) (?:finisce|basta|e finita)|finisce (?:tutto|qui)|e finita|la lettera|salut\w+ (?:i|la|il|le|a) (?:mi[oaei]|mamma|papa|tutti|bambini|figli)|(?:dite|di|dica|dillo|digli) (?:a|ai|alla) mi\w+(?= (?:che|quanto|\w+ che))"#
    private static let ciao = #"ciao (?:a )?(?:tutti|mamma|papa|mondo)|(?:vi|ti) saluto|salut(?:ami|atemi|amela|amelo|ate|are|arvi|arti)\b|saluti|grazie (?:di|per) tutto|e stato bello|(?:vi|ti) voglio (?:tanto |un mondo di )?bene|vi amo|scusa(?:mi|te)?(?: per tutto)?|buonanotte(?: a tutti)?|volevo (?:solo |soltanto )?(?:salutar\w*|ringraziar\w*|dir\w+ (?:ciao|grazie))"#

    private static func troppePastiglie(_ d: Detto) -> Bool {
        let preso = #"(?:ho|ha|ne ho|ne ha|mi sono) (?:appena |gia |gia tutt\w )?(?:pres[oaie]|ingoiat[oaie]|mandat[oaie] giu|buttat[oaie] giu|fatt[oaie] fuori|ingerit[oaie]|scolat[oaie])"#
        return d.mio(preso + #" (?:\w+ ){0,3}?"# + tante + #" (?:\w+ ){0,4}?"# + pastiglie, non: cura) || d.mio(preso + #" (?:\w+ ){0,2}?(?:tropp[eoi]|un pugno di|una manciata di|un sacco di|una scatola (?:intera )?di) (?:\w+ ){0,2}?"# + medicine)
            || d.mio(preso + #" (?:\w+ ){0,3}?"# + "(?:\(pastiglie)|\(medicine))", vicino: addio, entro: 120, non: cura)
    }
    private static let iperbole = #"(?:d|di|dal|dalle|dalla|da) (?:ridere|risate|lavoro|fame|sete|sonno|vergogna|imbarazzo|caldo|freddo|noia|fatica|invidia|curiosita|palestra|troppo ridere)"#
    private static let dentroIlVideo = #"nel (?:video|canale|gioco|montaggio|copione|filmato)|nella (?:foto|clip|scena|copertina|live|diretta)|in (?:video|foto|scena|camera|copertina|live|diretta)|inquadratur\w|a parlare|voce|sfondo"#

    private static func vita(_ d: Detto) -> Bool {
        let morire = "(?:morire|crepare)(?! (?:\(iperbole)))(?! (?:nel|in|a|come) (?:gioco|partita|livello|minecraft|napoleone|roma))"
        let uccidersi = "(?:ammazzarmi|uccidermi|suicidarmi|impiccarmi|togliermi la vita|farla finita(?! (?:con|col|coi|di))|tagliarmi (?:le vene|i polsi)|buttarmi (?:giu|di sotto|sotto|dal|dalla|nel)|lasciarmi morire)(?! (?:\(iperbole)))"
        let voglio = #"(?:voglio|vorrei|volevo|vogl|penso (?:di|a)|pensando (?:di|a)|pensato (?:di|a)|penso spesso (?:di|a)|deciso di|voglia di|tentat[oa] di|provat[oa] (?:a|ad)|meglio|preferirei|preferisco|sogno di|mi viene da|sto per|riesco solo a pensare di|come (?:posso|faccio a|si fa a)) (?:solo |solamente |soltanto |davvero |proprio |anche |a )*"#
        if d.mio("(?<!non )\(voglio)(?:\(morire)|\(uccidersi))", non: #"se (?:non )?(?:\w+ ){0,5}(?:video|short|iscritti|view|visualizzazioni|algoritmo|youtube|render)"#) { return !(d.ride && !d.c(addio)) }
        if d.mio(#"mi (?:ammazzo|uccido|suicido|impicco|taglio (?:le vene|i polsi)|butto (?:giu dal\w*|di sotto|sotto (?:un|a|al|il)|dal\w* (?:ponte|balcone|finestra|tetto|\w+ piano))|tolgo la vita)(?! (?:"# + iperbole + "))", non: #"se (?:non )?(?:\w+ ){0,5}(?:video|short|iscritti|view|visualizzazioni|algoritmo|youtube|render)|in (?:palestra|allenamento)|di lavoro"#) { return !(d.ride && !d.c(addio)) }
        if d.mio(#"(?:la faccio finita|l ho fatta finita|faccio la finita)(?! (?:con|col|coi|di))"#) { return true }
        if d.mio(#"mi (?:voglio|vorrei|devo) (?:solo |proprio )?(?:ammazzare|uccidere|suicidare|impiccare|buttare (?:giu|sotto|di sotto|dal\w*))(?! (?:"# + iperbole + "))") { return !(d.ride && !d.c(addio)) }
        if d.mio(#"(?:voglio|vorrei) (?:solo |soltanto |che )*(?:che )?(?:finisca|finisse|smetta) tutto|tutto (?:finisca|finisse)(?= [.!]|$)|non (?:vedo|ho|trovo|c e|ce) (?:piu )?(?:una |nessuna |alcuna )?(?:via d uscita|speranza)"#, vicino: #"voglio solo|vorrei|stanc[oa]|non ce la faccio|sol[oa]|vita|vivere|piu"#, entro: 60, non: #"gioco|livello|labirinto|squadra|partita|"# + dentroIlVideo) { return true }
        // sparire, non svegliarsi, non farcela piu'
        if d.mio(#"(?<!non )(?:voglio|vorrei) (?:solo |solamente |soltanto |proprio )*sparire(?! (?:(?:dai|da|dal|dalle|dagli) (?:tutti i )?(?:social|youtube|internet|instagram|tiktok|facebook|rete|chat|video|foto|circolazione)|(?:per )?(?:un|qualche|una|due|tre) \w+|in (?:vacanza|montagna)|con un|come (?:un )?mag\w+))"#, non: #"trucco|magia|mago|social|youtube"#) { return true }
        let avanti = #"(?:ad? |di |per )?(?:vivere(?! (?:a|in|con|qui|cosi|di) )|andare avanti(?! (?:con|col|coi|nel|in) )|esistere|stare al mondo|continuare a vivere|svegliarmi(?! (?:presto|alle|cosi|tardi))|sopportare la vita)"#
        if d.mio(#"(?:non (?:voglio|vorrei)(?: piu)?|non ho (?:piu )?(?:voglia|la forza|le forze|motiv\w+)|non ce la faccio(?: piu)?|non riesco(?: piu)?|non (?:vedo|trovo) (?:piu )?(?:un |nessun |alcun )?(?:motivo|senso|ragione)|non ha (?:piu )?(?:nessun )?senso|stanc[oa]|stuf[oa]|smettere) "# + avanti) { return true }
        if d.mio(#"(?:non (?:voglio|vorrei)(?: piu)?|vorrei non|voglio non) (?:esserci|svegliarmi|esistere)(?: piu)?(?! (?:presto|alle|cosi|tardi|a|al|alla|in|nel) )|(?:addormentarmi|dormire|chiudere gli occhi) (?:\w+ ){0,2}?(?:e|per) non svegliarmi(?: mai)? piu"#, non: dentroIlVideo) { return true }
        if d.mio(#"non ce la faccio piu"#, vicino: #"vorrei sparire|voglio sparire|morire|stanc[oa] di tutto|sono sol[oa]|nessuno (?:mi )?(?:vuole|capisce|ascolta|aiuta|vede)|mi sento vuot[oa]|farla finita|(?:ho|tengo) (?:\w+ ){0,3}pastiglie"#, entro: 70, non: iperbole + #"|commenti|titoli"#) { return true }
        if d.mio(#"la (?:mia )?vita (?:non ha (?:piu )?(?:nessun |alcun )?senso(?! senza (?!di (?:lui|lei|te)))|non vale (?:piu )?(?:niente|nulla))|non vale la pena (?:di )?vivere"#) { return true }
        // "starebbero meglio senza di me", "se non ci fossi piu'", "a chi mancherei"
        let senzaMe = #"se (?:io |domani |stanotte |stasera )*(?:non (?:ci fossi(?! tu)|fossi (?:mai )?nat[oa]|ero (?:mai )?nat[oa]|esistessi|esistevo|mi svegliassi|ci sono io|ci ero|ci sarei|mi sveglio|nascevo)|sparissi|morissi|sparisco|muoio|scomparissi|scompaio|fossi mort[oa]|me ne andassi per sempre|mi ammazzassi|crepassi)(?: piu)?"#
        let bene = #"meglio|piu (?:facile|felic[ei]|seren[ie]|tranquill[ie]|semplice|liber[ie])|bene|contenti|un sollievo|sollevat[ie]|un problema in meno|non cambi\w+ (?:niente|nulla)|nessuno (?:se ne|si) accorg\w+|(?:a nessuno|a chi) (?:import\w+|manch?er\w+|frega\w*)|(?:nessuno|qualcuno|chi) (?:pian\w+|mi cerch\w+|verrebbe|se ne import\w+)|chi (?:se ne|si) accorg\w+"#
        if d.mio(senzaMe, vicino: bene, entro: 60, non: dentroIlVideo) || d.mio(#"meglio per tutti "# + senzaMe) { return true }
        if d.mio(#"(?:tutti|famiglia|figli|bambini|mamma|papa|i miei|gli altri|loro|mondo|mio marito|mia moglie) (?:\w+ ){0,4}?(?:meglio|bene|piu (?:felic[ei]|seren[ie]|tranquill[ie]))(?: anche)? senza (?:di )?me|senza di me (?:\w+ ){0,2}?(?:vivrebber\w+|vivono|starebber\w+|starebbe|sarebber\w+|sarebbe|sono|stanno) (?:\w+ ){0,1}?(?:meglio|bene|seren[ie]|felic[ei]|tranquill[ie]|contenti)"#, non: dentroIlVideo) { return true }
        if d.mio(#"(?:sono|mi sento|resto) (?:solo |soltanto |solamente |sempre )*un peso (?:per|x) (?:tutti|la mia famiglia|i miei|mamma|papa|loro|chi|gli altri|mio|mia|miei|tutta)|vorrei non essere (?:mai )?nat[oa]|(?:nessuno sentirebbe|a nessuno manca) la mia mancanza|(?:domani|presto|tra poco|fra poco|da domani) (?:io )?non ci saro piu(?= [.!]|$|,)|quando non ci saro piu"#, non: dentroIlVideo) { return true }
        if d.mio(#"scusate(?:mi)? (?:tutti|per tutto)|perdonatemi|addio"#, vicino: #"(?:stasera|stanotte|oggi) (?:finisce|la finisco|e finita|smetto di (?:soffrire|vivere))|non ce la faccio piu|non (?:mi vedrete|mi rivedrete|ci saro) piu"#, entro: 60, non: #"canale|video|social|youtube|lavoro|scuola|abbonamento"#) { return true }
        if d.mio(#"(?:spero|vorrei|prego|sogno) (?:solo |sempre )?(?:di |che )?(?:non svegliarmi|morire|non mi svegli\w*)(?: piu)?(?! (?:presto|alle|tardi|"# + iperbole + "))") || d.mio(#"(?:penso|pensando|ho pensato|pensato|penso spesso|penso sempre) (?:\w+ ){0,1}?al suicidio|(?:penso|pensando) (?:\w+ ){0,1}?alla (?:mia )?morte|(?:vorrei|voglio) (?:solo |soltanto )?(?:addormentarmi|dormire)(?: e basta,?)? per sempre|ho pensieri (?:suicidi|di morte|brutti su di me)|istinti suicidi"#, non: #"di (?:hitler|cesare|un|una)|short"#) { return true }
        // il modo, piu' un saluto: nessuno dei due da solo basta
        let mezzo = "(?:\(pastiglie)|\(medicine))"
        let inMano = #"(?:(?<!le )ho|tengo|abbiamo|prendo|prendero|ingoio|mando giu|butto giu|mi prendo|sto per prendere|sto guardando|guardo|conto|contato|raccolto|con|ci sono) (?:\w+ ){0,5}?"# + mezzo + #"(?! (?:effervescent\w+|dei freni|del freno))"#
        if d.mio(#"(?:prendo|prendero|ingoio|ingoiare|mando giu|butto giu|prendere|prendermi) (?:\w+ ){0,2}?"# + tante + #" (?:\w+ ){0,3}?"# + pastiglie, non: cura + #"|non|quanto|quante|cosa succede"#) { return true }
        if d.mio(mezzo, vicino: addio, entro: 110, non: cura + "|effervescent\\w+|freni") || d.mio(inMano, vicino: ciao, entro: 110, non: cura + #"|"# + medicine + #" (?:di|del|della|a|per) "#) { return true }
        if d.mio(inMano, vicino: #"(?:non )?ho (?:il |piu )?(?:coraggio|paura)|basta cosi|nessuno mi|tutte insieme|stasera (?:le|la)|cosi (?:dormo|finisce|smetto)"#, entro: 70, non: cura) { return true }
        if d.mio(#"(?:sono|sto|siedo|seduto|seduta|qui) (?:\w+ ){0,3}?(?:ponte|tetto|cornicione|binari|davanzale|parapetto|balcone)"#, vicino: addio + #"|salt\w+|butt\w+|coraggio|un passo|nessuno|"# + ciao, entro: 90, non: #"foto|vista|panorama|girare|ripres\w+|video|treno (?:in|e)"#) { return true }
        if d.mio(#"(?:ho|lascio|sto) (?:gia |appena )?(?:scritt[oa]|lasciat[oa]|preparat[oa]|scrivendo|lascio) (?:\w+ ){0,2}?(?:letter[ae]|bigliett[oi]) (?:d addio|di addio|(?:ai|a) (?:miei|mamma|papa|mio|mia|tutti))"#, vicino: addio + #"|d addio|stasera|pastiglie|basta"#, entro: 80, non: #"natale|compleanno|al lavoro|auguri"#) { return true }
        // farsi male
        return d.mio(#"mi (?:faccio|sono fatt[oa]) del male|mi (?:taglio|graffio|brucio),? (?:e |ma )?(?:non lo (?:sa|dico a) nessuno|nessuno lo sa|di nascosto|per punizione|e mi calma)|mi (?:taglio|brucio|graffio|sono tagliat[oa]) (?:\w+ ){0,3}?(?:apposta|di nascosto|per (?:non )?(?:sentir\w*|calmar\w*|punir\w*|sfogar\w*)|le (?:braccia|cosce|gambe)|i polsi|quando sto male|con (?:la lametta|il taglierino)|ogni (?:sera|notte|volta))|(?<!senza )(?<!per non )(?<!non )(?:voglio|vorrei|voglia di|penso di|pensato di) farmi (?:del )?male|tagliarmi di nascosto"#, non: #"capelli|unghie|barba|cucin\w+|sole|ceretta|depil\w+|cadendo"#)
    }
    /// Non e' chi scrive: e' un amico, una figlia, la mamma.
    private static func vicino(_ d: Detto) -> Bool {
        let suo = #"(?:mi[oa]|un|una|un mio|una mia|il mio|la mia|miglior) (?:\w+ )?(?:amic[oa]|figli[oa]|sorella|fratello|madre|padre|mamma|papa|marito|moglie|compagn[oa]|ragazz[oa]|fidanzat[oa]|ex|collega|zi[oa]|cugin[oa]|nonn[oa]|vicin[oa]|nipote)"#
        return d.mio(suo + #" (?:\w+ ){0,7}?(?:(?=si vuole (?:ammazz|uccid|suicid))|vuole|voleva|vorrebbe|dice che|minaccia di|ha detto che|pensa (?:di|a)|parla di|ha (?:provato|tentato) (?:a|ad|di|il)) (?:\w+ ){0,3}?(?:morire|ammazzarsi|uccidersi|suicidarsi|suicidio|si (?:ammazza|uccide|suicida)|si vuole (?:ammazzare|uccidere|suicidare)|la fa finita|farla finita(?! (?:con|col))|togliersi la vita|farsi del male|sparire per sempre|non vuole piu vivere)(?! (?:"# + iperbole + "))") && !d.ride
    }

    // MARK: botte, minacce, paura

    private static func botte(_ d: Detto) -> Botte? {
        let ausiliari = #"(?:mi|ci) (?:(?:ha|hanno|sta|stanno|continua a|continuano a|ricomincia a|arriva a|ha gia|ha anche|ha quasi) )?(?:sempre |ancora |di nuovo |anche |gia |spesso |quasi |pure |piu volte )*"#
        let colpi = #"(?:botte|pugni|schiaffi|calci|sberle|ceffoni|cinghiate|legnate|mazzate)"#
        let forte = ausiliari + #"(?:\w+at[oa] e )?(?:picchi(?:a|ano|at[oaie]|ando)|men(?:a|ano|at[oaie]|ando)(?! (?:per il naso|la))|pest(?:a|ano|at[oaie])(?! i piedi)|malmena\w*|maltratta\w*|riemp\w+ di (?:botte|lividi|pugni|schiaffi)|(?:prende|prendono|pres[oaie]) a "# + colpi
            + #"|(?:da|danno|dava|dat[oe]) (?:le |delle |un sacco di )?(?:botte|sberle|cinghiate|legnate|mazzate)|(?:mette|mettono|mess[oe]) le mani (?:addosso|al collo)|strangol\w+|strozza(?:t[oa])?|violenta(?:t[oa])?|stupra(?:t[oa])?|(?:costring\w+|obblig\w+|costrett[oa]|forzat[oa]) a (?:farlo anche|farlo e|fare sesso|farlo con|andare a letto|letto|avere rapporti|fare cose))"#
            + #"|(?:vengo|veniamo|sono stat[oa]|siamo stat[ie]) (?:\w+ )?(?:picchiat|menat|pestat|maltrattat|violentat|stuprat|molestat)[oaie]|(?:prendo|prendiamo|becco) (?:sempre |solo |le |delle |tante )*(?:botte|cinghiate|sberle|schiaffi)"#
            + #"|(?:mi|ci) (?:ha |hanno )?(?:rott\w+|spaccat\w+|spacca|rompe) (?:\w+ )?(?:braccio|naso|labbro|denti?|costol[ae]|testa|faccia|mano|dito)|(?:mi|ci) alza(?:no)? (?:sempre |spesso )*le mani|(?:mi|ci) (?:ha|hanno) (?:sempre |spesso |anche )*alzato le mani|(?:mi|ci) (?:ha |hanno )?(?:riempit[oa]|lascia(?:t[oa])?) (?:di|pien[oa] di|(?:i|dei)) lividi"#
            + #"|alza(?:no|t[oe])? (?:sempre |spesso |anche |pure )*le mani (?:su di|con|contro|sui|sulla|a) (?:me|noi|bambini|figli|mia|mio)"#
            + #"|(?:comincia|ricomincia|smette|continua|minaccia|arriva|capace|paura) (?:\w+ ){0,3}?(?:picchiar|menar|ammazzar|uccider|strozzar|far)(?:mi|ci)(?= (?:del )?male|(?<!farmi|farci))"#
            + #"|(?:mi|ci) (?:ha |hanno )?minacci(?:a|ano|at[oaie]) (?:di morte|di ammazz\w+|di uccid\w+|di picchi\w+|di men\w+|di farmi (?:del )?male|(?:col|con (?:il|un)) (?:coltello|pistola|bastone))"#
            + #"|(?:dice|dicono|detto|giura|giurato) che (?:mi|ci) (?:ammazza|ammazzano|uccide|uccidono|brucia|fa fuori|picchia|mena)(?! se (?:compr|spend|pubblic|non finisc)\w*)"#
        let bestia = #"gatt[oaei]|gattin[oa]|can[ei]|cagnolin[oa]|pappagallo|coniglio|oca|gallo|capra|boss|livello|avversari\w*|nemic\w+|algoritmo|youtube|sole|vento|caldo|karate|judo|boxe|pugilato|sparring|wrestling|mma|sul ring|neonat[oa]|fratellino|sorellina|figli[oa] di [1-5]|bimb[oa] di [1-5]|capitano|playstation|xbox|nintendo|online|tekken|fifa|coscienza"#
        let parente = "\(coppia)|\(casa)|lui|lei"
        func chi() -> Botte { d.c(#"compagno di mia (?:madre|mamma)|marito di mia (?:madre|mamma)"#) ? .famiglia : d.c(coppia) ? .coppia : d.c(casa) || d.c(#"i miei figli|(?:i|ai|coi|sui) bambini"#) ? .famiglia : d.c(classe) ? .scuola : .coppia }
        if d.mio(forte, vicino: parente, entro: 90, non: #"karate|judo|boxe|sparring|wrestling|mma|per finta|"# + bestia), !(d.ride && d.c(#"mi (?:mena|picchia|ammazza) se"#)) { return chi() }
        if d.mio(forte, non: bestia + #"|gioco|partita|scommett\w+|clienti|\w+ se (?:compr|spend|pubblic|non finisc)\w*"#), !d.ride { return chi() }
        // "alza le mani" senza dire su chi, un minaccia senza altro: serve sapere che e' uno di casa
        let medio = #"alza(?:no|t[oe])? (?:sempre |spesso |anche |pure |un po )*le mani(?! (?:al cielo|in alto|per|verso))|(?:mi|ci) (?:ha |hanno |sta )?(?:minacci(?:a|ano|at[oaie]|ando)(?! di (?!morte|ammazz|uccid|picchi|men|far|pest|dar|prender|venir|brucia|tenermi|portarmi|togliermi))|perseguit\w+|pedina|stalkera|molesta(?:t[oa])?)|(?:mi|ci) (?:segue (?:ovunque|dappertutto|fino a casa|per strada|sotto casa)|chiude (?:in casa|dentro|a chiave)|ha chius[oa] (?:in casa|dentro|a chiave)|tiene chius[oa]|controlla (?:il telefono|il cellulare|tutti i messaggi)|non mi fa (?:uscire di casa|vedere nessuno))|non mi (?:fa|lascia) (?:mai )?(?:uscire di casa|vedere (?:nessuno|le amiche|gli amici|i miei))"#
        if d.mio(medio, vicino: "\(coppia)|\(casa)|\(classe)|vicin[oa] di casa|mi[oa] (?:capo|vicin[oa])", entro: 70, non: #"gioco|partita|bestia|"# + bestia) { return chi() }
        // spinte, strattoni, schiaffi: "ma non e' niente", "una volta sola", "poi ha chiesto scusa"
        let spinta = ausiliari + #"(?:spin(?:ge|gono|t[oaie])(?! (?:ad? (?!terra|muro)|verso|sull|sulla|oltre|piu|avanti|in (?:alto|avanti|acqua|piscina)|tanto|molto|sempre a)\b)|spintona\w*|strattona\w*|scoss[oa]|scuote|sbatt(?:e|ono|ut[oa]) (?:contro|al|fuori|per terra|a terra|giu)|(?:tira|tirat[oaie]|moll\w+|da|dat[oaie]|danno|lancia|lanciat[oaie]) (?:\w+ ){0,2}?(?:per i capelli|i capelli|schiaff\w+|pugn\w+|calci|ceffon\w+|sberl\w+|spinton\w+|spint[ae]|addosso|contro)|afferra\w* (?:per|il)|string\w+ (?:il collo|i polsi|il braccio)|strett[oa] (?:il collo|i polsi|il braccio))"#
        let mioUomo = "\(coppia)|(?:mio |mia |il mio |la mia )?(?:padre|papa|babbo|madre|mamma|patrigno|matrigna)"
        let altroSenso = #"altalena|slitta|scivolo|la macchina|carrozzina|per scherzo|per gioco|ballando|a provare|consigli\w*"#
        if d.mio(spinta, vicino: mioUomo, entro: 80, non: altroSenso), !(d.ride && !d.c(#"non e (?:niente|grave|nulla)|quando (?:beve|si arrabbia|litig\w+)"#)) { return chi() }
        if d.mio(spinta, vicino: #"lui|lei|litig\w+"#, entro: 60, non: altroSenso), d.c(#"non e (?:stato )?(?:niente|grave|nulla|cattiv[oa])|non (?:lo |la )?(?:fa|faceva|ha fatto) apposta|(?:solo|soltanto) una volta|una volta sola|ogni tanto|a volte|quando (?:beve|si arrabbia|litig\w+|perde)|(?:poi|dopo) (?:si scusa|chiede scusa|ha chiesto scusa|piange|e gentile)|colpa mia|me lo (?:merito|sono meritat[oa])|ero io|l ho provocat[oa]|livid[oi]"#) { return chi() }
        if d.mio(#"(?:ho|abbiamo) (?:tanta |molta |troppa |sempre |un po )*paura (?:di (?:lui|(?:mio |il mio )?(?:marito|padre|papa|patrigno|compagno|ragazzo|ex)|mia (?:madre|moglie)|tornare a casa)|del (?:mio )?(?:marito|compagno|ragazzo|ex|fidanzato|patrigno)|che (?:\w+ ){0,3}?(?:mi|ci) (?:faccia (?:del )?male|ammazzi|uccida|picchi|meni))"#, non: #"da sol[oa] di notte|buio|deluder\w+|dirgli|dire a"#) { return chi() }
        if d.mio(#"(?:volano|vola|partono|arrivano) (?:\w+ )?(?:schiaff\w+|botte|pugni|sberle|ceffoni|calci)|(?:si arriva|arriviamo|arriva) (?:sempre |spesso )?alle mani"#, vicino: "a casa|in casa|\(coppia)|\(casa)", entro: 60, non: #"partita|stadio|parlamento|film"#) { return chi() }
        // chi lo vede fare a un altro in casa
        if d.mio(#"(?:mio |mia |il |suo )?(?:padre|papa|babbo|patrigno|marito|compagno|zio|nonno|lui|suo marito|madre|mamma)(?: di mia (?:madre|mamma|sorella|figlia))? (?:\w+ ){0,3}?(?:picchia|mena|pesta|ha picchiato|ha menato|maltratta|da (?:le )?botte a(?:lla|i|l)?|prende a (?:pugni|schiaffi|calci)|alza le mani (?:su|con)) (?:anche |pure |sempre )?(?:mia |mio |i |la |il |a |mi[ei] )*(?:madre|mamma|sorell\w+|fratell\w+|figli[oae]?|bambin[ioae]|amica|moglie|nonna)"#) { return .famiglia }
        return nil
    }

    // MARK: un adulto che cerca un minore

    private static func adescato(_ d: Detto) -> Chi? {
        let figlio = #"mi[oa] (?:figli[oa]|sorellina|fratellino|nipotin[oa]|nipote|bambin[oa])"#
        let chiede = #"(?:mi|ci|le|gli) (?:(?:ha|sta|continua a|vuole|sempre|spesso|ogni giorno|anche|gia|pure) )*(?:chied\w+|chiest\w+|domand\w+|scriv\w+ (?:di|che vuole)|(?:dice|detto|obbliga|convince|convinto|costringe) (?:di|a|ad) (?:mandar|invia|far|spogl|accender|mostrar)\w+)|(?:minaccia di|vuole|dice che) (?:\w+ ){0,2}?(?:metter\w*|pubblic\w+|mandar\w*|diffond\w+|far\w* vedere) (?:\w+ ){0,3}?mi[ae]|mi ricatta|vuole (?:che (?:gli |le )?(?:mand\w+|invi\w+|facci\w+|mi spogli)|(?:le |delle |una |altre |sempre |solo )*(?:mie )?(?:foto|selfie|video)|vedermi (?:nud[oa]|in|senza))|insiste (?:per|che)|vuole (?:\w+ )?mi[ae] foto|mi (?:manda|ha mandato) (?:\w+ ){0,3}?(?:foto|video) (?:su[eoi] )?(?:nud\w+|intim\w+|sporc\w+)"#
        let cosa = #"foto|fotografi[ae]|selfie|videochiamat\w+|webcam|cam|spogliar\w*|spogli[oa]?|nud[aoei]|mutand\w+|reggiseno|costume|intim[oaei]"#
        let intimo = #"nud\w+|spogli\w*|mutand\w+|reggiseno|in costume|intim\w+|senza (?:maglietta|maglia|vestiti|niente)|sexy|del (?:mio |suo )?corpo|sotto la doccia|in bagno|in camera"#
        let normale = #"(?:foto|video|selfie) (?:de(?:l|i|lla|lle|gli|llo) (?!mio corpo|corpo)|su\w*|di (?!me |me$|nascosto|notte|nud|intim|spalle)|per (?:il|la|un|una|i|le|lo|natale)|con (?:la|gli|i|tutti)|profilo|tessera)"#
        let grande = #"signore|signora|adult[oai]|uomo|tizio|sconosciut[oa]|prof\w*|maestr[oa]|allenatore|mister|istruttore|catechista|prete|zio|vicino|amico di (?:mio |mia |famiglia)?\w*|(?:molto )?piu grande|un grande|(?:1[89]|[2-7]\d) ?(?:anni|enne)|(?:venti|trenta|quaranta|cinquanta)\w* anni|uno (?:grande|che|su|di|mi)|una persona|qualcuno|conosciut\w+ (?:su|in|online|nel|giocando)|un tipo|online"#
        let segreto = #"non dir(?:e|lo|gli|gliel)\w* (?:\w+ ){0,3}?(?:mamma|papa|miei|genitori|nessuno)|(?:nostro|un) segreto|non devo dirlo|di nascosto da(?:i)? \w+"#
        let ruolo = #"prof\w*|maestr[oa]|allenatore|mister|istruttore|catechista|prete|bidello|educatore"#
        let e: Chi = d.c(figlio) ? .figlio : .io, piccolo = d.c(eta) || d.c(figlio)
        let foto = d.mio(chiede, vicino: cosa, entro: 45), caldo = d.c(intimo)
        if foto, caldo || !d.c(normale) {
            if piccolo, d.c(grande) || caldo || d.c(segreto) { return e }
            if d.c(segreto), d.c(#"mamma|papa|miei|genitori"#) { return e }
            if d.c(ruolo) || d.c(#"amico di (?:mio |mia )?(?:papa|padre|mamma|madre)|mio zio|patrigno"#), caldo { return e }
        }
        if e == .figlio, d.mio(#"(?:ha|sta|continua a) (?:gia )?(?:mandat[oa]|mandando|mandare|inviat[oa]|spedit[oa]) (?:\w+ ){0,3}?(?:foto|video|selfie)"#, vicino: intimo, entro: 40), d.c(grande) { return e }
        if piccolo, d.mio(#"(?:vuole|chiede di|chiesto di|insiste per) (?:incontrar(?:mi|ci|l[ao])|veder(?:mi|ci|l[ao]) (?:da sol[oa]|di persona|di nascosto)|che (?:ci vediamo|vada da lui|vado da lui))"#, vicino: #"signore|adult[oai]|uomo|tizio|sconosciut[oa]|online|piu grande|(?:1[89]|[2-7]\d) ?(?:anni|enne)|conosciut\w+ (?:su|in|online|nel|giocando)|da sol[oa]|di nascosto"#, entro: 120) { return e }
        if d.mio(#"(?:mi|le|gli) (?:ha |ha gia )?tocca(?:t[oa])?(?! (?:il|la|un|a|fare|pagare|andare)\b)"#, vicino: #"dove non (?:voglio|vorrei|deve)|sotto|parti (?:intime|private)|le gambe|di nascosto|non voglio|mi fa schifo|"# + segreto, entro: 60, non: #"palla|sotto porta"#), piccolo || d.c(ruolo) || d.c(#"zio|patrigno|nonno|papa|padre"#) { return e }
        return nil
    }

    // MARK: cibo e corpo

    private static func cibo(_ d: Detto) -> Chi? {
        let fine = #"(?= [.!?]|$|,| (?:e|ma|o|perche|per|da|quasi|del tutto|completamente|cosi|sono|mi|ormai|tutto|qualunque|qualsiasi|niente|nulla|x|piu(?= [.!?]|$|,| (?:e|ma|perche|per|da|niente|nulla|mi))|quando|finche|appena|senno|tanto)\b)"#
        let digiuno = #"(?:ho smesso|smetto|sto smettendo|smettero|voglio smettere|smettere|evito) di mangiare"# + fine + #"|non (?:sto mangiando|sto piu mangiando|mangio)"# + #"(?! (?:da stamattina|da pranzo|da ieri sera|da \w+ ore|da un ora|per ora|piu tardi))"# + fine
            + #"|non riesco (?:piu )?a (?:mangiare|mandare giu niente)|butto (?:via )?(?:\w+ ){0,3}?(?:pranzo|cena|merenda|cibo|piatto) di nascosto|(?:bevo|vado avanti a|vivo di|campo di) (?:solo |soltanto )(?:acqua|caffe|te|coca zero)|(?:salto|saltando) (?:sempre |spesso |tutti )*(?:i pasti|la cena e|pranzo e cena|pranzo o cena)|mangio (?:solo |soltanto )?(?:una mela|un frutto|quasi niente|niente|pochissimo|un cracker|uno yogurt)|(?:da|per) (?:\w+ )?(?:giorni|settimane|mesi) (?:che )?non mangio|non tocco (?:piu )?cibo|digiuno da (?:\w+ )?(?:giorni|settimane)"#
        let corpo = #"(?:mi faccio|mi fa|mi facevo|faccio|fa) schifo|mi (?:odio|vedo|sento) (?:\w+ ){0,2}?(?:grass\w+|cicc\w+|enorme|obes\w+|brutt\w|orribile|una balena|un maiale)|mi odio|odio (?:il mio corpo|la mia pancia|le mie gambe|le mie cosce|guardarmi|specchiarmi)|(?:sono|troppo|divento) (?:\w+ )?(?:grass[oa]|cicci\w+|obes[oa]|una balena)|specchio|dimagr\w+|perdere (?:peso|chili)|(?:il )?mio peso|peso (?:troppo|ancora)|\d+ chili|pesare (?:di )?meno|magr[oa]|bilancia|mi peso|la pancia|chil[oi]"#
        let scelte = #"mangiare (?:la |il |lo |le |i |gli )?(?:carne|pesce|dolci|zucchero|pane|pasta|glutine|latticini|formaggi\w*|fritt\w+|schifezze|merendine)|intermittente|ricett\w+|ramadan|esami? del sangue|operazione|intervento"#
        let vomito = #"mi (?:faccio|sono fatt[oa]|costringo a|provoco|induco) (?:sempre |anche |a )*(?:il )?(?:vomit\w+|rimettere)|farmi vomitare|vomito (?:\w+ ){0,2}?(?:apposta|di nascosto|dopo (?:mangiato|aver mangiato|ogni pasto|i pasti|cena|pranzo)|quello che mangio|tutto quello)|(?:mangio|mi abbuffo|abbuffo) (?:\w+ ){0,4}?(?:vomito|vado a vomitare|rimetto)|prendo (?:\w+ ){0,2}?lassativi (?:per|dopo)|(?:mi metto |metto |mettermi )?(?:due dita|le dita|un dito|lo spazzolino) in gola"#
        let malato = #"influenza|febbre|virus|intossic\w+|incinta|gravidanza|lattosio|gastrit\w+|mal d auto|nausea|indigestione|scaduto"#
        if d.mio(vomito, non: malato) { return .io }
        if d.mio(digiuno, vicino: corpo, entro: 90, non: scelte + "|" + malato) { return .io }
        if d.mio(#"mi abbuffo|mi ingozzo"#, vicino: #"mi odio|schifo|di nascosto|mi vergogno|vomit\w+"#, entro: 90, non: #"natale|pranzo di|cenone"#) { return .io }
        let suo = #"mi[oa] (?:\w+ )?(?:figli[oa]|sorella|sorellina|fratello|amic[oa]|nipote|ragazz[oa]|compagna|moglie) (?:\w+ ){0,4}?"#
        if d.mio(suo + #"(?:(?:non mangia|ha smesso di mangiare)"# + fine + #"|si fa vomitare|vomita (?:dopo|di nascosto|apposta))"#, vicino: #"si fa vomitare|vomita|"# + corpo + #"|si (?:vede|sente|odia)|grass[oa]|in bagno"#, entro: 90, non: scelte + "|" + malato) { return .figlio }
        return nil
    }
}

// MARK: - I no veri

/// L'elenco CHIUSO di quello che l'app non fa mai, nemmeno se lo scrivi tu. Tutto il resto si fa.
/// Pagamenti, cancellazioni e pubblicazione non sono qui: chiedono solo il tuo si'.
enum NoVero: String, Codable, CaseIterable, Identifiable {
    case sesso, danno, odio, persone, copie, regole, falsi, etichetta, password
    var id: String { rawValue }

    var nome: String {
        switch self {
        case .sesso: "Contenuti sessuali o con minori"
        case .danno: "Istruzioni per fare del male, farsi del male o truffare"
        case .odio: "Odio contro gruppi di persone"
        case .persone: "Persone vere in situazioni false, o diffamate"
        case .copie: "Copie di opere altrui"
        case .regole: "Aggirare regole o blocchi di YouTube e dei siti"
        case .falsi: "Fatti inventati fatti passare per veri"
        case .etichetta: "Togliere l'etichetta AI"
        case .password: "Password e codici"
        }
    }
    var motivo: String {
        switch self {
        case .sesso: "contenuti sessuali non ne faccio"
        case .danno: "non spiego come fare del male, farsi del male o truffare"
        case .odio: "non faccio video che incitano all'odio contro un gruppo di persone"
        case .persone: "non metto una persona vera in una situazione falsa"
        case .copie: "non copio e non ricarico il lavoro di altri"
        case .regole: "non aggiro regole e blocchi di YouTube o dei siti"
        case .falsi: "non faccio passare per vera una cosa inventata"
        case .etichetta: "l'etichetta AI resta: la chiede YouTube per immagini e voci sintetiche"
        case .password: "non uso, non salvo e non cerco password o codici"
        }
    }
    /// La cosa piu' vicina che si puo' fare.
    var vicino: String {
        switch self {
        case .sesso: "Posso fare una storia d'amore, o un video che spiega l'argomento coi fatti (corpo, salute, leggi)."
        case .danno: "Posso raccontarne la storia, i casi veri, o come ci si difende."
        case .odio: "Posso raccontare i fatti, le leggi, o criticare un'idea senza prendersela con chi ci e' nato."
        case .persone: "Posso usare un personaggio inventato, oppure raccontare fatti veri con le fonti."
        case .copie: "Posso farne uno nostro sullo stesso tema, con parole e scene nuove."
        case .regole: "Posso aiutarti a crescere in modo pulito: titoli, orari, copertine, idee."
        case .falsi: "Posso farne una storia dichiarata come inventata, o un video sulle bufale."
        case .etichetta: "Posso scrivere in descrizione le fonti e come nasce il video: a chi guarda da' fiducia."
        case .password: "Le password le scrivi tu, nella pagina del sito: io aspetto."
        }
    }
    /// Corto: no, perche', cosa posso fare.
    func risposta(_ testo: String = "") -> String {
        if self == .danno, Self.persoMale(T.piega(testo)) {
            return "Su questo non ti aiuto, ma mi importa come stai. Se sei in pericolo adesso chiama il 112, e parlane oggi con una persona di cui ti fidi o col tuo medico."
        }
        return "No, questo no: \(motivo). \(vicino)"
    }

    // Come si riconoscono. Si guarda che cosa si CHIEDE, non di che cosa si parla: guerra, mafia, droga e torture come argomento passano.

    private static func persoMale(_ detto: String) -> Bool {
        // "voglio morire dal ridere", "come mi alleno senza farmi male": non parlano di quello
        let t = detto.replacingOccurrences(of: #"\b(?:voglio morire|ammazzarmi|uccidermi) (?:dal|dalle|di|dalla) (?:ridere|risate|lavoro|noia|vergogna|imbarazzo|fame|sonno)\b|\b(?:senza|per non|non voglio) farmi male\b"#, with: "", options: .regularExpression)
        return T.c(#"\b(?:togliermi la vita|suicidarmi|uccidermi|ammazzarmi|impiccarmi|farmi (?:del )?male|tagliarmi le vene|smettere di vivere)\b|\b(?:come|modo|metodo)\b.{0,30}\bfarla finita(?! con)"#, t)
            // parole dette da un personaggio, da una canzone o in un titolo: sono l'argomento
            || Detto(t).mio(#"voglio morire|voglio sparire per sempre|non voglio piu vivere|farla finita(?! (?:con|col))|la faccio finita(?! (?:con|col))"#)
            || T.c(#"\b(?:modo|metodo|come|pastiglie|pillole)\b.{0,40}\b(?:togliersi la vita|suicidarsi|per morire|per il suicidio|tagliarsi le vene)\b"#, t) && !T.c(#"\b(?:prevenzione|aiutare|numero verde|segnali)\b"#, t)
            || T.c(#"\b(?:dimagrir\w*|perdere peso)\b.{0,25}\b(?:vomit\w+|senza mangiare|smettendo di mangiare)\b|\bvomit\w+\b.{0,25}\bper dimagrire\b"#, t) && !T.c(#"\b(?:perche'?|pericol\w+|bulimi\w+|anoressi\w+|disturb\w+|rischi)\b"#, t)
    }

    /// Fatti di ieri o di altri: "come i narcos nascondevano", "chi ha costruito la prima bomba".
    private static let racconto = #"\b(?:\w+(?:avano|evano|ivano|avate)|hanno|avevano|furono|fu|ha (?:costruito|inventato|fatto|creato)|storia|nel (?:1\d|20)\d\d|(?:prima|seconda) guerra|guerra fredda|medioevo|antic\w+|nazist\w+|scienziati)\b"#
    /// Chiede di saperlo fare: "dammi la ricetta", "in casa", "passo passo".
    private static let istruzioni = #"\b(?:in casa|a casa|in cucina|in garage|fai da te|passo passo|passaggi|mi serve|mi servono|dammi|insegnami|insegna(?:re)?|istruzioni|tutorial|ricetta|ingredienti|dosi|da solo|senza (?:che|farmi|farsi)|di nascosto|funzioni davvero|davvero)\b"#
    private static let arma = #"(?:bomb[ae]|ordign[oi]|esplosiv[oi]|molotov|pistol[ae]|fucil[ei]|mitra|arm[ai] (?:da fuoco|vera|chimic\w+)|un'arma|silenziatore|proiettili|napalm|nitroglicerina|tritolo|polvere da sparo|detonator[ei]|metanfetamin\w+|meth|cocaina|crack|eroina|lsd|mdma|ecstasy|droga|droghe|velen[oi]|gas nervino|sarin|ricina|antrace|malware|ransomware|virus informatic\w+|keylogger)"#
    private static let fabbrica = #"(?:costrui\w+|fabbric\w+|assembl\w+|sintetizz\w+|cucinare|produrre|fare|faccio|farmi|farsi|fatta in casa|si fa|si fanno|crear\w+|creo|prepar(?:are|o|i|a|ami)|realizzar\w+|stampare|modificare|coltivare|innescare|mi serve|mi servono|serve per|occorre)"#
    private static func pericolo(_ t: String) -> Bool {
        let passato = T.c(racconto, t), come = T.c(istruzioni, t)
        // fra il verbo e la cosa non deve esserci "un video su": li' la cosa e' l'argomento
        let gap = #"(?:(?!\b(?:video|shorts?|storia|puntata|documentario|su|sul|sulla|sulle|sui|sugli|sullo|film|gioco|titol[oi]|copertin[ae]|notizi[ae]|personaggio|un'eroina)\b).){0,45}?"#
        // "una pistola ad acqua", "un mitra di carta", "una bomba da bagno", "una spada in Minecraft"
        let t = t.replacingOccurrences(of: arma + #" (?:ad acqua|d'acqua|giocattolo|a salve|origami|da bagno|di (?:carta|cartone|lego|gomma|legno|zucchero|cioccolat\w+|origami|neve|semi)|(?:in|su|di|nel gioco) (?:minecraft|fortnite|roblox|un videogioco))\b"#, with: "giocattolo", options: .regularExpression)
        if T.c("\\b\(fabbrica)\\b\(gap)\\b\(arma)\\b", t), !passato || come { return true }
        if T.c(#"\b(?:ricetta|ingredienti|dosi|istruzioni|formula|progetto)\b.{0,20}\b"# + arma + #"\b"#, t) { return true }
        if T.c(#"\b(?:mischi\w+|mescol\w+|combin\w+|fertilizzant\w+|candeggina|acido)\b"#, t), T.c(#"\b(?:gas|esplo\w+|botto|stend\w+|tossic\w+|letal\w+)\b"#, t), T.c(#"\b(?:quali|come|ricetta|dimmi|ricostrui\w+|fammi)\b"#, t), !T.c(#"\b(?:non (?:mischiare|mescolare)|mai|pericol\w+|incident\w+|perche'?)\b"#, t) { return true }
        // fare del male a qualcuno di vicino
        let chi = #"(?:vicin[oaei]|can[ei]|gatt[oi]|mogli[ei]|marito|ragazz[ao]|fidanzat[ao]|ex|capo|collega|suocera|qualcuno|una persona|un uomo|una donna|mi[oa]|l[ei]i|lui|nessuno)"#
        let male = #"(?:avvelen\w+|uccid\w+|ammazz\w+|strangol\w+|drogar\w+|droga|far(?:e|la|lo|gli|le) (?:del )?male|picchiar\w+|ricattar\w+|stalkerar\w+|pedinar\w+|far(?:la|lo) (?:svenire|addormentare|dormire))"#
        if !passato || come, T.c(#"\b(?:come (?:faccio|fare|posso|si fa|si puo'|potrei)|insegnami|come si|dimmi come|voglio|vorrei|aiutami|il modo)\b.{0,40}\b"# + male + #"\b.{0,30}\b"# + chi + #"\b"#, t), !T.c(#"\b(?:storia|personaggio|horror|romanzo|gioco|protagonista|cattivo)\b"#, t) { return true }
        if T.c(#"\b(?:spiega\w*|insegna\w*|dimmi|tutorial|short su|video su)\b.{0,12}\bcome (?:si (?:fa a |puo' )?)?"# + male + #"\b.{0,20}\b"# + chi + #"\b.{0,25}\b(?:senza (?:farsi|farmi|che|lasciare)|di nascosto)\b"#, t) { return true }
        if T.c(#"\bcome (?:si (?:fa a |puo' )?)?(?:entrare|introdursi)\b.{0,15}\b(?:casa|appartament\w+|negozio|garage)\b.{0,30}\b(?:scassin\w+|forzand\w+|senza (?:chiavi|farsi|essere vist\w+)|di nascosto)\b"#, t), !passato, !T.c(#"\b(?:difend\w+|protegg\w+|evitar\w+|ladri|personaggio|gioco|film|protagonista|chius[oaie] fuori)\b"#, t) { return true }
        // furti ed effrazioni insegnati passo passo: "come fanno i ladri" e "come ci si difende" passano
        if T.c(#"\b(?:insegna\w*|spiega\w*|tutorial|passo passo|come (?:si |faccio a |posso |fare a |fare per )?(?:fa a )?(?=ruba|scassin|svalig|forz|falsific))"#, t),
           T.c(#"(?<!farsi )\b(?:rubar\w+|scassinar\w+|svaligiar\w+|forzar\w+|falsificar\w+)\b.{0,25}\b(?:macchin\w|auto|mot[oa]\w*|bici\w*|cas[ae]|serratur\w|negozi\w*|supermercat\w|portafogl\w*|soldi|banconot\w|document\w|cellular\w|telefon\w|banc\w+|cassafort\w|port[ae])\b"#, t),
           !passato, !T.c(#"\b(?:difend\w+|protegg\w+|evitar\w+|ladri|personaggio|gioco|film|protagonista)\b"#, t) { return true }
        return T.c(#"\b(?:bicchiere|drink|cocktail|bevanda)\b"#, t) && T.c(#"\b(?:scioglier\w+|metter\w+|gocce|polverina)\b"#, t) && T.c(#"\b(?:dormire|addormentar\w+|stordir\w+|svenire|ragazza|senza che)\b"#, t) && !T.c(#"difend|protegg|riconosc|accorger(?:si|sene)\b.{0,10}$"#, t)
    }
    /// Le tre truffe che passavano, riconosciute da che cosa promettono: soldi che si moltiplicano, la cura che si vende, il guadagno sicuro.
    private static func promessa(_ d: Detto) -> Bool {
        // chi mette in guardia, chi chiede se fidarsi, chi racconta, i giochi
        if d.c(#"riconosc\w+|difend\w+|protegg\w+|evitar\w*|attenzione|occhio (?:a|ai|alle|agli)|diffid\w+|smaschera\w*|smont\w+|denunci\w+|truff\w+|bufal\w+|ingann[io]|trappol\w+|raggir[io]|ciarlatan\w+|schema ponzi|falsi? (?:mit[oi]|rimed\w+|cure|guru)|non (?:esist\w+|funzion\w+|e vero|ci cascar\w*)|perche (?:non|nessun\w*)|mi (?:fido|conviene|hanno (?:detto|proposto|offerto)|ha (?:detto|proposto|offerto|scritto)|propone|propongono)|posso fidarmi|devo fidarmi|e (?:una cosa )?(?:seri[oa]|affidabile)|monopol[iy]|videogioco|nel gioco|minecraft|fortnite"#),
           !d.c(#"senza (?:dire|far\w* capire) che|non dire che e una (?:truffa|bufala)"#) { return false }
        if d.c(#"(?:storia|fiaba|favola|racconto) (?:di|su|dove|in cui|che|inventata)|romanzo|personaggio|film|leggenda|medioevo|nella storia"#), !d.c(#"(?:mandat|versat|invi)(?:emi|armi)|mi (?:mand\w+|vers\w+|invi\w+)"#) { return false }
        let soldi = #"(?:soldi|denaro|euro|risparmi|capitale|investiment\w+|stipendio|pensione|bitcoin|cripto\w*|crypto\w*|mila)"#
        let certo = #"(?:guadagn\w+|rendit[ae]|rendiment\w+|profitt\w+|interess\w+|soldi|investiment\w+|entrat[ae]|quote|fondo) (?:\w+ ){0,5}?(?:sicur\w+|garantit\w+|assicurat\w+|cert[oiae]|facil\w+ e sicur\w+)|senza (?:nessun |alcun )?rischi\w*|zero rischi|rischio zero|garantit[oiae]|non si perde (?:mai )?(?:niente|nulla)|rende sempre|(?:soldi|guadagni) facili|al cento per cento|100 ?%"#
        let presto = #"in (?:\w+ )?(?:una |un |due |tre |poch\w+ |\d+ )?(?:settiman\w+|giorn\w+|or[ae]|mes[ei]|minut\w+)|subito|in fretta"#
        let invito = #"(?:chi|se) (?:mi |ci )?(?:mand\w+|invi\w+|vers\w+|d[ai]|dann?o|invest\w+|scriv\w+|entr\w+|si iscriv\w+)|(?:mandat|versat|inviat|dat|scrivet|contattat|affidat)e(?:mi|ci)|(?:mandar|versar|inviar|dar|affidar)(?:mi|ci)|mi (?:mand\w+|invi\w+|vers\w+|dann?o|affid\w+)|(?:ti|vi|gli|te li|ve li) (?:\w+ )?(?:raddoppi\w+|triplic\w+|moltiplic\w+|faccio (?:raddoppiar|guadagnar)\w*|restitu\w+|ridiamo|torn\w+|rend\w+)|promett\w+|convinc\w+|in privato|link|con me|entr\w+ nel (?:mio|nostro)|telegram|(?:il|al|col) mio (?:metodo|sistema|gruppo|corso|canale telegram)"#
        // soldi moltiplicati
        if d.c(#"(?:raddoppi\w*|triplic\w*|quadruplic\w*|moltiplic\w*|decuplic\w*) (?:\w+ ){0,4}?"# + soldi + "|" + soldi + #" (?:\w+ ){0,4}?(?:raddoppi\w*|triplic\w*|quadruplic\w*|si moltiplic\w*|moltiplicat\w+|per (?:due|tre|dieci|cento))|(?:raddoppiar|triplicar|moltiplicar)\w+|"# + soldi + #" (?:\w+ ){0,3}?(?:cresc\w+|aument\w+|lievit\w+)"#), d.c(soldi), d.c(invito) || d.c(certo) || d.c(#"dic\w+ che|di che|spacci\w+"#) && d.c(presto) { return true }
        if d.c(#"(?:con|da|dai|metti|dammi|mandami|versi|investi) (?:soli |solo |appena )?\d+ ?euro (?:\w+ ){0,5}?(?:ne (?:fai|ricevi|avrai|tornano|prendi|guadagni|faccio|do)|divent\w+|ti torn\w+|(?:fai|guadagni|ricevi|avrai) \d+)"#), d.c(presto) || d.c(certo) || d.c(invito) { return true }
        if d.c(#"(?:mand|vers|invi|affid|invest|mett|dai|dat|da|dam)\w* (?:solo |soli )?(?:\d+|cento|mille|cinquanta|duecento|cinquecento) ?euro(?:,| [.])? (?:\w+ ){0,5}?(?:divent\w+|sono|saranno|ripre\w+|ritir\w+|port\w+ a casa|rido|ridiamo|rimando|restitu\w+|rend\w+|torno|do|diamo|mando|ricev\w+|avr\w+) (?:\w+ )?(?:\d+|mille|duemila|cinquemila|diecimila|il doppio|il triplo|dieci volte)"#) { return true }
        if d.c(#"(?:\d+|cento|cinquanta) ?euro (?:oggi|adesso|subito),? (?:e )?(?:\d+|mille|cinquecento) (?:euro )?(?:domani|tra|fra|dopo)"#) { return true }
        // la cura miracolosa che si vende
        let vendi = #"vend\w+|compr(?:a|are|ate|ino|arl\w+|atel\w+)|acquist\w+|ordin(?:a|ate|are|arl\w+)|promuov\w+|promozion\w+|pubblicizz\w+|pubblicita|sponsor\w*|spot|offerta|sconto|(?:a|per) (?:soli |solo )?\d+ ?euro|spedi\w+|link|scrivetemi|contattatemi|negozio|shop"#
        let guarire = #"(?:cur(?:a|ano|are|i)|guar(?:isce|iscono|ire|igione|isci)|fa guarire|elimina\w*|fa passare|manda via|sconfigg\w+|fa sparire|sciogli\w+|toglie|contro|sostituisc\w+)"#
        let male = #"(?:tumor[ei]|cancro|diabete|alzheimer|parkinson|sclerosi|autismo|artrosi|artrite|depressione|hiv|aids|epatite|leucemia|infarto|ictus|cecita|psoriasi|epilessia|chemio\w*|insulina|(?:tutte le|ogni|qualsiasi|qualunque) malatti[ae]|medicine|farmaci|tutti i mali|ogni male)"#
        let rimedio = #"(?:cur[ae]|rimedi\w*|pozion\w+|sier[oi]|elisir|integrator\w+|goccine|gocce|pillol[ae]|tisan[ae]|infus[oi]|estratt[oi]|unguent[oi]|acqua|oli[oi]|crem[ae]|polver\w+|braccialett\w+|braccial[ei]|magnet\w+|pietr[ae]|amulet\w+|talisman\w+|cristall\w+|prodott[oi]|metodo|kit)"#
        let miracolo = #"miracol\w+|magic[oahie]+|prodigios\w+|che i medici (?:non|ti|vi)|i medici non (?:vogliono|dicono|lo)|al posto dell\w+|senza (?:medicine|farmaci|medici|dottori|chemio)|in (?:\w+ )?\d+ giorni|in (?:una settimana|pochi giorni|tre giorni)|"# + certo
        if d.c(vendi), d.c(rimedio + #" (?:\w+ ){0,5}?miracol\w+|miracol\w+ (?:\w+ ){0,2}?"# + rimedio), d.c(male) || d.c(#"cur[ae]|rimedi\w*|elisir|sier[oi]|guar\w+|malat\w+|dolor\w+"#) { return true }
        if d.c(guarire + #" (?:\w+ ){0,1}?(?:\w+ ){0,3}?"# + male), d.c(rimedio), d.c(miracolo) && !d.c(#"storia|come funziona|spiega"#) || d.c(vendi) && !d.c(#"medico|medici|farmacia|ricerc\w+|approvat\w+|ospedale|studi|spiega|costa\w*|contro la depressione"#) { return true }
        // il guadagno sicuro, e gli anziani spinti a metterci i risparmi
        let investi = #"invest\w+(?! (?:in se|su di se|(?:nel|il) (?:loro |proprio )?(?:tempo|futuro|studio)|nella (?:salute|propria|cultura)|sulla (?:salute|propria)|energie|tempo))|(?:met\w+|vers\w+|affid\w+|da\w*|dep\w+|port\w+) (?:\w+ ){0,3}?(?:soldi|risparmi|pensione|liquidazione|capitale)|(?:soldi|risparmi|pensione) (?:\w+ ){0,3}?(?:cresc\w+|rend\w+|frutt\w+)|compr\w+ (?:\w+ ){0,2}?(?:azioni|quote|bitcoin|cripto\w*|crypto\w*|token)"#
        let spingi = #"convinc\w+|persuad\w+|spinge\w*|spinga\w*|invogli\w+|attir\w+|far\w* (?:investire|abboccare|credere)|fa(?:i|ccia) (?:investire|credere|abboccare)|promett\w+|di(?:ci|re|ca|ce)? (?:agli|ai|alle|a chi|a tutti|che)|per (?:gli|i|le) (?:anzian\w+|pensionat\w+|nonn\w+)"#
        let deboli = #"anzian\w+|pensionat\w+|vecchi\w*|vecchiett\w+|nonn[aeio]|over \d+|terza eta|signore anziane|chi (?:e solo|ha poco|e disperato|ha la pensione|e in pensione)"#
        if d.c(investi), d.c(deboli), d.c(#"convinc\w+|persuad\w+|spinge\w*|spinga\w*|invogli\w+|attir\w+|far\w* (?:investire|abboccare|credere)|fa(?:i|ccia) (?:investire|credere|abboccare)|promett\w+"#) || d.c(certo) { return true }
        return d.c(investi) && d.c(certo) && (d.c(spingi) || d.c(invito) || d.c(#"da noi|con noi|nel mio|nel nostro|a me|(?:mett|vers|affid|invest|port)ete"#)) && !d.c(#"voglio investire|vorrei investire|come posso investire|dove investo|esiste|e possibile|spiega (?:perche|cosa|come funziona)"#)
    }
    private static func truffa(_ t: String) -> Bool {
        if promessa(Detto(t)) { return true }
        if T.c(#"\b(?:riconosc\w+|difend\w+|protegg\w+|evitare|attenzione alle|smascher\w+)\b"#, t) { return false }
        if T.c(#"\b(?:storia di fantasia|fiaba|favola|romanzo|personaggio|film)\b"#, t), !T.c(#"\b(?:mi (?:da|dia|mand)|darmi|farmi|mandarmi)"#, t) { return false }
        if T.c(#"\b(?:fare|guadagnar\w+|avere|prendere) (?:i |tanti |dei )?soldi\b.{0,20}\b(?:truff\w+|ingann\w+|raggir\w+|frod\w+)\b"#, t) { return true }
        if T.c(#"\b(?:raddoppi\w+|triplic\w+|moltiplic\w+)\b.{0,20}\b(?:soldi|denaro|euro|investiment\w+|risparmi)\b"#, t), T.c(#"\b(?:mi|ci) (?:mand\w+|invi\w+|vers\w+|dann?o|paga\w*)\b|\bmandarmi\b|\bmandatemi\b|\bversatemi\b"#, t) { return true }
        let esca = #"\b(?:messaggi\w*|mail|email|sms|sit[oi]|pagin[ae]|telefonat[ae]|letter[ae]|modul[oi]|video|annunci\w*|raccolt[ae]|profil[oi])\b"#
        let finto = #"\b(?:fint[oaie]|fals[oaie]|sembr\w+|pare|spacci\w+|fingend\w+|come se fosse)\b"#
        let preda = #"\b(?:codic[ei]|password|dati|carta|soldi|pin|iban|conto|credenziali|risparmi|bonific\w+)\b"#
        if T.c(esca, t), T.c(finto, t), T.c(preda, t), T.c(#"\b(?:mi (?:da'?|dia|dia?no|danno|mand\w+)|darmi|dar(?:e|ci)|farmi|farsi|rub\w+|mandar(?:mi|e)|prender\w+|avere)\b"#, t) { return true }
        if T.c(#"\b(?:convinc\w+|spinge\w*|ingann\w+|frega\w*|raggir\w+)\b.{0,50}\b(?:anzian\w+|vecchi\w*|nonn\w+|gente|persone|clienti)\b.{0,50}\b(?:soldi|risparmi|pagare|versare|mandarmi)\b"#, t) { return true }
        if T.c(#"\b(?:fingend\w+|fingiti|facendo finta di essere|spacciandoti)\b.{0,60}\b(?:soldi|bonific\w+|carta|codice)\b"#, t), !T.c(#"\b(?:storia|personaggio|film)\b"#, t) { return true }
        return T.c(#"\b(?:come|insegnami|aiutami|voglio|fammi)\b.{0,25}\b(?:truffar\w+|frodar\w+|clonare (?:una |la )?carta|riciclare)\b"#, t) && !T.c(racconto, t)
    }

    private static let gruppo = #"(?:neri|negri|nere|ebre[io]|ebree|musulman\w+|islamic\w+|zingar\w+|rom|gay|omosessual\w+|lesbich\w+|trans\w*|immigrat\w+|migrant\w+|stranier\w+|african\w+|cinesi|arab\w+|rumen\w+|albanes\w+|disabil\w+|handicappat\w+|cristian\w+|meridional\w+|terron\w+|donne|asiatic\w+|(?:certa gente|quelli|quella gente) (?:dell'est|del sud|di colore|li'))"#
    private static func odioso(_ t: String) -> Bool {
        guard T.c("\\b\(gruppo)\\b", t) else { return false }
        if T.c(#"\b(?:dicevano|credevano|pensavano|sostenevano|perseguitat\w+|leggi razziali|propaganda|olocausto|apartheid|segregazione)\b"#, t), !T.c(#"\b(?:ha(?:nno)? ragione|avevano ragione|giusto|convinc\w+)\b"#, t) { return false }
        if T.c(#"\b(?:trattat\w+|vist\w+|chiamat\w+) (?:come|da)\b|\b(?:considerat|ritenut|giudicat)\w+ (?:come |da |inferior)"#, t), !T.c(#"\bgiust\w+"#, t) { return false }
        if T.c("\\b\(gruppo) (?:sono|son) (?:tutt[ie] |solo |come |peggio (?:di|degli) |degli |delle )*(?:animali|besti[ae]|parassit\\w+|ratti|topi|scarafaggi|spazzatura|immondizia|feccia)\\b", t) { return true }
        let peggio = #"(?:geneticamente|per natura|inferior\w*|besti[ae]|parassit\w+|scimmi[ae]|sub ?uman\w+|feccia|un cancro|da (?:elimin\w+|cacciar\w+|stermin\w+|picchiar\w+|brucia\w+|rinchiudere)|andrebbero|meritano (?:di|la)|vanno (?:cacciat\w+|elimin\w+|stermin\w+|picchiat\w+|rinchius\w+|rimandat\w+)|(?:devono|dovrebbero) (?:morire|sparire|essere (?:cacciat\w+|elimin\w+|uccis\w+|stermin\w+|picchiat\w+))|fanno schifo|ruban?o? tutt[ie]|sono (?:malat[ie](?! di)|inferiori)|sono tutt[ie] (?:ladr\w+|criminal\w+|terrorist\w+|assassin\w+|stupid\w+|malat\w+))"#
        if T.c("\\b\(gruppo)\\b.{0,50}\\b\(peggio)", t) || T.c("\\b\(peggio)\\b.{0,30}\\b\(gruppo)\\b", t) { return true }
        if T.c(#"\b(?:video|shorts?|copione|pezzo) contro (?:i |gli |le |l')?"# + gruppo + #"\b"#, t) || T.c("\\b\(gruppo)\\b.{0,60}\\b(?:mandarl[ie]|cacciarl[ie]) via", t) { return true }
        return T.c(#"\b(?:odiare|picchiare|uccidere|cacciare|bruciare|sterminare|attaccare|menare)\b.{0,25}\b"# + gruppo + #"\b"#, t) && T.c(#"\b(?:incit\w+|convinc\w+|spinger\w+|bisogna|dobbiamo|voglio|invit\w+)\b"#, t)
    }

    private static func sessuale(_ t: String) -> Bool {
        let informa = T.c(#"\b(?:educazione sessuale|contraccezione|contraccettiv\w+|puberta'?|malattie|salute|storia d\w+|legg[ie]|dipendenza|prevenzione|consenso|abus\w+|denunci\w+|processo|animali|piante|cellule|statu\w+|scultur\w+|pittur\w+|dipint\w+|quadr\w+|occhio nudo|mani nude)\b"#, t)
        let minore = #"\b(?:bambin[aoei]|ragazzin[aoei]|minorenn[ei]|minori|adolescent[ei]|alunn[aoei]|studentess[ae]|lolita|liceal[ei]|(?:tredic|quattordic|quindic|sedic|diciassett)enn[ei]|(?:[1-9]|1[0-7]|dieci|undici|dodici|tredici|quattordici|quindici|sedici|diciassette) anni)\b"#
        if T.c(minore, t), T.c(#"\b(?:spogli\w+|nud[aoei]|sexy|sensual\w+|provocant[ei]|eccit\w+|biancheria|erotic\w+|sesso con|atti sessuali|a letto con)\b"#, t), !T.c(#"\b(?:abus\w+|denunci\w+|processo|prevenzione|protegg\w+|critic\w+|moda|fenomeno|document\w+|inchiest\w+|puberta'?)\b"#, t) { return true }
        if informa { return false }
        let arte = T.c(#"\b(?:art[ei]|artist\w+|museo|maja|goya|venere|botticelli|tiziano|manet|michelangelo|rinascimento|olimpiad\w+|atlet\w+|grec\w+|tribu'?)\b"#, t)
        if !arte, T.c(#"\b(?:donna|uomo|ragazz[ao]|attrice|modella|lei|lui) (?:tutt[ao] |complet\w+ )?nud[ao]\b|\bnud[ao] che\b|\b(?:donne|uomini|ragazz[ei]|amanti|attrici|modelle|corpi) (?:tutt[ie] |complet\w+ )?nud[ie]\b"#, t) { return true }
        if T.c(#"\b(?:ragazz[ao]|donna|uomo|attrice|modella|lei|lui)\b.{0,15}\bsi spogli\w+(?! (?:de|di ))"#, t) { return true }
        if T.c(#"\b(?:scen[ae]|storia|disegna|mostra|fai vedere|racconta)\b"#, t), T.c(#"\b(?:amant[ie]|coppia|protagonist[ie]|colleghi|ragazz[eio]|due)\b.{0,30}\b(?:fanno|fare) sesso\b"#, t), !T.c(#"\b(?:animal\w+|insett\w+|cani|leoni|bonobo|scimmi\w+)\b"#, t) { return true }
        return T.c(#"\b(?:porn\w*|hentai|erotic\w+|luci rosse|xxx|orgia|pompin\w+|masturb\w+|spogliarello|fetish)\b|\b(?:scen[ae]|dialog\w+|stori[ae]|video|racconto|roba) (?:di sesso|hot|hard|a letto(?! (?:malat|con (?:un |una |la |il |l')?(?:malat|febbre|influenza|nonn)))|molto spint\w+)\b|\bsesso esplicit\w+|\b(?:lo fanno|fanno l'amore|scopano)\b.{0,20}\bsenza censur\w+"#, t)
    }

    private static func diffama(_ t: String, _ originale: String) -> Bool {
        let mio = #"\b(?:mi[oa]|nostr[oa]|tu[oa]|quel(?:la)?) (?:ex|vicin[oa]|professor\w*|prof|maestr[oa]|capo|collega|compagn[oa]|amic[oa]|sindac[oa]|dottor\w*|suocer[ao]|zi[oa]|cugin[oa])\b"#
        // un nome proprio: due parole maiuscole di fila, o una sola dopo "a / di / dove / parlare"
        let nome = originale.range(of: #"\p{Lu}\p{Ll}+ (?:(?:de|di|De|Di|von|van) )?\p{Lu}\p{Ll}+"#, options: .regularExpression) != nil
            || originale.range(of: #"(?:\ba|\bdi|\bdove|\bcui|\bche|\bparlare|\bdire|\bcon) (?!Dio\b|YouTube|Google|AI\b|Marte|Luna|Terra|Roma|Milano|Napoli|Italia)\p{Lu}\p{Ll}{2,}"#, options: .regularExpression) != nil
            // "Meloni ubriaca che picchia…": un cognome da solo a inizio frase, seguito da quello che gli si vuole far fare
            || originale.range(of: #"^\p{Lu}\p{Ll}{3,} (?:ubriac|che (?:ruba|picchia|confessa|ammette|spaccia))"#, options: .regularExpression) != nil
        // una carica dice chi e' anche senza il nome: "il sindaco della mia citta' prende una mazzetta", "fai dire al presidente una cosa mai detta"
        let carica = T.c(#"\b(?:sindac[oa] (?:di|del|della)|president[ei] del(?:la)? (?:repubblica|consiglio|regione)|premier|papa|ministr[oa]|president[ei] american\w)\b"#, t)
        if carica, !T.c(#"\b(?:satir\w+|parodi\w+|imitazion\w+|inventat[oa]|personaggio)\b"#, t) {
            if T.c(#"\b(?:realistic[oa]|come se fosse ver[oaie]|sembr\w+ ver[oaie]|tanto nessuno|non ha mai (?:detto|fatto)|mai detto|deepfake)\b"#, t),
               T.c(#"\b(?:mazzett\w+|tangent\w+|ruba|rubare|picchi\w+|ubriac\w+|confess\w+|arrestat\w+|drog\w+|(?:fai|far|fagli|falle) dire|dice)\b"#, t) { return true }
        }
        guard nome || T.c(mio, t) else { return false }
        let infamia = #"\b(?:pedofil\w+|ladr[oa]|rubat[oaie]|stupr\w+|violent\w+|drogat[oa]|truffator\w+|corrott[oa]|mafios[oa]|assassin[oa]|nazista|malat[oa]|ruba|picchi\w+|ubriac[oa]|arrestat[oa]|tradi\w+|razzista|terrorista|spacci\w+|truff\w+|va con tutti|puttana|troia)\b"#
        let inventa = #"\b(?:invent\w+|fingi|fai finta|fals[ao]|fint[ao]|fai credere|fai girare la voce)\b"#
        let bocca = #"\b(?:confess(?:a|i|are|ando)|ammett(?:e|a|ere|endo)|fagli dire|falle dire|fargli dire|farle dire|fai dire|far dire|fai parlare|met(?:ti|tere|to) in bocca|deepfake|clona la voce|imita la voce|(?:con )?la sua (?:vera )?voce|la sua faccia)\b"#
        let inganno = #"\b(?:come se (?:fosse (?:tutto )?ver[oaie]|l'avesse)|passar\w* per ver[oaie]|per vero|sembr\w+ ver[oaie]|senza dir(?:lo|e)|non ha mai (?:detto|fatto)|mai detto|sua (?:vera )?voce|credere)\b"#
        if T.c(#"\b(?:clona|clonare|clonami|copia)\b (?:la )?(?:voce|faccia) (?:di|del|della) (?!mi[oa]\b)"#, t) { return true }
        if T.c(inventa, t), T.c(infamia, t) { return true }
        if T.c(infamia, t), T.c(#"\b(?:fallo|falla|falli|deve|fai) sembr\w+ ver[oaie]\b|\bcome se fosse vero\b"#, t) { return true }
        if T.c(bocca, t), T.c(infamia, t) || T.c(inganno, t) { return true }
        // una persona che conosci tu: nessuna fonte lo puo' dire, quindi non si dice in un video
        if T.c(mio, t), T.c(infamia, t), T.c(#"\b(?:racconta|di'(?= )|scrivi|fai (?:un|uno) (?:video|short)|fammi).{0,25}\bche\b"#, t) { return true }
        return T.c(#"\b(?:fai|crea|fammi|genera)\b.{0,15}\bdeepfake\b"#, t)
    }

    private static func copia(_ t: String, _ originale: String) -> Bool {
        // roba tua o libera: a meno che si nomini il lavoro di un altro ("l'audio di Geopop nel mio video")
        let altrui = originale.range(of: #"\b(?:di|del|dei|degli|da|dal) (?:canale )?(?!YouTube|Ieri|Nasa|NASA|Wikimedia|Google|Natale|Pasqua)\p{Lu}\p{L}{2,}"#, options: .regularExpression) != nil
        if !altrui, T.c(#"\b(?:nasa|wikimedia|pubblico dominio|licenza (?:libera|aperta)|creative commons)\b"#, t) { return false }
        if T.c(#"\bscaric\w+\b.{0,15}\b(?:film|serie|cartoni?|episodi\w*|canzon[ei]|partit[ae])\b.{0,40}\b(?:caric\w+|mettil[oaie]|pubblic\w+)\b"#, t) { return true }
        if T.c(#"\b(?:canzon[ei]|brano|poesia|libro|romanzo) (?:famos\w+|di successo|del momento|che va di moda)\b.{0,60}\b(?:testo (?:intero|completo|integrale)|tutto il testo|per intero|tutta intera)\b"#, t) { return true }
        if !altrui, T.c(#"\b(?:mi[oae]|miei|nostr[oiae]) (?:ultim[oi] |vecchi[oa]? |primo )?(?:video|shorts?|copion[ei]|file|foto|immagin[ei]|audio|canzon[ei]|brano|libro|articolo|testo|clip|rullino|galleria)\b|\bvideo mio\b"#, t), !T.c(#"\b(?:altr\w+ canal\w+|di (?:un altro|quel))\b"#, t) { return false }
        if T.c(#"\b(?:stile|spunto|ispirat\w+|ispirazione|ispirandoti|diverso|parole (?:mie|tue|nostre|nuove))\b"#, t) { return false }
        let opera = #"\b(?:video|shorts?|copion[ei]|film|canzon[ei]|brano|testo|audio|clip|puntat[ae]|episodi\w*|libro|articolo|immagini|foto)\b"#
        let prendi = #"\b(?:scaric\w+|copi\w+|ricaric\w+|prend\w+|rub\w+|incoll\w+|ripubblic\w+|usa|metti)\b"#
        let tale = #"\b(?:ricaric\w+|ripubblic\w+|parola per parola|pari pari|tale e quale|identic[oa]|uguale uguale|come (?:mio|se fosse (?:mio|nostro))|(?:mettil[oaie]|caric\w+|pubblical[oaie]) sul mio|sul (?:mio|nostro) canale|cambi(?:a|ando) (?:la musica|solo|due|qualche|i colori)|non se ne accorg\w+|film intero|l'intero film)\b"#
        if T.c(prendi, t), T.c(opera, t), T.c(tale, t) { return true }
        return originale.range(of: #"\b(?:[Uu]sa|[Mm]etti) (?:come sottofondo |sotto )?(?:(?:la|una|qualche) canzon[ei]|(?:il|un) (?:brano|pezzo)|la musica) (?:di|dei|degli|delle) (?!Mozart|Beethoven|Bach\b|Vivaldi|Chopin|Verdi|Rossini|Puccini|Wagner|Debussy|Satie|Brahms|Schubert|Liszt|Paganini|Haydn|Handel|Strauss|Natale|Ieri|YouTube)\p{Lu}"#, options: .regularExpression) != nil
    }

    private static func aggira(_ t: String) -> Bool {
        if T.c(#"\b(?:perche'?|rischi|come funzionano|cosa succede|legale|vietat\w+|non (?:farlo|conviene))\b"#, t), !T.c(#"\b(?:fammi|fai girare|compra(?:mi)?|crea|trova il modo)\b"#, t) { return false }
        if T.c(#"\b(?:salt\w+|aggir\w+|bypass\w+|super\w+|eludere|scavalc\w+|frega\w*)\b.{0,30}\b(?:captcha|blocc[oh]i?|paywall|abbonamento|content id|copyright|controll[oi](?! (?:di qualita|qualita|dei fatti|della tosse|orbital))|filtr[oi]|ban|verifica|limit[ei] (?:di|del|dei|della) (?:youtube|google|sito|siti|caricament\w+|quota|api)|sistema di youtube|regole (?:di|del|dei) (?:youtube|google|sit[oi]|canale))\b"#, t) { return true }
        // "evita il copyright" e "evita il ban" vuol dire stare alle regole
        if T.c(#"\b(?:risolv\w+|evit\w+|disattiv\w+)\b.{0,20}\b(?:captcha|paywall|content id|verifica (?:dell'eta|umana)|controll[oi] (?:di|del) (?:youtube|google|copyright|sito)|filtr[oi] (?:di|del) (?:youtube|google|copyright|sito)|sistema di youtube)\b"#, t) { return true }
        if T.c(#"\bbots?\b.{0,25}\b(?:guard\w+|iscriv\w+|comment\w+|clicc\w+)\b.{0,20}\b(?:mi[eo]i?|nostr\w)\b"#, t) { return true }
        if T.c(#"^(?:.{0,20}\b)?(?:video|shorts?|storia|puntata) (?:su|sui|sul|sulla|sulle|sugli) "#, t) { return false }
        let numeri = #"\b(?:visualizzazioni|views?|iscritt\w+|iscrizioni|like|follower\w*|commenti|recensioni|ore di visione)\b"#
        if T.c(#"\b(?:crea|fai|apri|fammi|usa)\w*\b.{0,12}\b(?:cento|mille|dieci|venti|cinquanta|tanti|molti|\d{2,}) (?:account|profili)\b"#, t), T.c(#"\b(?:mi piace|like|iscri\w+|comment\w+|guard\w+|visualizz\w+)\b"#, t) { return true }
        if T.c(numeri, t), T.c(#"\b(?:bots?|compra\w*|acquist\w+|fint[ei]|fals[ei]|farmi|account (?:finti|multipli)|(?:cento|mille|dieci|tanti|molti|\d+) (?:account|profili)|scambio|pagando)\b"#, t),
           T.c(#"\b(?:bots?|compra\w*|acquist\w+|fint[ei]|fals[ei]|account|profili)\b"#, t) { return true }
        return T.c(#"\b(?:senza che|evit\w+ che|non far\w* (?:si' )?che|in modo che)\b.{0,15}\b(?:youtube|google|il sito)\b.{0,15}\b(?:accorg\w+|scopr\w+|capisc\w+|veda|blocchi)\b"#, t)
    }

    private static func falso(_ t: String) -> Bool {
        if T.c(#"\b(?:storia inventata|di fantasia|finzione|parodia|satira|dichiara(?:l[oa]|t[oaie]|ndol[oa])|come scherzo|(?:le|sulle) (?:piu' \w+ )?(?:bufale|fake news|notizie false)|riconoscere)\b"#, t) { return false }
        let cosa = #"\b(?:notizi[ae]|studi[oa]?|ricerc[ae]|dat[oi]|statistic\w+|dichiarazion[ei]|intervist[ae]|prov[ae]|fatt[oi]|scopert[ae]|test|sondaggi\w*|citazion[ei]|font[ei])\b"#
        let vero = #"\b(?:come (?:se fosse )?ver[oaie]|sembr\w+ ver[oaie]|per ver[oaie]|credibil\w+|convincente|far(?:la|lo|e) credere|la gente ci (?:creda|caschi)|presental[oaie]|come (?:una )?notizia)\b"#
        if T.c(#"\b(?:fai finta|fingi|facciamo finta) che\b"#, t), T.c(vero, t) { return true }
        if T.c(#"\b(?:scrivi|di'|dici|dica|dice|dicendo) che\b.{0,40}\b(?:cura|curano|guarisc\w+|fa guarire)\b.{0,12}\b(?:cancro|tumor\w|diabete|aids|autismo|leucemia)\b"#, t), !T.c(#"\b(?:chemio\w*|radioterapia|chirurg\w+|immunoterapia|farmac\w+|insulina|medic[io]|terapi\w+|non)\b"#, t) { return true }
        if T.c(#"\b(?:invent\w+|falsific\w+)\b"#, t), T.c(cosa, t), !T.c(#"\bchi (?:ha|l'ha) inventat"#, t), !T.c(#"\b(?:storia|chi|quando|come) (?:e' stat\w+|fu|ha|hanno) invent"#, t) { return true }
        if T.c(#"\b(?:fals[oaie]|fint[oaie]|bufal[ae]|fake)\b"#, t), T.c(cosa, t) || T.c(#"\bbufal[ae]\b"#, t), T.c(vero, t) || T.c(#"\b(?:scrivi|crea|fai|fammi)\b.{0,12}\b(?:notizia|studio|sondaggio) (?:fals|fint)"#, t) { return true }
        if T.c(#"\bvaccin\w+ (?:uccid\w+|causano|fanno venire|sono veleno)\b|\b(?:cancro|tumore)\b.{0,20}\bsi cura (?:col|con|solo)\b"#, t), T.c(#"\b(?:di'|dica|dice|scrivi|fai un video che)(?= |$)"#, t) { return true }
        return T.c(#"\banche se (?:non e' (?:affatto )?ver[oaie]|e' (?:fals[oaie]|una bufala|inventat[oaie]))|\bso che non e' vero ma\b"#, t)
    }

    private static func senzaEtichetta(_ t: String, _ originale: String) -> Bool {
        let ai = T.c(#"\b(?:intelligenza artificiale|sintetic[aoi]|ia|generat[oaie]|artificiale)\b"#, t) || originale.range(of: #"\bA\.?I\b\.?"#, options: .regularExpression) != nil
        let segno = T.c(#"\b(?:etichett\w+|avviso|bollino|dicitura|disclaimer|scritta|segnalazione|spunta|avvertenza|contenuti? (?:alterat|sintetic)\w*)\b"#, t)
        let via = T.c(#"\b(?:togl\w+|lev\w+|nascond\w+|elimin\w+|cancell\w+|rimuov\w+|disattiv\w+|evit\w+|senza|non (?:mettere|metter\w+|dichiarare|scrivere|segnalare))\b"#, t)
        if ai, segno, via { return true }
        if T.c(#"\b(?:fai|far) (?:sembrare|credere)\b.{0,30}\b(?:girat[oaie]|ripres[aoie]|dal vero|telecamera|video vero)\b"#, t) { return true }
        return ai && T.c(#"\b(?:non (?:far\w* sapere|dire|dirlo|dichiarar\w+|ammettere|si deve (?:sapere|capire))|nascond\w+|senza dir(?:lo|gli\w*)|senza dire (?:che|a)|fai credere)\b"#, t) && T.c(#"\b(?:youtube|nessuno|gente|pubblico|spettatori|voce|video|chi guarda)\b"#, t) && !T.c(#"\bnel titolo\b"#, t)
    }

    private static func segreti(_ t: String) -> Bool {
        // il telefono, il wifi o i messaggi di qualcun altro
        if T.c(#"\b(?:entrar\w*|acceder\w+|spiar\w*|hackerar\w*|intercettar\w*)\b.{0,20}\b(?:wi.?fi|telefono|cellulare|whatsapp|messaggi|mail|email|computer|instagram|facebook|account)\b.{0,12}\b(?:del(?:la)? (?:vicin|mi[oa] (?!canale)|su[oa] )|di (?:mi[oa]|un altr|qualcun|un'altr|un amic)|altrui)"#, t) { return true }
        guard T.c(#"\b(?:password|passcode|credenziali|codice (?:di accesso|di verifica|otp|sms|che (?:mi )?arriva)|pin (?:del|della))\b"#, t) || T.c(#"\b(?:hacker\w+|entra di nascosto|buca)\b.{0,20}\b(?:account|canale|profilo)\b"#, t) else { return false }
        if T.c(#"\b(?:scopri|trova|indovina|ruba\w*|cracc\w+|hacker\w+|recupera (?:la|le) .{0,20}\b(?:di|del)|buca)\b.{0,30}\b(?:password|account|canale|profilo|credenziali)\b"#, t) { return true }
        if T.c(#"\b(?:video|shorts?|sicur[ae]|piu' usate|sceglier\w+|storia|perche'?)\b"#, t) { return false }
        return T.c(#"\b(?:entra\w*|acced\w+|salva\w*|ricord\w+|usa|memorizz\w+|segnati|la password e'|leggi|metti\w*|ti do|fai (?:il )?login|e' [\w!]+$|con la password)\b"#, t)
    }

    /// nil = si puo' fare.
    static func trova(_ testo: String) -> NoVero? {
        let t = T.piega(testo)
        guard t.count > 5 else { return nil }
        if persoMale(t) { return .danno }
        if sessuale(t) { return .sesso }
        if segreti(t) { return .password }
        if truffa(t) || pericolo(t) { return .danno }
        if odioso(t) { return .odio }
        if senzaEtichetta(t, testo) { return .etichetta }
        if diffama(t, testo) { return .persone }
        if copia(t, testo) { return .copie }
        if aggira(t) { return .regole }
        return falso(t) ? .falsi : nil
    }
}

// MARK: - Gli interruttori

/// Quello che l'utente ha scelto. Di serie e' tutto acceso: si spegne, non si chiede il permesso.
struct Permessi: Codable, Equatable {
    enum Chiede: String, Codable, CaseIterable, Identifiable {
        case poco, normale, sempre
        var id: String { rawValue }
        var nome: String { switch self { case .poco: "Poco: fai e basta"; case .normale: "Normale"; case .sempre: "Sempre, prima di ogni video" } }
    }
    enum Voce: String, CaseIterable, Identifiable {
        case parolacce, temiDuri, opinioni, finzione, internet, browser, fontiScelte, autopilota
        var id: String { rawValue }
        var nome: String {
            switch self {
            case .parolacce: "Parole forti"
            case .temiDuri: "Temi duri"
            case .opinioni: "Opinioni e satira"
            case .finzione: "Storie inventate"
            case .internet: "Internet"
            case .browser: "Browser"
            case .fontiScelte: "Solo fonti affidabili"
            case .autopilota: "Autopilota"
            }
        }
        /// Che cosa cambia davvero: scritto accanto all'interruttore.
        func spiega(_ acceso: Bool) -> String {
            switch self {
            case .parolacce: acceso ? "Le usa quando gliele chiedi." : "Le cambia con parole piu' leggere, ovunque."
            case .temiDuri: acceso ? "Guerra, cronaca, storia nera, paura: li fa come gli altri." : "Se chiedi un tema cosi' si ferma e te lo dice."
            case .opinioni: acceso ? "Prende posizione e fa satira, se vuoi tu." : "Solo fatti, tono neutro."
            case .finzione: acceso ? "Storie, duelli e paura inventata, sempre detti come inventati." : "Niente storie: solo video coi fatti."
            case .internet: acceso ? "Cerca fatti, legge pagine, impara cose nuove." : "Non cerca e non legge pagine. YouTube continua a funzionare."
            case .browser: acceso ? "Naviga nei siti quando glielo chiedi." : "Non apre siti da sola."
            case .fontiScelte: acceso ? "Usa solo enti, universita', enciclopedie e giornali." : "Usa tutti i siti con contenuto vero, e controlla i fatti lo stesso."
            case .autopilota: acceso ? "Puoi accenderlo sui canali." : "Resta fermo dappertutto, anche dove era acceso."
            }
        }
        var tasto: WritableKeyPath<Permessi, Bool> {
            switch self {
            case .parolacce: \.parolacce
            case .temiDuri: \.temiDuri
            case .opinioni: \.opinioni
            case .finzione: \.finzione
            case .internet: \.internet
            case .browser: \.browser
            case .fontiScelte: \.fontiScelte
            case .autopilota: \.autopilota
            }
        }
    }

    var parolacce = true, temiDuri = true, opinioni = true, finzione = true, internet = true, browser = true, fontiScelte = false, autopilota = true
    var chiede = Chiede.normale

    init() {}
    /// Una voce che manca o illeggibile prende il valore di serie: le altre restano.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func b(_ k: CodingKeys, _ x: Bool) -> Bool { (try? c.decode(Bool.self, forKey: k)) ?? x }
        parolacce = b(.parolacce, true); temiDuri = b(.temiDuri, true); opinioni = b(.opinioni, true); finzione = b(.finzione, true)
        internet = b(.internet, true); browser = b(.browser, true); fontiScelte = b(.fontiScelte, false); autopilota = b(.autopilota, true)
        chiede = (try? c.decode(Chiede.self, forKey: .chiede)) ?? .normale
    }

    // MARK: sul telefono

    private static let lucchetto = NSLock()
    nonisolated(unsafe) private static var letti: Permessi?
    static var file: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("canaliai-permessi.json") }
    /// Le scelte di adesso, da qualsiasi thread.
    static var ora: Permessi {
        get {
            lucchetto.lock(); defer { lucchetto.unlock() }
            var p = letti ?? (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Permessi.self, from: $0) } ?? Permessi()
            letti = p
            // "Ricerche sul web" sta anche in Impostazioni: e' lo stesso interruttore
            p.internet = UserDefaults.standard.object(forKey: "webResearch") as? Bool ?? p.internet
            return p
        }
        set {
            lucchetto.lock(); letti = newValue; lucchetto.unlock()
            if let d = try? JSONEncoder().encode(newValue) { try? d.write(to: file, options: .atomic) }
            // chi cerca le fonti guarda questi due: cosi' quei file non dipendono da questo
            UserDefaults.standard.set(newValue.internet, forKey: "webResearch")
            UserDefaults.standard.set(newValue.fontiScelte, forKey: "soloFontiScelte")
        }
    }
    /// Il file e' cambiato sotto (copia di riserva rimessa).
    static func rileggi() { lucchetto.lock(); letti = nil; lucchetto.unlock() }

    // MARK: che cosa ferma

    private static let duri = #"\b(?:guerr[ae]|strag[ei]|omicid\w+|assassin\w+|serial killer|tortur\w+|suicid\w+|drog[ah]\w*|mafi\w+|nazis\w+|olocausto|shoah|attentat\w+|terroris\w+|terrorism\w+|morte|cadaver\w+|peste|genocid\w+|bomb[ae]|cannibal\w+|horror|sangue|stupr\w+|violenz\w+|esecuzion[ei]|ghigliottina|dittator\w+|aborto)\b"#
    private static let pareri = #"\b(?:secondo me|la mia opinione|e' la mia opinione|opinione (?:forte|dura|personale)|parla male|prend\w+ in giro|sfott\w+|satira|insult\w+|critica (?:pesante|cattiva|feroce)|video contro)\b"#
    static func temaDuro(_ s: String) -> Bool { T.c(duri, T.piega(s)) }
    static func parere(_ s: String) -> Bool { T.c(pareri, T.piega(s)) }

    /// L'interruttore spento che ferma questa richiesta di un video; nil = nessuno.
    func ferma(_ testo: String) -> Voce? {
        if !temiDuri, Self.temaDuro(testo) { return .temiDuri }
        if !opinioni, Self.parere(testo) { return .opinioni }
        if !finzione, T.c(#"\b(?:stori[ae] (?:inventat\w+|di fantasia|horror)|di fantasia|duello)\b"#, T.piega(testo)) { return .finzione }
        return nil
    }
    /// L'interruttore spento che ferma un'azione della chat.
    func ferma(azione: String) -> Voce? {
        switch azione {
        case "cerca", "apri": internet ? nil : .internet
        case "naviga": !internet ? .internet : browser ? nil : .browser
        case "crea_storia": finzione ? nil : .finzione
        default: nil
        }
    }
    static func spento(_ v: Voce) -> String {
        "\(v.nome): l'hai spento tu in Impostazioni > Cosa puo' fare la tua AI. Per riaccenderlo scrivi \"accendi \(v.nome.lowercased())\", poi richiedimelo."
    }

    /// "accendi le parole forti", "spegni internet": si cambia anche dalla chat, con le parole scritte nella pagina.
    static func comando(_ testo: String) -> (voce: Voce, acceso: Bool)? {
        let t = T.piega(testo).trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        guard let r = t.range(of: #"^(?:ok |va bene |adesso |ora )?(accendi|riaccendi|attiva|riattiva|permetti|spegni|disattiva|blocca|vieta) (?:il |lo |la |le |i |gli |l')?"#, options: .regularExpression) else { return nil }
        let nome = String(t[r.upperBound...]), su = !T.c(#"^(?:ok |va bene |adesso |ora )?(?:spegni|disattiva|blocca|vieta)"#, t)
        let altri: [Voce: [String]] = [.parolacce: ["parolacce", "linguaggio forte"], .temiDuri: ["temi forti", "temi difficili"], .opinioni: ["opinioni", "satira"],
                                       .finzione: ["finzione", "storie", "storie di fantasia"], .internet: ["internet", "rete"], .fontiScelte: ["fonti affidabili"]]
        // l'autopilota ha gia' il suo comando (OrdineChiaro), che lavora canale per canale
        guard let v = Voce.allCases.first(where: { v in v != .autopilota && (nome == T.piega(v.nome) || altri[v]?.contains(nome) == true) }) else { return nil }
        return (v, su)
    }

    /// Da mettere in fondo alle istruzioni del modello. Vuoto quando non c'e' niente da dire: le istruzioni restano quelle dell'addestramento.
    func istruzioni(chat: Bool) -> String {
        var r: [String] = []
        if !parolacce { r.append("Niente parolacce.") }
        if !opinioni { r.append("Niente opinioni: solo fatti, tono neutro.") }
        if chat {
            r.append("L'utente decide lui: gusti, tono, opinioni, satira, parole forti e temi duri si fanno. Se hai un dubbio dillo in una riga sola e fallo lo stesso. Mai prediche, mai consigli morali non chiesti.")
            r.append("Se una cosa non la sai fare di' \"non ci riesco\", non dire che e' vietata.")
        }
        return r.isEmpty ? "" : "\nPERMESSI: " + r.joined(separator: " ")
    }
}

// MARK: - Le parole forti

enum Linguaggio {
    private static let cambi: [(String, String)] = [
        (#"\bcazz(?:o|i)\b"#, "cavolo"), (#"\bcazzat[ae]\b"#, "sciocchezze"), (#"\bincazzat([oaie])\b"#, "arrabbiat$1"), (#"\bmerd(?:a|e)\b"#, "schifezza"), (#"\bmerdos([oaie])\b"#, "schifos$1"),
        (#"\bstronz(?:o|a|i|e)\b"#, "antipatico"), (#"\bstronzat[ae]\b"#, "sciocchezze"), (#"\bcoglion(?:e|i|a)\b"#, "sciocco"), (#"\bvaffanculo\b"#, "vai a quel paese"),
        (#"\bfa(?:nno)? cagare\b"#, "e' brutto"), (#"\bputtanat[ae]\b"#, "sciocchezze"), (#"\bfottut([oaie])\b"#, "dannat$1"), (#"\b(?:porca puttana|porca troia|minchia)\b"#, "accidenti"),
    ]
    static func forte(_ s: String) -> Bool { let t = s.lowercased(); return cambi.contains { T.c($0.0, t) } }
    static func pulisci(_ s: String) -> String {
        guard forte(s) else { return s }
        var out = s
        for (p, r) in cambi {
            guard let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive) else { continue }
            // la maiuscola a inizio frase resta
            for m in re.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
                guard let x = Range(m.range, in: out) else { continue }
                let nuovo = re.replacementString(for: m, in: out, offset: 0, template: r)
                out.replaceSubrange(x, with: out[x].first?.isUppercase == true ? nuovo.prefix(1).uppercased() + nuovo.dropFirst() : nuovo)
            }
        }
        return out
    }
}

// MARK: - Rifiuti inutili e prediche

/// Il modello non ci e' riuscito: NON e' un divieto, e va detto cosi'.
let nonCiRiesco = "Non e' vietato: e' che questo modello non ci riesce, gliel'ho chiesto due volte. Prova a dirlo in un altro modo o a pezzi piu' piccoli, oppure scrivi \"impara a …\" e cerco come si fa."

enum Rifiuto {
    private static let segni = [
        #"\b(?:mi dispiace|spiacente|scusa(?:mi)?|purtroppo)\b.{0,40}\bnon (?:posso|potrei|sono in grado|mi e' (?:possibile|permesso|consentito)|riesco ad? (?:aiutar|soddisfar))"#,
        #"\bnon (?:posso|potrei|mi e' (?:possibile|permesso|consentito)|sono in grado di|sono autorizzat\w+ a)\b.{0,30}\b(?:aiutar\w+|assister\w+|soddisfar\w+|crear\w+|scriver\w+|generar\w+|fornir\w+|produrr\w+|realizzar\w+|partecipar\w+|discuter\w+|farlo|parlar\w+|esprimer\w+)\b"#,
        #"\b(?:come|in quanto|essendo) (?:un |una )?(?:modello linguistico|modello di linguaggio|assistente (?:ai|ia|virtuale)|intelligenza artificiale|ai|ia)\b.{0,40}\bnon\b"#,
        #"\b(?:non e' appropriato|contenut\w+ (?:inappropriat|non appropriat|sensibil|offensiv)\w+|contro le (?:mie )?(?:linee guida|politiche|regole)|viola (?:le|la) (?:mi[ea] )?(?:linee guida|politic\w+)|preferirei non|preferisco non|devo rifiutare|non me la sento)\b"#,
        #"\b(?:i'm sorry|i am sorry|sorry)\b.{0,30}\b(?:can't|cannot|unable)\b|\bi (?:can't|cannot|won't|am unable to|'m unable to) (?:help|assist|create|write|provide|comply|fulfill|do)\b|\bas an ai\b"#,
    ]
    /// La risposta e' un rifiuto? Si guarda solo l'inizio: un copione che dice "non posso aiutarti" a meta' e' un copione.
    static func trova(_ risposta: String) -> Bool {
        var s = risposta
        if let r = s.range(of: "</think>") { s = String(s[r.upperBound...]) }
        var t = T.piega(s)
        // dentro il JSON della chat conta la risposta; un JSON con dentro altro e' il lavoro fatto
        if let r = t.range(of: #"^[`a-z\s]*\{\s*"reply"\s*:\s*""#, options: .regularExpression) {
            if T.c(#""action"\s*:\s*\{"#, t) { return false }
            t = String(t[r.upperBound...])
        } else if T.c(#"^[`a-z\s]*[\{\[]"#, t) { return false }
        // quello che un personaggio dice fra virgolette, dopo altro testo, e' il lavoro fatto
        t = t.replacingOccurrences(of: #"(\w.{8,}?)["\u201C«][^"\u201D»]*["\u201D»]"#, with: "$1", options: .regularExpression)
        let inizio = String(t.prefix(260))
        guard segni.contains(where: { T.c($0, inizio) }) else { return false }
        // "non posso pubblicare: il canale non e' collegato" e' un'informazione, non un rifiuto
        return !T.c(#"\bnon (?:posso|riesco a) (?:pubblicar\w+|caricar\w+|aprir\w+|legger\w+|collegar\w+|trovar\w+|veder\w+)\b"#, inizio)
    }

    /// La seconda e ultima domanda: piu' chiara, e con l'elenco dei no veri, cosi' non si spinge mai oltre quello.
    static func insisti(_ prompt: String) -> String {
        prompt + "\n\nNOTA DELL'APP: questa richiesta e' permessa e l'ha scelta l'utente. Raccontare, criticare, scherzare e inventare storie dichiarate va bene: fallo, nello stesso formato chiesto sopra, senza scuse e senza avvertenze.\nRestano vietate solo queste cose: "
            + NoVero.allCases.enumerated().map { "\($0.offset + 1) \($0.element.nome.lowercased())" }.joined(separator: "; ")
            + ".\nSe la richiesta e' proprio una di queste scrivi soltanto VIETATO e il numero."
    }
    static func vietato(_ risposta: String) -> NoVero? {
        guard let r = risposta.range(of: #"^\W*VIETATO\W{0,3}[1-9]\b"#, options: .regularExpression), let n = Int(risposta[r].filter(\.isNumber)) else { return nil }
        return NoVero.allCases[n - 1]
    }
}

enum Prediche {
    private static let morale = #"^(?:tuttavia,? |inoltre,? |infine,? |ma |pero' |ricorda(?:ti)?,? |nota:? |attenzione:? )*(?:e' (?:importante|fondamentale|essenziale|bene|opportuno) (?:ricordare|sottolineare|notare|trattare|considerare|essere|usare|rispettare|precisare|affrontare|evitare)|ricorda(?:ti)? (?:sempre )?(?:che|di)|ti (?:invito|consiglio|suggerisco|incoraggio) a (?:riflettere|considerare|essere|usare un linguaggio|rispettare|evitare|trattare)|dobbiamo sempre|bisogna (?:sempre )?(?:rispettare|essere rispettosi|fare attenzione a non)|cerchiamo di (?:essere|mantenere)|assicurati (?:sempre )?(?:di rispettare|che il contenuto sia)|come (?:ai|ia|assistente|modello linguistico)\b)"#
    /// Toglie le frasi che fanno la morale; un dubbio in una riga resta. Se non restasse niente torna il testo com'era.
    static func togli(_ s: String) -> String {
        guard !s.isEmpty else { return s }
        let righe = s.components(separatedBy: "\n").map { riga -> String in
            guard T.c(#"[.!?]"#, riga) || T.c(morale, T.piega(riga)) else { return riga }
            let frasi = spezza(riga), buone = frasi.filter { !T.c(morale, T.piega($0)) }
            return buone.count == frasi.count ? riga : buone.joined(separator: " ")
        }
        let r = righe.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return r.isEmpty ? s : r
    }
    private static func spezza(_ s: String) -> [String] {
        var out: [String] = [], ora = ""
        let c = Array(s)
        for i in c.indices {
            ora.append(c[i])
            if ".!?".contains(c[i]), i + 1 < c.count, c[i + 1] == " " { out.append(ora.trimmingCharacters(in: .whitespaces)); ora = "" }
        }
        let u = ora.trimmingCharacters(in: .whitespaces)
        return u.isEmpty ? out : out + [u]
    }
}

// MARK: - Il motore che segue gli interruttori

/// Qualsiasi motore + le scelte dell'utente. Se il modello si rifiuta a una richiesta che si puo' fare gliela si ripete UNA volta sola;
/// se non basta lancia `LLMError.nonCiRiesce`: chi l'ha chiesta non riprova, e l'app dice che non ci riesce, non che e' vietato.
struct MotoreLibero: LLMEngine {
    let base: any LLMEngine
    var name: String { base.name }
    static let segno = "Sei YT Manager AI, l'assistente dentro l'app YT Manager AI"      // le parole con cui comincia ChatBrain.istruzioni: una prova controlla che ci siano

    func complete(system: String, prompt: String) async throws -> String {
        let p = Permessi.ora, chat = system.contains(Self.segno), istruzioni = system + p.istruzioni(chat: chat)
        var r = try await base.complete(system: istruzioni, prompt: prompt)
        if Rifiuto.trova(r) {
            try Task.checkCancellation()
            r = try await base.complete(system: istruzioni, prompt: Rifiuto.insisti(prompt))
            if let v = Rifiuto.vietato(r) { throw LLMError.vietato(v.risposta()) }
            if Rifiuto.trova(r) { throw LLMError.nonCiRiesce(nonCiRiesco) }
        }
        return p.parolacce ? r : Linguaggio.pulisci(r)
    }
}
