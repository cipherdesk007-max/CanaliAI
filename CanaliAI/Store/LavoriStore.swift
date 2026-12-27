import Combine
import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// I lavori su YouTube chiesti in chat: rifare un video da un link, canale nuovo, copertine, lingue e audio.
/// Si propone, si conferma una volta sola, si lavora con l'API ufficiale (mai cliccando nelle pagine) e si segna quello che ha risposto
/// YouTube. Tutto si salva a ogni passo in canaliai-lavori.json: se l'app si chiude si riprende da dove era.
@MainActor
final class LavoriStore: ObservableObject {
    static let shared = LavoriStore()
    /// Non e' fra le azioni del modello: parte solo da un "si'" o da un tocco dell'utente.
    static let azione = "lavoro_yt"

    @Published var lavori: [LavoroYT] = []
    /// La guida aperta sullo schermo: lavoro e voce (nil = canale nuovo).
    @Published var guida: GuidaAperta?
    struct GuidaAperta: Identifiable, Equatable { var lavoro: UUID; var voce: UUID?; var id: String { lavoro.uuidString + (voce?.uuidString ?? "") } }

    private(set) weak var chat: ChatStore?
    private weak var store: AppStore?
    var attivo: UUID?
    private let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("canaliai-lavori.json")

    init() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let d = try? Data(contentsOf: file)
        if d.map(ArchivioLavori.leggibile) != true { Aggiornamento.rovinato(Migrazione.lavori) }     // originale da parte: si salva quello che si legge
        if let d { lavori = LavoriYouTube.pulisci(ArchivioLavori.leggi(d)) }
    }
    /// Appena rimesso dalla copia di riserva: quelli di adesso vincono, gli altri tornano fermi.
    func riprendiDallaCopia() {
        guard let d = try? Data(contentsOf: file) else { return }
        let gia = Set(lavori.map(\.id))
        lavori = LavoriYouTube.pulisci(ArchivioLavori.leggi(d)).filter { !gia.contains($0.id) } + lavori
        salva()
    }

    /// Con la pulizia grande vanno via solo quelli finiti; resta anche chi ha un avviso sul suo video, che si controlla prima di pubblicare.
    nonisolated static func resta(_ l: LavoroYT) -> Bool { l.aperto || l.avviso != nil }
    nonisolated static func senzaChiusi(_ d: Data) -> Data? {
        guard var a = try? JSONDecoder().decode(ArchivioLavori.self, from: d), !a.lavori.allSatisfy(resta) else { return nil }
        a.lavori.removeAll { !resta($0) }
        return try? JSONEncoder().encode(a)
    }
    func togliChiusi() { lavori.removeAll { !Self.resta($0) }; salva() }

    func collega(_ c: ChatStore, _ s: AppStore) {
        let prima = chat == nil
        chat = c; store = s
        ripartiDaSoli(avvio: prima)
        #if canImport(UIKit)
        if prima { NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in Task { @MainActor in LavoriStore.shared.ripartiDaSoli() } } }
        #endif
    }
    private var sveglia: Task<Void, Never>?
    /// I lavori gia' confermati che si erano fermati da soli: quelli a meta' quando l'app si e' chiusa (solo all'avvio) e quelli in attesa
    /// della quota, appena si azzera. Si guarda all'avvio, a ogni ritorno in primo piano e, con l'app aperta, all'ora giusta.
    func ripartiDaSoli(avvio: Bool = false) {
        guard chat != nil, store != nil else { return }
        let ora = Date(), fermi = lavori.filter { $0.stato == .fermato && $0.restano && $0.tipo != .rifai && $0.righe.last != Self.fermatoDaTe }
        for l in fermi {
            if let q = l.riprendiDal { if q <= ora, ora.timeIntervalSince(q) < 7 * 86_400 { accoda(l.id) } }
            else if avvio, ora.timeIntervalSince(l.aggiornato) < 2 * 86_400 { accoda(l.id) }
        }
        sveglia?.cancel()
        sveglia = fermi.compactMap(\.riprendiDal).filter { $0 > ora }.min().map { q in
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(min(86_400 * 2, q.timeIntervalSince(ora)) * 1e9) + 200_000_000)
                if !Task.isCancelled { self?.ripartiDaSoli() }
            }
        }
    }
    static let fermatoDaTe = "Fermato da te."

    // MARK: archivio

    func lavoro(_ id: UUID) -> LavoroYT? { lavori.first { $0.id == id } }
    private func salva() { if let d = try? JSONEncoder().encode(ArchivioLavori(lavori: Array(lavori.suffix(60)))) { try? d.write(to: file, options: .atomic) } }
    func cambia(_ id: UUID, _ f: (inout LavoroYT) -> Void) {
        guard let i = lavori.firstIndex(where: { $0.id == id }) else { return }
        f(&lavori[i])
        lavori[i].aggiornato = Date()
        salva()
    }
    private func voce(_ id: UUID, _ v: UUID, _ s: LavoroYT.Voce.Stato, _ nota: String? = nil) {
        cambia(id) { l in if let i = l.voci.firstIndex(where: { $0.id == v }) { l.voci[i].stato = s; l.voci[i].nota = nota } }
    }
    func adesso(_ id: UUID, _ t: String?) { cambia(id) { $0.adesso = t } }

    private var qui: UUID { ContestoChat.conversazione ?? Conversazione.generale }

    /// Una frase della chat che parla di questo lavoro.
    func di(_ id: UUID, _ testo: String, link: String? = nil, progetto: UUID? = nil, immagine: String? = nil) {
        guard let chat, !Task.isCancelled else { return }
        var m = ChatMessage(fromUser: false, text: testo, projectId: progetto, link: link, image: immagine)
        m.conversazione = lavoro(id)?.conversazione ?? qui
        chat.messages.append(m)
        chat.save()
        cambia(id) { $0.messaggio = m.id }
        if let t = tasti(id) { chat.tasti(t, su: m.id) }
    }
    /// All'apertura: la domanda di un lavoro ha i suoi tasti anche se l'aveva fatta una versione vecchia; se il messaggio non c'e' piu' si rifa'.
    func rimettiTasti() {
        guard let chat else { return }
        for l in lavori where l.stato == .proposto || l.stato == .aspettaTe {
            if let m = chat.messages.first(where: { $0.id == l.messaggio }) {
                if m.tasti == nil, m.lavoro == nil, let t = tasti(l.id) { chat.tasti(t, su: m.id) }
            } else if l.messaggio != nil {
                if let n = l.nuovo { di(l.id, "Riprendiamo da qui. " + n.domanda) } else { scheda(l.id) }
            }
        }
    }
    /// Le risposte da toccare alla domanda di adesso. Un "si'" qui vale come scritto: le conferme restano le stesse.
    private func tasti(_ id: UUID) -> TastiChat? {
        guard let l = lavoro(id), l.aperto, l.stato == .proposto || l.stato == .aspettaTe else { return nil }
        guard let n = l.nuovo else { return l.stato == .aspettaTe ? .init(.lavoro, [.init("Fatto", "fatto")]) : temaManca(id) ? nil : .siNo(.lavoro) }
        switch n.passo {
        case .pubblico: return .init(.lavoro, [.init("Decidi tu", "decidi tu")])
        case .nome: return n.proposte.isEmpty ? nil : .init(.lavoro, n.proposte.enumerated().map { .init($0.element, "\($0.offset + 1)") } + [.init("Altri nomi", "altri nomi")])
        case .riassunto: return .init(.lavoro, [.init("Sì, va bene cosi'", TastiChat.si)])
        case .crea, .collega: return .init(.lavoro, [.init("Fatto", "fatto")])
        case .verifica: return .siNo(.lavoro, "Sì, e' lui")
        case .applica: return .siNo(.lavoro, "Sì, metti online", "Non adesso")
        case .tema, .finito: return nil
        }
    }
    /// La scheda viva: se ce n'e' gia' una si aggiorna quella, `nuova` la rimette in fondo.
    func scheda(_ id: UUID, nuova: Bool = true) {
        guard let chat, let l = lavoro(id) else { return }
        if nuova { chat.messages.removeAll { $0.lavoro == id } }
        else if chat.messages.contains(where: { $0.lavoro == id }) { return }
        var m = ChatMessage(fromUser: false, text: l.titolo)
        m.conversazione = l.conversazione
        m.lavoro = id
        chat.messages.append(m)
        chat.save()
        cambia(id) { $0.messaggio = m.id }
    }
    @discardableResult func apri(_ l: LavoroYT) -> UUID {
        // una proposta nuova dello stesso tipo prende il posto di quella vecchia mai confermata
        for i in lavori.indices where lavori[i].conversazione == l.conversazione && lavori[i].tipo == l.tipo && lavori[i].stato == .proposto { lavori[i].stato = .annullato }
        lavori.append(l)
        salva()
        return l.id
    }

    // MARK: dalla chat

    nonisolated static func soloInfo(_ t: String) -> Bool { ComandoYouTube.soloInfo(t) }

    /// Il lavoro di cui parla l'ultima cosa detta dall'app: "si'", "no", "annulla" e le risposte valgono solo per quello.
    func inAttesa(_ c: UUID) -> UUID? {
        guard let ultimo = chat?.ultimoDetto(c) else { return nil }
        return lavori.last { $0.conversazione == c && $0.aperto && $0.messaggio == ultimo }?.id
    }
    /// Ci si sta ancora lavorando: nessun altro lo carica.
    func ciLavora(_ progetto: UUID) -> Bool { lavori.contains { $0.progetto == progetto && $0.id == attivo && $0.tipo == .rifai && $0.stato == .inCorso } }
    /// Cosa guardare in un video rifatto da un link, prima di pubblicarlo.
    func dubbio(_ progetto: UUID) -> String? { lavori.last { $0.progetto == progetto && $0.avviso != nil }?.avviso }
    func annullaDallaChat(_ c: UUID) {
        guard let id = inAttesa(c), let l = lavoro(id) else { return }
        ContestoChat.$conversazione.withValue(c) {
            // il canale scelto per sbaglio non resta collegato
            if let n = l.nuovo, n.passo == .verifica, let loc = n.locale, let store { scollega(loc, n, store) }
            annulla(id)
        }
    }

    /// true = la frase era per un lavoro su YouTube e ci pensa lui. `vista`: l'ultima cosa detta dall'app quando l'hai scritta.
    func prendi(_ testo: String, vista: UUID? = nil, store: AppStore) async -> Bool {
        guard chat != nil else { return false }
        let c = qui, miei = lavori.filter { $0.conversazione == c && $0.aperto }
        // "si'", "fatto" e le risposte valgono solo se l'ultima cosa detta dall'app e' di questo lavoro
        let mio = inAttesa(c).flatMap(lavoro)
        // "cambia nome: Miniature Magiche" corregge il canale guidato, non le copertine dei video online
        if let l = mio, l.stato == .proposto, l.nuovo != nil, CanaleGuidato.correzione(testo) != nil { await rispostaCanale(l.id, testo, store: store); return true }
        if let r = ComandoYouTube.risposta(testo) {
            // la proposta e' arrivata dopo che avevi scritto: non si indovina, si richiede
            if let l = mio, let vista, vista != l.messaggio, r == .si || r == .no {
                if l.nuovo == nil { scheda(l.id) }
                di(l.id, "Per non sbagliare te lo richiedo: " + (l.nuovo?.domanda ?? "guarda la proposta qui sopra. Va bene? \"si'\" o \"no\".")); return true
            }
            switch r {
            case .fatto:
                if let l = mio ?? miei.last(where: { $0.stato == .aspettaTe }), l.stato == .aspettaTe { await fatto(l.id, store: store); return true }
            case .riprendi:
                if let l = mio ?? miei.last(where: { $0.nuovo != nil || $0.stato == .fermato }) { await riprendi(l.id, store: store); return true }
            case .si:
                if let l = mio, l.stato == .proposto, l.nuovo.map({ $0.passo == .riassunto }) ?? true { await esegui(l.id, store: store); return true }
                if let l = mio, l.nuovo != nil, l.stato == .aspettaTe { await conferma(l.id, si: true, store: store); return true }
            case .no:
                if let l = mio {
                    // davanti a "va bene cosi'?" o ai nomi, "no" vuol dire "cambiamo qualcosa"
                    if let n = l.nuovo, l.stato == .proposto, !ComandoYouTube.lasciaStare(testo) {
                        if n.passo == .nome { await rispostaCanale(l.id, "altri nomi", store: store) }
                        else { di(l.id, n.passo == .riassunto ? "Cosa cambio? Scrivi per esempio \"cambia nome: …\", \"cambia descrizione: …\", \"cambia tono: …\" o \"cambia colori\". Se va bene com'e' scrivi \"si'\"; per lasciar perdere scrivi \"annulla\"." : n.domanda + "\nPer lasciar perdere scrivi \"annulla\".") }
                        return true
                    }
                    if l.nuovo != nil, l.stato == .aspettaTe { await conferma(l.id, si: false, store: store) } else { annulla(l.id) }
                    return true
                }
            }
        }
        if let k = ComandoYouTube.leggi(testo) {
            switch k {
            case .spiega(let s): chat?.post(s); return true
            case .rifai(let u, let nota): return await proponiRifacimento(u, nota, store, detto: testo)
            case .descritto(let passi): proponiDescritto(passi, detto: testo, store); return true
            case .canaleNuovo(let tema, let nome): await iniziaCanale(tema, nome, detto: testo, store); return true
            case .copertine(let q): await proponi(.copertine, q, [], [], detto: testo, store); return true
            case .lingue(let q, let cosa, let l): await proponi(.lingue, q, cosa, l, detto: testo, store); return true
            case .audio(let q, let l): await proponi(.audio, q, [], l, detto: testo, store); return true
            }
        }
        if let l = mio, l.tipo == .rifai, l.stato == .proposto, LinkReader.links(in: testo).isEmpty {
            if ComandoYouTube.vuoleGuardare(testo), l.daGuardare { guardalo(l.id, store: store); return true }
            if let x = ComandoYouTube.passi(testo) { racconta(l.id, x); return true }
            if temaManca(l.id), testo.count <= 120, Self.eRisposta(testo) { tema(l.id, testo); return true }
        }
        if let l = mio, l.stato == .proposto, l.nuovo != nil, Self.eRisposta(testo) { await rispostaCanale(l.id, testo, store: store); return true }
        return false
    }

    /// Le domande del canale nuovo aperte adesso.
    func guidaAperta(_ c: UUID) -> UUID? { inAttesa(c).flatMap(lavoro).flatMap { $0.stato == .proposto && $0.nuovo != nil ? $0.id : nil } }
    /// Si e' parlato d'altro: la domanda si rifa', cosi' la prossima risposta vale. Non sopra un'altra domanda.
    func riproponi(_ id: UUID, in c: UUID) {
        guard !Task.isCancelled, let l = lavoro(id), l.stato == .proposto, let n = l.nuovo, inAttesa(c) == nil, chat?.domanda(in: c) == nil else { return }
        di(id, "Torniamo al canale nuovo. " + n.domanda)
    }

    /// Durante le domande sul canale nuovo tutto e' una risposta, tranne un ordine chiaro per l'app o un link.
    static func eRisposta(_ s: String) -> Bool {
        guard s.count <= 1_200, LinkReader.links(in: s).isEmpty else { return false }
        let t = ScriptParser.fold(s).trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasSuffix("?") || t.contains("autopilota") || t.range(of: #"^(?:aspett\w+|un (?:attimo|momento)|attendi|ciao|buongiorno|buonasera|grazie)(?: (?:un (?:attimo|momento|po')|mi|per favore))*[ .!]*$"#, options: .regularExpression) != nil { return false }
        // i comandi del piano restano del piano; "decidi tu" invece e' la risposta che suggerisce la domanda
        switch ComandoPiano.leggi(s) {
        case .decide(.lui)?: if t.range(of: #"^(?:decidi|pensaci) tu[ .!]*$"#, options: .regularExpression) == nil { return false }
        case .proponi?, .mostra?, .oggi?, .decide?, .detta?, .fissa?, .sposta?, .serie?, .rubrica?, .quota?, .commenti?, .controlla?, .playlist?, .titolo?, .quanti?: return false
        default: break
        }
        let q = ChatBrain.quickIntent(s)?.name
        if OrdineChiaro.rifai(s) || ["pubblica", "autopilota", "calendario", "statistiche", "addestra"].contains(q) { return false }
        return !(["crea_short", "crea_lungo", "crea_storia"].contains(q) && t.range(of: #"^(?:ok |dai )?(?:fai|fammi|crea|prepara|genera|racconta|facciamo)"#, options: .regularExpression) != nil)
    }

    func annulla(_ id: UUID) {
        let era = lavoro(id)
        cambia(id) { $0.stato = .annullato; $0.adesso = nil }
        guard let era else { return }
        if let n = era.nuovo, n.locale == nil, let f = n.foto ?? n.copertina { try? FileManager.default.removeItem(at: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(f).deletingLastPathComponent()); cambia(id) { $0.nuovo?.foto = nil; $0.nuovo?.copertina = nil } }
        di(id, era.nuovo?.passo == .applica ? "Va bene, online non cambio niente." : era.tipo == .canale && era.nuovo?.locale != nil ? "Va bene, mi fermo qui. Il canale \"\(era.nuovo?.nome ?? "")\" resta nell'app con i suoi testi: quando vuoi, collegalo da Canali." : "Va bene, non faccio niente.")
    }

    /// Dai tasti della scheda: passa dalla coda della chat, uno alla volta come il resto.
    func accoda(_ id: UUID) {
        guard let chat, let l = lavoro(id), l.aperto, attivo != id, chat.corrente?.azione?.value != id.uuidString, !chat.coda.contains(where: { $0.azione?.value == id.uuidString }) else { return }
        if chat.corrente != nil || store?.libero == false { adesso(id, "In coda: comincio appena l'app e' libera") }
        chat.coda.append(InAttesa(conversazione: l.conversazione, testo: l.titolo, azione: .init(name: Self.azione, value: id.uuidString), tuttoLibero: true))
        chat.salvaConversazioni()
        chat.avanti()
    }
    func tastoFatto(_ id: UUID) { guard let store, let l = lavoro(id) else { return }; Task { await ContestoChat.$conversazione.withValue(l.conversazione) { await fatto(id, store: store) } } }

    /// Il "si'" (o Riprendi): da qui si lavora davvero.
    func esegui(_ id: UUID, store: AppStore) async {
        guard let l = lavoro(id), l.aperto, attivo == nil else { return }
        // scrivere, tradurre e disegnare usano la stessa memoria dei video: prima finisce quello che c'e'
        if l.tipo != .canale, !store.libero {
            chat?.rimanda(.init(name: Self.azione, value: id.uuidString), detto: l.titolo, "Va bene. Adesso l'app sta finendo un altro lavoro: comincio appena e' libera.")
            return
        }
        attivo = id
        defer { attivo = nil }
        cambia(id) { $0.righe.removeAll { $0 == Self.fermatoDaTe }; $0.riprendiDal = nil; $0.adesso = nil }
        switch l.tipo {
        case .rifai: await rifai(id, store)
        case .canale: await avantiCanale(id, store)
        case .copertine, .lingue: await manda(id, store)
        case .audio: await audio(id, store)
        }
        if Task.isCancelled, lavoro(id)?.stato == .inCorso { cambia(id) { $0.stato = .fermato; $0.adesso = nil; $0.righe.append(Self.fermatoDaTe) } }
    }
    private func riprendi(_ id: UUID, store: AppStore) async {
        guard let l = lavoro(id) else { return }
        if l.stato == .proposto { scheda(id); if let n = l.nuovo { di(id, n.domanda) }; return }
        if l.stato == .aspettaTe { scheda(id); if let n = l.nuovo { di(id, n.domanda) }; return }
        await esegui(id, store: store)
    }

    // MARK: - 1. Rifare un video da un link

    private func proponiRifacimento(_ url: URL?, _ nota: String, _ store: AppStore, detto: String) async -> Bool {
        guard let chat else { return false }
        // "rifallo" senza link: l'ultimo mandato in questa conversazione
        guard let u = url ?? chat.messages.di(qui).reversed().filter(\.fromUser).prefix(12).lazy.flatMap({ LinkReader.links(in: $0.text) }).first(where: { LinkVideo.leggi($0) != .sito }) else {
            guard url == nil else { return false }
            chat.post("Mandami il link del video da cui partire (YouTube: Condividi, Copia link). Se e' un file, mandamelo dal rullino con il tasto +.")
            return true
        }
        func no(_ p: VideoPubblico.Problema) -> Bool { chat.post(p.localizedDescription); return true }
        let id: String, short: Bool
        switch LinkVideo.leggi(u) {
        case .video(let i, let s): (id, short) = (i, s)
        case .playlist: return no(.playlist)
        case .canale: return no(.canale)
        case .altroYouTube: return no(.nonVideo)
        case .social(let s): return no(.social(s))
        case .sito: return no(.sito)
        }
        let collegati = store.channels.filter(\.isConnected)
        let mioProgetto = store.projects.first { $0.youtubeVideoId == id }
        let lettore = mioProgetto.flatMap { store.channel($0.channelId) } ?? chat.canaleDellaChat(detto: "", store: store).flatMap { $0.isConnected ? $0 : nil } ?? collegati.first
        let v: VideoPubblico
        do { v = try await VideoPubblico.prendi(id, short: short, token: await token(lettore)) }
        catch { if !Task.isCancelled { chat.post(error.localizedDescription) }; return true }
        let subito = ComandoYouTube.vuoleGuardare(detto)
        // la pagina si apre nel pannello e la freccia la scorre: solo guardare, nessun clic
        if store.busy == nil { AgentBrowser.shared.conversazione = qui; AgentBrowser.shared.show(LinkVideo.indirizzo(id, short: short)) }
        let mio = mioProgetto != nil || collegati.contains { $0.youtubeChannelId == v.canaleId && v.canaleId != nil }
        let p = PianoRifacimento.fai(v, mio: mio, nota: nota, canali: store.channels.map(\.title))
        guard !ScriptParser.content(p.tema).isEmpty else { chat.post("Dal titolo non capisco di cosa parla il video. Dimmelo tu, per esempio: \"fammi uno Short su…\"."); return true }
        var l = LavoroYT(tipo: .rifai, titolo: mio ? "Rifaccio il tuo video" : "Un video nostro sullo stesso tema", conversazione: qui)
        l.video = v; l.piano = p; l.righe = p.scheda(v); l.link = LinkVideo.indirizzo(id, short: short).absoluteString; l.progetto = nil
        l.canaleId = (mioProgetto.flatMap { store.channel($0.channelId) } ?? chat.canaleDellaChat(detto: nota, store: store) ?? store.channels.first { $0.contentMix != .shorts } ?? store.channels.first)?.id
        // piu' link insieme: la sequenza viene dal primo, gli altri aiutano a capire che tipo di video vuole
        var altri: [String] = []
        for x in LinkReader.links(in: detto) where altri.count < 3 { if case .video(let i, let s) = LinkVideo.leggi(x), i != id, let w = try? await VideoPubblico.prendi(i, short: s, token: await token(lettore)) { altri.append(w.titolo) } }
        if !altri.isEmpty { l.altri = altri; l.righe.append("Seguo la sequenza del primo. Dagli altri (\(altri.map { "\"\($0.prefix(50))\"" }.joined(separator: ", "))) prendo solo il tipo di video") }
        l.rifaiScaletta()
        // lingua chiesta: un canale che la parla, se la conversazione non ne ha gia' uno; altrimenti si dice com'e'
        if let x = p.lingua, mioProgetto == nil, chat.canaleDellaChat(detto: nota, store: store) == nil, let c = store.channels.first(where: { $0.language.lowercased().hasPrefix(x) }) { l.canaleId = c.id }
        if let c = l.canaleId.flatMap({ store.channel($0) }) {
            l.righe.append("Canale: \(c.title)")
            if let x = p.lingua, !c.language.lowercased().hasPrefix(x), let nome = Traduttore.lingua(x)?.nome.lowercased() {
                l.righe.append("Lingua: lo scrivo in \(Traduttore.lingua(c.language)?.nome.lowercased() ?? c.language), quella del canale. Quando e' online scrivi \"metti le lingue in \(nome)\" per titolo e sottotitoli, e \"prepara gli audio in \(nome)\" per la voce")
            }
        }
        let nuovo = apri(l)
        scheda(nuovo)
        if subito, lavoro(nuovo)?.daGuardare == true { di(nuovo, Self.comeVedo) }
        return true
    }

    private func token(_ c: Channel?) async -> String? {
        guard let c, c.isConnected else { return nil }
        return try? await GoogleAuth.shared.accessToken(for: c)
    }

    private func rifai(_ id: UUID, _ store: AppStore) async {
        guard let chat, let l = lavoro(id), let v = l.video, let p = l.piano else { return }
        guard let c = l.canaleId.flatMap({ store.channel($0) }) ?? store.channels.first else { di(id, "Prima serve un canale: dimmi \"creiamo un canale nuovo\"."); return }
        guard store.puoProdurre(c, .utente) else { return }
        cambia(id) { $0.stato = .inCorso; $0.adesso = "Cerco le fonti" }
        chat.corrente?.azione = .init(name: p.lungo ? "crea_lungo" : "crea_short", topic: p.tema)   // "pubblica" detto adesso aspetta questo video
        func fallito(_ t: String) { cambia(id) { $0.stato = .fermato; $0.adesso = nil }; di(id, t) }
        // il copione c'era gia' (app chiusa a meta'): resta solo il rendering
        if let y = l.progetto, let gia = store.projects.first(where: { $0.id == y }) { await finisci(id, gia, p, nil, store); return }
        guard let s = await riconosci(id, store) ?? l.scaletta else { return }
        // un duello: campioni, nomi e luogo dell'app, con la sequenza dell'esempio
        if s.ossatura == .duello {
            adesso(id, "Scrivo il duello")
            switch await store.createStory(Self.duello(p, s), channel: c, long: !v.short) {
            case .no(let t), .soloFatti(_, let t): if !Task.isCancelled { fallito("Non ho fatto il video. \(t)") }
            case .fatto(var x, let chi):
                if AntiCopia.titoloCopiato(x.youtubeTitle, v.titolo), let t = AntiCopia.titolo(x.shots.map(\.narration), tema: x.topic, non: v.titolo) { x.youtubeTitle = t }
                if Self.metti(s, su: &x, canale: c).cambiato { await store.team.traduttore(&x, channel: c); await MLXEngine.shared.unload() }
                store.update(x)
                cambia(id) { $0.progetto = x.id; $0.righe.append(chi) }
                await finisci(id, x, p, nil, store)
            }
            return
        }
        // fonti vere sull'argomento, lette nel pannello
        var pagine: [LinkReader.Page] = []
        // per un video nostro no: con le pagine createProject lascerebbe da parte il vecchio testo
        if !p.mio { for r in await WebFinder.search(p.tema, language: c.language).filter({ !LinkReader.isYouTube($0.url) }).prefix(2) { if Task.isCancelled { return }; if let g = await chat.guarda(r.url) { pagine.append(g) } } }
        // solo se il video e' nostro il vecchio testo entra nel lavoro nuovo
        var mioTesto = ""
        if p.mio {
            let vecchio = store.projects.first { $0.youtubeVideoId == v.id }?.shots.map(\.narration).joined(separator: "\n") ?? ""
            mioTesto = "\n\nTESTO DEL MIO VIDEO DA RIFARE (tieni le stesse informazioni, migliora l'inizio e la chiarezza):\n" + (vecchio.isEmpty ? "\(v.titolo)\n\(v.descrizione.prefix(1_500))" : String(vecchio.prefix(3_000)))
        }
        var fatto: VideoProject?, avviso: String?, pulito = false
        for giro in 0..<2 {
            adesso(id, giro == 0 ? "Scrivo il copione" : "Il testo somigliava troppo: lo riscrivo da capo")
            guard var x = await store.createProject(channel: c, topic: p.tema, kind: p.lungo ? .long : .short, extraResearch: mioTesto, pagine: pagine, guida: p.guida(v) + "\n" + s.guida()) else {
                let perche = store.createFailure
                if !Task.isCancelled { fallito("Non ho fatto il video. \(perche)") }
                return
            }
            if Task.isCancelled { return }
            if p.mio { fatto = x; break }
            let righe = x.shots.map(\.narration), e = AntiCopia.controlla(titolo: x.youtubeTitle, righe: righe, descrizione: AppStore.agentDescription(x), con: v)
            // poche righe uguali si tolgono, tante vogliono dire copione da rifare
            let tolte = e.righe.count
            if tolte > 0, tolte * 4 <= righe.count, righe.count - tolte >= 4 { for i in e.righe.reversed() { x.shots.remove(at: i) } }
            else if tolte > 0 {
                store.projects.removeAll { $0.id == x.id }; store.save()
                if giro == 1 { fallito("Il testo veniva troppo simile a quello del video di partenza, anche riscritto: l'ho buttato. Dimmi un taglio diverso, per esempio \"come questo ma sui…\"."); return }
                continue
            }
            if e.titolo {
                let nostre = x.shots.map(\.narration)
                var t = AntiCopia.titolo(nostre, tema: p.tema, non: v.titolo) ?? ""
                if t.isEmpty {
                    guard let r = AntiCopia.titoloDiRiserva(nostre, canale: c.title, numero: store.projects.filter { $0.channelId == c.id }.count, non: v.titolo) else { store.update(x); fallito("Il titolo veniva uguale a quello del video di partenza. Il copione e' nella scheda Video: scrivi li' il titolo."); return }
                    t = r; avviso = "Il titolo e' provvisorio, preso dal copione: quello proposto somigliava troppo. Sistemalo nella scheda Video."
                }
                x.youtubeTitle = t + (x.youtubeTitle.lowercased().contains("#shorts") ? " #Shorts" : "")
            }
            if e.descrizione { x.description = x.description.replacingOccurrences(of: AppStore.agentDescription(x), with: x.shots.prefix(2).map(\.narration).joined(separator: " ")) }
            // la copertina era scritta sul titolo di prima, e le traduzioni valgono solo per il testo di prima
            if e.titolo || !e.righe.isEmpty { adesso(id, "Rifaccio le parole della copertina"); await store.team.copertinista(&x, channel: c) }
            var k = x.copertina ?? Copertina()
            k.testi = AntiCopia.testiCopertina(x, non: v.titolo)
            x.copertina = k
            if e != .init() { await store.team.traduttore(&x, channel: store.channel(c.id) ?? c); await MLXEngine.shared.unload() }
            if Task.isCancelled { return }
            store.update(x)
            pulito = AntiCopia.controlla(titolo: x.youtubeTitle, righe: x.shots.map(\.narration), descrizione: AppStore.agentDescription(x), con: v).pulito
            if !pulito { avviso = "Qualche frase somiglia ancora a quelle del video di partenza: rileggilo nella scheda Video prima di pubblicarlo." }
            fatto = x
            break
        }
        guard var x = fatto else { return }
        adesso(id, "Metto la scaletta dell'esempio")
        if Self.metti(s, su: &x, canale: c).cambiato { await store.team.traduttore(&x, channel: store.channel(c.id) ?? c); await MLXEngine.shared.unload() }
        if Task.isCancelled { return }
        store.update(x)
        cambia(id) { $0.progetto = x.id; $0.avviso = avviso; $0.adesso = "Voce, immagini 3D e copertina"; $0.righe.append("Copione nuovo: \"\(x.youtubeTitle)\"" + (p.mio || !pulito ? "" : " (controllato: titolo e frasi non sono copiati)")) }
        await finisci(id, x, p, avviso, store)
    }
    private func finisci(_ id: UUID, _ v: VideoProject, _ p: PianoRifacimento, _ avviso: String?, _ store: AppStore) async {
        adesso(id, "Voce, immagini 3D e copertina")
        if v.status != .rendered { await store.render(v) }
        let x = store.projects.first { $0.id == v.id } ?? v
        if Task.isCancelled { return }
        guard x.status == .rendered else { cambia(id) { $0.stato = .fermato; $0.adesso = nil }; di(id, "Il rendering non e' riuscito: \(x.lastError ?? "errore sconosciuto"). Il copione e' salvo nella scheda Video."); return }
        cambia(id) { $0.stato = .fatto; $0.adesso = nil }
        chat?.chiediUscita(x, store: store, prima: "Pronto." + (lavoro(id)?.scaletta.map { " " + $0.esito(x) } ?? "") + (avviso.map { " " + $0 } ?? "") + (x.fiction == true ? " E' segnato come finzione." : x.factsChecked == true ? "" : " Ricontrolla i fatti prima di pubblicarlo.") + (x.soloWikipedia ? " Li ho trovati solo su Wikipedia." : ""))
    }

    // MARK: - 2. Canale nuovo

    private func iniziaCanale(_ tema: String?, _ nome: String?, detto: String, _ store: AppStore) async {
        if tema == nil, nome == nil, let l = lavori.last(where: { $0.conversazione == qui && $0.nuovo != nil && [.proposto, .aspettaTe, .fermato].contains($0.stato) }) {
            scheda(l.id)
            di(l.id, "Avevamo gia' cominciato un canale\(l.nuovo.map { $0.tema.isEmpty ? "" : " su \($0.tema)" } ?? ""): riprendo da li' (per ricominciare scrivi \"annulla\").\n\n" + (l.nuovo?.domanda ?? ""))
            return
        }
        var l = LavoroYT(tipo: .canale, titolo: "Canale nuovo", conversazione: qui)
        l.nuovo = CanaleGuidato(tema: tema, nome: nome, detto: detto)
        let id = apri(l)
        di(id, l.nuovo!.domanda)
    }

    private func rispostaCanale(_ id: UUID, _ testo: String, store: AppStore) async {
        guard var n = lavoro(id)?.nuovo else { return }
        let r = n.rispondi(testo)
        cambia(id) { $0.nuovo = n }
        switch r {
        case .annulla: annulla(id)
        case .chiedi(let d): di(id, d)
        case .altriNomi: await proponiNomi(id, altri: true, store); di(id, lavoro(id)?.nuovo?.domanda ?? "")
        case .avanti, .aggiorna:
            switch n.passo {
            case .nome: await proponiNomi(id, altri: false, store); di(id, lavoro(id)?.nuovo?.domanda ?? "")
            case .riassunto: await riassumi(id, store)
            default: di(id, n.domanda)
            }
        }
    }

    private func proponiNomi(_ id: UUID, altri: Bool, _ store: AppStore) async {
        guard let n = lavoro(id)?.nuovo else { return }
        var nomi: [String] = []
        if let e = store.engine {
            struct R: Decodable { let nomi: [String] }
            let s = "Inventi nomi per canali YouTube: corti (1-3 parole), facili da ricordare, senza numeri, mai nomi di canali o marchi che esistono. Rispondi solo con JSON: {\"nomi\": [\"...\"]}"
            if let o = try? await e.complete(system: s, prompt: "Tema: \(n.tema)\nPubblico: \(n.pubblico)\nLingua: \(n.nomeLingua)\nProponi 6 nomi." + (n.proposte.isEmpty ? "" : "\nDiversi da: \(n.proposte.joined(separator: ", "))")),
               let r = try? JSONExtract.object(R.self, from: o) { nomi = CanaleGuidato.nomiBuoni(r.nomi, gia: n.proposte) }
        }
        nomi = Array((nomi + CanaleGuidato.nomi(n.tema, gia: n.proposte + nomi, giro: altri ? n.proposte.count / 4 : 0)).prefix(4))
        var presi: [String] = []
        if let t = await token(store.channels.first(where: \.isConnected)) { for x in nomi where await LavoriYouTube.occupato(CanaleGuidato.handle(x), token: t) == true { presi.append(x) } }
        cambia(id) { $0.nuovo?.proposte = nomi; $0.nuovo?.occupati = presi }
    }

    /// Prepara testi, immagini e idee e mostra tutto insieme.
    private func riassumi(_ id: UUID, _ store: AppStore) async {
        guard var n = lavoro(id)?.nuovo else { return }
        var c = bozza(n)
        if n.descrizione.isEmpty {
            if store.engine != nil, let b = await store.team.brand(channel: c, bestTitles: [], trending: []), !b.description.isEmpty { n.descrizione = String(b.description.prefix(1_000)); n.parole = Array(b.keywords.prefix(12)) }
            else { n.descrizione = n.descrizioneDiRiserva; n.parole = n.paroleDiRiserva }
        }
        if n.idee.isEmpty, store.engine != nil { c = bozza(n); n.idee = Array(await store.team.strategist(channel: c, history: [], count: 5).prefix(5)) }
        await MLXEngine.shared.unload()
        let dir = "Canali nuovi/\(id.uuidString.prefix(8))", u = store.docs.appendingPathComponent(dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        let col = Palette.all[n.colori % Palette.all.count].1
        if let d = FotoProfilo.fai(n.nome, palette: col), (try? d.write(to: u.appendingPathComponent("foto-profilo.jpg"), options: .atomic)) != nil { n.foto = dir + "/foto-profilo.jpg" }
        if let d = BannerMaker.make(title: n.nome, tagline: String(n.tema.prefix(45)), palette: col), (try? d.write(to: u.appendingPathComponent("copertina.jpg"), options: .atomic)) != nil { n.copertina = dir + "/copertina.jpg" }
        if Task.isCancelled { return }
        let voce = VoiceModelStore.isReady ? "naturale, in \(n.nomeLingua)" : "in \(n.nomeLingua) (la voce naturale si scarica da Impostazioni)"
        cambia(id) { $0.nuovo = n; $0.titolo = "Canale nuovo: \(n.nome)"; $0.righe = n.scheda(voce: voce) }
        scheda(id)
    }
    private func bozza(_ n: CanaleGuidato) -> Channel {
        var c = Channel(title: n.nome)
        c.niche = n.tema; c.tone = n.tono; c.language = n.lingua; c.palette = Palette.all[n.colori % Palette.all.count].1
        c.brief = "Pubblico: \(n.pubblico). Tema: \(n.tema)."
        return c
    }

    private func avantiCanale(_ id: UUID, _ store: AppStore) async {
        guard var n = lavoro(id)?.nuovo else { return }
        switch n.passo {
        case .riassunto:
            var c = bozza(n)
            c.plan = n.idee.isEmpty ? nil : n.idee
            store.update(c)
            store.writeChannelFolder(c)
            n.locale = c.id; n.inizio = Date(); n.giaMiei = store.channels.map(\.youtubeChannelId).filter { !$0.isEmpty }; n.passo = .crea
            cambia(id) { $0.nuovo = n; $0.stato = .aspettaTe; $0.canaleId = c.id; $0.righe.append("Fatto nell'app. Adesso tocca a te: YouTube non lascia creare canali alle app.") }
            scheda(id)
            guida = GuidaAperta(lavoro: id, voce: nil)
        case .crea, .collega, .verifica: await collegaNuovo(id, store)
        case .applica: await applica(id, store)
        default: if let l = lavoro(id) { di(id, l.nuovo?.domanda ?? "") }
        }
    }

    /// "Fatto": il canale c'e', adesso si collega con l'accesso ufficiale e si controlla che sia quello giusto.
    private func collegaNuovo(_ id: UUID, _ store: AppStore) async {
        guard let n = lavoro(id)?.nuovo, let loc = n.locale else { return }
        guard store.channel(loc) != nil else { cambia(id) { $0.stato = .annullato }; di(id, "Il canale non c'e' piu' nell'app: dimmi \"creiamo un canale nuovo\" per rifarlo."); return }
        cambia(id) { $0.stato = .aspettaTe; $0.nuovo?.passo = .collega; $0.adesso = "Aspetto l'accesso di Google" }
        if store.channel(loc)?.isConnected != true {
            di(id, n.domandaCollega)
            store.erroreChat = nil
            try? await Task.sleep(nanoseconds: 700_000_000)   // la guida finisce di chiudersi prima dell'accesso
            await store.connectChannel(into: loc, istruisci: false)     // le istruzioni vengono alla fine della guida
        }
        adesso(id, nil)
        guard let c = store.channel(loc), c.isConnected else {
            let e = store.erroreChat; store.erroreChat = nil
            // accesso riuscito ma su un canale che l'app aveva gia'
            di(id, (e.map { "Non collegato: \($0)" } ?? "Hai scelto un canale che era gia' collegato, non quello nuovo.") + "\nScrivi \"fatto\" per riprovare e scegli **\(n.nome)**.")
            return
        }
        let nato = await token(c).asyncMap { await LavoriYouTube.nascita(c.youtubeChannelId, token: $0) } ?? nil
        switch n.riconosci(id: c.youtubeChannelId, titolo: c.title, creato: nato) {
        case .nuovo:
            cambia(id) { $0.nuovo?.passo = .applica; $0.nuovo?.youtube = c.youtubeChannelId; $0.righe.append("Collegato: \(c.title)\(nato == nil ? "" : ", creato adesso")") }
            di(id, "E' lui: **\(c.title)** e' collegato.\n" + (lavoro(id)?.nuovo?.domanda ?? ""), link: YouTubeLinks.channel(c.youtubeChannelId).absoluteString)
        case .dubbio(let d):
            cambia(id) { $0.nuovo?.passo = .verifica; $0.nuovo?.youtube = c.youtubeChannelId }
            di(id, "Ho collegato un canale, ma \(d). E' quello giusto? \"si'\" lo uso, \"no\" lo scollego.")
        case .vecchio:
            scollega(loc, n, store)
            di(id, "Hai scelto un canale che avevi gia'. Scrivi \"fatto\" e scegli **\(n.nome)**.")
        }
    }
    private func scollega(_ loc: UUID, _ n: CanaleGuidato, _ store: AppStore) {
        guard var c = store.channel(loc) else { return }
        Keychain.delete(loc)
        c.youtubeChannelId = ""; c.accountEmail = ""; c.thumbnailURL = ""; c.title = n.nome
        store.update(c)
    }

    /// Un si' o un no mentre si aspetta l'utente.
    private func conferma(_ id: UUID, si: Bool, store: AppStore) async {
        guard let n = lavoro(id)?.nuovo else { return }
        switch (n.passo, si) {
        case (.verifica, true): cambia(id) { $0.nuovo?.passo = .applica }; di(id, lavoro(id)?.nuovo?.domanda ?? "")
        case (.verifica, false):
            if let loc = n.locale { scollega(loc, n, store) }
            cambia(id) { $0.nuovo?.passo = .crea; $0.nuovo?.youtube = nil }
            di(id, "Scollegato. Scrivi \"fatto\" quando vuoi riprovare con **\(n.nome)**.")
        case (.applica, true): await esegui(id, store: store)
        case (.applica, false):
            if fuori(id, store) { return }
            cambia(id) { $0.stato = .fatto; $0.nuovo?.passo = .finito }
            di(id, "Va bene, online non cambio niente. Il canale e' collegato: dimmi \"fai uno Short\" quando vuoi partire.")
            if let loc = n.locale { await store.invitaIstruzioni(loc) }
        case (_, true): di(id, n.domanda)
        case (_, false): annulla(id)
        }
    }

    /// Il canale e' stato tolto o scollegato da Canali mentre si aspettava: si dice e si torna al passo giusto.
    private func fuori(_ id: UUID, _ store: AppStore) -> Bool {
        guard let n = lavoro(id)?.nuovo, n.passo == .applica else { return false }
        guard let c = n.locale.flatMap({ store.channel($0) }) else {
            cambia(id) { $0.stato = .annullato; $0.adesso = nil }
            di(id, "Il canale **\(n.nome)** non c'e' piu' nell'app, quindi mi fermo qui. Su YouTube non ho cambiato niente. Per rifarlo scrivi \"creiamo un canale nuovo\".")
            return true
        }
        if c.isConnected { return false }
        cambia(id) { $0.stato = .aspettaTe; $0.adesso = nil; $0.nuovo?.passo = .crea }
        di(id, "Il canale non e' piu' collegato: scrivi \"fatto\" e lo ricolleghiamo.")
        return true
    }
    private func applica(_ id: UUID, _ store: AppStore) async {
        if fuori(id, store) { return }
        guard let n = lavoro(id)?.nuovo, let c = n.locale.flatMap({ store.channel($0) }) else { return }
        guard c.youtubeChannelId == n.youtube else { cambia(id) { $0.nuovo?.passo = .crea }; di(id, "Il canale collegato e' cambiato: scrivi \"fatto\" e ricontrollo."); return }
        cambia(id) { $0.stato = .inCorso; $0.adesso = "Mando i testi con l'API di YouTube" }
        do {
            let t = try await GoogleAuth.shared.accessToken(for: c)
            if !n.fatti.contains("testi") {
                // canale appena nato, i testi li hai confermati nel riassunto: non c'e' un "prima" da ricontrollare
                try await YouTubeGestione.cambiaCanale(c.youtubeChannelId, descrizioneVista: nil, paroleViste: nil, descrizione: n.descrizione, parole: YouTubeAPI.keywordString(n.parole), lingua: String(n.lingua.prefix(2)), token: t)
                cambia(id) { $0.nuovo?.fatti.append("testi"); $0.righe.append("YouTube ha accettato descrizione e parole chiave") }
            }
            try Task.checkCancellation()
            if !n.fatti.contains("copertina"), let f = n.copertina {
                adesso(id, "Mando la copertina con l'API di YouTube")
                _ = try await YouTubeAPI.uploadBanner(file: store.docs.appendingPathComponent(f), token: t)    // la carica e la mette
                cambia(id) { $0.nuovo?.fatti.append("copertina"); $0.righe.append("YouTube ha accettato la copertina") }
            }
            cambia(id) { $0.stato = .fatto; $0.adesso = nil; $0.nuovo?.passo = .finito; $0.link = YouTubeLinks.channel(c.youtubeChannelId).absoluteString }
            di(id, "**\(c.title)** e' pronto." + (n.idee.isEmpty ? "" : " I primi \(n.idee.count) video sono nel suo calendario.") + " Per ora i video escono \(c.privacy.label.lowercased()): lo cambi in Canali. Apri la sua conversazione dal menu e scrivi \"fai uno Short\".")
            mostra(YouTubeLinks.channel(c.youtubeChannelId), store)
            await store.invitaIstruzioni(c.id)
        } catch {
            guard !Task.isCancelled else { return }
            cambia(id) { $0.stato = .aspettaTe; $0.adesso = nil }
            di(id, "YouTube non ha accettato tutto: \(error.localizedDescription) Quello gia' fatto resta. Scrivi \"si'\" per riprovare.")
        }
    }

    // MARK: - 3. Copertine, lingue, audio

    private func proponi(_ tipo: LavoroYT.Tipo, _ q: Quali, _ cosa: Set<ComandoYouTube.Cosa>, _ lingue: [String], detto: String, _ store: AppStore) async {
        guard let chat else { return }
        let c = chat.canaleDellaChat(detto: detto, store: store)
        let online = store.projects.compactMap { p -> LavoriYouTube.Online? in
            guard let y = p.youtubeVideoId, c == nil || p.channelId == c?.id, let k = store.channel(p.channelId), k.isConnected else { return nil }
            return .init(progetto: p.id, youtube: y, titolo: p.youtubeTitle, data: p.publishAt ?? p.createdAt, canale: p.channelId)
        }
        guard !online.isEmpty else {
            let pronti = store.projects.contains { $0.status == .rendered && (c == nil || $0.channelId == c?.id) }
            chat.post(pronti ? "Non c'e' ancora nessun video online a cui metterle. Quando ne pubblichi uno, copertina e lingue partono da sole." : "Non vedo video pubblicati con l'app su un canale collegato. Posso farlo solo per i video fatti qui.")
            return
        }
        let v = LavoriYouTube.scegli(q, da: online)
        guard !v.isEmpty else {
            chat.post("Non trovo quel video fra quelli pubblicati con l'app. Gli ultimi sono:\n" + LavoriYouTube.scegli(.ultimi(5), da: online).map { "• \($0.titolo)" }.joined(separator: "\n")); return
        }
        // cosa c'e' gia' su YouTube lo dice YouTube (1 unita' ogni 50 video)
        var stato: [String: LavoriYouTube.Stato] = [:]
        for (k, gruppo) in Dictionary(grouping: v, by: \.canale) { if let t = await token(store.channel(k)), let s = try? await LavoriYouTube.stati(gruppo.map(\.youtube), token: t) { stato.merge(s) { a, _ in a } } }
        func base(_ o: LavoriYouTube.Online) -> String { String((store.channel(o.canale)?.language ?? "it").prefix(2)).lowercased() }
        func sue(_ o: LavoriYouTube.Online) -> [String] { lingue.isEmpty ? store.channel(o.canale).map { Traduttore.richieste($0).map(\.id) } ?? [] : lingue }
        if tipo != .copertine, cosa != [.sottotitoli], v.allSatisfy({ sue($0).isEmpty }) {
            chat.post("In quali lingue? Per esempio: \"\(tipo == .audio ? "prepara gli audio" : "metti le lingue") in inglese e spagnolo\". Poi le tengo anche per i prossimi video del canale."); return
        }
        var l = LavoroYT(tipo: tipo, titolo: "", conversazione: qui)
        l.lingue = lingue
        switch tipo {
        case .copertine: l.voci = LavoriYouTube.copertine(v, q, stato: stato)
        case .lingue: l.voci = LavoriYouTube.lingue(v, q, cosa: cosa, lingue: sue, base: base, stato: stato) { o, x in
            store.projects.first { $0.id == o.progetto }.flatMap { p in store.channel(o.canale).map { LavoriYouTube.giaMandati(p, $0, x) } } ?? false
        }
        default: l.voci = LavoriYouTube.audio(v, lingue: sue, base: base)
        }
        guard !l.voci.isEmpty else { chat.post("Su YouTube \(tipo == .copertine ? "le copertine" : "queste lingue") ci sono gia' per tutti. Se vuoi rimandarle scrivi \"a tutti\" o \"agli ultimi 3\"."); return }
        let quanti = Set(l.voci.compactMap(\.video)).count, video = quanti == 1 ? "1 video" : "\(quanti) video"
        switch tipo {
        case .copertine: l.titolo = "Copertine per \(video)"
        case .lingue: l.titolo = (cosa == [.sottotitoli] ? "Sottotitoli" : "Altre lingue") + " per \(video)"
        default: l.titolo = "Audio in altre lingue per \(video)"
        }
        l.righe = [tipo == .audio ? "I file li faccio io. Per caricarli YouTube non ha un comando per le app: ti apro la pagina giusta e ti guido, un file alla volta." : "Lo faccio con l'API ufficiale di YouTube, non cliccando nelle pagine: qui vedi la risposta vera per ogni riga."]
        if !lingue.isEmpty { l.righe.append("Da ora tengo queste lingue anche per i prossimi video del canale.") }
        if tipo == .copertine { l.righe.append("Mando quelle scelte nella scheda Video, al posto di quelle che ci sono adesso. Se ne vuoi una diversa, prima cambiala li'.") }
        if l.voci.contains(where: { $0.cosa.hasPrefix("sottotitoli") }), Set(v.map(\.canale)).contains(where: { k in store.channel(k).map { !GoogleAuth.puoSottotitoli($0) } ?? false }) { l.righe.append("Per i sottotitoli Google ti chiedera' un permesso in piu': si apre il suo accesso.") }
        if let s = LavoriYouTube.spiegaQuota(l.voci) { l.righe.append(s) }
        scheda(apri(l))
    }

    /// Le lingue nominate nella frase entrano nel canale (confermate con la scheda), altrimenti il Traduttore le ignorerebbe.
    private func aggiungiLingue(_ l: LavoroYT, _ store: AppStore) {
        guard !l.lingue.isEmpty else { return }
        for k in Set(l.voci.compactMap { v in store.projects.first { $0.id == v.video }?.channelId }) {
            guard var c = store.channel(k) else { continue }
            let nuove = l.lingue.filter { !(c.lingueExtra ?? []).contains($0) && $0 != String(c.language.prefix(2)).lowercased() }
            if !nuove.isEmpty { c.lingueExtra = (c.lingueExtra ?? []) + nuove; store.update(c) }
        }
    }

    private func manda(_ id: UUID, _ store: AppStore) async {
        guard let l = lavoro(id) else { return }
        cambia(id) { $0.stato = .inCorso; for i in $0.voci.indices where $0.voci[i].stato == .fallita { $0.voci[i].stato = .daFare } }
        aggiungiLingue(l, store)
        let tempo = TempoInPiu("lavori-youtube")
        defer { tempo.fine() }
        var chiesto: Set<UUID> = [], tradotti: Set<UUID> = [], inSospeso = false
        for v in lavoro(id)?.voci.filter({ $0.stato == .daFare }) ?? [] {
            if Task.isCancelled { return }
            guard let pid = v.video, let y = v.youtube, var p = store.projects.first(where: { $0.id == pid }), let c0 = store.channel(p.channelId), c0.isConnected else { voce(id, v.id, .saltata, "video o canale non piu' collegato"); continue }
            adesso(id, v.testo)
            var c = c0
            // quello che manca si prepara adesso
            if v.cosa == "copertina", p.thumbnailFile.map({ !FileManager.default.fileExists(atPath: store.videosDir.appendingPathComponent($0).path) }) ?? true { await store.copertineSeMancano(pid) }
            if v.cosa != "copertina", Self.daTradurre(p, c, v.lingua), tradotti.insert(pid).inserted { await store.rifaiTraduzioni(pid) }
            if v.cosa.hasPrefix("sottotitoli"), c.sottotitoliSuYouTube != true || !GoogleAuth.puoSottotitoli(c) {
                if chiesto.insert(c.id).inserted { await store.accendiSottotitoli(c.id) }
                c = store.channel(c.id) ?? c
                guard GoogleAuth.puoSottotitoli(c) else { voce(id, v.id, .saltata, "Google non ha dato il permesso per i sottotitoli"); continue }
            }
            if Task.isCancelled { return }
            p = store.projects.first { $0.id == pid } ?? p
            do {
                let t = try await GoogleAuth.shared.accessToken(for: c)
                switch try await una(v, p, c, y, t, store) {
                case .fatta(let n): voce(id, v.id, .fatta, n)
                case .dopo(let n): voce(id, v.id, .daFare, n); inSospeso = true
                case .no(let n): voce(id, v.id, .fallita, n)
                }
            } catch {
                if Task.isCancelled { return }
                switch YouTubeExtra.esito(error) {
                case .fatto:
                    if v.cosa.hasPrefix("sottotitoli"), let x = v.lingua { store.segnaSottotitoli(pid, x) }
                    voce(id, v.id, .fatta, "su YouTube c'era gia'")
                case .permesso: voce(id, v.id, .fallita, "manca il permesso di Google: in Canali ricollega \(c.title)")
                case .rifiutato(let m): voce(id, v.id, .fallita, "YouTube ha detto no: " + m + (v.cosa == "copertina" ? " (serve il canale verificato col telefono: youtube.com/verify)" : ""))
                case .riprova: voce(id, v.id, .daFare, "rete o YouTube occupato: riprovo"); inSospeso = true
                case .quota:
                    let q = AppStore.nextQuotaReset()
                    cambia(id) { $0.stato = .fermato; $0.adesso = nil; $0.riprendiDal = q }
                    ripartiDaSoli()
                    let f = DateFormatter(); f.locale = Locale(identifier: "it_IT"); f.dateFormat = "EEEE 'alle' HH:mm"
                    di(id, "La quota di YouTube di oggi e' finita. Ne ho fatte \(lavoro(id)?.fatte ?? 0) su \(l.voci.count), il resto riparte da solo \(f.string(from: q)) se l'app e' aperta, altrimenti appena la apri.")
                    return
                }
            }
        }
        chiudi(id, inSospeso: inSospeso, store)
    }

    /// Manca una traduzione buona, mai provata o non riuscita: chi chiede di nuovo vuole che ci si riprovi. nil = tutte quelle del canale.
    static func daTradurre(_ p: VideoProject, _ c: Channel, _ lingua: String?) -> Bool {
        let buone = Set(Traduttore.buone(p, c).map(\.lingua))
        return Traduttore.richieste(c).contains { (lingua == nil || $0.id == lingua) && !buone.contains($0.id) }
    }
    private enum Una { case fatta(String), dopo(String), no(String) }
    /// Una cosa sola, mandata e poi riletta da YouTube.
    private func una(_ v: LavoroYT.Voce, _ p: VideoProject, _ c: Channel, _ y: String, _ t: String, _ store: AppStore) async throws -> Una {
        let buone = Traduttore.buone(p, c)
        switch v.cosa {
        case "copertina":
            guard let f = p.thumbnailFile, FileManager.default.fileExists(atPath: store.videosDir.appendingPathComponent(f).path) else { return .no("la copertina non c'e': falla dalla scheda Video") }
            if p.format == .vertical, try await YouTubeExtra.elaborazione(y, token: t) == "processing" { return .dopo("YouTube sta ancora elaborando lo Short: riprova tra qualche minuto") }
            try await YouTubeAPI.setThumbnail(videoId: y, file: store.videosDir.appendingPathComponent(f), token: t)
            let s = try? await LavoriYouTube.stati([y], token: t)[y]
            return .fatta(s?.copertina == true ? "YouTube conferma: copertina messa" : "YouTube l'ha accettata, puo' metterci qualche minuto")
        case "testi":
            guard !buone.isEmpty else { return .no(p.traduzioni?.first { !$0.problemi.isEmpty }.map { "traduzione non riuscita: \($0.problemi[0])" } ?? "traduzioni non pronte (serve il modello AI)") }
            try await YouTubeExtra.lingue(y, Dictionary(uniqueKeysWithValues: buone.map { ($0.lingua, (titolo: $0.titolo, descrizione: Traduttore.descrizione($0, p))) }), lingua: String(c.language.prefix(2)).lowercased(), token: t)
            let ci = (try? await LavoriYouTube.stati([y], token: t)[y]?.lingue) ?? nil
            let nomi = buone.map { Traduttore.lingua($0.lingua)?.nome.lowercased() ?? $0.lingua }.joined(separator: ", ")
            return .fatta(ci.map { x in buone.allSatisfy { x.contains($0.lingua) } } == true ? "YouTube conferma: \(nomi)" : "YouTube ha accettato: \(nomi)")
        default:
            guard let l = v.lingua else { return .no("lingua sconosciuta") }
            let x = buone.first { $0.lingua == l }
            guard l == String(c.language.prefix(2)).lowercased() || x != nil else { return .no(p.traduzioni?.first { $0.lingua == l && !$0.problemi.isEmpty }.map { "traduzione non riuscita: \($0.problemi[0])" } ?? "traduzione non pronta") }
            guard p.shots.contains(where: { $0.duration > 0 }) else { return .no("mancano i tempi delle frasi") }
            try await YouTubeExtra.sottotitoli(y, srt: Sottotitoli.srt(Sottotitoli.pezzi(p.shots, tradotte: x?.righe, lingua: l)), lingua: l, nome: Traduttore.lingua(l)?.proprio ?? l, token: t)
            store.segnaSottotitoli(p.id, l)
            return .fatta("YouTube ha accettato i sottotitoli")
        }
    }

    private func chiudi(_ id: UUID, inSospeso: Bool, _ store: AppStore) {
        guard let l = lavoro(id) else { return }
        let ok = l.voci.filter { $0.stato == .fatta }, male = l.voci.filter { [.fallita, .saltata].contains($0.stato) }
        cambia(id) { $0.stato = inSospeso ? .fermato : .fatto; $0.adesso = nil; $0.link = ok.first?.youtube.map(LavoriYouTube.pubblica) }
        di(id, (ok.isEmpty ? "YouTube non ne ha accettata nessuna." : "Fatto: \(ok.count) su \(l.voci.count).") + (male.isEmpty ? "" : " \(male.count) non sono andate: il motivo e' nella scheda.") + (inSospeso ? " Qualcuna aspetta YouTube: tocca Riprendi tra qualche minuto." : ""))
        guard let y = ok.first?.youtube, let c = ok.first?.video.flatMap({ v in store.projects.first { $0.id == v } }).flatMap({ store.channel($0.channelId) }) else { return }
        Task {
            // un video privato o programmato nel pannello (senza accesso) non si vede: c'e' il tasto di Studio nella scheda
            guard let t = await token(c), let s = try? await LavoriYouTube.stati([y], token: t)[y], s.visibile, let u = URL(string: LavoriYouTube.pubblica(y)) else { cambia(id) { $0.link = LavoriYouTube.studioVideo(y) }; return }
            mostra(u, store)
        }
    }
    /// Il risultato, nella pagina pubblica: la freccia la scorre, non clicca.
    private func mostra(_ u: URL, _ store: AppStore) {
        let b = AgentBrowser.shared
        guard store.busy == nil, !b.acting, !b.inCompito else { return }
        b.conversazione = qui
        b.show(u)
    }

    private func audio(_ id: UUID, _ store: AppStore) async {
        guard let l = lavoro(id) else { return }
        guard VoiceModelStore.isReady else { di(id, "Per gli audio nelle altre lingue serve la voce naturale: scaricala da Impostazioni, poi scrivi \"riprendi\"."); cambia(id) { $0.stato = .fermato; $0.righe.append(Self.fermatoDaTe) }; return }
        cambia(id) { $0.stato = .inCorso }
        aggiungiLingue(l, store)
        for pid in l.voci.filter({ $0.stato == .daFare && $0.file == nil }).compactMap(\.video).reduce(into: [UUID]()) { if !$0.contains($1) { $0.append($1) } } {
            if Task.isCancelled { return }
            guard var p = store.projects.first(where: { $0.id == pid }), let c = store.channel(p.channelId) else { continue }
            adesso(id, "Audio di \"\(p.youtubeTitle)\"")
            if l.voci.contains(where: { $0.video == pid && $0.stato == .daFare && $0.file == nil && Self.daTradurre(p, c, $0.lingua) }) { await store.rifaiTraduzioni(pid) }
            if Task.isCancelled { return }
            await store.preparaAudio(pid)
            p = store.projects.first { $0.id == pid } ?? p
            for (i, v) in (lavoro(id)?.voci ?? []).enumerated() where v.video == pid && v.stato == .daFare {
                let t = p.traduzioni?.first { $0.lingua == v.lingua }
                if let a = t?.audio, let f = ordinato(a, numero: i + 1, p, c, v, store) { cambia(id) { $0.voci[i].file = f; $0.voci[i].nota = "file pronto, da caricare" } }
                else { voce(id, v.id, .fallita, t?.problemi.first.map { "traduzione non riuscita: \($0)" } ?? "audio non riuscito: guarda il registro") }
            }
        }
        adesso(id, nil)
        guard lavoro(id)?.voci.contains(where: { $0.stato == .daFare }) == true else { cambia(id) { $0.stato = .fatto }; di(id, "Nessun file e' venuto bene, quindi non c'e' niente da caricare. I motivi sono nella scheda."); return }
        cambia(id) { $0.stato = .aspettaTe }
        scheda(id)
        prossimoAudio(id)
    }
    /// Una cartella sola con i file in ordine e nomi chiari (collegamenti, non copie: non occupano altro spazio).
    private func ordinato(_ a: String, numero: Int, _ p: VideoProject, _ c: Channel, _ v: LavoroYT.Voce, _ store: AppStore) -> String? {
        let da = store.docs.appendingPathComponent(a)
        guard FileManager.default.fileExists(atPath: da.path) else { return nil }
        let dir = ChannelFolder.folder(c, docs: store.docs).appendingPathComponent("audio da caricare", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let nome = AppStore.nomeCartella(p).dropFirst(11).prefix(40).trimmingCharacters(in: .whitespaces)
        let u = dir.appendingPathComponent(String(format: "%02d ", numero) + "\(nome) - \(Traduttore.lingua(v.lingua ?? "")?.nome.lowercased() ?? v.lingua ?? "").m4a")
        try? FileManager.default.removeItem(at: u)
        if (try? FileManager.default.linkItem(at: da, to: u)) == nil { try? FileManager.default.copyItem(at: da, to: u) }
        guard FileManager.default.fileExists(atPath: u.path) else { return a }
        return String(u.standardizedFileURL.path.dropFirst(store.docs.standardizedFileURL.path.count + 1))
    }
    private func prossimoAudio(_ id: UUID) {
        guard let v = lavoro(id)?.voci.first(where: { $0.stato == .daFare }) else { return }
        di(id, "Tocca a te: **\(v.testo)**. Apri la guida dalla scheda; quando l'hai caricato scrivi \"fatto\".")
        guida = GuidaAperta(lavoro: id, voce: v.id)
    }

    /// "Fatto" detto (o toccato) dall'utente.
    private func fatto(_ id: UUID, store: AppStore) async {
        guard let l = lavoro(id), l.stato == .aspettaTe else { return }
        guida = nil
        if l.nuovo != nil { if [.crea, .collega].contains(l.nuovo?.passo) { await collegaNuovo(id, store) } else if !fuori(id, store) { di(id, l.nuovo?.domanda ?? "") }; return }
        guard let v = l.voci.first(where: { $0.stato == .daFare }) else { return }
        // l'API non dice quali tracce audio ci sono: si crede all'utente e lo si scrive cosi'
        voce(id, v.id, .fatta, "caricato da te")
        if lavoro(id)?.restano == true { prossimoAudio(id); return }
        cambia(id) { $0.stato = .fatto }
        di(id, "Finito: tutti gli audio segnati come caricati. YouTube puo' metterci un po' a mostrarli.")
    }

    /// La guida di adesso, per la schermata.
    func passi(_ g: GuidaAperta) -> [GuidaPasso] {
        guard let l = lavoro(g.lavoro) else { return [] }
        if let n = l.nuovo { return n.guida }
        return (l.voci.first { $0.id == g.voce } ?? l.voci.first { $0.stato == .daFare }).map(LavoriYouTube.guidaAudio) ?? []
    }
    func apriGuida(_ id: UUID) { if let l = lavoro(id), l.stato == .aspettaTe { guida = GuidaAperta(lavoro: id, voce: l.voci.first { $0.stato == .daFare }?.id) } }
}

extension CanaleGuidato {
    var domandaCollega: String { "Si apre l'accesso di Google: scegli l'account e poi il canale **\(nome)**, non un altro." }
}
private extension Optional {
    func asyncMap<T>(_ f: (Wrapped) async -> T) async -> T? { if let x = self { return await f(x) }; return nil }
}
