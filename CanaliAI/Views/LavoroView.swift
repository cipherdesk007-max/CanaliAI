import SwiftUI

/// La scheda viva di un lavoro su YouTube: cosa fara', a che punto e', cosa ha risposto davvero YouTube.
struct SchedaLavoro: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var lavori = LavoriStore.shared
    let id: UUID
    @Binding var browser: BrowserLink?

    var body: some View { if let l = lavori.lavoro(id) { contenuto(l) } }

    private func contenuto(_ l: LavoroYT) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icona(l)).foregroundStyle(colore(l))
                Text(l.titolo).font(.footnote.bold())
                Spacer(minLength: 0)
                Text(stato(l)).font(.caption2).foregroundStyle(.secondary)
            }
            if let n = l.nuovo, n.foto != nil || n.copertina != nil {
                HStack(spacing: 8) {
                    if let f = n.foto { immagine(f).frame(width: 64, height: 64).clipShape(Circle()) }
                    if let f = n.copertina { immagine(f).frame(maxWidth: .infinity).frame(height: 64).clipShape(RoundedRectangle(cornerRadius: 8)) }
                }
            }
            ForEach(Array(l.righe.enumerated()), id: \.offset) { Text($0.element).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
            ForEach(Array(l.righeScaletta.enumerated()), id: \.offset) { Text($0.element).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
            ForEach(l.voci.prefix(12)) { voce($0) }
            if l.voci.count > 12 { DisclosureGroup("Altre \(l.voci.count - 12)") { ForEach(l.voci.dropFirst(12)) { voce($0) } }.font(.caption) }
            if let a = l.adesso {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(a).font(.caption).lineLimit(2) }
                if !l.voci.isEmpty { ProgressView(value: Double(l.fatte), total: Double(l.voci.count)) }
                if l.conAPI, l.stato == .inCorso { Text("Lavoro con l'API ufficiale, non cliccando: per questo non vedi la freccia.").font(.caption2).foregroundStyle(.secondary) }
            }
            tasti(l)
        }
        .padding(10)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .contain)
    }

    private func voce(_ v: LavoroYT.Voce) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: ["daFare": "circle", "fatta": "checkmark.circle.fill", "saltata": "minus.circle", "fallita": "exclamationmark.triangle.fill"][v.stato.rawValue] ?? "circle")
                .foregroundStyle(v.stato == .fatta ? Color.green : v.stato == .fallita ? Color.orange : Color.secondary).font(.caption)
            VStack(alignment: .leading, spacing: 2) {
                Text(v.testo).font(.caption)
                if let n = v.nota { Text(n).font(.caption2).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if let f = v.file { ShareLink(item: store.docs.appendingPathComponent(f)) { Image(systemName: "square.and.arrow.up").font(.caption) }.accessibilityLabel("Salva o condividi il file") }
        }
    }

    @ViewBuilder private func tasti(_ l: LavoroYT) -> some View {
        HStack(spacing: 10) {
            switch l.stato {
            case .proposto where l.nuovo == nil || l.nuovo?.passo == .riassunto:
                if l.adesso == nil {
                    if l.daGuardare { Button("Guardalo con me") { lavori.tastoGuarda(id, store: store) }.buttonStyle(.bordered) }
                    if !lavori.temaManca(id) { Button("Conferma") { lavori.accoda(id) }.buttonStyle(.borderedProminent) }
                }
                Button("Annulla") { lavori.annulla(id) }.buttonStyle(.bordered)
            case .aspettaTe:
                if l.nuovo == nil || [.crea, .collega].contains(l.nuovo?.passo) {
                    Button("Apri la guida") { lavori.apriGuida(id) }.buttonStyle(.borderedProminent)
                    Button("Fatto") { lavori.tastoFatto(id) }.buttonStyle(.bordered)
                } else if l.nuovo?.passo == .applica { Button("Metti online") { lavori.accoda(id) }.buttonStyle(.borderedProminent) }
            case .fermato:
                Button("Riprendi") { lavori.accoda(id) }.buttonStyle(.borderedProminent)
                Button("Annulla") { lavori.annulla(id) }.buttonStyle(.bordered)
            default: EmptyView()
            }
            if let s = l.link, let u = URL(string: s), l.stato != .inCorso { Button(s.contains("studio.") ? "Apri in Studio" : "Apri su YouTube") { browser = BrowserLink(url: u) }.buttonStyle(.bordered) }
        }
        .font(.caption).controlSize(.small)
    }

    private func immagine(_ f: String) -> some View {
        Group { if let i = UIImage(contentsOfFile: store.docs.appendingPathComponent(f).path) { Image(uiImage: i).resizable().scaledToFill() } else { Color.white.opacity(0.1) } }
    }
    private func icona(_ l: LavoroYT) -> String {
        switch l.tipo { case .rifai: "arrow.triangle.2.circlepath"; case .canale: "person.crop.circle.badge.plus"; case .copertine: "photo.artframe"; case .lingue: "character.bubble"; case .audio: "waveform" }
    }
    private func colore(_ l: LavoroYT) -> Color { l.stato == .fatto ? .green : l.stato == .fermato ? .orange : l.stato == .annullato ? .secondary : .accentColor }
    private func stato(_ l: LavoroYT) -> String {
        switch l.stato { case .proposto: "da confermare"; case .inCorso: "in corso"; case .aspettaTe: "tocca a te"; case .fatto: "fatto"; case .fermato: "fermo"; case .annullato: "annullato" }
    }
}

/// La guida per le cose che Google lascia fare solo al proprietario: sopra il passo di adesso, sotto la pagina vera.
/// L'app non tocca e non legge quella pagina (Safari non lo permette): dice cosa cercare, il dito e' dell'utente.
struct GuidaPassi: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var lavori = LavoriStore.shared
    @Environment(\.openURL) private var apri
    @Environment(\.dismiss) private var chiudi
    let guida: LavoriStore.GuidaAperta
    @State private var n = 0
    @State private var pagina: URL?
    @State private var copiato = false

    var body: some View {
        let passi = lavori.passi(guida)
        VStack(spacing: 0) {
            if passi.indices.contains(n) {
                let p = passi[n]
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("\(n + 1) di \(passi.count)").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Chiudi") { chiudi() }.font(.caption)
                    }
                    Text(p.titolo).font(.headline)
                    Text(p.spiega).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if let c = p.copia {
                        HStack {
                            Text(c).font(.callout.bold()).lineLimit(2).textSelection(.enabled)
                            Spacer()
                            Button(copiato ? "Copiato" : "Copia") { UIPasteboard.general.string = c; copiato = true }.buttonStyle(.bordered)
                        }
                    }
                    if let f = p.file { ShareLink(item: store.docs.appendingPathComponent(f)) { Label("Salva o condividi", systemImage: "square.and.arrow.up") }.buttonStyle(.bordered) }
                    HStack {
                        Button("Indietro") { vai(n - 1, passi) }.disabled(n == 0)
                        Spacer()
                        if let u = p.pagina.flatMap(URL.init(string:)) { Button("Apri in Safari") { apri(u) } }
                        Spacer()
                        if n + 1 < passi.count { Button("Avanti") { vai(n + 1, passi) }.buttonStyle(.borderedProminent) }
                        else { Button("Fatto") { chiudi(); lavori.tastoFatto(guida.lavoro) }.buttonStyle(.borderedProminent) }
                    }
                    .font(.callout)
                }
                .padding(14)
                .background(.bar)
            }
            if let u = pagina { WebBrowser(url: u).id(u) }
            else { Spacer(); Text("La pagina di YouTube si apre qui sotto quando serve.").font(.footnote).foregroundStyle(.secondary); Spacer() }
        }
        .onAppear { vai(0, passi) }
    }

    private func vai(_ i: Int, _ passi: [GuidaPasso]) {
        guard passi.indices.contains(i) else { return }
        n = i
        copiato = false
        if let u = passi[i].pagina.flatMap(URL.init(string:)) { pagina = u }   // gli altri passi restano sulla pagina aperta
    }
}

extension View {
    /// Mostra la guida quando un lavoro aspetta l'utente.
    func guidaLavori() -> some View { modifier(GuidaLavori()) }
}
private struct GuidaLavori: ViewModifier {
    @ObservedObject private var lavori = LavoriStore.shared
    func body(content: Content) -> some View { content.sheet(item: $lavori.guida) { GuidaPassi(guida: $0) } }
}
