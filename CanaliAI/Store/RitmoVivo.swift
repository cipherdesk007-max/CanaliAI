import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Il ritmo e il diario del telefono vero: qui si leggono calore, batteria e orologio, la logica sta in Ritmo.swift e DiarioCalore.swift.
/// Si usa da qualsiasi thread (motore, rendering, schermate).
enum RitmoVivo {
    /// Di quale video e' il lavoro che si sta facendo: tempi, disegni e attese vanno al suo, anche se intanto ne e' cominciato un altro. nil = l'ultimo aperto.
    @TaskLocal static var video: UUID?
    /// Un lavoro che non fa parte di nessun video aperto (rifare una figura dalla scheda).
    static let nessuno = UUID()

    private struct Stato {
        var ritmo = Ritmo()
        var diario = DiarioCalore()
        var batteria: Double?
        var inCarica = false
        var ultimaRisposta = 0.0
        /// chi aspetta adesso, di quale video e', e perche'
        var attese: [(chi: UUID, di: UUID, frase: String)] = []
        /// l'attesa prima dei lavori pesanti, e quello che ha deciso la persona: una per video
        var fresco: [UUID: AttesaFresco] = [:]
        /// fin dove le attese di quel video sono gia' contate: due pezzi che aspettano insieme aspettano una volta sola
        var contato: [UUID: Date] = [:]
        /// "Vai avanti adesso" con la batteria bassa: vale finche' non si ricarica
        var senzaCarica: Set<UUID> = []
        var mio: UUID { RitmoVivo.video ?? diario.aperto ?? RitmoVivo.nessuno }
        /// "Ferma" premuto mentre si aspettava
        var fermataAlle: Date?
        /// quando e' cominciato un video nuovo, per il consiglio sul caricatore
        var cominciato: (quando: Date, daSolo: Bool)?
    }
    private static let lucchetto = NSLock()
    private static var file: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("diario-calore.json") }
    nonisolated(unsafe) private static var stato: Stato = {
        var s = Stato()
        if let d = try? Data(contentsOf: file), let v = try? JSONDecoder().decode(DiarioCalore.self, from: d) { s.diario = v; s.diario.riapre() }
        return s
    }()
    private static func con<T>(_ f: (inout Stato) -> T) -> T { lucchetto.lock(); defer { lucchetto.unlock() }; return f(&stato) }
    private static func salva() {
        let d = con { $0.diario }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(d).write(to: file, options: .atomic)
    }

    /// Batteria: la legge solo il thread principale (PerformanceCenter la aggiorna).
    @MainActor static func leggiBatteria() {
        #if os(iOS)
        let d = UIDevice.current
        if !d.isBatteryMonitoringEnabled { d.isBatteryMonitoringEnabled = true }
        let l = d.batteryLevel >= 0 ? Double(d.batteryLevel) : nil, c = d.batteryState == .charging || d.batteryState == .full
        con { $0.batteria = l; $0.inCarica = c }
        #endif
    }

    private static func passo(_ s: inout Stato, lungo: Bool) -> Ritmo.Passo {
        s.ritmo.aggiorna(.init(ora: Date(), calore: Livelli.calore, modo: Livelli.modo, inCarica: s.inCarica,
                               risparmio: ProcessInfo.processInfo.isLowPowerModeEnabled, lungo: lungo))
    }
    /// Come andare adesso, per chi sta chiedendo (un video o la chat).
    static var passo: Ritmo.Passo { con { passo(&$0, lungo: PassoAI.lungo) } }
    /// Frase per le schermate; nil = si va liberi.
    static var frase: String? { let p = con { $0.ritmo.passo }; return p == .libero ? nil : p.nome }

    // MARK: AI

    /// Prima di una domanda di un lavoro lungo, e prima di prendere il turno: cosi' la chat passa davanti.
    static func riposa() async throws {
        guard PassoAI.lungo else { return }
        try await pronto()
        let s = con { x -> Double in let r = passo(&x, lungo: true).riposo(dopo: x.ultimaRisposta); x.ultimaRisposta = 0; return r }
        guard s >= 0.1 else { return }
        try await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
        con { $0.diario.riposato(s, in: video) }
    }
    static func risposta(_ m: MisuraRisposta, modello: String) {
        let lavoro = max(0, m.secondiLettura + m.secondiScrittura - (m.secondiRiposo ?? 0))
        con {
            $0.ritmo.lavorato(lavoro, Date())
            $0.ultimaRisposta = lavoro
            if PassoAI.lungo { $0.diario.risposta(m, modello: modello, semplice: PassoAI.semplice, in: video) }
        }
        segna()
        salva()
    }
    /// Lavoro del chip senza il dettaglio dei token (modelli importati, foto, prove). `modello`: ha risposto a una domanda, e nel diario va contata.
    static func lavorato(da inizio: Date, modello: String? = nil) {
        let s = max(0, Date().timeIntervalSince(inizio))
        con {
            $0.ritmo.lavorato(s, Date())
            $0.ultimaRisposta = s
            if PassoAI.lungo, let modello { $0.diario.risposta(secondi: s, modello: modello, in: video) }
        }
        if modello != nil { segna(); salva() }
    }
    // MARK: i disegni, per il rapporto
    static func disegnato(_ quanti: Int = 1) { con { $0.diario.disegnato(quanti, in: video) }; salva() }
    static func saltato(_ perche: String) { con { $0.diario.saltato(perche, in: video) }; salva() }
    static func disegno(secondi s: Double) { con { $0.diario.disegno(secondi: s, in: video) } }
    static func montato(_ id: UUID, telefono: Int, mac: Int) { con { $0.diario.montato(id, telefono: telefono, mac: mac) }; salva() }

    /// Quanto e' costato mettere i posti dietro alle figure.
    static func posti(da inizio: Date, disegnati: Int) { let s = Date().timeIntervalSince(inizio); con { $0.diario.posti(s, disegnati: disegnati, in: video) }; segna(); salva() }
    static func caricato() { con { $0.diario.caricato(in: video) } }

    /// Perche' un lavoro lungo e' fermo adesso, da mostrare; nil = nessuna attesa.
    static var attesa: String? { con { $0.attese.last?.frase } }
    /// Il telefono non ce la fa adesso? La batteria e' quella letta per ultima.
    static var impedimento: String? {
        if Livelli.calore == .critico { return "Telefono molto caldo: aspetto che si raffreddi e riprendo da sola" }
        return con { s in
            guard Riserva.bassa(s.batteria, inCarica: s.inCarica) else { s.senzaCarica = []; return nil }
            return s.senzaCarica.contains(s.mio) ? nil : Riserva.frase(s.batteria)
        }
    }
    /// Prima di ogni pezzo di lavoro lungo: a calore critico, o sotto il 20% senza carica, si aspetta; appena si puo' si riprende da soli.
    static func pronto() async throws {
        try await aspetta { _ in impedimento }
    }

    /// Prima di ogni pezzo pesante (un disegno, il 3D, il giro del video): come `pronto`, e se e' caldo si aspetta che scenda. `dove`: a che punto e', da mostrare.
    /// Non aspetta per sempre (AttesaFresco.massimo), si puo' fermare, e "Vai avanti adesso" la chiude.
    static func fresco(_ dove: String? = nil) async throws {
        try await aspetta { s in
            // prima di `con`: il lucchetto e' uno solo
            let no = impedimento, c = Livelli.calore, massima = Livelli.modo == .massima
            return con { x in
                let k = x.mio, f = x.fresco[k, default: .init()].guarda(c, s, massima: massima)
                let frase = AttesaFresco.frase(f, attesi: x.fresco[k]?.attesi ?? 0, dove: dove)
                // fuori dai video non c'e' chi chiude: tornato fresco, si ricomincia da capo
                if k == nessuno, c == .normale { x.fresco[k] = nil }
                return c != .critico && no != nil ? no : frase
            }
        }
    }
    /// Lo stesso, senza aspettare: c'e' da fermarsi prima del prossimo pezzo pesante?
    static var daFermare: Bool { impedimento != nil || scotta }
    static var scotta: Bool { let c = Livelli.calore, m = Livelli.modo == .massima; return con { ($0.fresco[$0.mio] ?? .init()).scotta(c, massima: m) } }
    /// Ancora caldo dopo un'attesa lunga: solo il protagonista e le figure piu' usate, il resto si salta e si dice.
    static var soloIlMeglio: Bool { let c = Livelli.calore; return con { ($0.fresco[$0.mio] ?? .init()).soloIlMeglio(c) } }

    /// `perche`: riceve i secondi appena aspettati; nil = si riparte. Lo schermo resta acceso: se si spegne da solo iOS ferma l'app, e nessuno riprende.
    private static func aspetta(_ perche: (Double) -> String?) async throws {
        await leggiBatteria()
        guard var ora = perche(0) else { return }
        let inizio = Date(), chi = UUID()
        AppStore.diary(ora)
        func scrivi(_ frase: String?) {
            con { x in
                let i = x.attese.firstIndex { $0.chi == chi }
                if let frase { if let i { x.attese[i].frase = frase } else { x.attese.append((chi, x.mio, frase)) } } else if let i { x.attese.remove(at: i) }
            }
        }
        scrivi(ora)
        await SchermoAcceso.tieni("attesa")
        defer { scrivi(nil); salva(); Task { @MainActor in SchermoAcceso.lascia("attesa") } }
        var aspetto = true, visto = inizio
        _ = try await Raffreddamento.aspetta(ogni: 2, critico: { aspetto }) { s in
            try await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000))
            if fermata(da: inizio) { throw CancellationError() }
            await leggiBatteria()
            segna()
            let veri = con { x -> Double in
                let k = x.mio, adesso = Date(), q = min(s, adesso.timeIntervalSince(max(visto, x.contato[k] ?? visto)))
                x.contato[k] = adesso; visto = adesso
                return max(0, q)
            }
            let p = perche(veri)
            con { $0.diario.riposato(veri, in: video); if !ora.hasPrefix("Batteria") { $0.diario.atteso(veri, in: video) } }
            aspetto = p != nil
            ora = p ?? ora
            scrivi(p)
        }
        AppStore.diary(soloIlMeglio ? "Telefono ancora caldo dopo una lunga attesa: vado piano e faccio solo le cose piu' importanti" : "Riprendo")
    }
    /// "Vai avanti adesso", per chi sta aspettando: mai a calore critico.
    static func vaiAvanti() {
        let c = Livelli.calore
        guard c != .critico else { return }
        con { x in
            for k in Set(x.attese.map(\.di) + [x.mio]) {
                x.fresco[k, default: .init()].vaiAvanti(c)
                if Riserva.bassa(x.batteria, inCarica: x.inCarica) { x.senzaCarica.insert(k) }
            }
        }
        AppStore.diary("Vai avanti adesso: riprendo anche se il telefono e' \(c.nome)")
    }
    static var puoAndareAvanti: Bool { attesa != nil && Livelli.calore != .critico }
    /// Un lavoro nuovo chiesto a mano ("Rifallo"): quello che si era deciso prima non vale piu'.
    static func ricomincia() { con { $0.fresco[$0.mio] = nil } }
    static func fermata(da t: Date) -> Bool { con { $0.fermataAlle }.map { $0 >= t } == true }
    /// "Ferma" mentre si aspetta: chi aspetta smette come se il lavoro fosse stato annullato.
    static func fermaAttesa() { con { $0.fermataAlle = Date() } }
    /// Un respiro fra due pezzi pesanti, in proporzione a quanto e' durato quello appena fatto. Torna i secondi riposati.
    @discardableResult static func fiato(dopo secondi: Double) async throws -> Double {
        let c = Livelli.calore, m = Livelli.modo
        let r = con { passo(&$0, lungo: true).pesante(c, m).fiato(dopo: secondi) }
        guard r >= 0.1 else { return 0 }
        try await Task.sleep(nanoseconds: UInt64(r * 1_000_000_000))
        segna()
        con { $0.diario.riposato(r, in: video) }
        return r
    }
    /// Il consiglio sul caricatore, solo nei primi secondi di un video nuovo.
    static func consiglio(colMac: Bool) -> String? {
        con { s in s.cominciato.flatMap { Date().timeIntervalSince($0.quando) < 45 ? Riserva.consiglio(s.batteria, inCarica: s.inCarica, colMac: colMac, daSolo: $0.daSolo) : nil } }
    }

    // MARK: rendering

    /// Dopo ogni fotogramma: quanto riposare (secondi), dato quanto e' durato.
    static func fotogramma(_ secondi: Double) -> Double {
        con {
            $0.ritmo.lavorato(secondi, Date())
            let r = passo(&$0, lungo: true).pesante(Livelli.calore, Livelli.modo).respiro(fotogramma: secondi)
            $0.diario.rendering(secondi, in: video)
            $0.diario.riposato(r, in: video)
            return r
        }
    }

    // MARK: diario

    /// Senza video (il telefono avvisa che il calore e' cambiato) si segna su tutti quelli aperti.
    static func segna() { let c = Livelli.calore; con { $0.diario.segna(calore: c, batteria: $0.batteria, inCarica: $0.inCarica, ora: Date(), in: video, fermi: Set($0.attese.map(\.di))) } }
    /// `daSolo`: nessuno sta guardando (pilota automatico).
    @MainActor static func apri(_ id: UUID, lungo: Bool = false, daSolo: Bool = false) {
        leggiBatteria()
        con { s in
            // quello che si era deciso l'altra volta non vale piu'
            s.fresco[id] = nil; s.senzaCarica.remove(id); s.contato[id] = nil
            if !s.diario.video.contains(where: { $0.id == id }) { s.cominciato = (Date(), daSolo) }
        }
        let c = Livelli.calore
        con { $0.diario.apri(id, lungo: lungo, calore: c, batteria: $0.batteria, inCarica: $0.inCarica, ora: Date()) }
        salva()
    }
    @MainActor static func chiudi(riuscito: Bool, nuovo: UUID? = nil, scritto: Bool = false, girato: Bool = false, perche: String? = nil) {
        leggiBatteria()
        segna()
        con {
            let k = $0.mio
            $0.fresco[k] = nil; $0.contato[k] = nil; $0.senzaCarica.remove(k)
            $0.diario.chiudi(ora: Date(), riuscito: riuscito, nuovo: nuovo, scritto: scritto, girato: girato, perche: perche, in: video)
        }
        salva()
    }
    static var diario: DiarioCalore { con { $0.diario } }
}
