import CryptoKit
import Foundation
import SwiftUI
import UIKit

/// Quello che il Mac scrive in canaliai-pc-stato.json. Letto senza pretese: un campo mancante o di un altro tipo non
/// deve nascondere il resto (app e programma del Mac si aggiornano in momenti diversi).
struct USBState: Equatable {
    var id: String?
    var fase: String
    var dettaglio: String?
    var progresso: Double?
    var passo: Int?
    var passi: Int?
    var mancanoMin: Double?
    var nuovi: Int?
    var modello: String?
    var esame: String?
    var loss: Double?
    var esempi: Int?
    /// Il programma del Mac e' quello di prima (fino alla 3.0), che partiva da un addestramento non tuo.
    var vecchio = false

    init?(_ data: Data) {
        guard let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], let f = j["fase"] as? String else { return nil }
        func n(_ k: String) -> Double? { (j[k] as? NSNumber)?.doubleValue }
        fase = f
        id = j["id"] as? String
        dettaglio = j["dettaglio"] as? String
        progresso = n("progresso").map { min(1, max(0, $0)) }
        passo = n("passo").map { Int($0) }
        passi = n("passi").map { Int($0) }
        mancanoMin = n("mancano_min")
        nuovi = n("nuovi").map { Int($0) }
        modello = j["modello"] as? String
        esame = j["esame"] as? String ?? n("esame").map { String(Int($0)) }
        loss = n("loss")
        esempi = n("esempi").map { Int($0) }
        vecchio = (j["mac"] as? String).flatMap { Double($0) }.map { $0 < 3.1 } ?? false
    }

    /// Il Mac ci sta lavorando adesso.
    var alLavoro: Bool { ["leggo", "preparo", "addestro", "converto", "prova", "esame", "invio"].contains(fase) }
    var finito: Bool { ["fatto", "niente", "errore"].contains(fase) }

    var nomeFase: String {
        switch fase {
        case "attesa": "in attesa"
        case "leggo": "legge i dati dell'iPhone"
        case "collegato": "collegato"
        case "preparo": "si prepara"
        case "addestro": "addestra il modello"
        case "converto": "prepara il modello per l'iPhone"
        case "prova": "prova il modello"
        case "esame": "fa l'esame al modello"
        case "invio": "copia il modello nell'iPhone"
        case "pronto": "modello pronto: collega il cavo"
        case "fatto": "fatto"
        case "niente": "per ora non addestra"
        case "pausa": "in pausa"
        case "errore": "errore"
        default: fase
        }
    }
}

/// Il collegamento col Mac: SOLO cavo USB, solo file in Documents. Ogni file si scrive a parte e poi si rinomina.
///   app -> Mac   canaliai-richiesta.json       {"id", "azione": "addestra", "completo", "data"}
///                canaliai-training.jsonl       esempi {"approvato": true, "messages"}, solo col tuo 👍, e canaliai-training.json {"v", "righe", "byte", "sha256", "creato"}
///                canaliai-app-stato.json       modello e adattatore in uso, errori (vedi scriviStato)
///   Mac -> app   canaliai-pc-stato.json        avanzamento, riscritto almeno ogni 20 secondi finche' il cavo c'e'
///                canaliai-regole.json          vedi RulesStore
///                Adattatori/<nome>/            vedi AdapterStore
@MainActor
final class USBLink: ObservableObject {
    static let shared = USBLink()
    @Published private(set) var state: USBState?
    /// Quando il Mac ha scritto l'ultima volta (orologio dell'iPhone: non dipende dall'ora del Mac).
    @Published private(set) var visto: Date?
    @Published private(set) var pendingId: String? = UserDefaults.standard.string(forKey: "usbRequest")
    /// Cambia quando arriva, si toglie o si rimette un adattatore: aggiorna le schermate.
    @Published private(set) var adattatori: [Adapter] = AdapterStore.tutti()
    @Published private(set) var adesso = Date()

    private var timer: Timer?
    private var tic = 0
    private var ultimoStato: Data?
    private var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    /// Si chiama quando compare la prima schermata; le volte dopo non fa niente.
    func start() {
        guard timer == nil else { return }
        AdapterStore.controlloAvvio()
        if !AddestramentoMac.acceso, pendingId != nil { annulla() }      // chiesto con una versione di prima: il Mac direbbe di no
        try? FileManager.default.createDirectory(at: AdapterStore.dir, withIntermediateDirectories: true)
        let n = NotificationCenter.default
        n.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            AdapterStore.appDavanti(true)
            Task { @MainActor in USBLink.shared.attiva() }
        }
        n.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            AdapterStore.appDavanti(false)   // subito: se l'utente adesso chiude l'app non e' colpa dell'adattatore
            Task { @MainActor in USBLink.shared.preparaTutto() }
        }
        n.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { _ in
            AdapterStore.fineProva()         // se iOS chiude l'app adesso e' per la memoria
        }
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in Task { @MainActor in USBLink.shared.giro() } }
        attiva()
    }

    private func attiva() {
        BaseModel.shared.riprendi()
        reload()
        preparaTutto()
    }

    private func giro() {
        tic += 1
        reload()
        if tic % 20 == 0 && collegato { preparaTutto() }   // ogni minuto, solo col cavo attaccato
        if tic % 100 == 0 { BaseModel.shared.riprovaSeAspetta() }
    }

    // MARK: cosa dice il Mac

    /// Cavo attaccato e programma del Mac acceso: il suo file viene riscritto almeno ogni 20 secondi.
    var collegato: Bool { visto.map { adesso.timeIntervalSince($0) < 60 } ?? false }
    /// Richiesta fatta ma il Mac non l'ha ancora presa.
    var waiting: Bool { pendingId != nil && state?.id != pendingId }
    /// Da mostrare in cima alla chat: il Mac lavora e si e' fatto sentire nelle ultime 3 ore.
    var active: Bool { state?.alLavoro == true && (visto.map { adesso.timeIntervalSince($0) < 3 * 3600 } ?? false) }

    var vistoTesto: String {
        guard let v = visto else { return "mai" }
        let s = adesso.timeIntervalSince(v)
        if s < 60 { return "adesso" }
        if s < 3600 { return "\(Int(s / 60)) min fa" }
        if s < 86_400 { return "\(Int(s / 3600)) ore fa" }
        return "\(Int(s / 86_400)) giorni fa"
    }

    func reload() {
        adesso = Date()
        let f = docs.appendingPathComponent("canaliai-pc-stato.json")
        if let d = try? Data(contentsOf: f), let s = USBState(d) {
            if s != state { state = s }
            let m = (try? FileManager.default.attributesOfItem(atPath: f.path))?[.modificationDate] as? Date
            if m != visto { visto = m }
            if s.finito, let p = pendingId, s.id == p { dimentica() }
        }
        guardaAdattatori()
    }

    nonisolated static let chiaveAnnuncio = "adattatoreAnnunciato"

    /// Un adattatore nuovo si vede qui appena il Mac lo rinomina. Il controllo e' subito, l'uso dalla prossima risposta.
    func guardaAdattatori() {
        let ora = AdapterStore.tutti()
        if ora != adattatori { adattatori = ora }
        avvisaVecchio()
        // l'annuncio si fa una volta sola, anche se e' arrivato con l'app chiusa
        guard let nuovo = ora.first, UserDefaults.standard.string(forKey: Self.chiaveAnnuncio) != nuovo.chiave else { return }
        UserDefaults.standard.set(nuovo.chiave, forKey: Self.chiaveAnnuncio)
        AppStore.diary("USB: arrivato l'adattatore \(nuovo.nome)")
        Task {
            let problema = await Task.detached(priority: .utility) { () -> String? in
                guard nuovo.livello != nil else { return "e' fatto per un altro modello" }
                guard let base = Livelli.pesi(per: nuovo) else { return nil }
                do { try AdapterStore.verifica(nuovo, base: base); return nil } catch { return error.localizedDescription }
            }.value
            if let problema {
                AdapterStore.escludi(nuovo, motivo: problema)
                ChatStore.shared.post(AdapterStore.errore ?? "Il modello arrivato dal Mac non funziona: \(problema).")
            } else {
                let n = nuovo.esempi.map { " (\($0) esempi imparati)" } ?? ""
                let l = nuovo.livello ?? .q2b
                ChatStore.shared.post(nuovo.nostro != Livelli.nostro(l)
                    ? "E' arrivato il modello nuovo dal Mac\(n), fatto per il modello base. Adesso scrive \(Livelli.nome(l)), che e' gia' addestrato: per usare quello del Mac cambia in Impostazioni > Intelligenza artificiale."
                    : Livelli.presente(l) && l != Livelli.attuale && BaseModel.importatoAMano == nil && (AppStore.sharedForUSB?.engineKind ?? .mlx) == .mlx
                    ? "E' arrivato il modello nuovo dal Mac\(n), fatto per il \(l.rawValue): lo uso quando lavora il \(l.rawValue) (Impostazioni > Chip e prestazioni)."
                    : "E' arrivato il modello nuovo dal Mac\(n)" + quandoLoUso)
            }
            cambiato()
        }
    }

    /// Il Mac ha ancora il programma di prima e rimanda l'addestramento vecchio: non si usa, e si dice una volta.
    private func avvisaVecchio() {
        let k = "adattatoreVecchioDetto"
        guard collegato, state?.vecchio == true, !UserDefaults.standard.bool(forKey: k), AdapterStore.ceNeUnoVecchio else { return }
        UserDefaults.standard.set(true, forKey: k)
        ChatStore.shared.post("Il Mac ha ancora il programma di prima, con l'addestramento fatto su esempi non tuoi: non lo uso. Installa sul Mac il programma nuovo.")
    }

    /// Si promette di usarlo solo se e' vero con le impostazioni di adesso.
    private var quandoLoUso: String {
        if let k = AppStore.sharedForUSB?.engineKind, k != .mlx {
            return ", ma adesso il motore scelto e' \"\(k.label)\". Per usarlo scegli \"\(EngineKind.mlx.label)\" in Impostazioni > Avanzate > Motore."
        }
        if let importato = BaseModel.importatoAMano {
            return ", ma adesso usi il modello importato \(importato), che non riceve gli aggiornamenti. Per usarlo scegli \"Automatico\" in Impostazioni > Intelligenza artificiale > Modelli importati."
        }
        return BaseModel.pronto
            ? ": lo uso dalla prossima risposta. Se non ti piace, in Impostazioni > Intelligenza artificiale puoi tornare a quello di prima."
            : ". Lo uso appena finisce il download del modello base (Impostazioni > Intelligenza artificiale)."
    }

    /// Dopo aver tolto o rimesso un adattatore a mano.
    func cambiato() {
        adattatori = AdapterStore.tutti()
        objectWillChange.send()
        scriviStato()
    }

    // MARK: cosa dice l'app

    func request(full: Bool) {
        let id = UUID().uuidString
        let r: [String: Any] = ["id": id, "azione": "addestra", "completo": full, "data": ISO8601DateFormatter().string(from: Date())]
        preparaTutto()   // prima i dati, poi la richiesta: quando il Mac la legge gli esempi sono gia' pronti
        do {
            try JSONSerialization.data(withJSONObject: r, options: [.sortedKeys])
                .write(to: docs.appendingPathComponent("canaliai-richiesta.json"), options: .atomic)
        } catch {
            AppStore.sharedForUSB?.errorMessage = "Non riesco a preparare la richiesta: \(error.localizedDescription)"
            return
        }
        pendingId = id
        UserDefaults.standard.set(id, forKey: "usbRequest")
        AppStore.diary("USB: chiesto l'addestramento\(full ? " da zero" : "")")
    }

    /// Solo finche' il Mac non l'ha presa.
    func annulla() {
        try? FileManager.default.removeItem(at: docs.appendingPathComponent("canaliai-richiesta.json"))
        dimentica()
    }

    private func dimentica() {
        pendingId = nil
        UserDefaults.standard.removeObject(forKey: "usbRequest")
    }

    private func preparaTutto() {
        do { _ = try AppStore.sharedForUSB?.exportTrainingData(quiet: true) } catch {
            AppStore.diary("USB: esempi non scritti: \(error.localizedDescription)")
        }
        scriviStato()
    }

    /// canaliai-app-stato.json: cosa sta usando l'app davvero (il Mac lo mostra nella sua finestra).
    func scriviStato() {
        let inUso = AdapterStore.daUsare()
        var s: [String: Any] = ["v": 1, "adattatori": AdapterStore.tutti().map(\.nome),
                                "base": BaseModel.pronto ? "pronta" : (BaseModel.shared.attivo ? "in corso" : "manca"),
                                "base_progresso": (BaseModel.shared.progresso * 100).rounded() / 100]
        s["app"] = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        switch MLXEngine.scelta() {
        case .base?:
            s["modello"] = "base"
            s["modello_base"] = Livelli.daAddestrare   // il Mac addestra solo se e' lo stesso modello che sa addestrare lui
            s["adattatore"] = inUso?.nome
            s["versione"] = inUso?.versione
        case .importato(let n)?:
            s["modello"] = n
        case nil:
            s["modello"] = "nessuno"
        }
        s["modello_incluso"] = ModelloIncluso.attivo?.nome
        s["adattatore_errore"] = AdapterStore.errore
        // si riscrive solo se e' cambiato qualcosa, cosi' il Mac non lo rilegge per niente
        guard let firma = try? JSONSerialization.data(withJSONObject: s, options: [.sortedKeys]), firma != ultimoStato else { return }
        s["liberoByte"] = BaseModel.spazioLibero()
        s["ts"] = Date().timeIntervalSince1970
        guard let d = try? JSONSerialization.data(withJSONObject: s, options: [.sortedKeys, .withoutEscapingSlashes]) else { return }
        if (try? d.write(to: docs.appendingPathComponent("canaliai-app-stato.json"), options: .atomic)) != nil { ultimoStato = firma }
    }

    /// Esempi + impronta. Se il contenuto e' lo stesso non tocca i file. L'impronta si scrive per ultima: se il Mac
    /// legge a meta', i due non tornano e riprova.
    nonisolated static func scriviEsempi(_ righe: [String], in url: URL) throws {
        let corpo = Data(righe.map { $0 + "\n" }.joined().utf8)
        let manifesto = url.deletingPathExtension().appendingPathExtension("json")
        if FileManager.default.fileExists(atPath: manifesto.path), (try? Data(contentsOf: url)) == corpo { return }
        try corpo.write(to: url, options: .atomic)
        let sha = SHA256.hash(data: corpo).map { String(format: "%02x", $0) }.joined()
        let m: [String: Any] = ["v": 1, "righe": righe.count, "byte": corpo.count, "sha256": sha,
                                "creato": ISO8601DateFormatter().string(from: Date())]
        try JSONSerialization.data(withJSONObject: m, options: [.sortedKeys]).write(to: manifesto, options: .atomic)
    }
}
