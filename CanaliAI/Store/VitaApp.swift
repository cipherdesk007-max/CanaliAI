import Foundation

// L'app e' davanti, lasciata dietro o chiusa? Il Mac lo legge da Documents/canaliai-app-vita.json (training/pc/studio/vita.py):
//   - lasciata (Home, schermo bloccato): il Mac va avanti coi video;
//   - chiusa (tolta dalle app aperte): il Mac smette, e riprende quando l'app si riapre.
// iOS avvisa della chiusura solo se l'app sta ancora girando. Se era gia' sospesa non dice niente a nessuno: in quel caso il file resta
// "dietro" e se ne accorge il Mac, che non trova piu' il processo.

/// Il file e chi lo scrive. Senza UIKit, cosi' si prova da solo.
final class VitaApp: @unchecked Sendable {
    enum Stato: String, Codable { case davanti, dietro, chiusa }
    struct Foglio: Codable, Equatable { var v = 1; var avvio: String; var stato: Stato; var battito: Double }
    static let nome = "canaliai-app-vita.json"
    static let ogni = 5.0

    private let file: URL, avvio = UUID().uuidString
    private let coda = DispatchQueue(label: "vita", qos: .utility)
    private var stato = Stato.davanti, orologio: DispatchSourceTimer?

    init(_ cartella: URL) { file = cartella.appendingPathComponent(Self.nome) }

    /// Il battito non passa dal filo principale: un'app occupata a disegnare e' viva lo stesso.
    func parti(ogni: Double = VitaApp.ogni) {
        coda.sync {
            guard orologio == nil else { return }
            let t = DispatchSource.makeTimerSource(queue: coda)
            t.schedule(deadline: .now(), repeating: ogni, leeway: .milliseconds(500))
            t.setEventHandler { [weak self] in self?.scrivi() }
            orologio = t
            t.resume()
        }
    }
    /// Torna quando e' scritto: subito dopo iOS puo' fermare l'app. Dopo "chiusa" non si scrive piu'.
    func passa(a nuovo: Stato) {
        coda.sync {
            guard stato != .chiusa else { return }
            stato = nuovo
            scrivi()
            if nuovo == .chiusa { orologio?.cancel(); orologio = nil }
        }
    }
    private func scrivi() {
        guard let d = try? JSONEncoder().encode(Foglio(avvio: avvio, stato: stato, battito: Date().timeIntervalSince1970)) else { return }
        try? d.write(to: file, options: .atomic)
    }
}

#if canImport(UIKit)
import UIKit
import UserNotifications

extension VitaApp {
    static let shared = VitaApp(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0])

    /// Una volta, all'avvio dell'app.
    static func avvia() {
        shared.parti()
        let n = NotificationCenter.default
        for (quando, s) in [(UIApplication.didEnterBackgroundNotification, Stato.dietro), (UIApplication.willEnterForegroundNotification, .davanti), (UIApplication.didBecomeActiveNotification, .davanti)] {
            n.addObserver(forName: quando, object: nil, queue: nil) { _ in shared.passa(a: s) }
        }
        // Chiusa mentre girava ancora: il Mac lo sa subito e spariscono gli avvisi di lavoro. Il lavoro a meta' resta salvato, e alla riapertura
        // si ritrova come sempre: non si annulla niente qui.
        n.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: nil) { _ in
            shared.passa(a: .chiusa)
            let c = UNUserNotificationCenter.current()
            c.removePendingNotificationRequests(withIdentifiers: AvvisiLavoro.id)
            c.removeDeliveredNotifications(withIdentifiers: AvvisiLavoro.id)
        }
    }
}
#endif

/// Gli avvisi che parlano di un lavoro in corso.
enum AvvisiLavoro {
    static let id = ["pausa", "mac"]
    /// "Lavoro in pausa" parte mentre iOS ci lascia ancora girare (circa 30 secondi): se intanto l'app viene chiusa si riesce a toglierlo.
    static let pausa = 20.0, tieni = 25.0
}
