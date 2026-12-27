import Foundation

/// Un adattatore LoRA (~30 MB): quello che il modello ha imparato dai tuoi video, separato dal modello base.
struct Adapter: Identifiable, Equatable, Sendable {
    let nome: String
    /// yyyyMMdd-HHmmss: il piu' recente vince.
    let versione: String
    let cartella: URL
    /// Impronta dei pesi (canaliai.json); se manca si usa il nome.
    let impronta: String
    let esempi: Int?
    let loss: Double?
    /// Il modello base per cui e' fatto; nil = un altro modello, non si usa mai.
    let livello: ModelTier?
    /// Fatto per il modello nostro dentro l'app (ModelloIncluso), non per quello base dello stesso livello.
    var nostro = false

    /// Identita' per "guasto" e "tolto": gli stessi pesi rimandati dal Mac con una data nuova contano come nuovi.
    var chiave: String { impronta + "|" + versione }
    var id: String { chiave }
}

/// Gli adattatori sul telefono: quelli che il Mac mette col cavo in Documents/Adattatori/<nome>/, imparati solo dai tuoi esempi.
/// Dentro l'app non ce n'e' nessuno: finche' non ne arriva uno si usa il modello base con le istruzioni. Formato di mlx-swift-lm (LoRAContainer.from(directory:)), creato da
/// tools/converti_adattatore.py: adapter_config.json, adapters.safetensors, canaliai.json, canaliai-versione.txt.
/// Il Mac copia in Adattatori/.<nome>-usb e poi rinomina: le cartelle che iniziano con "." sono a meta' e si ignorano.
enum AdapterStore {
    static let configFile = "adapter_config.json"
    static let pesiFile = "adapters.safetensors"

    static var dir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Adattatori", isDirectory: true)
    }

    // MARK: elenco e scelta

    private static func cartelle() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { !$0.hasPrefix(".") }.map { dir.appendingPathComponent($0, isDirectory: true) }
    }

    /// Tutti gli adattatori completi, dal piu' recente. Quelli vecchi (AdattatoreVecchio) non ci sono: non si usano piu'.
    static func tutti() -> [Adapter] {
        let out = cartelle().filter { !AdattatoreVecchio.e(in: $0) }.compactMap { leggi($0) }
        return out.sorted { ($0.versione, $0.nome) > ($1.versione, $1.nome) }
    }

    /// Quello da usare col modello `l`: il piu' recente non escluso fatto proprio per lui. nil = si usa il modello base da
    /// solo. Gli adattatori del 2B e del 4B stanno insieme nella stessa cartella.
    static func daUsare(per l: ModelTier) -> Adapter? { daUsare(per: l, nostro: Livelli.nostro(l)) }
    static func daUsare(per l: ModelTier, nostro: Bool) -> Adapter? {
        let no = esclusi
        return tutti().first { $0.livello == l && $0.nostro == nostro && no[$0.chiave] == nil }
    }
    static func daUsare() -> Adapter? { daUsare(per: Livelli.attuale) }

    /// Ce n'e' ancora uno vecchio: lo toglie la pulizia, ma un programma del Mac non aggiornato puo' rimandarlo.
    static var ceNeUnoVecchio: Bool { cartelle().contains { AdattatoreVecchio.e(in: $0) } }

    /// Memoria che occupa l'adattatore da usare col modello `l`.
    static func byte(per l: ModelTier) -> Int64 {
        guard let a = daUsare(per: l) else { return 0 }
        return Int64((try? a.cartella.appendingPathComponent(pesiFile).resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    private struct Scheda: Decodable {
        var id: String?; var nome: String?; var versione: String?; var esempi: Int?; var valid_loss: Double?
        var base: String?; var base_revisione: String?
    }

    private static func leggi(_ d: URL) -> Adapter? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: d.appendingPathComponent(configFile).path),
              fm.fileExists(atPath: d.appendingPathComponent(pesiFile).path) else { return nil }
        let s = (try? Data(contentsOf: d.appendingPathComponent("canaliai.json"))).flatMap { try? JSONDecoder().decode(Scheda.self, from: $0) }
        let nome = d.lastPathComponent
        let scritta = (try? String(contentsOf: d.appendingPathComponent("canaliai-versione.txt"), encoding: .utf8)) ?? s?.versione ?? ""
        var v = normalizza(scritta)
        if v.isEmpty { v = normalizza(nome.replacingOccurrences(of: "canaliai-", with: "")) }
        if v.isEmpty {
            let data = (try? d.appendingPathComponent(pesiFile).resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            v = timbro(data ?? .distantPast)
        }
        let suo = ModelloIncluso.presente.flatMap { $0.suo(base: s?.base, revisione: s?.base_revisione) ? $0.livello : nil }
        return Adapter(nome: nome, versione: v, cartella: d, impronta: s?.id ?? nome, esempi: s?.esempi, loss: s?.valid_loss,
                       livello: suo ?? perNoi(BaseAdattatore.livello(base: s?.base, revisione: s?.base_revisione), s?.base), nostro: suo != nil)
    }

    /// Con una versione nuova della nostra AI i pesi sono altri: le lezioni imparate sul 4B di prima non le vanno bene.
    private static func perNoi(_ t: ModelTier?, _ base: String?) -> ModelTier? {
        guard let n = AINostra.inUso else { return t }
        if base == AINostra.progetto + "/" + n.cartella { return .q4b }
        return t == .q4b ? nil : t
    }

    // MARK: date

    private static func formato(_ f: String) -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: "en_US_POSIX")
        d.dateFormat = f
        return d
    }

    static func timbro(_ d: Date) -> String { formato("yyyyMMdd-HHmmss").string(from: d) }

    /// Le date del progetto hanno avuto piu' formati: qui diventano tutte yyyyMMdd-HHmmss ("" = non e' una data).
    static func normalizza(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return "" }
        for f in ["yyyyMMdd-HHmmss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm:ss"] {
            if let d = formato(f).date(from: t) { return timbro(d) }
        }
        if let d = ISO8601DateFormatter().date(from: t) { return timbro(d) }
        return ""
    }

    /// "21/12 alle 07:49"
    static func leggibile(_ versione: String) -> String {
        guard let d = formato("yyyyMMdd-HHmmss").date(from: versione) else { return versione }
        return formato("dd/MM 'alle' HH:mm").string(from: d)
    }

    // MARK: esclusi (guasti o tolti dall'utente)

    private static let chiaveEsclusi = "adattatoriEsclusi"
    private static let chiaveProva = "adattatoreInProva"
    private static let chiaveCadute = "adattatoreCadute"
    private static let chiaveDavanti = "adattatoreAppDavanti"
    static let toltoDaTe = "tolto da te"

    /// chiave dell'adattatore -> motivo
    static var esclusi: [String: String] { UserDefaults.standard.dictionary(forKey: chiaveEsclusi) as? [String: String] ?? [:] }

    static func escludi(_ a: Adapter, motivo: String) {
        var e = esclusi
        e[a.chiave] = motivo
        UserDefaults.standard.set(e, forKey: chiaveEsclusi)
        UserDefaults.standard.removeObject(forKey: chiaveProva)
        if motivo != toltoDaTe {
            let ora = a.livello.flatMap { daUsare(per: $0) }.map { "uso quello prima (\(leggibile($0.versione)))" } ?? "uso il modello base"
            UserDefaults.standard.set("Il modello addestrato del \(leggibile(a.versione)) non funziona: \(motivo). Intanto \(ora).", forKey: "adattatoreErrore")
        }
        AppStore.diary("AI: escluso l'adattatore \(a.nome) (\(motivo))")
    }

    static func rimetti(_ a: Adapter) {
        var e = esclusi
        e[a.chiave] = nil
        UserDefaults.standard.set(e, forKey: chiaveEsclusi)
        UserDefaults.standard.removeObject(forKey: "adattatoreErrore")
        UserDefaults.standard.removeObject(forKey: chiaveCadute)   // riparte da zero anche il conto delle chiusure
        AppStore.diary("AI: rimesso l'adattatore \(a.nome)")
    }

    /// Ultimo problema con un adattatore, da mostrare nell'app e da dire al Mac. Sparisce quando uno nuovo funziona.
    static var errore: String? { UserDefaults.standard.string(forKey: "adattatoreErrore") }

    // MARK: se l'app si chiude di colpo

    /// Mentre si carica o si usa un adattatore mai riuscito prima c'e' un segno, che si toglie appena il lavoro finisce
    /// (bene, con un errore o annullato) e quando l'app non e' piu' davanti. All'avvio il segno c'e' ancora solo se l'app
    /// si e' chiusa di colpo proprio li': dopo due volte quell'adattatore si esclude e l'app non resta bloccata.
    static func inizioProva(_ a: Adapter) {
        let u = UserDefaults.standard
        guard u.string(forKey: "adattatoreBuono") != a.chiave, u.object(forKey: chiaveDavanti) as? Bool ?? true else { return }
        u.set(a.chiave, forKey: chiaveProva)
    }

    /// Il controllo e' tornato all'app, oppure una chiusura da adesso in poi non sarebbe colpa dell'adattatore
    /// (memoria finita, app chiusa dall'utente).
    static func fineProva() { UserDefaults.standard.removeObject(forKey: chiaveProva) }

    /// Da chiamare quando l'app torna davanti (true) o ci sta uscendo (false). Dietro iOS puo' chiuderla quando vuole.
    static func appDavanti(_ si: Bool) {
        UserDefaults.standard.set(si, forKey: chiaveDavanti)
        if !si { fineProva() }
    }

    static func provaRiuscita(_ a: Adapter) {
        let u = UserDefaults.standard
        guard u.string(forKey: "adattatoreBuono") != a.chiave else { return }
        u.set(a.chiave, forKey: "adattatoreBuono")
        u.removeObject(forKey: chiaveProva)
        u.removeObject(forKey: chiaveCadute)
        // funziona il piu' recente: l'avviso su uno vecchio non serve piu'
        if tutti().first(where: { $0.livello == a.livello && $0.nostro == a.nostro })?.chiave == a.chiave { u.removeObject(forKey: "adattatoreErrore") }
    }

    /// Da chiamare una volta all'avvio dell'app.
    static func controlloAvvio() {
        let u = UserDefaults.standard
        u.set(true, forKey: chiaveDavanti)
        if tutti().isEmpty { u.removeObject(forKey: "adattatoreErrore") }   // parlava di uno che non c'e' piu', per esempio quello vecchio
        guard let k = u.string(forKey: chiaveProva) else { return }
        u.removeObject(forKey: chiaveProva)
        var c = u.dictionary(forKey: chiaveCadute) as? [String: Int] ?? [:]
        c[k, default: 0] += 1
        u.set(c, forKey: chiaveCadute)
        if c[k, default: 0] >= 2, let a = tutti().first(where: { $0.chiave == k }) {
            escludi(a, motivo: "l'app si e' chiusa due volte mentre lo usava")
        }
    }

    // MARK: controllo prima di caricarlo

    enum Errore: LocalizedError {
        case rovinato(String)
        var errorDescription: String? { switch self { case .rovinato(let s): return s } }
    }

    private struct Config: Decodable {
        struct P: Decodable { var rank: Int; var scale: Double; var keys: [String]? }
        var fine_tune_type: String; var num_layers: Int; var lora_parameters: P
    }

    /// Forma dei pesi scritti in un file .safetensors: si legge solo l'intestazione, non i pesi.
    static func intestazione(_ url: URL) throws -> [String: (tipo: String, forma: [Int])] {
        guard let h = try? FileHandle(forReadingFrom: url) else { throw Errore.rovinato("file dei pesi mancante") }
        defer { try? h.close() }
        guard let n8 = try h.read(upToCount: 8), n8.count == 8 else { throw Errore.rovinato("file dei pesi incompleto") }
        let n = n8.enumerated().reduce(UInt64(0)) { $0 | UInt64($1.element) << (8 * UInt64($1.offset)) }
        guard n > 1, n < 50_000_000, let testa = try h.read(upToCount: Int(n)), testa.count == Int(n),
              let j = (try? JSONSerialization.jsonObject(with: testa)) as? [String: Any] else { throw Errore.rovinato("file dei pesi rovinato") }
        var out: [String: (tipo: String, forma: [Int])] = [:]
        var fine = 0
        for (k, v) in j where k != "__metadata__" {
            guard let d = v as? [String: Any], let tipo = d["dtype"] as? String, let forma = d["shape"] as? [Int],
                  let o = d["data_offsets"] as? [Int], o.count == 2 else { throw Errore.rovinato("file dei pesi rovinato") }
            out[k] = (tipo, forma)
            fine = max(fine, o[1])
        }
        let lungo = try h.seekToEnd()
        guard lungo >= 8 + n + UInt64(fine) else { throw Errore.rovinato("copia incompleta") }
        return out
    }

    /// L'adattatore e' intero e fatto per questo modello base? Ogni peso deve avere il suo posto e la misura giusta:
    /// la libreria non controlla le misure, e un adattatore sbagliato farebbe chiudere l'app.
    static func verifica(_ a: Adapter, base: URL) throws {
        guard let d = try? Data(contentsOf: a.cartella.appendingPathComponent(configFile)),
              let c = try? JSONDecoder().decode(Config.self, from: d) else { throw Errore.rovinato("impostazioni illeggibili") }
        let p = c.lora_parameters
        guard c.fine_tune_type == "lora", p.rank > 0, p.scale > 0, p.scale.isFinite, let moduli = p.keys, !moduli.isEmpty else {
            throw Errore.rovinato("impostazioni non valide")
        }
        let pesi = try intestazione(a.cartella.appendingPathComponent(pesiFile))
        let modello = try intestazione(base)
        guard !pesi.isEmpty else { throw Errore.rovinato("non contiene pesi") }
        for (k, v) in pesi {
            guard k.hasSuffix(".lora_a") || k.hasSuffix(".lora_b") else { throw Errore.rovinato("peso sconosciuto \(k)") }
            let entrata = k.hasSuffix(".lora_a")
            let sotto = String(k.dropLast(7))
            guard let w = modello[sotto + ".weight"], w.forma.count == 2, v.forma.count == 2,
                  moduli.contains(where: { sotto.hasSuffix("." + $0) }),
                  pesi[sotto + (entrata ? ".lora_b" : ".lora_a")] != nil else { throw Errore.rovinato("e' fatto per un altro modello") }
            // pesi del modello a 4 bit dentro numeri da 32: ogni numero ne contiene 8
            let ingressi = w.tipo == "U32" ? w.forma[1] * 8 : w.forma[1]
            let giusta = entrata ? [ingressi, p.rank] : [p.rank, w.forma[0]]
            guard v.forma == giusta else { throw Errore.rovinato("misure sbagliate, e' fatto per un altro modello") }
        }
    }

    // MARK: importare a mano (senza Mac)

    /// Mette in Adattatori i file scelti con "Importa modello". Restituisce l'adattatore pronto.
    static func importa(cartella: URL, nome: String) throws -> Adapter {
        let fm = FileManager.default
        guard !AdattatoreVecchio.e(in: cartella) else { throw Errore.rovinato("viene dall'addestramento vecchio, fatto con esempi non tuoi") }
        guard let a = leggi(cartella) else { throw Errore.rovinato("servono i file \(configFile) e \(pesiFile)") }
        guard a.livello != nil else { throw Errore.rovinato("e' fatto per un altro modello") }
        if let base = Livelli.pesi(per: a) { try verifica(a, base: base) } else { _ = try intestazione(cartella.appendingPathComponent(pesiFile)) }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let dest = dir.appendingPathComponent(nome, isDirectory: true)
        try? fm.removeItem(at: dest)
        try fm.moveItem(at: cartella, to: dest)
        guard let nuovo = leggi(dest) else { throw Errore.rovinato("copia non riuscita") }
        if esclusi[nuovo.chiave] != nil { rimetti(nuovo) }
        return nuovo
    }
}
