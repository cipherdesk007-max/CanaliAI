import Combine
import CryptoKit
import SwiftUI
import UIKit

/// L'iPhone fa tutto da solo. Se il Mac e' collegato col cavo, aiuta: fa un video mentre l'iPhone ne fa un altro, oppure lo fa al suo
/// posto quando e' chiaramente piu' veloce, quando l'iPhone e' affaticato o quando lo chiedi tu. Le regole stanno in MacProtocollo.swift.
/// Ogni video lo fa un apparecchio solo, per intero.
///
/// Agganci nel resto dell'app (vedi training/pc/studio/AGGANCI.md): AppStore.init, team, render, runAutopilot; una sezione e un pulsante.
@MainActor
final class MacStudio: ObservableObject {
    static let shared = MacStudio()

    enum Modo: String, CaseIterable, Identifiable {
        case auto, telefono
        var id: String { rawValue }
        var label: String { self == .auto ? "iPhone, con l'aiuto del Mac" : "Solo l'iPhone" }
    }

    @Published var modo: Modo = Modo(rawValue: UserDefaults.standard.string(forKey: "macStudio.modo") ?? "") ?? .auto {
        didSet { UserDefaults.standard.set(modo.rawValue, forKey: "macStudio.modo") }
    }
    /// Modello piu' grande sul Mac per i testi: piu' curati ma piu' lenti. Spento finche' non lo chiedi.
    @Published var testiCurati: Bool = UserDefaults.standard.bool(forKey: "macStudio.testiCurati") {
        didSet { UserDefaults.standard.set(testiCurati, forKey: "macStudio.testiCurati") }
    }
    /// Coda: l'iPhone scrive i copioni, i video li fa tutti il Mac, anche a telefono bloccato.
    @Published var coda: Bool = UserDefaults.standard.bool(forKey: "macStudio.coda") {
        didSet { UserDefaults.standard.set(coda, forKey: "macStudio.coda") }
    }
    @Published private(set) var mac: MacPresenza?
    /// Cosa sta facendo il Mac di ogni video affidato (progetto -> frase).
    @Published private(set) var inCorso: [UUID: String] = [:]
    /// Cosa sta succedendo, in italiano: si mostra nelle impostazioni.
    @Published private(set) var stato = "Mac non collegato: fa tutto l'iPhone."

    /// Secondi di lavoro per ogni secondo di video, misurati sui video fatti da questo iPhone.
    private(set) var tempoTelefono: Double? {
        get { let v = UserDefaults.standard.double(forKey: "macStudio.tempoTelefono"); return v > 0 ? v : nil }
        set { UserDefaults.standard.set(newValue ?? 0, forKey: "macStudio.tempoTelefono") }
    }

    /// Caratteri al secondo dei testi scritti da questo iPhone.
    private(set) var testoTelefono: Double? {
        get { let v = UserDefaults.standard.double(forKey: "macStudio.testoTelefono"); return v > 0 ? v : nil }
        set { UserDefaults.standard.set(newValue ?? 0, forKey: "macStudio.testoTelefono") }
    }
    /// iPhone caldo, oppure quasi scarico e non in carica.
    var affaticato: Bool {
        let calore = ProcessInfo.processInfo.thermalState
        UIDevice.current.isBatteryMonitoringEnabled = true
        let b = UIDevice.current
        return calore == .serious || calore == .critical || (b.batteryState == .unplugged && b.batteryLevel >= 0 && b.batteryLevel < 0.2)
    }

    /// I video affidati al Mac (progetto -> lavoro): restano scritti, cosi' se l'app si chiude non si perdono e non si rifanno.
    private var aperti: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "macStudio.aperti") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "macStudio.aperti") }
    }
    /// Video che il Mac fa mentre l'iPhone fa altro. true = finito e importato.
    private var insieme: [UUID: Task<Bool, Never>] = [:]
    private var aMano: Set<UUID> = []           // messi in coda dall'utente: fermare l'autopilota non li tocca
    private var raccolta: Task<Void, Never>?
    private var scelti: Set<UUID> = []          // "Fallo sul Mac"
    private var soloIPhone: Set<UUID> = []      // tornati indietro dal Mac: non si rimandano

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
        Insieme.shared.avvia(store)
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
        if aperti.isEmpty { stato = riposo() }
    }

    private func riposo() -> String {
        guard let mac else { return "Mac non collegato: gli Short li fa l'iPhone, i video lunghi aspettano il Mac." }
        if modo == .telefono { return "Mac collegato, ma hai scelto di usare solo l'iPhone." }
        if let a = mac.atti { return a.pronto ? "Mac collegato: lavora insieme al telefono." : "Mac collegato, ma non può ancora disegnare. " + (a.motivo ?? "") }
        guard mac.video.pronto else { return "Mac collegato, i video li fa l'iPhone. " + (mac.video.motivo ?? "") }
        guard MacScelta.totale(mac.video, durata: 45) != nil else { return "Mac collegato: sto ancora misurando la sua velocità. Intanto fa tutto l'iPhone." }
        guard tempoTelefono != nil else { return "Mac collegato. Il primo video lo fa l'iPhone, così so chi è più veloce." }
        if MacScelta.video(mac.video, durata: 45, telefono: tempoTelefono) { return "Mac collegato: è più veloce, i prossimi video li fa lui." }
        return "Mac collegato: i video li fa l'iPhone, il Mac aiuta quando ce ne sono più di uno."
    }

    // MARK: video

    private static func durata(_ p: VideoProject) -> Double { max(20, Double(p.shots.reduce(0) { $0 + $1.narration.split(separator: " ").count }) / 2.4) }

    /// Pulsante "Fallo sul Mac": vale per il prossimo rendering di questo video.
    func fallo(_ id: UUID) { scelti.insert(id); soloIPhone.remove(id) }

    /// All'inizio di AppStore.render. true = il video e' pronto, fatto dal Mac. false = lo fa l'iPhone (si prosegue come sempre).
    func prova(_ project: VideoProject, canale: Channel, store: AppStore) async -> Bool {
        if let t = insieme[project.id] {              // lo sta gia' facendo il Mac: un video lo fa un apparecchio solo
            if await t.value { insieme[project.id] = nil; aperti[project.id.uuidString] = nil; return true }
            insieme[project.id] = nil
            aperti[project.id.uuidString] = nil
            soloIPhone.insert(project.id)
        }
        guarda()
        if Insieme.guida { return false }             // lo disegnano insieme, atto per atto: Insieme.swift
        let scelto = scelti.remove(project.id) != nil
        if !soloIPhone.contains(project.id), modo != .telefono || scelto, insieme.isEmpty, let mac,
           MacScelta.video(mac.video, durata: Self.durata(project), telefono: tempoTelefono, affaticato: affaticato, scelto: scelto),
           let (id, p) = manda(project, canale: canale, store: store) {
            let fatto = await segui(id, p, canale: canale, store: store, davanti: true)
            aperti[p.id.uuidString] = nil
            if fatto { return true }
        } else if scelto { store.log("Mac", "il Mac non è pronto: il video lo fa l'iPhone") }
        soloIPhone.remove(project.id)
        cronometro = (project.id, Date())
        return false
    }

    /// Nell'autopilota, quando restano altri video da fare: il Mac fa questo mentre l'iPhone passa al prossimo. false = lo fa l'iPhone.
    func affida(_ project: VideoProject, altri: Int, store: AppStore) async -> Bool {
        guarda()
        if Insieme.guida { return await Insieme.shared.affida(project, altri: altri, store: store) }
        guard modo != .telefono, coda ? insieme.count < CodaMac.massimo : altri > 0 && insieme.isEmpty, let mac, let canale = store.channel(project.channelId),
              MacScelta.video(mac.video, durata: Self.durata(project), telefono: tempoTelefono, affaticato: affaticato, scelto: coda, altri: altri),
              let (id, p) = manda(project, canale: canale, store: store) else { return false }
        insieme[p.id] = Task { await self.segui(id, p, canale: canale, store: store, davanti: false, inCoda: coda) }
        return true
    }

    /// Mette in coda sul Mac i video gia' scritti e torna subito: quando sono pronti si importano da soli (app aperta o riaperta).
    /// Restituisce quanti ne ha presi.
    @discardableResult
    func mettiInCoda(_ progetti: [VideoProject], store: AppStore) -> Int {
        guarda()
        if Insieme.guida { return Insieme.shared.mettiInCoda(progetti, store: store) }
        guard modo != .telefono, mac?.video.pronto == true else { return 0 }
        var presi = 0
        for q in progetti where insieme.count < CodaMac.massimo && insieme[q.id] == nil && CodaMac.adatto(q) {
            var q = q
            q.soloAMano = true   // promesso nella schermata: non va mai online da solo
            guard let canale = store.channel(q.channelId), let (id, p) = manda(q, canale: canale, store: store) else { continue }
            aMano.insert(p.id)
            insieme[p.id] = Task { await self.segui(id, p, canale: canale, store: store, davanti: false, inCoda: true) }
            presi += 1
        }
        if presi > 0 { raccogliAMano(store) }
        return presi
    }

    private func raccogliAMano(_ store: AppStore) {
        guard raccolta == nil else { return }
        raccolta = Task {
            while let id = aMano.first {
                let fatto = await insieme[id]?.value ?? true
                aMano.remove(id)
                guard insieme[id] != nil else { continue }        // intanto l'ha preso "Renderizza"
                if !fatto {
                    // uno alla volta, e mai mentre l'app fa altro
                    while store.working { try? await Task.sleep(nanoseconds: 2_000_000_000) }
                    guard insieme[id] != nil else { continue }
                }
                insieme[id] = nil
                aperti[id.uuidString] = nil
                if !fatto, let p = store.projects.first(where: { $0.id == id }) { soloIPhone.insert(id); await store.render(p) }
            }
            raccolta = nil
        }
    }

    /// "Falli fare all'iPhone": ritira tutto quello che il Mac non ha ancora consegnato.
    func riprenditi() { for t in insieme.values { t.cancel() } }

    /// Tra quanti secondi dovrebbe aver finito tutti i video affidati. nil = niente in coda, o non si sa.
    var fineCoda: Double? {
        if aperti.isEmpty { return Insieme.shared.fineMac }
        let a = aperti
        let stati = a.map { (stato: cartella.stato($0.value), durata: durate[$0.key] ?? 45) }
        return CodaMac.fine(stati, video: mac?.video)
    }
    var quantiInCoda: Int { aperti.count + Insieme.shared.sulMac }
    private var durate: [String: Double] = [:]

    /// Alla fine del giro: aspetta i video del Mac; quelli non finiti (cavo staccato, errore) tornano all'iPhone.
    func raccogli(_ store: AppStore) async {
        await Insieme.shared.raccogli(store)
        for (id, t) in insieme where !aMano.contains(id) {
            let fatto = await withTaskCancellationHandler { await t.value } onCancel: { t.cancel() }
            guard insieme[id] != nil else { continue }
            insieme[id] = nil
            if !fatto, var p = store.projects.first(where: { $0.id == id }) {
                if Task.isCancelled { p.status = .draft; store.update(p) } else {
                    soloIPhone.insert(id)
                    await store.render(p)
                }
            }
            aperti[id.uuidString] = nil
        }
    }

    /// Scrive il lavoro per il Mac. nil = non riuscito, lo fa l'iPhone.
    private func manda(_ project: VideoProject, canale: Channel, store: AppStore) -> (String, VideoProject)? {
        // una voce di Apple scelta per il canale (o la Voce personale) c'e' solo sull'iPhone
        guard VoiceEngine.isNatural(canale.voiceIdentifier), project.puoFarloIlMac else { return nil }   // e le tue immagini restano sul telefono
        guard let scena else { return nil }
        guard var p = store.prepared(project, channel: canale) else { return nil }
        p.status = .rendering
        p.lastError = nil
        let l = MacLavoro.video(p, canale: canale, audio: store.narrationRequest(p, channel: canale), scena: scena)
        do { try cartella.consegnaAlMac(l) } catch {
            store.log("Mac", "non riesco a preparare il lavoro (\(error.localizedDescription)): il video lo fa l'iPhone")
            return nil
        }
        aperti[p.id.uuidString] = l.id
        durate[p.id.uuidString] = Self.durata(p)
        store.update(p)
        store.log("Mac", "video affidato al Mac: \(p.youtubeTitle)")
        return (l.id, p)
    }

    /// Aspetta il Mac e importa il video. false = lavoro ritirato, tocca all'iPhone.
    private func segui(_ id: String, _ project: VideoProject, canale: Channel, store: AppStore, davanti: Bool, inCoda: Bool = false) async -> Bool {
        // `davanti`: l'app aspetta proprio questo video. Se no l'iPhone intanto lavora, e barra e anteprima sono sue.
        let cartello = Cartello(store)
        if davanti {
            store.progress = 0
            SchermoAcceso.tieni("Mac")
            await MLXEngine.shared.unload()
        }
        defer {
            if davanti { cartello.togli(); store.previewFrame = nil; SchermoAcceso.lascia("Mac") }
            stato = riposo()
            inCorso[project.id] = nil
        }
        var tempi = AttesaMac(inCoda: inCoda), foto = Date.distantPast
        while true {
            let s = cartella.stato(id)
            tempi.giro(s, altroLavoro: cartella.altroLavoro(id))
            let frase = tempi.inBilico ? "Ricollega il cavo: il Mac potrebbe aver già finito" : Self.frase(s)
            if davanti || s?.fase != "in_coda" || insieme.count < 2 { stato = frase }     // con piu' video parla quello in lavorazione
            if inCorso[project.id] != frase { inCorso[project.id] = frase }
            if davanti { cartello.scrivi(stato); store.progress = s?.progresso ?? 0 }
            let u = cartella.lavoro(id)?.appendingPathComponent("anteprima.jpg")
            if davanti, let u, let d = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date, d != foto {
                foto = d
                if let img = UIImage(contentsOfFile: u.path) { store.previewFrame = img }
            }
            let letta = cartella.decidi(id, attesa: tempi.attesa(), ferma: tempi.ferma())
            var mossa = tempi.conferma(letta)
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
        guard var p = store.projects.first(where: { $0.id == project.id }) else { throw LLMError.badResponse("il video e' stato cancellato") }
        p.shots = project.shots                      // le scene mandate al Mac: se intanto l'Editor le ha cambiate lo dice `chiudiRendering`
        p.format = project.format; p.seed = project.seed; p.look = project.look; p.lookVariant = project.lookVariant; p.mood = project.mood; p.palette = project.palette
        let inizio = p
        guard MacCartella.applica(e, a: &p), let da = c.lavoro(id)?.appendingPathComponent("consegna", isDirectory: true) else { throw LLMError.badResponse("il video del Mac non corrisponde a queste scene") }
        let base = store.videosDir.appendingPathComponent(p.id.uuidString), fm = FileManager.default
        for (nome, est) in [("video.mp4", "mp4"), ("miniatura.jpg", "jpg")] where e.file.contains(where: { $0.nome == nome }) {
            let a = base.appendingPathExtension(est)
            try? fm.removeItem(at: a)
            try fm.moveItem(at: da.appendingPathComponent(nome), to: a)
        }
        if p.isLong { p.description = RuleBook.withChapters(p) }
        p.videoFile = base.appendingPathExtension("mp4").lastPathComponent
        if fm.fileExists(atPath: base.appendingPathExtension("jpg").path) { p.thumbnailFile = base.appendingPathExtension("jpg").lastPathComponent }
        p.status = .rendered
        p.lastError = nil
        store.chiudiRendering(p, da: inizio)
        RitmoVivo.montato(p.id, telefono: 0, mac: 1)
        c.elimina(id)
        await store.copertineSeMancano(p.id)
        store.log("Mac", String(format: "video pronto: %.0f s di video fatti in %.0f s%@", p.totalDuration, e.video?.secondi_lavoro ?? 0, e.video?.lufs.map { String(format: ", %.1f LUFS", $0) } ?? ""))
    }

    /// Dopo una chiusura dell'app: i video affidati al Mac si recuperano, oppure li rifa' l'iPhone. I lavori senza padrone si tolgono.
    private func riprendi(_ store: AppStore) async {
        let a = aperti
        for id in cartella.aperti() where !a.values.contains(id) { _ = cartella.ritira(id, motivo: "app riavviata"); cartella.elimina(id) }
        // si seguono tutti insieme: quelli gia' finiti entrano subito, senza aspettare gli altri
        for (progetto, lavoro) in a {
            guard let p = store.projects.first(where: { $0.id.uuidString == progetto }), p.status == .rendering, insieme[p.id] == nil, let canale = store.channel(p.channelId) else { continue }
            insieme[p.id] = Task { await self.segui(lavoro, p, canale: canale, store: store, davanti: false, inCoda: true) }
        }
        for (progetto, lavoro) in a {
            guard let p = store.projects.first(where: { $0.id.uuidString == progetto }), p.status == .rendering || insieme[p.id]?.isCancelled == false, store.channel(p.channelId) != nil else {
                cartella.elimina(lavoro)             // gia' importato, o video cancellato
                aperti[progetto] = nil
                continue
            }
            store.log("Mac", "riprendo il video affidato al Mac: \(p.youtubeTitle)")
            if await insieme[p.id]?.value != true {
                while store.working { try? await Task.sleep(nanoseconds: 2_000_000_000) }
                if insieme[p.id] != nil { insieme[p.id] = nil; soloIPhone.insert(p.id); await store.render(p) }
            }
            insieme[p.id] = nil
            aperti[progetto] = nil
        }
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
        case "in_coda": "In fila sul Mac"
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

    /// Il motore di testo degli agenti: l'iPhone, e il Mac solo se conviene o se vuoi testi piu' curati. Domande e controlli non cambiano.
    func scrittore(_ telefono: (any LLMEngine)?) -> (any LLMEngine)? {
        // le regole dell'utente stanno fuori: valgono chiunque scriva. (E il motore dell'app e' sempre avvolto cosi': senza aprirlo il Mac non scriveva mai.)
        if let r = telefono as? RuledEngine { return RuledEngine(base: scrittore(r.base) ?? r.base) }
        guard let telefono, telefono is MLXEngine || telefono is AppleEngine else { return telefono }
        return MacScrittore(telefono: telefono)
    }

    fileprivate func misuraTesto(caratteri: Int, secondi: Double) {
        guard caratteri > 80, secondi > 0.5 else { return }
        let v = Double(caratteri) / secondi
        testoTelefono = testoTelefono.map { $0 * 0.7 + v * 0.3 } ?? v
    }

    /// nil = lo scrive l'iPhone.
    fileprivate func chiedi(system: String, prompt: String) async -> String? {
        guarda()
        // se il Mac sta facendo un video, il testo non aspetta: lo scrive l'iPhone
        guard modo != .telefono, insieme.isEmpty, let mac, mac.occupato == nil, Date() > testiFermiFino,
              MacScelta.testo(mac.testo, telefono: testoTelefono, affaticato: affaticato, curati: testiCurati) else { return nil }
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

extension MacStudio {
    /// Il Mac rilegge la scheda. nil = non c'e', ha altro da fare o non ha risposto in tempo: l'iPhone va avanti da solo.
    func rileggi(_ r: MacLavoro.Revisione) async -> [RilievoMac]? {
        guarda()
        guard modo != .telefono, insieme.isEmpty, !r.frasi.isEmpty, MacRevisore.conviene(mac) else { return nil }
        let l = MacLavoro.revisione(r)
        guard (try? cartella.consegnaAlMac(l)) != nil else { return nil }
        let inizio = Date()
        while true {
            let t = Date().timeIntervalSince(inizio)
            var mossa = cartella.decidi(l.id, attesa: t, ferma: 0)
            if mossa == .aspetta, Task.isCancelled { mossa = .faccioIo("non serve più") }
            if mossa == .aspetta, t > r.secondi + 5 || t > MacRevisore.presa && cartella.stato(l.id) == nil { mossa = .faccioIo("il Mac non ha risposto in tempo") }
            switch mossa {
            case .aspetta:
                try? await Task.sleep(nanoseconds: 500_000_000)
            case .importa:
                let e = try? cartella.esito(l.id, tipo: "revisione", impronta: Self.impronta)
                cartella.elimina(l.id)
                return e?.revisione.map { MacRevisore.buoni($0.problemi, di: r) }
            case .faccioIo(let perche):
                guard cartella.ritira(l.id, motivo: perche) else { continue }
                cartella.elimina(l.id)
                AppStore.diary("Mac: \(perche), la scheda non è stata riletta")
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
        let t0 = Date()
        let r = try await telefono.complete(system: system, prompt: prompt)
        await MacStudio.shared.misuraTesto(caratteri: r.count, secondi: Date().timeIntervalSince(t0))
        return r
    }
}

/// Nell'editor, sotto "Renderizza video": si vede solo col Mac pronto.
struct MacFalloButton: View {
    let project: VideoProject
    let store: AppStore
    var prima: () -> Void = {}
    var dopo: () -> Void = {}
    @ObservedObject private var s = MacStudio.shared

    var body: some View {
        if s.mac?.video.pronto == true, s.mac?.atti == nil {       // col programma nuovo lavorano sempre insieme
            Button {
                prima()
                s.fallo(project.id)
                Task { await store.render(project); dopo() }
            } label: { Label("Fallo sul Mac", systemImage: "desktopcomputer") }
        }
    }
}

/// Sezione da mettere accanto a USBSection.
struct MacStudioSection: View {
    @ObservedObject private var s = MacStudio.shared

    var body: some View {
        Section {
            Label(s.stato, systemImage: s.mac == nil ? "iphone" : "desktopcomputer")
            InsiemeRighe()
            Picker("Chi lavora", selection: $s.modo) { ForEach(MacStudio.Modo.allCases) { Text($0.label).tag($0) } }
            Toggle("Coda sul Mac: l'iPhone scrive, il Mac fa tutti i video", isOn: $s.coda).disabled(s.modo == .telefono)
            CodaMacRows()
            Toggle("Testi più curati col Mac (più lenti)", isOn: $s.testiCurati).disabled(s.modo == .telefono)
            if let t = s.tempoTelefono { LabeledContent("iPhone", value: String(format: "%.1f s per ogni secondo di video", t)) }
            if let v = s.mac?.video, let m = MacScelta.totale(v, durata: 45) { LabeledContent("Mac, cavo compreso", value: String(format: "%.1f s per ogni secondo di video", m / 45)) }
            if let m = s.mac?.testo, m.pronto, let n = m.modello { LabeledContent("Modello per i testi sul Mac", value: n) }
        } header: { Text("Aiuto dal Mac") } footer: {
            Text("Gli Short li fanno insieme telefono e Mac, un atto a testa, oppure il telefono da solo: la qualità è la stessa. Prima di usare un atto del Mac il telefono ne ridisegna un fotogramma e controlla che sia uguale. I video lunghi si disegnano col Mac collegato; se ci sono foto tue dentro li fa tutti il telefono, perché le tue foto non escono da qui. Se stacchi il cavo, quello che è finito resta. Voce e musica le fa sempre il telefono. Con la coda accesa, scritti i copioni puoi bloccare il telefono: lascia il cavo collegato, il Mac va avanti e i video entrano nell'app quando la riapri.")
        }
    }
}
