import Foundation

/// Dalla richiesta in chat al progetto pronto da girare.
extension AppStore {
    enum EsitoStoria {
        case fatto(VideoProject, String)
        /// Persone, squadre, animali: un confronto vero, con la strada dei fatti controllati.
        case soloFatti(String, String)
        case no(String)
    }

    /// Le fonti su un nome, e se l'enciclopedia ha risposto davvero: senza risposta "non trovato" non vuol dire "non esiste".
    nonisolated static func cercaNome(_ nome: String, lingua: String) async -> (fatti: [Grounding.Fact], risposta: Bool) {
        let inizio = Date(), f = await Grounding.library(topic: nome, language: lingua)
        return (f, await ReteFonti.shared.enciclopedia >= inizio)
    }

    /// `cerca` si cambia solo nelle prove.
    func createStory(_ richiesta: Storie.Richiesta, channel: Channel, long: Bool = false,
                     cerca: (String, String) async -> (fatti: [Grounding.Fact], risposta: Bool) = AppStore.cercaNome) async -> EsitoStoria {
        let mio = busy == nil
        if mio { busy = "L'autore prepara la storia" }
        defer { if mio { busy = nil } }
        var q = richiesta
        let chat = ChatStore.shared, scheda = chat.apri(.copione, "Scrivo: \(richiesta.argomento)", canale: channel.id)
        var scritto: UUID?, passa = false   // passa: continua come video di fatti
        defer { chat.chiudi(scheda, ok: scritto != nil || passa, nota: passa ? "faccio un video di fatti veri" : nil, progetto: scritto) }
        let seme = Int.random(in: 1...9999), raccolta = PromptCollector()
        var squadra = team
        squadra.record = { a, r in await raccolta.add(a, r) }
        squadra.memory.lessons = channel.lessons
        squadra.memory.scelte = lezioni(per: channel, argomento: richiesta.argomento, lungo: long)
        // chi sono? Le fonti dicono se e' un personaggio, una persona vera o altro
        var fatti: [Grounding.Fact] = [], nature: [Storie.Natura] = []
        let nomiDetti = q.genere == .storia ? Storie.nomi(q.argomento) : q.generica ? [] : [q.a, q.b].compactMap { $0 }
        if !nomiDetti.isEmpty, !WebResearch.enabled { return .no("Per parlare di \(nomiDetti.joined(separator: " e ")) devo leggere le fonti, ma le ricerche sul web sono spente: accendile in Impostazioni.") }
        var muti: [String] = []
        for n in nomiDetti {
            let letto = await cerca(n, channel.language)
            var tutti = letto.fatti, natura = Storie.natura(n, fatti: tutti)
            // un nome uguale a una parola comune ("Flash"): si cerca il personaggio
            if natura != .finzione, natura != .persona, case let altri = await cerca(n + " personaggio", channel.language).fatti, Storie.natura(n, fatti: altri) == .finzione { tutti = altri; natura = .finzione }
            log("Ricercatore", "\(n): \(natura)")
            nature.append(natura)
            if natura == .ignoto, !letto.risposta { muti.append(n) }
            fatti += Grounding.pick(tutti, topic: n, focus: "poteri abilita' forza armi", limit: 5)
        }
        if Task.isCancelled { return .no("Creazione fermata.") }
        if nature.contains(.persona) || (q.genere == .confronto && nature.contains(.altro)) {
            passa = true
            let tema = q.genere == .storia ? "Chi e' \(zip(nomiDetti, nature).first { $0.1 == .persona }?.0 ?? q.argomento)" : "\(q.a ?? "") e \(q.b ?? "") a confronto"
            return .soloFatti(tema, nature.contains(.persona) ? "Qui ci sono persone vere: niente combattimenti o storie inventate su di loro. Faccio un video di fatti veri: \"\(tema)\"." : "Non sono personaggi di fantasia, quindi faccio un confronto con i fatti veri: \"\(tema)\".")
        }
        // un nome che non si trova perche' le fonti non rispondono puo' essere quello di una persona vera: non si inventa niente
        let ignoti = zip(nomiDetti, nature).filter { $0.1 == .ignoto }.map(\.0)
        if !muti.isEmpty {
            return .no("Adesso non riesco a leggere le fonti, quindi non so chi e' \(muti.joined(separator: " e ")). Se e' una persona vera non posso inventare storie su di lei. Riprova con internet, oppure usa parole comuni (\"un robot\", \"una maga\").")
        }
        if q.genere == .confronto, nature.contains(.ignoto) {
            return .no("Non trovo fonti su \(ignoti.joined(separator: " e ")), e non invento poteri. Se sono personaggi inventati da te scrivi la stessa richiesta con \"sono miei\".")
        }
        // "sono miei" vale solo per nomi che non appartengono gia' a qualcuno
        if q.genere == .duello, nature.contains(.finzione) || nature.contains(.altro) { q.genere = nature.contains(.finzione) && !nature.contains(.ignoto) && !nature.contains(.altro) ? .confronto : .duello; q.miei = false }
        let famosi = q.genere == .confronto ? [] : zip(nomiDetti, nature).filter { $0.1 == .finzione }.map(\.0)
        // nomi che le fonti non conoscono: possono essere persone qualunque. Non entrano ne' nel testo ne' nel titolo, salvo i tuoi personaggi
        let sconosciuti = q.genere == .confronto || (q.miei && q.genere == .duello) ? [] : ignoti.filter { Storie.proprio($0, in: q.argomento) }
        let (a, b) = Storie.scegli(q, seme: seme)
        let suo: (String?, String?) = q.miei && q.genere == .duello ? (q.a, q.b) : (nil, nil)
        let nomi = (suo.0 ?? a.nome, suo.1 ?? b.nome)
        var avviso = q.genere == .confronto
            ? "Ne parlo per nome, con i fatti delle fonti e un finale dichiarato come ipotesi. In scena non ci sono copie: combattono \(a.nome) e \(b.nome), campioni originali con aspetto e nomi loro."
            : famosi.isEmpty ? "In scena: \(nomi.0) (\(a.aspetto)) e \(nomi.1) (\(b.aspetto))." : "Non rifaccio le storie di \(famosi.joined(separator: " e ")): ho scritto un'avventura originale con \(a.nome) e \(b.nome). Se vuoi posso parlarne con un video di fatti o un confronto."
        if !sconosciuti.isEmpty { avviso += " Non trovo \(sconosciuti.joined(separator: " e ")) nelle fonti: potrebbe essere una persona vera, quindi il nome non c'e' e al suo posto recitano loro." }
        q = Storie.ripulita(q, famosi: famosi, ignoti: sconosciuti, a, b)
        if q.genere == .confronto, !UserDefaults.standard.bool(forKey: "avvisoPersonaggi") {
            avviso += "\n" + Storie.rischio
            UserDefaults.standard.set(true, forKey: "avvisoPersonaggi")
        }
        do {
            let r = q.genere == .confronto ? try await squadra.confronto(q, fatti: fatti, channel: channel)
                : try await squadra.racconto(q, a: a, b: b, nomi: nomi, vietati: famosi + sconosciuti, channel: channel)
            var p = Self.progetto(q, r, a: a, b: b, nomi: suo, seme: seme, channel: channel, long: long)
            p.lezioni = Set((squadra.memory.scelte ?? [:]).values.joined().map(Curatore.chiave)).sorted()
            await squadra.qa(&p, channel: channel)
            let regole = RegoleVive.di(channel.id)
            regole.applica(&p); regole.aspetto(&p, canale: channel)
            if q.genere == .confronto {   // i fatti detti hanno le loro fonti, come in ogni altro video
                let usate = Fonti.usate(p.shots.map(\.narration), fatti: fatti, tema: q.argomento)
                if !usate.isEmpty { p.fonti = usate; p.description = Fonti.conFonti(p.description, usate, gdelt: await Fonti.Stato.shared.ultimo.gdelt) }
            }
            await squadra.copertinista(&p, channel: channel)
            segnaRegole(&p, regole)
            await squadra.traduttore(&p, channel: self.channel(channel.id) ?? channel)
            try Task.checkCancellation()
            p.prompts = await raccolta.all()
            p.publishAt = nil
            guard self.channel(channel.id) != nil else { throw LLMError.badResponse("il canale non c'e' piu'") }     // tolto mentre si scriveva
            update(p)
            scritto = p.id
            await MLXEngine.shared.unload()
            return .fatto(p, avviso)
        } catch {
            await MLXEngine.shared.unload()
            let perche = error is CancellationError || Task.isCancelled ? "Creazione del video fermata." : error.localizedDescription
            log("Autore", perche)
            return .no(perche)
        }
    }

    /// Copione + coreografia = progetto. Funzione pura.
    nonisolated static func progetto(_ q: Storie.Richiesta, _ r: AgentTeam.Racconto, a: Storie.Campione, b: Storie.Campione, nomi: (String?, String?), seme: Int, channel: Channel, long: Bool) -> VideoProject {
        var p = VideoProject(channelId: channel.id, topic: q.argomento)
        p.kind = .short
        p.format = long || (channel.contentMix == .shorts && channel.format == .horizontal) ? .horizontal : .vertical
        p.seed = seme
        p.fiction = true
        p.factsChecked = false
        // se il modello non dice chi vince si decide dal seme: e' una storia, non un fatto
        let vince = q.genere == .confronto ? "pari" : r.vince.isEmpty ? ["a", "b"][seme % 2] : r.vince
        let duelli = Storie.regia(r.righe, a: a, b: b, genere: q.genere, vince: vince, seme: seme, nomi: nomi)
        let titolo = r.titolo.isEmpty ? (q.genere == .confronto ? "\(q.a ?? "") contro \(q.b ?? ""): chi vincerebbe?" : ScriptParser.youtubeTitle("", lines: r.righe.map(\.testo), topic: q.argomento)) : r.titolo
        p.youtubeTitle = ScriptParser.cut(titolo, 70)
        p.description = (r.descrizione.isEmpty ? p.youtubeTitle : r.descrizione) + Storie.nota(q, a, b)
        p.tags = Array((r.tag + [q.a, q.b, "animazione 3d", q.genere == .confronto ? "chi vincerebbe" : "storia animata"].compactMap { $0 }).filter { $0.count <= 40 }.prefix(12))
        let stili = ShotStyle.nuovi
        p.shots = r.righe.enumerated().map { i, riga in
            var s = Shot(style: stili[i % stili.count], narration: riga.testo, facts: r.fatti.flatMap { i < $0.count ? $0[i] : nil })
            s.duel = duelli[i]
            if i == 0 { s.title = q.genere == .confronto ? "Chi vincerebbe?" : ScriptParser.spoken(p.youtubeTitle).count <= 5 ? p.youtubeTitle : ""; s.subtitle = q.genere == .confronto ? "in scena: \(a.nome) e \(b.nome)" : "" }
            // il finale di un confronto e' un'opinione: si legge anche a schermo
            if q.genere == .confronto, i == r.righe.count - 2 { s.title = "La nostra ipotesi" }
            return s
        }
        let look: [VideoLook] = [.cinematic, .neon, .synthwave, .nature], l = look[seme / 4 % look.count]
        p.setLook(l, variant: seme % l.variants)
        p.mood = q.genere == .storia ? .epic : .energetic
        p.lookReasons = ["genere: \(q.genere.rawValue)"]
        return p
    }
}

extension ChatStore {
    /// "Naruto contro Iron Man", "inventa una storia su un robot": scrive, gira e manda il video in chat.
    func creaStoria(_ testo: String, titolo: String?, channel: Channel, store: AppStore) async {
        guard let q = Storie.richiesta(testo, titolo: titolo) else { post("Dimmi chi si sfida (\"un robot contro un drago\") o di cosa parla la storia."); return }
        let lungo = ScriptParser.find(#"\b(?:lungo|orizzontale|16:9)\b"#, in: ScriptParser.fold(testo)) != nil
        switch await store.createStory(q, channel: channel, long: lungo) {
        case .no(let perche): post("Non ho fatto il video. \(perche)")
        case .soloFatti(let tema, let perche):
            post(perche)
            await perform(.init(name: lungo ? "crea_lungo" : "crea_short", channel: channel.title, topic: tema), store: store, said: "")
        case .fatto(var p, let avviso):
            post("Scritto: \"\(p.youtubeTitle)\" (\(p.shots.count) scene). \(avviso)\nOra voce e 3D…", projectId: p.id)
            if MediaScena.shared.monta(&p) { store.update(p) }
            guard !Task.isCancelled else { return }
            await store.render(p)
            p = store.projects.first { $0.id == p.id } ?? p
            if p.status == .rendered { chiediUscita(p, store: store, prima: "Pronto! E' segnato come finzione: non lo carico mai da sola.") }
            else { post("Il rendering non e' riuscito: \(p.lastError ?? "errore sconosciuto").", projectId: p.id) }
        }
    }
}
