import Foundation

/// Le regole dalla chat. Non serve il modello, quindi si risponde subito, anche mentre l'app fa un video.
@MainActor
extension ChatStore {
    /// Quello che ho appena detto sulle regole in una conversazione: "annulla" o "sempre" rispondono solo a quello.
    struct RegoleAperte {
        enum Cosa { case fatta, durata(String, ComandoRegole.Dove?), tutte }
        var messaggio: UUID
        var cosa: Cosa
    }
    static var regoleAperte: [UUID: RegoleAperte] = [:]

    /// L'ultima cosa detta e' una domanda delle istruzioni (o la richiesta per Studio): la risposta va li', e di la' finisce comunque nel libro delle regole.
    private func rispondeAlCanale(_ c: Channel, _ testo: String) -> Bool {
        guard let m = ultimoDetto(c.id) else { return false }
        return c.istruzioni.map { $0.passo != .fatte && $0.messaggio == m } == true || StudioAperto.messaggio(c.id) == m || StudioAperto.regola[c.id]?.messaggio == m
            || StudioAperto.messaggio(c.id) != nil && StudioAperto.sembra(ScriptParser.fold(testo))
    }

    /// true = era sulle regole e ho gia' risposto. La chiama `invia`, prima della coda.
    func regole(_ testo: String, in c: UUID, store: AppStore) -> Bool {
        let s = RulesStore.shared
        s.unisciColMac()
        let com = s.libro
        func di(_ t: String, _ dopo: RegoleAperte.Cosa? = nil) -> Bool {
            // se non e' cambiato niente, "annulla" non deve disfare una cosa di prima
            var apri = dopo
            if case .fatta? = dopo, s.libro == com { apri = nil }
            scrivi(testo, in: c)
            ContestoChat.$conversazione.withValue(c) { post(t) }
            Self.regoleAperte[c] = apri.flatMap { k in ultimoDetto(c).map { RegoleAperte(messaggio: $0, cosa: k) } }
            switch apri {
            case .fatta?: tasti(.init(.regole, [.init("Annulla", "annulla")]), su: ultimoDetto(c))
            case .durata?: tasti(.init(.regole, [.init("Sempre", "sempre"), .init("Solo adesso", "solo adesso")]), su: ultimoDetto(c))
            case .tutte?: tasti(.siNo(.regole, "Sì, spegnile"), su: ultimoDetto(c))
            case nil: break
            }
            return true
        }
        let canale = store.channel(c), aperta = Self.regoleAperte[c].flatMap { $0.messaggio == ultimoDetto(c) ? $0 : nil }
        if let aperta {
            switch aperta.cosa {
            case .fatta where ComandoRegole.ripensa(testo):
                let cosa = s.cambia { $0.annulla() }
                return di(cosa.map { "Annullato: \($0). Le regole sono come prima." } ?? "Non c'e' niente da annullare.")
            case .durata(let r, let d):
                if let q = ComandoRegole.quanto(testo) {
                    return q.sempre ? di(aggiungi([r], q.dove ?? d, canale), .fatta)
                        : di("Va bene, non la metto fra le regole. Quando chiedi il video aggiungila li', per esempio: \"fammi uno short sui lupi, \(r.prefix(1).lowercased() + r.dropFirst())\".")
                }
            case .tutte:
                if ComandoPiano.leggi(testo) == .si {
                    s.cambia { $0.unPasso("spente tutte") { l in for r in l.righe(nil) + (canale.map { l.righe($0.id.uuidString) } ?? []) { l.accendi(r.id, false) } } }
                    return di("Le ho spente tutte, non cancellate: le riaccendi in Impostazioni > Regole. Se ci ripensi scrivi \"annulla\".", .fatta)
                }
                if ComandoPiano.leggi(testo) == .no || ComandoRegole.ripensa(testo) { return di("Va bene, restano.") }
            default: break
            }
        }
        // il canale nuovo fa domande a cui si risponde a parole libere; il browser prende ordini suoi: li' valgono solo le frasi chiarissime
        guard !eDelCanale(testo, in: c, store: store), var k = ComandoRegole.leggi(testo) else { return false }      // tono, argomento e visibilita' sono impostazioni del canale
        let b = AgentBrowser.shared, occupata = LavoriStore.shared.inAttesa(c) != nil || LavoriStore.shared.guidaAperta(c) != nil || uscitaAperta(c, store: store) != nil || b.acting || b.inCompito
            || canale.map { rispondeAlCanale($0, testo) } == true
        if occupata, !testo.lowercased().contains("regol") { return false }
        var q = canale
        if let n = Self.nominato(testo, store), n.id != canale?.id { q = n; if case .aggiungi(let l, nil) = k { k = .aggiungi(l.map { Self.senzaCanale($0, n) }, .canale) } }

        // la voce non e' una regola dei video: niente domanda e niente riga che non cambia niente
        let voce = "La voce non la cambio dalla chat: si sceglie in Canali > Voce. Non ho segnato nessuna regola."
        switch k {
        case .aggiungi(let l, _) where l.count == 1 && RegolaLetta.soloVoce(l[0]): return di(voce)
        case .incerta(let r, _) where RegolaLetta.soloVoce(r): return di(voce)
        default: break
        }

        switch k {
        case .elenca: return di(elenco(q))
        case .aggiungi(let l, let d): return di(aggiungi(l, d, q), .fatta)
        case .incerta(let r, let d):
            if let v = SicurezzaRegole.vieta(r) { return di("Questo non lo posso fare: \(v).") }
            return di("\"\(r)\": vale per tutti i video da adesso in poi, o solo per uno? Scrivi \"sempre\" oppure \"solo adesso\".", .durata(r, d))
        case .togliTutte:
            let n = s.libro.righe(nil).filter(\.attiva).count + (q.map { s.libro.righe($0.id.uuidString).filter(\.attiva).count } ?? 0)
            return n == 0 ? di("Non hai regole accese da togliere. Quelle di serie si cambiano in Impostazioni > Regole.") : di("Vuoi che spenga tutte le tue regole (\(n))? Scrivi \"si'\" o \"no\". Una sola: \"togli la regola su…\".", .tutte)
        case .togli(let t, _): return togli(t, q, di)
        case .riaccendi(let t, _): return riaccendi(t, q, di)
        case .cambia(let a, let b):
            let mie = visibili(q).filter(\.attiva), t = ComandoRegole.trova(a, in: mie.map { ($0, $0.testo) })
            guard t.count == 1 else { return di(t.isEmpty ? "Non trovo una tua regola su \"\(a)\". Scrivi \"che regole hai?\" per vederle." : quale(t.map(\.testo))) }
            if let v = SicurezzaRegole.vieta(b) { return di("Non la posso cambiare cosi': \(v).") }
            s.cambia { $0.cambia(t[0].id, in: b) }
            return di("Cambiata. Prima: \"\(t[0].testo)\". Adesso: \"\(b)\". \(Self.chi(b)) Per tornare indietro scrivi \"annulla\".", .fatta)
        }
    }

    private func visibili(_ c: Channel?) -> [Regola] { let l = RulesStore.shared.libro; return (c.map { l.righe($0.id.uuidString) } ?? []) + l.righe(nil) }
    private func quale(_ l: [String]) -> String { "Quale di queste?\n" + l.prefix(6).map { "• \($0)" }.joined(separator: "\n") + "\nScrivimi \"togli la regola:\" e il suo testo." }

    /// Chi la fa rispettare, detto com'e'.
    static func chi(_ t: String) -> String {
        // quello che non so fare, che faccio gia' o che non dice niente di preciso: detto com'e'
        let l = RegolaLetta.leggi(t)
        if !l.nonSo.isEmpty || l.controlli.isEmpty && (l.vaga != nil || l.gia != nil) { return PaginaRegole.chi(t).testo }
        return switch l.chi {
        case .app: "La controllo io su ogni video."
        case .insieme: "In parte la controllo io, il resto lo affido all'AI: nella scheda del video vedi com'e' andata."
        case .ai: "La affido all'AI: di solito la segue, ma non posso garantirlo sempre."
        case .nessuno: ""
        }
    }

    private func aggiungi(_ l: [String], _ d: ComandoRegole.Dove?, _ canale: Channel?) -> String {
        let s = RulesStore.shared, dove = d == .tutti ? nil : canale
        var out: [String] = [], nuove: [String] = []
        for t in l { if let v = SicurezzaRegole.vieta(t) { out.append("\"\(t)\" non la posso mettere: \(v).") } else { nuove.append(t) } }
        // la prima dell'elenco comanda di piu': ognuna va in cima, quindi si parte dall'ultima
        s.cambia { $0.unPasso("aggiunte \(nuove.count) regole") { b in for t in nuove.reversed() { b.aggiungi(t, canale: dove?.id.uuidString, nome: dove?.title) } } }
        if !nuove.isEmpty {
            let q = dove.map { "per \($0.title)" } ?? "per tutti i canali"
            out.insert(nuove.count == 1 ? "Fatto. Da adesso, \(q), vale la regola: \"\(nuove[0])\". \(Self.chi(nuove[0]))"
                : "Fatto. Da adesso, \(q), valgono queste regole:\n" + nuove.map { "• \($0)" }.joined(separator: "\n"), at: 0)
            for t in nuove { if let n = PaginaRegole.oreSue(t, dove.map { [$0] } ?? canale.map { [$0] } ?? []) { out.append(n.testo) } }
            if nuove.count > 1 { for t in nuove where RegolaLetta.leggi(t).nonSo.isEmpty == false || RegolaLetta.leggi(t).vaga != nil { out.append("\"\(t)\": \(PaginaRegole.chi(t).testo)") } }
            // solo i contrasti nati adesso
            let v = RegoleVive.di(dove?.id ?? canale?.id)
            for x in v.contrasti() where nuove.contains(where: { x.testo.contains("\"\($0)\"") }) { out.append("Attenzione: " + x.testo) }
            out.append("Se ci ripensi scrivi \"annulla\". Le trovi tutte in Impostazioni > Regole.")
        }
        return out.joined(separator: "\n")
    }

    private func elenco(_ c: Channel?) -> String {
        let l = RulesStore.shared.libro
        func righe(_ k: String?) -> [String] {
            l.righe(k).map { r in "• \(r.testo)" + (r.attiva ? RegolaLetta.leggi(r.testo).vietata.map { " (non vale: \($0))" } ?? "" : " (spenta)") + (r.delProgrammatore ? " (dal programmatore)" : "") }
        }
        var out: [String] = []
        if let c {
            let r = righe(c.id.uuidString), t = l.testo(c.id.uuidString)
            if !r.isEmpty || !t.isEmpty { out.append("Le tue regole per \(c.title):\n" + (r + (t.isEmpty ? [] : ["• Istruzioni: \(t.prefix(300))\(t.count > 300 ? "…" : "")"])).joined(separator: "\n")) }
        }
        let g = righe(nil), t = l.testo(nil)
        if !g.isEmpty || !t.isEmpty { out.append("Le tue regole per tutti i canali:\n" + (g + (t.isEmpty ? [] : ["• Istruzioni: \(t.prefix(300))\(t.count > 300 ? "…" : "")"])).joined(separator: "\n")) }
        if out.isEmpty { out.append("Non hai ancora scritto regole tue. Per esempio: \"da adesso niente musica\" oppure \"regola: chiudi sempre con una domanda\".") }
        let k = c?.id.uuidString
        out.append("Quelle con cui e' nata l'app (le puoi cambiare):\n" + RegolaDiSerie.tutte.map { s in let r = l.serie(s.id, k); return "• \(r?.testo ?? s.testo)" + (r?.attiva == false ? " (spenta)" : "") }.joined(separator: "\n"))
        out.append("Restano sempre, per sicurezza: fatti con le fonti, voce e immagini dichiarate, niente online senza il tuo si' (o \"Fa tutto lui\" acceso da te).\nPer scriverle o cambiarle: Impostazioni > Regole.")
        let x = RegoleVive.di(c?.id).contrasti()
        if !x.isEmpty { out.append(x.prefix(3).map { "Attenzione: " + $0.testo }.joined(separator: "\n")) }
        return out.joined(separator: "\n\n")
    }

    private func togli(_ t: String, _ c: Channel?, _ di: (String, RegoleAperte.Cosa?) -> Bool) -> Bool {
        let s = RulesStore.shared, k = c?.id.uuidString, mie = visibili(c)
        if t.isEmpty {     // "togli l'ultima regola"
            guard let u = mie.max(by: { $0.cambiata < $1.cambiata }) else { return di("Non hai regole tue da togliere.", nil) }
            s.cambia { $0.togli(u.id) }
            return di("Tolta: \"\(u.testo)\". Se ci ripensi scrivi \"annulla\".", .fatta)
        }
        let trovate = ComandoRegole.trova(t, in: mie.map { ($0, $0.testo) })
        if trovate.count == 1 {
            s.cambia { $0.togli(trovate[0].id) }
            return di("Tolta: \"\(trovate[0].testo)\"\(trovate[0].canale == nil ? "" : " (di questo canale)"). Se ci ripensi scrivi \"annulla\".", .fatta)
        }
        if trovate.count > 1 { return di(quale(trovate.map(\.testo)), nil) }
        let serie = ComandoRegole.trova(t, in: RegolaDiSerie.tutte.map { ($0, s.libro.serie($0.id, k)?.testo ?? $0.testo) })
        if serie.count == 1 {
            if s.libro.serie(serie[0].id, k)?.attiva == false { return di("E' gia' spenta: \"\(serie[0].testo)\". Per riaccenderla: \"riaccendi la regola su…\".", nil) }
            s.cambia { $0.cambiaSerie(serie[0], canale: k, nome: c?.title, attiva: false) }
            return di("Era una regola dell'app: \"\(serie[0].testo)\". L'ho spenta\(c.map { " per \($0.title)" } ?? ""). Se ci ripensi scrivi \"annulla\".", .fatta)
        }
        if serie.count > 1 { return di(quale(serie.map(\.testo)), nil) }
        if let f = ComandoRegole.trova(t, in: RegolaFissa.tutte.map { ($0, $0.testo + " " + $0.perche) }).first { return di("Questa non si puo' togliere: \"\(f.testo)\" \(f.perche)", nil) }
        for i in [k, nil] where ScriptParser.overlap(t, s.libro.testo(i)) { return di("Ne parla il testo libero delle tue istruzioni: cambialo in Impostazioni > Regole.", nil) }
        return di("Non trovo una regola su \"\(t)\". Scrivi \"che regole hai?\" per vederle.", nil)
    }
    private func riaccendi(_ t: String, _ c: Channel?, _ di: (String, RegoleAperte.Cosa?) -> Bool) -> Bool {
        let s = RulesStore.shared, k = c?.id.uuidString
        let spente = visibili(c).filter { !$0.attiva }, r = ComandoRegole.trova(t, in: spente.map { ($0, $0.testo) })
        if r.count == 1 { s.cambia { $0.accendi(r[0].id, true) }; return di("Riaccesa: \"\(r[0].testo)\". \(Self.chi(r[0].testo))", .fatta) }
        let serie = ComandoRegole.trova(t, in: RegolaDiSerie.tutte.filter { s.libro.serie($0.id, k) != nil }.map { ($0, $0.testo) })
        if serie.count == 1 { s.cambia { $0.unPasso("rimessa com'era \"\(serie[0].testo)\"") { l in l.comePrima(serie[0], canale: k); if l.serie(serie[0].id, k) != nil { l.comePrima(serie[0], canale: nil) } } }; return di("Rimessa com'era: \"\(serie[0].testo)\".", .fatta) }
        return di(r.count > 1 ? quale(r.map(\.testo)) : "Non trovo una regola spenta su \"\(t)\". Scrivi \"che regole hai?\" per vederle.", nil)
    }
}
