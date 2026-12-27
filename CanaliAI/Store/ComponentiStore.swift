import Foundation

/// Che cosa l'AI si e' fatta per un video, e che cosa le serve ancora: Giri/<video>/componenti.json, accanto alla scheda.
struct ComponentiVideo: Codable, Equatable {
    enum Stato: String, Codable { case daMostrare, tenuto, soloQui, tolto, serve, senza, foto }
    struct Voce: Codable, Equatable {
        var frase: String, testo: String, genere: GenereComponente, titolo: String
        var programma: Programmino? = nil, riusabile = false, nuovo = true
        /// Che cosa ho provato prima di chiedere.
        var provato: [String] = [], stato: Stato
        init(_ b: BucoVideo, stato: Stato) { frase = b.frase; testo = b.testo; genere = b.genere; titolo = b.titolo; self.stato = stato }
    }
    var voci: [Voce] = []
    static let nomeFile = "componenti.json"
}

/// La chat dei componenti: li mostra, chiede se tenerli, e quando serve davvero qualcosa lo dice.
@MainActor
extension ChatStore {
    private func file(_ id: UUID, _ store: AppStore) -> URL { store.docs.appendingPathComponent("Giri/\(id.uuidString)/\(ComponentiVideo.nomeFile)") }
    func componenti(_ id: UUID, _ store: AppStore) -> ComponentiVideo? { (try? Data(contentsOf: file(id, store))).flatMap { try? JSONDecoder().decode(ComponentiVideo.self, from: $0) } }
    func salva(_ c: ComponentiVideo, _ id: UUID, _ store: AppStore) { try? JSONEncoder().encode(c).write(to: file(id, store), options: .atomic) }
    private func segna(_ id: UUID, _ frase: String, _ s: ComponentiVideo.Stato, _ store: AppStore) {
        guard var c = componenti(id, store), let i = c.voci.firstIndex(where: { $0.frase == frase }) else { return }
        c.voci[i].stato = s; salva(c, id, store)
    }
    private func voce(_ id: UUID, _ frase: String, _ store: AppStore) -> ComponentiVideo.Voce? { componenti(id, store)?.voci.first { $0.frase == frase } }

    /// Una domanda per volta: prima quello che ho fatto, poi quello che mi serve. Il video intanto e' gia' pronto da guardare.
    @discardableResult func mostraComponenti(_ id: UUID, store: AppStore) -> Bool {
        guard let c = componenti(id, store), store.projects.contains(where: { $0.id == id }) else { return false }
        if let v = c.voci.first(where: { $0.stato == .daMostrare }) {
            let img = store.figuraDisegno(id, v.frase)
            if !v.nuovo {
                segna(id, v.frase, .tenuto, store)
                post("Per la frase \"\(v.testo)\" ho riusato \(v.genere.dice) che avevi tenuto, coi dati di questo video. Se non ti piace scrivi \"togli il disegno\".", projectId: id, image: img)
                return mostraComponenti(id, store: store)
            }
            let che = "Mi mancava \(v.genere.dice) per la frase \"\(v.testo)\". L'ho scritto nel laboratorio, l'ho provato e l'ho messo nel video.\n"
            chiedi(che + (v.riusabile ? "Lo tengo per i prossimi video di tutti i canali? Scrivi \"si'\" per tenerlo, \"no\" per rimettere la figura di prima, \"solo qui\" per usarlo una volta." : "Va bene cosi'? Scrivi \"si'\" per lasciarlo in questo video, \"no\" per rimettere la figura di prima."), .componente(id, frase: v.frase), projectId: id, image: img)
            return true
        }
        if let v = c.voci.first(where: { $0.stato == .serve }) {
            let b = BucoVideo(frase: v.frase, testo: v.testo, genere: v.genere, titolo: v.titolo, dati: .nullo, scritte: [])
            chiedi(Componenti.miServe(b, provato: v.provato), .serve(id, frase: v.frase), projectId: id)
            return true
        }
        return false
    }

    func rispondiComponente(_ id: UUID, _ frase: String, _ si: Bool, soloQui: Bool = false, store: AppStore) async {
        guard let v = voce(id, frase, store), v.stato == .daMostrare || v.stato == .tenuto else { post("Quel disegno non c'e' piu' in questo video."); return }
        if si {
            var testo = "Va bene, resta in questo video."
            if v.riusabile, !soloQui, let p = v.programma {
                do {
                    try ArchivioProgrammini.dellApp.salva(p)
                    var a = Abilita(nome: p.scopo, campo: .strumento, richiesta: p.scopo)
                    a.programma = p.id; a.prova = "Fatto per: \"\(v.testo)\""; a.riuscite = 1
                    // uno nuovo dello stesso tipo prende il posto di quello di prima
                    if let u = ImparaStore.shared.abilita.first(where: { $0.campo == .strumento && $0.nome == a.nome }), let q = u.programma, q != p.id { try? ArchivioProgrammini.dellApp.cancella(q) }
                    ImparaStore.shared.metti(a)
                    testo = "Tenuto. Lo uso da solo nei video di tutti i canali quando una frase lo chiede, coi numeri di quella frase. Lo trovi in Cosa ha imparato, li' lo puoi spegnere o cancellare."
                } catch { testo = "Resta in questo video, ma non riesco a salvarlo per i prossimi: \(error.localizedDescription)" }
                segna(id, frase, .tenuto, store)
            } else { segna(id, frase, .soloQui, store) }
            post(testo, projectId: id)
        } else {
            let fatto = await store.togliDisegno(id, frase)
            if fatto { segna(id, frase, .tolto, store) }
            post(fatto ? "Tolto: e' tornata la figura di prima, e non lo tengo." : "Non riesco a rimettere la figura di prima. Apri la scheda del video e tocca la figura per cambiarla.", projectId: id)
        }
        mostraComponenti(id, store: store)
    }

    /// Le risposte che non sono un si' o un no: "solo qui", "fai senza", un link, "togli il disegno".
    func rispostaComponenti(_ testo: String, vista: UUID?, store: AppStore) async -> Bool {
        let n = ScriptParser.fold(testo).trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        if n.range(of: #"^(?:togli|leva|cancella) (?:il|quel) disegno$"#, options: .regularExpression) != nil,
           let id = messages.di(conversazioneOra).last(where: { $0.projectId != nil })?.projectId, let v = componenti(id, store)?.voci.last(where: { $0.stato == .tenuto || $0.stato == .daMostrare || $0.stato == .soloQui }) {
            if v.stato == .soloQui { segna(id, v.frase, .tenuto, store) }
            Gestione.shared.domande.chiudi(in: conversazioneOra)
            await rispondiComponente(id, v.frase, false, store: store)
            return true
        }
        guard let a = domandaAperta, a.messaggio == vista else { return false }
        switch a.cosa {
        case .componente(let id, let f):
            guard ["solo qui", "solo in questo", "solo in questo video", "tienilo solo qui"].contains(n) else { return false }
            Gestione.shared.domande.chiudi(in: conversazioneOra)
            await rispondiComponente(id, f, true, soloQui: true, store: store)
            return true
        case .serve(let id, let f):
            guard let r = Componenti.leggi(testo) else { return false }
            switch r {
            case .foto: chiediFoto(id, f, store: store)
            case .senza: await rispondiServe(id, f, store: store)
            case .link(let u): await fotoDaLink(u, id, f, store: store)
            }
            return true
        default: return false
        }
    }
    func chiediFoto(_ id: UUID, _ f: String, store: AppStore) {
        chiedi("Va bene: tocca il + e mandami la foto. Deve essere tua, o una che hai il permesso di usare. La metto nella frase \"\(voce(id, f, store)?.testo ?? "")\".", .serve(id, frase: f), projectId: id)
    }
    func rispondiServe(_ id: UUID, _ frase: String, store: AppStore) async {
        Gestione.shared.domande.chiudi(in: conversazioneOra)
        segna(id, frase, .senza, store)
        post("Va bene, faccio senza: il video resta com'e'. Apri la scheda e tocca \"Fallo\" quando vuoi.", projectId: id)
        mostraComponenti(id, store: store)
    }
    /// Un link vale solo se la licenza e' libera davvero: la controlla l'archivio, non la pagina.
    private func fotoDaLink(_ u: URL, _ id: UUID, _ frase: String, store: AppStore) async {
        guard Permessi.ora.internet else { chiedi(Permessi.spento(.internet) + "\nSe no mandami una foto tua, o scrivi \"fai senza\".", .serve(id, frase: frase), projectId: id); return }
        let v = ImmagineVista(pagina: u.absoluteString, src: u.absoluteString), rete = ImmagineBrowser.shared.rete
        switch await ImmagineDalWeb.esamina(v, rete: rete) {
        case .no(let m): chiedi(ImmagineDalWeb.frase(m) + "\nVanno bene i link di Wikimedia Commons e degli altri archivi liberi. Se no mandami una foto tua, o scrivi \"fai senza\".", .serve(id, frase: frase), projectId: id)
        case .libera(let c):
            guard let d = await rete.prendi(c.file) else { chiedi("La foto e' libera ma non si scarica. Prova con un'altra, mandami una foto tua, o scrivi \"fai senza\".", .serve(id, frase: frase), projectId: id); return }
            await metti(d, c.credito, id, frase, store)
        }
    }
    /// La foto mandata mentre c'e' aperta "Mi serve ...": va in quella frase. false = era per altro.
    func fotoChiesta(_ media: [ChatMedia], store: AppStore) async -> Bool {
        guard case .serve(let id, let f)? = Gestione.shared.domande.ultima(in: conversazioneOra)?.cosa, let m = media.first(where: { !$0.video }), let d = try? Data(contentsOf: MediaFiles.url(m.fotogrammi.first ?? m.anteprima)) else { return false }
        await metti(d, nil, id, f, store)
        return true
    }
    private func metti(_ d: Data, _ credito: CreditoImmagine?, _ id: UUID, _ frase: String, _ store: AppStore) async {
        guard let v = voce(id, frase, store) else { return }
        if let no = await store.fotoNellaFrase(id, frase, d, nome: v.titolo.lowercased(), credito: credito) {
            chiedi(no + " Provane un'altra, o scrivi \"fai senza\".", .serve(id, frase: frase), projectId: id)
            return
        }
        Gestione.shared.domande.chiudi(in: conversazioneOra)
        segna(id, frase, .foto, store)
        post("Messa nella frase \"\(v.testo)\"" + (credito.map { ", con l'attribuzione: \(ImmagineDalWeb.descrivi($0))" } ?? "") + ". Guarda la scheda del video.", projectId: id, image: store.figuraDisegno(id, frase))
        mostraComponenti(id, store: store)
    }
}
