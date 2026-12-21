import Foundation
import Network

/// Collegamento con "CanaliAI PC" (training/pc/canaliai_pc.py) sulla stessa rete Wi-Fi.
/// Il PC si annuncia con Bonjour (_canaliai._tcp) e mette il suo IP nel record TXT,
/// cosi' l'app lo trova senza scrivere indirizzi. Il codice di abbinamento protegge l'accesso.
@MainActor
final class PCLink: ObservableObject {
    struct FoundPC: Identifiable, Hashable {
        var id: String { name }
        let name: String
        let baseURL: String   // es. http://192.168.1.5:8765
    }
    struct TrainStatus: Decodable {
        let state: String
        let log: [String]
        let trained: Bool
        let examples: Int
        let mlx_ready: Bool?
        let model_name: String?
    }
    struct ModelFiles: Decodable {
        struct F: Decodable { let name: String; let size: Int64 }
        let name: String
        let files: [F]
    }
    @Published var downloadProgress: Double?

    @Published var found: [FoundPC] = []
    @Published var searching = false
    @Published var status: TrainStatus?
    @Published var message: String?

    private var browser: NWBrowser?

    func startBrowsing() {
        guard browser == nil else { return }
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: "_canaliai._tcp", domain: nil), using: .tcp)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            let pcs: [FoundPC] = results.compactMap { r in
                guard case let .service(name, _, _, _) = r.endpoint else { return nil }
                var ip = "", port = "8765"
                if case let .bonjour(txt) = r.metadata {
                    ip = txt["ip"] ?? ""
                    port = txt["port"] ?? port
                }
                let host = ip.isEmpty ? "\(name).local" : ip
                return FoundPC(name: name, baseURL: "http://\(host):\(port)")
            }
            Task { @MainActor in self?.found = pcs.sorted { $0.name < $1.name } }
        }
        b.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                switch state {
                case .ready: self?.searching = true
                case .failed(let e):
                    self?.searching = false
                    self?.message = "Ricerca non riuscita (\(e)). Controlla Impostazioni > Privacy > Rete locale."
                    self?.stopBrowsing()
                default: break
                }
            }
        }
        b.start(queue: .main)
        browser = b
    }

    func stopBrowsing() {
        browser?.cancel()
        browser = nil
        searching = false
    }

    // MARK: richieste al PC

    private func request(_ base: String, _ path: String, code: String, method: String = "GET",
                         body: Data? = nil, timeout: TimeInterval = 30) async throws -> Data {
        guard let url = URL(string: base + path) else { throw LLMError.unavailable("indirizzo del PC non valido") }
        var req = URLRequest(url: url, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue("Bearer \(code)", forHTTPHeaderField: "Authorization")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            let msg = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])
                .flatMap { $0["error"] as? [String: Any] }?["message"] as? String
            throw LLMError.badResponse(msg ?? "il PC ha risposto \(code)")
        }
        return data
    }

    /// Verifica codice e indirizzo; restituisce il nome del modello che il PC usa.
    func pair(base: String, code: String) async throws -> String {
        let data = try await request(base, "/v1/models", code: code)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let first = (json?["data"] as? [[String: Any]])?.first?["id"] as? String
        return first ?? "canaliai"
    }

    func sendTrainingData(base: String, code: String, file: URL) async throws -> Int {
        let data = try await request(base, "/train/data", code: code, method: "POST",
                                     body: try Data(contentsOf: file), timeout: 120)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return json?["examples"] as? Int ?? 0
    }

    func startTraining(base: String, code: String) async throws {
        _ = try await request(base, "/train/start", code: code, method: "POST", body: Data("{}".utf8))
        try await refresh(base: base, code: code)
    }

    /// Scarica dal PC il modello addestrato (MLX 4-bit) in File > CanaliAI > Models/<nome>.
    /// Restituisce l'ID da usare nel motore MLX ("local:<nome>").
    func downloadModel(base: String, code: String) async throws -> String {
        let info = try JSONDecoder().decode(ModelFiles.self, from: try await request(base, "/model/files", code: code))
        guard !info.files.isEmpty else { throw LLMError.unavailable("il PC non ha ancora un modello pronto per l'iPhone") }
        let total = max(1, info.files.reduce(0) { $0 + $1.size })
        let tmp = MLXEngine.modelsDir.appendingPathComponent(".\(info.name)-download", isDirectory: true)
        let dest = MLXEngine.modelsDir.appendingPathComponent(info.name, isDirectory: true)
        let fm = FileManager.default
        try? fm.removeItem(at: tmp)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        var done: Int64 = 0
        downloadProgress = 0
        defer { downloadProgress = nil }
        for f in info.files {
            guard let enc = f.name.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
                  let url = URL(string: base + "/model/file/" + enc) else { continue }
            var req = URLRequest(url: url, timeoutInterval: 3600)
            req.setValue("Bearer \(code)", forHTTPHeaderField: "Authorization")
            let (file, resp) = try await URLSession.shared.download(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
                throw LLMError.badResponse("download di \(f.name) non riuscito")
            }
            try fm.moveItem(at: file, to: tmp.appendingPathComponent(f.name))
            done += f.size
            downloadProgress = Double(done) / Double(total)
        }
        try? fm.removeItem(at: dest)
        try fm.moveItem(at: tmp, to: dest)
        // il modello resta solo sul telefono: niente backup iCloud di gigabyte
        var rv = URLResourceValues(); rv.isExcludedFromBackup = true
        var d = dest; try? d.setResourceValues(rv)
        return "local:" + info.name
    }

    func refresh(base: String, code: String) async throws {
        let data = try await request(base, "/train/status", code: code)
        status = try JSONDecoder().decode(TrainStatus.self, from: data)
    }
}
