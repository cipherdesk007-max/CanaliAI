import SwiftUI
import UIKit

/// Finestra nera sopra a tutto. Non diventa mai la finestra principale: il rendering 3D continua a usare quella dell'app.
final class FinestraNotte: UIWindow {
    override var canBecomeKey: Bool { false }
}

/// "Modalita' notte": l'app resta davanti (iOS vieta 3D e AI alle app dietro) ma lo schermo e' nero e al minimo.
/// La scena 3D non viene toccata: resta nella sua finestra, visibile per WebKit, e i fotogrammi si prendono dalla pagina, non dallo schermo.
/// Il nero ha un filo di trasparenza (non si vede) cosi' iOS continua a disegnare quello che c'e' sotto.
@MainActor
final class ModalitaNotte: ObservableObject {
    static let shared = ModalitaNotte()
    @Published private(set) var attiva = false
    private var finestra: FinestraNotte?
    private var luce = Notte.Luce()
    private var orologio: Timer?
    private weak var store: AppStore?
    private var inizio = Date(), fermoDa: Date?, tengo = false
    private let testo = UILabel()
    private static let chiave = "notte.luce"

    /// All'avvio dell'app: se l'ultima volta si era chiusa di colpo in Modalita' notte, la luce torna com'era.
    func avvia(_ store: AppStore) {
        self.store = store
        if let v = UserDefaults.standard.object(forKey: Self.chiave) as? Double {
            schermo?.brightness = CGFloat(v)
            UserDefaults.standard.removeObject(forKey: Self.chiave)
        }
        let n = NotificationCenter.default
        n.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { let m = ModalitaNotte.shared; m.metti(m.luce.dietro()) }
        }
        n.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { let m = ModalitaNotte.shared; if let s = m.schermo { m.metti(m.luce.davanti(Double(s.brightness))) } }
        }
        // schermo bloccato o altra app: al ritorno si trova l'app normale
        n.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ModalitaNotte.shared.esci() }
        }
    }

    private var scena: UIWindowScene? {
        let s = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return s.first { $0.activationState == .foregroundActive } ?? s.first
    }
    private var schermo: UIScreen? { finestra?.windowScene?.screen ?? scena?.screen }

    /// Mette la luce e scrive su disco quella vera finche' non e' stata rimessa (se l'app muore si recupera all'avvio).
    private func metti(_ v: Double?) {
        guard let v else { return }
        if let o = luce.originale { UserDefaults.standard.set(o, forKey: Self.chiave) }
        schermo?.brightness = CGFloat(v)
        if luce.originale == nil { UserDefaults.standard.removeObject(forKey: Self.chiave) }
    }

    func entra() {
        guard !attiva, let scena else { return }
        let w = FinestraNotte(windowScene: scena)
        w.windowLevel = .alert + 1
        w.backgroundColor = UIColor(white: 0, alpha: 0.99)
        w.isOpaque = false
        let c = NotteController()
        c.view.backgroundColor = .clear
        testo.numberOfLines = 0
        testo.textColor = UIColor(white: 0.42, alpha: 1)
        testo.font = .monospacedDigitSystemFont(ofSize: 15, weight: .regular)
        c.view.addSubview(testo)
        c.view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tocco)))
        c.view.isAccessibilityElement = true
        c.view.accessibilityLabel = "Modalità notte. Tocca due volte per uscire."
        w.rootViewController = c
        w.isHidden = false           // visibile ma non principale
        finestra = w
        attiva = true
        inizio = Date()
        fermoDa = nil
        tengo = true
        UIDevice.current.isBatteryMonitoringEnabled = true
        SchermoAcceso.tieni("notte")
        metti(luce.entra(Double(scena.screen.brightness)))
        aggiorna()
        let t = Timer(timeInterval: 5, repeats: true) { _ in Task { @MainActor in ModalitaNotte.shared.aggiorna() } }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        orologio = t
        AppStore.diary("Modalita' notte: accesa")
    }

    @objc private func tocco() { esci() }

    func esci() {
        guard attiva else { return }
        metti(luce.esci())
        orologio?.invalidate()
        orologio = nil
        finestra?.isHidden = true
        finestra = nil
        attiva = false
        molla()
        AppStore.diary("Modalita' notte: spenta")
    }

    private func aggiorna() {
        guard attiva, let store, let v = finestra?.rootViewController?.view else { return }
        let mac = MacStudio.shared, d = UIDevice.current, carica = d.batteryState == .charging || d.batteryState == .full
        let righe = Notte.scritta(lavoro: store.working ? (store.busy ?? "Autopilota") : nil, frazione: store.busy == nil ? 0 : store.progress,
                                  mac: (mac.quantiInCoda, mac.fineCoda), inCarica: carica || d.batteryState == .unknown,
                                  batteria: d.batteryLevel >= 0 ? Int(d.batteryLevel * 100) : nil, calore: Livelli.calore)
        testo.text = righe.joined(separator: "\n")
        let s = testo.sizeThatFits(CGSize(width: min(280, v.bounds.width - 60), height: 300))
        let p = Notte.posto(minuto: Int(Date().timeIntervalSince(inizio) / 60), schermo: (Double(v.bounds.width), Double(v.bounds.height)), scritta: (Double(s.width), Double(s.height)))
        testo.frame = CGRect(x: p.x, y: p.y, width: Double(s.width), height: Double(s.height))
        // finito tutto: dopo un minuto lo schermo si puo' spegnere da solo (e la luce torna com'era)
        if store.working { fermoDa = nil }
        else if let f = fermoDa { if Date().timeIntervalSince(f) > 60 { molla() } }
        else { fermoDa = Date() }
    }

    private func molla() {
        guard tengo else { return }
        tengo = false
        SchermoAcceso.lascia("notte")
    }
}

private final class NotteController: UIViewController {
    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
}

/// Pulsante per accenderla, uguale dappertutto.
struct NotteButton: View {
    var corto = false
    var body: some View {
        Button { ModalitaNotte.shared.entra() } label: {
            if corto { Image(systemName: "moon.fill").accessibilityLabel("Modalità notte") } else { Label("Modalità notte (schermo nero)", systemImage: "moon.fill") }
        }
    }
}
