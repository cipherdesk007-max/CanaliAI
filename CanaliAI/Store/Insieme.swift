import AVFoundation
import Combine
import CryptoKit
import SwiftUI
import UIKit

/// Telefono e Mac insieme, dalla parte dell'app. Le decisioni sono in Direttore.swift, i file in LavoriInsieme.swift, il disegno in AttiRenderer.swift.
///
/// Agganci: AppStore.renderUnaVolta (voce, spec, disegna, "aspetta il Mac"), MacStudio (affida, mettiInCoda, raccogli, prova, avvia).
/// Gli Short del giro nuovo (scena.json) passano da qui con `disegnaGiro`: stessa coda, stessi atti, un'altra pagina (PaginaWebKit).
/// La voce, la musica e l'unione le fa sempre il telefono: cosi' la voce del canale e' una sola e il Mac disegna soltanto.
@MainActor
final class Insieme: ObservableObject {
    static let shared = Insieme()

    /// Un video lungo senza il Mac: non e' un errore, resta in coda.
    struct AspettaMac: LocalizedError {
        var motivo: String?
        var errorDescription: String? { "\(motivo ?? Direttore.collega): testo, fatti e voce sono pronti, il video resta in coda." }
    }

    struct Riga: Identifiable, Equatable { var id: String; var titolo: String; var frase: String; var fatto: Double; var fermo: Bool }
    @Published private(set) var telefono = "libero"
    @Published private(set) var mac = "non collegato"
    @Published private(set) var coda: [Riga] = []
    @Published private(set) var uguali: ProvaUguali.Esito?

    private let lavori: LavoriInsieme
    private var casa: URL { lavori.casa }
    private var scena: String?
    private var pagina: PaginaAtti?, paginaGiro: PaginaWebKit?, paginaDi: String?
    private var confronto: String?                  // "controlla l'atto 3 del Mac"
    private var disegno: String?                    // il video che AppStore sta aspettando
    /// Il telefono non puo' disegnare: app dietro, o iOS nega la scheda grafica.
    private var dietro: Bool { !PrimoPiano.puo(.pagina) }
    private var affidati: [UUID] = []               // preparati dall'autopilota: li finisce `raccogli`
    private var battito: Task<Void, Never>?
    private var ripreso: [String: Date] = [:]
    private var confrontiPersi = Interruzioni()
    private var inProva = false
    private weak var store: AppStore?

    private init() {
        let fm = FileManager.default
        var c = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("insieme", isDirectory: true)
        lavori = LavoriInsieme(casa: c, documenti: fm.urls(for: .documentDirectory, in: .userDomainMask)[0], impronta: MacStudio.impronta)
        var v = URLResourceValues()
        v.isExcludedFromBackup = true
        try? c.setResourceValues(v)
        lavori.diario = { AppStore.diary($0) }
    }

    /// Il programma del Mac sa lavorare ad atti (o non c'e' nessun Mac). Col programma vecchio resta la strada di MacStudio.
    static var guida: Bool { MacStudio.shared.mac.map { $0.atti != nil } ?? true }

    private var macAtti: MacPresenza.Atti? { MacStudio.shared.modo == .telefono ? nil : MacStudio.shared.mac?.atti }
    /// Il Mac c'e' e puo' disegnare anche questo tipo di video: il telefono caldo non fa aspettare lui.
    func puoFarlo(giro: Bool) -> Bool { momento().vivo && (!giro || macAtti?.giro == true) }
    private var macPuo: Bool { macAtti?.pronto == true }
    /// Il Mac c'e' ma non disegna: "Collega il Mac" sarebbe la cosa sbagliata da dire.
    private var motivo: String? {
        if MacStudio.shared.modo == .telefono { return "Hai scelto solo l'iPhone: i video lunghi hanno bisogno anche del Mac" }
        if !Self.guida { return "Aggiorna il programma sul Mac" }
        guard let a = macAtti, !a.pronto else { return nil }
        return "Il Mac non e' ancora pronto" + (a.motivo.map { " (\($0.trimmingCharacters(in: CharacterSet(charactersIn: ". "))))" } ?? "")
    }
    private func momento() -> Momento {
        // la presenza sparisce dopo 30 s senza battito: per riprendersi gli atti se ne aspettano 60 (cavo mosso per sbaglio)
        var m = lavori.momento(macPuo: MacStudio.shared.modo != .telefono && (macPuo || MacStudio.shared.mac == nil), uguali: uguali?.ok)
        m.motivo = motivo
        m.davanti = !dietro
        m.telefonoDisegna = disegno != nil
        return m
    }

    // MARK: battito

    func avvia(_ store: AppStore) {
        guard battito == nil else { return }
        self.store = store
        let n = NotificationCenter.default
        n.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            // iOS sta per fermare l'app: il Mac deve avere gia' tutto quello che puo' fare
            MainActor.assumeIsolated { guard let self else { return }; _ = self.lavori.giro(self.momento()); self.mostra() }
        }
        battito = Task { [weak self, weak store] in
            while !Task.isCancelled {
                if let self, let store { self.batti(store) }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func batti(_ store: AppStore) {
        leggiProva()
        lavori.misuraMac(macAtti?.ms_fotogramma)
        // video cancellati o gia' finiti: via i pezzi
        for v in lavori.d.coda where !v.prova && v.id != disegno {
            guard let p = store.projects.first(where: { $0.id.uuidString == v.id }) else { togli(v.id); continue }
            if [.rendered, .uploading, .uploaded].contains(p.status) { togli(v.id) }
        }
        if !lavori.d.coda.isEmpty { lavori.giro(momento()) }
        mostra()
        // da dietro, con la finestrella aperta, si riprende solo quello che e' tutto disegnato: manca l'unione
        guard !dietro || PrimoPiano.vivaDietro, disegno == nil, !inProva, store.libero, store.busy == nil else { return }
        let m = momento()
        if !dietro, m.vivo, uguali == nil, UserDefaults.standard.object(forKey: "insieme.provaDopo") as? Date ?? .distantPast < Date() {
            inProva = true
            Task { await self.provaDaSola(store); self.inProva = false }
            return
        }
        // l'app e' libera: si riprende quello che aspettava. Uno alla volta, e non di continuo se qualcosa non va.
        // Senza Mac: quello che e' tutto disegnato (manca l'unione) e gli Short che erano stati affidati a lui (restano "in lavorazione"); i lunghi aspettano il cavo.
        for v in lavori.d.coda where !v.prova && !v.fermo && Date().timeIntervalSince(ripreso[v.id] ?? .distantPast) > 300 {
            guard let p = store.projects.first(where: { $0.id.uuidString == v.id }), p.status != .failed, !affidati.contains(p.id),
                  !dietro || v.finito && v.daProvare.isEmpty, m.vivo || v.finito || !v.vuoleIlMac && p.status == .rendering else { continue }
            ripreso[v.id] = Date()
            Task { await store.render(p) }
            return
        }
    }

    private func mostra() {
        let m = momento(), r = lavori.d.chiFaCosa(m)
        let t = dietro ? (PrimoPiano.davanti ? "in pausa: iOS non da' la scheda grafica" : "in pausa: l'app non era davanti") : confronto ?? (r.telefono == "libero" ? (store?.busy ?? "libero") : r.telefono)
        if telefono != t { telefono = t }
        let x = MacStudio.shared.modo == .telefono ? "non usato: hai scelto solo l'iPhone" : !Self.guida ? "programma da aggiornare" : macAtti.map { $0.pronto ? ($0.giro != true && lavori.d.coda.contains { $0.giro == true && !$0.finito } ? "programma da aggiornare: gli Short che spiegano li disegna il telefono" : r.mac) : $0.motivo ?? "non e' pronto" } ?? r.mac
        if mac != x { mac = x }
        let c = lavori.d.coda.map { v in Riga(id: v.id, titolo: v.prova ? "Prova delle immagini" : v.titolo, frase: lavori.d.frase(v, m), fatto: Double(v.fatti) / Double(max(1, v.quadri)), fermo: v.fermo) }
        if coda != c { coda = c }
    }

    /// Video che il Mac puo' portare avanti anche a telefono bloccato, e quanto manca.
    var sulMac: Int { macPuo ? lavori.d.coda.filter { !$0.prova && !$0.finito && !$0.soloTelefono && !$0.fermo }.count : 0 }
    var fineMac: Double? { var m = momento(); m.davanti = false; return lavori.d.coda.last.flatMap { lavori.d.manca($0.id, m) } }

    // MARK: voce

    private struct Voce: Codable {
        var chiave: String
        var durate: [Double], parlato: [Double], parole: [[Double]?], rms: [Float], basso: [Float], battiti: [Double], effetti: [SFXCue]
        var firma: String?, rapporto: MasterReport?, segnate: Int, totali: Int
        var riserva: String?
    }
    private func cartellaVoce(_ id: UUID) -> URL { casa.appendingPathComponent("voci/\(id.uuidString)", isDirectory: true) }

    /// La voce fatta una volta sola: se testo, voce e musica sono gli stessi si riusa quella di prima (video in coda, app chiusa a meta').
    func voce(_ id: UUID, _ ask: NarrationRequest, to url: URL, fai: () async throws -> Narration) async throws -> Narration {
        var a = MacAudio(ask)
        a.evita = nil                       // la musica dell'ultimo video cambia col tempo: non deve far rifare la voce
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        let chiave = Self.sha((try? e.encode(a)) ?? Data()) + (ask.voiceId) + AppVersione.testo
        let dir = cartellaVoce(id), nota = dir.appendingPathComponent("voce.json"), suono = dir.appendingPathComponent("voce.caf"), fm = FileManager.default
        if let d = try? Data(contentsOf: nota), let v = try? JSONDecoder().decode(Voce.self, from: d), v.chiave == chiave, fm.fileExists(atPath: suono.path),
           // quella di riserva si tiene solo per finire gli atti gia' cominciati: cambiarla li butterebbe
           v.riserva == nil || lavori.d.video(id.uuidString)?.atti.contains(where: { $0.stato != .libero }) == true {
            try? fm.removeItem(at: url)
            try fm.copyItem(at: suono, to: url)
            return Narration(url: url, shotDurations: v.durate, speechDurations: v.parlato, wordTimes: v.parole, rms: v.rms, musicLow: v.basso, beats: v.battiti, cues: v.effetti,
                             signature: v.firma, riserva: v.riserva, report: v.rapporto, markedWords: v.segnate, totalWords: v.totali)
        }
        let n = try await fai()
        try? fm.removeItem(at: dir)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try fm.copyItem(at: n.url, to: suono)
        let v = Voce(chiave: chiave, durate: n.shotDurations, parlato: n.speechDurations, parole: n.wordTimes, rms: n.rms, basso: n.musicLow, battiti: n.beats, effetti: n.cues,
                     firma: n.signature, rapporto: n.report, segnate: n.markedWords, totali: n.totalWords, riserva: n.riserva)
        try JSONEncoder().encode(v).write(to: nota, options: .atomic)
        return n
    }

    /// Lo stesso spec da qualunque parte si arrivi: se cambiasse, gli atti gia' fatti andrebbero buttati.
    static func applica(_ n: Narration, a p: inout VideoProject) {
        for i in p.shots.indices where i < n.shotDurations.count {
            p.shots[i].duration = n.shotDurations[i]
            p.shots[i].speech = n.speechDurations[i]
            p.shots[i].wordTimes = n.wordTimes[i]
        }
        p.audioSignature = n.signature
    }
    static func spec(_ p: VideoProject, _ n: Narration) -> SceneSpec {
        var s = SceneSpec(project: p)
        MediaScena.riempi(&s, p)
        ImmaginiVere.riempi(&s, p)
        s.beats = n.beats
        s.cues = n.cues.map { SceneSpec.SpecCue(t: $0.t, kind: $0.kind.rawValue) }
        s.samples = campioni
        return s
    }
    /// PROGETTO 3.4: mai sotto 8, uguali per tutto il video e per tutte e due le macchine.
    static let campioni = 8

    // MARK: disegno

    /// Al posto di SceneRenderer.render: disegna `p` con chi c'e', e mette in `dest` il video senza suono. Riparte dagli atti gia' fatti.
    func disegna(_ p: VideoProject, spec: SceneSpec, narration n: Narration, to dest: URL, thumbnail: URL, store: AppStore, onFrame: @escaping (Double, UIImage?) -> Void) async throws -> [String] {
        let note = try await porta(try metti(p, spec: spec, n), in: dest, store: store, onFrame: onFrame)
        await miniatura(dest, spec, thumbnail)
        return note
    }

    /// Lo stesso per uno Short del giro nuovo: scena e tempi sono gli stessi byte sulle due macchine, e i tagli li ha gia' decisi la linea del tempo.
    func disegnaGiro(_ p: VideoProject, _ q: Officina.DaDisegnare, to dest: URL, store: AppStore, onFrame: @escaping (Double, UIImage?) -> Void) async throws -> [String] {
        let id = try metti(p, q)
        await MLXEngine.shared.cediAl3D()   // il 3D e l'AI non stanno mai insieme in memoria
        defer { Task { await MLXEngine.shared.fine3D() } }
        return try await porta(id, in: dest, store: store, onFrame: onFrame)
    }

    /// Dal video in coda al file senza suono.
    private func porta(_ id: String, in dest: URL, store: AppStore, onFrame: @escaping (Double, UIImage?) -> Void) async throws -> [String] {
        disegno = id
        SchermoAcceso.tieni("insieme")
        defer { disegno = nil; chiudiPagina(); SchermoAcceso.lascia("insieme"); mostra() }
        do {
            var note = try await lavora(finche: id, onFrame: onFrame)
            note += try await unisci(id, in: dest, onFrame: onFrame)
            return note.isEmpty ? ["tutto a posto"] : note
        } catch where error is CancellationError || Task.isCancelled {
            lavori.ferma(id)
            lavori.giro(momento())
            throw CancellationError()
        } catch where !(error is AspettaMac) {
            lavori.ferma(id)                // un video che non riesce resta li', con gli atti fatti, ma non blocca quelli dopo
            lavori.giro(momento())
            throw error
        }
    }

    private func metti(_ p: VideoProject, spec: SceneSpec, _ n: Narration) throws -> String {
        guard let r = SceneSchemeHandler.root else { throw SceneRenderer.RenderError.notReady("cartella Scene non trovata nell'app") }
        let s = try scena ?? lavori.pubblicaScena(r)
        scena = s
        let tre = { (x: [Float]) in x.map { (Double($0) * 1000).rounded() / 1000 } }
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        let impronta = Self.sha(try e.encode(spec) + e.encode(tre(n.rms)) + e.encode(tre(n.musicLow)) + Data((s + p.format.rawValue).utf8))
        let durate = p.shots.map(\.duration)
        // oltre questa misura il programma del Mac non legge il lavoro (atti.py, MASSIMO)
        var peso = 0
        for r in spec.shots.flatMap({ $0.reale ?? [] }) { for x in [r.src ?? "", r.maschera ?? ""] + (r.foto ?? []) { peso += x.utf8.count } }
        let v = VideoInCoda(id: p.id.uuidString, impronta: impronta, titolo: p.youtubeTitle, lungo: p.isLong, soloTelefono: !p.attiAlMac || peso > 38_000_000,
                            atti: Atti.dividi(durate: durate, gruppi: p.shots.map(\.chapter), minimo: p.isLong ? 20 : 6))
        try lavori.aggiungi(v) { q in
            LavoroAtti(id: q.lavoro, titolo: q.titolo, formato: p.format.rawValue, scena: s, campioni: Self.campioni, quadri: Atti.quadri(durate).reduce(0, +), spec: spec,
                       rms: tre(n.rms), basso: tre(n.musicLow), atti: q.atti.map { .init(n: $0.n, da: $0.da, a: $0.a, passo: $0.passo) })
        }
        return v.id
    }

    private func metti(_ p: VideoProject, _ q: Officina.DaDisegnare) throws -> String {
        guard let r = SceneSchemeHandler.root else { throw SceneRenderer.RenderError.notReady("cartella Scene non trovata nell'app") }
        let s = try scena ?? lavori.pubblicaScena(r)
        scena = s
        var v = VideoInCoda(id: p.id.uuidString, impronta: Self.sha(q.scena + Data([0]) + q.tempi + Data(s.utf8)), titolo: p.youtubeTitle, lungo: p.isLong,
                            // un programma del Mac che non conosce scena.json non va nemmeno provato; un video lungo invece lo aspetta aggiornato
                            soloTelefono: !p.isLong && macAtti != nil && macAtti?.giro != true,
                            atti: q.linea.atti.enumerated().map { AttoVideo(n: $0, da: $1.da, a: $1.a) })
        v.giro = true
        try lavori.aggiungi(v, file: ["scena.json": q.scena, "tempi.json": q.tempi]) { x in
            LavoroAtti(id: x.lavoro, titolo: x.titolo, formato: p.format.rawValue, scena: s, campioni: Self.campioni, quadri: q.linea.fotogrammi, spec: nil,
                       giro: .init(scena: Self.sha(q.scena), tempi: Self.sha(q.tempi)), rms: [], basso: [],
                       atti: zip(x.atti, q.linea.atti).map { .init(n: $0.n, da: $0.da, a: $0.a, passo: 1, id: $1.id) })
        }
        lavori.corretto(v.id, Data("{}".utf8))       // niente correzioni: i conti li ha gia' fatti la scheda, e la pagina ricalcola tutto da scena e tempi
        return v.id
    }

    /// Il telefono prende un atto dopo l'altro finche' `id` non e' finito. Intanto `batti` ascolta il Mac ogni secondo.
    private func lavora(finche id: String, onFrame: @escaping (Double, UIImage?) -> Void) async throws -> [String] {
        var note: [String] = [], fermoDa: Date?, macFermoDa: Date?, persi = 0, ceduti: Set<String> = []
        while true {
            try Task.checkCancellation()
            guard let v = lavori.d.video(id) else { throw CancellationError() }
            // un atto del Mac entra nel video solo se il telefono lo disegna uguale: si guarda appena arriva, tra un atto e l'altro
            if let a = v.daProvare.first, !dietro { try await prova(a, di: v); continue }
            if v.finito, v.daProvare.isEmpty { return note }
            if let q = lavori.d.video(ProvaUguali.id), id != ProvaUguali.id { await guardaProva(q) }
            var m = momento()
            if v.vuoleIlMac && !v.finito || v.prova, !m.vivo { throw AspettaMac(motivo: motivo) }
            if v.prova, v.atti.contains(where: { $0.noMac >= 2 }) { return note }
            if uguali == nil, m.vivo, !v.soloTelefono, id != ProvaUguali.id { try? mettiProva() }
            // col Mac al lavoro il telefono caldo o scarico si riposa; se il Mac non prende niente, dopo un po' lavora lo stesso
            if lavori.d.coda.contains(where: { $0.tiene(.mac) }) { macFermoDa = nil } else { macFermoDa = macFermoDa ?? Date() }
            let stanco = MacStudio.shared.affaticato && m.vivo && !v.soloTelefono && Date().timeIntervalSince(macFermoDa ?? Date()) < 20
            m.telefonoLibero = !dietro && !stanco
            guard let s = lavori.giro(m) else {
                fermoDa = fermoDa ?? Date()
                if Date().timeIntervalSince(fermoDa!) > 5 { chiudiPagina() }
                onFrame(Double(v.fatti) / Double(max(1, v.quadri)), nil)
                // senza scheda grafica si aspetta lei (o il Mac); se no e' solo il turno di qualcun altro
                if dietro { try await PrimoPiano.passo(.pagina, pausa: 1) } else { try await Task.sleep(nanoseconds: 1_000_000_000) }
                continue
            }
            fermoDa = nil
            let uscite = PrimoPiano.uscite, fuori = PrimoPiano.fuori
            // col Mac al lavoro un atto interrotto lo finisce lui; da solo il telefono si ferma a quel fotogramma e riprende da li'
            let cedi: @MainActor @Sendable () -> Bool = { [weak self] in
                guard let self, let v = self.lavori.d.video(s.id) else { return false }
                return !v.soloTelefono && self.momento().vivo
            }
            // una volta sola per atto: se il Mac non lo prende, la volta dopo il telefono aspetta li' e lo finisce
            let atto = "\(s.id) \(s.n)", prima = !ceduti.contains(atto)
            let cediCaldo: @MainActor @Sendable () -> Bool = { prima && cedi() }
            do { note += try await LavoroGPU.$cedi.withValue(cedi) { try await LavoroGPU.$cediCaldo.withValue(cediCaldo) { try await disegna(s, per: id, onFrame: onFrame) } }; persi = 0 } catch {
                lavori.lasciato(s)
                chiudiPagina()
                if error is LavoroGPU.CaldoColMac { ceduti.insert(atto); macFermoDa = nil; AppStore.diary("Insieme: telefono caldo, l'atto \(s.n + 1) lo lascio al Mac"); continue }
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                // interrotto senza che l'app sia mai uscita: qualche volta passa, sempre no
                if PrimoPiano.fuori == fuori { persi += 1 } else { persi = 0 }
                if PrimoPiano.uscite == uscite, !PrimoPiano.colpa(error) || persi > PermessoGPU.massimoSmentite {
                    guard s.id != id else { throw error }
                    // il difetto e' di un altro video della coda: si mette da parte lui, questo va avanti
                    AppStore.diary("Insieme: \(lavori.d.video(s.id)?.titolo ?? "un video") non riesce (\(error.localizedDescription)), lo metto da parte")
                    if s.id == ProvaUguali.id { rimandaProva() } else { lavori.ferma(s.id) }
                    continue
                }
                guard persi <= PermessoGPU.massimoSmentite else { throw PrimoPiano.Negata() }
                AppStore.diary("Insieme: iOS ha tolto la scheda grafica, rifaccio solo questo atto")
                try await Task.sleep(nanoseconds: 700_000_000)
            }
        }
    }

    /// Apre (o riusa) la pagina di uno Short del giro nuovo. Il turno del 3D e' gia' nostro.
    private func apriGiro(_ v: VideoInCoda, coperta: Bool = false) async throws -> (PaginaWebKit, LavoroAtti) {
        guard let l = lavori.lavoro(v) else { throw SceneRenderer.RenderError.notReady("lavoro non leggibile") }
        if paginaDi == v.lavoro, let g = paginaGiro { if !coperta { g.mostra() }; return (g, l) }
        chiudiPagina()
        let c = lavori.cartella(v), g = PaginaWebKit(scritta: "Disegno il video: non chiudere l'app", conTurno: false, coperta: coperta) { [weak self] in self?.store?.previewFrame = $0 }
        paginaGiro = g; paginaDi = v.lavoro
        let e = try await g.carica(Data(contentsOf: c.appendingPathComponent("scena.json")), Data(contentsOf: c.appendingPathComponent("tempi.json")))
        guard e.ok else { throw SceneRenderer.RenderError.notReady(e.errori?.first { $0.blocca }?.messaggio ?? "la pagina non accetta la scena") }
        return (g, l)
    }
    private func prova(_ a: AttoVideo, di v: VideoInCoda) async throws {
        confronto = "controlla l'atto \(a.n + 1) del Mac di «\(v.titolo)»"
        defer { confronto = nil }
        mostra()
        let q = Atti.diProva(a), uscite = PrimoPiano.uscite, fuori = PrimoPiano.fuori
        do {
            let (g, l) = try await apriGiro(v, coperta: true)      // le schermate dell'app non si muovono
            g.dici("Controllo che il Mac disegni uguale: non chiudere l'app")
            let mio = try await g.fotogramma(a.da + q, atto: l.atti.first { $0.n == a.n }?.id ?? "")
            lavori.confrontato(SceltaAtto(id: v.id, n: a.n), await UnisciAtti.confronta(lavori.file(v, a.n), q, con: mio, solo: v.padrone == .mac))
            confrontiPersi.riuscito()
        } catch {
            chiudiPagina()
            guard !(error is CancellationError), !Task.isCancelled, PrimoPiano.uscite != uscite else { throw error }
            // l'app non era davanti: si riguarda quando la scheda grafica torna. Se non torna mai e' un errore, non un giro infinito
            do { try confrontiPersi.una(fuori: fuori) } catch { confrontiPersi.riuscito(); throw error }
        }
    }

    private func disegna(_ s: SceltaAtto, per id: String, onFrame: @escaping (Double, UIImage?) -> Void) async throws -> [String] {
        guard let v = lavori.d.video(s.id), let a = v.atti.first(where: { $0.n == s.n }) else { return [] }
        var note: [String] = []
        if v.giro == true {
            let (g, l) = try await apriGiro(v)
            mostra()
            g.dici(coda.first { $0.id == v.id }.map { "\($0.frase): non chiudere l'app" } ?? "Disegno il video: non chiudere l'app")
            guard let nome = l.atti.first(where: { $0.n == a.n })?.id else { throw SceneRenderer.RenderError.notReady("atto senza nome") }
            let t0 = Date(), dove = lavori.provvisorio(v, a.n)
            try? FileManager.default.removeItem(at: dove)
            try await g.scrivi(LineaScena.Atto(id: nome, da: a.da, a: a.a), in: dove) { [weak self] f in
                await MainActor.run {
                    guard let self, s.id == id, let ora = self.lavori.d.video(id) else { return }
                    onFrame((Double(ora.fatti) + f * Double(a.quadri)) / Double(max(1, ora.quadri)), nil)
                }
            }
            try lavori.disegnato(s, secondi: Date().timeIntervalSince(t0))
            return note
        }
        if paginaDi != v.lavoro {
            chiudiPagina()
            guard let l = lavori.lavoro(v) else { throw SceneRenderer.RenderError.notReady("lavoro non leggibile") }
            let p = PaginaAtti(l)
            pagina = p; paginaDi = v.lavoro
            let (c, n) = try await p.apri(v.corretto ? lavori.correzioni(v) ?? Data("{}".utf8) : nil)
            lavori.corretto(v.id, c)
            note = n
        }
        guard let pagina else { return note }
        mostra()
        pagina.scrivi(coda.first { $0.id == v.id }.map { "\($0.frase): non chiudere l'app" } ?? "Disegno il video: non chiudere l'app")
        let t0 = Date()
        note += try await pagina.atto(a, in: lavori.provvisorio(v, a.n)) { [weak self] f, img in
            guard let self, s.id == id, let ora = self.lavori.d.video(id) else { return }
            onFrame((Double(ora.fatti) + f * Double(a.quadri)) / Double(max(1, ora.quadri)), img)
        }
        try lavori.disegnato(s, secondi: Date().timeIntervalSince(t0))
        return note
    }
    private func chiudiPagina() { pagina?.chiudi(); pagina = nil; paginaGiro?.chiudi(); paginaGiro = nil; paginaDi = nil }

    private func unisci(_ id: String, in dest: URL, onFrame: @escaping (Double, UIImage?) -> Void) async throws -> [String] {
        chiudiPagina()
        for _ in 0..<4 {
            guard let v = lavori.d.video(id) else { throw CancellationError() }
            do {
                try await UnisciAtti.unisci(v.atti.map { (lavori.file(v, $0.n), $0.quadri) }, in: dest)
                let mac = v.atti.filter { $0.di == .mac }.count
                if !v.prova, let u = UUID(uuidString: v.id) { RitmoVivo.montato(u, telefono: v.atti.count - mac, mac: mac) }
                return v.prova || mac == 0 ? [] : ["\(v.atti.count - mac) atti disegnati dal telefono, \(mac) dal Mac"]
            } catch let e as UnisciAtti.Rovinato {
                AppStore.diary("Insieme: atto \(e.n + 1) rovinato, si rifa' solo quello")
                lavori.rifiuta(SceltaAtto(id: id, n: v.atti[e.n].n))
                _ = try await lavora(finche: id, onFrame: onFrame)
            }
        }
        throw SceneRenderer.RenderError.writer("gli atti non si uniscono")
    }

    /// La miniatura: il titolo della prima scena gia' entrato del tutto, come nel rendering di sempre.
    private func miniatura(_ u: URL, _ spec: SceneSpec, _ dest: URL) async {
        let g = AVAssetImageGenerator(asset: AVURLAsset(url: u))
        g.requestedTimeToleranceBefore = .zero; g.requestedTimeToleranceAfter = .zero
        let t = max(0, min(2.2, (spec.shots.first?.duration ?? 3) - 1))
        guard let c = try? await g.image(at: CMTime(seconds: t, preferredTimescale: 600)).image, let j = UIImage(cgImage: c).jpegData(compressionQuality: 0.9) else { return }
        try? j.write(to: dest)
    }

    // MARK: la prova dei 10 fotogrammi

    private var firma: String? {
        guard let a = macAtti, a.pronto, let r = SceneSchemeHandler.root, let s = scena ?? (try? lavori.pubblicaScena(r)) else { return nil }
        scena = s
        return "\(s)|\(UIDevice.current.systemVersion)|\(MacStudio.shared.mac?.mac ?? "")|\(a.versione)"
    }
    /// L'esito vale solo per questa app, questo iOS e questo Mac: se cambia una versione si rifa'.
    private func leggiProva() {
        guard let f = firma else {
            // app riaperta senza cavo: vale l'ultimo esito, se app e iOS sono gli stessi. Serve a finire i video gia' divisi.
            guard uguali == nil, let di = UserDefaults.standard.string(forKey: "insieme.provaDi"), let d = UserDefaults.standard.data(forKey: "insieme.prova"),
                  let r = SceneSchemeHandler.root, let s = scena ?? (try? lavori.pubblicaScena(r)) else { return }
            scena = s
            if di.hasPrefix("\(s)|\(UIDevice.current.systemVersion)|"), let e = try? JSONDecoder().decode(ProvaUguali.Esito.self, from: d) { uguali = e }
            return
        }
        guard UserDefaults.standard.string(forKey: "insieme.provaDi") == f, let d = UserDefaults.standard.data(forKey: "insieme.prova"), let e = try? JSONDecoder().decode(ProvaUguali.Esito.self, from: d) else {
            if uguali != nil { uguali = nil }
            return
        }
        if uguali != e { uguali = e }
    }
    private func segnaProva(_ e: ProvaUguali.Esito) {
        guard let f = firma else { return }
        UserDefaults.standard.set(f, forKey: "insieme.provaDi")
        UserDefaults.standard.set(try? JSONEncoder().encode(e), forKey: "insieme.prova")
        uguali = e
        AppStore.diary("Prova delle immagini: " + (e.ok ? String(format: "uguali (%.2f su 255)", e.media) : "\(e.perche ?? "diverse"): ogni video lo disegna una macchina sola"))
    }
    func rifaiProva() { UserDefaults.standard.removeObject(forKey: "insieme.provaDi"); UserDefaults.standard.removeObject(forKey: "insieme.provaDopo"); togli(ProvaUguali.id); uguali = nil }

    private func mettiProva() throws {
        guard lavori.d.video(ProvaUguali.id) == nil, let s = scena, UserDefaults.standard.object(forKey: "insieme.provaDopo") as? Date ?? .distantPast < Date() else { return }
        let p = ProvaUguali.progetto()
        var spec = SceneSpec(project: p)
        spec.samples = Self.campioni
        var v = VideoInCoda(id: ProvaUguali.id, impronta: s, titolo: p.youtubeTitle, atti: ProvaUguali.atti())
        v.prova = true
        let quadri = Atti.quadri(p.shots.map(\.duration)).reduce(0, +), rms = [Double](repeating: 0.5, count: quadri * 2)
        try lavori.aggiungi(v) { q in
            LavoroAtti(id: q.lavoro, titolo: q.titolo, formato: p.format.rawValue, scena: s, campioni: Self.campioni, quadri: quadri, spec: spec, rms: rms, basso: rms,
                       atti: q.atti.map { .init(n: $0.n, da: $0.da, a: $0.a, passo: $0.passo) })
        }
        lavori.corretto(v.id, Data("{}".utf8))       // nessuna correzione: si confronta il disegno nudo
    }
    /// Se la prova e' finita (o non puo' finire) si scrive l'esito.
    private func guardaProva(_ v: VideoInCoda) async {
        if v.finito {
            let u = lavori.cartella(v).appendingPathComponent("prova.mp4")
            var e = ProvaUguali.giudica([])
            do { try await UnisciAtti.unisci(v.atti.map { (lavori.file(v, $0.n), $0.quadri) }, in: u); e = await UnisciAtti.confronta(u) } catch { e.perche = error.localizedDescription }
            segnaProva(e)
            togli(v.id)
        } else if v.atti.contains(where: { $0.noMac >= 2 }) {
            AppStore.diary("Prova delle immagini: il Mac non ci riesce, riprovo tra un giorno")
            rimandaProva()
        }
    }
    private func rimandaProva() {
        UserDefaults.standard.set(Date().addingTimeInterval(86_400), forKey: "insieme.provaDopo")
        togli(ProvaUguali.id)
    }
    /// Al primo collegamento, con l'app libera.
    private func provaDaSola(_ store: AppStore) async {
        guard firma != nil, (try? mettiProva()) != nil, lavori.d.video(ProvaUguali.id) != nil else { return }
        let cartello = Cartello(store)
        guard cartello.scrivi("Controllo che telefono e Mac disegnino uguale") else { return }
        defer { cartello.togli(); disegno = nil; chiudiPagina() }
        await MLXEngine.shared.cediAl3D()
        disegno = ProvaUguali.id
        do { _ = try await lavora(finche: ProvaUguali.id) { _, _ in } } catch { UserDefaults.standard.set(Date().addingTimeInterval(300), forKey: "insieme.provaDopo") }
        chiudiPagina()
        await MLXEngine.shared.fine3D()
        if let v = lavori.d.video(ProvaUguali.id) { await guardaProva(v) }
    }

    // MARK: autopilota e coda a mano

    /// Prepara testo e voce, mette il video in coda e torna subito: il Mac comincia, il telefono passa al prossimo. false = lo fa `render`.
    func affida(_ progetto: VideoProject, altri: Int, store: AppStore) async -> Bool {
        guard macPuo, momento().vivo, altri > 0 || MacStudio.shared.coda, affidati.count < CodaMac.massimo, progetto.giro == true ? macAtti?.giro == true : progetto.puoFarloIlMac else { return false }
        return await prepara(progetto, store: store)
    }
    private func prepara(_ progetto: VideoProject, store: AppStore) async -> Bool {
        if progetto.giro == true {
            guard let (p, q) = await store.preparaGiro(progetto) else { return false }
            do { _ = try metti(p, q) } catch {          // spazio finito, di solito: il video torna com'era, non resta "in lavorazione"
                store.modifica(p.id) { $0.status = .draft }
                store.log("Mac", "non riesco a preparare \(p.youtubeTitle) (\(error.localizedDescription))")
                return false
            }
            affidati.append(p.id)
            store.log("Mac", "testo, voce e figure pronti, comincia il Mac: \(p.youtubeTitle)")
            return true
        }
        guard let canale = store.channel(progetto.channelId), var p = store.prepared(progetto, channel: canale) else { return false }
        if VoiceEngine.isNatural(canale.voiceIdentifier), !VoiceModelStore.isReady { return false }      // lo scaricamento lo racconta `render`
        let cartello = Cartello(store)
        cartello.scrivi("Voce e musica: \(p.youtubeTitle)")
        await MLXEngine.shared.cediAl3D()
        defer { cartello.togli(); Task { await MLXEngine.shared.fine3D() } }
        p.status = .rendering
        p.lastError = nil
        store.update(p)
        let caf = store.videosDir.appendingPathComponent(p.id.uuidString).appendingPathExtension("caf")
        defer { try? FileManager.default.removeItem(at: caf) }
        do {
            let ask = store.narrationRequest(p, channel: canale)
            let n = try await voce(p.id, ask, to: caf) { try await VoiceEngine().buildNarration(ask, to: caf) }
            var q = p
            Self.applica(n, a: &q)
            _ = try metti(q, spec: Self.spec(q, n), n)
            affidati.append(p.id)
            store.log("Mac", "testo e voce pronti, comincia il Mac: \(p.youtubeTitle)")
            return true
        } catch {
            p.status = .draft
            store.update(p)
            store.log("Mac", "non riesco a preparare \(p.youtubeTitle) (\(error.localizedDescription))")
            return false
        }
    }
    /// Fine del giro: il telefono aiuta il Mac a finire quelli affidati, e li unisce.
    func raccogli(_ store: AppStore) async {
        while let id = affidati.first {
            if Task.isCancelled { for x in affidati { lavori.ferma(x.uuidString); store.modifica(x) { if $0.status == .rendering { $0.status = .draft } } }; affidati = []; return }
            affidati.removeFirst()
            if let p = store.projects.first(where: { $0.id == id }), p.status == .rendering || p.status == .draft { await store.render(p) }
        }
    }
    /// "Manda al Mac i video gia' scritti". Restituisce quanti ne prende.
    func mettiInCoda(_ progetti: [VideoProject], store: AppStore) -> Int {
        let posto = max(0, CodaMac.massimo - lavori.d.coda.count), conosce = macAtti?.giro == true
        // uno Short spiegato, se il programma del Mac e' vecchio, lo farebbe comunque il telefono: non si promette
        let presi = Array(progetti.filter { CodaMac.adatto($0) && (conosce || $0.giro != true) }.prefix(posto))
        guard macPuo, !presi.isEmpty else { return 0 }
        Task {
            for var p in presi {
                if p.giro == true { _ = try? await RitmoVivo.fresco("preparo i video per il Mac") }     // figure e voce scaldano: telefono caldo o scarico, si aspetta
                while store.working { try? await Task.sleep(nanoseconds: 1_000_000_000) }
                p.soloAMano = true       // promesso nella schermata: non va mai online da solo
                if await prepara(p, store: store) { affidati.removeAll { $0 == p.id } }     // li finisce `batti`, quando l'app e' libera
            }
        }
        return presi.count
    }

    func togli(_ id: String) {
        lavori.togli(id)
        if let u = UUID(uuidString: id) { affidati.removeAll { $0 == u }; try? FileManager.default.removeItem(at: cartellaVoce(u)) }
    }
    /// Tolto dalla coda a mano: il progetto resta nella scheda Video.
    func togliAMano(_ id: String, _ store: AppStore) {
        guard id != disegno else { _ = store.fermaRendering(); return }
        togli(id)
        if let u = UUID(uuidString: id) { store.modifica(u) { if $0.status == .rendering { $0.status = .draft }; $0.lastError = nil } }
        mostra()
    }
    func riprendi(_ id: String, _ store: AppStore) {
        guard store.libero, let p = store.projects.first(where: { $0.id.uuidString == id }) else { return }
        Task { await store.render(p) }
    }

    nonisolated private static func sha(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }
}
