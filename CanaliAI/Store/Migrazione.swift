import Foundation

/// Il passaggio da una versione dell'app a quella nuova, una volta per versione. Solo file: si prova da solo (tools/prove/aggiornamento).
///
/// 1. `prepara`, all'apertura e prima che l'app legga o scriva i suoi dati: copia di riserva di canali, chat, regole, esempi,
///    lezioni e impostazioni, riletta e confrontata byte per byte.
/// 2. `pulisci`, appena l'app e' libera: toglie quello che StorageCleaner dice (avanzi, e doppioni di cio' che e' dentro l'app)
///    e controlla che tutto il resto sia rimasto com'era.
///
/// A che punto si e' sta in Application Support/aggiornamento.json. Se l'app si chiude in mezzo, la volta dopo si riparte da li'.
/// Se qualcosa non torna non si cancella niente e il motivo va in `problema`.
struct Migrazione {
    /// Si alza se cambiano i passi qui sotto.
    static let numero = 1

    struct Tolto: Codable, Equatable, Sendable { var percorso: String; var byte: Int64 }
    struct Diario: Codable, Equatable, Sendable {
        enum Fase: String, Codable, Sendable { case riserva, pulizia, fatta }
        var versione: String
        var fase = Fase.riserva
        /// Cartella della copia, dentro Riserva.
        var riserva: String?
        /// Quello che si stava per togliere: serve a fare i conti anche dopo un'interruzione.
        var previsti: [Tolto] = []
        var byte: Int64 = 0
        var problema: String?
        /// Il prossimo messaggio in chat: ha gia' il suo numero, cosi' non arriva due volte.
        var messaggio = UUID()
        /// Quello che si e' gia' detto in chat: il problema, o "ok".
        var detto: String?
        /// App appena installata: niente da raccontare.
        var nuova = false
        /// Doppioni che non si e' riusciti a provare: si riprova alla prossima apertura, senza un altro messaggio.
        var rimandati = false
        var tolti: [Tolto] = []
    }

    let documenti: URL, supporto: URL
    let versione: String
    /// Un file nostro si legge con i formati di questa versione?
    var leggibile: (String, Data) -> Bool = { _, d in (try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed)) != nil }
    var libero: () -> Int64? = { nil }
    /// Ogni punto in cui l'app potrebbe chiudersi (serve alle prove).
    var passo: @Sendable (String) -> Void = { _ in }
    private var fm: FileManager { .default }

    init(documenti: URL, supporto: URL, versione: String) {
        self.documenti = documenti; self.supporto = supporto; self.versione = versione
    }

    private var file: URL { supporto.appendingPathComponent(StorageCleaner.aggiornamento) }
    private var riserve: URL { supporto.appendingPathComponent(StorageCleaner.riserva, isDirectory: true) }

    /// Quello di questa versione; nil = e' ancora da cominciare.
    var diario: Diario? {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Diario.self, from: $0) }.flatMap { $0.versione == versione ? $0 : nil }
    }
    func scrivi(_ d: Diario) throws {
        try fm.createDirectory(at: supporto, withIntermediateDirectories: true)
        passo("diario \(d.fase.rawValue)")
        try JSONEncoder().encode(d).write(to: file, options: .atomic)
        passo("dopo diario \(d.fase.rawValue)")
    }

    // MARK: 1. copia di riserva

    private struct Copiato: Codable { var nome: String; var byte: Int; var crc: UInt32 }
    private struct Elenco: Codable { var versione: String; var quando: Date; var file: [Copiato] }
    /// Scritti per il Mac o rifatti di continuo: non sono dati tuoi.
    private static let nonServono: Set<String> = ["canaliai-app-stato.json", "canaliai-pc-stato.json", "canaliai-richiesta.json", "canaliai-setup.applied.json", "canaliai-log.txt"]
    static let database = "canaliai.json", impostazioni = "impostazioni.plist"

    private func daCopiare() -> [URL] {
        let nomi = ((try? fm.contentsOfDirectory(atPath: documenti.path)) ?? []).filter {
            $0.hasPrefix("canaliai") && ($0.hasSuffix(".json") || $0.hasSuffix(".jsonl")) && !Self.nonServono.contains($0)
        }
        return nomi.sorted().map { documenti.appendingPathComponent($0) } + [supporto.appendingPathComponent("fatti.json")].filter { fm.fileExists(atPath: $0.path) }
    }

    /// `preferenze`: le impostazioni dell'app come plist. Restituisce il diario da seguire; non lancia mai errori: finiscono in `problema`.
    @discardableResult
    func prepara(preferenze: Data?) -> Diario {
        var d = diario ?? Diario(versione: versione)
        guard d.fase == .riserva else { return d }
        do {
            let file = daCopiare()
            let accessi = !((try? fm.contentsOfDirectory(atPath: supporto.appendingPathComponent("tokens").path)) ?? []).isEmpty
            let video = !((try? fm.contentsOfDirectory(atPath: documenti.appendingPathComponent("Videos").path)) ?? []).isEmpty
            if file.isEmpty, !accessi, !video {
                d.fase = .fatta; d.nuova = true; d.detto = "ok"
                try scrivi(d)
                return d
            }
            var guai: [String] = [], tutti: [(String, Data)] = []
            for u in file {
                guard let c = try? Data(contentsOf: u) else { guai.append("non riesco a leggere \(u.lastPathComponent)"); continue }
                // "canaliai-chat.rotta.json", "canaliai-rotto.json": originali rovinati gia' messi da parte
                if u.pathExtension == "json", !u.lastPathComponent.contains("rott"), !leggibile(u.lastPathComponent, c) { guai.append("\(u.lastPathComponent) e' rovinato") }
                tutti.append((u.lastPathComponent, c))
            }
            if accessi || video, !file.contains(where: { $0.lastPathComponent == Self.database }) { guai.append("manca l'elenco dei canali") }
            if let preferenze { tutti.append((Self.impostazioni, preferenze)) }
            let peso = tutti.reduce(Int64(0)) { $0 + Int64($1.1.count) }
            if let l = libero(), l < peso + 20_000_000 { throw Guaio("sul telefono non c'e' posto per la copia di riserva") }
            d.riserva = try copia(tutti)
            d.problema = guai.isEmpty ? nil : guai.joined(separator: ", ")
            // coi dati illeggibili la copia si tiene, ma ci si ferma qui: niente pulizia
            d.fase = guai.isEmpty ? .pulizia : .riserva
            try scrivi(d)
            toglieVecchie(tranne: d.riserva)
        } catch {
            d.fase = .riserva
            d.problema = (error as? Guaio)?.testo ?? "la copia di riserva non e' riuscita (\(error.localizedDescription))"
            try? scrivi(d)
        }
        return d
    }

    private struct Guaio: Error { let testo: String; init(_ t: String) { testo = t } }

    /// Prima in una cartella provvisoria; il nome vero arriva solo quando ogni file e' stato riletto ed e' uguale.
    private func copia(_ tutti: [(String, Data)]) throws -> String {
        let elenco = tutti.map { Copiato(nome: $0.0, byte: $0.1.count, crc: Self.crc($0.1)) }
        // l'app si era chiusa subito dopo averla fatta: se e' di questi stessi file, va bene quella
        for n in complete() where riservaBuona(n, versione: versione, uguale: elenco) { return n }
        let prova = riserve.appendingPathComponent(".in-corso", isDirectory: true)
        try? fm.removeItem(at: prova)
        try fm.createDirectory(at: prova, withIntermediateDirectories: true)
        for (n, d) in tutti {
            passo("copia \(n)")
            let u = prova.appendingPathComponent(n)
            try d.write(to: u)
            guard try Data(contentsOf: u) == d else { throw Guaio("la copia di riserva di \(n) non e' uguale all'originale") }
        }
        passo("elenco")
        try JSONEncoder().encode(Elenco(versione: versione, quando: Date(), file: elenco)).write(to: prova.appendingPathComponent("elenco.json"))
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        let nome = f.string(from: Date())
        passo("rinomina")
        try fm.moveItem(at: prova, to: riserve.appendingPathComponent(nome, isDirectory: true))
        passo("dopo rinomina")
        guard riservaBuona(nome, versione: versione, uguale: elenco) else { throw Guaio("la copia di riserva non si rilegge") }
        return nome
    }

    /// Dalla piu' recente.
    private func complete() -> [String] {
        ((try? fm.contentsOfDirectory(atPath: riserve.path)) ?? []).filter { !$0.hasPrefix(".") }.sorted(by: >)
    }

    private func riservaBuona(_ nome: String, versione v: String, uguale: [Copiato]? = nil) -> Bool {
        let c = riserve.appendingPathComponent(nome, isDirectory: true)
        guard let e = (try? Data(contentsOf: c.appendingPathComponent("elenco.json"))).flatMap({ try? JSONDecoder().decode(Elenco.self, from: $0) }), e.versione == v else { return false }
        if let uguale, uguale.map(\.nome) != e.file.map(\.nome) || uguale.map(\.crc) != e.file.map(\.crc) { return false }
        return e.file.allSatisfy { f in (try? Data(contentsOf: c.appendingPathComponent(f.nome))).map { $0.count == f.byte && Self.crc($0) == f.crc } ?? false }
    }

    /// Restano le ultime due: quella nuova e quella dell'aggiornamento prima.
    private func toglieVecchie(tranne tieni: String?) {
        for n in complete().filter({ $0 != tieni }).dropFirst(1) where n.range(of: #"^\d{8}-\d{6}-\d{3}$"#, options: .regularExpression) != nil {
            passo("togli riserva")
            try? fm.removeItem(at: riserve.appendingPathComponent(n))
        }
    }

    // MARK: 2. pulizia

    /// Da chiamare con l'app ferma e tutto in un colpo solo: nessun altro deve scrivere nel frattempo.
    /// - altro: cose che non stanno in questi file (accessi nel Portachiavi, Client ID): si confrontano prima e dopo.
    /// - inoltre: pulizie che non riguardano i file (preferenze morte), fatte prima dell'ultimo controllo.
    /// - rimandati: c'e' un doppione che non si e' riusciti a provare.
    func pulisci(_ p: StorageCleaner, rimandati: Bool = false, altro: () -> [String: String] = { [:] }, inoltre: () -> Void = {}) -> Diario? {
        guard var d = diario, d.fase == .pulizia else { return diario }
        func fermo(_ perche: String, rifai: Bool = false) -> Diario {
            d.problema = perche
            if rifai { d.fase = .riserva; d.riserva = nil }
            try? scrivi(d)
            return d
        }
        guard let r = d.riserva, riservaBuona(r, versione: versione) else { return fermo("la copia di riserva non si legge piu'", rifai: true) }
        guard p.stato.databaseLetto else { return fermo("non riesco a leggere l'elenco dei canali") }

        var p = p
        p.passo = passo
        let via = p.inventario().filter { $0.classe == .avanzo }.map { Tolto(percorso: $0.percorso, byte: $0.byte) }
        // si uniscono a quelli della volta scorsa: quelli gia' andati contano lo stesso
        d.previsti = d.previsti.filter { v in !via.contains { $0.percorso == v.percorso } } + via
        let nomi = Set(via.map(\.percorso))
        d.rimandati = rimandati
        let prima = segni(p, senza: nomi), primaAltro = altro()
        do { try scrivi(d) } catch { d.problema = "non riesco a scrivere sul telefono (\(error.localizedDescription))"; return d }
        _ = p.togliAvanzi()
        inoltre()
        let dopo = segni(p, senza: nomi), dopoAltro = altro()
        let cambiati = prima.filter { dopo[$0.key] != $0.value }.keys.sorted() + primaAltro.filter { dopoAltro[$0.key] != $0.value }.keys.sorted()
        d.tolti = d.previsti.filter { p.percorsoVero($0.percorso) == nil }
        d.byte = d.tolti.reduce(0) { $0 + $1.byte }
        d.problema = cambiati.isEmpty ? nil : "dopo la pulizia non ritrovo com'era: \(cambiati.prefix(3).joined(separator: ", "))"
        d.fase = .fatta
        do { try scrivi(d) } catch { d.fase = .pulizia; d.problema = "non riesco a scrivere sul telefono (\(error.localizedDescription))" }
        return d
    }

    /// Doppioni rimandati: si torna alla pulizia, il messaggio in chat resta quello gia' dato.
    func riprovaDoppioni() {
        guard var d = diario, d.fase == .fatta, d.rimandati else { return }
        d.fase = .pulizia; d.rimandati = false; d.previsti = []
        try? scrivi(d)
    }

    /// Nome, peso e data di tutto quello che resta; per i file piccoli anche il contenuto.
    private func segni(_ p: StorageCleaner, senza: Set<String>) -> [String: String] {
        var out: [String: String] = [:]
        func guarda(_ path: String, _ nome: String) {
            guard !senza.contains(nome), ![StorageCleaner.riserva, StorageCleaner.aggiornamento].map({ StorageCleaner.supporto + "/" + $0 }).contains(nome),
                  let a = try? fm.attributesOfItem(atPath: path) else { return }
            switch a[.type] as? FileAttributeType {
            case .typeDirectory?: for n in (try? fm.contentsOfDirectory(atPath: path)) ?? [] { guarda(path + "/" + n, nome + "/" + n) }
            case .typeRegular?:
                let n = (a[.size] as? NSNumber)?.int64Value ?? 0
                let c = n < 8_000_000 ? (try? Data(contentsOf: URL(fileURLWithPath: path))).map(Self.crc) ?? 0 : 0
                out[nome] = "\(n) \((a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0) \(c)"
            default: out[nome] = "collegamento"
            }
        }
        // le cache le svuota iOS quando vuole: li' non c'e' niente da difendere
        for r in [StorageCleaner.documenti, StorageCleaner.supporto] { if let u = p.radici[r] { guarda(u.path, r) } }
        // il registro e il segno dell'AI al lavoro cambiano in ogni momento
        for n in [StorageCleaner.documenti + "/canaliai-log.txt", StorageCleaner.supporto + "/ai-al-lavoro.json"] { out[n] = nil }
        return out
    }

    // MARK: attrezzi

    private static let tavola: [UInt32] = (0..<256).map { i in (0..<8).reduce(UInt32(i)) { c, _ in c & 1 == 1 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 } }
    /// Per accorgersi di una copia rovinata, non per sicurezza.
    static func crc(_ d: Data) -> UInt32 {
        ~d.withUnsafeBytes { b in b.reduce(UInt32.max) { tavola[Int(($0 ^ UInt32($1)) & 0xFF)] ^ ($0 >> 8) } }
    }

    // MARK: messaggio

    struct Conto: Sendable {
        var canali = 0, video = 0, messaggi = 0, lezioni = 0
        /// Canali collegati a YouTube di cui manca l'accesso.
        var daRicollegare: [String] = []
        /// Cosa c'e' dentro l'app adesso ("la voce naturale").
        var dentro: [String] = []
    }

    static func messaggio(_ d: Diario, _ c: Conto, leggibile: (Int64) -> String) -> String {
        func n(_ q: Int, _ uno: String, _ tanti: String) -> String? { q == 0 ? nil : q == 1 ? "1 \(uno)" : "\(q) \(tanti)" }
        func elenco(_ v: [String]) -> String { v.count < 2 ? v.joined() : v.dropLast().joined(separator: ", ") + " e " + v.last! }
        let cose = [n(c.canali, "canale", "canali"), n(c.video, "video", "video"), n(c.messaggi, "messaggio della chat", "messaggi della chat"),
                    n(c.lezioni, "cosa imparata", "cose imparate")].compactMap { $0 }
        var r = ["App aggiornata."]
        if !cose.isEmpty { r.append("Ho tenuto \(elenco(cose)), piu' accessi, regole e impostazioni.") }
        if !c.dentro.isEmpty { r.append("Dentro l'app adesso c'e' \(elenco(c.dentro)): non serve scaricar\(c.dentro.count == 1 ? "la" : "li").") }
        if let p = d.problema {
            r.append((d.fase == .fatta ? "Attenzione: " : "Non ho cancellato niente: ") + p + (d.riserva == nil ? "." : ". Ho una copia di riserva di canali e chat."))
        } else if d.byte > 0 { r.append("Ho tolto \(d.tolti.count == 1 ? "1 cosa vecchia" : "\(d.tolti.count) cose vecchie") e liberato \(leggibile(d.byte)).") } else { r.append("Non c'era niente di vecchio da togliere.") }
        if d.rimandati { r.append("Una copia doppia la tolgo piu' avanti, quando riesco a provare quella nuova.") }
        if !c.daRicollegare.isEmpty { r.append("Da ricollegare a YouTube (Canali > Collega): \(elenco(c.daRicollegare)).") }
        return r.joined(separator: " ")
    }
}
