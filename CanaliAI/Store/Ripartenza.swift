import Foundation

/// La ripartenza da zero: UNA volta sola, al primo avvio della versione che la porta, prima che l'app legga i suoi dati. Solo file: si prova da
/// sola (tools/prove/aggiornamento). Chi la collega all'app e' RipartenzaApp.swift.
///
/// Se ne vanno: chat, code, allegati, cose imparate, tutti i video col loro materiale, bozze, copie di riserva, cache, modelli vecchi.
/// Restano: i canali con le istruzioni, gli orari e i soli titoli dei video gia' usciti (per non rifarli), le regole, gli accessi, le impostazioni e i modelli che questa versione usa.
/// Su YouTube non si tocca niente: qui non c'e' nemmeno una chiamata di rete.
///
/// 1. l'elenco dei canali si deve leggere. Se no non si cancella niente, si dice e si riprova alla prossima apertura;
/// 2. si scrive in Application Support/ripartenza.json cosa si sta per fare: se l'app si chiude a meta', la volta dopo si finisce;
/// 3. l'elenco nuovo (canali puliti) si scrive in un colpo solo e si rilegge, poi si cancella, poi c'e' un solo messaggio in chat;
/// 4. "fatta" si segna in due posti: basta uno dei due per non rifarla mai piu', anche se l'altro si perde.
struct Ripartenza {
    /// Si alza SOLO per chiedere un'altra ripartenza totale a tutti: non c'entra con la versione dell'app.
    static let numero = 1
    static let nomeFile = "ripartenza.json", chiaveFatta = "ripartenza.fatta"

    struct Diario: Codable, Equatable, Sendable {
        enum Fase: String, Codable, Sendable { case aspetta, cancello, fatta }
        var numero = Ripartenza.numero
        /// La versione dell'app che l'ha fatta (vedi Aggiornamento.versione).
        var versione: String
        var fase = Fase.cancello
        var quando = Date()
        var messaggio = UUID()
        /// Video che si stavano caricando su YouTube: restano finche' non hanno finito.
        var salvi: [UUID] = []
        var messaggi = 0, video = 0, lezioni = 0, canali = 0
        /// Quello che si stava per togliere: serve a fare i conti anche dopo un'interruzione.
        var previsti: [Migrazione.Tolto] = []
        var byte: Int64 = 0
        /// Cose nostre che iOS non ha lasciato togliere, e cose che non conosciamo e quindi non tocchiamo.
        var rimaste = 0, sconosciute = 0
        /// Perche' non si e' potuta fare.
        var perche: String?
        /// Gia' detto in chat.
        var detto = false
    }
    enum Esito: Equatable { case niente, nuova, ferma(Diario), fatta(Diario) }

    /// Le cartelle dell'app e il modo sicuro di raggiungerle: mai fuori, mai attraverso un collegamento (StorageCleaner.percorsoVero).
    let cartelle: StorageCleaner
    let migrazione: Migrazione
    /// Video che si stanno caricando adesso (hanno una sessione di YouTube aperta).
    var inSalita: (UUID) -> Bool = { _ in false }
    /// Cartelle di ModelloBase che questa versione usa -> peso giusto di ogni file. Un file prende il suo nome solo dopo il controllo
    /// dell'impronta, quindi se il peso torna e' quello giusto e non si riscarica.
    var modelli: [String: [String: Int64]] = [:]
    var adattatori: Set<String> = []
    /// Il segno di riserva, fuori dai file (preferenze di iOS).
    var segnata: () -> Bool = { false }
    var segna: () -> Void = {}
    /// Preferenze che erano code o cose imparate.
    var preferenze: () -> Void = {}
    /// Il file della chat con un messaggio solo.
    var chat: (UUID, String) -> Data? = { _, _ in nil }
    var leggibile: (Int64) -> String = { "\($0) byte" }
    /// Ogni punto in cui l'app potrebbe chiudersi (serve alle prove).
    var passo: @Sendable (String) -> Void = { _ in }
    private var fm: FileManager { .default }
    private typealias C = StorageCleaner

    init(cartelle: StorageCleaner, migrazione: Migrazione) { self.cartelle = cartelle; self.migrazione = migrazione }

    private var file: URL { migrazione.supporto.appendingPathComponent(Self.nomeFile) }
    private var database: URL { migrazione.documenti.appendingPathComponent(Migrazione.database) }
    /// nil = mai cominciata, o non si legge.
    var diario: Diario? { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Diario.self, from: $0) } }
    @discardableResult func scrivi(_ d: Diario) -> Bool {
        passo("diario \(d.fase.rawValue)")
        do {
            try fm.createDirectory(at: migrazione.supporto, withIntermediateDirectories: true)
            try JSONEncoder().encode(d).write(to: file, options: .atomic)
        } catch { return false }
        passo("dopo diario \(d.fase.rawValue)")
        return true
    }
    /// Mai due volte: basta un segno solo. Un diario che c'e' ma non si legge vale come fatta: nel dubbio non si cancella.
    var fatta: Bool {
        if segnata() { return true }
        guard fm.fileExists(atPath: file.path) else { return false }
        return diario.map { $0.fase == .fatta && $0.numero >= Self.numero } ?? true
    }

    // MARK: una volta sola

    /// All'apertura, prima che chiunque legga o scriva i dati.
    func esegui() -> Esito {
        guard !fatta else { return .niente }
        let prima = diario.flatMap { $0.numero == Self.numero ? $0 : nil }
        if prima?.fase != .cancello, migrazione.maiUsata {
            _ = scrivi(Diario(versione: migrazione.versione, fase: .fatta, detto: true))
            segna()
            return .nuova
        }
        if let no = impedimento(ripresa: prima?.fase == .cancello) { return ferma(prima, no) }
        guard let vecchio = try? Data(contentsOf: database) else { return ferma(prima, "non riesco a leggere l'elenco dei canali") }
        let dati = Archivio.leggi(vecchio).dati

        var d: Diario
        if let p = prima, p.fase == .cancello { d = p } else {
            d = Diario(versione: migrazione.versione)
            d.salvi = dati.projects.filter(finisceDiCaricare).map(\.id)
            d.messaggi = contaMessaggi()
            d.video = dati.projects.count - d.salvi.count
            d.lezioni = dati.channels.reduce(0) { $0 + $1.lessons.count }
        }
        d.perche = nil
        let salvi = dati.projects.filter { d.salvi.contains($0.id) }
        let via = daTogliere(salvi)
        // vale il peso della prima volta: ripresa a meta', di una cartella puo' esserne rimasto un pezzo
        d.previsti += via.filter { v in !d.previsti.contains { $0.percorso == v.percorso } }
        d.canali = dati.channels.count
        // col telefono pieno prima si fa posto: le cache si rifanno da sole
        if !scrivi(d) {
            togli(via.filter { $0.percorso.hasPrefix(C.cache + "/") })
            guard scrivi(d) else { return ferma(prima, "sul telefono non c'e' posto nemmeno per cominciare") }
        }

        // i canali prima di tutto: finche' l'elenco nuovo non e' scritto e riletto non si cancella altro
        let nuovo = Archivio(channels: dati.channels.map { Self.pulito($0, video: dati.projects, salvi: Set(d.salvi)) }, projects: salvi)
        guard let n = try? JSONEncoder().encode(nuovo), scriviRiletto(n, database), Archivio.leggibile(n) else { return ferma(d, "non riesco a riscrivere l'elenco dei canali") }

        togli(via)
        passo("preferenze")
        preferenze()

        let restano = d.previsti.filter { c in esisteAncora(c.percorso) }
        d.byte = d.previsti.filter { v in !restano.contains(v) }.reduce(0) { $0 + $1.byte }
        d.rimaste = restano.count
        d.sconosciute = sconosciute().count
        d.fase = .fatta
        if let t = chat(d.messaggio, messaggio(d)) { d.detto = scriviRiletto(t, migrazione.documenti.appendingPathComponent(Migrazione.chat)) }
        d.previsti = []
        _ = scrivi(d)
        segna()      // anche se il diario non si e' scritto: quello che fai da adesso in poi non si tocca
        passo("segnata")
        return .fatta(d)
    }

    /// Si riprova alla prossima apertura; quello che si era gia' contato resta.
    private func ferma(_ prima: Diario?, _ perche: String) -> Esito {
        var d = prima ?? Diario(versione: migrazione.versione, fase: .aspetta)
        if d.perche != perche { d.detto = false; d.messaggio = UUID() }
        d.perche = perche
        if d != prima { _ = scrivi(d) }
        return .ferma(d)
    }
    private func impedimento(ripresa: Bool) -> String? {
        if cartelle.percorsoVero(C.documenti) == nil || cartelle.percorsoVero(C.supporto) == nil { return "la cartella dell'app non e' una cartella normale" }
        // Riscrivendo un collegamento si toccherebbe un file fuori dall'app
        if fm.fileExists(atPath: database.path), cartelle.percorsoVero(C.documenti + "/" + Migrazione.database) == nil { return "l'elenco dei canali e' un collegamento a un altro file" }
        return migrazione.canaliInDubbio(ripresa: ripresa)
    }

    /// Si sta caricando proprio adesso, o e' appena arrivato e mancano ancora copertina e sottotitoli. Uno fermato da te no.
    private func finisceDiCaricare(_ p: VideoProject) -> Bool {
        if p.youtubeVideoId != nil { return !(p.daFinire ?? []).isEmpty }
        guard p.tenuto != true, let f = p.videoFile, cartelle.percorsoVero(C.documenti + "/Videos/" + f) != nil else { return false }
        return p.status == .uploading || p.status == .rendered && inSalita(p.id)
    }

    /// Il canale come l'hai voluto tu, senza quello che ha imparato o programmato l'app.
    static func pulito(_ c: Channel, video: [VideoProject], salvi: Set<UUID>, adesso: Date = Date()) -> Channel {
        var c = c
        c.lessons = []; c.quaderno = nil
        c.plan = nil; c.piano = nil
        c.esperimento = nil; c.esperimentiFatti = nil; c.cercate = nil
        if let p = c.istruzioni?.prova, !salvi.contains(p) {
            c.istruzioni?.prova = nil
            if c.istruzioni?.passo == .giudizio { c.istruzioni?.passo = .prova }
        }
        c.istruzioni?.messaggio = nil
        // i video programmati restano su YouTube: i loro giorni sono occupati
        let date = video.filter { $0.channelId == c.id && $0.youtubeVideoId != nil && !salvi.contains($0.id) }.compactMap(\.publishAt)
        let fissate = Set((c.usciteFissate ?? []) + date).filter { $0 > adesso }.sorted()
        c.usciteFissate = fissate.isEmpty ? nil : fissate
        for p in video where p.channelId == c.id && !salvi.contains(p.id) { ricorda(p, in: &c) }
        return c
    }

    /// Del video tolto resta solo il titolo, e solo se e' su YouTube (online o programmato). Una riga per titolo, i piu' recenti in fondo.
    static func ricorda(_ p: VideoProject, in c: inout Channel) {
        guard p.youtubeVideoId != nil || p.status == .uploaded else { return }
        let intero = p.youtubeTitle.isEmpty ? p.topic : p.youtubeTitle
        let t = String(intero.split(whereSeparator: \.isWhitespace).filter { !$0.hasPrefix("#") }.joined(separator: " ").prefix(120))
        guard !t.isEmpty, !(c.titoliUsciti ?? []).contains(where: { $0.caseInsensitiveCompare(t) == .orderedSame }) else { return }
        c.titoliUsciti = Array(((c.titoliUsciti ?? []) + [t]).suffix(500))
    }

    // MARK: cosa

    /// Dati nostri che restano. Le regole sono parole tue; permessi e impostazioni anche; lo stato del Mac lo riscrive lui.
    static let restanoDocumenti: Set<String> = [Migrazione.database, "canaliai-regole-mie.json", "canaliai-regole.json", "canaliai-permessi.json", "canaliai-setup.json",
                                                "canaliai-pc-stato.json", "canaliai-app-stato.json", "canaliai-app-vita.json"]
    /// Cartelle nostre in Documents: dentro si toglie tutto, tranne `tenuti`.
    static let cartelleDocumenti: Set<String> = ["Videos", "Giri", "Esempi", "Canali", "Canali nuovi", "Studio", "Soggetti creati", "Oggetti creati", "Models", "Adattatori", "lavori-mac", "Inbox", "huggingface"]
    static let restanoSupporto: Set<String> = [nomeFile, "tokens", "diario-calore.json", "ai-al-lavoro.json"]

    /// Percorsi che servono ancora, piu' quelli sotto. Dei video in caricamento restano file, scheda, copertine e lingue.
    private func tenuti(_ salvi: [VideoProject]) -> Set<String> {
        var t: Set<String> = ["mac.json", "scena", "atti/scena", "atti/stato.json"].reduce(into: []) { $0.insert(C.documenti + "/lavori-mac/" + $1) }
        t.formUnion(adattatori.map { C.documenti + "/Adattatori/" + $0 })
        for p in salvi {
            t.formUnion(Self.cartelle(di: p))
            for v in cartelle.nomi(C.documenti + "/Videos") where v.hasPrefix(p.id.uuidString) || v == p.videoFile || v == p.thumbnailFile { t.insert(C.documenti + "/Videos/" + v) }
            let testo = (try? JSONEncoder().encode(p)).map { String(decoding: $0, as: UTF8.self) } ?? ""
            for f in cartelle.nomi(C.documenti + "/Esempi") where testo.contains(f) { t.insert(C.documenti + "/Esempi/" + f) }
            let proposte = (p.copertina?.proposte ?? []).flatMap { [$0.file, $0.verticale].compactMap { $0 } }, audio = (p.traduzioni ?? []).compactMap(\.audio)
            t.formUnion((proposte + audio).map { C.documenti + "/" + $0 })
            t.formUnion(neiCanali(p))
        }
        return t
    }
    /// Scheda e lavoro di un video.
    static func cartelle(di p: VideoProject) -> [String] { [C.documenti + "/Giri/" + p.id.uuidString, C.cache + "/LavoroVideo/" + p.id.uuidString] }

    /// Copertine, sottotitoli e altre lingue di un video: Canali/<canale>/copertine/<video>, Canali/<canale>/lingue/<video>.
    func neiCanali(_ p: VideoProject) -> [String] {
        guard let n = p.cartella, !n.isEmpty else { return [] }
        return cartelle.nomi(C.documenti + "/Canali").flatMap { c in
            ["", "/copertine", "/lingue"].map { C.documenti + "/Canali/" + c + $0 + "/" + n }
        }.filter { cartelle.percorsoVero($0) != nil }
    }

    /// Quello che se ne va, un livello alla volta: dove dentro c'e' qualcosa che serve si scende e si toglie il resto.
    func daTogliere(_ salvi: [VideoProject]) -> [Migrazione.Tolto] {
        let t = tenuti(salvi)
        var via: [String] = []
        func pota(_ p: String) {
            for n in cartelle.nomi(p) {
                let q = p + "/" + n
                if t.contains(q) { continue }
                if t.contains(where: { $0.hasPrefix(q + "/") }) { pota(q) } else { via.append(q) }
            }
        }
        for n in cartelle.nomi(C.documenti) {
            let p = C.documenti + "/" + n
            if Self.restanoDocumenti.contains(n) { continue }
            if Self.cartelleDocumenti.contains(n) { pota(p) } else if n.hasPrefix("canaliai") || n == "battito.txt" || n.lowercased().hasSuffix(".canaliai") { via.append(p) }
        }
        for n in cartelle.nomi(C.supporto) {
            let p = C.supporto + "/" + n
            switch n {
            case C.riserva, C.aggiornamento, "fatti.json": via.append(p)
            case "insieme": pota(p)
            case "Voce": via += cartelle.nomi(p).filter { $0 != "supertonic-3" }.map { p + "/" + $0 }
            case "ModelloBase":
                for m in cartelle.nomi(p) {
                    guard let giusti = modelli[m] else { via.append(p + "/" + m); continue }
                    // nome giusto ma peso sbagliato: e' di un'altra versione, e l'app lo prenderebbe per buono da finire
                    via += giusti.filter { f, byte in cartelle.percorsoVero(p + "/" + m + "/" + f) != nil && cartelle.misura(p + "/" + m + "/" + f).byte != byte }.keys.sorted().map { p + "/" + m + "/" + $0 }
                }
            default: break
            }
        }
        for n in cartelle.nomi(C.cache) {
            let p = C.cache + "/" + n
            // memoria di iOS e del browser: ci sono anche i tuoi accessi
            if n == cartelle.stato.bundle || n.hasPrefix("com.apple") || n.hasPrefix("Cache.db") || ["WebKit", "fsCachedData"].contains(n) || cartelle.percorsoVero(p + "/Cache.db") != nil { continue }
            if n == "LavoroVideo" { pota(p); continue }
            // il modello di base scaricato dalle prime versioni si riusa: non si riscarica per niente
            let base = p + "/hub/models--mlx-community--Qwen3.5-2B-4bit"
            if n == "huggingface", !cartelle.stato.basePronto, cartelle.percorsoVero(base) != nil {
                via += cartelle.nomi(p).filter { $0 != "hub" }.map { p + "/" + $0 } + cartelle.nomi(p + "/hub").map { p + "/hub/" + $0 }.filter { $0 != base }
            } else { via.append(p) }
        }
        // un collegamento non si segue e non si tocca
        return via.filter { cartelle.percorsoVero($0) != nil }.map { .init(percorso: $0, byte: cartelle.misura($0).byte) }
    }

    /// Roba in Documents che l'app non ha scritto: non la togliamo noi, si vede in Spazio e pulizia.
    private func sconosciute() -> [String] {
        cartelle.nomi(C.documenti).filter { !$0.hasPrefix(".") && !$0.hasPrefix("canaliai") && !Self.cartelleDocumenti.contains($0) }
    }

    /// Preferenze che erano code, lavori a meta' o cose imparate. I caricamenti aperti li sistema Sottofondo, tenendo i video rimasti.
    static func chiaviVecchie(_ chiavi: [String]) -> [String] {
        let code: Set<String> = ["macStudio.aperti", "lavoroDaPulire", "chatAperta", "tastoInCorso", "autopilota.aperto", "usbRequest", "studio.aspetto", "modelloInclusoSpento",
                                 "testiApprovati", "chatLetture", "adattatoreErrore",
                                 "modelloBaseVoluto"]      // uno scaricamento messo in pausa: il modello che serve torna a scaricarsi da solo, col Wi-Fi
        return chiavi.filter { code.contains($0) || $0.hasPrefix("trending-") || $0.hasPrefix("monetizza-") }.sorted()
    }

    // MARK: attrezzi

    private func togli(_ v: [Migrazione.Tolto]) {
        for x in v {
            passo("togli " + x.percorso)
            guard let u = cartelle.percorsoVero(x.percorso), u.path != file.path, u.path != database.path else { continue }
            try? fm.removeItem(at: u)
        }
    }
    private func esisteAncora(_ p: String) -> Bool { cartelle.percorsoVero(p) != nil }
    private func contaMessaggi() -> Int {
        ((try? Data(contentsOf: migrazione.documenti.appendingPathComponent(Migrazione.chat))).flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [Any])?.count ?? 0
    }
    private func scriviRiletto(_ d: Data, _ u: URL) -> Bool {
        passo("scrivi " + u.lastPathComponent)
        do { try d.write(to: u, options: .atomic); return try Data(contentsOf: u) == d } catch { return false }
    }

    // MARK: messaggio

    func messaggio(_ d: Diario) -> String {
        func n(_ q: Int, _ uno: String, _ tanti: String) -> String? { q == 0 ? nil : q == 1 ? "1 \(uno)" : "\(q) \(tanti)" }
        func elenco(_ v: [String]) -> String { v.count < 2 ? v.joined() : v.dropLast().joined(separator: ", ") + " e " + v.last! }
        if let p = d.perche {
            return "Non ho cancellato niente: \(p). La ripartenza da zero la faccio alla prossima apertura, appena i canali si leggono. Allora se ne va anche quello che fai adesso."
        }
        let via = [n(d.messaggi, "messaggio", "messaggi"), n(d.video, "video", "video"), n(d.lezioni, "cosa imparata", "cose imparate")].compactMap { $0 }
        var r = ["App aggiornata e ripartita da zero.",
                 "Ho tolto \(via.isEmpty ? "" : elenco(via) + ", piu' ")code, bozze, libreria, copie, cache e modelli vecchi" + (d.byte > 0 ? ": \(leggibile(d.byte)) liberati." : ".")]
        r.append("Ho tenuto \(d.canali == 0 ? "" : (d.canali == 1 ? "1 canale con le sue" : "\(d.canali) canali con le loro") + " istruzioni, regole e orari, ")gli accessi, il collegamento col Mac, le impostazioni e i modelli che uso adesso.")
        r.append("Su YouTube non ho toccato niente, nemmeno i video programmati. Dei video gia' usciti tengo solo i titoli, per non rifare gli stessi argomenti.")
        if !d.salvi.isEmpty { r.append(d.salvi.count == 1 ? "1 video si stava caricando: lo finisco e poi lo tolgo dal telefono." : "\(d.salvi.count) video si stavano caricando: li finisco e poi li tolgo dal telefono.") }
        if d.rimaste > 0 { r.append("\(d.rimaste == 1 ? "1 cosa vecchia non si e' lasciata" : "\(d.rimaste) cose vecchie non si sono lasciate") togliere: \(d.rimaste == 1 ? "la" : "le") trovi in Impostazioni > Spazio e pulizia.") }
        if d.sconosciute > 0 { r.append("\(d.sconosciute == 1 ? "1 file che non ho scritto io l'ho lasciato" : "\(d.sconosciute) file che non ho scritto io li ho lasciati") in Impostazioni > Spazio e pulizia: scegli tu.") }
        return r.joined(separator: " ")
    }

    // MARK: i video che si stavano caricando

    enum Destino: Equatable { case aspetta, carica, completa, togli, scorda }
    /// Cosa fare adesso di un video rimasto. `scorda`: resta sul telefono come un video normale, perche' nel frattempo l'hai preso in mano tu.
    static func destino(_ p: VideoProject?, da: Date, adesso: Date = Date()) -> Destino {
        guard let p else { return .scorda }
        // YouTube tiene aperto un caricamento per qualche giorno: dopo non e' piu' "quello di allora"
        let recente = adesso.timeIntervalSince(da) < 6 * 86_400
        // gia' online: copertina e sottotitoli si aspettano, ma non per sempre (canale scollegato)
        if p.youtubeVideoId != nil { return recente && !(p.daFinire ?? []).isEmpty ? .completa : p.status == .uploaded ? .togli : .aspetta }
        if p.status == .uploading { return .aspetta }
        guard p.status == .rendered, p.tenuto != true, p.videoFile != nil, recente else { return .scorda }
        return .carica
    }
}
