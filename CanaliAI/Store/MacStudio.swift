import Combine
import CryptoKit
import SwiftUI
import UIKit

/// Il Mac collegato col cavo fa i video (e scrive i testi) al posto dell'iPhone, quando conviene.
/// Senza Mac, o se qualcosa va storto, l'iPhone fa tutto da solo come sempre. Le regole stanno in MacProtocollo.swift.
///
/// Agganci nel resto dell'app (tre righe):
///   AppStore.init                 MacStudio.shared.avvia(self)
///   AppStore.render, all'inizio   if await MacStudio.shared.prova(project, canale: channel, store: self) { return }
///   AppStore.team                 AgentTeam(engine: MacStudio.shared.scrittore(engine)) …
@MainActor
final class MacStudio: ObservableObject {
    static let shared = MacStudio()

    enum Modo: String, CaseIterable, Identifiable {
        case auto, mac, telefono
        var id: String { rawValue }
        var label: String { switch self { case .auto: "Il più veloce"; case .mac: "Sempre il Mac, se collegato"; case .telefono: "Sempre l'iPhone" } }
    }

    @Published var modo: Modo = Modo(rawValue: UserDefaults.standard.string(forKey: "macStudio.modo") ?? "") ?? .auto {
        didSet { UserDefaults.standard.set(modo.rawValue, forKey: "macStudio.modo") }
    }
    @Published var testiDalMac: Bool = UserDefaults.standard.object(forKey: "macStudio.testi") as? Bool ?? true {
        didSet { UserDefaults.standard.set(testiDalMac, forKey: "macStudio.testi") }
    }
    @Published private(set) var mac: MacPresenza?
    /// Cosa sta succedendo, in italiano: si mostra nelle impostazioni.
    @Published private(set) var stato = "Mac non collegato: fa tutto l'iPhone."

    /// Secondi di lavoro per ogni secondo di video, misurati sui video fatti da questo iPhone.
    private(set) var tempoTelefono: Double? {
        get { let v = UserDefaults.standard.double(forKey: "macStudio.tempoTelefono"); return v > 0 ? v : nil }
        set { UserDefaults.standard.set(newValue ?? 0, forKey: "macStudio.tempoTelefono") }
    }

    /// Il video affidato al Mac: resta scritto, cosi' se l'app si chiude al riavvio non si perde e non si rifa'.
    private struct Aperto: Codable { var lavoro: String; var progetto: UUID }
    private var aperto: Aperto? {
        get { UserDefaults.standard.data(forKey: "macStudio.aperto").flatMap { try? JSONDecoder().decode(Aperto.self, from: $0) } }
        set { UserDefaults.standard.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "macStudio.aperto") }
    }

    private let cartella = MacCartella(documenti: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0])
    private var scena: String?
    private var giro: Task<Void, Never>?
    private var osserva: AnyCancellable?
    private var cronometro: (progetto: UUID, inizio: Date)?
    private var testiFermiFino = Date.distantPast
    private var testiFalliti = 0

    // MARK: avvio

    func avvia(_ store: AppStore) {
        guard giro == nil else { return }
        // quando un video lo fa l'iPhone, si misura quanto ci mette: serve a scegliere la prossima volta
        osserva = store.$projects.sink { [weak self] ps in
            guard let self, let c = self.cronometro, let p = ps.first(where: { $0.id == c.progetto }) else { return }
            if p.status == .failed { self.cronometro = nil }
            guard p.status == .rendered, p.totalDuration > 5 else { return }
            let r = Date().timeIntervalSince(c.inizio) / p.totalDuration
            self.tempoTelefono = self.tempoTelefono.map { $0 * 0.5 + r * 0.5 } ?? r
            self.cronometro = nil
        }
        giro = Task { [weak self, weak store] in
            if let self, let store { await self.riprendi(store) }
            while !Task.isCancelled {
                self?.guarda()
                try? await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
    }

    /// Aggiorna la presenza del Mac e gli da' la scena 3D di questa app (una volta per versione).
    private func guarda() {
        let nuovo = cartella.presenza()
        if nuovo != mac {
            if (nuovo == nil) != (mac == nil) { AppStore.diary(nuovo == nil ? "Mac: scollegato" : "Mac: collegato col cavo") }
            mac = nuovo
        }
        if mac != nil, scena == nil, let r = SceneSchemeHandler.root {
            scena = try? cartella.pubblicaScena(r) { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() }
            var u = cartella.radice, v = URLResourceValues()
            v.isExcludedFromBackup = true          // passaggi di lavoro: niente copie su iCloud
            try? u.setResourceValues(v)
        }
        if aperto == nil { stato = riposo() }
    }

    private func riposo() -> String {
        guard let mac else { return "Mac non collegato: fa tutto l'iPhone." }
        if modo == .telefono { return "Mac collegato, ma hai scelto di fare i video con l'iPhone." }
        guard mac.video.pronto else { return "Mac collegato, i video li fa ancora l'iPhone. " + (mac.video.motivo ?? "") }
        if modo == .auto, !MacScelta.conviene(mac.video, durata: 45, telefono: tempoTelefono) { return "Mac collegato, ma l'iPhone è più veloce: i video li fa lui." }
        return "Mac collegato: i prossimi video li fa lui."
    }

    // MARK: video

    /// true = il video e' pronto, fatto dal Mac. false = lo deve fare l'iPhone (si prosegue come sempre).
    func prova(_ project: VideoProject, canale: Channel, store: AppStore) async -> Bool {
        guarda()
        let durata = max(20, Double(project.shots.reduce(0) { $0 + $1.narration.split(separator: " ").count }) / 2.4)
        guard modo != .telefono, let mac, mac.video.pronto, let scena,
              modo == .mac || MacScelta.conviene(mac.video, durata: durata, telefono: tempoTelefono)
        else { cronometro = (project.id, Date()); return false }

        var p = project
        RuleBook.enforce(&p, channel: canale)
        p.status = .rendering
        p.lastError = nil
        var q = NarrationRequest(lines: p.shots.map(\.narration), styles: p.shots.map(\.style.rawValue), hasTitle: p.shots.map { !$0.title.isEmpty }, chapters: p.shots.map(\.chapter))
        q.language = canale.language
        q.music = canale.music
        q.seed = p.seed
        q.look = p.look?.rawValue
        q.mood = (p.mood ?? canale.defaultMood)?.rawValue
        q.avoidSignature = store.projects.filter { $0.channelId == p.channelId && $0.id != p.id && $0.audioSignature != nil }.max { $0.createdAt < $1.createdAt }?.audioSignature
        let l = MacLavoro.video(p, canale: canale, audio: q, scena: scena)
        do { try cartella.consegnaAlMac(l) } catch {
            store.log("Mac", "non riesco a preparare il lavoro (\(error.localizedDescription)): il video lo fa l'iPhone")
            cronometro = (project.id, Date())
            return false
        }
        aperto = Aperto(lavoro: l.id, progetto: p.id)
        store.update(p)
        store.log("Mac", "video affidato al Mac: \(p.youtubeTitle)")
        if await segui(l.id, p, canale: canale, store: store) { return true }
        cronometro = (project.id, Date())
        return false
    }

    /// Aspetta il Mac e importa il video. false = lavoro ritirato, tocca all'iPhone.
    private func segui(_ id: String, _ project: VideoProject, canale: Channel, store: AppStore) async -> Bool {
        let primaBusy = store.busy
        store.progress = 0
        UIApplication.shared.isIdleTimerDisabled = true
        defer { store.busy = primaBusy; store.previewFrame = nil; UIApplication.shared.isIdleTimerDisabled = false; aperto = nil; stato = riposo() }
        await MLXEngine.shared.unload()
        let inizio = Date()
        var ultimo: MacStato?, cambiato = Date(), foto = Date.distantPast
        while true {
            let s = cartella.stato(id)
            if s != ultimo { ultimo = s; cambiato = Date() }
            stato = Self.frase(s)
            store.busy = stato
            store.progress = s?.progresso ?? 0
            let u = cartella.lavoro(id)?.appendingPathComponent("anteprima.jpg")
            if let u, let d = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date, d != foto {
                foto = d
                if let img = UIImage(contentsOfFile: u.path) { store.previewFrame = img }
            }
            var mossa = cartella.decidi(id, attesa: Date().timeIntervalSince(inizio), ferma: Date().timeIntervalSince(cambiato))
            if Task.isCancelled, mossa == .aspetta { mossa = .faccioIo("fermato da te") }
            switch mossa {
            case .aspetta:
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            case .importa:
                do {
                    try await importa(id, project, canale: canale, store: store)
                    return true
                } catch {
                    // la consegna non e' buona: si toglie e il video lo fa l'iPhone
                    store.log("Mac", "\(error.localizedDescription): il video lo fa l'iPhone")
                    cartella.elimina(id)
                    return false
                }
            case .faccioIo(let perche):
                guard cartella.ritira(id, motivo: perche) else { continue }   // ha consegnato proprio adesso: si importa
                cartella.elimina(id)
                store.log("Mac", "\(perche): il video lo fa l'iPhone")
                return false
            }
        }
    }

    private func importa(_ id: String, _ project: VideoProject, canale: Channel, store: AppStore) async throws {
        let c = cartella
        let e = try await Task.detached { try c.esito(id, tipo: "video", impronta: Self.impronta) }.value
        var p = store.projects.first { $0.id == project.id } ?? project
        p.shots = project.shots                      // le scene mandate al Mac, anche se nel frattempo l'editor le ha toccate
        guard MacCartella.applica(e, a: &p), let da = c.lavoro(id)?.appendingPathComponent("consegna", isDirectory: true) else { throw LLMError.badResponse("il video del Mac non corrisponde a queste scene") }
        let base = store.videosDir.appendingPathComponent(p.id.uuidString), fm = FileManager.default
        for (nome, est) in [("video.mp4", "mp4"), ("miniatura.jpg", "jpg")] where e.file.contains(where: { $0.nome == nome }) {
            let a = base.appendingPathExtension(est)
            try? fm.removeItem(at: a)
            try fm.moveItem(at: da.appendingPathComponent(nome), to: a)
        }
        RuleBook.enforce(&p, channel: canale)
        if p.isLong { p.description = RuleBook.withChapters(p) }
        p.videoFile = base.appendingPathExtension("mp4").lastPathComponent
        if fm.fileExists(atPath: base.appendingPathExtension("jpg").path) { p.thumbnailFile = base.appendingPathExtension("jpg").lastPathComponent }
        p.status = .rendered
        p.lastError = nil
        store.update(p)
        c.elimina(id)
        store.progress = 1
        store.log("Mac", String(format: "video pronto: %.0f s di video fatti in %.0f s%@", p.totalDuration, e.video?.secondi_lavoro ?? 0, e.video?.lufs.map { String(format: ", %.1f LUFS", $0) } ?? ""))
    }

    /// Dopo una chiusura dell'app: il video affidato al Mac si recupera, oppure si rifa'. I lavori senza padrone si tolgono.
    private func riprendi(_ store: AppStore) async {
        let a = aperto
        for id in cartella.aperti() where id != a?.lavoro { _ = cartella.ritira(id, motivo: "app riavviata"); cartella.elimina(id) }
        guard let a else { return }
        guard let p = store.projects.first(where: { $0.id == a.progetto }), p.status == .rendering, let canale = store.channel(p.channelId) else {
            cartella.elimina(a.lavoro)               // gia' importato, o video cancellato
            aperto = nil
            return
        }
        store.log("Mac", "riprendo il video affidato al Mac: \(p.youtubeTitle)")
        if await segui(a.lavoro, p, canale: canale, store: store) { return }
        while store.working { try? await Task.sleep(nanoseconds: 2_000_000_000) }
        await store.render(p)
    }

    nonisolated static func impronta(_ u: URL) -> String? {
        guard let f = try? FileHandle(forReadingFrom: u) else { return nil }
        defer { try? f.close() }
        var h = SHA256()
        while let d = try? f.read(upToCount: 1 << 20), !d.isEmpty { h.update(data: d) }
        return h.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Lo stato del Mac in parole semplici.
    static func frase(_ s: MacStato?) -> String {
        guard let s else { return "Mando il lavoro al Mac" }
        var t = switch s.fase {
        case "in_coda": "Il Mac sta per cominciare"
        case "copione": "Il Mac scrive il testo"
        case "voce": "Il Mac registra la voce"
        case "audio": "Il Mac compone musica ed effetti"
        case "immagini": "Il Mac disegna le scene"
        case "unione": "Il Mac unisce video e audio"
        case "consegna": "Il Mac manda il video all'iPhone: non staccare il cavo"
        case "errore": "Il Mac non ci riesce"
        default: "Il Mac lavora"
        }
        if let m = s.mancano_s, m > 0 { t += m < 90 ? ", manca circa un minuto" : ", mancano circa \(Int((m / 60).rounded())) minuti" }
        return t
    }

    // MARK: testi

    /// Il motore di testo degli agenti: prova il Mac e, se non c'e' o sbaglia, usa quello dell'iPhone. Domande e controlli non cambiano.
    func scrittore(_ telefono: (any LLMEngine)?) -> (any LLMEngine)? {
        guard let telefono, testiDalMac, modo != .telefono, telefono is MLXEngine || telefono is AppleEngine else { return telefono }
        return MacScrittore(telefono: telefono)
    }

    /// nil = lo scrive l'iPhone.
    fileprivate func chiedi(system: String, prompt: String) async -> String? {
        guarda()
        guard let mac, mac.testo.pronto, Date() > testiFermiFino else { return nil }
        let l = MacLavoro.testo(system: system, prompt: prompt)
        guard (try? cartella.consegnaAlMac(l)) != nil else { return nil }
        let inizio = Date()
        var ultimo: MacStato?, cambiato = Date()
        while true {
            let s = cartella.stato(l.id)
            if s != ultimo { ultimo = s; cambiato = Date() }
            stato = Self.frase(s)
            let ferma = Date().timeIntervalSince(cambiato)
            var mossa = cartella.decidi(l.id, attesa: Date().timeIntervalSince(inizio), ferma: ferma)
            if mossa == .aspetta, ferma > 240 || Date().timeIntervalSince(inizio) > 600 { mossa = .faccioIo("il Mac ci mette troppo") }
            if Task.isCancelled, mossa == .aspetta { mossa = .faccioIo("fermato da te") }
            switch mossa {
            case .aspetta:
                try? await Task.sleep(nanoseconds: 500_000_000)
            case .importa:
                let e = try? cartella.esito(l.id, tipo: "testo", impronta: Self.impronta)
                cartella.elimina(l.id)
                testiFalliti = 0
                return e?.testo?.risposta
            case .faccioIo(let perche):
                guard cartella.ritira(l.id, motivo: perche) else { continue }
                cartella.elimina(l.id)
                AppStore.diary("Mac: \(perche), il testo lo scrive l'iPhone")
                testiFalliti += 1
                if testiFalliti >= 2 { testiFermiFino = Date().addingTimeInterval(600); testiFalliti = 0 }
                return nil
            }
        }
    }
}

/// Un motore di testo come gli altri: chi lo usa non sa se ha risposto il Mac o l'iPhone.
struct MacScrittore: LLMEngine {
    let telefono: any LLMEngine
    var name: String { telefono.name }
    func complete(system: String, prompt: String) async throws -> String {
        if let r = await MacStudio.shared.chiedi(system: system, prompt: prompt) { return r }
        try Task.checkCancellation()
        return try await telefono.complete(system: system, prompt: prompt)
    }
}

/// Sezione da mettere accanto a USBSection.
struct MacStudioSection: View {
    @ObservedObject private var s = MacStudio.shared

    var body: some View {
        Section {
            Label(s.stato, systemImage: s.mac == nil ? "iphone" : "desktopcomputer")
            Picker("Chi fa i video", selection: $s.modo) { ForEach(MacStudio.Modo.allCases) { Text($0.label).tag($0) } }
            Toggle("Testi scritti dal Mac", isOn: $s.testiDalMac).disabled(s.modo == .telefono)
            if let v = s.mac?.video.secondi_per_secondo { LabeledContent("Mac", value: String(format: "%.1f s per ogni secondo di video", v)) }
            if let t = s.tempoTelefono { LabeledContent("iPhone", value: String(format: "%.1f s per ogni secondo di video", t)) }
            if let m = s.mac?.testo, m.pronto, let n = m.modello { LabeledContent("Testi", value: n) }
        } header: { Text("Video col Mac") } footer: {
            Text("Con il cavo collegato il Mac può fare i video al posto dell'iPhone. Se lo stacchi, l'iPhone ricomincia da solo. I video del Mac usano la voce Supertonic invece di quella di Apple.")
        }
    }
}
