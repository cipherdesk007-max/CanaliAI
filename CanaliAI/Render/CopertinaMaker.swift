import UIKit
import WebKit

/// Copertine vere: il soggetto 3D della scena ritagliato e poche parole enormi (Resources/Scene/copertina.js le disegna e le misura
/// a 160 pixel, la grandezza dell'elenco di YouTube). Si fanno DOPO il video, quando la sua scena e' gia' stata chiusa e l'AI e'
/// ancora fuori dalla memoria: cosi' non serve memoria in piu' rispetto al video stesso.
@MainActor
enum CopertinaMaker {
    struct Risposta: Decodable { var jpg: String; var punti: Double; var difetti: [String] }
    static let stili = ["fianco", "adesivo", "targa"]
    static let nomi = ["fianco": "Testo e scena", "adesivo": "Adesivo", "targa": "Targhe"]

    /// I testi da usare: quelli scritti a mano, poi quelli dell'agente ancora veri, poi pezzi del copione.
    static func testi(_ p: VideoProject) -> [Copertina.Testo] {
        let righe = p.shots.map(\.narration), titolo = TestoCopertina.pulisci(p.youtubeTitle), vecchi = p.copertina?.testi ?? []
        var out = vecchi.filter { $0.aMano == true }
        if !out.isEmpty { return out }   // l'ha deciso una persona: tutte e tre le proposte con le sue parole
        out = vecchi.compactMap { TestoCopertina.pronto($0.parole, righe: righe, titolo: titolo) }
        for t in TestoCopertina.riserva(righe: righe, titolo: titolo, argomento: p.topic) where out.count < 3 && !out.contains(where: { ScriptParser.similar($0.parole, t.parole) }) { out.append(t) }
        return out
    }

    /// Tre proposte salvate in `cartella`. `ultimo` = stile dell'ultimo video del canale, per non ripetersi.
    static func fai(_ p: VideoProject, lingua: String, cartella: URL, docs: URL, ultimo: String?) async throws -> Copertina {
        let testi = testi(p)
        guard !testi.isEmpty, !p.shots.isEmpty else { throw SceneRenderer.RenderError.writer("nessun testo per la copertina") }
        try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
        var spec = SceneSpec(project: p)
        for i in spec.shots.indices { spec.shots[i].data = SceneData.none }   // niente grafici: il soggetto e' uno solo
        var c = Copertina(testi: testi)
        // gli Short hanno anche la versione verticale, che e' quella che va su YouTube; il testo migliore di ogni stile vale per tutte e due
        let alto = p.format == .vertical
        let prime = try await sessione(spec, alto ? .vertical : .horizontal) { wv in
            var out: [(stile: String, testo: Copertina.Testo, r: Risposta)] = []
            for (k, stile) in stili.enumerated() {
                var meglio: (Copertina.Testo, Risposta)?
                for j in testi.indices {   // un altro testo solo se questo ha un difetto misurato
                    let t = testi[(k + j) % testi.count], r = try await disegna(wv, t, stile, p, lingua, alto ? CGSize(width: 1080, height: 1920) : CGSize(width: 1280, height: 720))
                    if meglio == nil || voto(r) > voto(meglio!.1) { meglio = (t, r) }
                    if r.difetti.isEmpty { break }
                }
                if let m = meglio { out.append((stile, m.0, m.1)) }
            }
            return out
        }
        var orizzontali: [String: Risposta] = [:]
        if alto {
            let uscite = PrimoPiano.uscite
            orizzontali = (try? await sessione(spec, .horizontal) { wv in
                var out: [String: Risposta] = [:]
                for x in prime { out[x.stile] = try await disegna(wv, x.testo, x.stile, p, lingua, CGSize(width: 1280, height: 720)) }
                return out
            }) ?? [:]
            if orizzontali.isEmpty, PrimoPiano.uscite != uscite { throw PrimoPiano.AppDietro() }
        }
        func salva(_ r: Risposta?, _ nome: String) -> String? {
            guard let r, let k = r.jpg.firstIndex(of: ","), let d = Data(base64Encoded: String(r.jpg[r.jpg.index(after: k)...])), d.count > 5_000 else { return nil }
            let u = cartella.appendingPathComponent(nome)
            guard (try? d.write(to: u, options: .atomic)) != nil else { return nil }
            return String(u.standardizedFileURL.path.dropFirst(docs.standardizedFileURL.path.count + 1))
        }
        for (k, x) in prime.enumerated() {
            let v = alto ? salva(x.r, "\(k + 1)-\(x.stile)-verticale.jpg") : nil, o = salva(alto ? orizzontali[x.stile] : x.r, "\(k + 1)-\(x.stile).jpg")
            guard let file = o ?? v else { continue }
            c.proposte.append(.init(stile: x.stile, testo: x.testo, punti: voto(x.r), difetti: x.r.difetti, file: file, verticale: v))
        }
        guard !c.proposte.isEmpty else { throw SceneRenderer.RenderError.black }
        if p.copertina?.sceltaAMano == true, let s = p.copertina?.scelta, c.proposte.contains(where: { $0.stile == s }) { c.scelta = s; c.sceltaAMano = true }
        else { c.scelta = c.proposte.max { a, b in a.punti - (a.stile == ultimo ? 6 : 0) < b.punti - (b.stile == ultimo ? 6 : 0) }?.stile }
        return c
    }

    private static func voto(_ r: Risposta) -> Double { max(0, r.punti - 15 * Double(r.difetti.count)) }

    private static func disegna(_ wv: WKWebView, _ t: Copertina.Testo, _ stile: String, _ p: VideoProject, _ lingua: String, _ px: CGSize) async throws -> Risposta {
        try Task.checkCancellation()
        let q: [String: Any] = ["righe": [t.parole], "stile": stile, "scena": min(max(0, t.scena), p.shots.count - 1), "larghezza": Int(px.width), "altezza": Int(px.height),
                                "seme": p.seed, "lingua": String(lingua.prefix(2)), "campioni": 8]
        // da dietro, senza permesso, si aspetta qui
        let r = try await LavoroGPU.fotogramma(viva: { await SceneRenderer.viva(wv) }) {
            try await wv.callAsyncJavaScript("const r = window.__copertina.fai(q); return (window.__gl || []).some(g => g.isContextLost()) ? 'persa' : JSON.stringify(r);", arguments: ["q": q], in: nil, contentWorld: .page)
        }
        if r as? String == "persa" { throw PrimoPiano.AppDietro() }
        guard let s = r as? String, let d = s.data(using: .utf8) else { throw SceneRenderer.RenderError.snapshot }
        return try JSONDecoder().decode(Risposta.self, from: d)
    }

    /// Una scena alla volta, chiusa appena finita.
    private static func sessione<T>(_ spec: SceneSpec, _ format: VideoFormat, _ lavoro: (WKWebView) async throws -> T) async throws -> T {
        guard let js = SceneSchemeHandler.root.flatMap({ try? String(contentsOf: $0.appendingPathComponent("copertina.js"), encoding: .utf8) }) else {
            throw SceneRenderer.RenderError.notReady("manca copertina.js")
        }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scene.compactMap(\.keyWindow).first ?? scene.flatMap(\.windows).first(where: { !($0 is FinestraNotte) }) else { throw PrimoPiano.AppDietro() }
        let wv = try SceneRenderer().makeWebView(spec: spec, rms: [], format: format)
        let overlay = RenderOverlay(webView: wv, format: format)   // WebGL disegna solo se la pagina si vede
        overlay.frame = window.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.setText("Preparo le copertine: non chiudere l'app")
        window.addSubview(overlay)
        SchermoAcceso.tieni("copertine")
        defer { overlay.removeFromSuperview(); SchermoAcceso.lascia("copertine") }
        wv.load(URLRequest(url: URL(string: "\(SceneSchemeHandler.scheme)://scene/index.html")!))
        try await SceneRenderer.waitReady(wv)
        _ = try await wv.evaluateJavaScript(js + "\n;true")
        return try await lavoro(wv)
    }
}
