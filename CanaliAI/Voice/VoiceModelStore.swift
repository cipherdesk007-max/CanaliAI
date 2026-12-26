import Combine
import CryptoKit
import Foundation

/// Il modello vocale (circa 400 MB). E' gia' dentro l'app: ce lo mette tools/voce_inclusa.sh, con l'elenco di file qui sotto.
/// Se nella build manca o e' rovinato si scarica una volta sola da Hugging Face, e in quel caso
/// riprende da dove si era fermato, controlla lo spazio libero e l'impronta SHA-256 di ogni file.
///
///     @StateObject private var voce = VoiceModelStore.shared   // voce.state guida l'interfaccia
///     Button("Scarica la voce") { voce.download() }
@MainActor
final class VoiceModelStore: ObservableObject {
    static let shared = VoiceModelStore()

    enum State: Equatable {
        case missing
        /// Da 0 a 1, con i megabyte fatti e totali.
        case downloading(fraction: Double, doneMB: Int, totalMB: Int)
        case verifying
        case ready
        case failed(String)

        /// Testo pronto da mostrare.
        var message: String {
            switch self {
            case .missing: "Per una voce naturale scarico il modello vocale (circa \(VoiceModelStore.totalMB) MB, una sola volta). Poi funziona senza internet."
            case .downloading(let f, let d, let t): "Scarico la voce… \(Int(f * 100))% (\(d) di \(t) MB). Tieni aperta l'app: se si interrompe, riprende da qui."
            case .verifying: "Controllo che i file siano integri…"
            case .ready: VoiceModelStore.usaInclusa ? "Voce naturale dentro l'app: funziona senza internet." : "Voce naturale pronta: funziona senza internet."
            case .failed(let m): m
            }
        }
    }

    @Published private(set) var state: State = VoiceModelStore.isReady ? .ready : .missing
    private var task: Task<Void, Never>?

    /// Avvia o riprende il download. Se e' gia' in corso non fa niente. `wifiOnly`: quando parte da solo non consuma i dati del cellulare.
    func download(wifiOnly: Bool = false) {
        guard task == nil else { return }
        if Self.isReady { state = .ready; return }
        state = .downloading(fraction: 0, doneMB: 0, totalMB: Self.totalMB)
        task = Task { [weak self] in
            do {
                try await Self.fetchAll(wifiOnly: wifiOnly) { s in Task { @MainActor in self?.show(s) } }
                self?.finish(.ready)
            } catch {
                self?.finish(error is CancellationError || (error as? URLError)?.code == .cancelled ? .missing : .failed(Self.explain(error)))
            }
        }
    }

    /// Come `download()`, ma aspetta la fine: true se la voce e' pronta.
    func downloadAndWait(wifiOnly: Bool = false) async -> Bool {
        download(wifiOnly: wifiOnly)
        if let t = task { await withTaskCancellationHandler { await t.value } onCancel: { t.cancel() } }
        return Self.isReady
    }

    /// Ferma il download; la parte gia' scaricata resta.
    func cancel() { task?.cancel() }

    /// Cancella il modello e libera lo spazio.
    func delete() {
        task?.cancel()
        try? FileManager.default.removeItem(at: Self.scaricata)
        if task == nil { state = Self.isReady ? .ready : .missing }
    }

    private func show(_ s: State) {
        // un avviso in ritardo non deve sostituire l'esito finale
        if task != nil { state = s }
    }

    private func finish(_ s: State) { task = nil; state = s }

    // MARK: - File

    struct RemoteFile: Sendable {
        let path: String
        let bytes: Int
        let sha256: String
    }

    /// Versione fissata: nomi, dimensioni e impronte sono quelli di questo commit.
    nonisolated static let revision = "aafc6e32416a594460b32413efc49d7fe4ce6d46"
    /// Un deposito solo: quello col nome originale, "Supertone/supertonic-3", adesso e' un altro e questa versione non ce l'ha.
    /// Per una riserva vera serve una copia nostra degli stessi file: basta aggiungerla qui.
    nonisolated private static let repositories = ["supertone-oss-archive/supertonic-3"]
    nonisolated static let files: [RemoteFile] = [
        .init(path: "onnx/duration_predictor.onnx", bytes: 3_700_147, sha256: "c3eb91414d5ff8a7a239b7fe9e34e7e2bf8a8140d8375ffb14718b1c639325db"),
        .init(path: "onnx/text_encoder.onnx", bytes: 36_416_150, sha256: "c7befd5ea8c3119769e8a6c1486c4edc6a3bc8365c67621c881bbb774b9902ff"),
        .init(path: "onnx/vector_estimator.onnx", bytes: 256_534_781, sha256: "883ac868ea0275ef0e991524dc64f16b3c0376efd7c320af6b53f5b780d7c61c"),
        .init(path: "onnx/vocoder.onnx", bytes: 101_424_195, sha256: "085de76dd8e8d5836d6ca66826601f615939218f90e519f70ee8a36ed2a4c4ba"),
        .init(path: "onnx/unicode_indexer.json", bytes: 277_676, sha256: "9bf7346e43883a81f8645c81224f786d43c5b57f3641f6e7671a7d6c493cb24f"),
        .init(path: "voice_styles/F1.json", bytes: 292_046, sha256: "bbdec6ee00231c2c742ad05483df5334cab3b52fda3ba38e6a07059c4563dbc2"),
        .init(path: "voice_styles/F2.json", bytes: 292_423, sha256: "7c722c6a72707b1a77f035d67f0d1351ba187738e06f7683e8c72b1df3477fc6"),
        .init(path: "voice_styles/F3.json", bytes: 290_794, sha256: "12f6ef2573baa2defa1128069cb59f203e3ab67c92af77b42df8a0e3a2f7c6ab"),
        .init(path: "voice_styles/F4.json", bytes: 291_808, sha256: "c2fa764c1225a76dfc3e2c73e8aa4f70d9ee48793860eb34c295fff01c2e032b"),
        .init(path: "voice_styles/F5.json", bytes: 291_479, sha256: "45966e73316415626cf41a7d1c6f3b4c70dbc1ba2bee5c1978ef0ce33244fc8d"),
        .init(path: "voice_styles/M1.json", bytes: 291_748, sha256: "e35604687f5d23694b8e91593a93eec0e4eca6c0b02bb8ed69139ab2ea6b0a5b"),
        .init(path: "voice_styles/M2.json", bytes: 292_055, sha256: "b76cbf62bac707c710cf0ae5aba5e31eea1a6339a9734bfae33ab98499534a50"),
        .init(path: "voice_styles/M3.json", bytes: 290_198, sha256: "ea1ac35ccb91b0d7ecad533a2fbd0eec10c91513d8951e3b25fbba99954e159b"),
        .init(path: "voice_styles/M4.json", bytes: 291_522, sha256: "ca8eefad4fcd989c9379032ff3e50738adc547eeb5e221b82593a6d7b3bac303"),
        .init(path: "voice_styles/M5.json", bytes: 291_469, sha256: "dd22b92740314321f8ae11c5e87f8dd60d060f15dd3a632b5adf77f471f77af2"),
    ]
    nonisolated static var totalBytes: Int { files.reduce(0) { $0 + $1.bytes } }
    nonisolated static var totalMB: Int { totalBytes / 1_000_000 }

    /// Application Support/Voce/supertonic-3: non finisce nei backup e non si vede nell'app File.
    nonisolated static var scaricata: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Voce/supertonic-3", isDirectory: true)
    }

    /// Dentro l'app, in sola lettura: non si copia.
    nonisolated static let inclusa = Bundle.main.bundleURL.appendingPathComponent("VoceInclusa", isDirectory: true)
    nonisolated static let chiaveInclusa = "voce|" + revision
    /// Il pacchetto non cambia mentre l'app gira: si guarda una volta.
    nonisolated static let inclusaIntera = intera(inclusa)
    nonisolated static var usaInclusa: Bool { inclusaIntera && !Inclusi.rovinato(chiaveInclusa) }
    /// Da dove si legge: prima quella dentro l'app, poi quella scaricata.
    nonisolated static var directory: URL { usaInclusa ? inclusa : scaricata }

    nonisolated static func url(_ path: String) -> URL { scaricata.appendingPathComponent(path) }

    /// Tutti i file presenti con la dimensione giusta (l'impronta e' stata controllata alla fine del download).
    nonisolated static func intera(_ d: URL) -> Bool { files.allSatisfy { size(d.appendingPathComponent($0.path)) == $0.bytes } }
    nonisolated static var isReady: Bool { usaInclusa || intera(scaricata) }
    /// Rilegge tutto e confronta le impronte. Qualche secondo: mai sul thread delle schermate.
    nonisolated static func inclusaBuona() -> Bool { inclusaIntera && files.allSatisfy { (try? sha256(inclusa.appendingPathComponent($0.path))) == $0.sha256 } }

    nonisolated private static func size(_ u: URL) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: u.path))?[.size] as? NSNumber)?.intValue ?? 0
    }

    // MARK: - Download

    enum StoreError: LocalizedError {
        case space(needMB: Int, freeMB: Int), server(Int), corrupted(String)
        var errorDescription: String? {
            switch self {
            case .space(let n, let f): "Spazio insufficiente: servono circa \(n) MB liberi, ora ce ne sono \(f). Libera spazio in Impostazioni > Generali > Spazio iPhone e riprova."
            case .server(let c): c == 429
                ? "Il sito del modello ha ricevuto troppe richieste. Riprova tra qualche minuto: riprende da qui."
                : "Il sito del modello ha risposto con un errore (\(c)). Riprova piu' tardi: riprende da qui."
            case .corrupted(let f): "Il file \(f) e' arrivato rovinato e l'ho cancellato. Tocca di nuovo Scarica."
            }
        }
    }

    nonisolated static func explain(_ e: Error) -> String {
        if let s = e as? StoreError { return s.errorDescription ?? "Download non riuscito." }
        if let u = e as? URLError {
            switch u.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                return "Connessione assente. Controlla la rete e tocca di nuovo Scarica: riprende da dove si era fermato."
            case .timedOut: return "La rete e' troppo lenta e il download si e' fermato. Riprova: riprende da qui."
            default: break
            }
        }
        let n = e as NSError
        if n.domain == NSPOSIXErrorDomain, n.code == 28 { return "Lo spazio sull'iPhone e' finito durante il download. Libera spazio e riprova." }
        if n.domain == NSCocoaErrorDomain, n.code == NSFileWriteOutOfSpaceError { return "Lo spazio sull'iPhone e' finito durante il download. Libera spazio e riprova." }
        return "Download della voce non riuscito: \(e.localizedDescription) Riprova: riprende da dove si era fermato."
    }

    nonisolated private static func fetchAll(wifiOnly: Bool, _ report: @escaping @Sendable (State) -> Void) async throws {
        let fm = FileManager.default
        var dir = scaricata
        for d in ["onnx", "voice_styles"] { try fm.createDirectory(at: dir.appendingPathComponent(d), withIntermediateDirectories: true) }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)

        let missing = files.filter { size(url($0.path)) != $0.bytes }
        var done = totalBytes - missing.reduce(0) { $0 + $1.bytes }
        let left = missing.reduce(0) { $0 + max(0, $1.bytes - size(part($1))) }
        // margine per il sistema: iOS si comporta male col disco pieno
        let need = left + 200_000_000
        if left > 0, let free = freeBytes(), free < need { throw StoreError.space(needMB: need / 1_000_000, freeMB: free / 1_000_000) }

        for f in missing {
            let before = done
            try await fetch(f, wifiOnly: wifiOnly) { got in
                let now = before + got
                report(.downloading(fraction: Double(now) / Double(totalBytes), doneMB: now / 1_000_000, totalMB: totalMB))
            }
            if f.bytes > 50_000_000 { report(.verifying) }
            let p = part(f)
            guard try sha256(p) == f.sha256 else {
                try? fm.removeItem(at: p)
                throw StoreError.corrupted((f.path as NSString).lastPathComponent)
            }
            let to = url(f.path)
            try? fm.removeItem(at: to)
            try fm.moveItem(at: p, to: to)
            done += f.bytes
        }
    }

    nonisolated private static func part(_ f: RemoteFile) -> URL { url(f.path + ".parte") }

    nonisolated private static func freeBytes() -> Int? {
        let v = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        // in alcuni contenitori la prima chiave vale 0: allora si usa quella semplice
        if let a = v?.volumeAvailableCapacityForImportantUsage, a > 0 { return Int(a) }
        return v?.volumeAvailableCapacity
    }

    /// Un file, con ripresa e qualche nuovo tentativo se la rete cade.
    nonisolated private static func fetch(_ f: RemoteFile, wifiOnly: Bool, progress: @escaping @Sendable (Int) -> Void) async throws {
        let p = part(f)
        if size(p) > f.bytes { try? FileManager.default.removeItem(at: p) }
        var last: Error = URLError(.unknown)
        var attempt = 0, reached = size(p)
        while attempt < 6 {
            defer { attempt += 1 }
            try Task.checkCancellation()
            if size(p) == f.bytes { return }
            // finche' si va avanti, le cadute di rete non contano come tentativi falliti
            if size(p) > reached + 1_000_000 { reached = size(p); attempt = 1 }
            if attempt > 0 { try await Task.sleep(nanoseconds: UInt64(min(20, 2 << attempt)) * 1_000_000_000) }
            let repo = repositories[attempt % repositories.count]
            guard let u = URL(string: "https://huggingface.co/\(repo)/resolve/\(revision)/\(f.path)") else { continue }
            do {
                try await PartialDownload(url: u, file: p, limit: f.bytes, wifiOnly: wifiOnly, progress: progress).run()
                if size(p) == f.bytes { return }
                last = URLError(.networkConnectionLost)
            } catch let e as StoreError {
                last = e
            } catch let e as URLError where e.code != .cancelled {
                last = e
            }
            // ogni altro errore (annullato, disco pieno) ferma subito
        }
        throw last
    }

    nonisolated private static func sha256(_ u: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: u)
        defer { try? h.close() }
        var sha = SHA256()
        while try autoreleasepool(invoking: { () throws -> Bool in
            guard let d = try h.read(upToCount: 4_194_304), !d.isEmpty else { return false }
            sha.update(data: d)
            return true
        }) {}
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Scarica in coda a un file parziale, chiedendo al server solo quello che manca.
private final class PartialDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let url: URL, file: URL, limit: Int, wifiOnly: Bool
    private let progress: @Sendable (Int) -> Void
    // toccati solo dalla coda (seriale) della sessione, dopo l'avvio
    private var handle: FileHandle?
    private var got = 0, shown = 0
    private var failure: Error?
    private let lock = NSLock()
    private var task: URLSessionDataTask?
    private var cancelled = false
    private var continuation: CheckedContinuation<Void, Error>?

    init(url: URL, file: URL, limit: Int, wifiOnly: Bool, progress: @escaping @Sendable (Int) -> Void) {
        self.url = url; self.file = file; self.limit = limit; self.wifiOnly = wifiOnly; self.progress = progress
    }

    func run() async throws {
        if !FileManager.default.fileExists(atPath: file.path) { _ = FileManager.default.createFile(atPath: file.path, contents: nil) }
        let h = try FileHandle(forWritingTo: file)
        got = Int(try h.seekToEnd())
        shown = got
        handle = h
        var req = URLRequest(url: url)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        // senza compressione: le posizioni nel file devono restare quelle vere
        req.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        if got > 0 { req.setValue("bytes=\(got)-", forHTTPHeaderField: "Range") }
        let conf = URLSessionConfiguration.ephemeral
        conf.timeoutIntervalForRequest = 60
        conf.allowsExpensiveNetworkAccess = !wifiOnly
        conf.timeoutIntervalForResource = 6 * 3_600
        let session = URLSession(configuration: conf, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let t = session.dataTask(with: req)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
                lock.lock()
                continuation = c
                task = t
                let stop = cancelled
                lock.unlock()
                t.resume()
                if stop { t.cancel() }
            }
        } onCancel: {
            lock.lock()
            cancelled = true
            let t = task
            lock.unlock()
            t?.cancel()
        }
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let http = response as? HTTPURLResponse
        let code = http?.statusCode ?? 0
        do {
            if code == 206, let r = http?.value(forHTTPHeaderField: "Content-Range"), r.hasPrefix("bytes \(got)-") {
                // riprende proprio da dove si era fermato
            } else if code == 200 || code == 206 || code == 416 {
                // il server riparte dall'inizio (o da un punto diverso): si butta la parte vecchia
                try handle?.truncate(atOffset: 0)
                got = 0
                if code != 200 { throw URLError(.networkConnectionLost) }
            } else {
                throw VoiceModelStore.StoreError.server(code)
            }
            completionHandler(.allow)
        } catch {
            failure = error
            completionHandler(.cancel)
        }
    }

    func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard failure == nil else { return }
        do {
            guard got + data.count <= limit else { throw VoiceModelStore.StoreError.corrupted(url.lastPathComponent) }
            try handle?.write(contentsOf: data)
            got += data.count
            if got - shown > 1_000_000 || got == limit { shown = got; progress(got) }
        } catch {
            if case VoiceModelStore.StoreError.corrupted = error { try? handle?.truncate(atOffset: 0) }
            failure = error
            dataTask.cancel()
        }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        try? handle?.close()
        handle = nil
        lock.lock()
        let c = continuation
        continuation = nil
        lock.unlock()
        if let e = failure ?? error { c?.resume(throwing: e) } else { c?.resume() }
    }
}
