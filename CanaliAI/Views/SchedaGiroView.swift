import PhotosUI
import SwiftUI

/// La scheda di uno Short spiegato, dentro l'Editor: frasi con la loro fonte, figure ferme, "Cambia questa", "Senti", "Fallo".
struct SchedaGiroSection: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var schede = SchedeGiro.shared
    let projectId: UUID
    let prima: () -> Void
    let dopo: () -> Void
    @State private var lavoro: Giro.Lavoro?
    @State private var figure = CartellaGiro.Figure()
    @State private var scelta: Quale?
    @State private var frase: FraseScelta?

    struct Quale: Identifiable { let id: String }
    struct FraseScelta: Identifiable { let id: String; let testo: String }
    private var cartella: CartellaGiro? { store.cartellaGiro(projectId) }

    private var tastoFallo: some View {
        Button { prima(); esegui { if let p = store.projects.first(where: { $0.id == projectId }) { await store.render(p) }; dopo() } } label: { Label("Fallo", systemImage: "film").bold() }
    }

    var body: some View {
        Section {
            Button { esegui { await store.senti(projectId) } } label: { Label("Senti la voce", systemImage: "speaker.wave.2") }
            tastoFallo
            if store.schedaPronta(projectId) {
                Button { esegui { await store.occhio(projectId) } } label: { Label("Fai guardare le figure all'AI", systemImage: "eye") }
            } else {
                Button { esegui { await store.preparaScheda(projectId) } } label: { Label("Prepara le figure", systemImage: "photo.on.rectangle") }
            }
        }
        .disabled(store.working || lavoro?.scena == nil)
        MiglioraSection(projectId: projectId, prima: prima) { leggi(); dopo() }.disabled(store.working || lavoro?.scena == nil)
        Section {
            if let a = schede.lavoro[projectId] { HStack { ProgressView(); Text(a).font(.footnote) } }
            if let a = schede.avviso[projectId] { Label(a, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) }
            if let l = lavoro, let s = l.scena {
                Text(s.risposta).font(.subheadline)
                if l.tuo == true { Label("Il testo e' tuo, parola per parola: i fatti non li ho controllati. Il pilota automatico non pubblica questo video.", systemImage: "person.text.rectangle").font(.footnote).foregroundStyle(.orange) }
                if l.forzata == true { Label("Nelle fonti non ho trovato conferma di questa domanda: hai scelto tu di andare avanti. Il pilota automatico non pubblica questo video.", systemImage: "hand.raised").font(.footnote).foregroundStyle(.orange) }
                if let d = Fiducia.delicata(l.domanda) { Label("Parla di \(d): leggilo tu prima di pubblicarlo. Il pilota automatico non pubblica questo video.", systemImage: "hand.raised").font(.footnote).foregroundStyle(.orange) }
                ForEach(l.creatiUsati, id: \.chiave) { c in CreatoRiga(projectId: projectId, creato: c, visto: l.creatiVisti == true, guardato: l.creatiGuardati?[c.chiave]) }
                ForEach(l.oggettiFatti, id: \.nome) { o in OggettoRiga(projectId: projectId, oggetto: o) }
                if let k = l.immaginiSemplici, !k.isEmpty { Label("\(k.count) frasi hanno un'immagine semplice, segnate qui sotto: non so ancora far vedere bene questa cosa mentre succede. Puoi cambiarle o andare avanti cosi'. Il pilota automatico non pubblica questo video.", systemImage: "photo.badge.exclamationmark").font(.footnote).foregroundStyle(.orange) }
                ForEach(s.atti, id: \.id) { a in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(a.causa).font(.caption).foregroundStyle(.secondary)
                        ForEach(a.frasi, id: \.id) { f in riga(f, l) }
                    }.padding(.vertical, 4)
                }
            } else { Text("Il copione di questo video non c'e' piu': crealo di nuovo.").foregroundStyle(.secondary) }
        } header: { Text("Scheda del video") } footer: {
            Text("Tocca una figura per cambiarla, una frase per riscriverla. Si rifa' solo quello che cambi.")
        }
        .task(id: schede.giro) { leggi() }
        // le frasi con le figure sono lunghe diverse schermate: i pulsanti stanno sopra, e "Fallo" anche in fondo, dove si arriva leggendo
        Section { tastoFallo }.disabled(store.working || lavoro?.scena == nil)
        TieniEsempio(projectId: projectId)
    }

    private func leggi() { lavoro = cartella?.lavoro; figure = cartella?.figure ?? .init() }
    private func esegui(_ f: @escaping () async -> Void) { Task { await f(); leggi() } }

    @ViewBuilder private func riga(_ f: Scena.Frase, _ l: Giro.Lavoro) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { frase = FraseScelta(id: f.id, testo: f.testo) } label: { Text(f.testo).frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.plain)
            let usate = (l.schede ?? []).filter { (l.citate?[f.id] ?? []).contains($0.id) }
            if l.tuo == true { Text("Da dove viene: testo tuo").font(.caption).foregroundStyle(.secondary) }
            else if !usate.isEmpty {
                DisclosureGroup("Da dove viene") {
                    ForEach(usate) { s in
                        VStack(alignment: .leading) {
                            Text("\"\(s.citazione)\"").font(.caption)
                            if let u = URL(string: s.sito) { Link(u.host ?? s.sito, destination: u).font(.caption2) }
                        }
                    }
                }.font(.caption).foregroundStyle(.secondary)
            }
            if let d = l.dubbi?[f.id] {
                Label("Da controllare: \(d)", systemImage: "questionmark.circle").font(.caption).foregroundStyle(.orange)
                Button("E' giusta, l'ho controllata") { store.confermaFrase(projectId, f.id) }.font(.caption).buttonStyle(.bordered).disabled(store.working)
            }
            if let w = l.immaginiSemplici?[f.id] { Text("Immagine semplice: \(w).").font(.caption2).foregroundStyle(.orange) }
            else if l.senzaImmagine?.contains(f.id) == true { Text("Non ho un soggetto 3D adatto a questa frase: resta l'immagine di prima.").font(.caption2).foregroundStyle(.secondary) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top) { ForEach(f.immagini, id: \.id) { m in figura(m) } }
            }
        }
        // il foglio sta sulla frase toccata: su una Section si attaccherebbe a ogni riga, anche a quelle fuori dallo schermo
        .sheet(item: Binding(get: { f.immagini.contains { $0.id == scelta?.id } ? scelta : nil }, set: { scelta = $0 })) { q in CambiaImmagineView(projectId: projectId, immagine: q.id).environmentObject(store) }
        .sheet(item: Binding(get: { frase?.id == f.id ? frase : nil }, set: { frase = $0 })) { x in CambiaFraseView(projectId: projectId, frase: x.id, testo: x.testo).environmentObject(store) }
    }
    private func figura(_ m: Scena.Immagine) -> some View {
        Button { scelta = Quale(id: m.id) } label: {
            VStack(spacing: 4) {
                Group {
                    if let c = cartella, let i = UIImage(contentsOfFile: c.file(m.id + ".jpg").path) { Image(uiImage: i).resizable().scaledToFill() }
                    else { ZStack { Color.gray.opacity(0.2); Image(systemName: "photo").foregroundStyle(.secondary) } }
                }
                .frame(width: 99, height: 176).clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(alignment: .topTrailing) { if figure.difetti.contains(where: { $0.dove == m.id }) { Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange).padding(4) } }
                Text(m.dopo).font(.caption2).lineLimit(2)
                if let v = figure.visto[m.id], !v.isEmpty { Text("l'AI vede: " + v.joined(separator: ", ")).font(.caption2).foregroundStyle(.secondary).lineLimit(3) }
            }.frame(width: 104)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Figura: \(m.dopo). Tocca per cambiarla.")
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
                Text(visto ? "Hai detto che va bene." : "Lo mostro anche in chat: li' puoi tenerlo per i prossimi video o rimettere la figura di prima. Finche' non dici che va bene, il pilota automatico non pubblica questo video.").font(.footnote).foregroundStyle(.secondary)
                if !visto { Button("Va bene") { store.approvaCreati(projectId) }.buttonStyle(.borderedProminent).font(.footnote) }
            } else if creato.via == .schema {
                Label("Schema: blocchi coi nomi delle tue frasi", systemImage: "square.stack.3d.up").font(.subheadline)
                Text(visto ? "Hai detto che va bene." : "Dove non ho una figura vera che faccia vedere quello che dice la frase, lo dice uno schema. Guarda le figure: ognuna dice quello che dice la sua frase? Finche' non dici che va bene, il pilota automatico non pubblica questo video.").font(.footnote).foregroundStyle(.secondary)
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
        Label("\(creato.nome.prefix(1).uppercased() + creato.nome.dropFirst()): creato apposta \(creato.via == .foto ? (creato.foto?.propria == true ? "dalla tua foto" : "da una foto libera") : "scolpendolo pezzo per pezzo")", systemImage: "wand.and.stars").font(.subheadline)
        Text(visto ? "L'hai approvato: e' nella tua libreria, la prossima volta e' pronto." : "Non era fra i soggetti pronti. Guarda le figure: si riconosce? Finche' non dici che va bene, il pilota automatico non pubblica questo video.").font(.footnote).foregroundStyle(.secondary)
        if let g = guardato, !visto { Text("L'AI, guardando la figura, ci vede: \(g.dropFirst(4))").font(.caption).foregroundStyle(g.hasPrefix("si") ? Color.secondary : Color.orange) }
        if creato.foto?.marchio == true, !visto { Text("Nella foto sembra esserci una marca o una scritta: guardala, e se non la vuoi scegli un'altra foto.").font(.caption).foregroundStyle(.orange) }
        if let c = creato.foto?.credito, let u = URL(string: c.pagina) { Link("Foto di \(c.autore), \(c.licenza)", destination: u).font(.caption) }
        HStack {
            if !visto { Button("Va bene") { store.approvaCreati(projectId) }.buttonStyle(.borderedProminent) }
            Menu("Rifallo") {
                Button(creato.via == .foto ? "Con un'altra foto libera" : "Scolpiscilo di nuovo") { Task { await store.rifaiCreato(projectId, creato.chiave, via: creato.via) } }
                Button(creato.via == .foto ? "Scolpiscilo (viene semplice, spesso non si riconosce)" : "Usa una foto libera") { Task { await store.rifaiCreato(projectId, creato.chiave, via: creato.via == .foto ? .scultura : .foto) } }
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
            Label("\(oggetto.nome.prefix(1).uppercased() + oggetto.nome.dropFirst()): \(oggetto.simile != nil ? "ho usato un oggetto che avevo gia'" : oggetto.foto != nil ? "da una foto libera" : "da un modello 3D libero")", systemImage: "cube").font(.footnote)
            if let c = oggetto.modello?.credito ?? oggetto.foto?.credito, let u = URL(string: c.pagina) { Link("\(oggetto.modello != nil ? "Modello" : "Foto") di \(c.autore), \(c.licenza)", destination: u).font(.caption) }
            HStack {
                Button("Rifallo") { Task { await store.rifaiOggetto(projectId, oggetto.nome) } }
                Button("Solo la scritta") { Task { await store.togliOggetto(projectId, oggetto.nome) } }
            }.buttonStyle(.bordered).font(.caption)
        }.disabled(store.working)
    }
}

/// "Cambia questa": un piano, un evento o una richiesta a parole.
struct CambiaImmagineView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var chiudi
    let projectId: UUID
    let immagine: String
    @State private var richiesta = ""

    var body: some View {
        NavigationStack {
            Form {
                if let c = store.cartellaGiro(projectId), let s = c.lavoro?.scena, let m = s.immagini.first(where: { $0.id == immagine }), let cat = AppStore.catalogoGiro?.con(c.lavoro?.creati) {
                    let comp = Compilatore(cat, controllo: AppStore.controlloGiro)
                    if let i = UIImage(contentsOfFile: c.file(immagine + ".jpg").path) { Image(uiImage: i).resizable().scaledToFit().frame(maxHeight: 300).frame(maxWidth: .infinity) }
                    if let d = c.figure.difetti.first(where: { $0.dove == immagine }) { Label(d.messaggio, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                    Section("Dimmi che cosa vuoi vedere") {
                        TextField("Per esempio: fai vedere il buco da vicino", text: $richiesta, axis: .vertical)
                        Button("Chiedi all'AI") { let r = richiesta; fai { await store.chiediImmagine(projectId, immagine, r) } }.disabled(richiesta.trimmingCharacters(in: .whitespaces).count < 4)
                    }
                    Section("Da dove si guarda") {
                        ForEach(comp.piani(s, immagine), id: \.self) { p in
                            Button { fai { await store.cambiaImmagine(projectId, immagine) { $0.cambia($1, immagine) { $0.vista.piano = p } } } } label: {
                                HStack { Text(Compilatore.nome(piano: p)); Spacer(); if m.vista.piano == p { Image(systemName: "checkmark") } }
                            }
                        }
                    }
                    Section("Che cosa succede") {
                        ForEach(comp.scelte(s, immagine)) { x in
                            Button(x.dice) { fai { await store.cambiaImmagine(projectId, immagine) { $0.cambia($1, immagine, scelta: x) } } }
                        }
                    }
                }
            }
            .disabled(store.working)
            .navigationTitle("Cambia questa").navigationBarTitleDisplayMode(.inline)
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
                Text(store.cartellaGiro(projectId)?.lavoro?.tuo == true ? "Il testo e' tuo: anche i numeri valgono come li scrivi. Al massimo 20 parole, 14 nella prima frase." : "I numeri devono essere quelli delle fonti. Una frase scritta da te resta \"da controllare\" finche' non la confermi.").font(.footnote).foregroundStyle(.secondary)
                Button("Salva") { let t = testo; chiudi(); Task { await store.cambiaFrase(projectId, frase, t) } }.disabled(store.working)
            }
            .navigationTitle("Cambia la frase").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Chiudi") { chiudi() } }
        }
    }
}
