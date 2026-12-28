import Combine
import SwiftUI
import UIKit
import UserNotifications

// Quello che iOS lascia fare davvero quando l'app non e' davanti:
//   - la GPU e' vietata: niente AI e niente 3D. BGContinuedProcessingTask (iOS 26) puo' chiederla solo con un permesso speciale di Apple
//     e, dicono i tecnici Apple, solo su iPad; LiveContainer comunque non passa i nostri permessi. Quindi: Modalita' notte, o il Mac.
//   - i caricamenti hanno una manciata di secondi in piu' (beginBackgroundTask); se non bastano si fermano e ripartono dal punto giusto.
//     La URLSession di sottofondo non va bene coi pezzi: ogni pezzo aspetterebbe un risveglio dell'app, che dentro LiveContainer non arriva a noi.
//   - niente trucchi (audio muto e simili).

/// Un po' di tempo in piu' per finire quando l'app va dietro. iOS decide quanto (di solito meno di un minuto).
@MainActor
final class TempoInPiu {
    private var id = UIBackgroundTaskIdentifier.invalid
    init(_ nome: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: nome) { [weak self] in MainActor.assumeIsolated { self?.fine() } }
    }
    func fine() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

/// Notifiche sul telefono, senza server: solo se l'utente le accende.
@MainActor
final class Avvisi: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = Avvisi()
    @Published private(set) var accesi = UserDefaults.standard.bool(forKey: "avvisi")
    @Published private(set) var problema: String?

    func avvia() { if accesi { UNUserNotificationCenter.current().delegate = self } }

    func accendi(_ si: Bool) {
        problema = nil
        guard si else { salva(false); return }
        Task {
            do {
                if try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { salva(true); avvia() }
                else { salva(false); problema = "iOS non le permette. Con LiveContainer: Impostazioni > LiveContainer > Notifiche, e nelle opzioni di YT Manager AI accendi \"Fix Local Notifications\"." }
            } catch { salva(false); problema = error.localizedDescription }
        }
    }
    private func salva(_ si: Bool) {
        accesi = si
        UserDefaults.standard.set(si, forKey: "avvisi")
        if !si { togliProgrammati() }
    }

    func manda(_ titolo: String, _ testo: String, tra secondi: Double? = nil, id: String = UUID().uuidString) {
        guard accesi else { return }
        let c = UNMutableNotificationContent()
        c.title = titolo
        c.body = testo
        if !ModalitaNotte.shared.attiva { c.sound = .default }
        let quando = secondi.map { UNTimeIntervalNotificationTrigger(timeInterval: max(5, $0), repeats: false) }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: c, trigger: quando), withCompletionHandler: nil)
    }
    /// "Lavoro in pausa": si resta svegli finche' e' partito, cosi' con l'app chiusa non resta niente di programmato.
    func pausa(_ testo: String) {
        guard accesi else { return }
        let tempo = TempoInPiu("avviso")
        manda("Lavoro in pausa", testo, tra: AvvisiLavoro.pausa, id: "pausa")
        Task { try? await Task.sleep(nanoseconds: UInt64(AvvisiLavoro.tieni * 1e9)); tempo.fine() }
    }
    func togliProgrammati() { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: AvvisiLavoro.id) }

    /// Con l'app davanti non salta fuori niente: l'avviso resta solo nell'elenco delle notifiche.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) { completionHandler([.list]) }
}

/// Mette insieme tutto: riprese dopo una chiusura, avvisi, promemoria quando l'app va dietro.
@MainActor
final class Sottofondo: ObservableObject {
    static let shared = Sottofondo()
    struct Proposta: Identifiable, Codable { var id = UUID(); var canale: UUID?; var quando = Date() }
    /// L'autopilota si era interrotto perche' l'app si e' chiusa: la schermata chiede se riprendere.
    @Published var proposta: Proposta?
    private static let chiave = "autopilota.aperto"
    private var osserva: Set<AnyCancellable> = []
    private var stati: [UUID: ProjectStatus] = [:]

    /// Da AppStore.runAutopilot: da qui in poi, se l'app muore, alla riapertura si propone di riprendere.
    static func autopilotaPartito(_ canale: UUID?) {
        shared.proposta = nil
        UserDefaults.standard.set(try? JSONEncoder().encode(Proposta(canale: canale)), forKey: chiave)
    }

    func avvia(_ store: AppStore) {
        guard osserva.isEmpty else { return }
        ModalitaNotte.shared.avvia(store)
        Avvisi.shared.avvia()
        // caricamenti lasciati a meta' da una chiusura: il video torna pronto e il caricamento riparte da dove era
        var fermi = 0
        for i in store.projects.indices where store.projects[i].status == .uploading {
            store.projects[i].status = .rendered
            store.projects[i].lastError = "Il caricamento si era interrotto: quando riparte continua da dove era."
            if store.projects[i].tenuto == true { store.projects[i].approvato = nil }       // l'avevi fermato tu
            fermi += 1
        }
        RipresaCaricamento.pulisci(tieni: Set(store.projects.filter { $0.youtubeVideoId == nil && $0.videoFile != nil }.map(\.id)))
        if fermi > 0 { store.save(); store.log("Editore", "\(fermi) caricamenti interrotti: quando ripartono continuano da dove erano") }

        if let d = UserDefaults.standard.data(forKey: Self.chiave), let p = try? JSONDecoder().decode(Proposta.self, from: d),
           Date().timeIntervalSince(p.quando) < 3 * 86_400, p.canale.map({ store.channel($0) != nil }) ?? store.channels.contains(where: \.autopilot) { proposta = p }
        UserDefaults.standard.removeObject(forKey: Self.chiave)

        stati = store.projects.reduce(into: [:]) { $0[$1.id] = $1.status }
        store.$autopilotRunning.dropFirst().removeDuplicates().sink { si in
            guard !si else { return }
            UserDefaults.standard.removeObject(forKey: Self.chiave)       // finito o fermato: non c'e' niente da riprendere
        }.store(in: &osserva)
        store.$projects.dropFirst().sink { [weak self, weak store] ps in
            guard let self, let store else { return }
            self.guarda(ps, store)
        }.store(in: &osserva)
        let n = NotificationCenter.default
        n.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak store] _ in
            MainActor.assumeIsolated { if let store { Sottofondo.promemoria(store) } }
        }
        n.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Avvisi.shared.togliProgrammati() }
        }
    }

    private func guarda(_ ps: [VideoProject], _ store: AppStore) {
        for p in ps where stati[p.id] != p.status {
            let prima = stati.updateValue(p.status, forKey: p.id)
            switch p.status {
            case .uploaded where prima == .uploading: Avvisi.shared.manda("Video su YouTube", "\(p.youtubeTitle) · \(store.channel(p.channelId)?.title ?? "")")
            case .rendered where prima == .rendering: Avvisi.shared.manda("Video pronto", p.youtubeTitle)
            case .failed where prima == .rendering: Avvisi.shared.manda("Video non riuscito", "\(p.youtubeTitle): \(p.lastError ?? "")")
            default: break
            }
        }
    }

    /// L'app va dietro: iOS la ferma, quindi gli avvisi utili si preparano adesso.
    private static func promemoria(_ store: AppStore) {
        let mac = MacStudio.shared
        if mac.quantiInCoda > 0 {
            let n = mac.quantiInCoda
            // vale anche se intanto l'app viene chiusa da sospesa (iOS non ce lo dice e l'avviso parte lo stesso)
            Avvisi.shared.manda("Video sul Mac", "\(n == 1 ? "Un video" : "\(n) video"): apri YT Manager AI per vedere a che punto è. Se l'avevi chiusa, il Mac si è fermato e riprende quando la apri.", tra: (mac.fineCoda ?? 3_600) + 60, id: "mac")
        } else if store.working {
            Avvisi.shared.pausa("iOS non lascia fare i video quando l'app non è davanti. Riapri YT Manager AI: riprende da solo.")
        }
    }
}

/// La domanda alla riapertura: si aggancia alla schermata principale.
struct SottofondoUI: ViewModifier {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var s = Sottofondo.shared
    func body(content: Content) -> some View {
        content.alert("Riprendo l'autopilota?", isPresented: Binding(get: { s.proposta != nil && !store.working }, set: { if !$0 { s.proposta = nil } }), presenting: s.proposta) { p in
            Button("Riprendi") { store.runAutopilot(only: p.canale) }
            Button("Non ora", role: .cancel) {}
        } message: { p in
            Text("L'app si era chiusa mentre lavorava (\(p.quando.formatted(date: .abbreviated, time: .shortened))). I video già fatti restano, quelli già caricati non si ricaricano.")
        }
    }
}

/// Sezione "Lavoro lungo e di notte" nella scheda Agenti.
struct SottofondoSection: View {
    @ObservedObject private var a = Avvisi.shared
    var body: some View {
        Section {
            NotteButton()
            Toggle("Avvisami quando un video è pronto", isOn: Binding(get: { a.accesi }, set: { a.accendi($0) }))
            if let p = a.problema { Text(p).font(.caption).foregroundStyle(.orange) }
        } header: { Text("Lavoro lungo e di notte") } footer: {
            Text("iOS ferma l'AI e il 3D quando l'app non è davanti: non è un limite di YT Manager AI. Modalità notte tiene l'app aperta con lo schermo nero: mettilo in carica, in un posto fresco, senza coprirlo. Per lavorare a telefono bloccato serve il Mac col cavo (Impostazioni > Aiuto dal Mac, Coda sul Mac). Se togli l'app dalle app aperte si ferma tutto, anche il Mac: riaprendola riprende da dove era. I caricamenti lasciati a metà ripartono da dove erano.")
        }
    }
}

/// I video in mano al Mac, uno per riga, e il pulsante per mandarne altri.
struct CodaMacRows: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var s = MacStudio.shared
    @State private var scegli = false
    var body: some View {
        ForEach(store.projects.filter { s.inCorso[$0.id] != nil }) { p in
            VStack(alignment: .leading, spacing: 2) {
                Text(p.youtubeTitle).lineLimit(1)
                Text(s.inCorso[p.id] ?? "").font(.caption).foregroundStyle(.secondary)
            }
        }
        if !s.inCorso.isEmpty { Button("Falli fare all'iPhone", role: .destructive) { s.riprenditi() } }
        if s.mac?.video.pronto == true, s.modo != .telefono, store.projects.contains(where: CodaMac.adatto) {
            Button { scegli = true } label: { Label("Manda al Mac i video già scritti…", systemImage: "square.stack.3d.up") }
                .sheet(isPresented: $scegli) { CodaMacScelta().environmentObject(store) }
        }
    }
}

struct CodaMacScelta: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    @State private var scelti: Set<UUID> = []
    @State private var esito: String?
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.projects.filter(CodaMac.adatto)) { p in
                        Button { if scelti.remove(p.id) == nil, scelti.count < CodaMac.massimo { _ = scelti.insert(p.id) } } label: {
                            HStack {
                                Image(systemName: scelti.contains(p.id) ? "checkmark.circle.fill" : "circle")
                                VStack(alignment: .leading) {
                                    Text(p.youtubeTitle).foregroundStyle(.primary)
                                    Text(store.channel(p.channelId)?.title ?? "").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } footer: { Text("Massimo \(CodaMac.massimo) alla volta. Poi puoi bloccare il telefono: lascia il cavo collegato. I video entrano nell'app quando la riapri. Non vengono caricati da soli, nemmeno dall'autopilota: li pubblichi tu dalla scheda Video o dalla chat.") }
                if let esito { Text(esito).foregroundStyle(.orange) }
            }
            .navigationTitle("Coda sul Mac")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { chiudi() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Manda \(scelti.count)") {
                        let n = scelti.count, presi = MacStudio.shared.mettiInCoda(store.projects.filter { scelti.contains($0.id) }.reversed(), store: store)
                        if presi == n { chiudi() } else { scelti = []; esito = "Il Mac ne ha presi \(presi) su \(n). I canali con una voce di Apple restano sull'iPhone." }
                    }.disabled(scelti.isEmpty)
                }
            }
        }
    }
}
