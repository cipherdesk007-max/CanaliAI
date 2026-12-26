import Foundation

/// Il piano del canale: idee proposte, approvate, in lavorazione, fatte. Vive in `Channel.piano`; `Channel.plan` (il vecchio
/// calendario, che l'autopilota sa gia' leggere) ne resta sempre la copia: solo le idee approvate, nell'ordine di uscita.
enum Piano {
    static let prefissoLungo = "Lungo: "       // lo stesso di AppStore.longPrefix
    static func riga(_ i: IdeaPiano) -> String { (i.lungo ? prefissoLungo : "") + i.testo }
    private static func uguali(_ i: IdeaPiano, _ riga: String) -> Bool { Self.riga(i).caseInsensitiveCompare(riga) == .orderedSame }
    static func viva(_ i: IdeaPiano) -> Bool { i.stato == .proposta || i.stato == .approvata }

    // MARK: vecchio calendario <-> piano

    /// Mette d'accordo il piano con `plan` e con i video fatti. `avvio`: l'app si e' appena aperta, niente puo' essere a meta'.
    @discardableResult static func allinea(_ c: inout Channel, progetti: [VideoProject], avvio: Bool = false) -> Bool {
        let prima = c.piano, vecchia = c.plan
        var p = c.piano ?? []
        let righe = c.plan ?? [], guidato = c.decide == .insieme || c.decide == .io
        for r in righe {
            if let i = p.firstIndex(where: { uguali($0, r) && ($0.stato == .approvata || $0.stato == .inCorso) }) {
                if p[i].stato == .inCorso && p[i].video == nil { p[i].stato = .approvata }      // il vecchio giro l'ha rimessa in fila
            } else if !p.contains(where: { uguali($0, r) && ($0.stato == .proposta || $0.stato == .ferma) }) {
                let lungo = r.hasPrefix(prefissoLungo)
                // scritta dallo Stratega: dove decidi tu resta una proposta
                p.append(IdeaPiano(testo: lungo ? String(r.dropFirst(prefissoLungo.count)) : r, lungo: lungo, stato: guidato ? .proposta : .approvata))
            }
        }
        for i in p.indices {
            // fatta per un'altra strada (chiesta in chat): non si rifa'
            if p[i].stato == .approvata, p[i].video == nil, let v = progetti.first(where: { $0.channelId == c.id && $0.createdAt >= p[i].creata && $0.topic.caseInsensitiveCompare(p[i].testo) == .orderedSame }) { p[i].stato = .inCorso; p[i].video = v.id }
            if p[i].stato == .approvata, !righe.contains(where: { uguali(p[i], $0) }) { p[i].stato = .inCorso }   // presa dall'autopilota
            if p[i].stato == .inCorso {
                if p[i].video == nil { p[i].video = progetti.first { $0.channelId == c.id && $0.createdAt >= p[i].creata && $0.topic.caseInsensitiveCompare(p[i].testo) == .orderedSame }?.id }
                if p[i].video == nil && avvio { p[i].stato = .approvata }
            }
            // fatta solo se il video c'e' davvero; se si e' rotto a meta' l'idea si ferma e lo dice, il video resta collegato
            if p[i].stato == .inCorso || p[i].stato == .ferma, let id = p[i].video {
                switch progetti.first(where: { $0.id == id }).map(\.status) {
                case .rendered?, .uploading?, .uploaded?: p[i].stato = .fatta; p[i].nota = nil
                case .failed?: ferma(&p[i], "il video non e' riuscito: da rifare")
                case .draft? where avvio: ferma(&p[i], "l'app si era chiusa a meta': il copione c'e', resta da fare il video")
                case nil: p[i].video = nil; ferma(&p[i], "il video e' stato tolto")
                default: break
                }
            }
        }
        salva(&c, p)
        return c.piano != prima || c.plan != vecchia
    }

    private static func ferma(_ i: inout IdeaPiano, _ nota: String) { guard i.stato != .ferma else { return }; i.stato = .ferma; i.nota = nota }

    /// Scrive il piano e rifa' la copia `plan`. Le idee finite si tengono (le ultime 40) per non riproporle.
    static func salva(_ c: inout Channel, _ p: [IdeaPiano]) {
        let finite = p.filter { $0.stato == .fatta || $0.stato == .scartata }.suffix(40).map(\.id)
        let nuovo = p.filter { ($0.stato != .fatta && $0.stato != .scartata) || finite.contains($0.id) }
        c.piano = nuovo.isEmpty && c.piano == nil ? nil : nuovo
        let righe = inOrdine(nuovo).filter { $0.stato == .approvata }.map(riga)
        c.plan = righe.isEmpty && c.plan == nil ? nil : righe
    }

    /// Prima quelle con una data tua, in ordine di data; le altre come sono nella lista.
    static func inOrdine(_ p: [IdeaPiano]) -> [IdeaPiano] {
        p.enumerated().sorted { a, b in
            switch (a.element.quando, b.element.quando) {
            case let (x?, y?): x == y ? a.offset < b.offset : x < y
            case (_?, nil): true
            case (nil, _?): false
            default: a.offset < b.offset
            }
        }.map(\.element)
    }

    /// La prossima da fare: solo approvate.
    static func prossima(_ c: Channel) -> IdeaPiano? { inOrdine(c.piano ?? []).first { $0.stato == .approvata } }

    /// Il calendario rifatto dallo Stratega: le tue restano, le altre ancora da fare si sostituiscono.
    static func rifai(_ c: inout Channel, con righe: [String]) {
        let tenute = (c.piano ?? []).filter { !viva($0) || $0.tua || $0.serie != nil || $0.quando != nil }
        let guidato = c.decide == .insieme || c.decide == .io
        let nuove = righe.filter { r in !tenute.contains { uguali($0, r) } }.map { r -> IdeaPiano in
            let lungo = r.hasPrefix(prefissoLungo)
            return IdeaPiano(testo: lungo ? String(r.dropFirst(prefissoLungo.count)) : r, lungo: lungo, stato: guidato ? .proposta : .approvata)
        }
        salva(&c, tenute + nuove)
    }

    // MARK: numeri

    /// Numera le proposte per "ok la 1 e la 3". I numeri restano fermi finche' ce n'e' almeno una gia' mostrata.
    static func numera(_ c: inout Channel) {
        var p = c.piano ?? []
        for i in p.indices where !conNumero(p[i]) { p[i].numero = nil }
        var n = p.compactMap(\.numero).max() ?? 0
        for i in p.indices where conNumero(p[i]) && p[i].numero == nil { n += 1; p[i].numero = n }
        salva(&c, p)
    }
    static func conNumero(_ i: IdeaPiano) -> Bool { viva(i) || i.stato == .ferma }
    static func idea(_ c: Channel, _ n: Int) -> IdeaPiano? {
        let v = (c.piano ?? []).filter(conNumero)
        return n == -1 ? v.max { ($0.numero ?? 0) < ($1.numero ?? 0) } : v.first { $0.numero == n }
    }
    static func proposte(_ c: Channel) -> [IdeaPiano] { (c.piano ?? []).filter { $0.stato == .proposta } }

    /// `si`/`no` = numeri; -1 = l'ultima. Restituisce le idee toccate e i numeri che non esistono.
    static func scegli(_ c: inout Channel, si: [Int], no: [Int]) -> (approvate: [IdeaPiano], scartate: [IdeaPiano], ignoti: [Int]) {
        var p = c.piano ?? [], ok: [UUID] = [], via: [UUID] = [], ignoti: [Int] = []
        let massimo = p.filter { $0.stato == .proposta }.compactMap(\.numero).max()
        func trova(_ n: Int) -> Int? { p.firstIndex { conNumero($0) && $0.numero == (n == -1 ? massimo : n) } }
        for n in no { if let i = trova(n) { p[i].stato = .scartata; via.append(p[i].id) } else { ignoti.append(n) } }
        for n in si { if let i = trova(n) { p[i].stato = .approvata; p[i].nota = nil; ok.append(p[i].id) } else { ignoti.append(n) } }
        // approvate nell'ordine in cui le hai dette, dopo quelle gia' approvate
        let scelte = ok.compactMap { id in p.first { $0.id == id } }
        p.removeAll { ok.contains($0.id) }
        let dopo = (p.lastIndex { $0.stato == .approvata } ?? -1) + 1
        p.insert(contentsOf: scelte, at: dopo)
        salva(&c, p)
        return (scelte, via.compactMap { id in p.first { $0.id == id } }, ignoti)
    }

    static func cambia(_ c: inout Channel, _ id: UUID, _ f: (inout IdeaPiano) -> Void) {
        var p = c.piano ?? []
        guard let i = p.firstIndex(where: { $0.id == id }) else { return }
        f(&p[i])
        salva(&c, p)
    }

    /// Sposta un'idea prima di un'altra (nil = in cima).
    static func prima(_ c: inout Channel, _ id: UUID, di altra: UUID?) {
        var p = c.piano ?? []
        guard id != altra, let i = p.firstIndex(where: { $0.id == id }) else { return }
        var x = p.remove(at: i)
        let j = altra.flatMap { a in p.firstIndex { $0.id == a } } ?? (p.firstIndex(where: viva) ?? 0)
        // davanti a una con la data: prende il suo posto, altrimenti la data vincerebbe sull'ordine
        x.quando = nil
        if let q = altra.flatMap({ a in p.first { $0.id == a }?.quando }) ?? (altra == nil ? inOrdine(p).first(where: viva)?.quando : nil) { x.quando = q.addingTimeInterval(-3600 * 24) }
        if let q = x.quando, q < Date() { x.quando = Date().addingTimeInterval(3600) }
        p.insert(x, at: j)
        salva(&c, p)
    }

    // MARK: date

    /// L'ora migliore di un giorno scelto da te: dagli orari studiati, lontana dalle altre uscite. nil = in quel giorno non c'e' piu' posto.
    static func ora(giorno: Date, canale c: Channel, lungo: Bool, tutti: [VideoProject], occupate: [Date] = [], adesso: Date = Date(), calendario cal: Calendar = .current) -> Date? {
        let ore = ScheduleStudy.voluti(c.id).scegli(ScheduleStudy.ranking(tutti.filter { $0.channelId == c.id }, long: lungo, calendar: cal).map(\.hour))
        let prese = tutti.compactMap(\.publishAt) + occupate
        return ore.lazy.compactMap { cal.date(bySettingHour: $0, minute: 0, second: 0, of: giorno) }.first { s in
            s > adesso.addingTimeInterval(2 * 3600) && !prese.contains { abs($0.timeIntervalSince(s)) < 40 * 60 }
        }
    }

    /// Le ore gia' promesse alle idee di tutti i canali: due video dettati insieme non escono alla stessa ora.
    static func occupate(_ canali: [Channel], tranne: UUID? = nil) -> [Date] {
        canali.flatMap { $0.piano ?? [] }.filter { $0.id != tranne && (viva($0) || $0.stato == .inCorso) }.compactMap(\.quando)
    }

    /// Quando uscirebbe ogni idea viva: le tue date ferme, le altre dal prossimo posto libero. Approvate prima delle proposte.
    static func date(_ c: Channel, tutti: [VideoProject], adesso: Date = Date(), calendario cal: Calendar = .current) -> [UUID: Date] {
        var finti = tutti, out: [UUID: Date] = [:]
        func occupa(_ i: IdeaPiano, _ d: Date) {
            var f = VideoProject(channelId: c.id, topic: i.testo); f.kind = i.lungo ? .long : .short; f.publishAt = d
            finti.append(f); out[i.id] = d
        }
        let vive = inOrdine(c.piano ?? []).filter { viva($0) || $0.stato == .inCorso }
        for i in vive { if let q = i.quando, q > adesso { occupa(i, q) } }
        for s in [StatoIdea.inCorso, .approvata, .proposta] {
            for i in vive where i.stato == s && out[i.id] == nil { occupa(i, ScheduleStudy.nextSlot(channel: c, long: i.lungo, all: finti, now: adesso, calendar: cal)) }
        }
        return out
    }

    // MARK: perche' (solo motivi veri)

    /// Parole da titolo che stanno in mezzo YouTube: averle in comune non vuol dire parlare della stessa cosa.
    private static let generiche: Set<String> = Set("""
    funziona funzionano funzionare storia storie quanto quanta quanti quante segreto segreti segreta segrete cose vero vera veri vere mondo giorno giorni anno anni mese mesi \
    ora ore minuti secondi tempo volta volte primo prima primi prime ultimo ultima ultimi grande grandi piccolo piccola piccoli gigante giganti nuovo nuova nuovi nuove \
    migliore migliori peggiore peggiori incredibile incredibili strano strana strani strane curiosita fatto fatti verita mistero misteri misterioso spiegato spiegata spiegati semplice \
    facile veloce veloci famoso famosa famosi sapevi sapere scopri scoprire guarda guardare vedere vedono vive vivono vivere vita morte muore muoiono costa costano succede succedono \
    nasce nascono nascosto nascosta possono puoi potere dovrebbe devono diventa diventare persone persona gente uomo uomini donna donne parte nessuno nessuna davvero sempre nuovamente \
    completo completa guida trucchi consigli errori motivi ragioni video shorts episodio puntata italiano italiana italia parole nome nomi modo modi numero numeri super totale dormono dormire mangiano mangiare \
    esiste esistono significa cambia cambiano cambiato origine origini antico antica antichi antiche moderno moderna pericoloso pericolosi pericolosa bello bella belli belle lungo lunga corto corta
    """.split(whereSeparator: \.isWhitespace).map(String.init))
    /// La parola che hanno in comune, se dice qualcosa (non quelle del nome o della nicchia, ne' quelle generiche: "funziona", "storia").
    static func inComune(_ a: String, _ b: String, canale c: Channel) -> String? {
        let ovvie = ScriptParser.content(c.niche + " " + c.title), y = ScriptParser.content(b)
        return ScriptParser.content(a).first { w in w.count >= 5 && !generiche.contains(w) && !ovvie.contains { ScriptParser.sameWord($0, w) } && y.contains { ScriptParser.sameWord($0, w) } }
    }

    static func motivi(_ testo: String, lungo: Bool, canale c: Channel, miei: [VideoProject], tendenze: [(titolo: String, viste: Int)], fatti: Int? = nil, richieste: Int = 0) -> [String] {
        var out: [String] = []
        let visti = miei.filter { $0.views != nil }
        if visti.count >= 3 {
            let media = visti.reduce(0) { $0 + ($1.views ?? 0) } / visti.count
            if let v = visti.filter({ Double($0.views ?? 0) > Double(media) * 1.2 && inComune(testo, $0.topic + " " + $0.youtubeTitle, canale: c) != nil }).max(by: { ($0.views ?? 0) < ($1.views ?? 0) }),
               let w = inComune(testo, v.topic + " " + v.youtubeTitle, canale: c) {
                out.append("parla di \(w) come \"\(v.youtubeTitle)\", che ha fatto \(v.views ?? 0) visualizzazioni (la media del canale e' \(media))")
            }
        }
        if let t = tendenze.first(where: { inComune(testo, $0.titolo, canale: c) != nil }), let w = inComune(testo, t.titolo, canale: c) {
            out.append("su YouTube questo mese \(w) va: \"\(t.titolo)\" ha \(t.viste) visualizzazioni")
        }
        if richieste > 0 { out.append(richieste == 1 ? "l'ha chiesto una persona nei commenti" : "l'hanno chiesto \(richieste) persone nei commenti") }
        if let b = c.brief, let w = inComune(testo, b, canale: c) { out.append("nelle tue note per il canale hai scritto \(w)") }
        let recenti = miei.sorted { $0.createdAt > $1.createdAt }.prefix(2)
        if lungo, c.contentMix == .both, recenti.count == 2, recenti.allSatisfy({ !$0.isLong }) { out.append("gli ultimi due erano Shorts: tocca a un video lungo") }
        if let fatti, fatti >= Grounding.minFacts { out.append("ho gia' trovato \(fatti) fatti nelle fonti per raccontarla") }
        return out
    }

    /// Appuntamenti fissi da riempire: il prossimo giorno di ogni rubrica, se non ha gia' un'idea.
    static func daRiempire(_ c: Channel, adesso: Date = Date(), calendario cal: Calendar = .current) -> [(rubrica: Rubrica, giorno: Date)] {
        (c.rubriche ?? []).compactMap { r in
            guard let g = r.giorno, let d = cal.nextDate(after: adesso, matching: DateComponents(weekday: g), matchingPolicy: .nextTime) else { return nil }
            let mie = (c.piano ?? []).filter { $0.serie == r.nome }
            if let n = r.puntate, mie.filter({ $0.stato != .scartata }).count >= n { return nil }
            return mie.contains { i in i.quando.map { cal.isDate($0, inSameDayAs: d) } ?? false && i.stato != .scartata } ? nil : (r, d)
        }
    }
}
