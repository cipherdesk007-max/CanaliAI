import Foundation

/// Una cosa che occupa spazio. `percorso` parte dalla cartella dell'app: "Documents/Videos/….mp4".
struct VoceSpazio: Identifiable, Hashable, Sendable {
    enum Classe: Sendable {
        /// Serve all'app o e' una cosa tua importante: qui non si toglie.
        case necessario
        /// Avanzo nostro, sicuramente inutile: si toglie da solo.
        case avanzo
        /// Si toglie solo se lo dici tu.
        case chiedi
    }
    enum Gruppo: String, CaseIterable, Sendable { case modelli, voce, video, foto, canali, mac, dati, avanzi, altro }
    var percorso: String
    var classe: Classe
    var gruppo: Gruppo
    var nome: String
    var nota = ""
    var byte: Int64 = 0
    /// Da mettere al sicuro contro una cancellazione mentre qualcuno ci scrive.
    var modificata: Date = .distantPast
    var id: String { percorso }
}

/// Quello che l'app sa e i file non dicono.
struct StatoPulizia: Sendable {
    /// Il database e' stato letto: senza, ogni video sembrerebbe senza padrone.
    var databaseLetto = false
    /// Nomi dei file in Videos citati dai progetti.
    var video: Set<String> = []
    /// Progetti nella scheda Video: tutto quello che comincia col loro numero e' roba loro (miniature, lingue, sottotitoli…).
    var progetti: Set<String> = []
    /// Fra quelli, i video gia' su YouTube da qualche giorno: nome del file -> titolo.
    var pubblicati: [String: String] = [:]
    /// Foto della chat, della coda e dei video ancora citate ("Esempi/….jpg"); nil = la chat non si legge.
    var foto: Set<String>?
    /// Cartelle dei canali di adesso, piu' quelle dove i video tengono ancora copertine e audio (canale che ha cambiato nome).
    var canali: Set<String> = []
    /// Modello importato in uso.
    var modelloInUso: String?
    /// Uno per ogni modello che impara.
    var adattatoriInUso: Set<String> = []
    /// Cartelle dei modelli scaricati dall'app (in ModelloBase).
    var modelliApp: [String: String] = [:]
    var basePronto = false
    /// File scaricati che adesso sono, identici e gia' provati, dentro l'app: percorso -> nome. Vale solo in ModelloBase e Voce.
    var doppioni: [String: String] = [:]
    /// File di un modello che l'app conosce ma non usa (la rete 3D non scelta): percorso -> nome. Vale solo in ModelloBase.
    var superflui: [String: String] = [:]
    var bundle = "com.canaliai.app"
    /// La pulizia grande ("tieni solo Google e canali", vedi Migrazione): anche le cose vecchie che di solito si chiedono si tolgono da sole.
    enum Grande: Sendable {
        case no
        /// Solo i modelli vecchi, rimasti dalla volta scorsa perche' quello giusto non si era potuto provare.
        case modelli
        case tutto
    }
    var grande = Grande.no
    /// Il modello di questa versione e' intero e si e' aperto: solo allora i vecchi si possono togliere da soli.
    var modelloBuono = false
    /// Cartelle di ModelloBase che l'app non apre piu', perche' quel modello e' dentro l'app.
    var superati: Set<String> = []
    /// In `modelli` si tolgono solo questi: quello che hai aggiunto dopo non e' vecchio.
    var modelliVecchi: Set<String> = []
    /// Progetti gia' pubblicati su YouTube, e i loro file video (nome -> titolo) anche se sono di oggi.
    var finiti: Set<String> = []
    var suYouTube: [String: String] = [:]
}

/// L'adattatore che stava dentro l'app fino alla versione di prima, imparato da esempi non scritti dall'utente, e quelli che il Mac ha
/// ricavato da lui. Non si usano piu' e la pulizia li toglie; quelli senza questi segni (importati a mano, o del programma nuovo) non si toccano.
enum AdattatoreVecchio {
    /// Impronta dei suoi pesi.
    static let impronta = "ffc7e9fb23ac55f2"

    /// `scheda`: canaliai.json. Il programma del Mac di prima ci scriveva sempre "iniziale", quello nuovo ci scrive "origine": "utente".
    static func e(_ scheda: Data) -> Bool {
        guard let j = (try? JSONSerialization.jsonObject(with: scheda)) as? [String: Any], j["origine"] as? String != "utente" else { return false }
        return j["id"] as? String == impronta || j["iniziale"] != nil
    }
    static func e(in cartella: URL) -> Bool {
        if let d = try? Data(contentsOf: cartella.appendingPathComponent("canaliai.json")), (try? JSONSerialization.jsonObject(with: d)) != nil { return e(d) }
        return pesi(cartella.appendingPathComponent("adapters.safetensors"))
    }

    /// Senza scheda (per esempio importati a mano due file sciolti) si riconoscono i pesi: misura del file e 16 byte nel mezzo.
    static let misura = 31298512, segno: [UInt8] = [0x86, 0x38, 0x05, 0x38, 0x0a, 0xb9, 0xd5, 0x39, 0x8c, 0x3a, 0x28, 0xb8, 0x86, 0xba, 0x15, 0xba]
    private static func pesi(_ u: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: u) else { return false }
        defer { try? h.close() }
        guard let n = try? h.seekToEnd(), n == UInt64(misura), (try? h.seek(toOffset: 16_000_000)) != nil, let d = try? h.read(upToCount: 16) else { return false }
        return [UInt8](d) == segno
    }
}

/// L'inventario di tutto quello che l'app (di oggi e delle versioni vecchie) ha scritto, e l'unico posto che cancella.
/// Regole fisse: guarda solo Documents, Library/Application Support e Library/Caches dell'app; non segue i collegamenti
/// (dentro LiveContainer tmp e' un collegamento a una cartella condivisa con altre app: non si tocca mai); prima di
/// cancellare rifa' l'inventario; quello che non conosce non lo toglie senza chiedere.
struct StorageCleaner: Sendable {
    /// Si alza quando la lista degli avanzi cambia: la pulizia automatica si fa una volta per numero.
    static let versione = 4

    /// Vedi Migrazione.swift.
    static let riserva = "Riserva", aggiornamento = "aggiornamento.json"
    static let documenti = "Documents", supporto = "Library/Application Support", cache = "Library/Caches"
    let radici: [String: URL]
    var stato: StatoPulizia
    var adesso = Date()
    /// Un attimo prima di togliere ogni cosa (serve alle prove).
    var passo: (@Sendable (String) -> Void)?
    private var fm: FileManager { .default }

    init(documenti: URL, supporto: URL, cache: URL, stato: StatoPulizia) {
        radici = [Self.documenti: documenti, Self.supporto: supporto, Self.cache: cache]
        self.stato = stato
    }

    // MARK: file nostri

    /// Quanto vale un file nostro. `prezioso`: si copia prima di ogni aggiornamento e, se si rovina, si mette da parte, si dice e si puo' rimettere.
    /// `copiato`: si copia soltanto. `resta`: non si cancella, ma non si copia (accessi, file per il Mac, cose rifatte di continuo).
    enum Cura: Sendable { case prezioso, copiato, resta }
    /// L'UNICO elenco dei dati che non si cancellano mai: lo usano la pulizia, la copia di riserva e il recupero (Migrazione).
    /// Il piano sta nei canali (canaliai.json). In ordine d'importanza.
    static let protetti: [(dove: String, nome: String, cosa: String, cura: Cura)] = [
        (documenti, "canaliai.json", "Canali, copioni, piano e statistiche", .prezioso),
        (documenti, "canaliai-chat.json", "Chat", .prezioso),
        (documenti, "canaliai-conversazioni.json", "Conversazioni e messaggi in attesa", .prezioso),
        (documenti, "canaliai-gestione.json", "Domande aperte e modifiche da confermare", .prezioso),
        (documenti, "canaliai-lavori.json", "Lavori su YouTube", .prezioso),
        (documenti, "canaliai-regole.json", "Le tue regole", .prezioso),
        (documenti, "canaliai-regole-mie.json", "Le tue regole", .prezioso),
        (documenti, "canaliai-abilita.json", "Cosa ha imparato la tua AI", .prezioso),
        (documenti, "canaliai-sapere.json", "Strumenti gratis e problemi risolti", .prezioso),
        (documenti, "canaliai-permessi.json", "Cosa puo' fare la tua AI", .prezioso),
        (documenti, "canaliai-esempi.json", "I tuoi esempi fatti bene", .prezioso),
        (documenti, "canaliai-esempi-tolti.json", "Gli esempi che hai tolto", .prezioso),
        (documenti, "canaliai-training.jsonl", "Esempi per l'addestramento", .copiato),
        (documenti, "canaliai-training.json", "Esempi per l'addestramento (controllo)", .copiato),
        (documenti, "canaliai-setup.json", "Impostazioni dal Mac", .copiato),
        (documenti, "Canali nuovi", "Foto e copertine dei canali nuovi", .resta),
        (documenti, "canaliai-richiesta.json", "Richiesta per il Mac", .resta),
        (documenti, "canaliai-app-stato.json", "Stato per il Mac", .resta),
        (documenti, "canaliai-app-vita.json", "Stato per il Mac", .resta),
        (documenti, "canaliai-pc-stato.json", "Stato del Mac", .resta),
        (documenti, "canaliai-log.txt", "Registro", .resta),
        (supporto, "fatti.json", "Fatti gia' controllati, per quando manca la rete", .copiato),
        (supporto, "diario-calore.json", "Diario del calore", .copiato),
        (supporto, "insieme", "Video che telefono e Mac stanno finendo", .resta),
        (supporto, "tokens", "Accessi a YouTube", .resta),
        (supporto, riserva, "Copia di riserva dell'ultimo aggiornamento", .resta),
        (supporto, aggiornamento, "Diario dell'aggiornamento", .resta),
        (supporto, "ai-al-lavoro.json", "Segno dell'AI al lavoro", .resta),
        (supporto, "ripartenza.json", "Segno della ripartenza gia' fatta", .resta),
    ]
    static func protetto(_ dove: String, _ nome: String) -> String? {
        if let p = protetti.first(where: { $0.dove == dove && $0.nome == nome }) { return p.cosa }
        return dove == documenti && dellApp(nome) ? daParte(nome) ? "Dati da recuperare" : "Dati dell'app" : nil
    }
    /// Copia di un file rovinato, messa da parte da Migrazione.
    static func daParte(_ n: String) -> Bool { n.hasPrefix("canaliai") && n.contains("rott") }
    /// Chat vecchie messe da parte: con la pulizia grande vanno via come le altre.
    static func chatDaParte(_ n: String) -> Bool { daParte(n) && ["canaliai-chat.", "canaliai-conversazioni."].contains(where: n.hasPrefix) }
    static func nomi(_ dove: String, _ cura: Cura) -> [String] { protetti.filter { $0.dove == dove && $0.cura == cura }.map(\.nome) }
    private static let setupVecchio = "canaliai-setup.applied.json"
    /// I file "canaliai-….json" sono sempre nostri, anche se li aggiunge una versione che non e' in elenco.
    private static func dellApp(_ n: String) -> Bool {
        n != setupVecchio && (protetti.contains { $0.dove == documenti && $0.nome == n } || n.hasPrefix("canaliai") && [".json", ".jsonl"].contains(where: n.hasSuffix))
    }
    private static let uuid = #"^[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}"#
    private static func comincia(_ nome: String, _ modello: String) -> Bool { nome.range(of: modello, options: .regularExpression) != nil }
    /// Pezzi di un rendering interrotto: solo i nomi che scrive l'app.
    static func diRendering(_ nome: String) -> Bool { comincia(nome, uuid + #"\.(video\.mp4|caf|m4a|music\.tmp)$"#) }

    /// Preferenze lasciate dalle versioni vecchie: collegamento Wi-Fi col PC, server di casa, scelte di modelli che non ci sono piu'.
    static func chiaviMorte(_ chiavi: [String], canali: Set<String>) -> [String] {
        let morte: Set<String> = ["pcURL", "pcName", "pcCode", "lanURL", "lanKey", "lanModel", "mlxModel", "largeModel", "largeModelFailed", "largeModelTrying",
                                  "modelloGrandeVoluto", "modelloGrandeCellulare", "macStudio.testi", "macStudio.aperto"]
        return chiavi.filter { k in
            morte.contains(k) || k.hasPrefix("voceVelocita.")
                || k.hasPrefix("trending-") && comincia(String(k.dropFirst(9)), uuid + "$") && !canali.contains(String(k.dropFirst(9)))
        }.sorted()
    }

    // MARK: inventario

    func inventario() -> [VoceSpazio] {
        var v = documentiVoci() + supportoVoci() + cacheVoci()
        for i in v.indices {
            // un collegamento, o una cosa dentro un collegamento, non e' roba da toccare
            if v[i].classe == .chiedi, vecchia(v[i]) { v[i].classe = .avanzo }
            if v[i].classe != .necessario, percorsoVero(v[i].percorso) == nil { v[i].classe = .necessario; v[i].nota = "e' un collegamento: non lo tocco" }
            // qualcuno ci sta scrivendo adesso (importazione, copia dal Mac)
            if v[i].classe != .necessario, v[i].percorso.contains("/."), adesso.timeIntervalSince(v[i].modificata) < 600 { v[i].classe = .necessario; v[i].nota = "in uso adesso" }
        }
        return v.filter { $0.byte > 0 || $0.classe != .necessario }.sorted { ($0.byte, $1.percorso) > ($1.byte, $0.percorso) }
    }

    /// Nella pulizia grande: e' una cosa vecchia che l'app rifa' o non usa piu'? Un video mai pubblicato, una cartella di canale o un file
    /// che non conosciamo non lo e' mai.
    private func vecchia(_ v: VoceSpazio) -> Bool {
        guard stato.grande != .no else { return false }
        func in_(_ c: String) -> Bool { v.percorso.hasPrefix(c + "/") }
        let modello = in_(Self.documenti + "/Models") || in_(Self.documenti + "/Adattatori") || in_(Self.supporto + "/ModelloBase") || in_(Self.cache + "/huggingface")
            || v.percorso == Self.documenti + "/huggingface" || in_(Self.documenti) && v.percorso.lowercased().hasSuffix(".canaliai")
        if modello { return stato.modelloBuono && (stato.grande == .tutto || stato.modelliVecchi.contains(v.percorso)) }
        guard stato.grande == .tutto else { return false }
        if in_(Self.documenti + "/Videos") { return pubblicati[(v.percorso as NSString).lastPathComponent] != nil }
        return in_(Self.documenti + "/Giri") || in_(Self.documenti + "/Esempi") || in_(Self.documenti + "/Studio") || in_(Self.supporto + "/Voce") || in_(Self.cache)
            || in_(Self.documenti) && Self.chatDaParte(String(v.percorso.dropFirst(Self.documenti.count + 1)))
    }

    private var pubblicati: [String: String] { stato.grande == .tutto ? stato.suYouTube.merging(stato.pubblicati) { a, _ in a } : stato.pubblicati }

    /// Quello che si perderebbe per sempre: i file in Videos che non sono di nessun progetto.
    func sciolti() -> [VoceSpazio] {
        inventario().filter { $0.classe == .chiedi && $0.gruppo == .video && $0.percorso.hasPrefix(Self.documenti + "/Videos/") && stato.pubblicati[($0.percorso as NSString).lastPathComponent] == nil }
    }
    func peso(video id: Set<String>) -> Int64 {
        let v = Self.documenti + "/Videos", altri = [Self.documenti + "/Giri", Self.cache + "/LavoroVideo"]
        return nomi(v).filter { id.contains(String($0.prefix(36))) }.reduce(0) { $0 + misura(v + "/" + $1).byte } + altri.flatMap { a in id.map { a + "/" + $0 } }.reduce(0) { $0 + misura($1).byte }
    }

    func nomi(_ percorso: String) -> [String] {
        guard let u = percorsoVero(percorso) else { return [] }
        return ((try? fm.contentsOfDirectory(atPath: u.path)) ?? []).sorted()
    }

    /// `meno`: pezzi gia' contati a parte.
    private func voce(_ p: String, _ c: VoceSpazio.Classe, _ g: VoceSpazio.Gruppo, _ nome: String, _ nota: String = "", meno: [VoceSpazio] = []) -> VoceSpazio {
        let m = misura(p)
        return VoceSpazio(percorso: p, classe: c, gruppo: g, nome: nome, nota: nota, byte: max(0, m.byte - meno.reduce(0) { $0 + $1.byte }), modificata: m.quando)
    }
    private func eta(_ p: String) -> TimeInterval { adesso.timeIntervalSince(misura(p).quando) }

    private func documentiVoci() -> [VoceSpazio] {
        var out: [VoceSpazio] = []
        for n in nomi(Self.documenti) {
            let p = Self.documenti + "/" + n
            switch n {
            case Self.setupVecchio: out.append(voce(p, .avanzo, .avanzi, "Impostazioni del Mac gia' applicate"))
            case _ where stato.grande == .tutto && Self.chatDaParte(n): out.append(voce(p, .chiedi, .dati, "Chat vecchia", n))
            case _ where Self.protetto(Self.documenti, n) != nil: out.append(voce(p, .necessario, .dati, Self.protetto(Self.documenti, n)!, Self.daParte(n) ? n : ""))
            case "Videos": out += video(p)
            case "Giri":
                for f in nomi(p) {
                    let orfana = UUID(uuidString: f) != nil && stato.databaseLetto && !stato.progetti.contains(f) && eta(p + "/" + f) > 3600      // sotto l'ora puo' essere un copione che si sta scrivendo
                    out.append(voce(p + "/" + f, orfana ? .chiedi : .necessario, .video, orfana ? "Scheda di un video che non c'e' piu'" : f == "mancanti.txt" ? "Domande a cui manca un soggetto 3D" : "Scheda di un video spiegato", orfana ? f : f == "mancanti.txt" ? "" : "testi, fatti, figure e voce: vanno via col loro video"))
                }
            case "Models": out += modelli(p)
            case "Adattatori": out += adattatori(p)
            case "lavori-mac": out += lavori(p)
            case "Esempi":
                for f in nomi(p) {
                    let usata = stato.foto.map { $0.contains("Esempi/" + f) } ?? true
                    out.append(voce(p + "/" + f, usata ? .necessario : .chiedi, .foto, usata ? "Foto della chat" : "Foto non piu' nella chat", usata ? "" : f))
                }
            case "Canali":
                for f in nomi(p) {
                    let vivo = !stato.databaseLetto || stato.canali.contains(f)
                    out.append(voce(p + "/" + f, vivo ? .necessario : .chiedi, .canali, "Cartella di \(f)", vivo ? "memoria, studio, copertine, sottotitoli e altre lingue" : "il canale non c'e' piu', o ha cambiato nome"))
                }
            case "Studio":
                let fatti = stato.grande == .tutto ? studio(p + "/Video") : []
                out += fatti
                out.append(voce(p, .necessario, .video, "Studio dell'AI", "testi, fonti, fotogrammi e libreria: si guarda e si pulisce in Impostazioni > Agenti > Studio", meno: fatti))
            case "Soggetti creati", "Oggetti creati":
                // "In prova": figure e oggetti 3D dell'AI non ancora approvati. Se servono li rifa', ma costano minuti: si chiede
                let prova = nomi(p).contains("In prova") ? [voce(p + "/In prova", .chiedi, .altro, "Figure e oggetti 3D dell'AI non ancora approvati", "se servono ancora li rifaccio")] : []
                out += prova
                out.append(voce(p, .necessario, .dati, n == "Soggetti creati" ? "Soggetti 3D che hai approvato" : "Oggetti 3D per gli schemi", "li riuso nei prossimi video", meno: prova))
            case "Inbox": for f in nomi(p) { out.append(voce(p + "/" + f, .chiedi, .altro, f, "arrivato da un'altra app")) }
            case _ where n.lowercased().hasSuffix(".canaliai"): out.append(voce(p, .chiedi, .modelli, n, "pezzo di modello da importare"))
            default: out.append(sconosciuta(p, n))
            }
        }
        return out
    }

    /// Fotogrammi gia' guardati, e cartelle di video che non ci sono piu' (il nome finisce con le prime 8 lettere del video).
    private func studio(_ p: String) -> [VoceSpazio] {
        guard stato.databaseLetto else { return [] }
        let vivi = Set(stato.progetti.map { $0.prefix(8).lowercased() })
        return nomi(p).filter { !$0.hasPrefix(".") }.compactMap { f in
            let q = p + "/" + f, fine = String(f.suffix(9))
            if Self.comincia(fine, "^ [0-9a-f]{8}$"), !vivi.contains(String(fine.dropFirst())) { return voce(q, .chiedi, .video, "Appunti di un video che non c'e' piu'", f) }
            return esiste(q + "/fotogrammi") ? voce(q + "/fotogrammi", .chiedi, .video, "Fotogrammi gia' guardati", f) : nil
        }
    }

    private func sconosciuta(_ p: String, _ n: String) -> VoceSpazio {
        let m = haPesi(p) ? "contiene un modello: toglilo solo se sai che non ti serve" : "non l'ha scritto l'app, o non la riconosco"
        return voce(p, .chiedi, haPesi(p) ? .modelli : .altro, n, m)
    }

    private func video(_ p: String) -> [VoceSpazio] {
        nomi(p).map { f in
            let q = p + "/" + f
            if Self.diRendering(f) { return voce(q, .avanzo, .avanzi, "Pezzo di un video interrotto", f) }
            guard stato.databaseLetto else { return voce(q, .necessario, .video, f, "non riesco a leggere l'elenco dei video") }
            if let t = pubblicati[f] { return voce(q, .chiedi, .video, t, "gia' su YouTube: copione e statistiche restano nell'app") }
            if stato.video.contains(f) || stato.progetti.contains(String(f.prefix(36))) { return voce(q, .necessario, .video, f.hasSuffix(".mp4") ? "Video da pubblicare o recente" : "Miniatura e file del video") }
            return voce(q, .chiedi, .video, f, "non e' piu' nella scheda Video")
        }
    }

    private func modelli(_ p: String) -> [VoceSpazio] {
        nomi(p).map { f in
            let q = p + "/" + f
            if f.hasPrefix("."), f.hasSuffix("-download") {   // scaricato dal PC col Wi-Fi: quel collegamento non esiste piu'
                return haPesi(q) && esiste(q + "/config.json") ? voce(q, .chiedi, .modelli, "Modello preso dal PC", f) : voce(q, .avanzo, .avanzi, "Scaricamento a meta' dal vecchio collegamento col PC", f)
            }
            if f.hasPrefix("."), f.hasSuffix("-import") { return voce(q, .chiedi, .modelli, "Importazione a meta'", "se ti mancano ancora dei pezzi, tienila") }
            if f == stato.modelloInUso { return voce(q, .necessario, .modelli, f, "modello importato, in uso") }
            return voce(q, .chiedi, .modelli, f, f.lowercased().hasSuffix(".canaliai") ? "pezzo di modello da importare" : "modello importato, non in uso")
        }
    }

    private func adattatori(_ p: String) -> [VoceSpazio] {
        nomi(p).map { f in
            let q = p + "/" + f
            if f == ".importo", eta(q) > 86_400 { return voce(q, .avanzo, .avanzi, "Importazione interrotta") }
            if f.hasPrefix("."), f.hasSuffix("-usb"), eta(q) > 3 * 86_400 { return voce(q, .avanzo, .avanzi, "Copia interrotta dal Mac", f) }
            if f.hasPrefix("."), f.hasSuffix("-usb") || f == ".importo" { return voce(q, .necessario, .modelli, "Copia in corso") }
            if let u = percorsoVero(q), AdattatoreVecchio.e(in: u) { return voce(q, .avanzo, .avanzi, "Addestramento vecchio, fatto con esempi non tuoi", f) }
            return voce(q, stato.adattatoriInUso.contains(f) ? .necessario : .chiedi, .modelli, "Addestramento \(f)", stato.adattatoriInUso.contains(f) ? "in uso" : "non in uso: serve solo per tornare indietro")
        }
    }

    private func lavori(_ p: String) -> [VoceSpazio] {
        let via = nomi(p).compactMap { f -> VoceSpazio? in
            let nostro = f.hasPrefix(".tolto-") && Self.comincia(String(f.dropFirst(7)), Self.uuid + "$")
                || f.hasPrefix(".") && Self.comincia(String(f.dropFirst()), Self.uuid + "$") && eta(p + "/" + f) > 86_400
            return nostro ? voce(p + "/" + f, .avanzo, .avanzi, "Lavoro col Mac chiuso", f) : nil
        }
        return [voce(p, .necessario, .mac, "Lavori col Mac", meno: via)] + via
    }

    private func supportoVoci() -> [VoceSpazio] {
        var out: [VoceSpazio] = []
        for n in nomi(Self.supporto) {
            let p = Self.supporto + "/" + n
            switch n {
            case _ where Self.protetto(Self.supporto, n) != nil: out.append(voce(p, .necessario, .dati, Self.protetto(Self.supporto, n)!))
            case "ModelloBase":
                for f in nomi(p) {
                    let q = p + "/" + f
                    if stato.superati.contains(f), stato.modelloBuono, stato.grande != .no { out.append(voce(q, .chiedi, .modelli, "Modello scaricato prima", "adesso e' dentro l'app")); continue }
                    guard let nome = stato.modelliApp[f] else { out.append(voce(q, .chiedi, .modelli, f, "modello che l'app di adesso non usa")); continue }
                    var doppi = giaFiniti(q); doppi += copie(q, meno: doppi); doppi += copie(q, stato.superflui, "non e' quello scelto adesso", meno: doppi)
                    out.append(voce(q, .necessario, .modelli, nome, "si toglie in Intelligenza artificiale o in Chip e prestazioni", meno: doppi))
                    out += doppi
                }
            case "Voce":
                for f in nomi(p) {
                    let q = p + "/" + f
                    guard f == "supertonic-3" else { out.append(voce(q, .chiedi, .voce, f, "voce che l'app di adesso non usa")); continue }
                    var doppi = ["onnx", "voice_styles"].flatMap { giaFiniti(q + "/" + $0) }; doppi += copie(q, meno: doppi)
                    out.append(voce(q, .necessario, .voce, "Voce naturale", meno: doppi))
                    out += doppi
                }
            case _ where n.hasPrefix("com.apple"): out.append(voce(p, .necessario, .altro, "Dati di iOS"))
            default: out.append(sconosciuta(p, n))
            }
        }
        return out
    }

    /// I doppioni di questa cartella che ci sono davvero (`meno`: gia' contati).
    private func copie(_ p: String, _ quali: [String: String]? = nil, _ nota: String = "adesso e' dentro l'app", meno: [VoceSpazio]) -> [VoceSpazio] {
        (quali ?? stato.doppioni).filter { d in
            d.key.hasPrefix(p + "/") && esiste(d.key) && !meno.contains { $0.percorso == d.key }
        }.map { voce($0.key, .avanzo, .avanzi, $0.value, nota) }
    }

    /// File a meta' ("….parte") quando quello intero c'e' gia'. Senza quello intero e' un download da riprendere: resta.
    private func giaFiniti(_ p: String) -> [VoceSpazio] {
        nomi(p).filter { $0.hasSuffix(".parte") }.compactMap { f in
            let intero = String((f.hasPrefix(".") ? f.dropFirst() : f[...]).dropLast(6))
            return !intero.isEmpty && esiste(p + "/" + intero) ? voce(p + "/" + f, .avanzo, .avanzi, "Scaricamento gia' finito", intero) : nil
        }
    }

    private func cacheVoci() -> [VoceSpazio] {
        var out: [VoceSpazio] = []
        for n in nomi(Self.cache) {
            let p = Self.cache + "/" + n
            if n == "LavoroVideo" {
                for f in nomi(p) {
                    let serve = !stato.databaseLetto || stato.progetti.contains(f) && !stato.finiti.contains(f)
                    out.append(voce(p + "/" + f, serve ? .necessario : .chiedi, .video, serve ? "File di lavoro di un video non finito" : "File di lavoro gia' usati"))
                }
            } else if n == "fonti" { out.append(voce(p, stato.grande == .tutto ? .chiedi : .necessario, .dati, "Copie delle fonti lette", "hanno un limite: le vecchie si tolgono da sole")) }
            else if n == "huggingface" {
                for a in nomi(p) where a != "hub" { out.append(sconosciuta(p + "/" + a, a)) }
                for f in nomi(p + "/hub") { out.append(huggingFace(p + "/hub/" + f, f)) }
            } else if n == stato.bundle || n.hasPrefix("com.apple") || n.hasPrefix("Cache.db") || ["WebKit", "fsCachedData"].contains(n) || esiste(p + "/Cache.db") {
                out.append(voce(p, .necessario, .altro, "Memoria di iOS e del browser", "la svuota iOS quando serve"))
            } else { out.append(sconosciuta(p, n)) }
        }
        return out
    }

    /// La cache dove le prime versioni tenevano i modelli: ormai non la legge piu' nessuno, tranne il recupero del modello base.
    private func huggingFace(_ p: String, _ f: String) -> VoceSpazio {
        if f == ".locks" || f == "CACHEDIR.TAG" { return voce(p, .avanzo, .avanzi, "Segni della vecchia cache") }
        guard f.hasPrefix("models--") else { return sconosciuta(p, f) }
        let nome = f.dropFirst(8).components(separatedBy: "--").last ?? f
        if f == "models--mlx-community--Qwen3.5-2B-4bit", !stato.basePronto { return voce(p, .necessario, .modelli, nome, "lo riuso per non riscaricarlo") }
        return haPesi(p) ? voce(p, .chiedi, .modelli, nome, "copia delle prime versioni dell'app: adesso non si usa") : voce(p, .avanzo, .avanzi, "Scaricamento a meta' di \(nome)")
    }

    // MARK: guardare i file senza seguire i collegamenti

    private func tipo(_ u: URL) -> FileAttributeType? { (try? fm.attributesOfItem(atPath: u.path))?[.type] as? FileAttributeType }

    /// Il file vero di un percorso dell'inventario; nil = non c'e', esce dalle cartelle dell'app o passa per un collegamento.
    func percorsoVero(_ p: String) -> URL? {
        guard let r = radici.keys.first(where: { p == $0 || p.hasPrefix($0 + "/") }), var u = radici[r], tipo(u) == .typeDirectory else { return nil }
        let pezzi = p.dropFirst(r.count).split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        for (i, c) in pezzi.enumerated() {
            guard !c.isEmpty, c != ".", c != ".." else { return nil }
            u.appendPathComponent(String(c))
            let t = tipo(u)
            guard t == .typeDirectory || t == .typeRegular && i == pezzi.count - 1 else { return nil }
        }
        return u
    }
    private func esiste(_ p: String) -> Bool { percorsoVero(p) != nil }

    /// Peso e ultima modifica di tutto quello che c'e' dentro. I collegamenti contano zero.
    func misura(_ p: String) -> (byte: Int64, quando: Date) {
        guard let u = percorsoVero(p) else { return (0, .distantPast) }
        var byte: Int64 = 0, quando = Date.distantPast
        func guarda(_ path: String) {
            guard let a = try? fm.attributesOfItem(atPath: path) else { return }
            if let d = a[.modificationDate] as? Date { quando = max(quando, d) }
            if a[.type] as? FileAttributeType == .typeRegular { byte += (a[.size] as? NSNumber)?.int64Value ?? 0 }
            if a[.type] as? FileAttributeType == .typeDirectory { for n in (try? fm.contentsOfDirectory(atPath: path)) ?? [] { guarda(path + "/" + n) } }
        }
        guarda(u.path)
        return (byte, quando)
    }

    /// Ci sono i pesi di un modello? (nella cache di Hugging Face sono collegamenti col nome vero)
    private func haPesi(_ p: String) -> Bool {
        guard let u = percorsoVero(p) else { return false }
        func pesi(_ n: String) -> Bool { let l = n.lowercased(); return [".safetensors", ".gguf", ".onnx", ".bin"].contains(where: l.hasSuffix) }
        if pesi(u.lastPathComponent) { return true }
        func cerca(_ path: String, _ giu: Int) -> Bool {
            for n in (try? fm.contentsOfDirectory(atPath: path)) ?? [] {
                if pesi(n) { return true }
                if giu > 0, tipo(URL(fileURLWithPath: path + "/" + n)) == .typeDirectory, cerca(path + "/" + n, giu - 1) { return true }
            }
            return false
        }
        return cerca(u.path, 4)
    }

    // MARK: cancellare

    struct Esito: Equatable, Sendable { var tolte: [String] = []; var byte: Int64 = 0; var saltate: [String] = [] }

    /// Avanzi nostri: senza chiedere.
    func togliAvanzi() -> Esito { togli(Set(inventario().filter { $0.classe == .avanzo }.map(\.percorso)), confermate: false) }

    /// `confermate`: l'utente ha visto l'elenco e ha detto di si'. Si toglie solo quello che ADESSO e' ancora nella classe giusta.
    func togli(_ percorsi: Set<String>, confermate: Bool) -> Esito {
        var e = Esito()
        let ora = Dictionary(inventario().map { ($0.percorso, $0) }, uniquingKeysWith: { a, _ in a })
        for p in percorsi.sorted() {
            passo?("togli " + p)
            guard let v = ora[p], v.classe == .avanzo || confermate && v.classe == .chiedi, !Self.vietato(p),
                  let u = percorsoVero(p), (try? fm.removeItem(at: u)) != nil else { e.saltate.append(p); continue }
            e.tolte.append(p)
            e.byte += v.byte
        }
        return e
    }

    /// Ultimo controllo, indipendente dall'inventario.
    static func vietato(_ p: String) -> Bool {
        if [documenti, supporto, cache].contains(p) || p.hasPrefix(documenti + "/") && dellApp(String(p.dropFirst(documenti.count + 1))) && !chatDaParte(String(p.dropFirst(documenti.count + 1))) { return true }
        let cartelle = ["Videos", "Giri", "Models", "Adattatori", "Esempi", "Canali", "lavori-mac"].map { documenti + "/" + $0 } + ["ModelloBase", "Voce", "Voce/supertonic-3"].map { supporto + "/" + $0 }
        return cartelle.contains(p) || protetti.map { $0.dove + "/" + $0.nome }.contains { p == $0 || p.hasPrefix($0 + "/") }
    }
}
