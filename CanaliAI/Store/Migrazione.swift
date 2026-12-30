import Foundation

/// Il passaggio da una versione dell'app a quella nuova, una volta per versione. Solo file: si prova da solo (tools/prove/aggiornamento).
///
/// 1. `prepara`, all'apertura e prima che l'app legga o scriva i suoi dati: copia di riserva di canali, chat, regole, esempi,
///    lezioni e impostazioni, riletta e confrontata byte per byte.
/// 2. `pulisci`, appena l'app e' libera: toglie quello che StorageCleaner dice (avanzi, e doppioni di cio' che e' dentro l'app)
///    e controlla che tutto il resto sia rimasto com'era.
///
/// La pulizia grande ("tieni solo Google e canali", `Grande`) si fa una volta sola, con la prima versione che la conosce o quando la
/// chiedi tu: le chat vecchie se ne vanno in `prepara`, subito dopo la copia di riserva e prima che l'app le legga, cosi' quello che scrivi dopo
/// resta; i file vecchi in `pulisci`; le chat dentro le copie di riserva alla fine, quando tutto e' andato bene.
///
/// A che punto si e' sta in Application Support/aggiornamento.json. Se l'app si chiude in mezzo, la volta dopo si riparte da li'.
/// Se qualcosa non torna non si cancella niente e il motivo va in `problema`.
///
/// Dati persi (elenco dei canali o chat spariti, vuoti o rovinati): restano segnati in `persi`, anche se intanto l'app ha riscritto quei
/// file e anche alla versione dopo. La pulizia aspetta che si rimettano dalla copia (`rimetti`) o che l'utente dica di andare avanti (`accetta`).
/// Se dei canali non si salva niente e c'e' una copia buona, `recupera` la rimette subito, prima che l'app ne scriva uno vuoto.
struct Migrazione {
    /// Si alza se cambiano i passi qui sotto.
    static let numero = 2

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
        var persi: Persi?
        /// Quello che si e' rimesso dalla copia di riserva.
        var rimesso: Rimedio?
        /// L'utente va avanti senza i dati persi: quello che manca non si segnala piu'.
        var accettato: Bool?
        /// Successo dopo che l'aggiornamento era finito: non e' una novita' della versione.
        var mezzo: Bool?
        /// nil = la pulizia grande e' ancora da fare. Passa da una versione all'altra.
        var grande: Grande?
        /// Se era gia' finito, quello che succede adesso si racconta a parte.
        mutating func ricomincia() {
            guard fase == .fatta else { return }
            mezzo = true; nuova = false; previsti = []; tolti = []; byte = 0
        }
        /// La cosa da dire in chat adesso; se e' uguale a `detto` si e' gia' detta.
        var chiave: String { problema ?? rimesso.map { "rimesso \($0.quando.timeIntervalSince1970)" } ?? "ok" }
    }
    struct Grande: Codable, Equatable, Sendable {
        /// Messaggi vecchi tolti.
        var messaggi = 0
        /// Le chat vecchie non ci sono piu'.
        var chat = false
        /// Fino a questa copia di riserva dentro ci sono ancora le chat vecchie; nil = gia' tolte.
        var fino: String?
        /// I file vecchi sono ancora da togliere.
        var file = true
        /// Modelli vecchi che restano finche' quello giusto non si e' provato.
        var modelli: [String] = []
        /// Video mai pubblicati (progetti, e file in Videos senza progetto) che c'erano gia': li togli solo tu.
        var video: [String] = []
        var sciolti: [String] = []
        /// Hai risposto: cancellati o tenuti.
        var risposto = false
        /// Detto in chat.
        var detta = false
        /// Niente da fare: app nuova, o un diario che non si legge piu' (nel dubbio non si toglie niente).
        static let fatta = Grande(chat: true, file: false, risposto: true, detta: true)
    }
    struct Persi: Codable, Equatable, Sendable { var file: [String]; var cosa: String }
    /// File che si possono rimettere, dalla copia di quando.
    struct Rimedio: Codable, Equatable, Sendable {
        var file: [String], quando: Date, canali = 0
        /// "i canali e la chat"
        var cose: String {
            let v = file.map { [Migrazione.database: canali == 1 ? "1 canale" : canali > 1 ? "\(canali) canali" : "i video", Migrazione.chat: "la chat", Migrazione.conversazioni: "le conversazioni",
                                   Migrazione.gestione: "le modifiche da confermare", Migrazione.lavori: "i lavori su YouTube"][$0] ?? "le regole" }
            return v.count < 2 ? v.joined() : v.dropLast().joined(separator: ", ") + " e " + v.last!
        }
        var data: String {
            let f = DateFormatter()
            f.locale = Locale(identifier: "it_IT"); f.dateFormat = "d MMMM yyyy"
            return f.string(from: quando)
        }
    }

    let documenti: URL, supporto: URL
    let versione: String
    /// Un file nostro si legge con i formati di questa versione?
    var leggibile: (String, Data) -> Bool = { _, d in (try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed)) != nil }
    /// Quanti canali e video si salvano da un elenco rovinato.
    var salvabili: (Data) -> Int = { _ in 0 }
    /// Il file della chat con un solo messaggio, che ha gia' il suo numero, piu' le domande ancora aperte. Il secondo e' quanti messaggi
    /// c'erano, il terzo la chat di prima. Torna anche quanti se ne sono tolti.
    var chatNuova: (UUID, Int, Data?) -> (Data, tolti: Int) = { _, n, _ in (Data("[]".utf8), n) }
    /// I video mai pubblicati di un elenco.
    var maiPubblicati: (Data) -> [String] = { _ in [] }
    /// Domande e lavori senza quelli che parlavano delle chat vecchie; nil = resta com'e'.
    var senzaChat: (String, Data) -> Data? = { _, _ in nil }
    var libero: () -> Int64? = { nil }
    /// C'e' (o sta per esserci) la ripartenza da zero: la pulizia grande automatica non serve piu'. Quella chiesta da te si'.
    var senzaGrande = false
    /// Ogni punto in cui l'app potrebbe chiudersi (serve alle prove).
    var passo: @Sendable (String) -> Void = { _ in }
    private var fm: FileManager { .default }

    init(documenti: URL, supporto: URL, versione: String) {
        self.documenti = documenti; self.supporto = supporto; self.versione = versione
    }

    private var file: URL { supporto.appendingPathComponent(StorageCleaner.aggiornamento) }
    private var riserve: URL { supporto.appendingPathComponent(StorageCleaner.riserva, isDirectory: true) }

    /// Quello di questa versione; nil = e' ancora da cominciare.
    var diario: Diario? { ultimo.flatMap { $0.versione == versione ? $0 : nil } }
    private var ultimo: Diario? { (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Diario.self, from: $0) } }
    /// Una versione nuova comincia da capo, ma i dati persi restano persi.
    private var corrente: Diario {
        if let d = diario { return d }
        var d = Diario(versione: versione)
        if let u = ultimo {
            d.persi = u.persi; d.problema = u.persi?.cosa
            if u.detto != u.chiave { d.rimesso = u.rimesso }
            d.grande = u.grande
        } else if fm.fileExists(atPath: file.path) { d.grande = .fatta }
        if senzaGrande { d.grande = .fatta }
        return d
    }
    func scrivi(_ d: Diario) throws {
        try fm.createDirectory(at: supporto, withIntermediateDirectories: true)
        passo("diario \(d.fase.rawValue)")
        try JSONEncoder().encode(d).write(to: file, options: .atomic)
        passo("dopo diario \(d.fase.rawValue)")
    }

    // MARK: 1. copia di riserva

    private struct Copiato: Codable { var nome: String; var byte: Int; var crc: UInt32 }
    private struct Elenco: Codable {
        var versione: String; var quando: Date; var file: [Copiato]
        /// Copiati per non perdere niente, ma rovinati o svuotati: da qui non si rimettono.
        var guasti: [String]?
    }
    /// Scritti per il Mac o rifatti di continuo: non sono dati tuoi.
    static let nonServono = Set(StorageCleaner.nomi(StorageCleaner.documenti, .resta) + ["canaliai-setup.applied.json"])
    static let database = "canaliai.json", chat = "canaliai-chat.json", conversazioni = "canaliai-conversazioni.json", impostazioni = "impostazioni.plist"
    static let gestione = "canaliai-gestione.json", lavori = "canaliai-lavori.json"
    /// Gli altri si rifanno da soli. L'elenco e' quello di StorageCleaner.
    private static let preziosi = StorageCleaner.nomi(StorageCleaner.documenti, .prezioso)

    private func daCopiare() -> [URL] {
        let nomi = ((try? fm.contentsOfDirectory(atPath: documenti.path)) ?? []).filter {
            $0.hasPrefix("canaliai") && ($0.hasSuffix(".json") || $0.hasSuffix(".jsonl")) && !Self.nonServono.contains($0)
        }
        return nomi.sorted().map { documenti.appendingPathComponent($0) } + StorageCleaner.nomi(StorageCleaner.supporto, .copiato).map { supporto.appendingPathComponent($0) }.filter { fm.fileExists(atPath: $0.path) }
    }

    /// `preferenze`: le impostazioni dell'app come plist. Restituisce il diario da seguire; non lancia mai errori: finiscono in `problema`.
    @discardableResult
    func prepara(preferenze: Data?) -> Diario {
        recupera()
        completa()
        var d = corrente
        guard d.fase == .riserva else { return d }
        // la pulizia grande e' da fare: le chat stanno per andare via, quindi se mancano o sono rovinate non e' un problema
        let grande = d.grande?.chat != true, vecchie = grande ? [Self.chat, Self.conversazioni] : []
        if grande, var x = d.persi {
            x.file.removeAll(where: vecchie.contains)
            d.persi = x.file.isEmpty ? nil : x
            if x.file.isEmpty { d.problema = nil }
        }
        do {
            let file = daCopiare()
            if file.isEmpty, d.persi == nil, !usata {
                d.fase = .fatta; d.nuova = true; d.detto = "ok"; d.grande = .fatta
                try scrivi(d)
                return d
            }
            var guai: [String] = [], tutti: [(String, Data)] = []
            for u in file {
                let n = u.lastPathComponent
                if vecchie.contains(n) { if let c = try? Data(contentsOf: u) { tutti.append((n, c)) }; continue }
                guard let c = try? Data(contentsOf: u) else {
                    // l'elenco che non si legge l'app non lo riscrive: si riguarda la prossima volta
                    if n != Self.database, Self.preziosi.contains(n) { segna(&d, n, "non riesco a leggere \(n)") } else { guai.append("non riesco a leggere \(n)") }
                    continue
                }
                if Self.preziosi.contains(n), !leggibile(n, c) { mettiDaParte(n); segna(&d, n, "\(n) e' rovinato") }
                tutti.append((n, c))
            }
            if d.accettato != true {   // cose che nell'ultima copia c'erano
                if let e = tutti.first(where: { $0.0 == Self.database })?.1, leggibile(Self.database, e), let q = Self.quanti(e), q == (0, 0),
                   let p = buona(Self.database), p.canali + p.video > 0 { segna(&d, Self.database, "l'elenco dei canali e' vuoto") }
                if !grande, !file.contains(where: { $0.lastPathComponent == Self.chat }), buona(Self.chat) != nil { segna(&d, Self.chat, "manca la chat") }
            }
            if let p = d.persi { guai.insert(p.cosa, at: 0) }
            if let preferenze { tutti.append((Self.impostazioni, preferenze)) }
            let peso = tutti.reduce(Int64(0)) { $0 + Int64($1.1.count) }
            if let l = libero(), l < peso + 20_000_000 { throw Guaio("sul telefono non c'e' posto per la copia di riserva") }
            d.riserva = try copia(tutti, guasti: d.persi?.file)
            d.problema = guai.isEmpty ? nil : guai.joined(separator: ", ")
            // coi dati illeggibili la copia si tiene, ma ci si ferma qui: niente pulizia
            d.fase = guai.isEmpty ? .pulizia : .riserva
            if grande, guai.isEmpty {
                let n = tutti.first { $0.0 == Self.chat }.flatMap { try? JSONSerialization.jsonObject(with: $0.1) as? [Any] }?.count ?? 0
                d.grande = Grande(messaggi: max(n, d.grande?.messaggi ?? 0), fino: d.riserva, video: tutti.first { $0.0 == Self.database }.map { maiPubblicati($0.1) } ?? [])
            }
            try scrivi(d)
            svuota(&d)
            toglieVecchie()
        } catch {
            d.fase = .riserva
            let e = (error as? Guaio)?.testo ?? "la copia di riserva non e' riuscita (\(error.localizedDescription))"
            d.problema = [d.persi?.cosa, e].compactMap { $0 }.joined(separator: ", ")
            try? scrivi(d)
        }
        return d
    }

    // MARK: la pulizia grande

    /// Quello che era rimasto a meta' della volta scorsa. Va chiamata prima che l'app legga la chat.
    func completa() {
        guard var d = diario else { return }
        if d.fase != .riserva { svuota(&d) }
        if d.fase == .fatta, d.problema == nil { pulisciRiserve(&d) }
    }

    /// Via le chat vecchie: resta un solo messaggio, e le domande che aspettano ancora la tua risposta. Ce n'e' gia' la copia, riletta. Col telefono pieno il file si toglie e basta.
    private func svuota(_ d: inout Diario) {
        guard d.grande?.chat == false, d.grande?.fino != nil else { return }
        let c = documenti.appendingPathComponent(Self.chat), v = documenti.appendingPathComponent(Self.conversazioni)
        // se il messaggio c'e' gia', l'avevamo fatto: quello che hai scritto dopo resta
        let vecchia = try? Data(contentsOf: c)
        if vecchia.map({ String(decoding: $0, as: UTF8.self).contains(d.messaggio.uuidString) }) != true {
            let nuova = chatNuova(d.messaggio, d.grande?.messaggi ?? 0, vecchia)
            d.grande?.messaggi = nuova.tolti
            if !scriviRiletto(nuova.0, c) { try? fm.removeItem(at: c); guard !fm.fileExists(atPath: c.path) else { return } }
            passo("via conversazioni")
            try? fm.removeItem(at: v)
            guard !fm.fileExists(atPath: v.path) else { return }
        }
        for n in [Self.gestione, Self.lavori] {
            let u = documenti.appendingPathComponent(n)
            if let x = try? Data(contentsOf: u), let y = senzaChat(n, x), y != x { _ = scriviRiletto(y, u) }
        }
        d.grande?.chat = true
        try? scrivi(d)
    }

    /// Via le chat vecchie anche dalle copie di riserva: prima dall'elenco, poi i file. Canali e regole restano.
    private func pulisciRiserve(_ d: inout Diario) {
        guard let fino = d.grande?.fino else { return }
        func via(_ n: String) -> Bool { [Self.chat, Self.conversazioni].contains(n) || StorageCleaner.chatDaParte(n) }
        try? fm.removeItem(at: riserve.appendingPathComponent(".in-corso"))
        var restano = false
        for r in complete() where r <= fino {
            let u = riserve.appendingPathComponent(r, isDirectory: true)
            if var e = leggiElenco(r), e.file.contains(where: { via($0.nome) }) {
                e.file.removeAll { via($0.nome) }
                passo("elenco di \(r)")
                guard let x = try? JSONEncoder().encode(e), (try? x.write(to: u.appendingPathComponent("elenco.json"), options: .atomic)) != nil else { restano = true; continue }
            }
            for n in (try? fm.contentsOfDirectory(atPath: u.path)) ?? [] where via(n) {
                passo("chat di \(r)")
                if (try? fm.removeItem(at: u.appendingPathComponent(n))) == nil { restano = true }
            }
        }
        guard !restano else { return }
        d.grande?.fino = nil
        try? scrivi(d)
    }

    /// "Pulisci tutto, tieni solo Google e canali": si rifa' da capo. false = prima ci sono dati persi da sistemare, o non si riesce a scrivere.
    func rifaiGrande() -> Bool {
        var d = corrente
        guard d.persi == nil else { return false }
        d.ricomincia()
        d.grande = nil; d.rimesso = nil; d.problema = nil; d.detto = nil; d.riserva = nil; d.fase = .riserva
        d.messaggio = UUID()   // il messaggio di prima se ne va con gli altri
        return (try? scrivi(d)) != nil
    }

    private struct Guaio: Error { let testo: String; init(_ t: String) { testo = t } }

    /// Prima in una cartella provvisoria; il nome vero arriva solo quando ogni file e' stato riletto ed e' uguale.
    private func copia(_ tutti: [(String, Data)], guasti: [String]?) throws -> String {
        let elenco = tutti.map { Copiato(nome: $0.0, byte: $0.1.count, crc: Self.crc($0.1)) }
        // l'app si era chiusa subito dopo averla fatta: se e' di questi stessi file, va bene quella
        for n in complete() where riservaBuona(n, versione: versione, uguale: elenco) && leggiElenco(n)?.guasti == guasti { return n }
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
        try JSONEncoder().encode(Elenco(versione: versione, quando: Date(), file: elenco, guasti: guasti)).write(to: prova.appendingPathComponent("elenco.json"))
        let nome = Self.adesso()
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
        guard let e = leggiElenco(nome), e.versione == v else { return false }
        if let uguale, uguale.map(\.nome) != e.file.map(\.nome) || uguale.map(\.crc) != e.file.map(\.crc) { return false }
        return e.file.allSatisfy { contenuto($0, nome) != nil }
    }
    private func leggiElenco(_ nome: String) -> Elenco? {
        (try? Data(contentsOf: riserve.appendingPathComponent(nome + "/elenco.json"))).flatMap { try? JSONDecoder().decode(Elenco.self, from: $0) }
    }
    /// Il file di una copia, solo se e' ancora com'era.
    private func contenuto(_ f: Copiato, _ nome: String) -> Data? {
        (try? Data(contentsOf: riserve.appendingPathComponent(nome + "/" + f.nome))).flatMap { $0.count == f.byte && Self.crc($0) == f.crc ? $0 : nil }
    }

    /// Restano le ultime due, piu' le ultime due da cui si puo' davvero rimettere ognuno dei file preziosi: una copia di dati rovinati
    /// non ne caccia mai una buona.
    private func toglieVecchie() {
        let tutte = complete(), tieni = Set(tutte.prefix(2) + Self.preziosi.flatMap { buone($0, piene: true, massimo: 2).map(\.nome) })
        for n in tutte where !tieni.contains(n) && n.range(of: #"^\d{8}-\d{6}-\d{3}$"#, options: .regularExpression) != nil {
            passo("togli riserva")
            try? fm.removeItem(at: riserve.appendingPathComponent(n))
        }
    }

    // MARK: rimettere i dati

    /// Canali e video di un elenco; nil = non si legge.
    static func quanti(_ d: Data) -> (canali: Int, video: Int)? {
        guard let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return nil }
        return ((j["channels"] as? [Any])?.count ?? 0, (j["projects"] as? [Any])?.count ?? 0)
    }

    private struct Buona { var nome: String, quando: Date, dati: Data, canali = 0, video = 0 }
    /// Le copie da cui si puo' rimettere quel file, dalla piu' recente. piene: un elenco senza canali e video non serve a niente.
    private func buone(_ file: String, piene: Bool, massimo: Int) -> [Buona] {
        var out: [Buona] = []
        // le chat vecchie le hai volute togliere: da li' non tornano
        let fino = [Self.chat, Self.conversazioni].contains(file) ? ultimo?.grande?.fino : nil
        for n in complete() where out.count < massimo && fino.map({ n > $0 }) != false {
            guard let e = leggiElenco(n), e.guasti?.contains(file) != true, let f = e.file.first(where: { $0.nome == file }),
                  let d = contenuto(f, n), leggibile(file, d) else { continue }
            var b = Buona(nome: n, quando: e.quando, dati: d)
            if file == Self.database {
                guard let q = Self.quanti(d), !piene || q != (0, 0) else { continue }
                (b.canali, b.video) = q
            }
            out.append(b)
        }
        return out
    }
    private func buona(_ file: String, piene: Bool = false) -> Buona? { buone(file, piene: piene, massimo: 1).first }

    /// Cosa si puo' rimettere adesso: i dati persi, o tutto se dopo la pulizia qualcosa non torna. nil = niente da rimettere o nessuna copia buona.
    var rimedio: Rimedio? {
        let d = corrente
        guard d.persi != nil || d.fase == .fatta && d.problema != nil else { return nil }
        let v = (d.persi?.file ?? [Self.database, Self.chat, Self.conversazioni]).compactMap { n in buona(n, piene: true).map { (n, $0) } }
        return v.first.map { Rimedio(file: v.map(\.0), quando: $0.1.quando, canali: v.first { $0.0 == Self.database }?.1.canali ?? 0) }
    }

    /// L'elenco dei canali e' fermo in una copia, non e' ancora stato rimesso e non e' segnato da nessuna parte: guai a scriverne uno vuoto.
    var daNonSvuotare: Bool { diario?.persi == nil && diario?.accettato != true && buona(Self.database, piene: true) != nil }

    /// Ci sono accessi o video: l'app e' gia' stata usata.
    private var usata: Bool {
        [supporto.appendingPathComponent("tokens"), documenti.appendingPathComponent("Videos")].contains { !((try? fm.contentsOfDirectory(atPath: $0.path)) ?? []).isEmpty }
    }

    /// Nessun dato nostro: l'app e' appena stata installata.
    var maiUsata: Bool { daCopiare().isEmpty && !usata && complete().isEmpty }

    /// Perche' adesso l'elenco dei canali (o le tue regole) non e' sicuro; nil = si legge tutto. Lo chiede la ripartenza prima di cancellare.
    /// `ripresa`: la ripartenza era gia' cominciata, quindi un elenco vuoto puo' essere il suo.
    func canaliInDubbio(ripresa: Bool) -> String? {
        let u = documenti.appendingPathComponent(Self.database), regole = "canaliai-regole-mie.json", d = corrente
        if let p = d.persi, p.file.contains(Self.database) || p.file.contains(regole) { return p.cosa }
        guard let c = try? Data(contentsOf: u) else { return fm.fileExists(atPath: u.path) ? "non riesco a leggere l'elenco dei canali" : "manca l'elenco dei canali" }
        guard leggibile(Self.database, c), let q = Self.quanti(c) else { return "l'elenco dei canali e' rovinato" }
        if !ripresa, q == (0, 0), d.accettato != true, buona(Self.database, piene: true) != nil { return "l'elenco dei canali e' vuoto" }
        let r = documenti.appendingPathComponent(regole)
        if fm.fileExists(atPath: r.path), (try? Data(contentsOf: r)).map({ leggibile(regole, $0) }) != true { return "le tue regole non si leggono" }
        return nil
    }

    private func segna(_ d: inout Diario, _ file: String, _ cosa: String) {
        guard d.persi?.file.contains(file) != true else { return }
        d.ricomincia()
        d.persi = Persi(file: (d.persi?.file ?? []) + [file], cosa: [d.persi?.cosa, cosa].compactMap { $0 }.joined(separator: ", "))
        d.problema = d.persi?.cosa
        d.fase = .riserva
    }

    /// L'originale resta in Documents ("canaliai-rotto.json", "canaliai-chat.rotta.json"); se c'e' gia' un altro file con quel nome si aggiunge la data.
    /// spostando: col telefono pieno si sposta, che non occupa altro posto. false = c'e' ma non ci sono riuscito.
    @discardableResult func mettiDaParte(_ nome: String, spostando: Bool = false) -> Bool {
        let u = documenti.appendingPathComponent(nome)
        guard let d = try? Data(contentsOf: u) else { return !fm.fileExists(atPath: u.path) }
        let base = nome == Self.database ? "canaliai-rotto" : (nome as NSString).deletingPathExtension + ".rotta"
        let gia = ((try? fm.contentsOfDirectory(atPath: documenti.path)) ?? []).filter { $0.hasPrefix(base) }
        guard !gia.contains(where: { (try? Data(contentsOf: documenti.appendingPathComponent($0))) == d }) else { return true }
        let dove = documenti.appendingPathComponent(gia.isEmpty ? base + ".json" : "\(base)-\(Self.adesso()).json")
        passo("da parte \(nome)")
        if (try? d.write(to: dove, options: .atomic)) != nil { return true }
        return spostando && (try? fm.moveItem(at: u, to: dove)) != nil
    }

    /// Un file prezioso che leggendolo e' risultato rovinato, prima che l'app lo riscriva.
    func rovinato(_ nome: String) {
        var d = corrente
        mettiDaParte(nome, spostando: true)
        guard d.persi?.file.contains(nome) != true else { return }
        segna(&d, nome, "\(nome) e' rovinato")
        try? scrivi(d)
    }

    /// Se l'elenco dei canali manca o e' rovinato, prima che l'app ne scriva un altro: se non si salva niente rimette quello della copia
    /// buona, se no segna i dati persi. Non fa niente se l'elenco si legge. false = l'originale non e' al sicuro: guai a scriverci sopra.
    @discardableResult func recupera() -> Bool {
        let u = documenti.appendingPathComponent(Self.database), c = try? Data(contentsOf: u)
        if let c { if leggibile(Self.database, c) { return true } } else if fm.fileExists(atPath: u.path) { return false }   // adesso non si legge: non vuol dire che e' rovinato
        var d = corrente
        let b = buona(Self.database, piene: true)
        guard c != nil || b != nil || usata && d.accettato != true else { return true }
        let salvo = mettiDaParte(Self.database, spostando: true)
        if let b, salvo, c.map(salvabili) ?? 0 == 0, scriviRiletto(b.dati, u) {
            if d.fase == .fatta { d.ricomincia() }
            d.rimesso = Rimedio(file: [Self.database], quando: b.quando, canali: b.canali)
            if d.persi?.file == [Self.database] { d.persi = nil; d.problema = nil }
        } else { segna(&d, Self.database, c == nil ? "manca l'elenco dei canali" : "\(Self.database) e' rovinato") }
        try? scrivi(d)
        return salvo
    }

    private func scriviRiletto(_ d: Data, _ u: URL) -> Bool {
        passo("rimetti \(u.lastPathComponent)")
        do { try d.write(to: u, options: .atomic); return try Data(contentsOf: u) == d } catch { return false }
    }

    /// L'utente ha scelto di rimettere i file della copia. Quelli di adesso si mettono da parte. false = non ci sono riuscito, e niente e' perso.
    func rimetti() -> Bool {
        guard let r = rimedio else { return false }
        for n in r.file {
            guard mettiDaParte(n, spostando: true), let b = buona(n, piene: true), scriviRiletto(b.dati, documenti.appendingPathComponent(n)) else { return false }
        }
        return riparti { $0.rimesso = r }
    }

    /// L'utente va avanti con i dati di adesso.
    func accetta() -> Bool { riparti { $0.accettato = true } }

    private func riparti(_ cambia: (inout Diario) -> Void) -> Bool {
        var d = corrente
        d.ricomincia()
        d.persi = nil; d.problema = nil; d.riserva = nil; d.fase = .riserva
        cambia(&d)
        return (try? scrivi(d)) != nil
    }

    // MARK: 2. pulizia

    /// Da chiamare con l'app ferma e tutto in un colpo solo: nessun altro deve scrivere nel frattempo.
    /// - altro: cose che non stanno in questi file (accessi nel Portachiavi, Client ID): si confrontano prima e dopo.
    /// - inoltre: pulizie che non riguardano i file (preferenze morte), fatte prima dell'ultimo controllo.
    /// - rimandati: c'e' un doppione che non si e' riusciti a provare.
    /// - modelloRotto: provato, e non va: i vecchi restano e si riprova con la prossima versione, non a ogni apertura.
    func pulisci(_ p: StorageCleaner, rimandati: Bool = false, modelloRotto: Bool = false, altro: () -> [String: String] = { [:] }, inoltre: () -> Void = {}) -> Diario? {
        guard var d = diario, d.fase == .pulizia, d.persi == nil else { return diario }
        func fermo(_ perche: String, rifai: Bool = false) -> Diario {
            d.problema = perche
            if rifai { d.fase = .riserva; d.riserva = nil }
            try? scrivi(d)
            return d
        }
        guard let r = d.riserva, riservaBuona(r, versione: versione) else { return fermo("la copia di riserva non si legge piu'", rifai: true) }
        guard p.stato.databaseLetto else { return fermo("non riesco a leggere l'elenco dei canali") }

        svuota(&d)
        guard d.grande?.chat != false else { return fermo("non riesco a togliere le chat vecchie") }

        var p = p
        p.passo = passo
        p.stato = conGrande(p.stato, d)
        let via = p.inventario().filter { $0.classe == .avanzo }.map { Tolto(percorso: $0.percorso, byte: $0.byte) }
        // si uniscono a quelli della volta scorsa: quelli gia' andati contano lo stesso
        d.previsti = d.previsti.filter { v in !via.contains { $0.percorso == v.percorso } } + via
        let nomi = Set(via.map(\.percorso))
        // quello giusto non si e' provato: i modelli vecchi restano, e si riprova alla prossima apertura
        if p.stato.grande == .tutto { d.grande?.sciolti = p.sciolti().map(\.percorso) }
        d.grande?.modelli = p.stato.modelloBuono ? [] : modelliVecchi(p)
        d.rimandati = rimandati || !modelloRotto && d.grande?.modelli.isEmpty == false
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
        d.grande?.file = false
        do { try scrivi(d) } catch { d.fase = .pulizia; d.grande?.file = true; d.problema = "non riesco a scrivere sul telefono (\(error.localizedDescription))"; return d }
        if d.problema == nil { pulisciRiserve(&d) }
        return d
    }

    private func conGrande(_ s: StatoPulizia, _ d: Diario?) -> StatoPulizia {
        var s = s
        s.grande = d?.grande?.file == true ? .tutto : d?.grande?.modelli.isEmpty == false ? .modelli : .no
        s.modelliVecchi = Set(d?.grande?.modelli ?? [])
        // "in uso" vale per il modello giusto: quello importato prima e' fra i vecchi
        if let n = s.modelloInUso, s.grande == .tutto || s.modelliVecchi.contains(StorageCleaner.documenti + "/Models/" + n) { s.modelloInUso = nil }
        return s
    }
    /// I modelli e gli addestramenti che se ne andrebbero se quello giusto funziona: se non ce n'e', non serve provarlo.
    func modelliVecchi(_ p: StorageCleaner) -> [String] {
        func avanzi(_ buono: Bool) -> Set<String> {
            var q = p
            q.stato = conGrande(p.stato, diario)
            q.stato.modelloBuono = buono
            return Set(q.inventario().filter { $0.classe == .avanzo }.map(\.percorso))
        }
        return avanzi(true).subtracting(avanzi(false)).sorted()
    }
    /// Quello che la pulizia grande toglierebbe adesso, per dirlo prima.
    static func anteprima(_ p: StorageCleaner) -> (cose: Int, byte: Int64) {
        var p = p
        p.stato.grande = .tutto; p.stato.modelloBuono = true; p.stato.modelloInUso = nil
        let v = p.inventario().filter { $0.classe == .avanzo }
        return (v.count, v.reduce(0) { $0 + $1.byte })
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
        // la migrazione stessa, il segno dell'AI al lavoro, e quello che col cavo attaccato il Mac riscrive ogni pochi secondi
        let cambiano = Set([StorageCleaner.riserva, StorageCleaner.aggiornamento, "ai-al-lavoro.json"].map { StorageCleaner.supporto + "/" + $0 }
            + Self.nonServono.map { StorageCleaner.documenti + "/" + $0 })
        func guarda(_ path: String, _ nome: String) {
            guard !senza.contains(nome), !cambiano.contains(nome), !Self.inArrivo(nome),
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
        return out
    }
    /// Una copia del Mac a meta': ".canaliai-pc-stato.json.mac", "Adattatori/.….-usb".
    private static func inArrivo(_ p: String) -> Bool {
        let n = (p as NSString).lastPathComponent
        return n.hasPrefix(".") && [".mac", "-mac", "-usb", "-cavo"].contains(where: n.hasSuffix)
    }

    // MARK: attrezzi

    private static func adesso() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyyMMdd-HHmmss-SSS"
        return f.string(from: Date())
    }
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
        /// Quello che si puo' rimettere (Migrazione.rimedio).
        var rimedio: Rimedio?
        /// Lavori su YouTube non finiti.
        var lavori = 0
        /// Domande rimaste in chat, coi loro tasti.
        var domande = 0
    }

    static func messaggio(_ d: Diario, _ c: Conto, leggibile: (Int64) -> String) -> String {
        func n(_ q: Int, _ uno: String, _ tanti: String) -> String? { q == 0 ? nil : q == 1 ? "1 \(uno)" : "\(q) \(tanti)" }
        func elenco(_ v: [String]) -> String { v.count < 2 ? v.joined() : v.dropLast().joined(separator: ", ") + " e " + v.last! }
        let cose = [n(c.canali, "canale", "canali"), n(c.video, "video", "video"), n(c.messaggi, "messaggio della chat", "messaggi della chat"),
                    n(c.lezioni, "cosa imparata", "cose imparate")].compactMap { $0 }
        if let g = d.grande, g.chat, !g.detta { return grande(d, g, c, cose, leggibile) }
        var r = d.mezzo == true ? [] : ["App aggiornata."]
        if let x = d.rimesso { r.append("Ho rimesso \(x.cose) dalla copia di riserva del \(x.data): guarda se manca qualcosa di piu' recente.") }
        if !cose.isEmpty, d.persi == nil, d.mezzo != true { r.append("Ho tenuto \(elenco(cose)), piu' accessi, regole e impostazioni.") }
        if !c.dentro.isEmpty, d.mezzo != true { r.append("Dentro l'app adesso c'e' \(elenco(c.dentro)): non serve scaricar\(c.dentro.count == 1 ? "la" : "li").") }
        if let p = d.problema {
            r.append((d.fase == .fatta ? "Attenzione: " : "Non ho cancellato niente: ") + p + ".")
            let dove = "Impostazioni > Spazio e pulizia"
            if let x = c.rimedio { r.append("Ho una copia di riserva con \(x.cose), del \(x.data): la rimetti da \(dove).") }
            if d.persi != nil { r.append((c.rimedio == nil ? "Non ho una copia da rimettere. " : "") + "Le cose vecchie non le tolgo finche' non scegli li'" + (c.rimedio == nil ? " (\(dove))." : ".")) }
        } else if d.byte > 0 { r.append("Ho tolto \(d.tolti.count == 1 ? "1 cosa vecchia" : "\(d.tolti.count) cose vecchie") e liberato \(leggibile(d.byte)).") } else if d.mezzo != true { r.append("Non c'era niente di vecchio da togliere.") }
        if d.tolti.contains(where: { $0.percorso.hasPrefix(StorageCleaner.documenti + "/Adattatori/canaliai-") }) {
            r.append("Fra queste c'e' l'addestramento vecchio, fatto con esempi non tuoi: adesso uso il modello base con le istruzioni. I tuoi esempi restano salvati, ma per ora il Mac non addestra.")
        }
        if d.rimandati { r.append("Una copia doppia la tolgo piu' avanti, quando riesco a provare quella nuova.") }
        if !c.daRicollegare.isEmpty { r.append("Da ricollegare a YouTube (Canali > Collega): \(elenco(c.daRicollegare)).") }
        return r.joined(separator: " ")
    }

    /// Il solo messaggio che resta dopo la pulizia grande.
    private static func grande(_ d: Diario, _ g: Grande, _ c: Conto, _ cose: [String], _ leggibile: (Int64) -> String) -> String {
        var r = [d.mezzo == true ? "Pulizia fatta." : "App aggiornata e pulita."]
        var via = g.messaggi > 0 ? [g.messaggi == 1 ? "1 messaggio vecchio" : "\(g.messaggi) messaggi vecchi"] : []
        if d.byte > 0 { via.append("\(d.tolti.count == 1 ? "1 cosa vecchia" : "\(d.tolti.count) cose vecchie") (\(leggibile(d.byte)))") }
        if !via.isEmpty { r.append("Ho tolto \(via.joined(separator: " e ")).") }
        if d.problema == nil { r.append("Restano \(c.canali == 1 ? "1 canale" : c.canali == 0 ? "i canali" : "\(c.canali) canali"), gli accessi Google, le regole e le impostazioni.") }
        if let p = d.problema { r.append("\(d.fase == .fatta ? "Attenzione" : "Il resto non l'ho toccato"): \(p).") }
        if let x = d.problema == nil ? nil : c.rimedio { r.append("Ho una copia di riserva con \(x.cose), del \(x.data): la rimetti da Impostazioni > Spazio e pulizia.") }
        if !g.modelli.isEmpty { r.append("Il modello vecchio lo tolgo appena riesco a provare quello nuovo.") } else if d.rimandati { r.append("Una copia doppia la tolgo piu' avanti.") }
        if c.domande > 0 { r.append(c.domande == 1 ? "C'e' 1 domanda che ti aspetta in chat, coi suoi tasti." : "Ci sono \(c.domande) domande che ti aspettano in chat, coi loro tasti.") }
        if c.lavori > 0 { r.append(c.lavori == 1 ? "C'e' 1 lavoro su YouTube non finito: scrivi \"riprendi\" nella chat del suo canale." : "Ci sono \(c.lavori) lavori su YouTube non finiti: scrivi \"riprendi\" nella chat del loro canale.") }
        if !c.daRicollegare.isEmpty { r.append("Da ricollegare a YouTube (Canali > Collega): \(c.daRicollegare.joined(separator: ", ")).") }
        return r.joined(separator: " ")
    }
}
