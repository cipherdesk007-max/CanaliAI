import Foundation

/// Collega Ripartenza all'app: cosa si sta caricando, quali modelli sono quelli giusti, il messaggio, e i caricamenti da finire.
@MainActor
enum RipartenzaApp {
    /// In questa apertura c'e' stata, o non si e' potuta fare: la pulizia grande di prima non serve piu' (Migrazione.senzaGrande).
    private(set) static var superata = false

    /// Col telefono pieno il diario non si riesce a scrivere: il motivo resta qui e si dice lo stesso.
    private static var fermata: Ripartenza.Diario?

    private static var motore: Ripartenza {
        func u(_ d: FileManager.SearchPathDirectory) -> URL { FileManager.default.urls(for: d, in: .userDomainMask)[0] }
        var s = StatoPulizia()
        s.basePronto = BaseModel.pronto
        s.bundle = Bundle.main.bundleIdentifier ?? s.bundle
        var r = Ripartenza(cartelle: StorageCleaner(documenti: u(.documentDirectory), supporto: u(.applicationSupportDirectory), cache: u(.cachesDirectory), stato: s), migrazione: Aggiornamento.migrazione)
        r.inSalita = { RipresaCaricamento.aperto($0) }
        func pesi<T>(_ v: [T], _ f: (T) -> (String, Int64)) -> [String: Int64] { Dictionary(v.map(f), uniquingKeysWith: { a, _ in a }) }
        for t in ModelTier.allCases { r.modelli[BigModel.dir(t).lastPathComponent] = pesi(BigModel.pezzi(t)) { ($0.nome, $0.byte) } }
        r.modelli[BaseModel.dir.lastPathComponent] = pesi(BaseModel.pezzi) { ($0.nome, $0.byte) }
        r.modelli[PittoreModello.nomeCartella] = pesi(PittoreModello.pezzi) { ($0.nome, $0.byte) }
        r.modelli[ScultoreModello.nomeCartella] = pesi(ScultoreModello.Scelta.allCases.flatMap { ScultoreModello.elenco($0, conLente: true) }) { ($0.nome, $0.byte) }
        r.adattatori = Set(ModelTier.allCases.flatMap { [AdapterStore.daUsare(per: $0, nostro: false), AdapterStore.daUsare(per: $0, nostro: true)] }.compactMap { $0 }.map(\.cartella.lastPathComponent))
        r.segnata = { UserDefaults.standard.integer(forKey: Ripartenza.chiaveFatta) >= Ripartenza.numero }
        r.segna = { UserDefaults.standard.set(Ripartenza.numero, forKey: Ripartenza.chiaveFatta); UserDefaults.standard.synchronize() }
        r.preferenze = {
            let p = UserDefaults.standard
            for k in Ripartenza.chiaviVecchie(Array(p.dictionaryRepresentation().keys)) { p.removeObject(forKey: k) }
            // l'addestramento che era gia' sul telefono e' uno di quelli tenuti: non e' arrivato adesso, e USBLink non lo deve annunciare
            if let a = AdapterStore.tutti().first { p.set(a.chiave, forKey: USBLink.chiaveAnnuncio) }
            // i modelli importati non ci sono piu': si torna alla scelta automatica
            if p.string(forKey: MLXEngine.chiaveScelta)?.hasPrefix("local:") == true { p.removeObject(forKey: MLXEngine.chiaveScelta) }
        }
        r.chat = { id, t in try? JSONEncoder().encode([ChatMessage(id: id, fromUser: false, text: t, conversazione: nil)]) }
        r.leggibile = Pulizia.leggibile
        return r
    }

    /// Prima di tutto, quando l'app nasce: nessuno ha ancora letto niente. Mai chiamarla con l'app aperta.
    static func esegui() {
        switch motore.esegui() {
        case .niente: return
        case .nuova: break
        case .ferma(let d): fermata = d; AppStore.diary("Ripartenza: non fatta (\(d.perche ?? "")), non ho cancellato niente")
        case .fatta(let d): AppStore.diary("Ripartenza: fatta, liberati \(Pulizia.leggibile(d.byte)), \(d.canali) canali rimasti, \(d.salvi.count) caricamenti da finire")
        }
        superata = true
    }

    /// Questa versione l'ha gia' raccontata lei: niente secondo messaggio "App aggiornata".
    static func raccontata(_ versione: String) -> Bool { motore.diario.map { $0.fase == .fatta && $0.detto && $0.versione == versione && $0.canali + $0.video + $0.messaggi > 0 } ?? false }

    /// Una riga in piu' nel messaggio della ripartenza.
    static func aggiungi(_ testo: String) {
        let c = ChatStore.shared
        guard let id = motore.diario?.messaggio, let i = c.messages.firstIndex(where: { $0.id == id }), !c.messages[i].text.contains(testo) else { return }
        c.messages[i].text += " " + testo
        c.save()
    }

    // MARK: con l'app aperta

    private static var giro: Task<Void, Never>?

    /// Il messaggio, se non c'e' gia', e i video che si stavano caricando.
    static func continua(_ store: AppStore) {
        guard giro == nil, let d = motore.diario ?? fermata, !d.detto || !d.salvi.isEmpty else { return }
        giro = Task { [weak store] in
            defer { giro = nil }
            if !d.detto {
                let c = ChatStore.shared
                if !c.messages.contains(where: { $0.id == d.messaggio }) {
                    c.messages.append(ChatMessage(id: d.messaggio, fromUser: false, text: motore.messaggio(d), conversazione: nil))
                    c.save()
                }
                cambia { $0.detto = true }
            }
            guard d.fase == .fatta else { return }
            var prove: [UUID: Int] = [:]
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                guard let store, let ora = motore.diario, !ora.salvi.isEmpty else { return }
                for id in ora.salvi { await uno(id, da: ora.quando, store, &prove) }
            }
        }
    }
    private static func cambia(_ f: (inout Ripartenza.Diario) -> Void) {
        let m = motore
        guard var d = m.diario else { return }
        f(&d)
        m.scrivi(d)
    }

    private static func uno(_ id: UUID, da: Date, _ store: AppStore, _ prove: inout [UUID: Int]) async {
        let p = store.projects.first { $0.id == id }
        switch Ripartenza.destino(p, da: da) {
        case .aspetta: return
        case .scorda: cambia { $0.salvi.removeAll { $0 == id } }
        case .togli: if let p, !store.working, ChatStore.shared.caricamenti[id] == nil { togli(p, store) }
        case .carica, .completa:
            // tre volte per apertura: senza rete o senza quota si riprova la prossima
            guard let p, !store.working, !ChatStore.shared.thinking, ChatStore.shared.caricamenti[id] == nil, prove[id, default: 0] < 3, store.channel(p.channelId)?.isConnected == true,
                  store.quotaBlockedUntil.map({ $0 < Date() }) ?? true else { return }
            prove[id, default: 0] += 1
            if p.youtubeVideoId == nil { await store.upload(p) } else { await store.finisciPubblicazione(id) }
        }
    }

    /// Solo dal telefono: su YouTube resta com'e'.
    private static func togli(_ p: VideoProject, _ store: AppStore) {
        let m = motore, c = m.cartelle
        let via = Ripartenza.cartelle(di: p) + c.nomi(StorageCleaner.documenti + "/Videos").filter { $0.hasPrefix(p.id.uuidString) || $0 == p.thumbnailFile }.map { StorageCleaner.documenti + "/Videos/" + $0 }
            + m.neiCanali(p)
        if var canale = store.channel(p.channelId) {
            if let d = p.publishAt, d > Date() { canale.usciteFissate = Array(Set((canale.usciteFissate ?? []) + [d])).sorted() }
            Ripartenza.ricorda(p, in: &canale)
            store.update(canale)
        }
        Gestione.shared.domande.togli(video: p.id)
        // prima i file, poi l'elenco: se l'app si chiude in mezzo il video c'e' ancora e la volta dopo si finisce
        for x in via { if let u = c.percorsoVero(x) { try? FileManager.default.removeItem(at: u) } }
        store.cancellaVideo(p.id)
        cambia { $0.salvi.removeAll { $0 == p.id } }
        store.log("Spazio", "\"\(p.youtubeTitle)\" e' su YouTube: tolto dal telefono, come promesso dopo la ripartenza")
    }
}
