import SwiftUI

/// Striscia in cima alla chat finche' i modelli non sono sul telefono.
struct ModelBanner: View {
    @EnvironmentObject private var store: AppStore        // si aggiorna se cambia il motore
    @AppStorage(MLXEngine.chiaveScelta) private var scelta = ""
    @ObservedObject private var base = BaseModel.shared

    var body: some View {
        // solo se il modello base serve; in pausa con un modello importato che gia' funziona non serve insistere
        if base.fase != .pronto && store.engineKind == .mlx && base.serve && !(base.fase == .pausa && MLXEngine.scelta() != nil) {
            VStack(alignment: .leading, spacing: 6) {
                Label("Preparo l'AI del telefono (una volta sola)", systemImage: "arrow.down.circle").font(.subheadline.weight(.semibold))
                BaseModelRows(compatto: true)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal).padding(.top, 6)
        }
        if store.engineKind == .mlx, EngineKind.available.contains(.mlx), BaseModel.importatoAMano == nil { ModelliBanner() }
    }
}

/// Quelli che servono per fare i video e non ci sono ancora: un tocco, col peso scritto e l'avanzamento. Si puo' rimandare: restano in Impostazioni.
private struct ModelliBanner: View {
    @ObservedObject private var testo = BigModel.tutti[.q4b]!   // tutti contiene ogni ModelTier.grandi
    @ObservedObject private var disegno = ScaricoPittore.shared
    @ObservedObject private var centro = PerformanceCenter.shared
    @AppStorage("modelliPiuTardi") private var dopo = false
    @AppStorage(Livelli.chiaveScelta) private var scelta = ""

    private var pesoTesto: Int64 { BigModel.totale(.q4b) }
    /// Il 4B si offre solo se questo telefono lo regge e non hai scelto tu il 2B.
    private var serveTesto: Bool {
        guard testo.fase != .pronto, !BigModel.pronto(.q4b) else { return false }
        if testo.attivo || testo.fatti > 0 { return true }
        let liberi = Livelli.liberiOra + (Livelli.caricato.map(Livelli.pesiTesto) ?? 0)
        return scelta != ModelTier.q2b.rawValue && Livelli.inPausa == nil && ModelloIncluso.attivo?.tipo != .specializzato
            && Livelli.liberiOra > 0 && liberi >= BudgetMemoria.calcola(.q4b, regime: Livelli.regime, adattatore: 0).minimo
    }
    private var serveDisegno: Bool { disegno.fase != .pronto }
    private var lavora: Bool { testo.attivo || disegno.attivo }

    var body: some View {
        let t = serveTesto && (!dopo || testo.attivo), d = serveDisegno && (!dopo || disegno.attivo)
        if t || d {
            VStack(alignment: .leading, spacing: 8) {
                if t { RigaModello(nome: "L'AI che scrive i video", totale: pesoTesto, fatti: testo.fatti, fase: testo.fase, avvia: { testo.avvia(ancheCellulare: false) }, pausa: { testo.pausa() }) }
                if d { RigaModello(nome: "L'AI che disegna gli oggetti", totale: PittoreModello.byteTotali, fatti: disegno.fatti, fase: disegno.fase, avvia: { disegno.avvia(ancheCellulare: false) }, pausa: { disegno.pausa() }) }
                if !lavora { Button("Piu' tardi (li trovi in Impostazioni)") { dopo = true }.font(.caption).buttonStyle(.borderless).foregroundStyle(.secondary) }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal).padding(.top, 6)
        }
    }
}

/// Un modello da scaricare in due righe: come si chiama, quanto pesa, a che punto e' e il tasto giusto.
private struct RigaModello: View {
    let nome: String, totale: Int64, fatti: Int64, fase: BaseModel.Fase
    let avvia: () -> Void, pausa: () -> Void
    private var quanto: String { "\(PittoreModello.gb(fatti)) di \(PittoreModello.gb(totale))" }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(nome).font(.subheadline.weight(.semibold))
            switch fase {
            case .pronto: Text("Pronta").font(.caption).foregroundStyle(.secondary)
            case .manca, .pausa: tasto(fatti > 0 ? "Riprendi (\(quanto))" : "Scarica (\(PittoreModello.gb(totale)), col Wi-Fi)")
            case .cerco, .controllo: HStack { ProgressView(); Text("Controllo…").font(.caption) }
            case .scarico:
                ProgressView(value: min(1, Double(fatti) / Double(max(1, totale))))
                HStack {
                    Text(quanto).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Pausa", action: pausa).font(.caption).buttonStyle(.borderless)
                }
            case .attesa(let m), .errore(let m):
                Text(m).font(.caption).foregroundStyle(.orange)
                tasto("Riprova (\(quanto))")
            }
        }
    }
    private func tasto(_ t: String) -> some View {
        Button(action: avvia) { Label(t, systemImage: "arrow.down.circle") }.font(.callout).buttonStyle(.borderless)
    }
}

/// Stato del download del modello base, con i pulsanti giusti per ogni caso.
struct BaseModelRows: View {
    @ObservedObject private var base = BaseModel.shared
    var compatto = false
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
            .font(compatto ? .caption : .body).buttonStyle(.borderless)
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
