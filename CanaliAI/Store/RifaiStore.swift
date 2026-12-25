import Foundation

/// Rifare quello che l'utente manda: dal file si misurano le scene, da un link si leggono solo titolo, descrizione e durata; se ne ricava la scaletta, la si dice PRIMA di cominciare con quello che
/// non si sa fare, e il video nuovo si confronta con lei. Le regole stanno in Agents/Scaletta e ScalettaProva: qui si mettono in fila.
extension LavoroYT {
    /// Le righe della scheda che parlano dell'esempio: cosa ho visto, cosa no, le scene, i limiti.
    var righeScaletta: [String] {
        guard tipo == .rifai, let s = scaletta else { return [] }
        if visione?.utile == true { return s.righe(8) }
        var r = ["Tipo: \(s.tipo)"] + s.limiti.map { "Non so fare \($0.cosa). Il piu' vicino che so fare: \($0.vicino)" }
        if let v = visione, v.esito != .bene { r += s.nonVisto.prefix(1).map { "Non ho visto " + $0 } + ["Posso farlo lo stesso da titolo e durata. Per le scene vere mandami il video dal rullino con il tasto +, oppure raccontamelo a parole"] }
        else if stato == .proposto { r.append(video?.id.isEmpty == false ? "Non ho visto le scene: di un video di YouTube leggo solo titolo, descrizione e durata, non lo scarico e non lo guardo. \"Guardalo con me\" te lo apre qui. Per le scene vere mandami il file dal rullino con il tasto +, oppure raccontamele" : "Le scene le deduco da quello che mi hai detto") }
        return r
    }
    /// Un video di YouTube ancora da confermare, di cui non si sanno le scene: si puo' aprire e guardare.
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
    /// Apre il video nel pannello, come una pagina qualsiasi: lo guardi tu. L'app non guarda e non registra i video di YouTube (le regole lo
    /// vietano): le scene arrivano da un file tuo o dal tuo racconto.
    func guardalo(_ id: UUID, store: AppStore) {
        guard let l = lavoro(id), l.daGuardare, let v = l.video else { return }
        guard store.busy == nil else { di(id, "Adesso sto lavorando (\(store.busy ?? "")) e il browser e' chiuso: aprilo quando ho finito. " + Self.comeVedo); return }
        AgentBrowser.shared.conversazione = l.conversazione
        AgentBrowser.shared.show(LinkVideo.indirizzo(v.id, short: v.short))
        di(id, "Eccolo nel browser qui sopra: tocca play e guardalo tu. " + Self.comeVedo)
    }
    static let comeVedo = "Io non ho visto le scene. Se vuoi che le segua mandami il file dal rullino con il tasto +, oppure raccontamele qui in ordine (\"prima…, poi…, infine…\"). Se no confermi e lo faccio da titolo e durata: lo faccio?"
    func tastoGuarda(_ id: UUID, store: AppStore) {
        guard let l = lavoro(id) else { return }
        ContestoChat.$conversazione.withValue(l.conversazione) { guardalo(id, store: store) }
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
