import Foundation

/// "Rifallo meglio" dalla chat: quale video, che cosa vuoi diverso, e poi lo rigira. Il lavoro vero e' in AppStore+Migliora.swift.
extension ChatStore {
    /// true = ci ho pensato io. Per i video che non sono Short spiegati, e per "uguale", resta la strada di prima.
    func rifalloMeglio(_ testo: String, vista: UUID?, store: AppStore) async -> Bool {
        let conv = conversazioneOra
        if OrdineMigliora.torna(testo) {
            // senza un video che abbia una versione di prima "torna a quella di prima" puo' parlare d'altro
            guard let p = delDiscorso(store), store.haPrima(p.id) else { return false }
            chiestoDiMigliorare = nil
            guard !store.fermoPer(p) else { post("Ci sto gia' lavorando: \"\(p.youtubeTitle)\".", projectId: p.id); return true }
            Gestione.shared.domande.togli(video: p.id)
            post(store.tornaPrima(p.id), projectId: p.id); return true
        }
        // la risposta a "che cosa non ti piace?"
        if let q = chiestoDiMigliorare, q.messaggio == vista, OrdineMigliora.leggi(testo) == nil {
            chiestoDiMigliorare = nil
            let t = ScriptParser.fold(testo)
            if t.range(of: #"^(?:no|niente|nulla|lascia (?:stare|perdere|cosi'?)|va bene(?: cosi'?)?|annulla|ok|grazie(?: mille)?|perfetto|bene|benissimo|ottimo|bell[oa]|bellissimo|ciao|ci penso(?: io| dopo)?|vediamo|poi vediamo)(?:[ ,]+(?:grazie(?: mille)?|va bene|cosi'?|ciao|a dopo))*[ .!]*$"#, options: .regularExpression) != nil { post("Va bene, resta com'e'.", projectId: q.video); return true }
            // "domani", "alle 18", "piu' tardi": dice quando, non che cosa cambiare
            let quando = SceltaUscita.leggi(testo, proposta: .init(video: q.video, quando: Date(), perche: ""), ore: []) != nil
            if !quando, !t.contains("?"), testo.count <= 300, !Self.unComando(testo), let p = store.projects.first(where: { $0.id == q.video }) { await migliora(p, testo, store); return true }
            return false
        }
        guard let o = OrdineMigliora.leggi(testo) else { return false }
        // una proposta aperta di LavoriStore, o un link mandato dopo l'ultimo video: "rifallo" parla di quello
        if LavoriStore.shared.inAttesa(conv) != nil { return false }
        let miei = messages.di(conv), ultimo = miei.lastIndex { $0.projectId != nil } ?? -1
        if o.quale.isEmpty, let k = miei.lastIndex(where: { $0.fromUser && !LinkReader.links(in: $0.text).isEmpty }), k > ultimo { return false }
        let p: VideoProject
        if o.quale.isEmpty {
            guard let q = delDiscorso(store) else { return false }
            p = q
        } else {
            let (c, detto) = canaleEFrase("rifai " + o.quale, store), parole = OrdineChiaro.quale(detto)
            var v = store.projects.filter { (c == nil || $0.channelId == c!.id) && !$0.shots.isEmpty }.sorted { $0.createdAt > $1.createdAt }
            if OrdineChiaro.diIeri(detto) { v = v.filter { Calendar.current.isDateInYesterday($0.createdAt) } }
            v = OrdineChiaro.trova(parole, in: v)
            if OrdineChiaro.ultimo(detto) { v = Array(v.prefix(1)) } else if parole.isEmpty, let q = delDiscorso(store), v.contains(where: { $0.id == q.id }) { v = [q] }
            // nessuno o piu' d'uno: la domanda "quale?" la fa `rifai`
            guard v.count == 1 else { if OrdineChiaro.rifai(testo) { return false }; rifai("rifai " + o.quale, store: store); return true }
            p = v[0]
        }
        let rotto = p.status == .failed || !store.fileBuono(p)
        guard p.giro == true else {
            // le scene di prima: le parole "ma piu' veloce" non si possono promettere
            if o.richiesta.isEmpty, !o.meglio { rigira(p, store); return true }
            post("\"\(p.youtubeTitle)\" e' fatto con le scene di prima: da solo so migliorare solo gli Short spiegati. Puoi cambiarlo tu nella scheda Video, oppure scrivi \"rifallo uguale\".", tasti: .comando(.init("Rifallo uguale", "rifallo uguale")), projectId: p.id); return true
        }
        if o.uguale || rotto && !o.meglio && o.richiesta.isEmpty { rigira(p, store); return true }
        await migliora(p, o.richiesta, store)
        return true
    }
    private static func unComando(_ t: String) -> Bool {
        ComandoPiano.leggi(t) != nil || ComandoYouTube.leggi(t) != nil || OrdineChiaro.vuoleOnline(t) || OrdineChiaro.autopilota(t) != nil || comandoEsatto(t) != nil || comandoSicuro(t) != nil || !LinkReader.links(in: t).isEmpty
    }
    /// Il video di cui si sta parlando: quello dell'anteprima, l'ultimo nominato qui, o l'ultimo fatto.
    private func delDiscorso(_ store: AppStore) -> VideoProject? {
        let conv = conversazioneOra, canale = store.channel(conv)?.id
        func c_e(_ id: UUID?) -> VideoProject? { store.projects.first { $0.id == id && !$0.shots.isEmpty } }
        if case .pubblica(let x)? = domandaAperta?.cosa, let p = c_e(x) { return p }
        if let p = messages.di(conv).reversed().lazy.compactMap({ c_e($0.projectId) }).first { return p }
        return store.projects.filter { (canale == nil || $0.channelId == canale) && !$0.shots.isEmpty }.max { $0.createdAt < $1.createdAt }
    }

    private func migliora(_ p: VideoProject, _ richiesta: String, _ store: AppStore) async {
        guard !store.fermoPer(p) else { post("Ci sto gia' lavorando: \"\(p.youtubeTitle)\".", projectId: p.id); return }
        guard store.libero else { post("Sto lavorando: riprova appena finisco.", projectId: p.id); return }
        chiestoDiMigliorare = nil
        post("Riparto da \"\(p.youtubeTitle)\" e guardo che cosa si puo' migliorare" + (richiesta.isEmpty ? "." : ": prima quello che hai chiesto."), projectId: p.id)
        let scheda = apri(.copione, "Miglioro: \(p.youtubeTitle)", canale: p.channelId, progetto: p.id)
        let e = await store.migliora(p.id, richiesta: richiesta)
        chiudi(scheda, ok: e.cambiato || e.chiede, progetto: e.video)
        guard !Task.isCancelled else { return }
        guard e.cambiato else {
            post(e.testo, projectId: e.video)
            if e.chiede, let m = messages.di(conversazioneOra).last { chiestoDiMigliorare = (e.video, m.id) }
            return
        }
        Gestione.shared.domande.togli(video: e.video)
        rifacendo = e.video
        post(e.testo + "\n" + store.rifaiVideo(e.video), projectId: e.video)
    }
}

extension AppStore {
    func fermoPer(_ p: VideoProject) -> Bool { p.status == .rendering || p.status == .uploading }
    /// Il file del video c'e' e non e' vuoto.
    func fileBuono(_ p: VideoProject) -> Bool {
        if p.youtubeVideoId != nil { return true }
        return videoURL(p).flatMap { (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.size] as? NSNumber }.map { $0.intValue > 0 } ?? false
    }
}
