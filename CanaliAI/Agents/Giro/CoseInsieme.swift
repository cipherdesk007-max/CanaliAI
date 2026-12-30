import Foundation

/// Una frase che nomina due o tre cose vere le mostra nella stessa scena, messe come dice la frase: chi manda di qua, chi riceve di la', l'ostacolo in mezzo, il blocco sopra la slitta.
/// E' un passo di schema che al posto delle lastre ha le figure gia' disegnate (OggettoCreato.foto) o gli oggetti pronti. Se la scena non passa i controlli la frase resta con la figura di prima.
extension Giro {
    /// Che cosa scorre fra le cose della frase, senza essere una cosa.
    static let scorre = #"^(?:ond[ae]|segnal[ei]|calore|luce|suon[oi]|rumor[ei]|radiazion[ei]|ragg[io]+|energia|corrente|elettricita|gas|aria|vapore|wi-?fi|eco)$"#

    /// Due momenti opposti nella stessa frase, con la loro cifra se c'e': ("prima 1 euro", "ora 1,20 euro").
    static func stati(_ g: [String]) -> (String, String)? {
        let f = g.map { ScriptParser.fold(ControlloScena.norma($0)) }
        let P: [(Set<String>, Set<String>)] = [(["prima", "costava", "costavano", "era", "erano", "pesava", "ieri"], ["ora", "oggi", "adesso", "dopo"]), (["caldo", "calda"], ["freddo", "fredda", "frigorifero", "frigo"]), (["giorno"], ["notte"]), (["estate"], ["inverno"])]
        func cifra(_ i: Int, _ fine: Int) -> String? {
            guard let k = (i..<min(fine, i + 5)).first(where: { g[$0].first?.isNumber == true }) else { return nil }
            func pulita(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!")) }
            return pulita(g[k]) + (k + 1 < fine && f[k + 1].count > 2 && !["ora", "oggi"].contains(f[k + 1]) ? " " + pulita(g[k + 1]) : "")
        }
        for (a, b) in P {
            for (x, y) in [(a, b), (b, a)] {
                guard let i = f.firstIndex(where: x.contains), let j = f.indices.first(where: { $0 > i + 1 && y.contains(f[$0]) }) else { continue }
                let c = cifra(i, j), d = cifra(j, f.count)
                // "prima il forno scalda e dopo..." non e' un confronto: per i tempi ci vogliono le due cifre
                if a.contains("prima") { guard let c, let d else { continue }; return (String(c.prefix(24)), String(d.prefix(24))) }
                return (f[i], f[j])
            }
        }
        return nil
    }

    private static let lavora = #"^(?:tagli|ritagli|intagli|scav|spian|lavor|scolp|modell|incid|incis|spacc|spezz|batt|colpi|martell|cuc[ei]|cuci|avvit|svit|smont|mont(?:a|ano|ando|are)$|misur|pul[ie]|raschi|levig|lim(?:a|ano|ando|are)$|seg(?:a|ano|ando|are)$|foran|fora$|buc[aoh]|estra[eg]|racco[lg]|disegn|dipin|osserv|guard|strapp|macin|pest|rifini)\w*$|^lisci(?:are|ano|at[oaie]|ando)$"#
    /// Gli attrezzi si riconoscono perche' lo sono, di qualunque mestiere. Il resto di una frase con "con" (denti, stupore, barca, zucchero) no: quella frase tiene la sua figura.
    private static let arnesi = #"^(?:martell\w+|mazz[ae]|mazzuol\w+|scalpell[oi]|bulin[oi]|punteruol[oi]|scur[ei]|asc[ei]a?|accett[ae]|picconi?|picconcin[oi]|pal[ae]|palett[ae]|badil[ei]|vang[ae]|zapp[ae]|rastrell[oi]|falc[ei]|falcett[oi]|forcon[ei]|cesoi[ae]|machete|seg(?:a|he)|segh?ett[oi]|motosegh?[ae]?|lim[ae]|rasp[ae]|piall[ae]|trapan[oi]|trivell[ae]|cacciavit[ei]|avvitator[ei]|chiav[ei]|tenagli[ae]|pinz[ae]|pinzett[ae]|morsett[oi]|mors[ae]|chiod[oi]|vit[ei]|lev[ae]|piccozz[ae]|cazzuol[ae]|spatol[ae]|livell[ae]|righell[oi]|metro|calibr[oi]|compass[oi]|goniometr[oi]|pennell\w+|rull[oi]|matit[ae]|penn[ae]|gessett[oi]|spazzol\w+|scop[ae]|raschiett[oi]|ag(?:o|hi)|forbic[ei]|taglierin[oi]|rasoi[oi]?|coltell\w+|mannai[ae]|frust[ae]|mestol[oi]|cucchiai[oi]?|cucchiain[oi]|forchett[ae]|mattarell[oi]|grattugi[ae]|pestell[oi]|setacc[io]+|colin[oi]|bistur[io]|siring(?:a|he)|fiocin[ae]|arpion[ei]|uncin[oi]|ruspa|ruspe|escavator[ei])$"#
    /// Attrezzi che non toccano la cosa: la si guarda da lontano. Si disegnano, ma non si posano sopra la Luna.
    private static let lenti = #"^(?:telescopi[o]?|microscopi[o]?|binocol[oi]|cannocchial[ei]|lent[ei]|radar|sonar|telecamer[ae])$"#
    /// Gli attrezzi con cui la frase dice che si lavora: "tagliano la pietra con scalpelli di rame e martelli" -> scalpelli, martelli; "usano una lima per lisciare il legno" -> lima. Vuoto = non ne nomina.
    static func attrezzi(_ frase: String) -> [LettoreSchema.Nome] {
        let L = LettoreSchema(frase), f = L.f
        // "... e martelli", "usano martelli e chiodi": il lettore vede i nomi con un articolo o una preposizione davanti, questi non li hanno
        let nudi = f.indices.dropFirst().filter { i in
            f[i].count > 3 && !L.fatti.contains(i) && !L.nomi.contains { ($0.da...$0.a).contains(i) } && !ScriptParser.stopWords.contains(f[i]) && f[i].range(of: "(?:[aeio]no|[aei]re|mente|[ae]ndo)$", options: .regularExpression) == nil
                && (["e", "ed", "o"].contains(f[i - 1]) || L.grezze[i - 1].hasSuffix(",") || f[i - 1].range(of: "^us(?:a|ano|ando|ava|avano|arono|are)$", options: .regularExpression) != nil)
        }.map { LettoreSchema.Nome(da: $0, a: $0, prep: "", testo: L.grezze[$0].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), testa: f[$0], h: $0) }
        let N = (cose(L) + nudi).sorted { $0.h < $1.h }
        guard !frase.hasSuffix("?"), !f.contains("non"), !f.contains("senza") else { return [] }
        func e(_ i: Int, _ re: String) -> Bool { f.indices.contains(i) && f[i].range(of: re, options: .regularExpression) != nil }
        func buono(_ n: LettoreSchema.Nome) -> Bool { e(n.h, arnesi) || e(n.h, lenti) }
        var primo: Int?
        if let v = f.indices.first(where: { i in e(i, lavora) && !N.contains { $0.h == i } }) { primo = N.firstIndex { $0.h > v && ["con", "col", "coi"].contains($0.prep) && buono($0) } }
        if primo == nil, let u = f.indices.first(where: { e($0, "^us(?:a|ano|ando|ava|avano|arono|are)$") }), f.indices.contains(where: { $0 > u + 1 && f[$0 - 1] == "per" && e($0, lavora) }) { primo = N.firstIndex { $0.h > u && $0.prep.isEmpty } }
        guard let k = primo, buono(N[k]) else { return [] }
        var out = [N[k]]
        // "... e martelli": anche quello, se non comincia un altro fatto ("e gli operai riposano")
        for n in N[(k + 1)...] where out.count < 3 {
            let ultimo = out.last!, mezzo = (ultimo.a + 1 ..< max(ultimo.a + 1, n.da)).map { f[$0] }
            if n.prep == "di" || n.prep.hasPrefix("de") && n.h > ultimo.h && !mezzo.contains("e") { continue }
            let unito = L.grezze[ultimo.a].hasSuffix(",") || (ultimo.a + 1 ... n.h).contains { ["e", "ed", "o", "oppure"].contains(f[$0]) }
            let dopo = n.a + 1, finita = !f.indices.contains(dopo) || L.grezze[n.a].last.map { ",.;:!".contains($0) } == true || ["e", "ed", "o", "per", "di", "da", "in", "su", "nel", "nella", "sulla", "sul"].contains(f[dopo])
            guard unito, finita, n.prep.isEmpty || ["con", "col", "coi"].contains(n.prep), buono(n) else { break }
            out.append(n)
        }
        return out
    }

    /// Quello che si lavora, letto dalla grammatica: "il fabbro batte il ferro con il martello" -> il ferro, non il fabbro. Conta il complemento oggetto; in "la pietra viene tagliata" e "si taglia la pietra", il soggetto. nil = la frase non lo dice.
    static func lavorata(_ L: LettoreSchema, _ ferro: LettoreSchema.Nome) -> LettoreSchema.Nome? {
        let f = L.f, N = cose(L).filter { n in n.h != ferro.h && (n.prep.isEmpty || ["del", "dei", "degli", "della", "delle"].contains(f[n.da]) && n.da > 0 && f[n.da - 1].range(of: lavora, options: .regularExpression) != nil) }
        func e(_ i: Int, _ re: String) -> Bool { f.indices.contains(i) && f[i].range(of: re, options: .regularExpression) != nil }
        let usa = f.indices.last { $0 < ferro.h && e($0, "^us(?:a|ano|ando|ava|avano|arono|are)$") }, V = f.indices.filter { i in e(i, lavora) && !L.nomi.contains { $0.h == i } }
        guard let v = usa.flatMap({ u in V.first { $0 > ferro.h && $0 > u } }) ?? V.last(where: { $0 < ferro.h }) else { return nil }
        let ausiliare = (max(0, v - 2)..<v).contains { e($0, "^(?:e|sono|era|erano|fu|furono|viene|vengono|veniva|venivano|venne|vennero|stat[oaie])$") }
        // fra il verbo e la cosa non ci deve essere una virgola: li' comincia un altro fatto
        func vicino(_ i: Int, _ j: Int) -> Bool { i >= j || !L.grezze[i..<j].contains { ",;:".contains($0.last ?? " ") } }
        if e(v, "[ts][oaie]$") && ausiliare { return N.last { $0.h < v } }
        // l'oggetto sta dopo il verbo; con l'attrezzo in mezzo ("batte con il martello il ferro") gli sta attaccato
        if let n = N.first(where: { $0.h > v && ($0.h < ferro.h || usa != nil || $0.da == ferro.a + 1) && vicino(v, $0.da) }) { return n }
        return v > 0 && f[v - 1] == "si" ? N.last { $0.h < v } : nil
    }

    /// Il passo che mette insieme le cose di una frase. `corpo`: la parola -> chi le da' un corpo (due parole con lo stesso corpo sono la stessa cosa). nil = meno di due cose.
    static func insieme(_ frase: String, manda: LettoreSchema.Nome? = nil, riceve: LettoreSchema.Nome? = nil, corpo: (LettoreSchema.Nome, [String]) -> String?) -> LettoreSchema.Proposta? {
        let L = LettoreSchema(frase), f = L.f, tutti = cose(L)
        var visti = Set<String>(), N: [LettoreSchema.Nome] = []
        for n in tutti where N.count < 3 && n.testo.count <= SchemaVideo.lettere { if let c = corpo(n, tutti.map(\.testo)), visti.insert(c).inserted { N.append(n) } }
        // gli attrezzi si vedono insieme a quello che si lavora, non al posto suo. Uno solo e niente da lavorare: basta la sua figura
        let ferri = attrezzi(frase).filter { n in n.testa.range(of: lenti, options: .regularExpression) == nil && corpo(n, tutti.map(\.testo)) != nil && n.testo.count <= SchemaVideo.lettere }
        if let primo = ferri.first {
            let suoi = Set(ferri.compactMap { corpo($0, []) }), sotto = Self.lavorata(L, primo).flatMap { n in n.testo.count <= SchemaVideo.lettere && corpo(n, tutti.map(\.testo)).map { !suoi.contains($0) } == true ? n : nil }
            let p = SchemaVideo.Passo(id: "p1", azione: .fa, a: sotto?.testo, voci: ferri.map(\.testo), esito: .attrezzi)
            return SchemaVideo.completo(p) ? .init(passo: p, parola: L.grezze[primo.h].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), punti: 9, dove: primo.h) : nil
        }
        let scorreva = f.first { $0.range(of: scorre, options: .regularExpression) != nil }
        // un ostacolo solo: chi manda e chi riceve li hanno detti le altre frasi
        if N.count == 1, scorreva != nil, !f.contains("non"), f.contains(where: { $0.range(of: #"^(?:attravers|penetr|pass[aoi]|passano|riflett|rimbalz|respin|assorb|indebol|ricev|cattur)"#, options: .regularExpression) != nil }) {
            let riflette = f.contains { $0.range(of: #"^(?:riflett|rimbalz|respin)"#, options: .regularExpression) != nil }, prende = f.contains { $0.range(of: "^(?:ricev|cattur)", options: .regularExpression) != nil }
            let m = N[0], c = corpo(m, []), da = manda.flatMap { corpo($0, []) == c ? nil : $0 }, a = riceve.flatMap { corpo($0, []) == c ? nil : $0 }
            func una(_ p: SchemaVideo.Passo) -> LettoreSchema.Proposta { .init(passo: p, parola: L.grezze[m.h].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), punti: 9, dove: m.h) }
            if prende { return da.map { una(.init(id: "p1", azione: .fa, cosa: scorreva, da: $0.testo, a: m.testo, esito: .onde)) } }
            if manda.flatMap({ corpo($0, []) }) == c || riceve.flatMap({ corpo($0, []) }) == c || da == nil { return nil }
            return una(.init(id: "p1", azione: .fa, cosa: scorreva, da: da?.testo, a: riflette ? nil : a?.testo, porta: m.testo, esito: riflette ? .rimbalza : .passa))
        }
        // "prima costava 1 euro e ora 1,20", "al caldo corre, al freddo rallenta": la stessa cosa due volte, nei due momenti
        if let n = N.first, let (x, y) = stati(L.grezze) {
            return .init(passo: .init(id: "p1", azione: .fa, cosa: x, da: n.testo, porta: y, esito: .stati), parola: L.grezze[n.h].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), punti: 9, dove: n.h)
        }
        guard N.count > 1, !frase.hasSuffix("?") else { return nil }
        func dove(_ re: String) -> Int? { f.firstIndex { $0.range(of: re, options: .regularExpression) != nil } }
        func dopo(_ i: Int) -> LettoreSchema.Nome? { N.first { $0.h > i } }
        func prima(_ i: Int) -> LettoreSchema.Nome? { N.last { $0.h < i } }
        func altro(_ x: LettoreSchema.Nome) -> [LettoreSchema.Nome] { N.filter { $0 != x } }
        func origine(_ n: LettoreSchema.Nome) -> Bool { n.prep.range(of: #"^(?:d|da|dal|dallo|dalla|dall|dai|dagli|dalle)$"#, options: .regularExpression) != nil && n.prep != "d" }
        func passo(_ a: SchemaVideo.Azione, cosa: String? = nil, da: LettoreSchema.Nome? = nil, a verso: LettoreSchema.Nome? = nil, porta: LettoreSchema.Nome? = nil, voci: [String]? = nil, esito: SchemaVideo.Esito? = nil) -> LettoreSchema.Proposta? {
            let p = SchemaVideo.Passo(id: "p1", azione: a, cosa: cosa, da: da?.testo, a: verso?.testo, porta: porta?.testo, voci: voci, esito: esito)
            guard SchemaVideo.completo(p) else { return nil }
            return .init(passo: p, parola: L.grezze[N[0].h].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()")), punti: 9, dove: N[0].h)
        }
        let vicine = passo(.mostra, voci: N.map(\.testo)), flusso = scorreva
        // un'azione negata farebbe vedere il contrario: le cose si vedono, l'azione no
        if f.contains("non") || f.contains("senza") { return vicine }
        // "attraversa il muro": entra forte, esce debole
        let traverso = dove(#"^(?:attravers|penetr|oltrepass|trapass)"#)
        if let i = traverso, flusso != nil, let m = dopo(i) ?? N.last {
            let r = altro(m), a = r.first { $0.h > m.h && !origine($0) }
            return passo(.fa, cosa: flusso, da: r.first { $0 != a }, a: a, porta: m, esito: .passa) ?? vicine
        }
        // "il metallo riflette le onde", "le onde rimbalzano sul metallo"
        if let i = dove(#"^(?:riflett|rifless|rimbalz|respin|scherm)"#), flusso != nil {
            let m = (f[i].hasPrefix("rimbalz") ? dopo(i) ?? prima(i) : prima(i) ?? dopo(i)) ?? N[0]
            return passo(.fa, cosa: flusso, da: altro(m).first, porta: m, esito: .rimbalza) ?? vicine
        }
        // "il frigorifero porta fuori il calore dei cibi": esce da lui
        if let i = dove("^fuori$"), flusso != nil, let d = prima(i), let b = altro(d).first { return passo(.fa, cosa: flusso, da: d, a: b, esito: .esce) ?? vicine }
        // "le slitte e le rampe hanno alzato la piramide": la prima sale sulla seconda
        if let i = dove("^(?:alzat[oaie]|alzano|innalz)"), let b = N.first, let c = N.dropFirst().first, c.h < i { return passo(.fa, da: b, a: c, esito: .sopra) ?? vicine }
        // "il calore esce dal pane dentro il frigo"
        if let i = dove(#"^(?:dentro|interno)$"#), let d = dopo(i), let b = altro(d).first { return passo(.fa, cosa: flusso, da: d, a: b, esito: .esce) ?? vicine }
        // il segnale, il calore, la corrente: da chi a chi
        if let flusso {
            let riceve = dove(#"^(?:ricev|cattur|assorb|prend|togli|tolg|raccogl)"#)
            let da = N.first(where: origine) ?? (riceve != nil ? N.last : N.first), a = da.flatMap { d in altro(d).first }
            // "entra aria calda, e il compressore lavora di piu'": due fatti, non un viaggio dall'una all'altro
            if let x = da, let y = a, L.grezze[min(x.h, y.h)..<max(x.h, y.h)].contains(where: { $0.hasSuffix(",") || $0.hasSuffix(";") || $0.hasSuffix(":") }) { return nil }
            return passo(.fa, cosa: flusso, da: da, a: a, esito: .onde) ?? vicine
        }
        // "trascinano i blocchi sulle slitte", "la barca trasporta i blocchi"
        if dove(#"^(?:trascin|caric|trasport|spost|port[aoi]|sollev|tir[aoi]|poggi|appoggi|scivol|rotol|sal[eg]|mett|mess[oiae]$|viaggi)"#) != nil || traverso != nil {
            let i = dove(#"^(?:trascin|caric|trasport|spost|port[aoi]|sollev|tir[aoi]|poggi|appoggi|scivol|rotol|sal[eg]|mett|mess[oiae]$|viaggi|attravers)"#) ?? 0
            if let c = N.first(where: { ["su", "sul", "sullo", "sulla", "sull", "sui", "sugli", "sulle", "sopra", "lungo", "con"].contains($0.prep) }) ?? (traverso != nil ? dopo(i) : prima(i)), let b = altro(c).first(where: { b in b.h > i && !tutti.contains { $0.h > i && $0.h < b.h && $0.prep.isEmpty && $0.testo != c.testo } }) ?? altro(c).first(where: { $0.h < i }) {
                return passo(.fa, da: b, a: c, esito: .sopra) ?? vicine
            }
        }
        if N.count == 2, dove("^(?:piu|meno)$") != nil, f.contains(where: { ["di", "del", "dello", "della", "dell", "dei", "degli", "delle", "rispetto", "che"].contains($0) }) {
            // chi e' di piu' e di che cosa lo dice la stessa lettura degli schemi: se li' non e' un confronto, o e' fra altre cose, qui non lo diventa
            func suo(_ t: String) -> LettoreSchema.Nome? { let w = ScriptParser.content(t).map { ScriptParser.fold($0) }; return N.first { n in w.first.map { Catalogo.nomina(n.testa, $0) } == true || n.testo == t } }
            guard let c = L.confronto(), let a = suo(c.a), let b = suo(c.b), a != b, var p = passo(.confronta, voci: [a.testo, b.testo], esito: c.esito) else { return vicine }
            p.passo.porta = c.misura
            return p
        }
        // un'azione che lo schema sa gia' far vedere, se a farla sono proprio queste cose
        let mie = Set(N.map(\.testo))
        if let q = L.proposte().first(where: { q in ![.fa, .mostra, .collega, .elenca, .passaggi].contains(q.passo.azione) && Set(q.passo.nomi).count > 1 && Set(q.passo.nomi).isSubset(of: mie) }) { return q }
        return vicine
    }

    /// Dopo le figure: le frasi con due o tre cose che hanno un corpo diventano una scena sola. `figure`: quelle disegnate, prima di diventare tonde.
    func insiemi(_ l: Lavoro, _ figure: [(cosa: String, s: SoggettoCreato)]) async -> Lavoro {
        guard let scena = l.scena else { return l }
        let capo = principale(scena), cat = catalogo.con(l.creati)
        let foto = figure + (l.creati ?? [:]).sorted { $0.key < $1.key }.filter { k, c in c.foto != nil && !k.hasSuffix("_dentro") && !figure.contains { $0.s.chiave == k } }.map { ($0.value.nome, $0.value) }
        func disegno(_ n: LettoreSchema.Nome) -> SoggettoCreato? {
            foto.first { q in ScriptParser.content(q.cosa).first.map { Catalogo.nomina(ScriptParser.fold($0), ScriptParser.fold(n.testa)) } == true && q.s.foto != nil }?.s
        }
        /// "Tagliano la pietra": la pietra e' il blocco gia' disegnato. Solo quando la si lavora con un attrezzo.
        func lavorata(_ n: LettoreSchema.Nome, _ frase: String) -> SoggettoCreato? {
            guard let k = Self.attrezzi(frase).first?.h, n.h < k, let c = Self.alPosto(n.testa, [], foto.map(\.cosa)) else { return nil }
            return foto.first { $0.cosa == c && $0.s.foto != nil }?.s
        }
        // il soggetto del video fatto in 3D non ha una figura da mettere accanto alle altre: se la frase lo nomina resta la sua scena
        let vero = capo.flatMap { k in cat.creati?[k]?.foto == nil ? cat.costruttori[k]?.parole : nil } ?? []
        var x = l
        func ruolo(_ re: String) -> LettoreSchema.Nome? {
            for f in scena.frasi { let l = LettoreSchema(f.testo); if let i = l.f.firstIndex(where: { $0.range(of: re, options: .regularExpression) != nil }), l.f.contains(where: { $0.range(of: Self.scorre, options: .regularExpression) != nil }), let n = l.nomi.first(where: { $0.h < i && disegno($0) != nil }) { return n } }
            return nil
        }
        let manda = ruolo("^(?:mand|invi[ao]|trasmett|emett)"), riceve = ruolo("^(?:ricev|cattur)")
        for f in scena.frasi {
            // prima di tutto l'azione che la frase dice, se si puo' far vedere e il modello legge la stessa cosa
            var vista = AzioneVisibile.passo(f.testo) { n in !Self.senzaForma(n.testa) && !AzioneVisibile.sciolta(n) && (disegno(n) != nil || cat.oggetti?.quale(n.testo, fra: L(f.testo).map(\.testo)) != nil) }
            if let v = vista {
                let d = AzioneVisibile.domanda(f.testo, v.passo)
                // un modello che non risponde non ferma il video: resta la scena di prima
                let r = (try? await chiedi("Immagini", AzioneVisibile.sistema, d.testo, .init(tetto: 6, temperatura: 0))) ?? ""
                if Attrezzista.numeri(r).first != d.giusta { await log("Immagini", "\(f.id): \(AzioneVisibile.dice(v.passo)): il modello legge un'altra cosa, resta la scena di prima"); vista = nil }
            }
            let q = vista ?? Self.insieme(f.testo, manda: manda, riceve: riceve) { n, tutti in
                guard !Self.senzaForma(n.testa) else { return nil }
                return (disegno(n) ?? lavorata(n, f.testo))?.chiave ?? cat.oggetti?.quale(n.testo, fra: tutti)
            }
            // le cose una accanto all'altra dicono meno di una cosa che si muove davvero
            // ferme una accanto all'altra non spiegano niente: meglio una cosa sola, grande
            if q?.passo.azione == .mostra { continue }
            guard var q, !L(f.testo).contains(where: { n in disegno(n) == nil && vero.contains { Catalogo.nomina(ScriptParser.fold($0), ScriptParser.fold(n.testa)) } }) else { continue }
            func suo(_ n: LettoreSchema.Nome) -> SoggettoCreato? { disegno(n) ?? lavorata(n, f.testo) }
            // "blocchi" e "blocchi di pietra" sono la stessa figura: un nome solo, una foto sola (piu' foto = piu' peso, e le ultime resterebbero una scritta)
            let letti = vista == nil ? L(f.testo) : AzioneVisibile.accorda(L(f.testo), q.passo), N = letti + Self.attrezzi(f.testo).filter { a in !L(f.testo).contains { $0.h == a.h } } + [manda, riceve].compactMap { $0 }, nome = { (n: LettoreSchema.Nome) -> String in suo(n)?.nome ?? n.testo }
            let presi = N.filter { q.passo.nomi.contains($0.testo) && !(vista != nil && $0.testo == q.passo.cosa) }     // l'aria, il gas: li disegna il motore
            q.passo.chiama(Dictionary(presi.map { ($0.testo, nome($0)) }, uniquingKeysWith: { (a: String, _: String) in a }))
            var O: [OggettoCreato] = []
            for n in presi where !O.contains(where: { $0.nome == nome(n) }) {
                if var p = suo(n)?.foto { p.zone = nil; p.profondita = nil; O.append(.init(nome: nome(n), foto: p)) }
                else if let o = cat.oggetti?.quale(n.testo, fra: L(f.testo).map(\.testo)) { O.append(.init(nome: n.testo, simile: o)) }
            }
            guard let messa = con(catalogo.con(x.creati)).mettiPasso(x, f.id, q) else { await log("Immagini", "\(f.id): \(LettoreSchema.dice(q.passo)): il passo non passa i controlli, resta la figura di prima"); continue }
            var y = messa
            guard y.monta(O, vie: Dictionary(O.map { ($0.nome, "figura della frase") }, uniquingKeysWith: { a, _ in a })) else { await log("Immagini", "\(f.id): \(LettoreSchema.dice(q.passo)): le figure insieme non entrano (\(OggettoCreato.guasti(O).joined(separator: "; "))), resta la figura di prima"); continue }
            // niente scritte al posto delle cose: se una non ha preso corpo resta la figura di prima
            let corpi = Set((y.creati?[SoggettoCreato.chiaveSchema]?.schema?.oggetti ?? []).map(\.nome)), usati = Set((y.creati?[SoggettoCreato.chiaveSchema]?.schema?.passi ?? []).flatMap(\.nomi))
            guard O.allSatisfy({ corpi.contains($0.nome) }), q.passo.esito != .attrezzi || q.passo.nomi.allSatisfy(corpi.contains), O.count >= 2 || q.passo.azione != .mostra, !O.isEmpty || q.passo.esito == .scoppia /* "la miscela esplode": lo disegna tutto il motore */, (x.creati?[SoggettoCreato.chiaveSchema]?.schema?.oggetti ?? []).allSatisfy({ corpi.contains($0.nome) || !usati.contains($0.nome) }) else { await log("Immagini", "\(f.id): \(LettoreSchema.dice(q.passo)): una delle cose resterebbe una scritta, resta la figura di prima"); continue }
            y.immaginiSemplici = con(catalogo.con(y.creati)).immaginiSemplici(y.scena!, senza: y.senzaImmagine ?? [])
            x = y
            await log("Immagini", "\(f.id) tutte insieme: \(LettoreSchema.dice(q.passo))")
        }
        return x
    }
    private func L(_ t: String) -> [LettoreSchema.Nome] { Self.cose(LettoreSchema(t)) }
    /// I nomi della frase, in fila. "Il calore dei cibi": il calore non ha una forma, i cibi si'.
    static func cose(_ L: LettoreSchema) -> [LettoreSchema.Nome] {
        L.nomi.flatMap { n -> [LettoreSchema.Nome] in
            guard senzaForma(n.testa), n.a > n.h + 1, let d = ((n.h + 1)..<n.a).first(where: { ["di", "del", "dello", "della", "dell", "dei", "degli", "delle"].contains(L.f[$0]) }) else { return [n] }
            let w = L.grezze[d + 1].trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»()"))
            return w.isEmpty ? [n] : [n, .init(da: d, a: d + 1, prep: "di", testo: w, testa: L.f[d + 1], h: d + 1)]
        }.sorted { $0.h < $1.h }
    }
}
