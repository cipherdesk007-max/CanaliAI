import SwiftUI

/// Striscia in cima alla chat: mentre il Mac addestra si vede sempre, con fase e tempo che manca.
struct USBBanner: View {
    @ObservedObject private var usb = USBLink.shared

    var body: some View {
        Group {
            if usb.active, let s = usb.state {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "cable.connector").foregroundStyle(.tint)
                        Text("Il Mac \(s.nomeFase)").font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(usb.vistoTesto).font(.caption2).foregroundStyle(.secondary)
                    }
                    USBProgress(state: s)
                    if !usb.collegato {
                        Text("Col cavo staccato qui non arrivano novità, ma il Mac continua.").font(.caption2).foregroundStyle(.orange)
                    }
                }
                .padding(10)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal).padding(.top, 6)
            } else if usb.waiting {
                Label(usb.collegato ? "Il Mac sta per iniziare…" : "Collega l'iPhone al Mac col cavo: l'addestramento parte da solo",
                      systemImage: "cable.connector")
                    .font(.caption).foregroundStyle(.orange).padding(.top, 6)
            }
        }
    }
}

/// Barra, tempo che manca e dettaglio scritto dal Mac.
private struct USBProgress: View {
    let state: USBState

    var body: some View {
        if let p = state.progresso, state.alLavoro { ProgressView(value: p) }
        if let m = state.mancanoMin, state.alLavoro, m > 0 {
            Text(m < 1.5 ? "Manca circa un minuto" : m < 90 ? "Mancano circa \(Int(m.rounded())) minuti"
                 : String(format: "Mancano circa %.1f ore", m / 60).replacingOccurrences(of: ".", with: ",")).font(.caption)
        }
        if let d = state.dettaglio, !d.isEmpty { Text(d).font(.caption).foregroundStyle(.secondary).lineLimit(3) }
    }
}

/// Il cavo col Mac e, quando l'addestramento e' acceso (AddestramentoMac), i tasti per chiederlo.
struct USBSection: View {
    @ObservedObject private var usb = USBLink.shared
    @State private var chiediDaZero = false

    var body: some View {
        Section {
            HStack {
                Image(systemName: "cable.connector")
                    .foregroundStyle(usb.collegato ? Color.green : Color.secondary)
                Text(usb.collegato ? "Mac collegato col cavo" : "Mac non collegato")
                Spacer()
                if !usb.collegato, usb.visto != nil { Text(usb.vistoTesto).font(.caption).foregroundStyle(.secondary) }
            }
            if let s = usb.state {
                LabeledContent("Il Mac", value: s.nomeFase)
                USBProgress(state: s)
                if let n = s.nuovi, n > 0 { LabeledContent("Esempi nuovi da imparare", value: "\(n)") }
                if let e = s.esempi { LabeledContent("Esempi imparati finora", value: "\(e)") }
                if let e = s.esame { LabeledContent("Ultimo esame (solo formato)", value: e) }
            }
            if usb.waiting {
                Label(usb.collegato ? "Richiesta inviata: il Mac sta per iniziare." : "Richiesta pronta: collega l'iPhone al Mac col cavo e sbloccalo.",
                      systemImage: "hourglass").foregroundStyle(.orange)
                Button("Annulla la richiesta", role: .destructive) { usb.annulla() }
            } else if AddestramentoMac.acceso {
                Button { usb.request(full: false) } label: { Label("Addestra col cavo", systemImage: "graduationcap") }
                    .disabled(usb.active)
                Button { chiediDaZero = true } label: { Label("Riaddestra da zero", systemImage: "arrow.counterclockwise") }
                    .disabled(usb.active)
            }
        } header: { Text("Col cavo USB") } footer: {
            Text(!AddestramentoMac.acceso ? "Sul Mac apri il programma YT Manager AI (sulla Scrivania l'icona si chiama CanaliAI PC), poi basta il cavo.\n\n" + AddestramentoMac.spento
                 : "Sul Mac apri il programma YT Manager AI (sulla Scrivania l'icona si chiama CanaliAI PC), poi basta il cavo: il Mac legge i video andati meglio e le risposte con il pollice in su, impara solo da quelli e rimette qui il risultato. Per cominciare gli servono almeno 30 esempi tuoi, e sa addestrare solo il modello 2B: se scrive un altro modello, o gli esempi sono pochi, qui sopra dice cosa manca. Mentre addestra puoi staccare il telefono; ricollegalo per ricevere il modello.")
        }
        .confirmationDialog("Riaddestrare da zero?", isPresented: $chiediDaZero, titleVisibility: .visible) {
            Button("Riaddestra da zero") { usb.request(full: true) }
            Button("Annulla", role: .cancel) {}
        } message: { Text("Il Mac ripassa tutti gli esempi, non solo quelli nuovi: ci mette molto di più. Di solito non serve.") }
    }
}
