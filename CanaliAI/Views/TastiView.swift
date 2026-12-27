import SwiftUI

/// I tasti di una domanda, dentro il suo messaggio. Non dipendono da quello che stai scrivendo, dagli allegati o da un lavoro in corso:
/// si spengono solo quando la domanda e' chiusa, e la tua scelta resta segnata.
struct TastiMessaggio: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    let message: ChatMessage
    let tasti: TastiChat
    @State private var apre = false

    private var inCoda: Bool { chat.coda.contains { $0.tasto == message.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Righe(spazio: 8) { ForEach(Array(tasti.voci.enumerated()), id: \.offset) { n, v in tasto(n, v) } }
            if inCoda {
                Label(chat.codaInPausa ? "In coda, ferma: tocca Riprendi" : "In coda: lo faccio appena finisco", systemImage: "clock").font(.caption).foregroundStyle(.secondary)
            } else if tasti.tipo != .scheda, tasti.scelta == "" || tasti.scelta == nil && !tasti.voci.contains(where: { chat.attivo($0, message) }) {
                Text("Questa domanda e' chiusa.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .sheet(isPresented: $apre) {
            if let p = message.projectId {
                NavigationStack {
                    EditorView(projectId: p)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { apre = false } } }
                }
            }
        }
    }

    private func tasto(_ n: Int, _ v: TastiChat.Voce) -> some View {
        let scelto = tasti.scelta == v.testo, attivo = chat.attivo(v, message)
        return Button {
            if v.frase == TastiChat.apri { apre = true } else { chat.tocca(message.id, n, store: store) }
        } label: {
            HStack(spacing: 6) {
                if scelto { Image(systemName: "checkmark") }
                Text(v.testo).multilineTextAlignment(.leading)
            }
            .font(.footnote.weight(scelto || attivo ? .semibold : .regular))
            .padding(.horizontal, 14).padding(.vertical, 11)
            .background(scelto ? Color.green.opacity(0.25) : attivo ? Color.accentColor.opacity(0.22) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!attivo)
        .opacity(attivo || scelto ? 1 : 0.45)
        .accessibilityIdentifier("tasto-\(v.testo)")
        .accessibilityValue(scelto ? "Scelto" : "")
    }
}

/// Uno accanto all'altro, a capo quando non ci stanno piu'.
private struct Righe: Layout {
    var spazio: CGFloat

    private func disponi(_ larghezza: CGFloat, _ s: Subviews) -> (posti: [CGRect], misura: CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, alta: CGFloat = 0, posti: [CGRect] = [], piena: CGFloat = 0
        for v in s {
            let ideale = v.sizeThatFits(.unspecified)
            let m = ideale.width <= larghezza ? ideale : v.sizeThatFits(.init(width: larghezza, height: nil))
            if x > 0, x + m.width > larghezza { x = 0; y += alta + spazio; alta = 0 }
            posti.append(CGRect(x: x, y: y, width: min(m.width, larghezza), height: m.height))
            x += m.width + spazio; alta = max(alta, m.height); piena = max(piena, x - spazio)
        }
        return (posti, CGSize(width: min(piena, larghezza), height: y + alta))
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { disponi(proposal.width ?? 340, subviews).misura }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, disponi(b.width, subviews).posti) {
            v.place(at: CGPoint(x: b.minX + p.minX, y: b.minY + p.minY), proposal: .init(width: p.width, height: p.height))
        }
    }
}
