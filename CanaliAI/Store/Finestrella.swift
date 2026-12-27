import AVFoundation
import AVKit
import SwiftUI
import UIKit
import UserNotifications

/// La finestrella che resta sullo schermo quando esci mentre c'e' un lavoro (Picture in Picture, contenuto da videochiamata).
/// Si apre da sola all'uscita o col tasto Riduci. Dentro: l'ultimo fotogramma, il passo di adesso, la percentuale.
/// Non si suona niente per restare vivi: se non si apre, tutto va come senza (il lavoro si ferma e riprende al ritorno).
/// Con la finestrella aperta va avanti quello che non usa la scheda grafica; per il resto decide la prova vera (PermessoGPU.swift, SondaGPU.swift).
@MainActor
final class Finestrella: NSObject, ObservableObject, AVPictureInPictureControllerDelegate {
    static let shared = Finestrella()
    private static let chiave = "finestrella"

    /// La tua scelta: di partenza accesa.
    @Published private(set) var accesa = UserDefaults.standard.object(forKey: Finestrella.chiave) as? Bool ?? true
    @Published private(set) var aperta = false
    /// C'e' qualcosa da mostrare: il tasto Riduci si vede.
    @Published private(set) var utile = false
    @Published private(set) var problema: String?
    static var possibile: Bool { AVPictureInPictureController.isPictureInPictureSupported() }

    private var pip: AVPictureInPictureController?
    private var contenuto: ContenutoFinestrella?
    private var base: UIView?
    private weak var store: AppStore?
    private var battito: Task<Void, Never>?
    private var ultima: UIImage?
    private var vaiVia = false
    private var anticipo: Task<Void, Never>?
    private(set) var intanto: String?
    private var chiusura = ChiusuraFinestrella()
    /// "Prova la finestrella": che cosa scrivere durante la prova. nil = nessuna prova.
    var prova: String? { didSet { guarda() } }

    /// La finestra dell'app, mai quella nera della Modalita' notte.
    static var finestraApp: UIWindow? {
        let s = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return s.compactMap(\.keyWindow).first ?? s.flatMap(\.windows).first { !($0 is FinestraNotte) }
    }

    func avvia(_ store: AppStore) {
        guard battito == nil else { return }
        self.store = store
        PrimoPiano.sonda = { u in
            switch u {
            case .modello: return await SondaGPU.modello()
            case .pagina:
                // da dietro, col modello gia' rifiutato e nessuna pagina aperta, non se ne apre una apposta: e' no
                if !PrimoPiano.davanti, !PrimoPiano.puo(.modello), await Self.nienteDaProvare { return false }
                return await SondaGPU.pagina()
            }
        }
        let n = NotificationCenter.default
        n.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Finestrella.shared.guarda() } }
        n.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Finestrella.shared.uscito() } }
        n.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Finestrella.shared.tornato() } }
        battito = Task { [weak self] in
            while !Task.isCancelled {
                self?.guarda()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }
    private static var nienteDaProvare: Bool { SondaGPU.aperta?.window == nil && shared.prova == nil }

    func accendi(_ si: Bool) {
        accesa = si
        problema = nil
        UserDefaults.standard.set(si, forKey: Self.chiave)
        guarda()
    }

    // MARK: ogni secondo

    private func guarda() {
        guard let store else { return }
        // `libero`: tra un giro e l'altro dell'autopilota passano ore, e li' non si sta facendo niente
        let lavora = !store.libero || MacStudio.shared.quantiInCoda > 0 || prova != nil
        let serve = Self.possibile && (accesa || prova != nil) && lavora
        if utile != serve { utile = serve }
        if serve { prepara() } else if !aperta, PrimoPiano.davanti { smonta() }
        if let i = store.previewFrame { ultima = i } else if store.libero { ultima = nil }
        contenuto?.mostra(testo(store), ultima)
        if chiusura.tocca(aperta: aperta, serve: serve, davanti: PrimoPiano.davanti, Date()) { pip?.stopPictureInPicture() }
        if PrimoPiano.vivaDietro { anticipa(store) }
    }
    private func testo(_ store: AppStore) -> FinestraTesto {
        let n = MacStudio.shared.quantiInCoda
        let mac: String? = n == 0 ? nil : "\(n == 1 ? "un video" : "\(n) video")" + (MacStudio.shared.fineCoda.map { ", \(CodaMac.tempo($0))" } ?? "")
        return .di(.init(lavora: !store.libero, passo: store.busy, frazione: store.busy == nil ? 0 : store.progress, aspettaGPU: PrimoPiano.aspettano, dietro: !PrimoPiano.davanti,
                         attesa: RitmoVivo.attesa, mac: mac, intanto: intanto, prova: prova))
    }

    /// Un lavoro solo alla volta tra quelli che non usano la scheda grafica, mentre quello in corso la aspetta.
    private func anticipa(_ store: AppStore) {
        guard anticipo == nil, PrimoPiano.aspettano, prova == nil, let (id, frase) = store.daAnticipare() else { return }
        intanto = frase
        let tempo = TempoInPiu("anticipo")
        anticipo = Task { [weak self] in
            await store.anticipa(id)
            tempo.fine()
            self?.intanto = nil
            self?.anticipo = nil
        }
    }

    /// "Ferma l'autopilota" ferma anche il caricamento anticipato: gira per conto suo, e senza questo il video uscirebbe lo stesso.
    func fermaAnticipo() { anticipo?.cancel() }

    // MARK: aprire e chiudere

    private func prepara() {
        if pip == nil {
            guard UIApplication.shared.applicationState != .background, let f = Self.finestraApp else { return }
            // Solo la categoria giusta, senza suonare niente e senza zittire la musica degli altri: e' quello che iOS chiede per la finestrella.
            let s = AVAudioSession.sharedInstance()
            try? s.setCategory(.playback, options: [.mixWithOthers])
            try? s.setActive(true)
            let b = UIView(frame: f.bounds)          // sta dietro a tutto: serve a iOS per sapere da dove parte
            b.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            b.backgroundColor = .black
            b.isUserInteractionEnabled = false
            f.insertSubview(b, at: 0)
            let c = ContenutoFinestrella()
            c.preferredContentSize = CGSize(width: 270, height: 400)
            let p = AVPictureInPictureController(contentSource: .init(activeVideoCallSourceView: b, contentViewController: c))
            p.canStartPictureInPictureAutomaticallyFromInline = true
            p.delegate = self
            base = b; contenuto = c; pip = p
        }
        PrimoPiano.finestra(pronta: true)
    }
    private func smonta() {
        PrimoPiano.finestra(pronta: false)
        guard pip != nil else { return }
        pip?.delegate = nil
        pip = nil; contenuto = nil
        base?.removeFromSuperview(); base = nil
    }

    /// Il tasto Riduci: apre la finestrella e poi mette via l'app. true = si e' aperta.
    @discardableResult func riduci() async -> Bool {
        problema = nil
        guard Self.possibile else { problema = "Questo telefono non permette la finestrella."; return false }
        guarda()
        prepara()
        for _ in 0..<20 where pip?.isPictureInPicturePossible != true { try? await Task.sleep(nanoseconds: 100_000_000) }
        guard let pip, pip.isPictureInPicturePossible else { problema = "iOS non lascia aprire la finestrella adesso."; return false }
        vaiVia = true
        if pip.isPictureInPictureActive { via(); return true }
        pip.startPictureInPicture()
        for _ in 0..<30 {
            if aperta { return true }
            if problema != nil { break }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        vaiVia = false
        if !aperta { problema = problema ?? "iOS non ha aperto la finestrella." }
        return aperta
    }
    /// L'app torna in Home come col gesto. Se iOS non lo permette ci pensi tu: la finestrella resta.
    private func via() {
        vaiVia = false
        let s = NSSelectorFromString("suspend")
        if UIApplication.shared.responds(to: s) { UIApplication.shared.perform(s) }
    }

    /// L'app e' andata dietro: si aspetta che la finestrella ci sia davvero, poi UNA prova della scheda grafica.
    private func uscito() {
        guard PrimoPiano.inDubbio else { return }        // niente finestrella pronta: come sempre
        let tempo = TempoInPiu("finestrella")
        Task {
            defer { tempo.fine() }
            for i in 0..<20 where pip?.isPictureInPictureActive != true && !PrimoPiano.davanti {
                if i == 5 { pip?.startPictureInPicture() }          // non si e' aperta da sola
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard !PrimoPiano.davanti else { return }
            let si = pip?.isPictureInPictureActive == true
            PrimoPiano.finestra(aperta: si)
            guard si else { AppStore.diary("Finestrella: non si e' aperta, il lavoro riprende al ritorno"); return }
            Self.promemoria(via: true)
            await PrimoPiano.provaUscita()
            if !PrimoPiano.davanti {
                AppStore.diary("Finestrella aperta. Scheda grafica fuori dall'app: modello \(PrimoPiano.puo(.modello) ? "si'" : "no"), 3D \(PrimoPiano.puo(.pagina) ? "si'" : "no")")
            }
            guarda()
        }
    }
    private func tornato() {
        vaiVia = false
        if pip?.isPictureInPictureActive == true { pip?.stopPictureInPicture() }
        guarda()
    }
    /// "Lavoro in pausa, riapri": con la finestrella aperta lo dice gia' lei.
    private static func promemoria(via: Bool) {
        if via { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["pausa"]) }
        else { Avvisi.shared.manda("Lavoro in pausa", "Riapri YT Manager AI: riprende da solo.", tra: 60, id: "pausa") }
    }

    // MARK: da iOS

    func pictureInPictureControllerDidStartPictureInPicture(_ c: AVPictureInPictureController) {
        aperta = true
        problema = nil
        guarda()
        if vaiVia { via() }
    }
    func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError error: Error) {
        problema = "iOS non ha aperto la finestrella."
        AppStore.diary("Finestrella: \(error.localizedDescription)")
    }
    func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        aperta = false
        // chiusa con la X mentre l'app e' dietro: iOS tra poco la ferma, e tutto si mette in pausa al punto giusto
        if !PrimoPiano.davanti, UIApplication.shared.applicationState == .background {
            PrimoPiano.finestra(aperta: false)
            if store?.libero == false { Self.promemoria(via: false) }
        }
    }
    /// Toccata: si torna nell'app, e l'app e' gia' com'era.
    func pictureInPictureController(_ c: AVPictureInPictureController, restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) { completionHandler(true) }
}

/// Quello che si vede dentro: fotogramma, passo, percentuale.
@MainActor
final class ContenutoFinestrella: AVPictureInPictureVideoCallViewController {
    private let foto = UIImageView(), velo = UIView(), titolo = UILabel(), sotto = UILabel(), numero = UILabel(), barra = UIProgressView(progressViewStyle: .default)
    private var ora: FinestraTesto?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0.07, alpha: 1)
        foto.contentMode = .scaleAspectFill
        foto.clipsToBounds = true
        velo.backgroundColor = UIColor(white: 0, alpha: 0.62)
        numero.font = .monospacedDigitSystemFont(ofSize: 30, weight: .bold)
        titolo.font = .systemFont(ofSize: 15, weight: .semibold)
        sotto.font = .systemFont(ofSize: 12, weight: .regular)
        for l in [numero, titolo, sotto] { l.textColor = .white; l.textAlignment = .center }
        sotto.alpha = 0.75
        titolo.numberOfLines = 3
        titolo.adjustsFontSizeToFitWidth = true
        titolo.minimumScaleFactor = 0.7
        barra.progressTintColor = UIColor(red: 0.18, green: 0.89, blue: 1, alpha: 1)
        for v in [foto, velo, numero, titolo, sotto, barra] as [UIView] { view.addSubview(v) }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds, alto = min(b.height, 128), y = b.height - alto, w = b.width - 20
        foto.frame = b
        velo.frame = CGRect(x: 0, y: y, width: b.width, height: alto)
        let conNumero = !numero.isHidden
        numero.frame = CGRect(x: 10, y: y + 6, width: w, height: conNumero ? 34 : 0)
        titolo.frame = CGRect(x: 10, y: y + (conNumero ? 40 : 14), width: w, height: 52)
        sotto.frame = CGRect(x: 10, y: y + alto - 34, width: w, height: 16)
        barra.frame = CGRect(x: 14, y: b.height - 12, width: b.width - 28, height: 4)
    }
    func mostra(_ t: FinestraTesto, _ i: UIImage?) {
        loadViewIfNeeded()
        if foto.image !== i { foto.image = i }
        guard t != ora else { return }
        ora = t
        titolo.text = t.titolo
        titolo.textColor = t.inPausa ? UIColor(red: 1, green: 0.8, blue: 0.3, alpha: 1) : .white
        sotto.text = t.sotto
        numero.text = t.frazione.map { "\(Int($0 * 100))%" }
        numero.isHidden = t.frazione == nil
        barra.isHidden = t.frazione == nil
        barra.setProgress(Float(t.frazione ?? 0), animated: false)
        view.setNeedsLayout()
    }
}

/// "Riduci": apre la finestrella ed esce dall'app.
struct RiduciButton: View {
    var corto = false
    @ObservedObject private var f = Finestrella.shared
    var body: some View {
        if f.utile {
            Button { Task { await Finestrella.shared.riduci() } } label: {
                if corto { Image(systemName: "pip.enter").accessibilityLabel("Riduci") } else { Label("Riduci", systemImage: "pip.enter") }
            }
        }
    }
}
