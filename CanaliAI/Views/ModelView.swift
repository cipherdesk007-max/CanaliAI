import SwiftUI

/// Striscia in cima alla chat finche' i modelli non sono sul telefono: una sola per tutti, con un tasto solo.
struct ModelBanner: View {
    @EnvironmentObject private var store: AppStore        // si aggiorna se cambia il motore
    @AppStorage(MLXEngine.chiaveScelta) private var scelta = ""
    @AppStorage(ScaricoTutto.chiaveDopo) private var dopo = false
    @ObservedObject private var tutto = ScaricoTutto.shared

    var body: some View {
        if store.engineKind == .mlx, !ScaricaTutto.finito(tutto.voci), !dopo || tutto.voluto || tutto.attivo {
            VStack(alignment: .leading, spacing: 8) { ScaricaTuttoRighe(rimanda: { dopo = true }) }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal).padding(.top, 6)
        }
    }
}

/// La stessa cosa in Impostazioni, per chi ha detto "Piu' tardi".
struct ScaricaTuttoSection: View {
    @ObservedObject private var tutto = ScaricoTutto.shared
    var body: some View {
        if !ScaricaTutto.finito(tutto.voci) { Section { ScaricaTuttoRighe() } footer: { Text("Un tasto per tutto quello che serve ai video. Qui sotto trovi le parti una per una.") } }
    }
}

/// Un totale, un avanzamento, un tasto. Che cosa si dice e quando: Store/ScaricaTutto.swift.
private struct ScaricaTuttoRighe: View {
    @ObservedObject private var tutto = ScaricoTutto.shared
    var rimanda: (() -> Void)?
    @State private var chiediCellulare = false

    var body: some View {
        let v = tutto.voci, fermo = v.first { !$0.pronto && $0.fermo != nil }?.fermo
        Label("Preparo l'AI del telefono", systemImage: "arrow.down.circle").font(.subheadline.weight(.semibold))
        if tutto.attivo || tutto.voluto && fermo == nil {
            Text(ScaricaTutto.adesso(v) ?? "Controllo spazio e rete…").font(.caption)
            avanzamento
            HStack {
                Text(ScaricaTutto.avanzamento(v, alSecondo: tutto.alSecondo)).font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Pausa") { tutto.pausa() }.font(.caption).buttonStyle(.borderless)
            }
            Text("Tieni l'app aperta. Se esci si ferma, e quando torni riprende da qui.").font(.caption2).foregroundStyle(.secondary)
            // il primo pezzo parte da solo: gli altri aspettano il tasto
            if !tutto.voluto, v.filter({ !$0.pronto }).count > 1 {
                if let d = ScaricaTutto.daLiberare(v, libero: tutto.libero) { Text("Per scaricare anche il resto libera almeno \(ScaricaTutto.gbInSu(d)).").font(.caption).foregroundStyle(.orange) }
                scarica(ScaricaTutto.tasto(v))
            }
        } else if let fermo {
            avanzamento
            Text(fermo).font(.caption).foregroundStyle(.orange)
            if let d = ScaricaTutto.daLiberare(v, libero: tutto.libero) { Text("Per finire tutto libera almeno \(ScaricaTutto.gbInSu(d)).").font(.caption).foregroundStyle(.orange) }
            scarica("Riprova adesso")
            HStack {
                Button("Usa anche la rete cellulare") { chiediCellulare = true }.font(.caption).buttonStyle(.borderless)
                    .confirmationDialog("Usare la rete cellulare?", isPresented: $chiediCellulare, titleVisibility: .visible) {
                        Button("Scarica con la rete cellulare") { tutto.avvia(ancheCellulare: true) }
                        Button("Aspetto il Wi-Fi", role: .cancel) {}
                    } message: { Text("Consuma fino a \(ScaricaTutto.gb(ScaricaTutto.restano(v))) del tuo traffico dati.") }
                Spacer()
                if tutto.voluto { Button("Pausa") { tutto.pausa() }.font(.caption).buttonStyle(.borderless) } else { piuTardi }
            }
        } else {
            let poco = ScaricaTutto.daLiberare(v, libero: tutto.libero) != nil
            Text(ScaricaTutto.avviso(v, libero: tutto.libero)).font(.caption).foregroundStyle(poco ? Color.orange : .secondary)
            HStack {
                scarica(poco ? "Ho liberato spazio, riprova" : ScaricaTutto.tasto(v))
                Spacer()
                piuTardi
            }
        }
    }
    private var avanzamento: some View { ProgressView(value: min(1, Double(ScaricaTutto.fatti(tutto.voci)) / Double(max(1, ScaricaTutto.totale(tutto.voci))))) }
    private func scarica(_ t: String) -> some View {
        Button { tutto.avvia(ancheCellulare: false) } label: { Label(t, systemImage: "arrow.down.circle") }.font(.callout).buttonStyle(.borderless)
    }
    @ViewBuilder private var piuTardi: some View {
        if let rimanda { Button("Piu' tardi", action: rimanda).font(.caption).buttonStyle(.borderless).foregroundStyle(.secondary).accessibilityHint("Li ritrovi in Impostazioni, Intelligenza artificiale") }
    }
}

/// Stato del download del modello base, con i pulsanti giusti per ogni caso.
struct BaseModelRows: View {
    @ObservedObject private var base = BaseModel.shared
    @State private var chiediCellulare = false

    var body: some View {
        Group {
            // con un modello nostro dentro l'app quello base serve solo a chi lo vuole
            if let m = ModelloIncluso.attivo, m.tipo == .specializzato { LabeledContent(m.nome, value: "dentro l'app, funziona senza rete") }
            switch base.fase {
            case .pronto:
                LabeledContent("Modello base", value: ModelloIncluso.base(.q2b) ? "dentro l'app, funziona senza rete" : "pronto, funziona senza rete")
            case .manca, .pausa:
                Text(base.fatti > 0 ? "Download in pausa: \(quanto)." : "Il modello base (Qwen3.5 2B, 1,7 GB) non e' ancora sul telefono.")
                    .font(.caption).foregroundStyle(.secondary)
                scarica(base.fatti > 0 ? "Riprendi il download" : "Scarica il modello base (1,7 GB)")
            case .cerco:
                HStack { ProgressView(); Text("Controllo spazio e rete…").font(.caption) }
            case .scarico:
                ProgressView(value: base.progresso)
                HStack {
                    Text(quanto + manca).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Pausa") { base.pausa() }.font(.caption).buttonStyle(.borderless)
                }
            case .controllo:
                HStack { ProgressView(); Text("Controllo che i file siano arrivati bene…").font(.caption) }
            case .attesa(let m):
                ProgressView(value: base.progresso)
                Text(m).font(.caption).foregroundStyle(.orange)
                scarica("Riprova adesso")
                Button("Scarica anche con la rete cellulare") { chiediCellulare = true }.font(.caption).buttonStyle(.borderless)
                    // sul pulsante, non sul Group: li' ogni vista ne avrebbe uno suo e si aprirebbero insieme
                    .confirmationDialog("Usare la rete cellulare?", isPresented: $chiediCellulare, titleVisibility: .visible) {
                        Button("Scarica con la rete cellulare") { base.avvia(ancheCellulare: true) }
                        Button("Aspetto il Wi-Fi", role: .cancel) {}
                    } message: { Text("Il modello consuma fino a 1,7 GB del tuo traffico dati.") }
            case .errore(let m):
                Text(m).font(.caption).foregroundStyle(.red)
                scarica("Riprova")
            }
        }
    }

    private func scarica(_ t: String) -> some View {
        Button { base.avvia(ancheCellulare: false) } label: { Label(t, systemImage: "arrow.down.circle") }
            .buttonStyle(.borderless)
    }

    private var quanto: String { String(format: "%.2f di %.2f GB", Double(base.fatti) / 1e9, Double(BaseModel.totale) / 1e9) }
    private var manca: String {
        guard base.velocita > 50_000 else { return "" }
        let min = Double(BaseModel.totale - base.fatti) / base.velocita / 60
        return min < 1.5 ? " · circa un minuto" : " · circa \(Int(min.rounded())) minuti"
    }
}

/// Impostazioni > Intelligenza artificiale: modello base, cosa ha imparato, tornare indietro.
struct ModelSection: View {
    @ObservedObject private var base = BaseModel.shared
    @ObservedObject private var usb = USBLink.shared
    @AppStorage(MLXEngine.chiaveScelta) private var scelta = ""
    @AppStorage(ModelloIncluso.chiaveSpento) private var inclusoSpento = false

    var body: some View {
        Section {
            LabeledContent("AI in uso", value: inUso)
            BaseModelRows()
            if let m = ModelloIncluso.presente, m.tipo == .specializzato, Livelli.scaricato(m.livello) {
                Toggle("Usa il modello base al posto di \(m.nome)", isOn: $inclusoSpento)
                    .onChange(of: inclusoSpento) { Task { await MLXEngine.shared.unload() }; usb.cambiato() }
                Text("Quello che il Mac ha insegnato al modello base vale solo per lui.").font(.caption).foregroundStyle(.secondary)
            }
            if let e = AdapterStore.errore { Label(e, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
        } header: { Text("Intelligenza artificiale") } footer: {
            Text("Gira tutta sull'iPhone. Il modello base si scarica una volta; quello che impara dai tuoi video e' un file piccolo (30 MB) che il Mac aggiorna col cavo.")
        }
        if case .importato(_)? = MLXEngine.scelta() { EmptyView() } else {
            Section {
                ForEach(usb.adattatori) { a in riga(a) }
                if usb.adattatori.isEmpty { Text("Ancora niente: uso il modello base con le istruzioni.").foregroundStyle(.secondary) }
            } header: { Text("Cosa ha imparato") } footer: {
                Text(!usb.adattatori.isEmpty && !Livelli.attuale.impara
                     ? "Adesso scrive \(Livelli.attuale.nome), che non puo' usare questi addestramenti: valgono solo per il modello indicato."
                     : "Uso sempre il piu' recente. Se dopo un addestramento i video ti piacciono meno, tocca \"Torna a quello di prima\".")
            }
        }
        if !importati.isEmpty {
            Section {
                Picker("Modello", selection: $scelta) {
                    Text("Automatico (consigliato)").tag("")
                    ForEach(importati, id: \.self) { Text($0).tag("local:" + $0) }
                }
                .onChange(of: scelta) { base.riprendi() }     // tornando su Automatico il modello base serve
            } header: { Text("Modelli importati") } footer: {
                Text("Un modello importato intero sa solo scrivere: non guarda foto e video e non riceve gli aggiornamenti del Mac. In automatico si usa solo finche' manca il modello base.")
            }
        }
    }

    private var importati: [String] { MLXEngine.localModels() }

    private var inUso: String {
        switch MLXEngine.scelta() {
        case nil: return "nessuna"
        case .importato(let n)?: return n
        case .base?: return Livelli.nome(Livelli.attuale) + (AdapterStore.daUsare().map { " addestrato il \(AdapterStore.leggibile($0.versione))" } ?? " di base")
        }
    }

    @ViewBuilder private func riga(_ a: Adapter) -> some View {
        let motivo = AdapterStore.esclusi[a.chiave]
        let attuale = AdapterStore.daUsare()?.chiave == a.chiave
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Addestrato il \(AdapterStore.leggibile(a.versione))")
                Spacer()
                if attuale { Text("in uso").font(.caption.bold()).foregroundStyle(.green) }
            }
            Text([a.livello.map { "per il \($0.rawValue)" } ?? "per un altro modello", a.esempi.map { "\($0) esempi" }, "arrivato dal Mac o importato", motivo].compactMap { $0 }.joined(separator: " · "))
                .font(.caption).foregroundStyle(motivo == nil ? Color.secondary : Color.orange)
            if attuale {
                Button(altriBuoni(a) ? "Torna a quello di prima" : "Usa il modello base") {
                    AdapterStore.escludi(a, motivo: AdapterStore.toltoDaTe)
                    usb.cambiato()
                }.font(.caption).buttonStyle(.borderless)
            } else if motivo != nil {
                Button("Riusa questo") { AdapterStore.rimetti(a); usb.cambiato() }.font(.caption).buttonStyle(.borderless)
            }
        }
    }

    private func altriBuoni(_ a: Adapter) -> Bool {
        let no = AdapterStore.esclusi
        return usb.adattatori.contains { $0.livello == a.livello && $0.nostro == a.nostro && $0.chiave != a.chiave && no[$0.chiave] == nil }
    }
}
