import SwiftUI

/// Il pannello laterale con le conversazioni: generale, una per canale, archiviate.
struct ElencoConversazioni: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    @Binding var aperto: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.5).ignoresSafeArea().onTapGesture { chiudi() }.accessibilityLabel("Chiudi elenco")
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(chat.conversazioni.filter { $0.archiviata == nil }) { riga($0) }
                    if store.channels.isEmpty {
                        Text("Ogni canale avrà qui la sua conversazione.").font(.caption).foregroundStyle(.secondary).padding(12)
                    }
                    let vecchie = chat.conversazioni.filter { $0.archiviata != nil }
                    if !vecchie.isEmpty {
                        Text("Archiviate").font(.caption.bold()).foregroundStyle(.secondary).padding(.horizontal, 12).padding(.top, 16)
                        ForEach(vecchie) { riga($0) }
                    }
                }
                .padding(8)
            }
            .frame(width: 290)
            .frame(maxHeight: .infinity)
            .background(Color(white: 0.1))
        }
        .transition(.opacity)
    }

    private func riga(_ c: Conversazione) -> some View {
        let nuovi = chat.nonLetti(c)
        let ultimo = chat.messages.last { ($0.conversazione ?? Conversazione.generale) == c.id }
        return Button { chat.apriConversazione(c.id); chiudi() } label: {
            HStack(spacing: 10) {
                Image(systemName: c.eGenerale ? "bubble.left.and.bubble.right" : (c.archiviata == nil ? "play.rectangle" : "archivebox"))
                    .frame(width: 24).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.titolo).font(.subheadline.weight(nuovi > 0 ? .bold : .medium)).lineLimit(1)
                    Text(ultimo.map { $0.attivita?.titolo ?? ($0.text.isEmpty ? "Foto o video" : $0.fromUser ? $0.text : Accenti.mostra($0.text)) } ?? "Ancora niente")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                if chat.corrente?.conversazione == c.id { ProgressView().controlSize(.small) }
                else if nuovi > 0 { Text("\(nuovi)").font(.caption2.bold()).padding(.horizontal, 7).padding(.vertical, 3).background(Color.accentColor.opacity(0.35), in: Capsule()) }
            }
            .padding(10)
            .background(c.id == chat.aperta ? Color.white.opacity(0.1) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func chiudi() { withAnimation { aperto = false } }
}

/// Conversazione di un canale ancora senza messaggi.
struct ChatVuota: View {
    let titolo: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "play.rectangle").font(.largeTitle).foregroundStyle(.secondary)
            Text(titolo).font(.headline)
            Text("Quello che chiedi qui vale per questo canale: \"fai uno Short\", \"organizza la settimana\", \"pubblica\".")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.top, 60).padding(.horizontal, 24)
    }
}

/// I messaggi che aspettano, sopra il campo di testo: si tolgono con la x, si toccano per riscriverli.
struct CodaMessaggi: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    let modifica: (String) -> Void

    private var mia: [InAttesa] { chat.coda.filter { $0.conversazione == chat.aperta } }
    private var ferma: Bool { chat.codaInPausa && mia.contains { $0.dopoPausa != true } }
    private var motivo: String {
        if ferma { return "In pausa" }
        if let b = store.busy { return "Aspettano: \(b)" }
        if let c = chat.corrente, c.conversazione != chat.aperta { return "Aspettano: rispondo in \"\(chat.conversazione(c.conversazione)?.titolo ?? "un'altra chat")\"" }
        if store.autopilotRunning { return "Aspettano l'autopilota" }
        return "In attesa"
    }

    var body: some View {
        if !mia.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(motivo, systemImage: ferma ? "pause.circle" : "clock").font(.caption.bold()).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    if ferma { Button("Riprendi") { chat.riprendiCoda() }.font(.caption.bold()) }
                }
                ForEach(mia.prefix(4)) { x in
                    HStack(spacing: 8) {
                        if x.media != nil { Image(systemName: "photo").font(.caption) }
                        Button {
                            guard x.media == nil, x.azione == nil, x.tasto == nil else { return }
                            chat.togli(x.id)
                            modifica(x.testo)
                        } label: { Text(x.testo.isEmpty ? "Foto o video" : x.testo).font(.footnote).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading) }
                            .buttonStyle(.plain)
                        Button { chat.togli(x.id) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                            .buttonStyle(.plain).accessibilityLabel("Togli dalla coda")
                    }
                }
                if mia.count > 4 { Text("e altri \(mia.count - 4)").font(.caption2).foregroundStyle(.secondary) }
            }
            .padding(10)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 12).padding(.bottom, 6)
        }
    }
}
