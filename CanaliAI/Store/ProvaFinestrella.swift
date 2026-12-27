import SwiftUI
import UIKit

/// "Prova la finestrella": esci per mezzo minuto e l'app misura che cosa continua davvero su questo telefono.
/// Per modello e 3D un comando piccolo, per voce e internet un lavoro vero. Niente esce dal telefono: il risultato lo mandi tu.
@MainActor
final class ProvaFinestrella: ObservableObject {
    static let shared = ProvaFinestrella()
    private static let chiave = "provaFinestrella"
    static let dura = 30.0

    @Published private(set) var esito: EsitoFinestrella? = UserDefaults.standard.data(forKey: chiave).flatMap { try? JSONDecoder().decode(EsitoFinestrella.self, from: $0) }
    @Published private(set) var inCorso = false
    @Published private(set) var fase = ""
    private var lavoro: Task<Void, Never>?

    func comincia(_ store: AppStore) {
        guard !inCorso else { return }
        guard store.busy == nil, store.libero else { fase = "Adesso l'app sta lavorando: riprova quando ha finito."; return }
        inCorso = true
        fase = "Preparo la prova…"
        lavoro = Task {
            let r = await misura(store)
            Finestrella.shared.prova = nil
            if let r {
                esito = r
                if let d = try? JSONEncoder().encode(r) { UserDefaults.standard.set(d, forKey: Self.chiave) }
                AppStore.diary("Prova della finestrella: " + r.rapporto.replacingOccurrences(of: "\n", with: "; "))
            }
            fase = ""
            inCorso = false
        }
    }
    func ferma() { lavoro?.cancel() }

    private static var concessa: Int64 { Livelli.occupati + Livelli.liberiOra }

    private func misura(_ store: AppStore) async -> EsitoFinestrella? {
        var e = EsitoFinestrella()
        e.telefono = PerformanceCenter.telefono; e.sistema = UIDevice.current.systemVersion; e.versione = AppVersione.testo
        // prima con l'app aperta: se non va nemmeno cosi', il guasto e' un altro
        e.modelloDavanti = await SondaGPU.modello()
        e.paginaDavanti = await SondaGPU.pagina()
        e.memoriaDavanti = Self.concessa
        guard !Task.isCancelled else { return nil }
        Finestrella.shared.prova = "Prova in corso: resta fuori \(Int(Self.dura)) secondi"
        fase = Finestrella.possibile ? "Adesso esci dall'app e torna tra \(Int(Self.dura)) secondi. Guarda se resta una finestrella." : "Questo telefono non permette la finestrella. Esci lo stesso e torna tra \(Int(Self.dura)) secondi."
        let inizio = Date()
        var prima = Date(), eraFuori = false, provati = false, prove: Task<Void, Never>?
        let raccolta = Raccolta()
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 500_000_000)
            let ora = Date(), fuori = !PrimoPiano.davanti
            if fuori { e.uscita = true }
            if fuori || eraFuori { e.battito(dopo: ora.timeIntervalSince(prima)) }
            if Finestrella.shared.aperta { e.aperta = true }
            // in Multitask iOS non avvisa l'app: dopo un po' si prova lo stesso
            if !provati, fuori ? !PrimoPiano.inDubbio && e.viva >= 3 : !e.uscita && ora.timeIntervalSince(inizio) > 15 {
                provati = true
                if fuori {
                    if PrimoPiano.vivaDietro { e.modello = PrimoPiano.puo(.modello); e.pagina = PrimoPiano.puo(.pagina) }     // la prova vera e' appena stata fatta all'uscita
                } else { e.modello = await SondaGPU.modello(); e.pagina = await SondaGPU.pagina() }
                e.memoriaDietro = Self.concessa
                let voce = store.channels.first?.voiceIdentifier ?? ""
                prove = Task.detached { await raccolta.fai(voce) }
            }
            if fuori, e.viva >= Self.dura { Finestrella.shared.prova = "Fatto: tocca per tornare" }
            if e.uscita, !fuori, !eraFuori { break }
            if !e.uscita, ora.timeIntervalSince(inizio) > 45 { break }
            if ora.timeIntervalSince(inizio) > 600 { break }
            eraFuori = fuori
            prima = ora
        }
        guard !Task.isCancelled else { return nil }
        fase = "Finisco di misurare…"
        let v = await raccolta.leggi()          // quello che era pronto PRIMA di tornare: quello finito dopo non prova niente
        prove?.cancel()
        (e.voce, e.secondiVoce, e.nomeVoce, e.rete) = (v.voce, v.secondi, v.nome, v.rete)
        e.problema = Finestrella.possibile ? Finestrella.shared.problema : "questo telefono non la permette"
        e.finita = true
        return e
    }

    /// Voce e internet provati da fuori, ognuno per conto suo.
    private actor Raccolta {
        private var voce: Bool?, secondi = 0.0, nome = "", rete: Bool?
        func leggi() -> (voce: Bool?, secondi: Double, nome: String, rete: Bool?) { (voce, secondi, nome, rete) }
        func fai(_ id: String) async {
            let davanti = PrimoPiano.davanti
            var r = URLRequest(url: URL(string: "https://www.youtube.com/generate_204")!)
            r.timeoutInterval = 8
            let ok = (try? await URLSession.shared.data(for: r)) != nil
            if PrimoPiano.davanti == davanti { rete = ok }
            let naturale = VoiceEngine.isNatural(id) && VoiceModelStore.isReady
            let m = VoiceEngine.engine(for: naturale ? id : id.isEmpty || VoiceEngine.isNatural(id) ? "apple" : id), o = SpeechOptions(voiceId: naturale || !VoiceEngine.isNatural(id) ? id : "")
            let t = Date()
            var bene = false
            do {
                try await m.prepare(options: o)
                _ = try await m.synthesize("Questa è una prova della voce mentre l'app è fuori.", options: o)
                bene = true
            } catch { AppStore.diary("Prova della finestrella, voce: \(error.localizedDescription)") }
            m.finish()
            guard PrimoPiano.davanti == davanti else { return }     // sei tornato a meta': non dimostra niente
            voce = bene; secondi = Date().timeIntervalSince(t); nome = naturale ? "voce naturale" : "voce di Apple"
        }
    }
}
