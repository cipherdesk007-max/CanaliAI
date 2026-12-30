import Foundation

/// L'addestramento sul Mac: spento la' (ADDESTRA in training/pc/motore.py), quindi l'app non lo chiede e non lo promette. Si riaccendono insieme.
enum AddestramentoMac {
    static let acceso = false
    static let spento = "Per ora l'addestramento sul Mac e' spento: non parte ne' da solo ne' se lo chiedi. Per scrivere uso il modello che ho gia'. I tuoi esempi e i 👍 restano salvati."
}

/// Le versioni nuove della nostra AI, dal progetto dei modelli su GitHub (ai.json; i pesi stanno nelle release, in pezzi sotto i 2 GB).
/// Qui solo la scheda e i suoi controlli: scaricare, provare e cambiare lo fa Store/AggiornaAI.swift. Prove in tools/prove/main.swift.
/// Una versione nuova prende il posto del 4B: stessa architettura (config.json), pesi nostri.
enum AINostra {
    static let progetto = "cipherdesk007-max/YT-Manager---Ai-Model"
    static let scheda = URL(string: "https://raw.githubusercontent.com/\(progetto)/main/ai.json")!
    static let release = "https://github.com/\(progetto)/releases/download/"
    static let diSerie = "1.0"

    struct Pezzo: Codable, Equatable, Sendable { var nome: String; var byte: Int64; var sha: String; var url: String }
    struct Scheda: Codable, Equatable, Sendable {
        var versione: String
        var note: String?
        var base: String?
        var pezzi: [Pezzo]
        var byte: Int64 { pezzi.reduce(0) { $0 + $1.byte } }
        /// La cartella in ModelloBase: una per versione, cosi' quella di prima resta finche' la nuova non e' provata.
        var cartella: String { "YTManagerAI-" + versione }
    }

    /// La scheda si puo' usare? Solo file delle nostre release, nomi semplici, impronte intere, pesi della misura del 4B.
    static func leggi(_ d: Data) -> Scheda? {
        guard d.count < 200_000, let s = try? JSONDecoder().decode(Scheda.self, from: d), numeri(s.versione) != nil else { return nil }
        guard !s.pezzi.isEmpty else { return s }      // nessun file: e' quella di serie
        let nomi = Set(s.pezzi.map(\.nome))
        guard nomi.count == s.pezzi.count, ["config.json", "tokenizer.json", "tokenizer_config.json"].allSatisfy(nomi.contains), nomi.contains(where: { $0.hasSuffix(".safetensors") }),
              s.pezzi.allSatisfy(valido), s.byte < 4_000_000_000 else { return nil }
        return s
    }
    private static func valido(_ p: Pezzo) -> Bool {
        func tutto(_ s: String, _ r: String) -> Bool { s.range(of: "^(?:" + r + ")$", options: .regularExpression) != nil }
        return p.byte > 0 && tutto(p.nome, #"[A-Za-z0-9_][A-Za-z0-9._-]{0,80}"#) && tutto(p.sha, "[0-9a-f]{64}")
            && p.url.hasPrefix(release) && !p.url.contains("..") && URL(string: p.url) != nil
    }

    static func numeri(_ v: String) -> [Int]? {
        let p = v.split(separator: ".", omittingEmptySubsequences: false).map { $0.count <= 4 ? Int($0) : nil }
        return (1...3).contains(p.count) && p.allSatisfy({ $0.map { $0 >= 0 } == true }) ? p.compactMap { $0 } : nil
    }
    static func piuNuova(_ a: String, di b: String) -> Bool {
        guard let x = numeri(a), let y = numeri(b) else { return false }
        for i in 0..<3 { let m = i < x.count ? x[i] : 0, n = i < y.count ? y[i] : 0; if m != n { return m > n } }
        return false
    }

    // MARK: quella in uso

    private static let chiave = "aiNostra.inUso"
    private static let serratura = NSLock()
    nonisolated(unsafe) private static var letta: Scheda??
    /// La versione nostra scaricata e provata; nil = quella di serie.
    static var inUso: Scheda? {
        serratura.lock(); defer { serratura.unlock() }
        if let l = letta { return l }
        let s = UserDefaults.standard.data(forKey: chiave).flatMap(leggi).flatMap { $0.pezzi.isEmpty ? nil : $0 }
        letta = .some(s)
        return s
    }
    static func usa(_ s: Scheda?) {
        serratura.lock(); defer { serratura.unlock() }
        UserDefaults.standard.set(s.flatMap { try? JSONEncoder().encode($0) }, forKey: chiave)
        letta = .some(s)
    }
    static var versione: String { inUso?.versione ?? diSerie }
}
