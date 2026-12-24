import SwiftUI

/// Modalita' cavo USB: tocchi "Addestra col cavo", colleghi l'iPhone al Mac e il Mac fa tutto da solo
/// (servizio CanaliAI USB installato da CanaliAI-PC.command): legge dati e richiesta, addestra con LoRA,
/// fa l'esame e rimette il modello nell'app. Il dialogo passa da due file nella cartella dell'app:
/// canaliai-richiesta.json (scritto qui) e canaliai-pc-stato.json (scritto dal Mac, mostrato dal vivo).
struct USBState: Codable {
    var id: String?
    var fase: String
    var dettaglio: String?
    var progresso: Double?
    var aggiornato: String?
    var esame: String?
    var loss: Double?
    var esempi: Int?
}

@MainActor
final class USBLink: ObservableObject {
    static let shared = USBLink()
    @Published var state: USBState?
    @Published var pendingId: String? = UserDefaults.standard.string(forKey: "usbRequest")
    private var timer: Timer?
    private var docs: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }

    func request(full: Bool) {
        let id = UUID().uuidString
        let r: [String: Any] = ["id": id, "azione": "addestra", "completo": full, "data": ISO8601DateFormatter().string(from: Date())]
        if let d = try? JSONSerialization.data(withJSONObject: r) {
            try? d.write(to: docs.appendingPathComponent("canaliai-richiesta.json"), options: .atomic)
        }
        _ = try? AppStore.sharedForUSB?.exportTrainingData()   // dati pronti anche per il Wi-Fi
        pendingId = id
        UserDefaults.standard.set(id, forKey: "usbRequest")
        AppStore.diary("USB: chiesto l'addestramento\(full ? " da zero" : "")")
    }

    func start() {
        reload()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { _ in Task { @MainActor in USBLink.shared.reload() } }
    }

    func stop() { timer?.invalidate(); timer = nil }

    func reload() {
        guard let d = try? Data(contentsOf: docs.appendingPathComponent("canaliai-pc-stato.json")),
              let s = try? JSONDecoder().decode(USBState.self, from: d) else { return }
        state = s
        if s.fase == "fatto" || s.fase == "errore", s.id != nil, s.id == pendingId {
            pendingId = nil
            UserDefaults.standard.removeObject(forKey: "usbRequest")
        }
    }

    var waiting: Bool { pendingId != nil && state?.id != pendingId }
}

struct USBSection: View {
    @StateObject private var usb = USBLink.shared

    var body: some View {
        Section {
            Button { usb.request(full: false) } label: {
                Label("Addestra col cavo (LoRA, solo esempi nuovi)", systemImage: "cable.connector")
            }
            Button { usb.request(full: true) } label: {
                Label("Riaddestra da zero (piu' lento)", systemImage: "arrow.counterclockwise")
            }
            if usb.waiting {
                Label("Ora collega l'iPhone al Mac col cavo (sbloccato). Il Mac parte da solo.", systemImage: "hourglass")
                    .foregroundStyle(.orange)
            }
            if let s = usb.state {
                LabeledContent("Mac", value: Self.phase(s.fase))
                if let p = s.progresso, s.fase == "addestro" || s.fase == "converto" { ProgressView(value: p) }
                if let d = s.dettaglio { Text(d).font(.caption.monospaced()).foregroundStyle(.secondary) }
                if let e = s.esame { LabeledContent("Esame del modello", value: "\(e) video perfetti") }
                if let l = s.loss { LabeledContent("Loss", value: String(format: "%.3f", l)) }
                if let t = s.aggiornato { Text("aggiornato \(t.replacingOccurrences(of: "T", with: " "))").font(.caption2).foregroundStyle(.tertiary) }
            }
        } header: { Text("Col cavo USB") } footer: {
            Text("Sul Mac basta aver aperto una volta CanaliAI-PC.command: installa un servizio che aspetta l'iPhone. Tocca qui, collega il cavo e lascia fare: dati, addestramento LoRA, esame e modello nuovo nell'app. Durante il training puoi staccare il telefono; ricollegalo per ricevere il modello. Il file risultato per Claude e' in ~/CanaliAI-PC sul Mac.")
        }
        .onAppear { usb.start() }
        .onDisappear { usb.stop() }
    }

    static func phase(_ f: String) -> String {
        switch f {
        case "collegato": "collegato, dati letti"
        case "pronto": "modello di partenza pronto"
        case "addestro": "addestra con LoRA…"
        case "converto": "prepara il modello per l'iPhone…"
        case "esame": "fa l'esame del modello…"
        case "fatto": "fatto ✓"
        case "errore": "errore"
        default: f
        }
    }
}
