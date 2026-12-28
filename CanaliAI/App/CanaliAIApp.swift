import SwiftUI

@main
struct CanaliAIApp: App {
    @StateObject private var store = AppStore()
    init() {
        RipartenzaApp.esegui()      // una volta sola: si riparte da zero, coi canali e gli accessi
        Aggiornamento.prepara()     // prima che l'app legga: la copia di riserva, coi dati ancora com'erano
        VitaApp.avvia()             // davanti, lasciata o chiusa: lo legge il Mac
    }
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.18, green: 0.89, blue: 1))
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @State private var pagina = 0
    var body: some View {
        VStack(spacing: 0) {
        VecchiView()   // sopra le schede, non davanti: non copre nessun tasto
        TabView(selection: $pagina) {
            ChatView().tabItem { Label("Chat", systemImage: "bubble.left.and.text.bubble.right") }.tag(0)
            ProjectsView().tabItem { Label("Video", systemImage: "film.stack") }.tag(1)
            ChannelsView().tabItem { Label("Canali", systemImage: "play.rectangle.on.rectangle") }.tag(2)
        }
        }
        // in chat i lavori si vedono nella striscia e nelle schede: la barra coprirebbe il menu delle conversazioni
        .overlay(alignment: .top) { if pagina != 0 { VStack(spacing: 8) { BusyBanner(); DomandaBrowserAltrove() } } }
        .modifier(SottofondoUI())
        .onAppear { PerformanceCenter.shared.avvia() }
        .modifier(GestioneFogli())
        .alert("Attenzione", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil; PortaUtente.shared.attesa = nil } })) {
            // domanda senza conferma nelle fonti: decidi tu, dopo aver letto la frase trovata
            if let a = PortaUtente.shared.attesa, let c = store.channel(a.canale) {
                Button("Vai avanti lo stesso") { PortaUtente.shared.vaiAvanti(a.domanda); Task { _ = await store.createProject(channel: c, topic: a.domanda, kind: .short) } }
                Button("Lascia stare", role: .cancel) { PortaUtente.shared.attesa = nil }
            } else { Button("OK", role: .cancel) {} }
        } message: { Text(PortaUtente.shared.attesa?.testo ?? store.errorMessage ?? "") }
    }
}

/// L'ingranaggio in alto a destra, uguale nelle tre schede.
struct Ingranaggio: View {
    @State private var aperte = false
    var body: some View {
        Button { aperte = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("Impostazioni")
            .sheet(isPresented: $aperte) { SettingsView() }
    }
}

struct BusyBanner: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        if let busy = store.busy {
            HStack(spacing: 12) {
                if let img = store.previewFrame {
                    Image(uiImage: img).resizable().scaledToFit().frame(height: 64).clipShape(RoundedRectangle(cornerRadius: 6))
                } else {
                    ProgressView()
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(busy).font(.footnote.bold()).lineLimit(1)
                    if store.progress > 0 { ProgressView(value: store.progress) }      // senza un numero vero resta la rotella
                    Text((store.progress > 0 ? "\(Int(store.progress * 100))% · " : "") + "tieni l'app aperta").font(.caption2).foregroundStyle(.secondary)
                }
                RiduciButton(corto: true).buttonStyle(.borderless)
                NotteButton(corto: true).buttonStyle(.borderless)
            }
            .padding(10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal)
        }
    }
}
