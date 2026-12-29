import Foundation
import SwiftUI
import UIKit
import os

/// Stato dell'app + orchestrazione: Agenti -> Voce -> Rendering 3D -> Mux -> Caricamento.
@MainActor
final class AppStore: ObservableObject {
    @Published var channels: [Channel] = []
    @Published var projects: [VideoProject] = []
    @Published var logs: [AgentLog] = []
    @Published var busy: String? = nil {
        didSet {
            if oldValue == nil, busy != nil { progress = 0 }      // un lavoro nuovo non comincia col 100% di quello prima
            SchermoAcceso.imposta("app", working)
        }
    }
    /// Un solo lavoro pesante alla volta (AI, 3D, caricamento): mai modello AI e WebGL in memoria insieme.
    var working: Bool { busy != nil || autopilotRunning }
    @Published var progress: Double = 0
    @Published var previewFrame: UIImage? = nil
    @Published var errorMessage: String? = nil
    /// Un problema nato da qualcosa chiesto in chat: lo dice la chat. L'avviso a tutto schermo e' per il resto, e resta finche' lo tocchi.
    var erroreChat: String?
    func avvisa(_ t: String) { if ContestoChat.conversazione == nil { errorMessage = t } else { erroreChat = t } }

    // Preferenze salvate in UserDefaults (@Published, cosi' l'interfaccia si aggiorna subito)
    @Published var engineKind: EngineKind = EngineKind(rawValue: UserDefaults.standard.string(forKey: "engine") ?? "").flatMap { EngineKind.available.contains($0) ? $0 : nil } ?? EngineKind.defaultKind {
        didSet {
            UserDefaults.standard.set(engineKind.rawValue, forKey: "engine")
            if engineKind == .mlx && oldValue != .mlx { Task { BaseModel.shared.riprendi() } }   // adesso il modello serve
        }
    }
    @Published var autoUpload: Bool = UserDefaults.standard.object(forKey: "autoUpload") as? Bool ?? true {
        didSet { UserDefaults.standard.set(autoUpload, forKey: "autoUpload") }
    }
    /// Collegato un canale, parte subito da solo (Analista + primo video).
    @Published var fullAuto: Bool = UserDefaults.standard.object(forKey: "fullAuto") as? Bool ?? true {
        didSet { UserDefaults.standard.set(fullAuto, forKey: "fullAuto") }
    }
    /// L'autopilota ricomincia da solo ogni `everyHours` ore finche' l'app resta aperta.
    @Published var continuous: Bool = UserDefaults.standard.bool(forKey: "continuous") {
        didSet { UserDefaults.standard.set(continuous, forKey: "continuous") }
    }
    /// I video gia' pubblicati su YouTube da piu' di 3 giorni si tolgono da soli dal telefono (restano su YouTube; titolo, copione
    /// e statistiche restano nell'app). Solo se l'hai acceso tu: altrimenti si propone in Impostazioni > Spazio e pulizia.
    @Published var keepOnlyNeeded: Bool = UserDefaults.standard.object(forKey: "keepOnlyNeeded") as? Bool ?? false {
        didSet { UserDefaults.standard.set(keepOnlyNeeded, forKey: "keepOnlyNeeded"); if keepOnlyNeeded { cleanStorage() } }
    }
    @Published var everyHours: Int = max(1, UserDefaults.standard.integer(forKey: "everyHours")) {
        didSet { UserDefaults.standard.set(everyHours, forKey: "everyHours") }
    }

    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    var videosDir: URL { docs.appendingPathComponent("Videos", isDirectory: true) }
    private var dbURL: URL { docs.appendingPathComponent("canaliai.json") }
    private var runningTask: Task<Void, Never>?

    /// L'unico store dell'app (per la modalita' cavo USB).
    static weak var sharedForUSB: AppStore?

    init() {
        Self.sharedForUSB = self
        try? FileManager.default.createDirectory(at: videosDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: docs.appendingPathComponent("Models", isDirectory: true),
                                                 withIntermediateDirectories: true)
        load()
        RulesStore.shared.canali = { [weak self] in self?.channels.map { ($0.id.uuidString, $0.title) } ?? [] }
        RulesStore.shared.unisciColMac()
        ImparaStore.collegaLaboratorio()
        SapereStore.collega()
        // v2: l'AI degli agenti sta sempre sull'iPhone (le versioni prima usavano il PC dopo l'abbinamento)
        if !UserDefaults.standard.bool(forKey: "migratedOnDeviceAI") {
            engineKind = EngineKind.defaultKind
            UserDefaults.standard.set(true, forKey: "migratedOnDeviceAI")
        }
        // v3: voce naturale sul telefono per tutti; prima ogni canale nasceva con una voce di Apple
        if !UserDefaults.standard.bool(forKey: "migratedNaturalVoice") {
            for i in channels.indices { channels[i].voiceIdentifier = VoiceEngine.migrated(channels[i].voiceIdentifier) }
            UserDefaults.standard.set(true, forKey: "migratedNaturalVoice")
            save()
        }
        riapriInterrotti()
        applySetupFile()
        cleanStorage()
        NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleMemoryWarning() }
        }
        if !FileManager.default.fileExists(atPath: dbURL.path), !Aggiornamento.daNonSvuotare { save() }  // cosi' il Mac (USB) trova l'app
        PrimoPiano.avvia()
        Finestrella.shared.avvia(self)
        Sottofondo.shared.avvia(self)
        MacStudio.shared.avvia(self)
        Pulizia.shared.avvia(self)
        Studio.modelliDiSerie = SceneObject.all.count
    }

    /// Pezzi di rendering interrotti e, se l'hai chiesto, i video gia' pubblicati. Il resto lo fa Pulizia, con la conferma.
    func cleanStorage() {
        if keepOnlyNeeded { togliPubblicati(Set(projects.filter(\.daTogliere).compactMap(\.videoFile))) }
        togliRiferimenti()
        guard !working else { return }
        for n in (try? FileManager.default.contentsOfDirectory(atPath: videosDir.path)) ?? [] where StorageCleaner.diRendering(n) {
            try? FileManager.default.removeItem(at: videosDir.appendingPathComponent(n))
        }
    }

    /// Video rimasti "in rendering" perche' l'app si era chiusa a meta': tornano bozze, pronti da rifare con un tocco.
    /// Quelli affidati al Mac li riprende MacStudio.
    private func riapriInterrotti() {
        let alMac = UserDefaults.standard.dictionary(forKey: "macStudio.aperti") ?? [:]
        var quanti = 0
        for i in projects.indices where projects[i].status == .rendering && alMac[projects[i].id.uuidString] == nil {
            projects[i].status = .draft
            projects[i].lastError = "L'app si era chiusa mentre faceva questo video. Tocca Fallo: riprende da dove era."
            quanti += 1
        }
        if quanti > 0 { save(); log("Rendering", "\(quanti) video interrotti: li trovi nella scheda Video, pronti da rifare") }
    }

    /// iOS chiede memoria: libera subito il modello AI (si ricarica da solo quando serve).
    func handleMemoryWarning() {
        AppStore.diary("iOS: avviso memoria bassa")
        Task { await MLXEngine.shared.avvisoMemoria() }
    }

    /// Impostazioni messe a mano in File > CanaliAI (canaliai-setup.json).
    /// Si applicano una volta, poi il file viene rinominato in canaliai-setup.applied.json.
    func applySetupFile() {
        let url = docs.appendingPathComponent("canaliai-setup.json")
        guard let data = try? Data(contentsOf: url),
              let s = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        if let e = s["engine"] as? String, let k = EngineKind(rawValue: e), EngineKind.available.contains(k) { engineKind = k }
        if let c = s["googleClientId"] as? String, !c.isEmpty { UserDefaults.standard.set(c, forKey: "googleClientId") }
        if let v = s["fullAuto"] as? Bool { fullAuto = v }
        if let v = s["autoUpload"] as? Bool { autoUpload = v }
        if let v = s["continuous"] as? Bool { continuous = v }
        if let v = s["everyHours"] as? Int, v > 0 { everyHours = v }
        let done = docs.appendingPathComponent("canaliai-setup.applied.json")
        try? FileManager.default.removeItem(at: done)
        try? FileManager.default.moveItem(at: url, to: done)
        log("Impostazioni", "configurazione dal Mac applicata (motore: \(engineKind.label))")
    }

    // MARK: persistenza (un file JSON in Documents: visibile anche nell'app File)

    /// Il file dei canali non si e' letto (o non se ne riesce a fare una copia): salvarci sopra lo cancellerebbe.
    private var nonLetto = false
    func load() {
        let l = Archivio.apri(dbURL) { Aggiornamento.recupera() }
        channels = l.dati.channels
        projects = l.dati.projects
        nonLetto = !l.siSalva
        if let a = l.avviso { errorMessage = a; log("Dati", a) }
    }
    /// L'elenco e' stato appena rimesso dalla copia di riserva: quello che c'e' in memoria e' piu' recente e vince, il resto torna.
    func riprendiDallaCopia() {
        guard let d = try? Data(contentsOf: dbURL) else { return }
        let a = Archivio.unisci(Archivio(channels: channels, projects: projects), copia: Archivio.leggi(d).dati)
        channels = a.channels
        projects = a.projects
        nonLetto = false
        save()
    }
    func save() {
        guard !nonLetto else { return }
        if let d = try? JSONEncoder().encode(Archivio(channels: channels, projects: projects)) { try? d.write(to: dbURL, options: .atomic) }
    }

    /// Cancellati dalla persona: un lavoro ancora in corso che salva la sua copia non li rimette in lista.
    private var cancellati: Set<UUID> = []
    func update(_ p: VideoProject) {
        guard !cancellati.contains(p.id) else { return }
        if let i = projects.firstIndex(where: { $0.id == p.id }) { projects[i] = p } else { projects.insert(p, at: 0) }
        save()
    }
    func update(_ c: Channel) {
        if let i = channels.firstIndex(where: { $0.id == c.id }) { var n = c; n.custodisciPilota(prima: channels[i]); channels[i] = n } else {
            var n = c; n.custodisciPilota(prima: nil); n.decide = n.decide ?? .insieme     // canali nuovi: si decide insieme
            channels.append(n)
        }
        save()
    }
    func channel(_ id: UUID) -> Channel? { channels.first { $0.id == id } }
    func videoURL(_ p: VideoProject) -> URL? { p.videoFile.map { videosDir.appendingPathComponent($0) } }

    func log(_ agent: String, _ msg: String) {
        logs.append(AgentLog(agent: agent, message: msg))
        ChatStore.shared.passo(agente: agent, msg)   // si vede nella scheda del lavoro in corso
        Self.diary("\(agent): \(msg)")
    }

    /// Registro su file (File > CanaliAI > canaliai-log.txt): resta anche se l'app si chiude di colpo,
    /// cosi' si vede l'ultimo passo prima di un crash. Il Mac lo legge col cavo.
    /// Dominio e codice, anche dell'errore sotto: "non riuscito" da solo non dice da dove viene.
    nonisolated static func dettaglio(_ e: Error) -> String {
        var out: [String] = [], x: NSError? = e as NSError
        while let n = x, out.count < 4 { out.append("\(n.domain) \(n.code)" + (n.localizedFailureReason.map { ": \($0)" } ?? "")); x = n.userInfo[NSUnderlyingErrorKey] as? NSError }
        return out.joined(separator: " < ")
    }
    nonisolated static func diary(_ line: String) {
        let line = Diario.breve(line)
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("canaliai-log.txt")
        let f = DateFormatter(); f.dateFormat = "dd/MM HH:mm:ss"
        var mem = ""
        #if os(iOS)
        mem = String(format: " [RAM libera %.1f GB]", Double(os_proc_available_memory()) / 1_073_741_824)
        #endif
        let text = "\(f.string(from: Date()))\(mem) \(line)\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(Data(text.utf8)); try? h.close()
            if let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int, size > 2_000_000 {
                try? FileManager.default.removeItem(at: url)
            }
        } else {
            try? Data(text.utf8).write(to: url)
        }
    }

    var engine: (any LLMEngine)? {
        switch engineKind {
        // RuledEngine aggiunge le regole dell'utente (RulesStore)
        // MotoreLibero segue "Cosa puo' fare la tua AI" e richiede una volta sola i rifiuti inutili (Permessi.swift)
        case .apple: return MotoreLibero(base: RuledEngine(base: AppleEngine()))
        case .mlx: return MotoreLibero(base: RuledEngine(base: MLXEngine.shared))
        case .templates: return nil
        }
    }
    /// Nessun modello di testo sul telefono: il perche', gia' scritto per la persona.
    var senzaAI: String? { engineKind == .mlx && MLXEngine.scelta() == nil ? MLXEngine.manca : nil }
    var team: AgentTeam {
        AgentTeam(engine: MacStudio.shared.scrittore(engine)) { [weak self] a, m in await MainActor.run { self?.log(a, m) } }
    }

    // MARK: canali

    /// Collega un canale e lo studia: l'Analista propone argomento e tono, poi partono le istruzioni (Store/IstruzioniChat.swift).
    /// `into`: un canale creato nell'app (es. "AI Spiegata") a cui collegare l'account YouTube, tenendo le sue regole.
    func connectChannel(into localId: UUID? = nil, istruisci: Bool = true) async {
        do {
            let tokens = try await GoogleAuth.shared.signIn(inPiu: GoogleAuth.facoltativi(channels))
            let info = try await YouTubeAPI.myChannel(token: tokens.accessToken)
            let local = localId.flatMap { id in channels.first { $0.id == id && !$0.isConnected } }
            let isNew = local == nil && !channels.contains { $0.youtubeChannelId == info.id }
            var c = channels.first { $0.youtubeChannelId == info.id } ?? local ?? Channel(title: info.title)
            if let local, local.title != info.title {
                log("Account", "il canale su YouTube si chiama \"\(info.title)\": il nome si cambia da YouTube Studio > Personalizzazione")
            }
            // lo stesso canale con un nome nuovo: l'argomento letto da quello di prima non vale piu', a meno che l'abbia scritto la persona
            let rinato = !isNew && !c.youtubeChannelId.isEmpty && c.title != info.title && c.istruzioni?.risposte[IstruzioniCanale.Passo.tema.rawValue] == nil
            c.youtubeChannelId = info.id
            c.title = info.title
            c.thumbnailURL = info.thumbnail
            c.accountEmail = tokens.email
            guard Keychain.save(tokens, for: c.id) else {
                throw GoogleAuth.AuthError.failed("impossibile salvare l'accesso sul telefono")
            }
            log("Account", "collegato \(info.title) (\(tokens.email))")
            if isNew {
                let titles = await YouTubeAPI.recentTitles(playlist: info.uploadsPlaylist, token: tokens.accessToken)
                if let prof = await team.analyst(title: info.title, description: info.description, recentTitles: titles) {
                    c.niche = prof.niche
                    c.tone = prof.tone
                    if let l = prof.language, l.count >= 2 { c.language = l }
                    switch prof.palette { case "sunset": c.palette = .sunset; case "royal": c.palette = .royal
                    case "forest": c.palette = .forest; default: c.palette = .neon }
                    c.format = prof.format == "horizontal" ? .horizontal : .vertical
                    log("Analista", "nicchia: \(c.niche) · tono: \(c.tone) · \(c.language)")
                } else if !info.description.isEmpty {
                    c.niche = String(info.description.prefix(80))
                }
                // il pilota resta spento: prima le istruzioni, un video di prova e il tuo "va bene cosi'"
                c.privacy = .public // con pubblicazione programmata dall'Editore
            }
            if rinato {
                if let prof = await team.analyst(title: info.title, description: info.description, recentTitles: []) { c.niche = prof.niche; c.tone = prof.tone }
                else if !info.description.isEmpty { c.niche = String(info.description.prefix(200)) }
                log("Analista", "il canale ha cambiato nome: adesso parla di \(c.niche)")
            }
            if let ora = channel(c.id) { c.decide = ora.decide; c.piano = ora.piano; c.plan = ora.plan; c.rubriche = ora.rubriche; c.istruzioni = ora.istruzioni }   // approvati durante l'accesso
            update(c)
            if istruisci { await invitaIstruzioni(c.id) }
        } catch {
            avvisa(error.localizedDescription)
        }
    }

    func removeChannel(_ c: Channel) {
        for p in projects where p.channelId == c.id { fermaLavori(p.id); Studio.vivo.togliVideo(p.id); togliGiro(p.id) }
        Gestione.shared.dimentica(c.id)
        Keychain.delete(c.id)
        channels.removeAll { $0.id == c.id }
        projects.removeAll { $0.channelId == c.id }
        save()
    }

    /// Cancellato dalla persona: si ferma anche quello che ci stava lavorando, se no a fine lavoro tornerebbe nell'elenco.
    func cancellaVideo(_ id: UUID) {
        guard let p = projects.first(where: { $0.id == id }) else { return }
        fermaLavori(id)
        if let u = videoURL(p) { try? FileManager.default.removeItem(at: u) }
        if p.giro == true { togliGiro(id) }
        cancellati.insert(id)
        projects.removeAll { $0.id == id }
        Studio.vivo.togliVideo(id)
        // era il video di prova di un canale: istruzioni e approvazione restano, la prova si puo' rifare
        for i in channels.indices where channels[i].istruzioni?.prova == id {
            channels[i].istruzioni?.prova = nil
            if channels[i].istruzioni?.passo == .giudizio { channels[i].istruzioni?.passo = .prova }
        }
        save()
    }
    private func fermaLavori(_ id: UUID) {
        if renderingDi == id { _ = fermaRendering() }
        ChatStore.shared.caricamenti[id]?.cancel()
    }

    // MARK: pipeline

    /// Gli agenti scrivono e dirigono un video nuovo (senza renderizzarlo).
    /// I video piu' visti del mese nella nicchia del canale: letti una volta al giorno insieme allo studio (AppStore+Tendenze.swift).
    func trending(for channel: Channel, force: Bool = false) async -> [YouTubeAPI.TopVideo] {
        await studiaTendenze(channel, force: force)
        return tendenzeLette(channel.id)?.videos ?? []
    }

    /// Short o video lungo? Con "Shorts + lunghi" ne fa uno lungo ogni tre (dopo due Shorts).
    func nextKind(for channel: Channel) -> VideoKind {
        switch RegoleVive.di(channel.id).applicate(a: channel).contentMix {
        case .shorts: return .short
        case .long: return .long
        case .both:
            let recent = projects.filter { $0.channelId == channel.id }.sorted { $0.createdAt > $1.createdAt }.prefix(2)
            return recent.count == 2 && recent.allSatisfy { !$0.isLong } ? .long : .short
        }
    }

    /// Nel calendario i video lunghi hanno il prefisso "Lungo: ".
    static let longPrefix = "Lungo: "
    static func takePlanned(_ channel: inout Channel, long: Bool) -> String? {
        guard var plan = channel.plan, let i = plan.firstIndex(where: { $0.hasPrefix(longPrefix) == long }) else { return nil }
        let item = plan.remove(at: i)
        channel.plan = plan
        return long ? String(item.dropFirst(longPrefix.count)) : item
    }

    /// Perche' l'ultimo `createProject` ha restituito nil (testo pronto per l'utente).
    var createFailure = ""
    /// La domanda a cui le fonti non rispondevano: se in chat arriva un link o un testo si riparte da li'.
    var senzaFonti: String?
    /// Argomenti senza fonti (o scritti male) in questa sessione: l'autopilota ne prova un altro invece di fermarsi.
    private var argomentiNo: [String] = []
    private var scorteIdee = ScorteIdee()
    /// L'ultimo `createProject` e' fallito per colpa dell'argomento, non del motore.
    private(set) var provaAltroArgomento = false

    /// nil = il modello non ha scritto un testo vero: nessun video (il motivo e' in `createFailure` e in `errorMessage`).
    func createProject(channel: Channel, topic: String?, slot: Int = 0, kind: VideoKind? = nil, extraResearch: String = "", pagine: [LinkReader.Page] = [], guida: String = "", indicazioni: Indicazioni? = nil) async -> VideoProject? {
        // da qui in poi gli agenti seguono le regole di questo canale (Agents/RegoleVive.swift)
        guard RegoleVive.ora == channel.id else { return await RegoleVive.$ora.withValue(channel.id) { await createProject(channel: channel, topic: topic, slot: slot, kind: kind, extraResearch: extraResearch, pagine: pagine, guida: guida, indicazioni: indicazioni) } }
        // il diario del calore: tempi e attese vanno a questo video anche se intanto ne aspetta un altro
        guard let misura = RitmoVivo.video else { return await RitmoVivo.$video.withValue(UUID()) { await createProject(channel: channel, topic: topic, slot: slot, kind: kind, extraResearch: extraResearch, pagine: pagine, guida: guida, indicazioni: indicazioni) } }
        // tutti gli argomenti passano di qui: le note di formato e di canale ("(Short ShowGamers)") si tolgono prima di tutto, se no la voce le legge
        let nomi = channels.map(\.title)
        if let t = topic { let p = Indicazioni.senzaNote(t, canali: nomi); if p != t { return await createProject(channel: channel, topic: p, slot: slot, kind: kind, extraResearch: extraResearch, pagine: pagine, guida: guida, indicazioni: indicazioni) } }
        createFailure = ""
        provaAltroArgomento = false
        if let no = senzaAI { createFailure = no; log("Agenti", no); if !autopilotRunning { avvisa(no) }; return nil }      // prima di leggere le fonti: senza chi scrive e' tempo perso
        let chat = ChatStore.shared
        let scheda = chat.apri(.copione, topic.flatMap { $0.isEmpty ? nil : "Scrivo: \($0)" } ?? "Scrivo un video nuovo", canale: channel.id)
        var scritto: UUID?
        defer { chat.chiudi(scheda, ok: scritto != nil, nota: createFailure.isEmpty ? nil : createFailure, progetto: scritto) }
        let ownsBusy = busy == nil
        if ownsBusy { busy = "Gli agenti scrivono il video" }
        defer { if ownsBusy { busy = nil } }
        let collector = PromptCollector()
        var team = self.team
        team.record = { agent, rec in await collector.add(agent, rec) }
        var channel = regolato(self.channel(channel.id) ?? channel) // sempre la versione piu' recente (lezioni comprese), con le tue regole
        let kind = kind ?? nextKind(for: channel)
        let long = kind == .long
        RitmoVivo.apri(misura, lungo: long, daSolo: autopilotRunning || ModalitaNotte.shared.attiva)   // il diario del calore: quanto costa questo video
        defer { RitmoVivo.chiudi(riuscito: scritto != nil, nuovo: scritto, scritto: scritto != nil, perche: scritto != nil ? nil : DiarioCalore.perche(fermato: Task.isCancelled, detto: createFailure)) }
        let mine = projects.filter { $0.channelId == channel.id }
        // il video da imitare e' dello stesso tipo (uno Short insegna agli Short, un lungo ai lunghi)
        team.memory = memory(for: channel, projects: mine.filter { $0.isLong == long })
        let history = channel.argomentiFatti(mine)
        let performance = mine.compactMap { p in p.views.map { (p.youtubeTitle, $0) } }
        let chosen: String
        // calendario editoriale: se c'e' un argomento gia' deciso per questo tipo di video, si usa quello (e si toglie)
        let planned = (topic?.isEmpty ?? true) ? Self.takePlanned(&channel, long: long) : nil
        if let planned, var latest = self.channel(channel.id) { latest.plan = channel.plan; update(latest) }
        if (topic?.isEmpty ?? true) && planned == nil { team.memory.trending = await trending(for: channel).map(\.title) }
        if let s = tendenzeLette(channel.id)?.studio { team.memory.tendenze = s.perStratega; team.memory.tendenzeTitolo = s.perTitolo }
        if let topic, !topic.isEmpty { chosen = topic }
        else if let planned { chosen = Indicazioni.senzaNote(planned, canali: nomi) }
        else if WebResearch.enabled, await Fonti.Stato.shared.ultimo.senzaRete, let noto = Libreria.shared.argomenti(escludi: history + argomentiNo).first { chosen = noto }  // offline: si resta su cio' che si sa
        else {
            do {
                // l'idea in piu' di ieri, se va ancora bene; se no quattro in una volta, le altre restano per i prossimi video
                let chiave = ScorteIdee.chiave(channel, lungo: long, lezioni: team.memory.lessonsBlock(.strategia)), storia = history + argomentiNo
                if let pronta = scorteIdee.prendi(chiave, storia: storia) { chosen = pronta; log("Stratega", "uso un'idea gia' pensata: \(pronta)") } else {
                    let idee = Self.primaMostrabili(try await team.ideas(channel: channel, history: storia, count: AgentTeam.scortaIdee, performance: performance, long: long).filter { RegoleVive.di(channel.id).fermaArgomento($0) == nil }, lungo: long)
                    scorteIdee.metti(Array(idee.dropFirst()), chiave)
                    chosen = idee.first ?? channel.niche
                }
            }
            catch {
                createFailure = error.localizedDescription
                log("Agenti", error.localizedDescription)
                if !Task.isCancelled && !autopilotRunning { avvisa(error.localizedDescription) }
                await MLXEngine.shared.unload()
                return nil
            }
        }
        // un argomento dell'elenco dei no, o di un interruttore spento, si salta: anche se l'ha scelto lo Stratega
        if let no = NoVero.trova(chosen)?.risposta() ?? Permessi.ora.ferma(chosen).map(Permessi.spento) {
            createFailure = no; provaAltroArgomento = true; argomentiNo.append(chosen); log("Agenti", no)
            return nil
        }
        // l'argomento non l'hai detto tu adesso: una tua regola lo puo' fermare
        if (topic ?? "").isEmpty, let r = RegoleVive.di(channel.id).fermaArgomento(chosen) {
            let no = "\"\(chosen)\" non va d'accordo con la tua regola \"\(r)\": ne cerco un altro."
            createFailure = no; provaAltroArgomento = true; argomentiNo.append(chosen); log("Regole", no)
            return nil
        }
        let abilita = ImparaStore.shared.perVideo(chosen), guida = guida + AbilitaAlLavoro.guida(abilita)   // cosa ha imparato
        // quello che hai chiesto tu: gli agenti lo leggono, e alla fine l'app lo applica alla lettera
        let richieste = self.richieste(indicazioni, canale: channel.id, argomento: chosen)
        if let richieste { team.memory.indicazioni = richieste.perIlModello; team.memory.figure = richieste.figure; team.memory.circa = richieste.circa; channel.tone = richieste.tono ?? channel.tone }
        if ownsBusy { busy = "Il Ricercatore legge le fonti" }
        senzaFonti = nil
        let ricerca = chat.apri(.ricerca, "Cerco fatti su: \(chosen)", canale: channel.id)
        // Short su una domanda: le voci e i paragrafi li sceglie l'AI, il testo lo copia il codice (Agents/Giro/FontiScelte.swift). Se non ci riesce resta la ricerca di prima
        var pagine = pagine, riprovate = false
        var trovate = long ? nil : await fontiScelte(chosen, team: team, canale: channel, pagine: pagine)
        // in automatico, prima di lasciare l'argomento: altre parole e inglese, una volta (in chat lo fa ChatStore)
        func altrePagine() async -> [LinkReader.Page]? {
            guard autopilotRunning, !riprovate, pagine.isEmpty, !Task.isCancelled else { return nil }
            riprovate = true; SapereStore.shared.provate = ""
            log("Ricercatore", "le pagine lette non bastano: prima di cambiare argomento cerco con altre parole e in inglese")
            let p = await chat.altraFonte(chosen, store: self)
            log("Ricercatore", p.map { "trovate \($0.count) pagine che rispondono: resto su questo argomento" } ?? "niente nemmeno cosi'. \(SapereStore.shared.provate)")
            return p
        }
        if case .nessuna? = trovate, let altre = await altrePagine() { pagine = altre; trovate = await fontiScelte(chosen, team: team, canale: channel, pagine: altre) }
        if case .nessuna(let lette)? = trovate {
            let no = FontiScelte.avviso(chosen, lette: lette)
            provaAltroArgomento = true; argomentiNo.append(chosen)
            createFailure = no; senzaFonti = chosen
            log("Ricercatore", no)
            chat.chiudi(ricerca, ok: false, nota: "nessuna pagina risponde alla domanda")
            if !Task.isCancelled && !autopilotRunning { avvisa(no) }
            if let planned, var latest = self.channel(channel.id) { latest.plan = (latest.plan ?? []) + [planned]; update(latest) }
            await MLXEngine.shared.unload()
            return nil
        }
        if case .trovate(let f)? = trovate {
            team.memory.library = f; team.memory.facts = Array(f.prefix(Grounding.maxFacts)); team.memory.fontiScelte = true
        } else {
            team.memory.library = await team.researcher(topic: chosen, channel: channel, pagine: pagine)
            team.memory.facts = Grounding.pick(team.memory.library, topic: chosen)
        }
        if WebResearch.enabled, team.memory.facts.count < Grounding.minFacts, extraResearch.isEmpty, let altre = await altrePagine() {
            pagine = altre
            let library = await team.researcher(topic: chosen, channel: channel, pagine: altre), facts = Grounding.pick(library, topic: chosen)
            if facts.count > team.memory.facts.count { team.memory.library = library; team.memory.facts = facts }
        }
        chat.chiudi(ricerca, ok: !team.memory.facts.isEmpty || !WebResearch.enabled, nota: "\(team.memory.facts.count) fatti utili")
        let extraResearch = Fonti.testoUtente(extraResearch, bastano: !pagine.isEmpty && team.memory.facts.count >= Grounding.minFacts)
        team.memory.extraResearch = extraResearch + guida   // `guida`: solo la forma, non conta come fonte
        team.memory.scelte = lezioni(per: channel, argomento: chosen, lungo: long)
        team.memory.research = Grounding.block(team.memory.facts, cite: false) + extraResearch + guida
        if WebResearch.enabled && team.memory.facts.count < Grounding.minFacts && extraResearch.isEmpty {
            // meglio nessun video che un video inventato
            provaAltroArgomento = true
            argomentiNo.append(chosen)
            createFailure = Fonti.perche(chosen, esito: await Fonti.Stato.shared.ultimo)
            log("Ricercatore", createFailure)
            if !Task.isCancelled && !autopilotRunning { avvisa(createFailure) }
            // l'argomento del calendario va in fondo: resta da riprovare, ma non blocca gli altri
            if let planned, var latest = self.channel(channel.id) {
                latest.plan = (latest.plan ?? []) + [long ? Self.longPrefix + planned : planned]
                update(latest)
            }
            await MLXEngine.shared.unload()
            return nil
        }
        if ownsBusy { busy = "Gli agenti scrivono il video" }

        var p = VideoProject(channelId: channel.id, topic: chosen)
        p.kind = kind
        p.seed = Int.random(in: 1...9999)
        p.esperimento = self.channel(channel.id)?.esperimento?.id
        p.lezioni = Set((team.memory.scelte ?? [:]).values.joined().map(Curatore.chiave)).sorted()
        var consiglio: String?   // del Critico
        // ultimi video del canale, dal piu' nuovo: aspetto, gancio e forme non si ripetono
        let recent = mine.filter { !$0.shots.isEmpty }.sorted { $0.createdAt > $1.createdAt }
        p.hookType = LookPicker.hook(hint: nil, seed: p.seed, recent: recent.compactMap(\.hookType))
        team.memory.hook = p.hookType
        team.memory.seed = p.seed
        do {  // un errore qui = nessun video (vedi catch)
        if long {
            // video lungo: scaletta -> un capitolo alla volta -> regia per capitolo (16:9, capitoli YouTube)
            let outline = try await team.outliner(topic: chosen, channel: channel)
            p.youtubeTitle = outline.youtubeTitle
            p.description = outline.description
            p.tags = outline.tags
            p.chapters = outline.chapters
            p.format = .horizontal
            var previous: String?
            for (i, title) in outline.chapters.enumerated() {
                try Task.checkCancellation()
                if ownsBusy { busy = "Capitolo \(i + 1) di \(outline.chapters.count): \(title)" }
                let text = try await team.chapterWriter(topic: chosen, outline: outline, index: i, previous: previous, channel: channel)
                let lines = text.lines
                var shots = await team.direct(lines: lines, openTitle: title, openSubtitle: i == 0 ? channel.title : "Capitolo \(i + 1)",
                                              channel: channel, agent: "Regia \(i + 1)", best: nil, sources: text.sources)
                if !shots.isEmpty {
                    shots[0].style = .reveal   // ogni capitolo si apre con il suo titolo
                    shots[0].title = title.split(separator: " ").prefix(RuleBook.maxTitleWords).joined(separator: " ")
                }
                for k in shots.indices { shots[k].chapter = i }
                p.shots += shots
                previous = lines.last
            }
        } else if !(chat.corrente?.azione?.name.hasPrefix("crea_") == true && MediaScena.shared.haPronti), guida.isEmpty, richieste?.alGiroNuovo ?? true, RegoleVive.di(channel.id).alGiroNuovo, channel.contentMix != .shorts || channel.format == .vertical, try await scriviGiro(&p, team: team, canale: channel, richieste: richieste) {
            // Short spiegato: frasi, immagini e scena insieme (AppStore+Giro.swift). Con foto tue o scelte nel browser no: la scena spiegata non le sa mostrare
        } else {
            if let r = richieste, r.chiusure != nil { team.memory.indicazioni = r.conChiusure }
            var script = try await team.screenwriter(topic: chosen, channel: channel)
            if let review = await team.critic(script: script, topic: chosen, channel: channel), review.score < 8 {
                consiglio = review.feedback
                if review.score < 7 {
                    // si riscrivono solo le frasi indicate; se non viene meglio resta il copione di prima, che e' gia' valido
                    script = await team.ritocca(script, consiglio: review.feedback, topic: chosen, channel: channel)
                }
            }
            p.youtubeTitle = script.youtubeTitle
            p.description = script.description
            p.tags = script.tags
            p.format = channel.contentMix == .shorts ? channel.format : .vertical
            p.shots = await team.director(script: script, channel: channel)
        }
        } catch {
            // niente copione vero = niente video: si dice perche' e non si salva niente
            let why = error is CancellationError || Task.isCancelled ? "Creazione del video fermata." : error.localizedDescription
            createFailure = why
            log("Agenti", why)
            if !(error is CancellationError) && !Task.isCancelled && !autopilotRunning { avvisa(why) }
            // testo da scartare: si passa a un altro argomento; motore fermo: l'argomento del calendario torna al suo posto
            if case AgentError.rejected = error { provaAltroArgomento = true; argomentiNo.append(chosen) }
            if let planned, var latest = self.channel(channel.id) {
                let item = long ? Self.longPrefix + planned : planned
                latest.plan = provaAltroArgomento ? (latest.plan ?? []) + [item] : [item] + (latest.plan ?? [])
                update(latest)
            }
            await MLXEngine.shared.unload()
            return nil
        }
        let regole = RegoleVive.di(channel.id)
        var giudizio: [String: String] = [:]
        if p.giro == true {
            // frasi, voce e figure nascono insieme: qui si sistemano titolo, descrizione e tag; il resto lo segnala il controllo delle regole
            var q = p; regole.applica(&q, richieste: richieste); q.shots = p.shots; p = q
        } else {
            giudizio = await team.rispetta(&p, regole: regole, richieste: richieste, channel: channel)
            regole.applica(&p, richieste: richieste)
            richieste?.applica(&p)     // quello che hai chiesto adesso ha l'ultima parola
        }
        let choice = LookPicker.pick(topic: chosen, title: p.youtubeTitle, firstLine: p.shots.first?.narration ?? "", channel: channel,
                                     recent: recent.map { $0.look ?? .neon }, seed: p.seed)
        p.brandPalette = channel.brandPalette
        p.setLook(choice.look, variant: LookPicker.variant(choice.look, seed: p.seed, recent: recent),
                  brand: channel.brandPalette == true ? channel.palette : nil)
        p.mood = choice.mood
        p.lookReasons = choice.reasons
        regole.aspetto(&p, canale: channel)
        log("Art director", "aspetto: \((p.look ?? choice.look).label) · atmosfera: \((p.mood ?? choice.mood).label) (\((p.lookReasons ?? []).joined(separator: "; ")))")
        var probe = p
        let issues = RuleBook.enforce(&probe, channel: channel)
        if p.giro != true { await team.qa(&p, channel: channel) }
        // le frasi dettate da una tua regola sono parole tue: non si cercano, ma i loro numeri e nomi non fanno da fonte per le altre
        let dettate = Set(regole.frasiFisse.map(Indicazioni.piega))
        let titolo = regole.frasiFisse.reduce(p.youtubeTitle) { $0.replacingOccurrences(of: " | " + $1, with: "") }
        if p.giro != true { p.factsChecked = p.fuoriCatalogo == nil && Grounding.trusted([titolo] + p.shots.map(\.narration).filter { !dettate.contains(Indicazioni.piega($0)) }, facts: team.memory.library, topic: chosen,
                                           extra: [channel.title, channel.niche, extraResearch].joined(separator: " ")) }
        let usate = p.giro == true ? [] : Fonti.usate(p.shots.map(\.narration), fatti: team.memory.library, tema: chosen)
        if !usate.isEmpty { p.fonti = usate; p.description = Fonti.conFonti(p.description, usate, gdelt: await Fonti.Stato.shared.ultimo.gdelt) }
        log("Controllo fatti", p.factsChecked == true ? "numeri e nomi ritrovati nelle fonti"
            : "testo da controllare: l'autopilota non lo carica da solo, puoi caricarlo tu dall'editor")
        imparaDa(p, consiglio: consiglio, qa: Self.lessons(fromQA: issues))
        await rifinisci(&p, team: team, canale: channel, richieste: richieste)
        await team.copertinista(&p, channel: channel)
        let fatti = team.memory.library, testo = p.shots.map(\.narration), sicuro = p.factsChecked == true, altro = [channel.title, channel.niche, extraResearch].joined(separator: " ")
        await ImparaStore.shared.applica(abilita, a: &p, engine: engine) { !sicuro || Grounding.trusted([$0] + testo, facts: fatti, topic: chosen, extra: altro) }
        if p.giro != true { richieste?.applica(&p) }   // quello che hai chiesto per questo video vince su quello che ha imparato
        segnaRegole(&p, regole, richieste: richieste, ai: giudizio, disegno: p.giro == true ? disegno(p.id, regole) : nil)     // per ultime: le tue regole vincono anche sulle abilita'
        await traduci(&p, team: team, canale: self.channel(channel.id) ?? channel)
        p.prompts = await collector.all()
        guard self.channel(channel.id) != nil else {      // tolto mentre si scriveva: niente video senza canale
            createFailure = "Il canale non c'e' piu'."
            await MLXEngine.shared.unload()
            return nil
        }
        update(p)
        scritto = p.id
        if let latest = self.channel(channel.id) { writeChannelFolder(latest) }
        // "quello che serve quando serve": finita la scrittura, il modello esce dalla memoria
        await MLXEngine.shared.unload()
        return p
    }

    /// Le traduzioni sono l'ultimo gruppo di passi semplici: se c'e' abbastanza da scrivere, in automatico le fa il 2B (un solo cambio di
    /// modello, subito prima di liberare la memoria). Le lingue che non passano i controlli le rifa' il modello grande.
    private func traduci(_ p: inout VideoProject, team: AgentTeam, canale: Channel) async {
        let lingue = Traduttore.mancanti(p, canale).count
        guard lingue > 0 else { return }
        let due = Livelli.aMano == nil && (Livelli.caricato ?? .q2b) != .q2b && Livelli.sulTelefono.contains(.q2b)
            && PassoAI.conviene2B(caratteri: lingue * (p.descriptionWithoutChapters.count + p.shots.reduce(0) { $0 + $1.narration.count }))
        guard due else { await team.traduttore(&p, channel: canale); return }
        var q = p
        Livelli.gruppoSemplice(inizia: true)     // se intanto scrivi in chat, risponde il 2B: niente cambi a ogni messaggio
        await PassoAI.$semplice.withValue(true) { await team.traduttore(&q, channel: canale) }
        Livelli.gruppoSemplice(inizia: false)
        if (q.traduzioni ?? []).contains(where: { !$0.problemi.isEmpty }) {
            q.traduzioni = q.traduzioni?.filter(\.problemi.isEmpty)
            await team.traduttore(&q, channel: canale)
        }
        p = q
    }

    /// La descrizione come la scrive l'agente (senza la nota fissa e senza i minuti dei capitoli, aggiunti dall'app).
    static func agentDescription(_ p: VideoProject) -> String {
        Fonti.senzaFonti(Attribuzioni.togli(p.descriptionWithoutChapters)).replacingOccurrences(of: "\n\nVideo creato con animazioni 3D generate e voce sintetica.", with: "")
    }

    /// Costruisce la memoria per gli agenti: lezioni del canale + il video piu' visto come esempio da imitare.
    func memory(for channel: Channel, projects mine: [VideoProject]) -> AgentTeam.AgentMemory {
        var m = AgentTeam.AgentMemory(lessons: channel.lessons)
        m.scelte = lezioni(per: channel)
        if let best = mine.filter({ ($0.views ?? 0) > 0 && $0.insegna && !ScriptParser.isTemplateScript($0.shots.map(\.narration)) }).max(by: { ($0.views ?? 0) < ($1.views ?? 0) }) {
            let enc = JSONEncoder()
            enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            struct S: Encodable { let youtubeTitle: String; let lines: [String] }
            struct D: Encodable { let style: String; let title: String }
            m.bestScript = (try? enc.encode(S(youtubeTitle: best.youtubeTitle, lines: best.shots.map(\.narration)))).flatMap { String(data: $0, encoding: .utf8) }
            m.bestDirection = (try? enc.encode(best.shots.map { D(style: $0.style.rawValue, title: $0.title) })).flatMap { String(data: $0, encoding: .utf8) }
            m.bestViews = best.views ?? 0
        }
        return m
    }

    /// Le correzioni del QA si trasformano in lezioni scritte per gli agenti.
    static func lessons(fromQA issues: [String]) -> [String] {
        issues.compactMap { i in
            if i.contains("titolo oltre") { return "Testo a schermo: massimo \(RuleBook.maxTitleWords) parole per scena." }
            if i.contains("stile ripetuto") { return "Non usare lo stesso stile 3D in due scene consecutive." }
            if i.contains("rivelazione") { return "La prima scena deve sempre essere di stile reveal." }
            if i.contains("narrazione troppo lunga") { return "Frasi di narrazione brevi: massimo \(RuleBook.maxNarrationWords) parole." }
            if i.contains("troppi shot") { return "Massimo \(RuleBook.maxShots) scene per video." }
            return nil
        }
    }

    /// I video fatti prima degli stili non hanno un aspetto: si sceglie ora, uguale per scena, musica, anteprima e miniatura.
    func withLook(_ project: VideoProject) -> VideoProject {
        guard project.look == nil, let channel = channel(project.channelId) else { return project }
        var p = project
        let recent = projects.filter { $0.channelId == p.channelId && $0.id != p.id && $0.look != nil }.sorted { $0.createdAt > $1.createdAt }
        let choice = LookPicker.pick(topic: p.topic, title: p.youtubeTitle, firstLine: p.shots.first?.narration ?? "", channel: channel,
                                     recent: recent.compactMap(\.look), seed: p.seed)
        p.setLook(choice.look, variant: LookPicker.variant(choice.look, seed: p.seed, recent: recent), brand: p.brandPalette == true ? p.palette : nil)
        if p.mood == nil { p.mood = choice.mood }
        p.lookReasons = choice.reasons
        return p
    }

    /// Video fatti dalle versioni vecchie quando il modello non rispondeva: tutti uguali, non si rifanno e non si pubblicano.
    static let templateMessage = "Questo video usa le vecchie frasi fisse, uguali per tutti: crea un video nuovo oppure riscrivi le scene nell'editor."

    /// Progetto pronto da girare, uguale se lo fa l'iPhone o il Mac. nil = vecchie frasi fisse, il video non si fa.
    /// Regole prima della voce: tagli e cambi di stile dopo sposterebbero testi, musica ed effetti.
    func prepared(_ project: VideoProject, channel: Channel) -> VideoProject? {
        guard !ScriptParser.isTemplateScript(project.shots.map(\.narration)) else {
            errorMessage = Self.templateMessage
            log("Rendering", "fermato: \(project.youtubeTitle) usa le vecchie frasi fisse")
            return nil
        }
        var p = withLook(project)
        // scene aggiunte nell'editor e lasciate vuote: niente voce e niente titolo, non si mostrano
        let count = p.shots.count
        for i in p.shots.indices where p.shots[i].narration == Shot.oldPlaceholder { p.shots[i].narration = "" }
        p.shots.removeAll { $0.isBlank }
        if p.shots.count < count { log("Rendering", "tolte \(count - p.shots.count) scene vuote") }
        RuleBook.enforce(&p, channel: channel)
        return p
    }

    func narrationRequest(_ p: VideoProject, channel: Channel) -> NarrationRequest {
        let channel = RegoleVive.di(channel.id).applicate(a: channel)
        var ask = NarrationRequest(lines: p.shots.map(\.narration), styles: p.shots.map(\.style.rawValue),
                                   hasTitle: p.shots.map { !$0.title.isEmpty }, chapters: p.shots.map(\.chapter), duels: p.shots.map(\.duel))
        ask.voiceId = channel.voiceIdentifier
        ask.language = channel.language
        ask.music = channel.music
        ask.seed = p.seed
        ask.look = p.look?.rawValue
        ask.mood = (p.mood ?? channel.defaultMood)?.rawValue
        // la musica non si ripete rispetto all'ultimo video fatto per questo canale
        ask.avoidSignature = projects.filter { $0.channelId == p.channelId && $0.id != p.id && $0.audioSignature != nil }
            .max { $0.createdAt < $1.createdAt }?.audioSignature
        return ask
    }

    /// Voce + rendering 3D + mux. Libera il modello MLX prima, per lasciare la RAM al rendering.
    func render(_ project: VideoProject) async {
        // un video alla volta, e mai due volte lo stesso: chi lo chiede di nuovo aspetta quello che c'e' gia'
        while let gia = inRendering {
            let stesso = renderingDi == project.id
            await gia.value
            if stesso || Task.isCancelled { return }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        let t = Task { await rendi(project) }
        inRendering = t
        renderingDi = project.id
        await withTaskCancellationHandler { await t.value } onCancel: { t.cancel() }
        inRendering = nil
        renderingDi = nil
    }
    /// Il rendering in corso, chiunque l'abbia chiesto: cosi' si puo' fermare anche dalla chat.
    private var inRendering: Task<Void, Never>?
    private var renderingDi: UUID?
    func fermaRendering() -> Bool {
        guard let t = inRendering, !t.isCancelled else { return false }
        t.cancel()
        return true
    }

    /// L'attesa prima di voce e figure. Chi ha chiesto il video in chat intanto puo' scrivere altro. Col Mac al lavoro il telefono caldo non fa aspettare.
    func primaDelVideo(colMac: Bool) async throws {
        let inizio = Date(), libera = busy == nil
        if RitmoVivo.impedimento != nil || !colMac && RitmoVivo.scotta { ChatStore.shared.lasciaCorrere() }
        repeat {
            // mentre si aspettava puo' essere cominciato un altro lavoro: uno alla volta
            while libera, busy != nil {
                try await Task.sleep(nanoseconds: 1_000_000_000)
                if RitmoVivo.fermata(da: inizio) { throw CancellationError() }
            }
            if colMac { try await RitmoVivo.pronto() } else { try await RitmoVivo.fresco("comincio il video") }
        } while libera && busy != nil
    }

    private func rendi(_ project: VideoProject) async {
        // se l'app e' uscita dal primo piano a meta' video (schermo bloccato, telefonata), al ritorno si rifa' da solo
        var aVuoto = 0
        while aVuoto < 3 {
            let uscite = PrimoPiano.uscite, fuori = PrimoPiano.fuori
            await RitmoVivo.$video.withValue(project.id) { await renderUnaVolta(project) }
            guard projects.first(where: { $0.id == project.id })?.status == .failed, PrimoPiano.uscite != uscite, !Task.isCancelled else { return }
            log("Rendering", "l'app non era davanti: rifaccio il video appena torna")
            if PrimoPiano.fuori == fuori { aVuoto += 1 }       // le tue uscite non contano
            do { try await PrimoPiano.aspetta(.pagina); try await Task.sleep(nanoseconds: 700_000_000) } catch { return }
        }
    }

    private func renderUnaVolta(_ project: VideoProject) async {
        // si parte sempre dalla versione di adesso: chi chiama puo' averne una vecchia, o il video puo' essere stato cancellato
        guard let project = projects.first(where: { $0.id == project.id }), let channel = channel(project.channelId) else { return }
        guard project.shots.contains(where: { !$0.narration.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            errorMessage = "Questo video non ha un copione: scrivi le scene nell'editor oppure crea un video nuovo."
            return
        }
        if project.giro == true { await renderGiro(project, channel: channel); return }
        guard var p = prepared(project, channel: channel) else { return }
        let chat = ChatStore.shared
        let scheda = chat.apri(.rendering, "Video: \(p.youtubeTitle)", canale: channel.id, progetto: p.id)
        defer {
            let ora = projects.first { $0.id == project.id }
            chat.chiudi(scheda, ok: ora?.status == .rendered, nota: ora?.lastError)
        }
        // foto e filmati veri con licenza libera: la ricerca puo' durare, la scheda in chat c'e' gia'
        func conImmagini(_ v: VideoProject) async -> VideoProject {
            busy = "Cerco immagini vere per \(v.youtubeTitle)"; defer { busy = nil }
            return await ImmaginiVere(occhio: OcchioVision(), registro: { [weak self] m in Task { @MainActor in self?.log("Immagini", m) } }).prepara(v)
        }
        p = await conImmagini(p)
        // le immagini (tue o cercate) restano sul telefono: quei video li gira lui
        if p.puoFarloIlMac, await MacStudio.shared.prova(p, canale: channel, store: self) { return }  // l'ha fatto il Mac
        // telefono troppo caldo, o batteria sotto il 20% senza carica: si aspetta qui, con la chat ancora libera
        RitmoVivo.apri(p.id, lungo: p.isLong, daSolo: autopilotRunning || ModalitaNotte.shared.attiva)
        var fermato = false
        defer {
            let ora = projects.first { $0.id == project.id }, ok = ora?.status == .rendered
            RitmoVivo.chiudi(riuscito: ok, girato: ok, perche: ok ? nil : DiarioCalore.perche(fermato: fermato || Task.isCancelled, detto: ora?.lastError))
        }
        // col Mac al lavoro il telefono caldo non lo fa aspettare: gli atti li prende lui
        do { try await primaDelVideo(colMac: Insieme.shared.puoFarlo(giro: false)) } catch { fermato = true; return }
        // l'attesa puo' durare minuti: intanto il video puo' essere stato cambiato o cancellato
        guard let ora = projects.first(where: { $0.id == p.id }) else { return }
        if ora != project { guard let q = prepared(ora, channel: channel) else { return }; p = await conImmagini(q) }
        p.status = .rendering
        p.lastError = nil
        update(p)
        let inizio = p       // com'era: alla fine si riscrive solo quello che produce il rendering (UnisciVideo.swift)
        busy = "Faccio il video: \(p.youtubeTitle)"
        progress = 0
        defer { busy = nil; previewFrame = nil }
        await MLXEngine.shared.cediAl3D()   // il 3D e l'AI non lavorano mai insieme
        defer { Task { await MLXEngine.shared.fine3D() } }
        log("Rendering", "inizio: \(p.youtubeTitle)")
        do {
            let base = videosDir.appendingPathComponent(p.id.uuidString)
            if VoiceEngine.isNatural(channel.voiceIdentifier), !VoiceModelStore.isReady {
                busy = "Scarico la voce naturale (\(VoiceModelStore.totalMB) MB, solo questa volta)"
                log("Voce", busy ?? "")
                if await !VoiceModelStore.shared.downloadAndWait(wifiOnly: true) { log("Voce", VoiceModelStore.shared.state.message) }
                try Task.checkCancellation()
                busy = "Faccio il video: \(p.youtubeTitle)"
            }
            let voce = chat.apri(.voce, "Voce e musica", canale: channel.id, progetto: p.id)
            defer { chat.chiudi(voce, ok: false) }   // se era gia' chiusa non cambia niente
            log("Voce", "sintetizzo \(p.shots.count) frasi")
            if let warn = VoiceEngine.notice(voiceId: channel.voiceIdentifier, language: channel.language) { log("Voce", warn) }
            let ask = narrationRequest(p, channel: channel)
            let caf = base.appendingPathExtension("caf")
            let narration = try await Insieme.shared.voce(p.id, ask, to: caf) { try await VoiceEngine().buildNarration(ask, to: caf) }
            Insieme.applica(narration, a: &p)
            if let r = narration.report {
                log("Audio", String(format: "%.1f LUFS, musica %@, %d effetti, sottotitoli: %d parole su %d con il tempo della voce", r.lufs,
                                    narration.signature ?? "spenta", narration.cues.count, narration.markedWords, narration.totalWords))
            }
            chat.chiudi(voce, ok: true)
            if p.isLong { p.description = RuleBook.withChapters(p) }
            ImparaStore.shared.conVoce(&p)
            p.description = Attribuzioni.unisci(p.description, p.daCitare)
            log("Rendering", String(format: "%.1f s a 30 fps, %@", p.totalDuration, p.format.label))
            let silent = base.appendingPathExtension("video.mp4")
            let thumb = base.appendingPathExtension("jpg")
            var foto = FotogrammiDelVideo(durate: p.shots.map(\.duration))
            studioInizia(p)
            let checks = try await Insieme.shared.disegna(p, spec: Insieme.spec(p, narration), narration: narration, to: silent, thumbnail: thumb, store: self) { [weak self] f, img in
                self?.progress = f * 0.95
                if let img { self?.previewFrame = img; self?.tieni(img, f * p.totalDuration, &foto, p, scheda) }
                AppStore.diary(String(format: "Rendering: %.0f%%", f * 100))
            }
            for c in checks { log("Controllo immagini", c) }
            mostraFotogrammi(&foto, checks, p, scheda)
            log("Rendering", "unisco video, voce e musica")
            let final = base.appendingPathExtension("mp4")
            try await Muxer.mux(video: silent, narration: narration.url, to: final)
            try? FileManager.default.removeItem(at: silent)
            // file temporanei: servono solo per unire audio e video
            for ext in ["caf", "m4a"] { try? FileManager.default.removeItem(at: base.appendingPathExtension(ext)) }
            progress = 1
            p.videoFile = final.lastPathComponent
            if FileManager.default.fileExists(atPath: thumb.path) { p.thumbnailFile = thumb.lastPathComponent }
            p.status = .rendered
            guard projects.contains(where: { $0.id == p.id }) else { throw CancellationError() }     // cancellato nel frattempo
            await dopoIlVideo(&p, channel: channel, nelRendering: true)   // copertine, sottotitoli, lingue
            log("Rendering", "pronto: \(p.youtubeTitle)")
        } catch where error is CancellationError || Task.isCancelled {
            p.status = .draft
            p.lastError = "Fermato prima della fine: tocca Fallo per continuare."
            log("Rendering", "fermato: \(p.youtubeTitle)")
        } catch let a as Insieme.AspettaMac {
            p.status = .draft
            p.lastError = a.localizedDescription
            log("Rendering", "\(p.youtubeTitle): \(a.localizedDescription)")
        } catch {
            p.status = .failed
            p.lastError = error.localizedDescription
            log("Rendering", "errore: \(error.localizedDescription) [\(Self.dettaglio(error))]")
        }
        guard projects.contains(where: { $0.id == p.id }) else {
            let base = videosDir.appendingPathComponent(p.id.uuidString)
            for e in ["mp4", "jpg", "video.mp4", "caf", "m4a"] { try? FileManager.default.removeItem(at: base.appendingPathExtension(e)) }
            log("Rendering", "\(p.youtubeTitle): cancellato, tolgo quello che avevo fatto")
            return
        }
        chiudiRendering(p, da: inizio)
    }

    /// Alla fine del rendering (anche del Mac): titolo, testi, scene e data cambiati intanto nella scheda Video restano.
    func chiudiRendering(_ fatto: VideoProject, da inizio: VideoProject) {
        guard let prima = projects.first(where: { $0.id == fatto.id }) else { return }
        modifica(fatto.id) { $0.finito(fatto, da: inizio) }
        if let p = projects.first(where: { $0.id == fatto.id }) { nelloStudio(p) }
        if projects.first(where: { $0.id == fatto.id })?.lastError == VideoProject.copioneCambiato { log("Rendering", "\(prima.youtubeTitle): \(VideoProject.copioneCambiato)") }
        // la copertina scelta a mano durante il rendering vince anche come miniatura
        if let s = prima.copertina?.scelta, prima.copertina?.sceltaAMano == true, s != inizio.copertina?.scelta { scegliCopertina(fatto.id, s) }
    }

    /// Video che si stanno caricando adesso: mai due volte lo stesso.
    private(set) var inCaricamento: Set<UUID> = []

    /// `dallUtente`: il tasto dell'Editor. Se non si puo', si dice subito (chat e Oggi lo dicono da soli).
    func upload(_ project: VideoProject, dallUtente: Bool = false) async {
        // si parte sempre dalla versione di adesso: chi chiama puo' averne una vecchia
        guard let project = projects.first(where: { $0.id == project.id }), !inCaricamento.contains(project.id) else { return }
        guard project.youtubeVideoId == nil, project.status != .uploaded else {
            errorMessage = "\"\(project.youtubeTitle)\" e' gia' su YouTube: non lo carico due volte. YouTube non permette di cambiare il file di un video, quindi per una versione nuova crea un altro video."
            return
        }
        guard let channel = channel(project.channelId), let file = videoURL(project) else { return }
        guard channel.isConnected else { errorMessage = "Collega prima il canale YouTube."; return }
        guard !ScriptParser.isTemplateScript(project.shots.map(\.narration)) else { errorMessage = Self.templateMessage; return }
        if fermaPubblicazione(project) { return }      // Regia.decidi: serve il tuo ok?
        if let until = quotaBlockedUntil, until > Date() {
            log("Editore", "quota YouTube del giorno finita: \(project.youtubeTitle) resta pronto e parte dopo le \(Self.hourFormatter.string(from: until))")
            if dallUtente { errorMessage = "La quota di YouTube di oggi e' finita, si azzera alle \(Self.hourFormatter.string(from: until)): il video resta pronto." }
            return
        }
        var p = conOrarioBuono(project)
        p.status = .uploading
        inCaricamento.insert(p.id)
        defer { inCaricamento.remove(project.id) }
        let uscita = p.publishAt
        modifica(p.id) { $0.status = .uploading; $0.publishAt = uscita; if dallUtente { $0.tenuto = nil } }
        // chiesto dalla chat durante un altro lavoro: barra e stato restano di quel lavoro
        let cartello = Cartello(self), mio = cartello.scrivi("Caricamento su \(channel.title)")
        if mio { progress = 0 }
        let tempo = TempoInPiu("caricamento")   // se l'app va dietro, qualche secondo in piu'; il resto riparte al ritorno
        defer { cartello.togli(); tempo.fine() }
        let scheda = ChatStore.shared.apri(.caricamento, "Carico: \(p.youtubeTitle)", canale: channel.id, progetto: p.id)
        defer { ChatStore.shared.chiudi(scheda, ok: p.status == .uploaded, nota: p.status == .uploaded ? nil : p.lastError) }
        do {
            // durante un altro lavoro non si toccano ne' la barra ne' la memoria: lingue e copertina arrivano dopo
            if mio {
                await primaDiCaricare(&p, channel: channel, cartello: cartello)
                cartello.scrivi("Caricamento su \(channel.title)")
                // la preparazione puo' durare minuti: si tengono le modifiche fatte intanto nella scheda Video
                let fatta = p
                modifica(p.id) { $0.copertina = fatta.copertina; $0.thumbnailFile = fatta.thumbnailFile; $0.cartella = fatta.cartella; $0.traduzioni = fatta.traduzioni }
                guard let ora = projects.first(where: { $0.id == project.id }) else { throw CancellationError() }   // cancellato nel frattempo
                // testo cambiato mentre si preparava: la decisione di prima non vale piu'
                if ora.youtubeTitle != fatta.youtubeTitle || ora.description != fatta.description || ora.tags != fatta.tags {
                    modifica(p.id) { $0.status = .rendered }
                    p.status = .rendered
                    if let x = projects.first(where: { $0.id == project.id }), fermaPubblicazione(x) { return }
                    modifica(p.id) { $0.status = .uploading }
                }
                p = ora
            }
            let token = try await GoogleAuth.shared.accessToken(for: channel)
            // mai una data passata a YouTube: lo pubblicherebbe subito
            if let d = p.publishAt, d < Date().addingTimeInterval(300) {
                p.publishAt = channel.privacy == .public ? ScheduleStudy.nextSlot(channel: channel, long: p.isLong, all: projects.filter { $0.id != p.id }) : nil
                let nuova = p.publishAt
                modifica(p.id) { $0.publishAt = nuova }
                log("Editore", "l'ora di uscita era passata: \(p.publishAt.map { "nuova uscita " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "lo carico senza data")")
            }
            try Task.checkCancellation()       // fermato mentre si preparava: non parte niente
            let id = try await YouTubeAPI.upload(file: file, project: p, channel: channel, token: token) { f in
                Task { @MainActor [weak self] in if cartello.nostro { self?.progress = f } }
            }
            p.youtubeVideoId = id
            p.status = .uploaded
            cleanStorage()
            p.daFinire = YouTubeExtra.daFare(p, channel)
            p.tentativi = nil
            log("Editore", "pubblicato su \(channel.title): https://youtu.be/\(id)")
        } catch {
            // il video resta pronto: si ritenta al prossimo giro dell'autopilota (o a mano)
            p.status = .rendered
            p.lastError = Task.isCancelled ? "Caricamento fermato: il video resta pronto." : error.localizedDescription
            if "\(error)".contains("quotaExceeded") || error.localizedDescription.contains("Quota") {
                quotaBlockedUntil = Self.nextQuotaReset()
            }
            log("Editore", "caricamento non riuscito: \(p.lastError ?? "")")
        }
        // solo l'esito: quello che hai cambiato nella scheda Video durante il caricamento resta
        let esito = p
        modifica(p.id) { $0.status = esito.status; $0.youtubeVideoId = esito.youtubeVideoId; $0.lastError = esito.lastError; $0.daFinire = esito.daFinire; $0.tentativi = esito.tentativi }
        if p.youtubeVideoId == nil, projects.first(where: { $0.id == p.id })?.tenuto == true { tieni(p.id) }     // l'hai fermato tu: l'ok di prima non vale piu'
        if p.youtubeVideoId != nil { RipresaCaricamento.dimentica(p.id) }   // solo ora che l'ID e' salvato
        if p.status == .uploaded { pulisciLavoro(p.id); Studio.vivo.togliFotogrammi(p.id) }      // finito: i fotogrammi non servono piu'
        if p.status == .uploaded { Task { await finisciPubblicazione(p.id) } }   // lingue, sottotitoli e copertina
    }

    /// La quota gratuita di YouTube (10.000 unita' al giorno) si azzera
    /// a mezzanotte ora del Pacifico (le 9:00 in Italia).
    var quotaBlockedUntil: Date? {
        get { UserDefaults.standard.object(forKey: "quotaBlockedUntil") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "quotaBlockedUntil") }
    }
    static func nextQuotaReset() -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
        return cal.startOfDay(for: tomorrow).addingTimeInterval(120)
    }
    static let hourFormatter: DateFormatter = { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f }()

    /// L'autopilota pubblica da solo soltanto quello che passa Regia.decidi: i fatti li raccoglie `decisione` (Gestione.swift).
    func caricaDaSolo(_ p: VideoProject) -> Bool {
        if projects.first(where: { $0.id == p.id })?.tenuto == true || ChatStore.shared.aspettaRisposta(p.id) { return false }   // "lo tengo", o la domanda e' ancora aperta
        return decisioneTua(p)
    }

    /// Video gia' pronti ma non ancora caricati (rete assente, quota finita): l'autopilota li carica per primi.
    func uploadPending(channel: Channel) async {
        func pronto(_ p: VideoProject) -> Bool { p.channelId == channel.id && p.status == .rendered && p.youtubeVideoId == nil && p.videoFile != nil }
        // solo gli id: ogni caricamento dura minuti e intanto un video puo' essere cambiato, pubblicato a mano o cancellato
        for id in projects.filter(pronto).map(\.id) {
            if Task.isCancelled { return }
            guard let p = projects.first(where: { $0.id == id }), pronto(p), caricaDaSolo(p) else { continue }   // uno alla volta: quelli appena caricati contano per originalita' e ritmo
            if let until = quotaBlockedUntil, until > Date() { return }
            await upload(p)
        }
    }

    /// Aggiorna visualizzazioni e like dei video pubblicati: lo Stratega li usa per capire cosa funziona.
    func refreshStats() async {
        for channel in channels where channel.isConnected {
            let ids = projects.filter { $0.channelId == channel.id }.compactMap(\.youtubeVideoId)
            guard !ids.isEmpty, let token = try? await GoogleAuth.shared.accessToken(for: channel),
                  let stats = try? await YouTubeAPI.statistics(ids: ids, token: token) else { continue }
            for i in projects.indices {
                if let id = projects[i].youtubeVideoId, let st = stats[id] {
                    projects[i].views = st.views
                    projects[i].likes = st.likes
                }
            }
            log("Analista", "statistiche aggiornate per \(channel.title)")
            writeChannelFolder(self.channel(channel.id) ?? channel)
            let ranked = projects.filter { $0.channelId == channel.id && $0.views != nil && $0.voto != -1 }.sorted { ($0.views ?? 0) > ($1.views ?? 0) }
            if ranked.count >= 4, let top = ranked.first, let low = ranked.last, (top.views ?? 0) > 2 * max(1, low.views ?? 0) {
                // il canale di adesso, non quello di prima della rete: intanto puoi aver approvato, dettato o cambiato chi decide
                guard var c = self.channel(channel.id) else { continue }
                c.learn("Il pubblico preferisce video come \"\(top.youtubeTitle)\" (\(top.views ?? 0) visualizzazioni) a video come \"\(low.youtubeTitle)\" (\(low.views ?? 0)).", da: .pubblico)
                update(c)
            }
            await leggiNumeri(channel.id)
            curaMemoria(channel.id)
        }
        save()
        await finisciTutte()
    }

    /// Se la domanda chiedeva i numeri dei fatti, anche la risposta d'esempio li ha: altrimenti il modello impara a non citarli.
    static func withSource(_ s: Shot, _ rec: PromptRecord) -> String {
        guard rec.prompt.contains(Grounding.rules), let n = s.facts, !n.isEmpty else { return s.narration }
        return s.narration + " [\(n.map(String.init).joined(separator: ", "))]"
    }

    /// Esporta i dati per specializzare il modello sul Mac.
    /// Solo quello che hai approvato tu, col 👍: la versione FINALE dei video (con le tue correzioni) e le risposte della chat.
    /// `quiet`: preparazione automatica per il Mac, senza riempire il registro.
    @discardableResult
    func exportTrainingData(quiet: Bool = false) throws -> URL {
        var lines: [String] = []
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        func msg(_ rec: PromptRecord, _ answer: Encodable) throws -> String {
            let a = String(data: try enc.encode(AnyEncodable(answer)), encoding: .utf8)!
            let obj: [String: Any] = ["approvato": true, "messages": [      // il Mac prende solo le righe con questo segno
                ["role": "system", "content": rec.system],
                ["role": "user", "content": rec.prompt],
                ["role": "assistant", "content": a],
            ]]
            return String(data: try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys, .withoutEscapingSlashes]), encoding: .utf8)!
        }
        let regole = RulesStore.shared.testiDelProgrammatore
        for channel in channels {
            for p in projects where p.channelId == channel.id && (p.status == .uploaded || p.status == .rendered) && p.testoApprovato && !MemoriaEsempi.delProgrammatore(p.prompts.values.flatMap { [$0.system, $0.prompt] }, regole) {
                if let rec = p.prompts["Sceneggiatore"] {
                    struct S: Encodable { let youtubeTitle: String; let description: String; let tags: [String]; let lines: [String] }
                    lines.append(try msg(rec, S(youtubeTitle: p.youtubeTitle, description: Fonti.senzaFonti(p.description), tags: p.tags,
                                                lines: p.shots.map { Self.withSource($0, rec) })))
                }
                struct D: Encodable { let style: String; let title: String; let subtitle: String }
                struct Dir: Encodable { let shots: [D] }
                func direction(_ shots: [Shot]) -> Dir {
                    Dir(shots: shots.map { D(style: $0.style.rawValue, title: $0.title, subtitle: $0.subtitle) })
                }
                if let rec = p.prompts["Regista"] {
                    lines.append(try msg(rec, direction(p.shots)))
                }
                // video lunghi: scaletta + ogni capitolo (testo e regia) diventano esempi separati
                if p.isLong, let titles = p.chapters {
                    if let rec = p.prompts["Scaletta"] {
                        struct O: Encodable { let youtubeTitle: String; let description: String; let tags: [String]; let chapters: [String] }
                        lines.append(try msg(rec, O(youtubeTitle: p.youtubeTitle, description: Self.agentDescription(p),
                                                    tags: p.tags, chapters: titles)))
                    }
                    for i in titles.indices {
                        let shots = p.shots.filter { $0.chapter == i }
                        guard !shots.isEmpty else { continue }
                        struct L: Encodable { let lines: [String] }
                        if let rec = p.prompts["Capitolo \(i + 1)"] { lines.append(try msg(rec, L(lines: shots.map { Self.withSource($0, rec) }))) }
                        if let rec = p.prompts["Regia \(i + 1)"] { lines.append(try msg(rec, direction(shots))) }
                    }
                }
            }
        }
        // chat: solo le risposte con 👍
        for (rec, answer) in ChatStore.shared.trainingExamples() {
            let obj: [String: Any] = ["approvato": true, "messages": [["role": "system", "content": rec.system], ["role": "user", "content": rec.prompt],
                                                   ["role": "assistant", "content": answer]]]
            lines.append(String(data: try JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys, .withoutEscapingSlashes]), encoding: .utf8)!)
        }
        let url = docs.appendingPathComponent("canaliai-training.jsonl")
        try USBLink.scriviEsempi(lines, in: url)   // atomico, con l'impronta per il Mac
        if !quiet { log("Addestramento", "esportati \(lines.count) esempi in \(Cartella.inFile) > canaliai-training.jsonl") }
        return url
    }

    /// Autopilota: per ogni canale con autopilota attivo, gli agenti preparano N video,
    /// li renderizzano e (se abilitato) li caricano. Con "Modalita' continua" ricomincia ogni `everyHours` ore.
    /// Va tenuto in primo piano: iOS sospende le app in background, quindi lascia l'iPhone in carica con l'app aperta.
    @Published var autopilotRunning = false { didSet { SchermoAcceso.imposta("app", working) } }
    /// Tra un giro e l'altro (Modalita' continua): la chat puo' lavorare.
    @Published var autopilotRiposa = false   // lo cambia anche `riposo` (Gestione.swift)
    /// Nessun lavoro in corso, nemmeno dell'autopilota (`working` resta vero anche quando riposa: lo schermo non si deve spegnere).
    var libero: Bool { busy == nil && (!autopilotRunning || autopilotRiposa) }
    private var giroAutopilota = UUID()
    /// Il giro in corso e' solo per questo canale (nil = per tutti).
    private(set) var giroSolo: UUID?
    func runAutopilot(only: UUID? = nil) {
        // l'interruttore spegne i giri che l'app fa da sola; un video che hai ordinato tu si fa lo stesso
        if !Permessi.ora.autopilota, !(only.map(haOrdini) ?? false) {
            log("Autopilota", Permessi.spento(.autopilota)); errorMessage = Permessi.spento(.autopilota); return
        }
        runningTask?.cancel()
        autopilotRiposa = false
        autopilotRunning = true
        giroSolo = only
        Sottofondo.autopilotaPartito(only)
        let giro = UUID()
        giroAutopilota = giro
        // ordinato dalla chat o no: ogni canale scrive nella sua conversazione, non in quella di chi l'ha acceso
        runningTask = ContestoChat.$conversazione.withValue(nil) { Task {
            // i modelli stanno arrivando proprio adesso: i video che fa da solo aspettano, se no verrebbero piu' poveri. Quelli ordinati in chat no: li' te l'ha gia' chiesto.
            if only == nil, ChatStore.modelliInArrivo?() == true {
                log("Autopilota", "aspetto che l'AI finisca di scaricarsi, poi comincio")
                while !Task.isCancelled, ChatStore.modelliInArrivo?() == true { try? await Task.sleep(nanoseconds: 20_000_000_000) }
            }
            repeat {
                log("Autopilota", "avvio giro")
                await refreshStats()
                var visti: Set<UUID> = []       // si rilegge l'elenco ogni volta: un canale collegato durante il giro ci entra
                while let channel = channels.first(where: { !visti.contains($0.id) && ($0.autopilot || haOrdini($0.id)) && (only == nil || $0.id == only) }) {
                    visti.insert(channel.id)
                    if self.channel(channel.id)?.guidato == true || !channel.autopilot { await giroGuidato(channel.id); continue }
                    if haOrdini(channel.id) { await giroGuidato(channel.id); if only != nil { continue } }
                    if autoUpload && channel.isConnected { await uploadPending(channel: channel) }
                    let done = projects.filter { $0.channelId == channel.id && $0.createdAt > Date().addingTimeInterval(-20 * 3600) }.count
                    giri: for slot in done..<(done + regolato(channel).daPreparare) {
                        guard !Task.isCancelled, await siPuoContinuare() else { break }
                        // prima le idee approvate nel piano (tipo, data e richieste loro), poi quelle nuove
                        var made: VideoProject?
                        switch await scriviDalPiano(channel.id) {
                        case .fatto(let p): made = p
                        case .fermata: continue
                        case .motoreFermo: break
                        case .niente:
                            guard puoProdurre(self.channel(channel.id) ?? channel, .autopilota) else { break giri }     // intanto hai cambiato chi decide
                            made = await createProject(channel: channel, topic: nil, slot: slot)
                        }
                        // argomento senza fonti: se ne provano al massimo altri due
                        for _ in 0..<2 where made == nil && provaAltroArgomento && !Task.isCancelled {
                            log("Autopilota", "provo un altro argomento")
                            made = await createProject(channel: channel, topic: nil, slot: slot)
                        }
                        if let p = made { made = await diverso(p, canale: self.channel(channel.id) ?? channel, slot: slot) }
                        guard let p = made else {
                            if Task.isCancelled { break }
                            errorMessage = createFailure
                            break  // stesso modello, stesso problema: si riprova al prossimo giro
                        }
                        if Task.isCancelled { break }
                        // col Mac collegato: lui fa questo video mentre l'iPhone passa al prossimo
                        if await MacStudio.shared.affida(p, altri: done + regolato(channel).daPreparare - slot - 1, store: self) { continue }
                        await render(p)
                        dopoIlVideo(p.id)
                        if autoUpload, let ready = projects.first(where: { $0.id == p.id }), ready.status == .rendered, caricaDaSolo(ready) {
                            await upload(ready)
                        }
                    }
                    if MacStudio.shared.coda { continue }   // prima si scrivono i copioni di tutti i canali, poi si aspetta il Mac
                    await MacStudio.shared.raccogli(self)
                    if autoUpload && channel.isConnected { await uploadPending(channel: channel) }
                }
                if MacStudio.shared.coda {
                    await MacStudio.shared.raccogli(self)
                    for channel in channels where autoUpload && channel.isConnected && channel.autopilot && (only == nil || channel.id == only) { await uploadPending(channel: channel) }
                }
                if !continuous || only != nil || Task.isCancelled { break }
                log("Autopilota", "prossimo giro tra \(everyHours) ore (tieni l'app aperta)")
                await riposo(fino: Date().addingTimeInterval(Double(everyHours) * 3600))
            } while !Task.isCancelled
            log("Autopilota", Task.isCancelled ? "fermato" : "completato")
            if giroAutopilota == giro { autopilotRunning = false; autopilotRiposa = false }   // un giro vecchio non spegne quello nuovo
        } }
    }
    func stopAutopilot() { runningTask?.cancel(); Finestrella.shared.fermaAnticipo(); Gestione.shared.fermaOrdini(); autopilotRunning = false; autopilotRiposa = false }
}

/// Raccoglie le domande fatte agli agenti durante la creazione di un video.
actor PromptCollector {
    private var records: [String: PromptRecord] = [:]
    func add(_ agent: String, _ rec: PromptRecord) { records[agent] = rec }
    func all() -> [String: PromptRecord] { records }
}

struct AnyEncodable: Encodable {
    let value: Encodable
    init(_ v: Encodable) { value = v }
    func encode(to encoder: Encoder) throws { try value.encode(to: encoder) }
}
