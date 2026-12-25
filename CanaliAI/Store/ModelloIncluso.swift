import Foundation

/// Un modello AI messo dentro l'app quando la si compila (tools/modello_incluso.sh, cartella ModelloIncluso del pacchetto).
/// Si legge da li', in sola lettura: non si copia mai. Di serie non c'e', e l'app usa i modelli scaricati.
///
/// La cartella contiene i file di mlx-swift-lm (un solo model.safetensors) e manifesto.json con questi campi.
struct ModelloIncluso: Codable, Equatable, Sendable {
    enum Tipo: String, Codable, Sendable {
        /// Gli stessi pesi che l'app scaricherebbe: prende il loro posto in tutto, anche con quello che hai insegnato col Mac.
        case base
        /// Un modello nostro, gia' addestrato: gli addestramenti fatti per il modello base non valgono per lui.
        case specializzato
    }
    struct Pezzo: Codable, Equatable, Sendable { var nome: String; var byte: Int64; var sha: String }

    var v: Int
    var nome: String
    /// La famiglia: decide memoria e impostazioni (vedi ModelTier).
    var livello: ModelTier
    var tipo: Tipo
    /// Identita' dei pesi: un addestramento del Mac vale solo se porta questi due nomi.
    var repo: String
    var revisione: String
    /// Sa guardare foto e fotogrammi.
    var immagini: Bool
    /// Byte dei pesi del testo (li conta lo script dall'intestazione); nil = come il modello base di quel livello.
    var pesiTesto: Int64?
    var licenza: String?
    var file: [Pezzo]

    static let manifesto = "manifesto.json"
    static let servono: Set<String> = ["config.json", "tokenizer.json", "tokenizer_config.json", "model.safetensors"]

    /// nil = la cartella non c'e', o le manca qualcosa.
    static func leggi(_ d: URL) -> ModelloIncluso? {
        guard let j = try? Data(contentsOf: d.appendingPathComponent(manifesto)), let m = try? JSONDecoder().decode(Self.self, from: j) else { return nil }
        return m.guaio(in: d) == nil ? m : nil
    }

    /// Cosa non va, senza rileggere i pesi (nomi e misure). nil = a posto.
    func guaio(in d: URL) -> String? {
        if v != 1 { return "manifesto di una versione che non conosco" }
        let nomi = Set(file.map(\.nome))
        if let n = Self.servono.subtracting(nomi).min() { return "manca \(n)" }
        if nomi.count != file.count || file.contains(where: { $0.nome.isEmpty || $0.nome.hasPrefix(".") || $0.nome.contains("/") }) { return "nomi dei file non validi" }
        if tipo == .base, repo != livello.repo || revisione != livello.revisione { return "non e' il modello base \(livello.rawValue) che l'app conosce" }
        if tipo == .specializzato, repo == livello.repo { return "ha il nome del modello base" }
        for p in file {
            let n = ((try? FileManager.default.attributesOfItem(atPath: d.appendingPathComponent(p.nome).path))?[.size] as? NSNumber)?.int64Value
            if n != p.byte { return "\(p.nome) non e' intero" }
        }
        return nil
    }

    // MARK: quello di questa app

    static let cartella = Bundle.main.bundleURL.appendingPathComponent("ModelloIncluso", isDirectory: true)
    /// Il pacchetto non cambia mentre l'app gira: si guarda una volta.
    static let presente = leggi(cartella)
    var chiave: String { "modello|\(repo)|\(revisione)" }

    /// Preferenza: usa il modello base scaricato (con quello che ha imparato dal Mac) al posto del nostro.
    static let chiaveSpento = "modelloInclusoSpento"

    /// Quello da usare adesso; nil = non c'e', e' rovinato, oppure hai scelto il modello base.
    static var attivo: ModelloIncluso? {
        guard let m = presente, !Inclusi.rovinato(m.chiave) else { return nil }
        if m.tipo == .specializzato, UserDefaults.standard.bool(forKey: chiaveSpento), Livelli.scaricato(m.livello) { return nil }
        return m
    }
    static func attivo(_ t: ModelTier) -> ModelloIncluso? { attivo.flatMap { $0.livello == t ? $0 : nil } }
    /// Il modello base di quel livello e' gia' dentro l'app: non si scarica.
    static func base(_ t: ModelTier) -> Bool { attivo(t)?.tipo == .base }

    /// Un addestramento con questa base e' fatto per il nostro modello?
    func suo(base: String?, revisione r: String?) -> Bool {
        guard tipo == .specializzato, let b = base?.trimmingCharacters(in: .whitespacesAndNewlines), b.lowercased() == repo.lowercased() else { return false }
        return r.map { $0.isEmpty || $0 == revisione } ?? true
    }
}

/// Le parti messe dentro l'app (voce, modello) che al controllo dell'impronta sono risultate rovinate: non si usano,
/// e l'app torna a quelle scaricate o propone di scaricarle.
enum Inclusi {
    private static let chiave = "inclusiRovinati"
    static func rovinato(_ k: String) -> Bool { (UserDefaults.standard.stringArray(forKey: chiave) ?? []).contains(k) }
    static func azzera() { UserDefaults.standard.removeObject(forKey: chiave) }
    static func segna(_ k: String, rovinato si: Bool) {
        let prima = UserDefaults.standard.stringArray(forKey: chiave) ?? []
        guard prima.contains(k) != si else { return }
        UserDefaults.standard.set(si ? prima + [k] : prima.filter { $0 != k }, forKey: chiave)
    }
}
