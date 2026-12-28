import SwiftUI
import UIKit

/// Configurazione guidata di Google (una volta sola, ~5 minuti, gratis).
/// Ogni passo si apre nel browser interno, dove accedi con il tuo account Google.
struct GoogleSetupView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @AppStorage("googleClientId") private var clientId = ""
    @State private var draft = ""
    @State private var browser: BrowserLink?

    private var bundleId: String { Bundle.main.bundleIdentifier ?? "com.canaliai.app" }
    private var valid: Bool { draft.trimmingCharacters(in: .whitespaces).hasSuffix(".apps.googleusercontent.com") }

    private func step(_ n: Int, _ title: String, _ detail: String, _ url: String) -> some View {
        Button { browser = BrowserLink(url: URL(string: url)!) } label: {
            HStack(alignment: .top, spacing: 12) {
                Text("\(n)").font(.headline).frame(width: 28, height: 28).background(Circle().fill(.tint.opacity(0.2)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "safari")
            }
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("YouTube permette di pubblicare in automatico solo con un \"Client ID\" tuo, gratuito. Si crea una volta sola e vale per tutti i tuoi account e canali. Tocca i passi: si aprono qui dentro, accedi con il tuo Google.")
                        .font(.callout)
                }
                Section("Passi") {
                    step(1, "Crea un progetto", "Nome a piacere (per esempio il tuo nome) → Crea.",
                         "https://console.cloud.google.com/projectcreate")
                    step(2, "Attiva YouTube Data API v3", "Premi \"Abilita\".",
                         "https://console.cloud.google.com/apis/library/youtube.googleapis.com")
                    step(3, "Schermata di consenso", "Inizia → un nome a piacere, la tua email → Pubblico: Esterno → Crea.",
                         "https://console.cloud.google.com/auth/overview")
                    step(4, "Aggiungi i tuoi account come tester", "Pubblico → Utenti di test → aggiungi OGNI account Google dei tuoi canali.",
                         "https://console.cloud.google.com/auth/audience")
                    step(5, "Crea il Client ID", "Tipo applicazione: iOS → ID pacchetto: incolla quello qui sotto → Crea → copia l'ID client.",
                         "https://console.cloud.google.com/auth/clients/create")
                    step(6, "Pubblica l'app", "Pubblico → Pubblica app → Conferma. Se resta in prova, Google scollega i canali ogni 7 giorni.",
                         "https://console.cloud.google.com/auth/audience")
                    Text("Google può mostrare \"app non verificata\": è la tua app, tocca Avanzate e continua. Se un canale era già collegato, ricollegalo una volta.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("ID pacchetto da incollare al passo 5") {
                    HStack {
                        Text(bundleId).font(.callout.monospaced()).textSelection(.enabled)
                        Spacer()
                        Button("Copia") { UIPasteboard.general.string = bundleId }
                    }
                }
                Section {
                    TextField("123456-abc.apps.googleusercontent.com", text: $draft, axis: .vertical)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().font(.callout.monospaced())
                    Button("Incolla dagli appunti") { draft = UIPasteboard.general.string ?? draft }
                    Button {
                        clientId = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        dismiss()
                        Task { await store.connectChannel() }
                    } label: { Label("Salva e collega il primo canale", systemImage: "checkmark.circle.fill") }
                    .disabled(!valid)
                } header: { Text("Il tuo Client ID") } footer: {
                    Text("Poi \"Collega un canale\" apre il login Google: scegli l'account e il canale. Ripeti per ogni canale, anche con account diversi.")
                }
            }
            .navigationTitle("Configura YouTube")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { dismiss() } } }
            .onAppear { draft = clientId }
            .sheet(item: $browser) { WebBrowser(url: $0.url).ignoresSafeArea() }
        }
    }
}
