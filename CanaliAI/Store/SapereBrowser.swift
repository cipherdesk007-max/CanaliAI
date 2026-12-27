import AVFoundation
import NaturalLanguage
import Speech
import SwiftUI

// Quello che SapereStore non puo' fare da solo: internet, il browser visibile e la voce dei file tuoi. Lo collega AppStore.init.
extension SapereStore {
    static func collega() {
        fonti = { tema, secondi in await Fonti.cerca(tema: tema, lingua: "it-IT", secondi: secondi) }
        web = { await WebFinder.search($0) }
        github = GitHub.rete
        LinkReader.prima = { await GitHub.pagina($0) }
        guardaVideo = guarda
        leggiSito = leggi
        ascolta = { m, dico in dico("riconosco le parole sul telefono"); return await Orecchio.ascolta(m) }
        // il significato delle parole, con il dizionario di Apple: se la lingua non c'e' contano solo le parole
        if let e = NLEmbedding.sentenceEmbedding(for: .italian) { Libreria.vicino = { a, b in max(0, 1 - e.distance(between: a.lowercased(), and: b.lowercased(), distanceType: .cosine)) } }
    }

    private static let capisci = Bundle.main.url(forResource: "capisci", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    private static func guarda(_ id: String, store: AppStore, dico: @escaping (String) -> Void) async -> EsitoVisita {
        guard let js = capisci else { return .nonSiApre("in questa installazione manca un pezzo") }
        let e = await AgentBrowser.shared.visita(LettoreVideo.pagina(id), store: store) { b in await LettoreVideo.leggi(OcchioBrowser(b, js, dico)) }
        return e ?? (Task.isCancelled || AgentBrowser.shared.haPagina ? .fermato : .nonSiApre(AgentBrowser.shared.problema ?? "la pagina non arriva"))
    }
    /// Il testo che si vede in un sito gratuito. Niente clic: se la pagina non lo mostra da sola, quel sito non serve.
    private static func leggi(_ u: URL, store: AppStore) async -> (testo: String?, perche: String) {
        let t = await AgentBrowser.shared.visita(u, store: store) { b -> (String?, String) in
            b.stoFacendo("aspetto che la pagina finisca")
            await b.settle()
            var ultimo = ""
            for _ in 0..<6 {
                if Task.isCancelled { return (nil, "") }
                if let s = await b.snapshot(task: "leggere"), s.umano == true { return (nil, "chiede di dimostrare che non sei un robot") }
                let t = await b.legge("return (document.body ? document.body.innerText : '').slice(0, 200000)") ?? ""
                if t.count > 400, t == ultimo { break }
                ultimo = t
                b.stoFacendo("leggo la pagina")
                try? await Task.sleep(nanoseconds: 1_200_000_000)
            }
            return ultimo.count > 80 ? (ultimo, "") : (nil, "la pagina e' vuota")
        }
        if let t { return (t.0, t.1) }
        return (nil, Task.isCancelled || AgentBrowser.shared.haPagina ? "" : AgentBrowser.shared.problema ?? "non si apre")
    }
}

/// Il browser visibile, visto da LettoreVideo.
@MainActor private final class OcchioBrowser: OcchioVideo {
    let b: AgentBrowser, js: String, detto: (String) -> Void
    init(_ b: AgentBrowser, _ js: String, _ dico: @escaping (String) -> Void) { self.b = b; self.js = js; detto = dico }

    func guarda() async -> VideoGrezzo? { await b.legge(js).flatMap { try? JSONDecoder().decode(VideoGrezzo.self, from: Data($0.utf8)) } }
    func tocca(_ nomi: [String]) async -> Bool {
        guard let s = await b.snapshot(task: nomi.joined(separator: " ")) else { return false }
        func nome(_ e: PageElement) -> String { ScriptParser.fold(e.t).trimmingCharacters(in: CharacterSet(charactersIn: " .…")) }
        // "altro" potrebbe essere anche il menu del video: vale solo il nome intero, nell'ordine di preferenza
        guard let e = nomi.lazy.compactMap({ n in s.els.first { nome($0).replacingOccurrences(of: "...", with: "") == n } }).first else { return false }
        return await b.act(PilotAction(azione: "clicca", id: e.id), confirmed: false, label: nil).ok
    }
    func cookie() async -> Bool {
        dico("YouTube chiede dei cookie: decidi tu")
        guard await b.domanda(PilotQuestion(kind: .action, title: "YouTube chiede di usare dei cookie. Li rifiuto e vado avanti?", detail: "Servono solo quelli necessari per aprire la pagina.")), !Task.isCancelled else { return false }
        for n in ["rifiuta tutto", "reject all"] { if await premi(n) { await b.settle(); return true } }
        return false
    }
    private func premi(_ n: String) async -> Bool {
        guard let e = await b.snapshot(task: n)?.els.first(where: { ScriptParser.fold($0.t).contains(n) }) else { return false }
        return await b.act(PilotAction(azione: "clicca", id: e.id), confirmed: true, label: e.t).ok       // l'ok l'ha appena dato la persona
    }
    func dico(_ t: String) { b.stoFacendo(t); detto(t) }
    func attendi(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
}

/// La voce di un file della persona, riconosciuta sul telefono: niente esce da qui.
enum Orecchio {
    static func ascolta(_ m: ChatMedia) async -> Result<[RigaVideo], SapereStore.NoVoce> {
        func no(_ p: String) -> Result<[RigaVideo], SapereStore.NoVoce> { .failure(.init(perche: p)) }
        let f = MediaFiles.audio(m)
        guard FileManager.default.fileExists(atPath: f.path) else { return no("di questo video non ho l'audio: se e' muto e' normale, se no mandamelo di nuovo") }
        let permesso = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard permesso == .authorized else { return no("serve il permesso Riconoscimento vocale: lo accendi in Impostazioni di iOS > YT Manager AI") }
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: "it-IT")), r.supportsOnDeviceRecognition, r.isAvailable else { return no("questo telefono non riconosce la voce in italiano senza mandarla su internet, quindi non lo faccio") }
        let q = SFSpeechURLRecognitionRequest(url: f)
        q.requiresOnDeviceRecognition = true
        q.shouldReportPartialResults = true
        q.addsPunctuation = true
        q.taskHint = .dictation
        let conto = Conto()
        let esito: String? = await withTaskCancellationHandler {
            await withCheckedContinuation { (c: CheckedContinuation<String?, Never>) in
                conto.fine = { c.resume(returning: $0) }
                conto.lavoro = r.recognitionTask(with: q) { ris, err in
                    if let ris {
                        // dopo una pausa il riconoscitore ricomincia: ogni pezzo chiuso si tiene
                        if ris.speechRecognitionMetadata != nil || ris.isFinal { conto.metti(ris.bestTranscription.segments.map { ($0.timestamp, $0.substring) }) }
                        if ris.isFinal { conto.chiudi(nil) }
                    }
                    if let err { conto.chiudi(err.localizedDescription) }
                }
                if Task.isCancelled { conto.lavoro?.cancel(); conto.chiudi("fermato") }
            }
        } onCancel: { conto.lavoro?.cancel(); conto.chiudi("fermato") }
        let righe = Self.righe(conto.parole)
        if righe.isEmpty, let esito { return no(esito) }
        return .success(righe)
    }
    private final class Conto: @unchecked Sendable {
        var parole: [(Double, String)] = [], lavoro: SFSpeechRecognitionTask?, fine: ((String?) -> Void)?
        private let l = NSLock()
        func metti(_ p: [(Double, String)]) { l.lock(); defer { l.unlock() }; let u = parole.last?.0 ?? -1; parole += p.filter { $0.0 > u } }
        func chiudi(_ e: String?) { l.lock(); let f = fine; fine = nil; l.unlock(); f?(e) }
    }
    /// Una riga ogni dodici parole circa, meglio se finisce una frase.
    static func righe(_ p: [(Double, String)]) -> [RigaVideo] {
        var out: [RigaVideo] = [], ora: [String] = [], da = 0.0
        for (t, w) in p {
            if ora.isEmpty { da = t }
            ora.append(w)
            if ora.count >= 12 || ora.count >= 5 && (w.last.map { ".!?".contains($0) } ?? false) { out.append(.init(s: da, t: ora.joined(separator: " "))); ora = [] }
        }
        if !ora.isEmpty { out.append(.init(s: da, t: ora.joined(separator: " "))) }
        return out
    }
}
extension MediaFiles {
    static func audio(_ m: ChatMedia) -> URL { audio(m.id) }
    static func audio(_ id: UUID) -> URL { url("Esempi/\(id.uuidString).m4a") }
    /// L'audio del TUO video, fino a mezz'ora: serve a "trascrivi" anche dopo che il file originale non c'e' piu'. Si cancella insieme al video.
    static func tieniAudio(_ asset: AVURLAsset, _ id: UUID, durata: Double) async {
        guard durata <= 1800, let t = try? await asset.loadTracks(withMediaType: .audio), !t.isEmpty, let e = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else { return }
        let f = audio(id)
        try? FileManager.default.removeItem(at: f)
        try? await e.export(to: f, as: .m4a)
    }
}
