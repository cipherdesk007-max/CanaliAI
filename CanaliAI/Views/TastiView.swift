import SwiftUI

/// I tasti di una domanda, dentro il suo messaggio. Non dipendono da quello che stai scrivendo, dagli allegati o da un lavoro in corso:
/// si spengono solo quando la domanda e' chiusa, e la tua scelta resta segnata.
struct TastiMessaggio: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var chat = ChatStore.shared
    let message: ChatMessage
    let tasti: TastiChat
    @State private var apre = false
    @State private var guarda = false

    private var inCoda: Bool { chat.coda.contains { $0.tasto == message.id } }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if tasti.tipo == .scheda { scheda } else { Righe(spazio: 8) { ForEach(Array(tasti.voci.enumerated()), id: \.offset) { n, v in tasto(n, v) } } }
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

    /// Sotto la carta di un video: guardarlo, cambiarlo, farlo. La voce si sente dentro l'anteprima.
    private var scheda: some View {
        let p = store.projects.first { $0.id == message.projectId }, fallo = tasti.voci.firstIndex { $0.frase == TastiChat.fallo }
        return HStack(spacing: 8) {
            if p?.giro == true, p?.fatto != true { grande("Anteprima", "play.fill") { guarda = true } }
            if p != nil { grande("Modifica", "slider.horizontal.3") { apre = true } }
            if let fallo, p?.fatto != true {
                let v = tasti.voci[fallo], attivo = chat.attivo(v, message)
                Button { chat.tocca(message.id, fallo, store: store) } label: { Self.etichetta(tasti.scelta == v.testo ? "In corso" : v.testo, "film", forte: attivo) }
                    .buttonStyle(.plain).disabled(!attivo).opacity(attivo ? 1 : 0.5)
                    .accessibilityIdentifier("tasto-\(v.testo)").accessibilityLabel(v.testo).accessibilityValue(tasti.scelta == v.testo ? "Scelto" : "")
            }
        }
        .sheet(isPresented: $guarda) {
            if let id = message.projectId {
                AnteprimaVideoView(projectId: id, fallo: fallo.flatMap { n in chat.attivo(tasti.voci[n], message) ? { chat.tocca(message.id, n, store: store) } : nil }).environmentObject(store)
            }
        }
    }
    private func grande(_ t: String, _ icona: String, _ fai: @escaping () -> Void) -> some View {
        Button(action: fai) { Self.etichetta(t, icona, forte: false) }.buttonStyle(.plain).accessibilityIdentifier("tasto-\(t)")
    }
    private static func etichetta(_ t: String, _ icona: String, forte: Bool) -> some View {
        Label(t, systemImage: icona).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(forte ? Color.black : Color.primary)
            .background(forte ? Color.accentColor : Color.accentColor.opacity(0.22), in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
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
