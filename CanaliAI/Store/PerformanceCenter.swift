import Foundation
import Metal
import SwiftUI
import UIKit

/// Il risultato della prova di velocita', da mostrare e da copiare.
struct ProvaVelocita: Codable, Equatable, Sendable {
    var quando = Date()
    var modello = ""
    var adattatore: String?
    var modo = ""
    var secondiCaricamento = 0.0
    var fredda = MisuraRisposta()
    /// stessa domanda di prima con altre parole alla fine: le istruzioni sono gia' lette
    var ripartenza = MisuraRisposta()
    var liberiPrima: Int64 = 0
    var occupatiDopo: Int64 = 0
    var calorePrima = Calore.normale
    var caloreDopo = Calore.normale
}

/// Chip, memoria, calore e batteria: quello che il telefono puo' dare adesso.
@MainActor
final class PerformanceCenter: ObservableObject {
    static let shared = PerformanceCenter()

    @Published private(set) var calore = Livelli.calore
    @Published private(set) var risparmio = ProcessInfo.processInfo.isLowPowerModeEnabled
    /// L'AI sta usando il chip: l'anteprima 3D aspetta.
    @Published private(set) var aiAlLavoro = false
    @Published private(set) var decisione: DecisioneModello?
    @Published private(set) var concessi: Int64 = 0
    @Published private(set) var inProva = false
    @Published private(set) var errore: String?
    @Published private(set) var ultima: ProvaVelocita?

    private var avviato = false
    private static let chiaveProva = "ultimaProvaVelocita"

    private init() {
        ultima = UserDefaults.standard.data(forKey: Self.chiaveProva).flatMap { try? JSONDecoder().decode(ProvaVelocita.self, from: $0) }
    }

    /// Una volta, quando compare la prima schermata.
    func avvia() {
        guard !avviato else { return }
        avviato = true
        let n = NotificationCenter.default
        // nil = subito, sul thread di chi avvisa: il segno va aggiornato prima che iOS fermi l'app
        n.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { _ in Guardia.appDavanti(false) }
        n.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in
            Guardia.appDavanti(true)
            Task { @MainActor in
                BigModel.shared.riprendi()
                PerformanceCenter.shared.aggiorna()
            }
        }
        for nome in [ProcessInfo.thermalStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] {
            n.addObserver(forName: nome, object: nil, queue: nil) { _ in Task { @MainActor in PerformanceCenter.shared.cambiato() } }
        }
        _ = Guardia.stato
        BigModel.shared.riprendi()
        aggiorna()
    }

    private func cambiato() {
        aggiorna()
        AppStore.diary("Telefono: calore \(calore.nome), risparmio energetico \(risparmio ? "attivo" : "spento")")
    }

    func aggiorna() {
        calore = Livelli.calore
        risparmio = ProcessInfo.processInfo.isLowPowerModeEnabled
        aiAlLavoro = Livelli.occupata
        concessi = Livelli.occupati + Livelli.liberiOra
        decisione = Livelli.previsto
    }

    /// Un tocco: scarica il modello dalla memoria, lo ricarica e misura tutto.
    func prova() async {
        guard !inProva else { return }
        inProva = true
        errore = nil
        UIApplication.shared.isIdleTimerDisabled = true
        defer {
            inProva = false
            UIApplication.shared.isIdleTimerDisabled = BaseModel.shared.attivo || BigModel.shared.attivo
            aggiorna()
        }
        do {
            let p = try await MLXEngine.shared.misuraVelocita()
            ultima = p
            UserDefaults.standard.set(try? JSONEncoder().encode(p), forKey: Self.chiaveProva)
            AppStore.diary("Prova di velocita': \(p.modello), \(String(format: "%.1f", p.fredda.scritturaAlSecondo)) token al secondo")
        } catch { errore = error.localizedDescription }
    }

    // MARK: il telefono

    nonisolated static let sigla: String = {
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }()
    nonisolated static let chip: String = MTLCreateSystemDefaultDevice()?.name.replacingOccurrences(of: " GPU", with: "") ?? "sconosciuto"
    static var telefono: String {
        let noti = ["iPhone16,1": "iPhone 15 Pro", "iPhone16,2": "iPhone 15 Pro Max"]
        return noti[sigla].map { "\($0) (\(sigla))" } ?? sigla
    }
    static func gb(_ b: Int64) -> String { String(format: "%.2f GB", Double(b) / 1_073_741_824) }

    /// Tutto quello che serve per capire come va su questo telefono. Nessun dato personale.
    var rapporto: String {
        let g = Self.gb
        var r: [String] = [
            "CanaliAI \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?") - Chip e prestazioni",
            "Telefono: \(Self.telefono), chip \(Self.chip), iOS \(UIDevice.current.systemVersion)",
            "RAM del telefono: \(g(Int64(ProcessInfo.processInfo.physicalMemory))); concessa all'app: \(g(concessi)); libera adesso: \(g(Livelli.liberiOra))",
            "Modello: \(decisione.map { "\($0.livello.nome) - \($0.motivo)" } ?? "nessuno che entra")",
            "Sul telefono: \(Livelli.sulTelefono.map(\.rawValue).sorted().joined(separator: ", ")); scelta: \(Livelli.aMano?.rawValue ?? "automatica"); modo: \(Livelli.modo.nome)",
            "Calore: \(calore.nome); risparmio energetico: \(risparmio ? "si'" : "no"); avvisi di memoria: \(Livelli.avvisiMemoria)",
        ]
        if let b = Guardia.stato.bloccato { r.append("4B bloccato: \(b)") }
        if let p = ultima {
            let f = p.fredda, k = p.ripartenza
            r.append("Prova del \(p.quando.formatted(date: .numeric, time: .shortened)), \(p.modello), modo \(p.modo), adattatore: \(p.adattatore ?? "nessuno")")
            r.append(String(format: "  caricamento %.1f s", p.secondiCaricamento))
            r.append(String(format: "  lettura %.0f token/s (%d token in %.2f s)", f.letturaAlSecondo, f.tokenDomanda, f.secondiLettura))
            r.append(String(format: "  scrittura %.1f token/s (%d token)", f.scritturaAlSecondo, f.tokenRisposta))
            r.append(String(format: "  con le istruzioni gia' lette: prima parola in %.2f s (%d token riusati), scrittura %.1f token/s",
                            k.secondiLettura, k.tokenRiusati, k.scritturaAlSecondo))
            r.append("  memoria: picco MLX \(g(max(f.piccoMLX, k.piccoMLX))), libera prima \(g(p.liberiPrima)), minimo libero \(g(f.minimoLiberi)), app dopo \(g(p.occupatiDopo))")
            r.append("  calore: da \(p.calorePrima.nome) a \(p.caloreDopo.nome)")
        } else { r.append("Prova di velocita': non ancora fatta") }
        return r.joined(separator: "\n")
    }
}
