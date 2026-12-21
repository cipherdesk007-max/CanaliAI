import SwiftUI

/// Sezione "PC collegato" delle Impostazioni: trova CanaliAI PC sulla Wi-Fi,
/// si abbina con il codice, usa il PC come motore AI e gli fa addestrare il modello.
struct PCSection: View {
    @EnvironmentObject var store: AppStore
    @StateObject private var link = PCLink()
    @AppStorage("pcURL") private var pcURL = ""
    @AppStorage("pcName") private var pcName = ""
    @AppStorage("pcCode") private var pcCode = ""
    @State private var choosing: PCLink.FoundPC?
    @State private var code = ""
    @State private var manualURL = ""
    @State private var working = false

    var body: some View {
        Section {
            if !pcURL.isEmpty {
                LabeledContent("Collegato a", value: pcName.isEmpty ? pcURL : pcName)
                Button { Task { await sendData() } } label: {
                    Label("Invia dati di training al PC", systemImage: "square.and.arrow.up")
                }.disabled(working)
                Button { Task { await train() } } label: {
                    Label("Addestra il modello sul PC", systemImage: "brain")
                }.disabled(working || link.status?.state == "running")
                Button { Task { await refresh() } } label: {
                    Label("Aggiorna stato training", systemImage: "arrow.clockwise")
                }.disabled(working)
                if let s = link.status {
                    LabeledContent("Training", value: label(s.state))
                    LabeledContent("Esempi sul PC", value: "\(s.examples)")
                    if let last = s.log.last { Text(last).font(.caption.monospaced()).foregroundStyle(.secondary) }
                }
                Button("Scollega", role: .destructive) { pcURL = ""; pcName = ""; pcCode = "" }
            }
            ForEach(link.found) { pc in
                Button { choosing = pc; code = "" } label: {
                    Label(pc.name, systemImage: "desktopcomputer")
                }
            }
            if link.found.isEmpty {
                Label(link.searching ? "Cerco CanaliAI PC sulla Wi-Fi…" : "Ricerca ferma", systemImage: "wifi")
                    .foregroundStyle(.secondary)
            }
            HStack {
                TextField("oppure http://IP-DEL-PC:8765", text: $manualURL)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Usa") { choosing = .init(name: manualURL, baseURL: manualURL) ; code = "" }
                    .disabled(!manualURL.hasPrefix("http"))
            }
            if let m = link.message { Text(m).font(.caption).foregroundStyle(.red) }
        } header: { Text("PC collegato") } footer: {
            Text("Sul computer apri training/pc/CanaliAI-PC.command (doppio clic). Il PC compare qui da solo: toccalo e scrivi il codice di 6 cifre che mostra. Poi gli agenti usano il modello del PC, e il PC addestra il modello con i tuoi video migliori.")
        }
        .onAppear { link.startBrowsing() }
        .onDisappear { link.stopBrowsing() }
        .alert("Codice di abbinamento", isPresented: Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } })) {
            TextField("6 cifre", text: $code).keyboardType(.numberPad)
            Button("Collega") { if let pc = choosing { Task { await pair(pc) } } }
            Button("Annulla", role: .cancel) { choosing = nil }
        } message: { Text("Lo trovi nella finestra di CanaliAI PC sul computer.") }
    }

    private func label(_ s: String) -> String {
        switch s {
        case "running": "in corso…"
        case "done": "finito: il PC usa il modello nuovo"
        case "error": "errore (guarda la finestra sul PC)"
        default: "fermo"
        }
    }

    private func run(_ what: String, _ op: () async throws -> Void) async {
        working = true
        link.message = nil
        do { try await op() } catch { link.message = "\(what): \(error.localizedDescription)" }
        working = false
    }

    private func pair(_ pc: PCLink.FoundPC) async {
        let base = pc.baseURL.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/v1", with: "")
        let c = code.trimmingCharacters(in: .whitespaces)
        await run("Abbinamento") {
            let model = try await link.pair(base: base, code: c)
            pcURL = base; pcName = pc.name; pcCode = c
            store.lanURL = base + "/v1"
            store.lanKey = c
            store.lanModel = model
            store.engineKind = .lan
            store.log("PC", "collegato a \(pc.name): gli agenti usano \(model)")
            try? await link.refresh(base: base, code: c)
        }
        choosing = nil
    }

    private func sendData() async {
        await run("Invio dati") {
            let file = try store.exportTrainingData()
            let n = try await link.sendTrainingData(base: pcURL, code: pcCode, file: file)
            store.log("PC", "dati inviati: \(n) esempi sul PC")
            try await link.refresh(base: pcURL, code: pcCode)
        }
    }

    private func train() async {
        await run("Training") {
            let file = try store.exportTrainingData()
            _ = try await link.sendTrainingData(base: pcURL, code: pcCode, file: file)
            try await link.startTraining(base: pcURL, code: pcCode)
            store.log("PC", "training avviato sul PC")
        }
    }

    private func refresh() async {
        await run("Stato") { try await link.refresh(base: pcURL, code: pcCode) }
    }
}
