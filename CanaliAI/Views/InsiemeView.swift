import SwiftUI

/// Chi sta facendo cosa, e quanto manca. Sta in "Aiuto dal Mac" e, finche' c'e' qualcosa in coda, dove lo si vuole con `InsiemeRiquadro()`.
struct InsiemeRighe: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var s = Insieme.shared

    var body: some View {
        chi("Telefono", s.telefono, "iphone")
        chi("Mac", s.mac, "desktopcomputer")
        ForEach(s.coda) { v in
            VStack(alignment: .leading, spacing: 4) {
                Text(v.titolo).lineLimit(1)
                Text(v.frase).font(.caption).foregroundStyle(.secondary)
                if v.fatto > 0, v.fatto < 1 { ProgressView(value: v.fatto) }
                if v.fermo { Button("Riprendi") { s.riprendi(v.id, store) }.font(.caption).disabled(!store.libero) }
            }
            .swipeActions { if v.id != ProvaUguali.id { Button("Togli", role: .destructive) { s.togliAMano(v.id, store) } } }
        }
        if let e = s.uguali {
            Text(e.ok ? "Telefono e Mac disegnano uguale: ogni video se lo dividono, un atto a testa." : "Ogni video lo disegna una macchina sola: \(e.perche ?? "le immagini non sono uguali").").font(.caption).foregroundStyle(.secondary)
            if !e.ok { Button("Rifai la prova delle immagini") { s.rifaiProva() }.font(.caption) }
        }
    }
    private func chi(_ nome: String, _ cosa: String, _ icona: String) -> some View {
        Label { VStack(alignment: .leading, spacing: 2) { Text(nome).font(.footnote.bold()); Text(cosa).font(.caption).foregroundStyle(.secondary) } } icon: { Image(systemName: icona) }
            .accessibilityElement(children: .combine)
    }
}

/// Lo stesso, in una sezione che compare solo quando c'e' un video in lavorazione o in attesa.
struct InsiemeRiquadro: View {
    @ObservedObject private var s = Insieme.shared
    var body: some View { if !s.coda.isEmpty { Section("Video in lavorazione") { InsiemeRighe() } } }
}
