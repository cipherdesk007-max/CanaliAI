import Foundation

/// Rifare quello che l'utente manda: si guarda insieme (link o file), se ne ricava la scaletta, la si dice PRIMA di cominciare con quello che
/// non si sa fare, e il video nuovo si confronta con lei. Le regole stanno in Agents/Scaletta e ScalettaProva: qui si mettono in fila.
extension LavoroYT {
    /// Le righe della scheda che parlano dell'esempio: cosa ho visto, cosa no, le scene, i limiti.
    var righeScaletta: [String] {
        guard tipo == .rifai, let s = scaletta else { return [] }
        if visione?.utile == true { return s.righe(8) }
        var r = ["Tipo: \(s.tipo)"] + s.limiti.map { "Non so fare \($0.cosa). Il piu' vicino che so fare: \($0.vicino)" }
        if let v = visione, v.esito != .bene { r += s.nonVisto.prefix(1).map { "Non ho visto " + $0 } + ["Posso farlo lo stesso da titolo e durata. Per le scene vere mandami il video dal rullino con il tasto + (una registrazione dello schermo va bene), oppure raccontamelo a parole"] }
        else if stato == .proposto { r.append(video?.id.isEmpty == false ? "Non l'ho ancora guardato: tocca \"Guardalo con me\" e lo guardiamo nel lettore di YouTube. Non lo scarico. Oppure mandami il file dal rullino con il tasto +" : "Le scene le deduco da quello che mi hai detto") }
        return r
    }
    /// Si puo' guardare: e' un video di YouTube e non l'abbiamo gia' guardato bene.
    var daGuardare: Bool { tipo == .rifai && stato == .proposto && video?.id.isEmpty == false && visione?.utile != true }

    var esempio: Esempio {
        var e = Esempio(titolo: video?.titolo ?? "", descrizione: video?.descrizione ?? "", capitoli: video?.capitoli ?? [])
        e.tag = altri ?? []
        e.secondi = video?.secondi.map(Double.init) ?? visione?.durata
        e.verticale = video?.short ?? false
        e.visione = visione
        e.detto = piano?.nota ?? ""
        return e
    }
    mutating func rifaiScaletta() { if let p = piano { scaletta = .fai(esempio, tema: p.tema, lungo: p.lungo) } }
}

extension LavoriStore {
    static let guarda = "guarda:"
    /// Quello che arriva dalla coda della chat: "fai il lavoro" oppure "guarda l'esempio".
    func esegui(valore v: String, store: AppStore) async {
        if v.hasPrefix(Self.guarda) { if let id = UUID(uuidString: String(v.dropFirst(Self.guarda.count))) { await guardalo(id, store: store) } }
        else if let id = UUID(uuidString: v) { await esegui(id, store: store) }
    }

    /// Lo guarda davvero nel pannello, poi aggiorna la scheda. Se non ci riesce lo scrive: non si inventa niente.
    func guardalo(_ id: UUID, store: AppStore) async {
        guard let l = lavoro(id), l.daGuardare, let v = l.video else { return }
        AgentBrowser.shared.conversazione = l.conversazione
        adesso(id, "Lo guardo nel browser qui sopra")
        let (visto, problema) = await AgentBrowser.shared.guardaPerRifare(v.id, titolo: v.titolo, short: v.short, store: store)
        guard lavoro(id)?.stato == .proposto else { return }
        cambia(id) { $0.adesso = nil; $0.visione = visto; if visto.durata != nil, $0.video?.secondi == nil { $0.video?.secondi = visto.durata.map { Int($0) } }; $0.rifaiScaletta() }
        if Task.isCancelled { return }
        let perche = problema.map { "Non sono riuscita a guardarlo: \($0) " }
            ?? (visto.utile ? nil : visto.esito == .nero ? "Il video andava, ma iOS mi ha dato un riquadro nero al posto delle immagini: non ho visto niente. " : "Ho visto troppo poco per capirne le scene. ")
        scheda(id)
        if let perche { di(id, perche + "Confermi e lo faccio da titolo e durata, oppure mi mandi il file dal rullino con il tasto +? Puoi anche raccontarmi le scene.") }
        else { di(id, "Guardato. Qui sopra trovi le scene che ho visto e come le rifaccio con materiale nostro. Lo faccio?") }
    }
    func accodaGuarda(_ id: UUID) {
        guard let chat, let l = lavoro(id), l.daGuardare else { return }
        chat.coda.append(InAttesa(conversazione: l.conversazione, testo: "Guardalo con me", azione: .init(name: Self.azione, value: Self.guarda + id.uuidString), tuttoLibero: true))
        chat.salvaConversazioni()
        chat.avanti()
    }

    /// Un video o una foto dal rullino con "fanne uno cosi'": la scaletta viene dai suoi fotogrammi (gia' misurati sul telefono).
    func proponiDaFile(_ m: [ChatMedia], detto: String, descrizione: String, tema argomento: String? = nil, _ store: AppStore) {
        guard let chat else { return }
        let n = ScriptParser.fold(detto), v = m.first { $0.video } ?? m.first, secondi = v?.secondi
        let lungo = n.range(of: #"\b(?:short|corto|breve)\b"#, options: .regularExpression) != nil ? false : n.range(of: #"\blungo\b"#, options: .regularExpression) != nil || (secondi ?? 0) > 180
        let tema = argomento ?? PianoRifacimento.temaDetto(detto, canali: store.channels.map(\.title)) ?? ""
        var l = LavoroYT(tipo: .rifai, titolo: "Un video nostro fatto come il tuo esempio", conversazione: ContestoChat.conversazione ?? Conversazione.generale)
        var x = VideoPubblico(id: "", titolo: "", canale: "")
        x.secondi = secondi.map { Int($0.rounded()) }; x.short = v?.verticale ?? !lungo
        l.video = x
        l.piano = PianoRifacimento(tema: tema, angolo: "la stessa sequenza dell'esempio", tono: "chiaro e curioso", lungo: lungo, nota: detto + (descrizione.isEmpty ? "" : " . " + descrizione.prefix(200)))
        l.visione = v?.visione
        l.rifaiScaletta()
        l.canaleId = (chat.canaleDellaChat(detto: detto, store: store) ?? store.channels.first { $0.contentMix != .shorts } ?? store.channels.first)?.id
        l.righe = ["Faccio: \(lungo ? "un video lungo, orizzontale" : "uno Short verticale")" + (tema.isEmpty ? "" : " su: \(tema)")] + (l.canaleId.flatMap { store.channel($0) }.map { ["Canale: \($0.title)"] } ?? [])
        let id = apri(l)
        scheda(id)
        if temaManca(id), !m.isEmpty { di(id, "Di cosa deve parlare? Scrivimi solo l'argomento.") }
    }
    /// Le scene raccontate a parole: sono parole dell'utente, quindi passano come sono.
    func proponiDescritto(_ passi: [String], detto: String, _ store: AppStore) {
        proponiDaFile([], detto: detto, descrizione: "", tema: ComandoYouTube.argomento(detto), store)
        guard let id = lavori.last?.id else { return }
        racconta(id, passi)
    }
    func racconta(_ id: UUID, _ passi: [String]) {
        cambia(id) { l in
            l.video?.capitoli = passi
            l.visione = nil
            l.rifaiScaletta()
            guard var s = l.scaletta, !s.scene.isEmpty else { return }
            for i in s.scene.indices { s.scene[i].cosa = passi[min(passi.count - 1, i * passi.count / s.scene.count)] }
            s.nonVisto = ["il video: seguo le scene che mi hai raccontato"]
            l.scaletta = s
        }
        scheda(id)
        di(id, "Ho messo in fila le tue scene: " + passi.enumerated().map { "\($0 + 1). \($1)" }.joined(separator: "; ") + ". " + (temaManca(id) ? "Di cosa parla il video? Scrivimi solo l'argomento." : "Lo faccio?"))
    }
    /// Un duello non ha bisogno di un argomento: ha i suoi campioni.
    func temaManca(_ id: UUID) -> Bool { lavoro(id).map { $0.tipo == .rifai && $0.stato == .proposto && ($0.piano?.tema.isEmpty ?? false) && $0.scaletta?.ossatura != .duello } ?? false }
    func tema(_ id: UUID, _ testo: String) {
        let nudo = ScriptParser.replace(#"^(?:di|del|dei|della|delle|su|sui|sugli|sulla|sulle|sul)\s+"#, in: testo, with: ""), t = PianoRifacimento.temaDetto("cosi' su " + nudo) ?? nudo
        cambia(id) { $0.piano?.tema = String(t.prefix(100)); $0.rifaiScaletta(); $0.righe.append("Argomento: \(t.prefix(100))") }
        scheda(id)
        di(id, "Va bene, parlo di: \(t.prefix(100)). Comincio?")
    }

    /// Un tipo mai visto: si chiede al modello che forma ha. Cambia solo la funzione delle scene, mai quello che si e' misurato.
    func riconosci(_ id: UUID, _ store: AppStore) async -> Scaletta? {
        guard let l = lavoro(id), var s = l.scaletta else { return nil }
        if s.daChiedere, let e = store.engine, let r = try? await e.complete(system: "Classifichi video. Rispondi solo con il JSON chiesto.", prompt: Scaletta.domandaTipo(l.esempio)), let (o, nome) = Scaletta.rispostaTipo(r) {
            s.prendi(o, nome)
            cambia(id) { $0.scaletta = s }
        }
        return s
    }

    /// La sequenza dell'esempio messa sul copione nostro, con le correzioni. true = le frasi sono cambiate (si rifanno le traduzioni).
    nonisolated static func metti(_ s: Scaletta, su x: inout VideoProject, canale: Channel) -> (cambiato: Bool, resta: [Scaletta.Differenza]) {
        let prima = x.shots.map(\.narration)
        // titolo e descrizione li ha gia' controllati createProject (e AntiCopia): qui cambia solo la forma
        let (titolo, testo) = (x.youtubeTitle, x.description)
        s.applica(&x, lookBloccato: false)
        let resta = s.correggi(&x, channel: canale)
        (x.youtubeTitle, x.description) = (titolo, testo)
        return (x.shots.map(\.narration) != prima, resta)
    }

    /// Un duello si rifa' con i campioni dell'app: nomi, aspetti e luogo nostri, mai quelli del video.
    nonisolated static func duello(_ p: PianoRifacimento, _ s: Scaletta) -> Storie.Richiesta {
        // "ma con un robot contro un drago": l'ha detto l'utente
        if let r = Storie.richiesta(p.nota, titolo: nil), r.genere == .duello, r.a != nil, r.generica { return r }
        let dove = ["verde": "in una foresta", "terra": "fra le rocce", "notte": "di notte in citta'"][s.colori ?? ""] ?? "in un'arena"
        return .init(genere: .duello, argomento: "due campioni si sfidano \(dove)")
    }
}
