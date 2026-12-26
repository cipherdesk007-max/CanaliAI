import SwiftUI
import WebKit

/// Il pulsante piccolo nella barra del browser: e' come scrivere "usala nel video" in chat, con gli stessi controlli.
struct ImmagineBrowserButton: View {
    @ObservedObject var eye = AgentBrowser.shared
    var body: some View {
        Button {
            let chat = ChatStore.shared
            guard let store = chat.negozio else { return }
            chat.invia("Usala nel video", in: eye.conversazione, store: store)
        } label: { Image(systemName: "photo.badge.plus").frame(width: 30, height: 34) }
            .disabled(eye.url == nil || eye.carica)
            .accessibilityLabel("Usa l'immagine nel video")
    }
}

extension AgentBrowser {
    private static let scriptImmagine: String? = Bundle.main.url(forResource: "immagine-web", withExtension: "js").flatMap { try? String(contentsOf: $0, encoding: .utf8) }

    /// L'immagine piu' grande che si vede adesso. Legge soltanto: non ferma l'AI e non le passa la guida.
    func immagineVista() async -> ImmagineVista? {
        guard haPagina, let script = Self.scriptImmagine, let u = web.url else { return nil }
        let once = OneShot<String?>()
        web.callAsyncJavaScript(script, arguments: [:], in: nil, in: .defaultClient) { r in once.finish(.success((try? r.get()) as? String)) }
        guard let s = (try? await once.value(timeout: 4)) ?? nil, var v = try? JSONDecoder().decode(ImmagineVista.self, from: Data(s.utf8)),
              let ora = web.url, NavPolicy.same(ora.absoluteString, u.absoluteString) else { return nil }
        v.pagina = u.absoluteString     // lo dice il browser, non la pagina
        return v
    }
}
