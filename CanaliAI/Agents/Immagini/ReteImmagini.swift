import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Richieste agli archivi: in fila, una alla volta per sito, con il nome dell'app; se il sito dice "aspetta" (429, 503) si aspetta quanto chiede,
/// una volta sola, poi si smette con quel sito. Solo gli indirizzi degli archivi conosciuti.
actor ReteImmagini {
    typealias Scarica = @Sendable (URLRequest) async throws -> (Int, [String: String], Data)
    static let nome = "CanaliAI/3.0 (app per iPhone; cerca immagini libere)"
    /// Le foto di Openverse stanno sui siti dei musei: per quelle vale solo https, con un tetto di peso.
    private static let api: Set<String> = ["it.wikipedia.org", "commons.wikimedia.org", "images-api.nasa.gov", "api.openverse.org"]
    static let pesoMassimo = 14_000_000

    private let scarica: Scarica
    private let pausa: Double
    private var libero: [String: Date] = [:], fermi: [String: Date] = [:]
    private(set) var richieste = 0

    init(pausa: Double = 0.4, scarica: @escaping Scarica = ReteImmagini.vera) { self.pausa = pausa; self.scarica = scarica }

    private static let sessione: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 15
        c.timeoutIntervalForResource = 45
        #if canImport(Darwin)
        c.allowsConstrainedNetworkAccess = false   // con "Risparmio dati" acceso niente foto: si resta sul 3D
        #endif
        return URLSession(configuration: c)
    }()
    static let vera: Scarica = { q in
        let (d, r) = try await sessione.data(for: q)
        guard let h = r as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        var testa: [String: String] = [:]
        for (k, v) in h.allHeaderFields { testa["\(k)".lowercased()] = "\(v)" }
        return (h.statusCode, testa, d)
    }

    func prendi(_ u: URL) async -> Data? {
        guard u.scheme == "https", let host = u.host else { return nil }
        for giro in 0..<2 {
            if let f = fermi[host], f > Date() { return nil }
            let t = max(Date(), libero[host] ?? .distantPast)
            libero[host] = t.addingTimeInterval(Self.api.contains(host) ? pausa * 2 : pausa)
            let a = t.timeIntervalSinceNow
            if a > 0.01 { try? await Task.sleep(nanoseconds: UInt64(a * 1e9)) }
            if Task.isCancelled { return nil }
            var q = URLRequest(url: u)
            q.setValue(Self.nome, forHTTPHeaderField: "User-Agent")
            richieste += 1
            guard let (stato, testa, dati) = try? await scarica(q) else { return nil }
            if (200..<300).contains(stato), dati.count <= Self.pesoMassimo, !Archivi.occupato(dati) { return dati }
            let occupato = (200..<300).contains(stato) && dati.count < 4000 && Archivi.occupato(dati)
            guard stato == 429 || stato == 503 || occupato else { return nil }
            let attesa = testa["retry-after"].flatMap(Double.init) ?? 4
            if giro == 0, attesa <= 20 { libero[host] = Date().addingTimeInterval((attesa + 0.5) * min(1, pausa / 0.4)) } else { fermi[host] = Date().addingTimeInterval(max(attesa, 600)); return nil }
        }
        return nil
    }
}

/// Cassetto delle immagini sul telefono, con un tetto: quando e' pieno escono le piu' vecchie. Accanto a ogni foto resta scritta la provenienza.
struct CassettoImmagini: Sendable {
    let cartella: URL
    var tetto = 250_000_000
    static let durataRisposte: Double = 30 * 86_400

    static let standard = CassettoImmagini(cartella: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("ImmaginiVere", isDirectory: true))

    static func impronta(_ s: String) -> String { String(s.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }, radix: 36) }
    func url(_ nome: String) -> URL { cartella.appendingPathComponent(nome) }
    func leggi(_ nome: String, entro: Double? = nil) -> Data? {
        guard !nome.contains("/"), !nome.contains("..") else { return nil }
        if let e = entro { guard let d = (try? FileManager.default.attributesOfItem(atPath: url(nome).path))?[.modificationDate] as? Date, -d.timeIntervalSinceNow < e else { return nil } }
        return try? Data(contentsOf: url(nome))
    }
    func esiste(_ nome: String) -> Bool { FileManager.default.fileExists(atPath: url(nome).path) }
    @discardableResult func scrivi(_ nome: String, _ d: Data) -> Bool {
        try? FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        return (try? d.write(to: url(nome), options: .atomic)) != nil
    }
    /// `tieni`: i file dei video ancora da girare non si toccano.
    func pulisci(tieni: Set<String> = []) {
        let fm = FileManager.default
        let f = ((try? fm.contentsOfDirectory(atPath: cartella.path)) ?? []).compactMap { n -> (String, Int, Date)? in
            guard let a = try? fm.attributesOfItem(atPath: url(n).path) else { return nil }
            return (n, (a[.size] as? NSNumber)?.intValue ?? 0, a[.modificationDate] as? Date ?? .distantPast)
        }.sorted { $0.2 < $1.2 }
        var tot = f.reduce(0) { $0 + $1.1 }
        for x in f where tot > tetto && !tieni.contains(x.0) { try? fm.removeItem(at: url(x.0)); tot -= x.1 }
    }
}
