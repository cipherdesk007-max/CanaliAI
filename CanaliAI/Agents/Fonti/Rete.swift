import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Richieste educate verso i siti pubblici: un nome vero, una pausa tra una richiesta e l'altra, robots.txt (RFC 9309), stop quando il
/// sito dice basta (429, 503) o non ci vuole (401, 402, 403, 451). Niente blocchi, abbonamenti o captcha aggirati: si cambia fonte.
actor ReteFonti {
    static let shared = ReteFonti()
    static let nome = "CanaliAI"

    enum Modo { case api      // servizio pubblico documentato: valgono le sue regole (pausa e limiti), non robots.txt
        case pagina           // pagina trovata da noi: robots.txt sempre
        case utente }         // link mandato dall'utente: una lettura sola, come farebbe un browser
    enum Motivo: Error, Equatable { case offline, robots, limite, bloccato(Int), nonPubblico, troppoGrande, errore }
    struct Risposta: Sendable { var dati: Data; var tipo: String; var url: URL; var vecchia = false }
    /// (stato, intestazioni in minuscolo, dati). Si cambia nelle prove.
    typealias Scarica = @Sendable (URLRequest) async throws -> (Int, [String: String], Data)

    private let scarica: Scarica
    private let cassetto: Cassetto
    private let attesaMassima: Double
    private var libero: [String: Date] = [:]        // quando si puo' richiamare un sito
    private var fermi: [String: Date] = [:]         // siti che hanno detto basta, fino a quando
    private var robots: [String: (Robots, Date)] = [:]
    private var muti: [String: Date] = [:]          // robots.txt che non ha risposto, fino a quando non si richiede
    /// Percorsi che questi siti vietano: non si aprono mai da soli, anche se il robots.txt quel giorno non risponde.
    private static let vietati: [String: [String]] = ["treccani.it": ["/sys-map/", "/.well-known/", "/enciclopedia/unita-operativa-2/", "/archivio/etimologia-fittizia/", "/api/", "/data-archive/", "/protected-archives/"]]
    static func vietato(_ u: URL) -> Bool {
        let via = (u.path.removingPercentEncoding ?? u.path).lowercased() + "/"
        return vietati[Fiducia.dominio(u.host ?? "")]?.contains { via.hasPrefix($0) } ?? false
    }
    /// L'ultima richiesta andata a buon fine o no: serve a dire "sei senza internet" invece di "non trovo niente".
    private(set) var senzaRete = false
    /// Ultima volta che l'enciclopedia ha risposto davvero (non una copia vecchia). Serve a distinguere "nome sconosciuto" da "non posso saperlo".
    private(set) var enciclopedia = Date.distantPast
    /// Un sito ci ha chiesto di aspettare: "riprova tra poco" invece di "non trovo niente".
    var frenata: Bool { fermi.contains { $0.value > Date() && frenati.contains($0.key) } }
    private var frenati: Set<String> = []
    /// Richieste uscite davvero e byte arrivati (anche robots.txt e rimandi): chi cerca ci fa il suo tetto.
    private(set) var usata = (richieste: 0, byte: 0)
    private func manda(_ q: URLRequest) async throws -> (Int, [String: String], Data) {
        usata.richieste += 1
        let r = try await scarica(q)
        usata.byte += r.2.count
        return r
    }
    /// Una pagina che al posto del contenuto chiede di dimostrare di essere una persona. Non si risponde e non si riprova: si cambia fonte.
    static func verifica(_ d: Data) -> Bool {
        guard d.count < 120_000 else { return false }
        return String(decoding: d, as: UTF8.self).range(of: #"anomaly-modal|cf-challenge|<title>\s*Just a moment|captcha-delivery\.com|px-captcha|bots use DuckDuckGo"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    init(cassetto: Cassetto = .shared, attesaMassima: Double = 12, scarica: @escaping Scarica = ReteFonti.vera) {
        self.cassetto = cassetto; self.attesaMassima = attesaMassima; self.scarica = scarica
    }

    // MARK: - Indirizzi

    /// Solo siti pubblici con un nome: mai la rete di casa, indirizzi numerici, porte strane o password nell'indirizzo.
    static func pubblico(_ u: URL) -> URL? {
        guard var c = URLComponents(url: u, resolvingAgainstBaseURL: true), let s = c.scheme?.lowercased(), s == "http" || s == "https",
              c.user == nil, c.password == nil, c.port == nil || c.port == 443 || c.port == 80 else { return nil }
        var h = (c.host ?? "").lowercased()
        while h.hasSuffix(".") { h.removeLast() }
        guard h.contains("."), !h.contains(":"), !h.contains("%"), let fine = h.split(separator: ".").last, fine.contains(where: \.isLetter), !fine.hasPrefix("0x"),
              !["local", "localhost", "internal", "lan", "home", "arpa", "intranet", "test", "invalid", "onion"].contains(String(fine)) else { return nil }
        c.scheme = "https"; c.port = nil; c.fragment = nil; c.host = h
        return c.url
    }

    private static func pausa(_ host: String) -> Double {
        if host.hasSuffix("gdeltproject.org") { return 5.5 }   // GDELT: una richiesta ogni 5 secondi
        return 1
    }

    // MARK: - Lettura

    /// `durata`: per quanti secondi la risposta resta buona su disco (0 = non si conserva).
    /// `trovata`: una pagina che viene dai risultati di una ricerca. Se il robots.txt non risponde (tempo scaduto) si aprono solo quelle.
    func prendi(_ url: URL, modo: Modo, durata: Double = 0, trovata: Bool = false) async -> Result<Risposta, Motivo> {
        guard let u = Self.pubblico(url) else { return .failure(.nonPubblico) }
        if modo != .utente, Self.vietato(u) { return .failure(.robots) }
        if durata > 0, let v = cassetto.leggi(u.absoluteString), !(modo == .api && Self.rotta(v.dati)) { segna(u); return .success(Risposta(dati: v.dati, tipo: v.tipo, url: u)) }
        let r = await rete(u, modo: modo, trovata: trovata)
        switch r {
        case .success(let x):
            senzaRete = false
            segna(u)
            if durata > 0 { cassetto.scrivi(u.absoluteString, x.dati, tipo: x.tipo, durata: durata) }
            return r
        case .failure(let m):
            if m == .offline { senzaRete = true }
            // senza rete (o col sito fermo) va bene anche una copia un po' vecchia
            if durata > 0, m == .offline || m == .limite || m == .errore, let v = cassetto.leggi(u.absoluteString, scaduta: true) {
                return .success(Risposta(dati: v.dati, tipo: v.tipo, url: u, vecchia: true))
            }
            return r
        }
    }

    /// L'enciclopedia risponde 200 anche quando dice "troppo occupata, riprova": presa per buona restava su disco una settimana, e quella domanda non trovava piu' niente.
    static func rotta(_ d: Data) -> Bool { d.starts(with: Data(#"{"error""#.utf8)) }

    private func segna(_ u: URL) { if u.host?.hasSuffix("wikipedia.org") == true { enciclopedia = Date() } }

    private func rete(_ inizio: URL, modo: Modo, trovata: Bool) async -> Result<Risposta, Motivo> {
        var u = inizio, riprovato = false
        for _ in 0..<6 {
            let host = u.host ?? ""
            if let f = fermi[host] { if f > Date() { return .failure(.limite) }; fermi[host] = nil }
            if modo != .utente, Self.vietato(u) { return .failure(.robots) }
            if modo == .pagina {
                switch await regole(host, trovata: trovata) {
                case .failure(let m): return .failure(m)
                case .success(let r):
                    guard r.permette(u, agente: Self.nome) else { return .failure(.robots) }
                    if let d = r.pausa(Self.nome), d > Self.pausa(host) {
                        guard d <= 30 else { return .failure(.robots) }   // chiede pause che qui non si possono rispettare
                        await turno(host, d)
                    } else { await turno(host, Self.pausa(host)) }
                }
            } else { await turno(host, Self.pausa(host)) }
            if Task.isCancelled { return .failure(.errore) }
            var q = URLRequest(url: u)
            q.setValue(modo == .api ? "application/json, application/xml, text/xml, */*" : "text/html,application/xhtml+xml,application/rss+xml,application/atom+xml;q=0.9", forHTTPHeaderField: "Accept")
            let r: (Int, [String: String], Data)
            do { r = try await manda(q) } catch { return .failure(Self.fuoriRete(error) ? .offline : .errore) }
            switch r.0 {
            // 202 a una lettura = "ci sto pensando", di solito perche' ti prende per un robot: non e' una risposta
            case 202: fermi[host] = Date().addingTimeInterval(3600); return .failure(.bloccato(202))
            case 200..<300:
                if modo == .pagina, Self.verifica(r.2) { fermi[host] = Date().addingTimeInterval(3600); return .failure(.bloccato(r.0)) }
                guard r.2.count <= 6_000_000 else { return .failure(.troppoGrande) }
                if r.1["tdm-reservation"] == "1" { return .failure(.robots) }
                if modo == .api, Self.rotta(r.2) {
                    if riprovato { return .failure(.errore) }
                    riprovato = true
                    libero[host] = Date().addingTimeInterval(min(4, attesaMassima / 3))
                    continue
                }
                return .success(Risposta(dati: r.2, tipo: (r.1["content-type"] ?? "").lowercased() + (r.1["x-robots-tag"].map { $0.contains("noarchive") ? ";noarchive" : "" } ?? ""), url: u))
            case 300..<400:
                guard let l = r.1["location"], let n = URL(string: l, relativeTo: u).flatMap({ Self.pubblico($0.absoluteURL) }) else { return .failure(.nonPubblico) }
                u = n
            case 429, 503:
                let attesa = Self.attesa(r.1["retry-after"])
                if !riprovato, let a = attesa, a <= attesaMassima {   // il sito dice quanto aspettare: una prova sola
                    riprovato = true
                    libero[host] = Date().addingTimeInterval(a + 0.5)
                } else {
                    fermi[host] = Date().addingTimeInterval(max(attesa ?? 0, 300))
                    frenati.insert(host)
                    return .failure(.limite)
                }
            case 401, 402, 403, 451:
                if r.0 != 402 { fermi[host] = Date().addingTimeInterval(3600) }
                return .failure(.bloccato(r.0))
            default: return .failure(.errore)
            }
        }
        return .failure(.errore)
    }

    /// Prenota il prossimo momento libero del sito e aspetta: richieste in fila, mai tutte insieme.
    private func turno(_ host: String, _ pausa: Double) async {
        let t = max(Date(), libero[host] ?? .distantPast)
        libero[host] = t.addingTimeInterval(pausa)
        let a = t.timeIntervalSinceNow
        if a > 0.01 { try? await Task.sleep(nanoseconds: UInt64(a * 1e9)) }
    }

    private func regole(_ host: String, trovata: Bool) async -> Result<Robots, Motivo> {
        if let (r, quando) = robots[host], quando.timeIntervalSinceNow > -86_400 { return .success(r) }
        let chiave = "robots:" + host
        if let v = cassetto.leggi(chiave) { let r = Robots(String(decoding: v.dati, as: UTF8.self)); robots[host] = (r, Date()); return .success(r) }
        let muto: Result<Robots, Motivo> = trovata ? .success(Robots("")) : .failure(.robots)
        if let f = muti[host], f > Date() { return muto }
        guard let inizio = URL(string: "https://\(host)/robots.txt") else { return .failure(.errore) }
        var u = inizio
        for _ in 0..<5 {
            await turno(u.host ?? host, 0.3)
            let r: (Int, [String: String], Data)
            var q = URLRequest(url: u); q.timeoutInterval = 6
            do { r = try await manda(q) } catch {
                if Self.fuoriRete(error) { return .failure(.offline) }
                muti[host] = Date().addingTimeInterval(600)
                return muto
            }
            if (300..<400).contains(r.0), let n = r.1["location"].flatMap({ URL(string: $0, relativeTo: u) }).flatMap({ Self.pubblico($0.absoluteURL) }) { u = n; continue }
            // RFC 9309: 4xx = nessuna regola; 5xx (e 429) = non si sa, quindi non si entra
            if r.0 == 429 || r.0 >= 500 { return .failure(.robots) }
            let testo = (200..<300).contains(r.0) ? String(decoding: r.2.prefix(512_000), as: UTF8.self) : ""
            let x = Robots(testo)
            robots[host] = (x, Date())
            cassetto.scrivi(chiave, Data(testo.utf8), tipo: "text/plain", durata: 86_400)
            return .success(x)
        }
        return .success(Robots(""))
    }

    private static func attesa(_ s: String?) -> Double? {
        guard let s = s?.trimmingCharacters(in: .whitespaces) else { return nil }
        if let n = Double(s) { return n >= 0 ? n : nil }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(secondsFromGMT: 0); f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f.date(from: s).map { max(0, $0.timeIntervalSinceNow) }
    }
    private static func fuoriRete(_ e: Error) -> Bool {
        guard let u = e as? URLError else { return false }
        return [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff, .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost].contains(u.code)
    }

    // MARK: - La rete vera

    /// I rimandi si seguono a mano: ogni nuovo indirizzo passa dagli stessi controlli.
    private final class Fermo: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
    private static let delegato = Fermo()
    private static let sessione: URLSession = {
        let c = URLSessionConfiguration.ephemeral   // niente cookie, niente tracce tra un sito e l'altro
        c.timeoutIntervalForRequest = 10
        c.timeoutIntervalForResource = 25
        c.httpShouldSetCookies = false
        c.httpCookieAcceptPolicy = .never
        c.httpAdditionalHeaders = ["User-Agent": "CanaliAI/1.0 (iOS app; divulgazione)", "Accept-Language": "it-IT,it;q=0.9,en;q=0.6"]
        return URLSession(configuration: c, delegate: delegato, delegateQueue: nil)
    }()
    static let vera: Scarica = { q in
        let (d, r) = try await sessione.data(for: q, delegate: delegato)
        guard let h = r as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        var testa: [String: String] = [:]
        for (k, v) in h.allHeaderFields { testa["\(k)".lowercased()] = "\(v)" }
        return (h.statusCode, testa, d)
    }
}

/// robots.txt secondo la RFC 9309: gruppo con il nostro nome (se no "*"), vince la regola piu' lunga, a parita' "Allow".
struct Robots: Sendable {
    private var gruppi: [(agenti: [String], regole: [(si: Bool, via: String)], pausa: Double?)] = []

    init(_ testo: String) {
        var aperto = false
        for riga in testo.split(whereSeparator: { $0.isNewline }) {
            let r = riga.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0]
            guard let p = r.firstIndex(of: ":") else { continue }
            let k = r[..<p].trimmingCharacters(in: .whitespaces).lowercased(), v = r[r.index(after: p)...].trimmingCharacters(in: .whitespaces)
            switch k {
            case "user-agent":
                if aperto, !gruppi.isEmpty { gruppi[gruppi.count - 1].agenti.append(v.lowercased()) } else { gruppi.append(([v.lowercased()], [], nil)) }
                aperto = true
            case "allow", "disallow":
                aperto = false
                if !v.isEmpty, !gruppi.isEmpty { gruppi[gruppi.count - 1].regole.append((k == "allow", v)) }
            case "crawl-delay":
                aperto = false
                if !gruppi.isEmpty { gruppi[gruppi.count - 1].pausa = Double(v) }
            default: break
            }
        }
    }
    private func miei(_ agente: String) -> [(agenti: [String], regole: [(si: Bool, via: String)], pausa: Double?)] {
        let a = agente.lowercased(), propri = gruppi.filter { $0.agenti.contains(a) }
        return propri.isEmpty ? gruppi.filter { $0.agenti.contains("*") } : propri
    }
    func pausa(_ agente: String) -> Double? { miei(agente).compactMap(\.pausa).max() }

    func permette(_ u: URL, agente: String) -> Bool {
        let c = URLComponents(url: u, resolvingAgainstBaseURL: true)
        var via = c?.percentEncodedPath ?? "/"
        if via.isEmpty { via = "/" }
        if let q = c?.percentEncodedQuery { via += "?" + q }
        if via == "/robots.txt" { return true }
        var lunga = -1, esito = true
        for g in miei(agente) { for r in g.regole where Self.vale(r.via, via) {
            let n = r.via.utf8.count
            if n > lunga || (n == lunga && r.si) { lunga = n; esito = r.si }
        } }
        return esito
    }
    /// "*" = qualunque cosa, "$" = fine. Senza espressioni regolari: una regola strana non puo' bloccare l'app.
    static func vale(_ regola: String, _ via: String) -> Bool {
        func n(_ s: String) -> [UInt8] { Array((s.removingPercentEncoding ?? s).utf8) }
        var r = n(regola); let v = n(via)
        let fine = r.last == 36
        if fine { r.removeLast() } else { r.append(42) }
        var i = 0, j = 0, stella = -1, segno = 0
        while j < v.count {
            if i < r.count, r[i] == 42 { stella = i; segno = j; i += 1 }
            else if i < r.count, r[i] == v[j] { i += 1; j += 1 }
            else if stella >= 0 { i = stella + 1; segno += 1; j = segno }
            else { return false }
        }
        while i < r.count, r[i] == 42 { i += 1 }
        return i == r.count
    }
}

/// Copie su disco con scadenza e tetto di spazio, nella cartella Caches (iOS la puo' svuotare quando serve spazio).
final class Cassetto: @unchecked Sendable {
    static let shared = Cassetto(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("fonti", isDirectory: true))
    struct Voce { var dati: Data; var tipo: String; var salvata: Date }
    private struct Testa: Codable { var chiave: String; var tipo: String; var salvata: Date; var scade: Date }

    let cartella: URL
    let tetto: Int
    /// Quanto puo' essere vecchia una copia usata senza internet.
    static let vecchiaia: Double = 45 * 86_400
    private let serratura = NSLock()
    init(_ cartella: URL, tetto: Int = SpazioFonti.pagine) {
        self.cartella = cartella; self.tetto = tetto
        try? FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
    }

    private func file(_ chiave: String) -> URL {
        var h: UInt64 = 14_695_981_039_346_656_037   // FNV-1a: nome corto e sempre uguale
        for b in chiave.utf8 { h = (h ^ UInt64(b)) &* 1_099_511_628_211 }
        return cartella.appendingPathComponent(String(h, radix: 16))
    }
    func leggi(_ chiave: String, scaduta: Bool = false, adesso: Date = Date()) -> Voce? {
        serratura.lock(); defer { serratura.unlock() }
        let f = file(chiave)
        guard let d = try? Data(contentsOf: f), let a = d.firstIndex(of: 10), let t = try? JSONDecoder().decode(Testa.self, from: d[d.startIndex..<a]), t.chiave == chiave else { return nil }
        guard t.scade > adesso || (scaduta && adesso.timeIntervalSince(t.salvata) < Self.vecchiaia) else { return nil }
        return Voce(dati: Data(d[d.index(after: a)...]), tipo: t.tipo, salvata: t.salvata)
    }
    func scrivi(_ chiave: String, _ dati: Data, tipo: String, durata: Double, adesso: Date = Date()) {
        guard dati.count < tetto / 4, let t = try? JSONEncoder().encode(Testa(chiave: chiave, tipo: tipo, salvata: adesso, scade: adesso.addingTimeInterval(durata))) else { return }
        serratura.lock(); defer { serratura.unlock() }
        try? (t + Data([10]) + dati).write(to: file(chiave), options: .atomic)
        pota()
    }
    /// Sopra il tetto si tolgono le copie piu' vecchie.
    private func pota() {
        let k: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let f = ((try? FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: Array(k))) ?? []).map { u -> (u: URL, n: Int, d: Date) in
            let v = try? u.resourceValues(forKeys: k)
            return (u, v?.fileSize ?? 0, v?.contentModificationDate ?? .distantPast)
        }
        var n = f.reduce(0) { $0 + $1.n }
        guard n > tetto else { return }
        for x in f.sorted(by: { $0.d < $1.d }) where n > tetto * 8 / 10 { try? FileManager.default.removeItem(at: x.u); n -= x.n }
    }
    func svuota() {
        serratura.lock(); defer { serratura.unlock() }
        for u in (try? FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: u) }
    }
}
