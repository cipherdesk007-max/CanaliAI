import Foundation

/// Collega Migrazione all'app: cosa cambia fra una versione e l'altra, la prova di cio' che e' dentro l'app, il messaggio in chat.
@MainActor
enum Aggiornamento {
    /// La versione dell'app piu' quello che ha dentro: se cambia uno qualsiasi dei due, si rifa'.
    nonisolated static let versione: String = {
        let i = Bundle.main.infoDictionary ?? [:]
        let app = "\(i["CFBundleShortVersionString"] as? String ?? "?") (\(i["CFBundleVersion"] as? String ?? "?"))"
        return [app, "\(Migrazione.numero).\(StorageCleaner.versione)", VoiceModelStore.inclusaIntera ? VoiceModelStore.chiaveInclusa : "",
                ModelloIncluso.presente?.chiave ?? ""].joined(separator: "|")
    }()

    static var migrazione: Migrazione {
        func u(_ d: FileManager.SearchPathDirectory) -> URL { FileManager.default.urls(for: d, in: .userDomainMask)[0] }
        var m = Migrazione(documenti: u(.documentDirectory), supporto: u(.applicationSupportDirectory), versione: versione)
        m.libero = { BaseModel.spazioLibero() }
        m.senzaGrande = RipartenzaApp.superata
        m.salvabili = Archivio.salvabili
        m.maiPubblicati = { Archivio.leggi($0).dati.projects.filter { $0.youtubeVideoId == nil }.map(\.id.uuidString) }
        m.chatNuova = { id, n, chat in
            let domande = chat.map { ChatStore.ancoraAperte($0, documenti: u(.documentDirectory)) } ?? [], n = max(0, n - domande.count)
            let t = "Ciao! " + (n > 0 ? "Ho tolto \(n == 1 ? "1 messaggio vecchio" : "\(n) messaggi vecchi"). " : "") + "Restano canali, accessi Google, regole e impostazioni. Fra poco tolgo anche i file vecchi."
            // prima lui, poi le domande: devono restare l'ultima cosa detta
            return ((try? JSONEncoder().encode([ChatMessage(id: id, fromUser: false, text: t, conversazione: nil)] + domande)) ?? Data("[]".utf8), n)
        }
        m.senzaChat = { nome, d in nome == Migrazione.gestione ? Gestione.senzaAperte(d, messaggi: Set(((try? Data(contentsOf: u(.documentDirectory).appendingPathComponent(Migrazione.chat))).flatMap([ChatMessage].leggi) ?? []).map(\.id))) : LavoriStore.senzaChiusi(d) }
        m.leggibile = { nome, d in
            switch nome {
            case Migrazione.database: Archivio.leggibile(d)
            case Migrazione.chat: (try? JSONDecoder().decode([ChatMessage].self, from: d)) != nil
            case Migrazione.conversazioni: (try? JSONDecoder().decode(ArchivioConversazioni.self, from: d)) != nil
            case Migrazione.gestione: Gestione.leggibile(d)
            case Migrazione.lavori: ArchivioLavori.leggibile(d)
            case RulesStore.mio: (try? JSONDecoder().decode(LibroRegole.self, from: d)) != nil
            default: (try? JSONSerialization.jsonObject(with: d)) != nil
            }
        }
        return m
    }

    /// Col telefono pieno il diario non si riesce nemmeno a scrivere: il motivo resta qui e si dice lo stesso.
    private static var preparato: Migrazione.Diario?

    /// All'apertura, prima di leggere i dati. Se per questa versione e' gia' fatto costa la lettura di un file.
    static func prepara() {
        let m = migrazione
        m.completa()   // chat vecchie tolte a meta'
        if let d = m.diario, d.fase != .riserva { if d.rimandati { m.riprovaDoppioni() }; return }
        if m.diario == nil { Inclusi.azzera() }   // il pacchetto e' nuovo: si giudica da capo
        // le preferenze di iOS stanno insieme alle nostre: nella copia non danno fastidio
        preparato = m.prepara(preferenze: try? PropertyListSerialization.data(fromPropertyList: UserDefaults.standard.dictionaryRepresentation(), format: .binary, options: 0))
    }

    static var daFare: Bool { migrazione.diario.map { $0.fase != .fatta || $0.detto != $0.chiave && !$0.nuova } ?? true }

    // MARK: dati persi

    /// L'elenco dei canali manca o e' rovinato, scoperto leggendolo (anche fra un aggiornamento e l'altro).
    static func recupera() -> Bool { migrazione.recupera() }
    static func rovinato(_ nome: String) { migrazione.rovinato(nome) }
    static var daNonSvuotare: Bool { migrazione.daNonSvuotare }

    /// Per Impostazioni > Spazio e pulizia. problema != nil = c'e' da scegliere.
    static var persi: (problema: String?, rimedio: Migrazione.Rimedio?) {
        let m = migrazione
        return (m.diario?.persi?.cosa, m.rimedio)
    }

    /// L'utente ha scelto: rimette i dati della copia, o va avanti con quelli di adesso. Poi l'aggiornamento riparte da dove era.
    static func scegli(rimetti: Bool, _ store: AppStore) -> String {
        let m = migrazione
        if rimetti {
            guard let r = m.rimedio else { return "Non trovo piu' una copia buona." }
            store.save(); ChatStore.shared.save()   // da parte va quello che si vede adesso
            guard m.rimetti() else { return "Non ci sono riuscito. I dati di adesso sono da parte in \(Cartella.inFile), la copia c'e' ancora: libera un po' di spazio e riprova." }
            if r.file.contains(Migrazione.database) { store.riprendiDallaCopia() }
            ChatStore.shared.riprendiDallaCopia(r.file)
            if r.file.contains(Migrazione.gestione) { Gestione.shared.riprendiDallaCopia() }
            if r.file.contains(RulesStore.mio) { RulesStore.shared.riprendiDallaCopia() }
            if r.file.contains(Migrazione.lavori) { LavoriStore.shared.riprendiDallaCopia() }
            store.log("Spazio", "rimessi \(r.cose) dalla copia del \(r.data)")
        } else if !m.accetta() { return "Non riesco a scrivere sul telefono: libera un po' di spazio e riprova." }
        riprepara()
        return rimetti ? "Fatto. Quello che c'era prima e' in \(Cartella.inFile)." : "Va bene, vado avanti cosi'."
    }

    // MARK: pulizia grande

    static var grande: Migrazione.Grande? { migrazione.diario?.grande }
    static func segna(_ cambia: (inout Migrazione.Grande) -> Void) {
        let m = migrazione
        guard var d = m.diario, var g = d.grande else { return }
        cambia(&g)
        d.grande = g
        try? m.scrivi(d)
    }

    /// Ad app aperta: se la preparazione ha appena tolto le chat, si rilegge quello che resta.
    private static func riprepara() {
        let prima = grande?.chat == true
        prepara()
        guard !prima, grande?.chat == true else { return }
        LavoriStore.shared.togliChiusi()
        ChatStore.shared.ricomincia()
    }

    /// "Pulisci tutto, tieni solo Google e canali", chiesto da te. nil = partita.
    static func rifai(_ store: AppStore) -> String? {
        store.save(); ChatStore.shared.save(); ChatStore.shared.salvaConversazioni()
        let m = migrazione
        if let p = m.diario?.persi { return "Prima c'e' da sistemare questo: \(p.cosa). Scegli in Impostazioni > Spazio e pulizia." }
        guard m.rifaiGrande() else { return "Non riesco a scrivere sul telefono: libera un po' di spazio e riprova." }
        riprepara()
        return nil
    }

    static func modelliVecchi(_ p: StorageCleaner) -> [String] { migrazione.modelliVecchi(p) }

    /// Il modello di questa versione (quello dentro l'app, se no quello scaricato) e' intero, si apre e scrive? nil = adesso non si puo' provare.
    static func provaModello() async -> Bool? {
        if let m = ModelloIncluso.presente {
            let intero = await Task.detached(priority: .utility) {
                m.file.allSatisfy { (try? BaseModel.impronta(ModelloIncluso.cartella.appendingPathComponent($0.nome))) == $0.sha }
            }.value
            Inclusi.segna(m.chiave, rovinato: !intero)
            if intero { return await MLXEngine.shared.provaIncluso() }
        }
        let sul = Set(ModelTier.allCases.filter(Livelli.scaricato))
        guard !sul.isEmpty else { return nil }
        let t = SceltaModello.abituale(sulTelefono: sul, aMano: Livelli.aMano.flatMap { sul.contains($0) ? $0 : nil }, nostro: nil, bloccato: Guardia.stato.bloccato != nil)
        return sul.contains(t) ? await MLXEngine.shared.prova(Livelli.dirScaricato(t), t, pesi: nil) : nil
    }
    /// Provato: l'app usa quello, non un modello importato prima.
    static func usaModelloGiusto(vecchi: [String]) {
        let u = UserDefaults.standard, scelto = u.string(forKey: MLXEngine.chiaveScelta) ?? ""
        if scelto.hasPrefix("local:"), vecchi.contains(StorageCleaner.documenti + "/Models/" + scelto.dropFirst(6)) { u.removeObject(forKey: MLXEngine.chiaveScelta) }
        if grande?.file == true { u.removeObject(forKey: ModelloIncluso.chiaveSpento) }
    }
    /// Cartelle scaricate che il modello dentro l'app sostituisce del tutto.
    static var superati: Set<String> {
        guard let m = ModelloIncluso.presente, !Inclusi.rovinato(m.chiave), m.tipo == .base || m.immagini else { return [] }
        return [Livelli.dirScaricato(m.livello).lastPathComponent]
    }

    // MARK: cio' che e' dentro l'app

    struct Doppioni {
        /// Copie scaricate identiche a quelle dentro l'app, che sono intere e funzionano.
        var sicuri: [String: String] = [:]
        var rimandati = false
    }

    /// Rilegge e prova la voce e il modello dentro l'app, solo se ce n'e' anche una copia scaricata.
    static func prova() async -> Doppioni {
        var out = Doppioni()
        guard migrazione.diario?.fase == .pulizia else { return out }
        let supporto = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        func copie(_ cartella: String, _ file: [String], _ nome: String) -> [String: String] {
            var c: [String: String] = [:]
            for f in file where FileManager.default.fileExists(atPath: supporto.appendingPathComponent(cartella + "/" + f).path) { c[StorageCleaner.supporto + "/" + cartella + "/" + f] = nome }
            return c
        }
        /// intera: le impronte tornano; va: si carica e lavora (nil = adesso non si puo' provare).
        func aggiungi(_ c: [String: String], _ chiave: String, intera: Bool, va: () async -> Bool?) async {
            Inclusi.segna(chiave, rovinato: !intera)
            guard intera, let ok = await va() else { out.rimandati = out.rimandati || intera; return }
            if ok { out.sicuri.merge(c) { a, _ in a } } else { AppStore.diary("Aggiornamento: la copia scaricata resta, quella dentro l'app non parte") }
        }
        if VoiceModelStore.inclusaIntera {
            let c = copie("Voce/supertonic-3", VoiceModelStore.files.flatMap { [$0.path, $0.path + ".parte"] }, "Voce scaricata prima")
            if !c.isEmpty {
                let intera = await Task.detached(priority: .utility) { VoiceModelStore.inclusaBuona() }.value
                await aggiungi(c, VoiceModelStore.chiaveInclusa, intera: intera) {
                    await MLXEngine.shared.cediAl3D()   // la voce vuole 800 MB: l'AI fuori dalla memoria, e nessuno la ricarica intanto
                    let ok = await SupertonicEngine.provaInclusa()
                    await MLXEngine.shared.fine3D()
                    return ok
                }
            }
        }
        if let m = ModelloIncluso.presente, m.tipo == .base {   // uno nostro non e' il doppione di niente
            // solo i file proprio uguali a quelli di dentro
            let uguali = Set(m.file.map { $0.nome + $0.sha })
            let file = BigModel.pezzi(m.livello).filter { uguali.contains($0.nome + $0.sha) }.flatMap { [$0.nome, "." + $0.nome + ".parte"] }
            let c = copie("ModelloBase/" + BigModel.cartella(m.livello), file, "Modello \(m.livello.rawValue) scaricato prima")
            if !c.isEmpty {
                let intero = await Task.detached(priority: .utility) {
                    m.file.allSatisfy { (try? BaseModel.impronta(ModelloIncluso.cartella.appendingPathComponent($0.nome))) == $0.sha }
                }.value
                await aggiungi(c, m.chiave, intera: intero) { await MLXEngine.shared.provaIncluso() }
            }
        }
        return out
    }

    // MARK: alla fine

    static func finisci(_ p: StorageCleaner, _ doppioni: Doppioni, modelloRotto: Bool = false, _ store: AppStore) {
        let m = migrazione
        func accessi() -> [String: String] {
            var a = ["Client ID": UserDefaults.standard.string(forKey: "googleClientId") ?? ""]
            for c in store.channels { a["accesso di \(c.title)"] = Keychain.load(c.id).map { "\($0.refreshToken.hashValue)" } ?? "no" }
            return a
        }
        guard var d = m.diario ?? preparato else { return }
        // mai fatto un canale: l'elenco vuoto non era ancora stato scritto
        if store.channels.isEmpty, store.projects.isEmpty, !FileManager.default.fileExists(atPath: store.docs.appendingPathComponent(Migrazione.database).path), !m.daNonSvuotare { store.save() }
        if d.fase == .pulizia {
            d = m.pulisci(p, rimandati: doppioni.rimandati, modelloRotto: modelloRotto, altro: accessi) {
                guard p.stato.databaseLetto else { return }
                let u = UserDefaults.standard
                for k in StorageCleaner.chiaviMorte(Array(u.dictionaryRepresentation().keys), canali: Set(store.channels.map(\.id.uuidString))) { u.removeObject(forKey: k) }
            } ?? d
            if d.fase == .fatta { for c in store.channels { store.curaMemoria(c.id) } }   // le lezioni salvate prima del curatore
            if d.fase == .fatta { store.togliRiferimenti() }
            if !d.tolti.isEmpty { store.log("Spazio", "tolte \(d.tolti.count) cose vecchie (\(Pulizia.leggibile(d.byte)))") }
            Task { await MLXEngine.shared.unload() }   // se stava usando la copia tolta, si riapre quella dentro l'app
        }
        racconta(d, m, store)
    }

    private static func racconta(_ d: Migrazione.Diario, _ m: Migrazione, _ store: AppStore) {
        let chat = ChatStore.shared, chiave = d.chiave
        guard d.detto != chiave, !d.nuova else { return }
        // dopo la ripartenza da zero in chat c'e' gia' il suo messaggio, e ne basta uno
        let gliela = d.problema == nil && d.rimesso == nil && d.mezzo != true && d.grande?.detta != false && RipartenzaApp.raccontata(d.versione)
        // il messaggio della pulizia grande c'e' gia': si completa quello, cosi' non finisce sopra a una domanda che aspetta il tuo si'
        let gia = chat.messages.firstIndex { $0.id == d.messaggio }
        if gliela {
            let senza = store.channels.filter { $0.isConnected && Keychain.load($0.id) == nil }.map(\.title)
            if !senza.isEmpty { RipartenzaApp.aggiungi("Da ricollegare a YouTube (Canali > Collega): \(senza.joined(separator: ", ")).") }
        } else if gia == nil || d.grande?.detta == false {
            var c = Migrazione.Conto(canali: store.channels.count, video: store.projects.count, messaggi: chat.messages.count, lezioni: store.channels.reduce(0) { $0 + $1.lessons.count })
            c.daRicollegare = store.channels.filter { $0.isConnected && Keychain.load($0.id) == nil }.map(\.title)
            c.dentro = [VoiceModelStore.usaInclusa ? "la voce naturale" : nil, ModelloIncluso.attivo.map { "il modello \($0.nome)" }].compactMap { $0 }
            c.rimedio = m.rimedio
            c.domande = chat.domandeInAttesa
            c.lavori = LavoriStore.shared.lavori.filter(\.aperto).count
            let testo = Migrazione.messaggio(d, c, leggibile: Pulizia.leggibile)
            if let gia, !testo.isEmpty { chat.messages[gia].text = testo; chat.save() } else if !testo.isEmpty {
                chat.messages.append(ChatMessage(id: d.messaggio, fromUser: false, text: testo, conversazione: nil))
                chat.save()
            }
        }
        var d = d
        d.detto = chiave
        if d.fase == .fatta { d.grande?.detta = true }
        d.messaggio = UUID()
        try? m.scrivi(d)
    }
}
