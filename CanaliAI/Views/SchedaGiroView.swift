import PhotosUI
import SwiftUI

/// Il montaggio di uno Short, in cima all'Editor: lo schermo grande, la striscia delle scene, e la scena scelta coi suoi tre tasti.
/// Si rifa' solo quello che cambi. Avvisi, fonti e controlli stanno piu' sotto, in `ControlliGiro`.
struct MontaggioView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var schede = SchedeGiro.shared
    let projectId: UUID
    let dopo: () -> Void
    @State private var film = Proiettore()          // non osservato: qui non si ridisegna a ogni istante
    @State private var lavoro: Giro.Lavoro?
    @State private var figure = CartellaGiro.Figure()
    @State private var rilettura: RiletturaMac?
    @State private var cartella: URL?
    @State private var scelta: String?
    @State private var foglio: Foglio?
    @State private var salta: Double?
    @State private var togli = false

    enum Foglio: Identifiable {
        case figura(String), frase(String, String), chiedi(String)
        var id: String { switch self { case .figura(let i): "figura" + i; case .frase(let f, _): "frase" + f; case .chiedi(let i): "chiedi" + i } }
    }
    private var vivo: VideoProject? { store.projects.first { $0.id == projectId } }
    /// Il video finito al posto dell'anteprima, finche' la scheda non cambia.
    private var finito: URL? {
        guard let p = vivo, p.fatto, let u = store.videoURL(p), FileManager.default.fileExists(atPath: u.path) else { return nil }
        return u
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AttesaTelefono()
            if let s = lavoro?.scena {
                if let u = finito { VideoFinito(url: u, vai: salta) } else { AnteprimaAnimata(film: film, projectId: projectId, scritta: false) }
                if !store.schedaPronta(projectId), schede.lavoro[projectId] == nil {
                    Button { esegui { await store.preparaScheda(projectId) } } label: { Label("Prepara le figure", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered).disabled(store.working)
                }
                striscia(s)
                if let (n, f, m) = scena(s) { dettaglio(s, n, f, m) }
            } else {
                Text("Il copione di questo video non c'è più: crealo di nuovo.").foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
        .task(id: "\(schede.giro)|\(vivo?.status.rawValue ?? "")") { leggi() }
        .onReceive(film.$t) { t in
            // mentre l'anteprima va, o si muove la barra, la striscia la segue
            if let i = film.film.quadro(a: t), film.film.quadri[i].id != scelta { scelta = film.film.quadri[i].id }
        }
        .sheet(item: $foglio) { x in
            switch x {
            case .figura(let i): CambiaImmagineView(projectId: projectId, immagine: i).environmentObject(store)
            case .chiedi(let i): ChiediFiguraView(projectId: projectId, immagine: i).environmentObject(store)
            case .frase(let i, let t): CambiaFraseView(projectId: projectId, frase: i, testo: t).environmentObject(store)
            }
        }
        .confirmationDialog("Togliere questa figura?", isPresented: $togli, titleVisibility: .visible) {
            Button("Togli", role: .destructive) { if let scelta { toglila(scelta) } }
            Button("Annulla", role: .cancel) {}
        } message: { Text("La frase resta, con le altre sue figure.") }
    }

    private func leggi() {
        let c = store.cartellaGiro(projectId)
        lavoro = c?.lavoro; figure = c?.figure ?? .init(); cartella = c?.url; rilettura = c?.leggi(RiletturaMac.self, RiletturaMac.file)
        film.carica(store, projectId)
        let ids = lavoro?.scena?.immagini.map(\.id) ?? []
        if scelta.map({ !ids.contains($0) }) ?? true { scelta = ids.first }
    }
    private func esegui(_ f: @escaping () async -> Void) { Task { await f(); leggi(); dopo() } }
    private func scena(_ s: Scena) -> (Int, Scena.Frase, Scena.Immagine)? {
        guard let n = s.immagini.firstIndex(where: { $0.id == scelta }), let f = s.frasi.first(where: { $0.immagini.contains { $0.id == scelta } }) else { return nil }
        return (n + 1, f, s.immagini[n])
    }
    private func vai(_ id: String) {
        scelta = id
        film.vai(figura: id)
        salta = film.film.istante(di: id)
    }
    /// Solo se la frase ne ha un'altra: il controllo della scena dice comunque l'ultima parola.
    private func toglila(_ id: String) {
        esegui {
            await store.cambiaImmagine(projectId, id) { comp, s in
                var x = s
                for a in x.atti.indices { for f in x.atti[a].frasi.indices where x.atti[a].frasi[f].immagini.count > 1 { x.atti[a].frasi[f].immagini.removeAll { $0.id == id } } }
                return comp.verificata(x)
            }
        }
    }

    // MARK: la striscia

    private func striscia(_ s: Scena) -> some View {
        let tutte = s.immagini, dubbie = Set(s.frasi.filter { lavoro?.dubbi?[$0.id] != nil }.flatMap { $0.immagini.map(\.id) }).union(figure.difetti.map(\.dove))
        return ScrollViewReader { r in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 8) {
                    ForEach(Array(tutte.enumerated()), id: \.element.id) { n, m in casella(n + 1, m, dubbia: dubbie.contains(m.id)).id(m.id) }
                }
                .padding(.vertical, 3)
            }
            .frame(height: 112)
            .onChange(of: scelta) { if let scelta { withAnimation { r.scrollTo(scelta, anchor: .center) } } }
        }
    }
    private func casella(_ n: Int, _ m: Scena.Immagine, dubbia: Bool) -> some View {
        Button { vai(m.id) } label: {
            ZStack(alignment: .bottomLeading) {
                Color.gray.opacity(0.2)
                if let u = cartella?.appendingPathComponent(m.id + ".jpg"), let i = FotoScheda.piccola(u) { Image(uiImage: i).resizable().scaledToFill() }
                else { Image(systemName: "photo").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity) }
                Text("\(n)").font(.caption2.bold()).foregroundStyle(.white).padding(.horizontal, 6).padding(.vertical, 2).background(Color.black.opacity(0.65), in: Capsule()).padding(4)
            }
            .frame(width: 59, height: 105).clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .topTrailing) { if dubbia { Image(systemName: "exclamationmark.circle.fill").font(.caption).foregroundStyle(.orange).padding(3) } }
            .overlay { RoundedRectangle(cornerRadius: 8).stroke(m.id == scelta ? Color.accentColor : Color.clear, lineWidth: 3) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Scena \(n): \(m.dopo)" + (dubbia ? ", da controllare" : ""))
    }

    // MARK: la scena scelta

    private func dettaglio(_ s: Scena, _ n: Int, _ f: Scena.Frase, _ m: Scena.Immagine) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Scena \(n) di \(s.immagini.count)").font(.caption).foregroundStyle(.secondary)
                Text(f.testo).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                if let p = s.atti.first(where: { $0.immagini.contains { $0.id == m.id } })?.posto.flatMap({ s.posti?[$0] }) {
                    Label("Dove: \(p.dice)" + (p.immagine == nil ? "" : ", sfondo disegnato dall'AI"), systemImage: "mountain.2").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let d = lavoro?.dubbi?[f.id] {
                HStack(alignment: .firstTextBaseline) {
                    Label("Da controllare: \(d)", systemImage: "questionmark.circle").font(.footnote).foregroundStyle(.orange)
                    Spacer(minLength: 8)
                    Button("È giusta") { store.confermaFrase(projectId, f.id); dopo() }.font(.footnote).buttonStyle(.bordered).disabled(store.working)
                }
            }
            if let d = figure.difetti.first(where: { $0.dove == m.id }) { Label(d.messaggio, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) }
            ForEach(rilettura?.su(f, m) ?? [], id: \.dove) { r in
                HStack(alignment: .firstTextBaseline) {
                    Label("Il Mac, rileggendo: \(r.problema)" + (r.correzione.map { " Propone: \($0)" } ?? ""), systemImage: "desktopcomputer").font(.footnote).foregroundStyle(.orange)
                    Spacer(minLength: 8)
                    if let c = r.correzione, r.dove == f.id { Button("Guarda") { foglio = .frase(f.id, c) }.font(.footnote).buttonStyle(.bordered).disabled(store.working) }
                }
            }
            HStack(spacing: 8) {
                tasto("Cambia figura", "photo") { foglio = .figura(m.id) }
                tasto("Riscrivi frase", "pencil") { foglio = .frase(f.id, f.testo) }
                tasto("Chiedi all'AI", "sparkles") { foglio = .chiedi(m.id) }
            }
            .disabled(store.working)
            if let a = schede.avviso[projectId] { Label(a, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) }
            DisclosureGroup("Dettagli della scena") { VStack(alignment: .leading, spacing: 8) { fonti(f, m) }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6) }
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
    private func tasto(_ t: String, _ icona: String, _ fai: @escaping () -> Void) -> some View {
        Button { film.ferma(); fai() } label: {
            VStack(spacing: 6) { Image(systemName: icona).font(.title3); Text(t).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8) }
                .frame(maxWidth: .infinity, minHeight: 60)
                .background(Color.accentColor.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t)
    }
    @ViewBuilder private func fonti(_ f: Scena.Frase, _ m: Scena.Immagine) -> some View {
        Text("La figura: \(m.dopo)")
        if let v = figure.visto[m.id], !v.isEmpty { Text("L'AI ci vede: " + v.joined(separator: ", ")) }
        if let w = lavoro?.immaginiSemplici?[f.id] { Text("Immagine semplice: \(w).").foregroundStyle(.orange) }
        else if lavoro?.senzaImmagine?.contains(f.id) == true { Text("Non ho un soggetto 3D adatto a questa frase: resta l'immagine di prima.") }
        let usate = (lavoro?.schede ?? []).filter { (lavoro?.citate?[f.id] ?? []).contains($0.id) }
        if lavoro?.tuo == true { Text("Da dove viene: testo tuo") }
        else if !usate.isEmpty {
            Text("Da dove viene").bold()
            ForEach(usate) { s in
                VStack(alignment: .leading) {
                    Text("\"\(s.citazione)\"").font(.caption)
                    if let u = URL(string: s.sito) { Link(u.host ?? s.sito, destination: u).font(.caption) }
                }
            }
        }
        if f.immagini.count > 1 { Button("Togli questa figura", role: .destructive) { togli = true }.buttonStyle(.bordered).disabled(store.working) }
    }
}

extension VideoProject {
    /// C'e' il video di questa scheda, non di una versione di prima.
    var fatto: Bool { [.rendered, .uploading, .uploaded].contains(status) }
}

/// Dentro "Altro", Avvisi e fonti: tutto quello che c'e' da sapere prima di pubblicare, e le cose fatte apposta da approvare.
struct ControlliGiro: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var schede = SchedeGiro.shared
    let projectId: UUID
    @State private var lavoro: Giro.Lavoro?

    var body: some View {
        Group {
            if let l = lavoro, let s = l.scena {
                Text(s.risposta).font(.subheadline)
                if l.tuo == true { avviso("Il testo e' tuo, parola per parola: i fatti non li ho controllati. Il pilota automatico non pubblica questo video.", "person.text.rectangle") }
                if l.forzata == true { avviso("Nelle fonti non ho trovato conferma di questa domanda: hai scelto tu di andare avanti. Il pilota automatico non pubblica questo video.", "hand.raised") }
                if let d = Fiducia.delicata(l.domanda) { avviso("Parla di \(d): leggilo tu prima di pubblicarlo. Il pilota automatico non pubblica questo video.", "hand.raised") }
                if let n = l.dubbi?.count, n > 0 { avviso("Frasi da controllare: \(n). Sono quelle col segno arancione nella striscia.", "questionmark.circle") }
                if let k = l.immaginiSemplici, !k.isEmpty { avviso("\(k.count) frasi hanno un'immagine semplice: non so ancora far vedere bene questa cosa mentre succede. Il perché è nei dettagli della scena. Puoi cambiarle o andare avanti così. Il pilota automatico non pubblica questo video.", "photo.badge.exclamationmark") }
                if let t = DisegnoSaltato.frase(l.saltati) {
                    avviso(t + " " + DisegnoSaltato.alPosto(l.saltati, creati: l.creatiUsati), "paintbrush")
                    Button { Task { await store.rifaiSaltati(projectId) } } label: { Label("Rifallo a telefono fresco", systemImage: "arrow.clockwise") }.disabled(store.working)
                }
                ForEach(l.creatiUsati, id: \.chiave) { c in CreatoRiga(projectId: projectId, creato: c, visto: l.creatiVisti == true, guardato: l.creatiGuardati?[c.chiave]) }
                ForEach(l.oggettiFatti, id: \.nome) { o in OggettoRiga(projectId: projectId, oggetto: o) }
                if store.schedaPronta(projectId) {
                    Button { Task { await store.occhio(projectId) } } label: { Label("Fai guardare le figure all'AI", systemImage: "eye") }.disabled(store.working)
                }
            }
        }
        .task(id: schede.giro) { lavoro = store.cartellaGiro(projectId)?.lavoro }
    }
    private func avviso(_ t: String, _ icona: String) -> some View { Label(t, systemImage: icona).font(.footnote).foregroundStyle(.orange) }
}

/// "Chiedi all'AI": si scrive che cosa si vuole vedere in questa scena.
struct ChiediFiguraView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let projectId: UUID
    let immagine: String
    @State private var richiesta = ""
    @FocusState private var scrive: Bool

    var body: some View {
        NavigationStack {
            Form {
                if let c = store.cartellaGiro(projectId), let i = FotoScheda.grande(c.file(immagine + ".jpg")) { Image(uiImage: i).resizable().scaledToFit().frame(maxHeight: 220).frame(maxWidth: .infinity) }
                Section { TextField("Per esempio: un lucchetto al posto di cifratura", text: $richiesta, axis: .vertical).lineLimit(2...5).focused($scrive) } footer: { Text("Cambia solo questa scena. Se non ci riesce, resta com'era e te lo dice.") }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    let r = richiesta
                    chiudi()
                    Task { await store.chiediImmagine(projectId, immagine, r) }
                } label: { Text("Chiedi").bold().frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large).padding()
                    .disabled(store.working || richiesta.trimmingCharacters(in: .whitespaces).count < 4)
            }
            .navigationTitle("Che cosa vuoi vedere?").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Chiudi") { chiudi() } }
            .onAppear { scrive = true }
        }
    }
}

/// Un soggetto che non avevo pronto: si dice com'e' fatto, si puo' rifare, cambiare con una foto o approvare.
struct CreatoRiga: View {
    @EnvironmentObject var store: AppStore
    let projectId: UUID
    let creato: SoggettoCreato
    let visto: Bool
    let guardato: String?
    @State private var mia: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if creato.via == .disegno {
                Label("Disegno fatto apposta nel laboratorio", systemImage: "hammer").font(.subheadline)
                Text(visto ? "Hai detto che va bene." : "Lo mostro anche in chat: lì puoi tenerlo per i prossimi video o rimettere la figura di prima. Finché non dici che va bene, il pilota automatico non pubblica questo video.").font(.footnote).foregroundStyle(.secondary)
                if !visto { Button("Va bene") { store.approvaCreati(projectId) }.buttonStyle(.borderedProminent).font(.footnote) }
            } else if creato.via == .schema {
                Label("Schema: blocchi coi nomi delle tue frasi", systemImage: "square.stack.3d.up").font(.subheadline)
                Text(visto ? "Hai detto che va bene." : "Dove non ho una figura vera che faccia vedere quello che dice la frase, lo dice uno schema. Guarda le figure: ognuna dice quello che dice la sua frase? Finché non dici che va bene, il pilota automatico non pubblica questo video.").font(.footnote).foregroundStyle(.secondary)
                if !visto { Button("Va bene") { store.approvaCreati(projectId) }.buttonStyle(.borderedProminent).font(.footnote) }
            } else {
                soggetto
            }
        }
        .disabled(store.working)
        .onChange(of: mia) { _, x in
            guard let x else { return }
            mia = nil
            Task { if let d = try? await x.loadTransferable(type: Data.self) { await store.rifaiCreato(projectId, creato.chiave, via: .foto, mia: d) } }
        }
    }

    @ViewBuilder private var soggetto: some View {
        Label("\(creato.nome.prefix(1).uppercased() + creato.nome.dropFirst()): \(creato.via == .macchie && creato.generata ? "oggetto 3D inventato dall'AI, visto da ogni lato" : creato.generata ? "figura disegnata dall'AI" : "creato apposta " + creato.comeFatto)", systemImage: "wand.and.stars").font(.subheadline)
        Text(visto ? "L'hai approvato: è nella tua libreria, la prossima volta è pronto." : "Non era fra i soggetti pronti. Guarda le figure: si riconosce? Finché non dici che va bene, il pilota automatico non pubblica questo video.").font(.footnote).foregroundStyle(.secondary)
        if let g = guardato, !visto { Text("L'AI, guardando la figura, ci vede: \(g.dropFirst(4))").font(.caption).foregroundStyle(g.hasPrefix("si") ? Color.secondary : Color.orange) }
        if creato.foto?.marchio == true, !visto { Text("Nella foto sembra esserci una marca o una scritta: guardala, e se non la vuoi scegli un'altra foto.").font(.caption).foregroundStyle(.orange) }
        if let c = creato.foto?.credito ?? creato.macchie?.credito, let u = URL(string: c.pagina) { Link("Foto di \(c.autore), \(c.licenza)", destination: u).font(.caption) }
        HStack {
            if !visto { Button("Va bene") { store.approvaCreati(projectId) }.buttonStyle(.borderedProminent) }
            Menu("Rifallo") {
                if Pittore.pronto { Button(creato.generata ? "Rifallo da capo con l'AI" : "Disegnalo con l'AI") { Task { await store.rifaiCreato(projectId, creato.chiave, via: .foto, disegna: true) } } }
                Button(creato.generata ? "Usa una foto libera" : creato.via == .foto ? "Con un'altra foto libera" : "Scolpiscilo di nuovo") { Task { await store.rifaiCreato(projectId, creato.chiave, via: creato.via) } }
                Button(creato.ritagliata ? "Scolpiscilo (viene semplice, spesso non si riconosce)" : "Usa una foto libera") { Task { await store.rifaiCreato(projectId, creato.chiave, via: creato.ritagliata ? .scultura : .foto) } }
            }.buttonStyle(.bordered)
            PhotosPicker("Usa una foto mia", selection: $mia, matching: .images).buttonStyle(.bordered)
        }.font(.footnote)
    }
}

/// Un oggetto che l'AI si e' procurata per una parola dello schema: si puo' rifare o togliere.
struct OggettoRiga: View {
    @EnvironmentObject var store: AppStore
    let projectId: UUID
    let oggetto: OggettoCreato

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("\(oggetto.nome.prefix(1).uppercased() + oggetto.nome.dropFirst()): \(oggetto.simile != nil ? "ho usato un oggetto che avevo già" : oggetto.foto != nil ? "da una foto libera" : "da un modello 3D libero")", systemImage: "cube").font(.footnote)
            if let c = oggetto.modello?.credito ?? oggetto.foto?.credito, let u = URL(string: c.pagina) { Link("\(oggetto.modello != nil ? "Modello" : "Foto") di \(c.autore), \(c.licenza)", destination: u).font(.caption) }
            HStack {
                Button("Rifallo") { Task { await store.rifaiOggetto(projectId, oggetto.nome) } }
                Button("Solo la scritta") { Task { await store.togliOggetto(projectId, oggetto.nome) } }
            }.buttonStyle(.bordered).font(.caption)
        }.disabled(store.working)
    }
}

/// "Cambia figura": un altro punto di vista o un altro evento. Le richieste a parole stanno in `ChiediFiguraView`.
struct CambiaImmagineView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let projectId: UUID
    let immagine: String

    var body: some View {
        NavigationStack {
            Form {
                if let c = store.cartellaGiro(projectId), let s = c.lavoro?.scena, let m = s.immagini.first(where: { $0.id == immagine }), let cat = AppStore.catalogoGiro?.con(c.lavoro?.creati) {
                    let comp = Compilatore(cat, controllo: AppStore.controlloGiro), piani = comp.piani(s, immagine), scelte = comp.scelte(s, immagine)
                    if let i = UIImage(contentsOfFile: c.file(immagine + ".jpg").path) { Image(uiImage: i).resizable().scaledToFit().frame(maxHeight: 300).frame(maxWidth: .infinity) }
                    if let d = c.figure.difetti.first(where: { $0.dove == immagine }) { Label(d.messaggio, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                    if piani.isEmpty, scelte.isEmpty { Text("Per questa scena non ho altre figure pronte: usa \"Chiedi all'AI\" o riscrivi la frase.").foregroundStyle(.secondary) }
                    if !piani.isEmpty { Section("Da dove si guarda") {
                        ForEach(piani, id: \.self) { p in
                            Button { fai { await store.cambiaImmagine(projectId, immagine) { $0.cambia($1, immagine) { $0.vista.piano = p } } } } label: {
                                HStack { Text(Compilatore.nome(piano: p)); Spacer(); if m.vista.piano == p { Image(systemName: "checkmark") } }
                            }
                        }
                    } }
                    if !scelte.isEmpty { Section("Che cosa succede") {
                        ForEach(scelte) { x in
                            Button(x.dice) { fai { await store.cambiaImmagine(projectId, immagine) { $0.cambia($1, immagine, scelta: x) } } }
                        }
                    } }
                }
            }
            .disabled(store.working)
            .navigationTitle("Cambia figura").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Chiudi") { chiudi() } }
        }
    }
    private func fai(_ f: @escaping () async -> Void) { chiudi(); Task { await f() } }
}

struct CambiaFraseView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let projectId: UUID
    let frase: String
    @State var testo: String

    var body: some View {
        NavigationStack {
            Form {
                TextField("Frase", text: $testo, axis: .vertical).lineLimit(2...5)
                Text(store.cartellaGiro(projectId)?.lavoro?.tuo == true ? "Il testo è tuo: anche i numeri valgono come li scrivi. Al massimo 20 parole, 14 nella prima frase." : "I numeri devono essere quelli delle fonti. Una frase scritta da te resta \"da controllare\" finché non la confermi.").font(.footnote).foregroundStyle(.secondary)
                Button("Salva") { let t = testo; chiudi(); Task { await store.cambiaFrase(projectId, frase, t) } }.disabled(store.working)
            }
            .navigationTitle("Cambia la frase").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Chiudi") { chiudi() } }
        }
    }
}
