import Foundation

/// Dove le regole dell'utente (RulesStore) entrano nel lavoro dell'app. Le regole non toccano mai `autopilot`, `autoUpload` e gli ok dati ai video.
@MainActor
extension AppStore {
    /// Il canale come lo vogliono le regole. La lingua e' diversa dalle altre: serve a voce, titoli e YouTube, quindi diventa quella del canale.
    func regolato(_ c: Channel) -> Channel {
        RulesStore.shared.unisciColMac()
        let r = RegoleVive.di(c.id)
        if let l = r.lingua, var vero = channel(c.id), !vero.language.hasPrefix(l.prefix(2)) {
            vero.language = l; vero.voiceIdentifier = ""
            update(vero)
            log("Regole", "la lingua di \(c.title) adesso e' \(Traduttore.lingua(l)?.nome ?? l), come dice la tua regola")
            ContestoChat.nelCanale(c.id) { ChatStore.shared.post("Come dice la tua regola, da questo video \(c.title) parla \(Traduttore.lingua(l)?.nome.lowercased() ?? l). Per cambiare ancora lingua togli la regola e scegli la lingua nella pagina del canale.") }
        }
        return r.applicate(a: c)
    }
    /// "Chiedi prima di pubblicare": la regola puo' solo aggiungere una conferma, mai toglierla.
    func chiDecide(_ c: Channel) -> ChiDecide? { c.decide != .io && RegoleVive.di(c.id).chiediPrima ? .insieme : c.decide }

    /// Scrive nella scheda del video com'e' andata, regola per regola.
    func segnaRegole(_ p: inout VideoProject, _ r: RegoleVive, richieste: Indicazioni? = nil, ai: [String: String] = [:], disegno: RegoleVive.Disegno? = nil) {
        guard !r.voci.isEmpty else { return }
        r.segni(&p)     // chi sistema i testi per YouTube puo' aver rimesso hashtag e simili
        r.copertina(&p)
        let mia = channel(p.channelId)?.piano?.contains { $0.quando != nil && $0.quando == p.publishAt } ?? false
        // le ore scelte nella pagina del canale vincono su una regola: non e' un errore del video
        let scelta = !(channel(p.channelId)?.orariUscita ?? []).isEmpty
        p.regole = r.esiti(p, richieste: richieste, orarioTuo: mia || scelta, ai: ai, disegno: disegno)
        let no = p.regole!.filter { $0.ok == false }
        log("Regole", no.isEmpty ? "seguite: \(p.regole!.filter { $0.ok == true }.count) controllate dall'app, \(p.regole!.filter { $0.ok == nil && $0.saltata != true }.count) affidate all'AI" : "non riuscite: " + no.map { "\"\($0.testo)\" (\($0.nota ?? ""))" }.joined(separator: "; "))
        let fuori = Set([RegoleVive.Ruolo.copione, .autore, .regia, .strategia].flatMap { r.per($0).fuori.map(\.testo) })
        if !fuori.isEmpty { log("Regole", "sono tante: \(fuori.count) non ci stavano nelle istruzioni dell'AI e le ha guardate solo il controllo finale") }
    }
}
