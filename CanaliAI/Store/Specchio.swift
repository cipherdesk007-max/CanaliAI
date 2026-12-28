import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Le copie dei modelli aperti nel NOSTRO progetto dei modelli (release "modelli-1", la fa strumenti/copia_modelli.py di la'): si scarica da li' per primo.
/// L'elenco dice solo DOVE sono i pezzi. Quali file, quanto pesano e che impronta hanno sta scritto nell'app: un elenco cambiato non cambia modello,
/// al massimo non vale, e si va all'originale (Hugging Face, revisione fissa: stessi byte, quindi si continua da dove si era). Prove: tools/prove/specchio.
enum Specchio {
    static let release = AINostra.release + "modelli-1/"
    static let elenco = URL(string: release + "modelli.json")!

    struct Pezzo: Codable, Equatable, Sendable { var url: String; var byte: Int64; var sha: String }
    struct File: Codable, Equatable, Sendable { var nome: String; var byte: Int64; var sha: String; var pezzi: [Pezzo] }
    struct Modello: Codable, Equatable, Sendable { var file: [File] }
    typealias Elenco = [String: Modello]

    static func leggi(_ d: Data) -> Elenco? { d.count < 500_000 ? try? JSONDecoder().decode(Elenco.self, from: d) : nil }

    /// I pezzi di un file, in ordine. Conta solo che peso e impronta siano i suoi, non come si chiama. nil = non c'e', o l'elenco non torna: si prende dall'originale.
    static func pezzi(_ e: Elenco?, byte: Int64, sha: String, da: String = release) -> [Pezzo]? {
        guard let f = e?.values.lazy.flatMap(\.file).first(where: { $0.byte == byte && $0.sha == sha }), (1...20).contains(f.pezzi.count) else { return nil }
        var somma: Int64 = 0
        for p in f.pezzi {
            guard p.byte > 0, p.byte <= byte - somma, p.url.hasPrefix(da), !p.url.dropFirst(da.count).contains("/"), !p.url.contains(".."), URL(string: p.url) != nil,
                  p.sha.range(of: "^[0-9a-f]{64}$", options: .regularExpression) != nil else { return nil }
            somma += p.byte
        }
        return somma == byte ? f.pezzi : nil
    }

    /// nil = il progetto non risponde: non e' un guaio, si scarica dall'originale.
    static func scarica(_ richiesta: (URL) -> URLRequest, da u: URL = elenco) async -> Elenco? {
        var r = richiesta(u)
        r.timeoutInterval = 15
        r.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (d, x) = try? await URLSession.shared.data(for: r), (x as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return leggi(d)
    }
}

/// Da che parte si prende un file: il nostro progetto, poi l'originale. Una strada che da' un errore vero si scarta; una che non risponde si puo' riprovare.
struct Strade: Equatable {
    private(set) var nostra: Bool
    private var nostraBuona: Bool, originaleBuona: Bool
    init(nostra: Bool, originale: Bool = true) { self.nostra = nostra; nostraBuona = nostra; originaleBuona = originale }

    /// Dopo un errore. true = c'e' un'altra strada, si riparte subito da li' (da dove si era arrivati). false = decide chi chiama se riprovare.
    /// `avanzato`: qualcosa era arrivato, quindi e' caduta la linea e la strada e' buona.
    mutating func cambia(_ e: Error, avanzato: Bool) -> Bool {
        let t = e as? Trasferimento.Errore
        if case .disco? = t { return false }
        if nostra {
            guard originaleBuona, t != nil || !avanzato else { return false }
            if t != nil { nostraBuona = false }
            nostra = false
            return true
        }
        guard nostraBuona, t != nil || !avanzato else { return false }
        nostra = true
        if t != nil { originaleBuona = false; return true }
        return false       // non rispondono tutti e due: conta come una prova fallita
    }
}

/// Un file del modello, preso da una delle due strade. Tutto in un solo file provvisorio: i pezzi si attaccano li' dentro, senza una seconda copia.
struct ScaricoFile: Sendable {
    let parte: URL
    let byte: Int64
    let sha: String
    /// nil = nel nostro progetto non c'e'
    let pezzi: [Specchio.Pezzo]?
    let originale: URL?
    let richiesta: @Sendable (URL) -> URLRequest
    /// Impronta SHA-256 dei byte da...a del file (a escluso).
    let impronta: @Sendable (URL, Int64, Int64) -> String?

    private var misura: Int64 { max(0, ((try? FileManager.default.attributesOfItem(atPath: parte.path))?[.size] as? NSNumber)?.int64Value ?? 0) }

    /// Finisce il file e controlla l'impronta intera. Se qualcosa e' rovinato butta solo da li' in poi, e lo dice con Errore.rovinato.
    func esegui(nostra: Bool, avanza: @escaping @Sendable (Int64) -> Void, controllo: @Sendable () async -> Void = {}) async throws {
        if misura > byte { try? FileManager.default.removeItem(at: parte) }
        if nostra, let pezzi {
            var inizio: Int64 = 0
            for p in pezzi {
                let fine = inizio + p.byte
                if misura < fine {
                    guard let u = URL(string: p.url) else { throw URLError(.badURL) }
                    try await Trasferimento(parte, da: misura, a: fine, inizio: inizio, avanza: avanza).esegui(richiesta(u))
                    guard impronta(parte, inizio, fine) == p.sha else { try taglia(inizio); throw Trasferimento.Errore.rovinato }
                }
                inizio = fine
            }
        } else if misura < byte {
            guard let originale else { throw URLError(.badURL) }
            try await Trasferimento(parte, da: misura, a: byte, avanza: avanza).esegui(richiesta(originale))
        }
        try Task.checkCancellation()
        await controllo()
        guard impronta(parte, 0, byte) == sha else {
            try Task.checkCancellation()
            try taglia(buoni())
            throw Trasferimento.Errore.rovinato
        }
    }

    /// Quanti byte dall'inizio sono sicuri, secondo le impronte dei pezzi. 0 se non si capisce dov'e' il guasto.
    private func buoni() -> Int64 {
        var n: Int64 = 0
        for p in pezzi ?? [] {
            guard impronta(parte, n, n + p.byte) == p.sha else { return n }
            n += p.byte
        }
        return 0
    }
    private func taglia(_ n: Int64) throws {
        if n == 0 { try? FileManager.default.removeItem(at: parte); return }
        do { let h = try FileHandle(forWritingTo: parte); try h.truncate(atOffset: UInt64(n)); try h.close() } catch { throw Trasferimento.Errore.disco(error.localizedDescription) }
    }
}

/// Un file scaricato su disco, ripartendo dal byte `da`. Non usa memoria: scrive man mano che arriva.
/// `inizio`: dove comincia nel file quello che manda il server (i pezzi si scrivono uno dopo l'altro nello stesso file).
final class Trasferimento: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    enum Errore: LocalizedError {
        case http(Int), disco(String), rovinato
        var definitivo: Bool {
            switch self {
            case .http(let c): return [401, 403, 404, 410].contains(c)
            case .disco: return true
            case .rovinato: return false
            }
        }
        var errorDescription: String? {
            switch self {
            case .http: return "Adesso il modello non si riesce a scaricare: riprova piu' tardi. Quello gia' scaricato resta."
            case .disco: return "Non riesco a scrivere sul telefono: controlla lo spazio libero."
            case .rovinato: return "Un file e' arrivato rovinato: lo riscarico."
            }
        }
        /// Per il diario: il motivo vero, che sullo schermo non serve.
        var tecnico: String {
            switch self {
            case .http(let c): return "il sito risponde \(c)"
            case .disco(let s): return "scrittura: \(s)"
            case .rovinato: return "impronta sbagliata"
            }
        }
    }

    // toccati solo dalla coda (seriale) della sessione, dopo la partenza
    private let parte: URL
    private let fine: Int64
    private let inizio: Int64
    private var scritti: Int64
    private var file: FileHandle?
    private var errore: Error?
    private var attesa: CheckedContinuation<Void, Error>?
    private var ultimo = Date.distantPast
    private var daCapo = false
    private let avanza: @Sendable (Int64) -> Void

    init(_ parte: URL, da: Int64, a: Int64, inizio: Int64 = 0, avanza: @escaping @Sendable (Int64) -> Void) {
        self.parte = parte
        self.scritti = da
        self.fine = a
        self.inizio = inizio
        self.avanza = avanza
    }

    func esegui(_ richiesta: URLRequest) async throws {
        try Task.checkCancellation()
        if !FileManager.default.fileExists(atPath: parte.path) { _ = FileManager.default.createFile(atPath: parte.path, contents: nil) }
        do {
            let h = try FileHandle(forWritingTo: parte)
            try h.seekToEnd()
            file = h
        } catch { throw Errore.disco(error.localizedDescription) }
        var r = richiesta
        if scritti > inizio { r.setValue("bytes=\(scritti - inizio)-", forHTTPHeaderField: "Range") }
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 60
        c.timeoutIntervalForResource = 7 * 86_400
        c.urlCache = nil
        let s = URLSession(configuration: c, delegate: self, delegateQueue: nil)
        defer { s.finishTasksAndInvalidate() }
        let t = s.dataTask(with: r)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in
                attesa = k
                t.resume()
            }
        } onCancel: { t.cancel() }
    }

    /// GitHub e Hugging Face mandano a un altro server: il punto di ripresa va ripetuto anche li'.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        var r = request
        for h in ["Range", "Accept-Encoding"] { r.setValue(task.originalRequest?.value(forHTTPHeaderField: h), forHTTPHeaderField: h) }
        completionHandler(r)
    }

    private func ricomincia() throws {
        try file?.truncate(atOffset: UInt64(inizio))
        scritti = inizio
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let http = response as? HTTPURLResponse
        switch http?.statusCode ?? 0 {
        case 206 where (http?.value(forHTTPHeaderField: "Content-Range") ?? "").hasPrefix("bytes \(scritti - inizio)-"):
            daCapo = false
            completionHandler(.allow)
        case 200:                // non riparte da meta': si ricomincia (solo questo pezzo) quando arrivano davvero i dati
            daCapo = scritti > inizio
            completionHandler(.allow)
        case 206, 416:
            do { try ricomincia(); errore = URLError(.badServerResponse) } catch { errore = Errore.disco(error.localizedDescription) }
            completionHandler(.cancel)
        default:
            errore = Errore.http(http?.statusCode ?? 0)
            completionHandler(.cancel)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard errore == nil else { return }
        do {
            if daCapo { try ricomincia(); daCapo = false }
            guard scritti + Int64(data.count) <= fine else { throw Errore.rovinato }
            try file?.write(contentsOf: data)
            scritti += Int64(data.count)
        } catch {
            errore = error is Errore ? error : Errore.disco(error.localizedDescription)
            dataTask.cancel()
            return
        }
        if Date().timeIntervalSince(ultimo) > 0.3 { ultimo = Date(); avanza(scritti) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        try? file?.close()
        file = nil
        avanza(scritti)
        let e = errore ?? error ?? (scritti == fine ? nil : URLError(.networkConnectionLost))
        if let e { attesa?.resume(throwing: e) } else { attesa?.resume() }
        attesa = nil
    }
}
