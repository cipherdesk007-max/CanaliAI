import SwiftUI

@main
struct CanaliAIApp: App {
    @StateObject private var store = AppStore()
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
    var body: some View {
        TabView {
            ChatView().tabItem { Label("Chat", systemImage: "bubble.left.and.text.bubble.right") }
            ChannelsView().tabItem { Label("Canali", systemImage: "play.rectangle.on.rectangle") }
            ProjectsView().tabItem { Label("Editor", systemImage: "film.stack") }
            AgentsView().tabItem { Label("Agenti", systemImage: "cpu") }
            SettingsView().tabItem { Label("Impostazioni", systemImage: "gearshape") }
        }
        .overlay(alignment: .top) { BusyBanner() }
        .modifier(SottofondoUI())
        .onAppear { PerformanceCenter.shared.avvia() }
        .alert("Attenzione", isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(store.errorMessage ?? "") }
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
                    ProgressView(value: store.progress)
                    Text("\(Int(store.progress * 100))% · tieni l'app aperta").font(.caption2).foregroundStyle(.secondary)
                }
                NotteButton(corto: true).buttonStyle(.borderless)
            }
            .padding(10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal)
        }
    }
}
