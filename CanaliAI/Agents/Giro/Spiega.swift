import Foundation

// Uno Short spiega bene solo se si vede SUCCEDERE qualcosa: la camera che si muove e una parte che si accende non bastano. Quali eventi mostrano qualcosa lo dice il catalogo.
extension Catalogo {
    func spiega(evento e: String) -> Bool { eventi[e]?.tipo == "stato" && e != "accende" }
    /// Questo soggetto sa far vedere almeno una cosa che succede?
    func spiega(costruttore n: String) -> Bool { costruttori[n].map { c in c.spiega ?? c.parti.values.contains { $0.eventi.keys.contains(where: spiega(evento:)) } } ?? false }
    /// La frase dice questo evento, con la sua parola o con una di quelle del catalogo ("riflettono" -> rimbalza)?
    /// `di`: certe parole valgono solo per una parte ("si agitano" scalda le molecole, non un vetro).
    func detto(_ e: String, in frase: String, di q: Parte? = nil) -> Bool { quando(e, in: frase, di: q) != nil }
    /// Verbi che vanno bene per ogni cosa intera: da soli non dicono che si parla di un suo pezzo.
    static func verboDiTutti(_ w: String) -> Bool { ["gira", "muov"].contains(where: w.hasPrefix) }
    /// A che parola lo dice (nil = non lo dice, o lo nega: "non passa" non fa passare niente).
    func quando(_ e: String, in frase: String, di q: Parte? = nil) -> Int? {
        let w = ScriptParser.words(frase), nome = ScriptParser.fold(e), sue = q?.dicono?[e] ?? [], radici = (eventi[e]?.parole ?? []) + sue
        // "l'aereo si stacca da terra" sale, anche se "si stacca" di solito cade: quello che dice la parte vale piu' della parola generale
        let altrui = (q?.dicono ?? [:]).filter { $0.key != e }.values.joined()
        let si = w.indices.filter { i in
            if !sue.contains(where: { w[i].hasPrefix($0) }), altrui.contains(where: { w[i].hasPrefix($0) }) { return false }
            if radici.contains(where: { w[i].hasPrefix($0) }) { return true }
            guard !ScriptParser.content(w[i]).isEmpty, Self.nomina(nome, w[i]) else { return false }
            // "la forma della foglia", "a forma di": un nome, non una cosa che succede
            return i == 0 || !w[i].hasPrefix("form") || !["la", "una", "di", "in", "a", "sua", "stessa", "questa", "le", "delle", "della"].contains(w[i - 1])
        }
        return si.isEmpty ? nil : Self.affermate(frase, si).first { Self.diCalo.contains(e) || !Self.finisce(frase, $0) }
    }
    static let diCalo: Set<String> = ["svuota", "stringe", "cade", "raffredda", "evapora", "chiude"]
    /// "La pressione si esaurisce": in quella proposizione la cosa finisce, farla crescere direbbe il contrario.
    static func finisce(_ frase: String, _ i: Int) -> Bool {
        var w: [String] = [], g: [Int] = [], n = 0
        for t in frase.split(whereSeparator: \.isWhitespace) {
            for x in ScriptParser.words(String(t)) { if ["ma", "mentre", "perche", "quando", "quindi", "pero", "poiche", "e"].contains(x), !t.lowercased().contains("è") { n += 1 }; w.append(x); g.append(n) }
            if let u = t.last, ",;:.!?".contains(u) { n += 1 }
        }
        guard w.indices.contains(i) else { return false }
        return w.indices.contains { k in g[k] == g[i] && w[k].range(of: "^(?:termin(?:a|ano)|finisc(?:e|ono)|esaurisc(?:e|ono)|spegne|spengono|smett(?:e|ono)|cess(?:a|ano)|diminuisc(?:e|ono)|cala|calano)$", options: .regularExpression) != nil && !(k + 1 < w.count && ["in", "nel", "nella", "nei", "nelle", "sul", "sulla", "dentro"].contains(w[k + 1])) }
    }
    /// "la temperatura a cui l'acqua gela": nomi di misure.
    private static let misure: Set<String> = ["temperatura", "pressione", "velocita", "punto", "quota", "profondita", "altezza", "distanza"]
    /// Delle parole a questi posti, quelle che la frase non nega. "Non" vale fino alla virgola, a un "ma", o a "e lo/la/li/le/si" ("non assorbe il verde e lo riflette").
    static func affermate(_ frase: String, _ posti: [Int]) -> [Int] {
        var w: [String] = [], pausa: Set<Int> = []
        for t in frase.split(whereSeparator: \.isWhitespace) { w += ScriptParser.words(String(t)); if let u = t.last, ",;:.!?".contains(u) { pausa.insert(w.count) } }
        let stacca: Set<String> = ["ma", "mentre", "perche", "quando", "quindi", "cosi", "pero", "poiche"]
        func inizio(_ i: Int) -> Int {
            var a = i
            while a > 0, !pausa.contains(a), !stacca.contains(w[a - 1]) { if a + 1 <= i, w[a - 1] == "e", ["lo", "la", "li", "le", "si"].contains(w[a]) { return a }; a -= 1 }
            return a
        }
        return posti.filter { i in
            guard i < w.count else { return true }
            let a = inizio(i)
            // "abbassa la temperatura a cui l'acqua gela": e' una misura, l'acqua qui non sta gelando
            if (a..<i).contains(where: { k in k >= 2 && ["cui", "quale"].contains(w[k]) && ["a", "alla", "al"].contains(w[k - 1]) && Self.misure.contains(w[k - 2]) }) { return false }
            return !(a..<i).contains { k in
                // "impediscono loro di legarsi": non si legano
                if w[k].hasPrefix("impedi") { return w[k..<i].contains("di") || w[k..<i].contains("che") }
                return switch w[k] {
                case "non": !(k + 1 < w.count && ["solo", "soltanto"].contains(w[k + 1]))
                case "mai", "ne": true
                case "senza": i - k <= 4
                case "invece": k + 1 < w.count && ["di", "che"].contains(w[k + 1])
                default: false
                }
            }
        }
    }
}

extension RigaCopione.Immagine {
    /// Questa immagine cambia il colore del soggetto?
    func cambiaColore(_ c: Catalogo, _ sog: Compilatore.Soggetti) -> Bool {
        evento == "trasforma" && argomenti["colore"] != nil || c.spiega(evento: evento) && sog.contains { s in parte.hasPrefix(s.nome + ".") && c.parte(s.sog, String(parte.dropFirst(s.nome.count + 1)))?.diventa != nil }
    }
}

extension ControlloScena {
    /// Quante immagini su cinque devono far succedere qualcosa.
    static let spieganoSuCinque = 2
    /// nil = va bene. Se no, che cosa manca: poche immagini in cui succede qualcosa, o nessuna dove si dice la causa.
    static func nonSpiega(_ s: Scena, _ cat: Catalogo) -> ErroreScena? {
        let m = s.immagini, si = m.filter { cat.spiega(evento: $0.evento) }
        if si.count * 5 < m.count * spieganoSuCinque { return ErroreScena("non_spiega", s.id, "succede qualcosa solo in \(si.count) immagini su \(m.count): le altre muovono la camera o accendono una parte") }
        let causa = s.atti.filter { a in a.frasi.contains { !$0.testo.hasSuffix("?") && (SceltaFatti.diceIlMotivo($0.testo) || ScriptParser.words($0.testo).contains("quando")) } }
        if !causa.isEmpty, !causa.contains(where: { $0.immagini.contains { cat.spiega(evento: $0.evento) } }) { return ErroreScena("non_spiega", causa[0].id, "dove si dice la causa non si vede succedere niente") }
        return nil
    }
}

extension Giro {
    /// Decisione del 26/12: le immagini che non bastano a spiegare non fermano il lavoro. Si va avanti, si dice frase per frase quale immagine e' semplice e perche',
    /// e quel video il pilota automatico non lo pubblica. Vuoto = nell'insieme si vede succedere abbastanza.
    func immaginiSemplici(_ s: Scena, senza: [String]) -> [String: String] {
        guard ControlloScena.nonSpiega(s, catalogo) != nil else { return [:] }
        var out: [String: String] = [:]
        for f in s.frasi where !f.testo.hasSuffix("?") && !f.immagini.contains(where: { catalogo.spiega(evento: $0.evento) }) {
            if f.immagini.isEmpty || senza.contains(f.id) { out[f.id] = "non ho un soggetto 3D adatto: resta l'immagine di prima"; continue }
            let m = f.immagini[0], nome = String(m.parte.prefix { $0 != "." }), parte = String(m.parte.dropFirst(nome.count + 1))
            let x = s.soggetti[nome], intero = x.flatMap { catalogo.costruttori[$0.costruttore]?.dice } ?? nome
            let dice = parte == "insieme" ? intero : x.flatMap { catalogo.parte($0, parte) }.map { Compilatore(catalogo).chiama($0, parte) } ?? intero
            out[f.id] = f.immagini.contains { $0.evento == "accende" } ? "indico \(dice), ma non so far vedere la cosa mentre succede" : "si guarda \(dice) e si muove solo la camera"
        }
        return out
    }
    /// Prima di arrendersi a un'immagine semplice: un'altra cosa nominata dalla frase, o l'unico pezzo dello stesso soggetto, che sa fare l'evento detto dalla frase. Mai un evento che la frase non dice.
    func migliora(_ mie: inout [[RigaCopione.Immagine]], _ frasi: [FraseDetta], _ sog: Compilatore.Soggetti, domanda: Set<String>) {
        let comp = Compilatore(catalogo, controllo: controllo)
        for j in mie.indices where !frasi[j].testo.hasSuffix("?") && !mie[j].contains(where: { catalogo.spiega(evento: $0.evento) }) {
            let t = frasi[j].testo
            func sa(_ s: Scena.Soggetto, _ p: String) -> String? { comp.sicuri(catalogo.parte(s, p), frase: t, di: s).first { catalogo.spiega(evento: $0) && $0 != "trasforma" } }
            var scelta: (o: Opzione, e: String)?
            for o in opzioni(t, sog, domanda: domanda) where scelta == nil { if let s = sog.first(where: { $0.nome == o.nome })?.sog, let e = sa(s, o.parte) { scelta = (o, e) } }
            // "la Luna viene colpita": la frase nomina la Luna e dice l'evento, e un pezzo solo della Luna lo sa fare
            if scelta == nil { for o in opzioni(t, sog, domanda: domanda) where scelta == nil && o.sicura { if let s = sog.first(where: { $0.nome == o.nome })?.sog {
                let w = ScriptParser.words(t), p = catalogo.parti(s).compactMap { p in sa(s, p).map { (p, $0) } }.filter { p, e in
                    // "la Terra gira" e' la Terra intera, non il ferro che le si muove dentro
                    catalogo.quando(e, in: t, di: catalogo.parte(s, p)).map { !Catalogo.verboDiTutti(w[$0]) } ?? true
                }
                if p.count == 1 { var x = o; x.parte = p[0].0; scelta = (x, p[0].1) }
            } } }
            guard let (o, e) = scelta, let s = sog.first(where: { $0.nome == o.nome })?.sog, let q = catalogo.parte(s, o.parte), q.diventa == nil else { continue }
            let nome = comp.chiama(q, o.parte), m = RigaCopione.Immagine(parola: ParolaForte.buona(o.parola) ? o.parola : ParolaForte.scegli(t) ?? o.parola, parte: o.nome + "." + o.parte, evento: e, argomenti: comp.argomenti(q, e, frase: t, di: s) ?? [:],
                prima: String("\(nome), prima".prefix(80)), dopo: String("\(nome): \(Self.nome(evento: e))".prefix(80)), vista: [Compilatore.pianoPer(e)])
            if mie[j].isEmpty { mie[j] = [m] } else { mie[j][0] = m }
        }
    }
    /// Poche immagini in cui succede qualcosa: se la frase prima dice un evento che quella stessa parte sa fare, resta quello (la spiegazione continua). Mai un'altra parte: farebbe vedere una cosa che nessuno ha detto.
    func rinforza(_ mie: inout [[RigaCopione.Immagine]], _ frasi: [FraseDetta], _ sog: Compilatore.Soggetti) {
        func conta() -> (Int, Int) { let t = mie.joined(); return (t.filter { catalogo.spiega(evento: $0.evento) }.count, t.count) }
        for j in mie.indices.dropFirst() {
            let (si, n) = conta()
            if si * 5 >= n * ControlloScena.spieganoSuCinque { return }
            guard let k = mie[j].firstIndex(where: { !catalogo.spiega(evento: $0.evento) }), !mie[j].contains(where: { catalogo.spiega(evento: $0.evento) }), !frasi[j].testo.hasSuffix("?") else { continue }
            let nome = String(mie[j][k].parte.prefix { $0 != "." })
            guard let s = sog.first(where: { $0.nome == nome })?.sog, !ScriptParser.words(frasi[j].testo).contains(where: { ["non", "senza", "mai"].contains($0) }) else { continue }
            let vicine = frasi[j - 1].testo.hasSuffix("?") ? "" : frasi[j - 1].testo
            for p in [String(mie[j][k].parte.dropFirst(nome.count + 1))] {
                guard let q = catalogo.parte(s, p), let e = q.eventi.keys.sorted().first(where: { e in catalogo.spiega(evento: e) && e != "trasforma" && !catalogo.soloPuntato(e, s) && !(q.eventi[e]!.values.contains(where: \.obbligatorio)) && catalogo.detto(e, in: vicine, di: q) && Compilatore(catalogo).argomenti(q, e, frase: vicine, di: s) != nil }), q.diventa == nil else { continue }
                mie[j][k].parte = nome + "." + p; mie[j][k].evento = e; mie[j][k].argomenti = [:]; mie[j][k].vista = [Compilatore.pianoPer(e)]
                mie[j][k].prima = String("\(Compilatore(catalogo).chiama(q, p)), prima".prefix(80)); mie[j][k].dopo = String("\(Compilatore(catalogo).chiama(q, p)): \(Self.nome(evento: e))".prefix(80))
                break
            }
        }
        // ancora poche: dove nella stessa frase succede gia' qualcosa, l'immagine che accende e basta si toglie
        for j in mie.indices where mie[j].count > 1 && mie[j].contains(where: { catalogo.spiega(evento: $0.evento) }) {
            let (si, n) = conta()
            if si * 5 >= n * ControlloScena.spieganoSuCinque { return }
            mie[j].removeAll { !catalogo.spiega(evento: $0.evento) }
        }
    }
    static func nome(evento e: String) -> String { Compilatore.nome(evento: e) }

    // MARK: di chi parla la fonte

    /// La pagina o la frase parla di un'altra cosa ("sulla Terra i crateri..." in un video sulla Luna) e la frase del video non lo dice. nil = va bene.
    /// `accettati`: i titoli delle voci scelte dall'AI proprio per questa domanda ("Sonno" per "Perche' dormiamo?").
    func altroSoggetto(_ testo: String, _ s: [SchedaFatto], domanda: String, tutte: [SchedaFatto] = [], accettati: [String] = []) -> String? {
        let k = Grounding.keywords(domanda), miei = Set(catalogo.adatti(domanda)), detto = ScriptParser.content(testo)
        func tocca(_ a: [String], _ b: [String]) -> Bool { a.contains { x in b.contains { ScriptParser.sameWord(x, $0) || Catalogo.nomina(x, $0) } } }
        func parole(_ n: String) -> [String] { (catalogo.costruttori[n]?.parole ?? []).map(ScriptParser.fold).filter { !Catalogo.vaghe.contains($0) } }
        let sogg = miei.flatMap { [ScriptParser.fold($0)] + parole($0).prefix(1) }    // "luna", non "crateri": di crateri ne ha anche la Terra
        func suo(_ t: [String]) -> Bool { tocca(k, t) || tocca(sogg, t) || t.first.map { a in k.contains { StessaCosa.di($0, a) } } == true }
        // una voce scelta vale anche se il suo titolo non somiglia alla domanda, ma solo quando nessun'altra lo dice gia': con "Luna" e "Marte" scelte insieme, Marte resta un'altra cosa
        let scelte = accettati.contains { suo(ScriptParser.content($0)) } ? [] : Set(accettati.map(ScriptParser.fold))
        for x in s {
            let titolo = ScriptParser.content(x.titolo), frase = ScriptParser.content(x.citazione)
            let suoTitolo = suo(titolo), suaFrase = tocca(k, frase) || k.contains { a in frase.contains { StessaCosa.di(a, $0) } } || scelte.contains(ScriptParser.fold(x.titolo))
            // la voce e' di un altro soggetto che conosciamo (Terra), e la frase della fonte non nomina il nostro (Luna)
            if !suoTitolo, !titolo.isEmpty, !tocca(titolo, detto) {
                let altro = catalogo.pronti.contains { n in !miei.contains(n) && parole(n).contains { w in titolo.contains { Catalogo.nomina(w, $0) } } }
                // "I gekkonidi sono... noti come gechi": la prima frase della voce dice che parla proprio di quello, con un altro nome
                let conAltroNome = !altro && tutte.first { $0.titolo == x.titolo }.map { tocca(k, ScriptParser.content($0.citazione)) } == true
                if (!suaFrase && !conAltroNome) || (altro && !tocca(sogg.isEmpty ? k : sogg, frase)) { return "la fonte parla di \(x.titolo), non di quello che si chiede: dillo nella frase o toglila" }
            }
            // "Sulla Terra i crateri si trovano...": il luogo della fonte non si puo' perdere
            let t = ScriptParser.fold(x.citazione)
            for n in catalogo.pronti where !miei.contains(n) { for w in parole(n) where w.count >= 4 && t.range(of: #"\b(?:su|sul|sulla|nella|nel|della|del) \#(NSRegularExpression.escapedPattern(for: w))\b"#, options: .regularExpression) != nil {
                if !tocca(sogg.isEmpty ? k : sogg, frase), !tocca([w], detto), !tocca([w], titolo) || !suoTitolo, sulLuogo(n) { return "la fonte parla di \(w): dillo nella frase (\"\(w)\")" }
            } }
        }
        return nil
    }
    /// Solo i posti (Terra, Marte, Luna...) cambiano di chi si parla: "nella foglia" no.
    private func sulLuogo(_ n: String) -> Bool { catalogo.costruttori[n]?.unita == "km" || catalogo.costruttori[n]?.scalaVera == true && catalogo.costruttori[n]?.misure["insieme"]?.unita == "km" }
}

/// Pochi nomi diversi per la stessa cosa: la domanda dice "aereo" o "dormiamo", l'enciclopedia "Aeroplano" o "Sonno". Una stella = com'e' finisce non conta.
/// Solo sinonimi veri: "barca" e "sottomarino", "cane" e "lupo" sono cose diverse e qui non ci vanno.
enum StessaCosa {
    static let gruppi: [[String]] = ["aereo aerei aeroplan* aeromobil* velivol*", "sonno dorme dormono dormi dormiamo dormire dormito dormiva addorment*", "auto automobil* autovettur* autoveicol*", "bici biciclett*",
        "cellular* smartphone telefonin*", "frigo frigorifer*", "tv televisor* televisione", "terremot* sism*", "fulmin* folgor* saett*", "ruggine arruggin*", "pianto piange piangono piangiamo piangere",
        "risata risate ride ridono ridiamo ridere", "sudore sudorazion* suda sudano sudiamo sudare", "emicrani* cefale*", "computer calcolator* elaborator*", "volo vola volano volare", "singhiozz* singulto",
        "gatto gatti felis", "cane cani canis"].map { $0.split(separator: " ").map(String.init) }
    static func di(_ a: String, _ b: String) -> Bool {
        func sta(_ w: String, _ g: [String]) -> Bool { g.contains { $0.hasSuffix("*") ? w.hasPrefix($0.dropLast()) : w == $0 } }
        return gruppi.contains { sta(a, $0) && sta(b, $0) }
    }
}

// MARK: - La parola su cui parte l'immagine

enum ParolaForte {
    /// Parole che esistono ma non mostrano niente: ausiliari, avverbi, pezzi di "man mano" e "a meno che".
    static let servizio: Set<String> = Set("sia man mano meno quindi essere avere sono siamo siete era erano stato stata stati state sara saranno sarebbe puo possono potere deve devono dovere fa fanno fare va vanno viene vengono venire ha hanno abbiamo avete aveva avevano piu molto molta molti molte poco poca pochi poche tutto tutta tutti tutte cosi come quando mentre dove perche poiche anche ancora ogni altro altra altri altre stesso stessa stessi stesse questo questa questi queste quello quella quelli quelle proprio solo solamente soltanto sempre spesso quasi circa verso dopo prima durante invece infatti inoltre pero allora ecco cioe ossia oppure entrambi alcuni alcune certo certa modo momento volta volte parte dal dalla nel nella sul sulla del della degli delle tra fra con per non che chi cui loro suo sua suoi sue nostro nostra nostri nostre composta composto fatta fatto fatte fatti dato data grazie preferibilmente probabilmente particolarmente mentre comunque dunque pertanto appena gia".split(separator: " ").map(String.init))
    private static let davantiNome: Set<String> = Set("il lo la i gli le l un uno una dei degli delle del dello della dell dal dallo dalla dai dagli dalle dall al allo alla ai agli alle all nel nello nella nei negli nelle nell sul sullo sulla sui sugli sulle sull di da".split(separator: " ").map(String.init))
    static func buona(_ p: String) -> Bool { let w = ScriptParser.fold(ControlloScena.norma(p)); return w.count >= 3 && !servizio.contains(w) }
    /// Il nome di una parte se la frase lo dice; poi l'azione che si vede; poi un nome (cio' che segue un articolo); poi la parola piena piu' lunga.
    static func scegli(_ frase: String, parti: [String] = [], azioni: [String] = []) -> String? {
        let w = ControlloScena.taglia(frase), f = w.map { ScriptParser.fold(ControlloScena.norma($0)) }, ok = w.indices.filter { buona(w[$0]) }
        func dai(_ i: Int) -> String { w[i].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")) }
        if let i = ok.first(where: { i in parti.contains { Catalogo.nomina(ScriptParser.fold($0), f[i]) } }) { return dai(i) }
        if let i = ok.first(where: { i in azioni.contains { f[i].hasPrefix($0) } }) { return dai(i) }
        if let i = ok.filter({ $0 > 0 && davantiNome.contains(f[$0 - 1]) && !f[$0].hasSuffix("mente") }).max(by: { f[$0].count != f[$1].count ? f[$0].count < f[$1].count : $0 > $1 }) { return dai(i) }
        return ok.max { f[$0].count != f[$1].count ? f[$0].count < f[$1].count : $0 > $1 }.map(dai)
    }
}

// MARK: - Righe a schermo

enum RigheSchermo {
    /// Non chiudono mai una riga: articoli, preposizioni, congiunzioni, "e'". Le stesse stanno in Resources/Scene/lib/scena.js.
    static let legano: Set<String> = Set("il lo la i gli le un uno una di a da in con su per tra fra e ed o od ma che se non è del dello della dei degli delle al allo alla ai agli alle dal dallo dalla dai dagli dalle nel nello nella nei negli nelle sul sullo sulla sui sugli sulle come quando dove perché né si ci più molto quasi ogni".split(separator: " ").map(String.init))
    static let largo = 24, giusto = 18
    private static func ultima(_ p: String) -> String { p.precomposedStringWithCanonicalMapping.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "\"«»()* ")) }
    /// Righe di circa 18 lettere: si va a capo dopo la punteggiatura e mai lasciando in fondo una parolina che lega.
    static func righe(_ testo: String) -> [String] {
        let w = testo.split(whereSeparator: \.isWhitespace).map(String.init), n = w.count
        guard n > 0 else { return [] }
        var costo = [Int](repeating: .max, count: n + 1), da = [Int](repeating: 0, count: n + 1); costo[0] = 0
        for j in 1...n { for i in stride(from: j - 1, through: 0, by: -1) {
            let l = w[i..<j].reduce(-1) { $0 + $1.count + 1 }
            if l > largo, i < j - 1 { break }
            guard costo[i] != .max else { continue }
            var c = (l - giusto) * (l - giusto)
            if j < n, legano.contains(ultima(w[j - 1])) { c += 4000 }
            if j < n, let p = w[j - 1].last, ",;:.!?".contains(p) { c -= 40 }
            if l < 5, n > 1 { c += 300 }
            c += 60 * w[i..<(j - 1)].filter { ",;:.!?".contains($0.last!) }.count + 8
            if costo[i] + c < costo[j] { costo[j] = costo[i] + c; da[j] = i }
        } }
        var out: [String] = [], j = n
        while j > 0 { out.insert(w[da[j]..<j].joined(separator: " "), at: 0); j = da[j] }
        return out
    }
    /// Le righe col segno *...* sulle parole d'aggancio (se sono parole piene) e sui numeri. [] = le spezza la pagina.
    static func fai(_ f: Scena.Frase) -> [String] {
        let r = righe(f.testo)
        guard (1...8).contains(r.count) else { return [] }
        var forti = f.immagini.map(\.parola).filter(ParolaForte.buona).map(ControlloScena.norma), segnate = 0
        let out = r.map { riga -> String in riga.split(separator: " ").map { p -> String in
            // "l'umidita'," -> l'*umidita'*,
            let s = String(p), pezzi = ControlloScena.taglia(s), numero = s.contains(where: \.isNumber)
            guard let u = pezzi.last, numero || (segnate < 3 && forti.contains(ControlloScena.norma(u))) else { return s }
            forti.removeAll { $0 == ControlloScena.norma(u) }; segnate += 1
            let testa = numero ? "" : String(s.dropLast(u.count)), corpo = numero ? s : u
            guard let a = corpo.firstIndex(where: { $0.isLetter || $0.isNumber }), let b = corpo.lastIndex(where: { $0.isLetter || $0.isNumber || $0 == "%" }) else { return s }
            return testa + corpo[..<a] + "*" + corpo[a...b] + "*" + corpo[corpo.index(after: b)...]
        }.joined(separator: " ") }
        return out.allSatisfy { $0.count <= 40 } && ControlloScena.norma(out.joined()) == ControlloScena.norma(f.testo) ? out : []
    }
}

// MARK: - Ambienti e varieta'

extension Compilatore {
    /// Un soggetto naturale comincia e finisce nel suo posto (cielo, suolo lunare, neve): in mezzo resta lo studio, dove si capisce meglio.
    func luoghi(_ s: inout Scena, anche k: Set<String> = []) {
        let tutte = s.immagini
        guard let prima = tutte.first?.id, let ultima = tutte.last?.id else { return }
        for a in s.atti.indices { for f in s.atti[a].frasi.indices { for i in s.atti[a].frasi[f].immagini.indices {
            var m = s.atti[a].frasi[f].immagini[i]
            guard m.id == prima || m.id == ultima || k.contains(m.id), let x = s.soggetti[String(m.parte.prefix { $0 != "." })], catalogo.ambienti(x).contains("luogo"), !["sezione", "esploso"].contains(m.vista.piano), m.taglio != "no" || m.id != prima else { continue }
            if m.vista.ambiente == "luogo" { continue }
            m.vista.ambiente = "luogo"; if m.taglio == "no" { m.taglio = "parola" }
            s.atti[a].frasi[f].immagini[i] = m
        } } }
    }
    /// Somiglia a un video gia' fatto: si rifanno le viste (posti, lati, luce), mai i fatti ne' gli eventi. Torna la scena piu' diversa che passa ancora i controlli.
    func diversa(_ s: Scena, da ultimi: [Scena]) -> (scena: Scena, resta: String?) {
        guard var perche = Varieta.troppoSimile(s, a: ultimi, catalogo) else { return (s, nil) }
        var meglio = s
        let ids = s.immagini.map(\.id), camera = s.immagini.filter { !catalogo.spiega(evento: $0.evento) }.map(\.id)
        var usate: Set<String> = []
        for m in s.immagini { if let x = s.soggetti[String(m.parte.prefix { $0 != "." })] { usate.formUnion(catalogo.costruttori[x.costruttore]?.ambienti["vuoto"] ?? []) } }
        let luci = usate.filter { $0 != s.aspetto.luce && catalogo.luci[$0]?.stato == "pronto" }.sorted()
        let recenti = ultimi.prefix(3).map(\.aspetto.luce)
        for prova in 0..<4 {
            var x = s
            if prova > 0 || !camera.isEmpty { luoghi(&x, anche: Set(prova < 2 ? camera : ids.enumerated().filter { $0.offset % 2 == prova % 2 }.map(\.element))) }
            if prova > 0, let l = luci.first(where: { !recenti.contains($0) }) ?? luci.first { x.aspetto.luce = l }
            for a in x.atti.indices { for f in x.atti[a].frasi.indices { for i in x.atti[a].frasi[f].immagini.indices where !catalogo.spiega(evento: x.atti[a].frasi[f].immagini[i].evento) && x.atti[a].frasi[f].immagini[i].taglio != "no" {
                let giro = ["tre_quarti", "alto", "davanti", "basso"], ora = giro.firstIndex(of: x.atti[a].frasi[f].immagini[i].vista.lato ?? "") ?? 0
                x.atti[a].frasi[f].immagini[i].vista.lato = giro[(ora + prova + 1) % giro.count]
            } } }
            guard !controllo.controlla(x).contains(where: \.blocca) else { continue }
            meglio = x
            guard let p = Varieta.troppoSimile(x, a: ultimi, catalogo) else { return (x, nil) }
            perche = p
        }
        return (meglio, perche)
    }
}
