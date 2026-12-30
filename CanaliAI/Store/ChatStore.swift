import Combine
import Foundation
import SwiftUI

/// Un messaggio della chat. `projectId` = un video allegato (anteprima, play, condividi, pubblica).
struct ChatMessage: Identifiable, Codable, Hashable {
    var id = UUID()
    var fromUser: Bool
    var text: String
    var projectId: UUID? = nil
    /// Anteprima di una pagina o di un video (quello che l'AI sta guardando).
    var link: String? = nil
    /// Immagine allegata (es. la copertina del canale): percorso dentro Documents.
    var image: String? = nil
    /// Foto e video mandati da te (vedi MediaFiles).
    var media: [ChatMedia]? = nil
    var date = Date()
    /// Domanda fatta al modello e sua risposta JSON: con 👍 (o azione riuscita e mai corretta) diventa un esempio di training.
    var record: PromptRecord? = nil
    var answer: String? = nil
    /// +1 = 👍, -1 = 👎, nil = nessun voto
    var rating: Int? = nil
    /// La conversazione (= id del canale); nil = quella generale. Di suo, quella in cui si sta lavorando.
    var conversazione: UUID? = ContestoChat.conversazione
    /// Un lavoro da vedere dal vivo invece del testo.
    var attivita: Attivita? = nil
    /// Scheda di un lavoro su YouTube (Store/LavoriStore.swift).
    var lavoro: UUID? = nil
    /// "Quando lo pubblico?" (Store/UscitaChat.swift).
    var uscita: SceltaUscita.Proposta? = nil
    /// I tasti per rispondere a questa domanda (Agents/Tasti.swift).
    var tasti: TastiChat? = nil
    /// Un lavoro fermo: la domanda gia' pronta da copiare (Agents/ChiediAiuto.swift).
    var aiuto: SchedaAiuto? = nil
}

/// La chat: parli con l'AI del telefono, lei lavora nell'app e ti manda qui i video.
@MainActor
final class ChatStore: ObservableObject {
    /// I messaggi di tutte le conversazioni, in ordine (vedi Conversazioni.swift).
    @Published var messages: [ChatMessage] = []
    /// Sta lavorando su un messaggio (`corrente`): quelli nuovi vanno in `coda`. La regia e' in ChatCoda.swift.
    @Published var thinking = false
    @Published var conversazioni: [Conversazione] = []
    @Published var aperta = UserDefaults.standard.string(forKey: "chatAperta").flatMap { UUID(uuidString: $0) } ?? Conversazione.generale
    @Published var coda: [InAttesa] = []
    @Published var codaInPausa = false
    @Published var corrente: InAttesa?
    /// I messaggi il cui video aspetta che il telefono si raffreddi: non occupano la chat (`lasciaCorrere`).
    @Published var sospesi: [InAttesa] = []
    @Published var fermando = false
    /// L'ultimo video che hai fatto rifare.
    var rifacendo: UUID?
    /// Ho chiesto "che cosa non ti piace?" di questo video: la prossima frase e' la risposta (ChatMigliora.swift).
    var chiestoDiMigliorare: (video: UUID, messaggio: UUID)?
    /// Lavori fermi di fila per lo stesso motivo: alla seconda volta si puo' chiedere aiuto.
    var fermi: [String: Int] = [:]
    var lavoro: Task<Void, Never>?
    var caricamenti: [UUID: Task<String?, Never>] = [:]
    /// Il video che sta caricando il messaggio in corso (non un tasto): fermando la risposta si ferma lui.
    var caricoInMano: UUID?
    weak var negozio: AppStore?
    var ascolti: Set<AnyCancellable> = []
    var salvataggio: Task<Void, Never>?
    static let shared = ChatStore()
    /// Le pagine dei link dell'ultimo messaggio: servono se poi chiedi "fai un video su questo".
    /// Ogni conversazione ha le sue.
    private var pagine: [UUID: [LinkReader.Page]] = [:]
    var pages: [LinkReader.Page] {
        get { pagine[ContestoChat.conversazione ?? Conversazione.generale] ?? [] }
        set { pagine[ContestoChat.conversazione ?? Conversazione.generale] = newValue }
    }
    /// La pagina di cui si parla in una conversazione: serve ai tasti "Uno Short" / "Un video lungo".
    func paginaLetta(_ c: UUID) -> String? { pagine[c]?.first?.title }
    private func chiediCheFarne() -> TastiChat { .init(.pagina, [.init("Uno Short", "crea_short"), .init("Un video lungo", "crea_lungo")], rif: pages.first?.title) }
    /// La domanda per cui aspetto un link o un testo, conversazione per conversazione.
    var attesaFonte: [UUID: (domanda: String, canale: String, quando: Date)] = [:]
    /// Un testo tuo di cui ho chiesto che farne (testo nil = aspetto che lo incolli).
    var testoInAttesa: [UUID: (testo: String?, comando: String, quando: Date)] = [:]
    private let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("canaliai-chat.json")

    init() {
        if let d = try? Data(contentsOf: url) {
            if let m = [ChatMessage].leggi(d) { messages = m.senzaLavoriAppesi() }
            else { Aggiornamento.rovinato(url.lastPathComponent) }   // illeggibile: non si sovrascrive e basta
        }
        leggiConversazioni()
        if messages.isEmpty {
            messages = [ChatMessage(fromUser: false, text: """
            Ciao! Sono l'AI di YT Manager AI, gira tutta sul tuo telefono. Scrivimi come a una persona, per esempio:
            • "fammi uno Short sull'intelligenza artificiale"
            • "video lungo su come funziona ChatGPT"
            • "pubblica l'ultimo" · "come vanno i video?"
            • "i titoli sono troppo lunghi" (lo imparo e non lo rifaccio)
            • con + mi mandi una foto o un video: ti dico cosa vedo e ne copio lo stile
            Con 👍 e 👎 sotto le mie risposte mi insegni che cosa ti piace: ne tengo conto nei video dopo.
            """)]
        }
    }

    /// Le chat vecchie sono appena andate via dal telefono: si rilegge quello che resta (un messaggio e le domande aperte) e si rifa' una chat vuota per canale.
    func ricomincia() {
        salvataggio?.cancel()
        salvataggio = nil
        // le domande che vivono solo in memoria (testo tuo, foto, regole...) sul telefono non ci sono: si riportano qui
        let vive = messages.filter(inMemoria)
        messages = (try? Data(contentsOf: url)).flatMap([ChatMessage].leggi) ?? []
        let gia = Set(messages.map(\.id))
        messages += vive.filter { !gia.contains($0.id) }
        conversazioni = []; coda = []
        attesaFonte = [:]; chiestoDiMigliorare = nil; testoInAttesa = testoInAttesa.filter { $0.value.testo != nil }
        leggiConversazioni()
        if let s = negozio { conversazioni = conversazioni.allineate(canali: s.channels.map { ($0.id, $0.title) }); rimettiTasti(s) }
        save()
        salvaConversazioni()
    }

    /// Chat e conversazioni appena rimesse dalla copia di riserva: i messaggi arrivati nel frattempo restano in fondo.
    func riprendiDallaCopia(_ file: [String]) {
        if file.contains(Migrazione.chat), let m = (try? Data(contentsOf: url)).flatMap([ChatMessage].leggi) {
            let gia = Set(m.map(\.id))
            messages = m.senzaLavoriAppesi() + messages.filter { !gia.contains($0.id) }
            save()
        }
        if file.contains(Migrazione.conversazioni) {
            leggiConversazioni()
            if let s = negozio { conversazioni = conversazioni.allineate(canali: s.channels.map { ($0.id, $0.title) }) }
            salvaConversazioni()
        }
    }

    func save() {
        salvataggio?.cancel()
        salvataggio = nil
        if let d = try? JSONEncoder().encode(messages.daTenere()) { try? d.write(to: url, options: .atomic) }
    }

    func rate(_ m: ChatMessage, _ value: Int, store: AppStore) {
        guard let i = messages.firstIndex(where: { $0.id == m.id }) else { return }
        messages[i].rating = messages[i].rating == value ? nil : value
        save()
        if let p = m.projectId { store.vota(p, messages[i].rating) }
        if value < 0, messages[i].rating == -1 {
            ContestoChat.$conversazione.withValue(m.conversazione) { post("Ok, dimmi cosa cambiare e lo imparo per i prossimi video.") }
        }
    }

    func post(_ text: String, projectId: UUID? = nil, link: String? = nil, image: String? = nil, record: PromptRecord? = nil, answer: String? = nil) {
        guard !Task.isCancelled else { return }   // fermato: quello che arriva dopo non interessa piu'
        messages.append(ChatMessage(fromUser: false, text: text, projectId: projectId, link: link, image: image, record: record, answer: answer))
        save()
    }

    /// Risponde a un messaggio (gia' in conversazione). La chiama la coda, uno alla volta: per mandarne uno si usa `invia`.
    /// L'ordine conta: il primo che riconosce la frase se la prende. `vista` = l'ultima cosa detta dall'app quando l'hai scritta.
    func elabora(_ scritto: String, vista: UUID? = nil, store: AppStore) async {
        var text = scritto
        let mia = conversazioneOra
        // una domanda in mezzo a quelle del canale nuovo: si risponde, poi si torna li'
        let guida = LavoriStore.shared.guidaAperta(mia)
        defer { if let guida { LavoriStore.shared.riproponi(guida, in: mia) } }
        if await rispostaComponenti(text, vista: vista, store: store) { return }      // "solo qui", "fai senza", il link di una foto (ComponentiStore.swift)
        // istruzioni del canale e risposta incollata da YouTube Studio: sono testo dell'utente per quella domanda, mai comandi
        if await rispostaStudio(text, vista: vista, store: store) { return }
        if await rispostaIstruzioni(text, vista: vista, store: store) { return }
        let history = messages.di(mia).dropLast().filter { $0.attivita == nil && !$0.text.isEmpty }.suffix(10).map { ($0.fromUser, $0.text) }
        let urls = LinkReader.links(in: text)
        if !urls.isEmpty, await tutorialDaLink(text, urls: urls, store: store) { return }      // un video libero da cui imparare (TutorialChat.swift)
        // la pagina o il testo che avevo chiesto perche' le fonti non rispondevano: un testo incollato non e' mai un comando
        if await fonteAttesa(text, urls: urls, store: store) { return }
        // 0. "quando lo pubblico?": "domani alle 18", "lo tengo"
        if urls.isEmpty, await rispostaUscita(text, vista: vista, store: store) { return }
        // 1. si', no e scelte per la proposta aperta; poi i diritti sulle foto (servono parole esplicite)
        if urls.isEmpty, await rispostaAperta(text, vista: vista, store: store) { return }
        if let r = MediaScena.shared.rispondi(text) { post(r); return }
        if urls.isEmpty, await immagineDalBrowser(text, store: store) { return }     // "usala nel video", davanti a un'immagine (ImmagineBrowser.swift)
        if urls.isEmpty, let r = MediaScena.shared.dalloStudio(text) {
            if let a = r.avviso { post(a) }
            if r.testo.isEmpty { return }
            text = r.testo
        }
        // "rifallo meglio", "rifai l'ultimo video ma piu' veloce": riparte da quel video (ChatMigliora.swift)
        if urls.isEmpty, await rifalloMeglio(text, vista: vista, store: store) { return }
        // 2. rifare un video, canale nuovo, copertine e lingue
        if await LavoriStore.shared.prendi(text, vista: vista, store: store) { return }
        if urls.isEmpty, Raffica.leggi(text) != nil { await perform(.init(name: Self.azioneRaffica), store: store, said: text); return }
        // 3. piano, chi decide, profilo, commenti
        if urls.isEmpty, await gestisci(text, vista: vista, store: store) { return }
        if urls.isEmpty, cambiaCanale(text, store: store) { return }
        if urls.isEmpty, OrdineChiaro.rifai(text) { rifai(text, store: store); return }
        // 4. browser
        if Self.isBrowserTask(text) { pages = await naviga(text, store: store); return }
        // 5. link e fonti; 6. il resto, col modello
        if !urls.isEmpty {
            var read: [LinkReader.Page] = []
            for u in urls.prefix(2) {
                if let pg = await guarda(u) { read.append(pg) }
            }
            if read.isEmpty, let p = await altraPagina(urls[0], store: store) {      // SapereChat.swift
                read = [p]; post("\(urls[0].host ?? "Quel sito") non si apre. Ho trovato la stessa cosa qui: **\(p.title)** (\(p.url.host ?? "")).", link: p.url.absoluteString)
            }
            if read.isEmpty { post("Non riesco ad aprire il link (sito bloccato o niente rete). Puoi aprirlo tu nel browser qui sopra.") }
            else { pages = read }
        }
        // "fai un video su questa pagina": quella aperta nel browser
        var qui = false
        if urls.isEmpty, Self.paginaMia, BrowserIntent.parlaDiQui(text), let p = await AgentBrowser.shared.leggiAperta() { pages = [p]; qui = true }
        let linkContext = urls.isEmpty && !qui ? "" : LinkReader.block(pages)

        var reply: ChatBrain.Reply
        var record: PromptRecord?
        var answer: String?, illeggibile = false, chiede = false
        // il "non" vale per tutti i modi di chiedere un video, storie comprese
        let quick = LavoriStore.soloInfo(text) ? nil : (Self.vietaVideo(text) ? nil : Storie.azione(text, titolo: urls.isEmpty && !qui ? nil : pages.first?.title)) ?? Self.comandoSicuro(text)
        if let certo = linkContext.isEmpty && !LavoriStore.soloInfo(text) ? Self.comandoEsatto(text) : nil {
            reply = ChatBrain.Reply(reply: certo.topic.map { "Va bene, preparo il video: \($0)." } ?? "", action: certo)      // detto cosi' e' chiarissimo: non serve svegliare il modello
        } else if let engine = store.engine {
            let system = ChatBrain.system(state: statoPerIlModello(store))
            let prompt = ChatBrain.prompt(history: history, message: text) + linkContext + Tutorial.blocco(text, ImparaStore.shared.abilita) + SchedeSwift.blocco(text) + (linkContext.isEmpty ? SapereStore.blocco(text) : "")
            // con dentro una regola del programmatore, o la sua risposta, non diventa mai un esempio
            // e nemmeno se poco prima qualcuno ha scritto che sta male: quelle parole non si conservano per insegnare
            if !MemoriaEsempi.delProgrammatore([prompt], RulesStore.shared.testiDelProgrammatore), !(history + [(true, text)]).contains(where: { $0.0 && AiutoSubito.trova($0.1) != nil }) { record = PromptRecord(system: system, prompt: prompt) }
            do {
                let detto = history.map(\.1) + [text]
                let (letta, come) = try await EngineLimits.$maxTokens.withValue(ChatBrain.parole) {
                    try await EngineLimits.$temperature.withValue(ChatBrain.temperatura) {
                        try await EngineLimits.$taglio.withValue(.init(topP: ChatBrain.taglio.topP, topK: ChatBrain.taglio.topK)) { try await ChatBrain.chiedi(engine, system: system, prompt: prompt, detto: detto) }
                    }
                }
                conta(come)
                illeggibile = come.errore != nil; chiede = come == .domanda
                if illeggibile || chiede { record = nil }
                reply = letta
                reply.reply = Prediche.togli(reply.reply)
                reply.action = reply.action.map { ChatBrain.misura($0, detto: history.filter(\.0).suffix(3).map(\.1) + [text]) }
                if !reply.reply.isEmpty { reply.reply += SchedeSwift.coda(text, risposta: reply.reply) }      // i link di Apple, e che qui Swift non si compila
                if LavoriStore.soloInfo(text) { reply.action = nil }   // ha chiesto di cosa parla un video: non se ne fa uno
                // il comando chiaro dell'utente vince su un'azione dimenticata dal modello. "Come funziona il calendario?" non lo e': li' il modello ha scelto di rispondere
                let spiega = reply.parla == "rispondi" && (text.contains("?") || OrdineChiaro.domanda(text)) && !["stato", "statistiche", "mostra", "tendenze", "orari", "cerca"].contains(quick?.name ?? "")
                if let quick, !spiega, reply.action == nil || quick.name == "crea_storia" { reply.action = quick; if illeggibile || chiede { reply.reply = "Ok!"; illeggibile = false } }
            } catch {
                reply = ChatBrain.Reply(reply: quick == nil ? "\(error.localizedDescription)\nI comandi semplici li capisco lo stesso: \"fai uno Short\", \"pubblica\", \"stato\"." : "Ok!", action: quick)
                record = nil
            }
        } else {
            reply = ChatBrain.Reply(reply: quick == nil ? "Senza modello AI capisco solo i comandi semplici: \"fai uno Short\", \"video lungo su…\", \"pubblica\", \"stato\", \"mostra\". Scaricalo in Impostazioni." : "Ok!", action: quick)
        }
        guard !Task.isCancelled else { return }   // Stop: nemmeno l'azione parte
        if reply.action != nil, AiutoSubito.trova(text) != nil { reply.action = nil }      // forse sta ancora male: gli si risponde e basta
        if reply.action?.name.hasPrefix("crea_") == true, Self.vietaVideo(text) { reply.action = nil }      // il modello puo' perdersi il "non"
        // manca il nome, l'indirizzo o che cosa cambiare: si chiede, invece di dire "fatto" o di inventarlo
        if reply.action?.name == "apri", let u = urls.first, ChatBrain.indirizzo(reply.action?.value) == nil { reply.action?.value = u.absoluteString }
        if let a = reply.action, let q = ChatBrain.manca(a, detto: history.map(\.1) + [text]) { reply = .init(capito: reply.capito, reply: q); chiede = true }
        // un video chiesto adesso non e' "creato" ne' "pronto da pubblicare": la frase la scrive il codice, con l'argomento che si usa davvero
        if let a = reply.action, !reply.reply.isEmpty {
            let detto = Indicazioni.leggi(Self.senzaCanale(ChatBrain.senzaWeb(text) ?? text, canaleDellaChat(detto: text, store: store))).0.argomento ?? a.topic.map { Indicazioni.senzaNote($0, canali: store.channels.map(\.title)) }
            reply = ChatBrain.onesta(reply, argomento: detto.flatMap { ScriptParser.find(#"\b(?:quest\w+|link|https?)\b"#, in: $0) == nil && !ScriptParser.content($0).isEmpty ? $0 : nil })
        }
        if record != nil { answer = ChatBrain.esempio(reply, chiede: chiede) }
        if !reply.reply.isEmpty { post(reply.reply, record: record, answer: answer) }
        if !illeggibile { fermi["chat"] = nil } else if fermo("chat") > 1 { chiediAiuto(.init(.chat, .risposta, provate: [.ripetuto])) }
        if var action = reply.action {
            // "fai un video su questa pagina": quella aperta nel browser
            if action.name.hasPrefix("crea"), pages.isEmpty, Self.paginaMia, text.lowercased().contains("questa pagina"), let u = AgentBrowser.shared.url.flatMap(ReteFonti.pubblico), let pg = await LinkReader.read(u) { pages = [pg] }
            // "fai un video su questo (link)": l'argomento e' la pagina letta
            if let pg = pages.first, action.name.hasPrefix("crea"), action.name != "crea_storia",
               action.topic == nil || action.topic!.lowercased().contains("quest") || action.topic!.lowercased().contains("link") || !urls.isEmpty {
                action.topic = action.topic.flatMap { $0.lowercased().contains("quest") || $0.lowercased().contains("link") ? nil : $0 } ?? pg.title
            }
            await perform(action, store: store, said: text)
        } else if !urls.isEmpty, store.engine == nil, let pg = pages.first {
            post("Ho letto \"\(pg.title)\": \(pg.text.prefix(400))…\nVuoi che ci faccia uno Short o un video lungo?", tasti: chiediCheFarne())
        }
    }

    /// Quante risposte del modello si leggono, quante le recupera il codice, quante no: nel registro solo quelle perse.
    private func conta(_ l: ChatBrain.Lettura) {
        var n = UserDefaults.standard.dictionary(forKey: "chatLetture") as? [String: Int] ?? [:]
        n[l.nome, default: 0] += 1
        UserDefaults.standard.set(n, forKey: "chatLetture")
        if let e = l.errore { AppStore.diary("Chat: risposta non leggibile anche la seconda volta (\(e)). Finora: \(n.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))") }
    }

    // MARK: lavori fermi

    /// Un altro stop per lo stesso motivo: torna quanti di fila.
    func fermo(_ chiave: String) -> Int { fermi[chiave, default: 0] += 1; return fermi[chiave]! }
    /// Mette la domanda gia' pronta sotto l'ultimo messaggio dell'app. Resta da parte: nessun lavoro la aspetta.
    func chiediAiuto(_ a: SchedaAiuto) {
        let c = conversazioneOra
        guard !Task.isCancelled, let i = messages.lastIndex(where: { !$0.fromUser && $0.attivita == nil && ($0.conversazione ?? Conversazione.generale) == c }) else { return }
        messages[i].aiuto = a
        save()
    }
    /// La domanda ferma piu' recente di questa conversazione.
    func aiutoAperto(_ c: UUID) -> SchedaAiuto? { messages.last { $0.aiuto != nil && ($0.conversazione ?? Conversazione.generale) == c }?.aiuto }
    /// Lo scopo di un video che non si fa: solo i motivi per cui un aiuto serve. Argomento vietato, niente rete o lavoro fermato da te no.
    private func aiutoPerIlVideo(_ topic: String?, store: AppStore) async -> SchedaAiuto? {
        let t = topic ?? ""
        guard NoVero.trova(t) == nil, Permessi.ora.ferma(t) == nil, await !Fonti.Stato.shared.ultimo.senzaRete else { return nil }
        if store.senzaFonti != nil { return .init(.fonti, .fonte, provate: SchedaAiuto.strade(SapereStore.shared.provate), argomento: store.senzaFonti) }
        return store.provaAltroArgomento ? .init(.copione, .testo, provate: [.riscritto], argomento: topic) : nil
    }

    /// Dopo "non trovo il motivo di...": il link o il testo che mandi vale per quella domanda, e il video parte da li'.
    private func fonteAttesa(_ text: String, urls: [URL], store: AppStore) async -> Bool {
        let c = ContestoChat.conversazione ?? Conversazione.generale
        guard let a = attesaFonte[c], Date().timeIntervalSince(a.quando) < 3600, store.libero, FonteMandata.riconosci(text, link: urls.count) else { return false }
        var lette: [LinkReader.Page] = []
        if urls.isEmpty, let u = URL(string: FonteMandata.incollato) { lette = [.init(url: u, title: "Testo incollato da te", text: text, isVideo: false)] }
        for u in urls.prefix(2) { if let p = await guarda(u) { lette.append(p) } }
        guard !lette.isEmpty else { post("Non riesco ad aprire il link (sito bloccato o niente rete). Puoi incollare qui il testo della pagina."); return true }
        attesaFonte[c] = nil
        pages = lette
        post("Va bene, cerco la risposta a \"\(a.domanda)\" in quello che mi hai mandato.")
        await perform(.init(name: "crea_short", channel: a.canale, topic: a.domanda), store: store, said: "")
        return true
    }

    /// Un testo incollato usato come fonte, non letto.
    func videoDallaFonte(_ testo: String, domanda: String, detto: String, store: AppStore) async {
        guard let u = URL(string: FonteMandata.incollato) else { return }
        pages = [.init(url: u, title: "Testo incollato da te", text: testo, isVideo: false)]
        await perform(.init(name: "crea_short", topic: domanda), store: store, said: detto)
    }

    // MARK: azioni

    func perform(_ a: ChatBrain.Action, store: AppStore, said: String = "") async {
        func channel() -> Channel? {
            if let c = canaleDellaChat(detto: said, store: store) { return c }
            // "per il canale Aperto a Meta'": l'hai detto tu, qualunque cosa scriva il modello
            if let c = Self.canaleDetto(said, store.channels) { return c }
            if let name = a.channel?.lowercased(), !name.isEmpty,
               let c = store.channels.first(where: { $0.title.lowercased().contains(name) || name.contains($0.title.lowercased()) }) { return c }
            // il nome del canale scritto nel messaggio ("collega Cucina Lampo")
            let msg = said.lowercased()
            if let c = store.channels.filter({ msg.contains($0.title.lowercased()) }).max(by: { $0.title.count < $1.title.count }) { return c }
            return store.channels.first { $0.contentMix != .shorts } ?? store.channels.first
        }
        if ferma(a, detto: said) { return }   // le scelte di "Cosa puo' fare la tua AI"
        switch a.name {
        case LavoriStore.azione:
            if let id = a.value.flatMap({ UUID(uuidString: $0) }) { await LavoriStore.shared.esegui(id, store: store) }
        case Self.azioneRaffica: await eseguiRaffica(a, store: store, said: said)
        case Self.azioneProva: await eseguiProva(a, store: store, said: said)
        case "crea_short", "crea_lungo":
            corrente?.azione = a
            if !store.libero { rimanda(a, detto: said, "Sto lavorando (\(store.busy ?? "autopilota")): il video e' in coda, lo faccio appena finisco."); return }
            if mancaAI(a, detto: said) { return }
            defer { RulesStore.shared.stavolta = nil }      // la regola "solo stavolta" valeva per questo
            var c = channel()
            if c == nil { let ai = Channel.aiPreset(); store.update(ai); c = ai; post("Non avevi canali: ho creato \"AI Spiegata\".") }
            guard let c, store.puoProdurre(c, .utente) else { return }
            let long = a.name == "crea_lungo"
            // argomento e parti dette per intero: una pagina letta prima su altro non c'entra
            let discorso = ComandoYouTube.discorso(ChatBrain.senzaWeb(said) ?? said)
            if let d = discorso, !said.lowercased().contains("quest"), !ScriptParser.overlap(d.tema, pages.first?.title ?? "") { pages = [] }
            let extra = pages.isEmpty ? "" : "\n\nFONTE MANDATA DALL'UTENTE:\n" + pages.map { "[\($0.title)] \($0.text.prefix(1200))" }.joined(separator: "\n")
            let (ind, _) = Indicazioni.leggi(Self.senzaCanale(ChatBrain.senzaWeb(said) ?? said, c))      // durata, tono, frasi, cosa evitare: alla lettera
            if let no = ind.nonCapite, Permessi.ora.chiede != .poco, a.field != Self.senzaNonCapite {     // col segno: hai gia' detto si', non si richiede
                // le stesse parole, anche se nel messaggio c'era un a capo in mezzo: se restassero, il "si'" rifarebbe la stessa domanda
                let pulito = no.reduce(said) { s, x in ScriptParser.replace(x.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\s+").replacingOccurrences(of: "'", with: "['\u{2019}]"), in: s, with: "") }
                chiedi("Questo non so farlo o non l'ho capito: \(no.map { "\"\($0)\"" }.joined(separator: ", ")).\(Self.doveVoce(no)) Faccio lo stesso il video senza?", .crea(ChatBrain.Action(name: a.name, channel: c.title, topic: ind.argomento ?? a.topic, field: Self.senzaNonCapite), detto: pulito))
                return
            }
            PortaUtente.shared.inChat = nil
            // "in cui parli di…, poi di…, infine di…": l'argomento e' uno, le parti sono l'ordine
            let parti = pages.isEmpty ? discorso : nil
            guard var p = await Siti.$chiesto.withValue(ChatBrain.senzaWeb(said) != nil, operation: { await store.createProject(channel: c, topic: parti?.tema ?? (pages.isEmpty ? ind.argomento ?? a.topic : a.topic), kind: long ? .long : .short, extraResearch: extra, pagine: pages, guida: parti?.guida ?? "", indicazioni: ind) }) else {
                if let q = PortaUtente.shared.prendi(c.id) {
                    chiedi("Mi sono fermato. \(q.testo)\nVado avanti lo stesso?", .crea(ChatBrain.Action(name: a.name, channel: c.title, topic: q.domanda, field: a.field, value: PortaUtente.valore), detto: said))
                    return
                }
                // prima di chiedere una fonte a te: altre parole, inglese, GitHub (SapereChat.swift)
                let gia = SapereStore.shared
                if !SapereStore.riprovo { gia.provate = "" }
                if !SapereStore.riprovo, pages.isEmpty, let q = store.senzaFonti, let altre = await altraFonte(q, store: store) {
                    store.senzaFonti = nil; pages = altre
                    var b = a; b.topic = q; b.field = a.field ?? Self.confermata
                    await SapereStore.$riprovo.withValue(true) { await perform(b, store: store, said: said) }
                    return
                }
                guard !Task.isCancelled else { return }
                let aiuto = await aiutoPerIlVideo(a.topic, store: store)
                post("Non ho fatto il video. \(store.createFailure)\(gia.provate.isEmpty ? "" : " " + gia.provate)")
                if let aiuto { chiediAiuto(aiuto) }
                pages = []      // non rispondevano: la prossima volta non si riguardano
                if let q = store.senzaFonti { attesaFonte[ContestoChat.conversazione ?? Conversazione.generale] = (q, c.title, Date()); store.senzaFonti = nil }
                return
            }
            pages = []
            guard !Task.isCancelled else { return }
            // "poi pubblicalo domani alle 18": il video si fa adesso, l'ora si propone quando e' pronto (UscitaChat.swift). Da sola non pubblica niente
            if let u = ind.uscita {
                let (d, nota) = oraDetta(u, canale: c, lungo: long, store: store)
                if let d { p.oraChiesta = d; store.update(p) }
                if let nota { post(nota, projectId: p.id) }
            }
            if p.giro == true { await store.presentaScheda(p, chat: self); return }     // prima la scheda: figure e frasi si guardano prima della parte lunga
            if let f = p.fuoriCatalogo { post(f + " Lo faccio con le scene di prima: guardalo prima di pubblicarlo.", projectId: p.id) }
            if MediaScena.shared.monta(&p) { store.update(p) }
            post("Scritto: \"\(p.youtubeTitle)\" (\(p.shots.count) scene\(long ? ", \(p.chapters?.count ?? 0) capitoli" : "")). Ora voce e 3D…", projectId: p.id)
            await store.render(p)
            p = store.projects.first { $0.id == p.id } ?? p
            if p.status == .rendered {
                chiediUscita(p, store: store, prima: String(format: "Pronto! %d:%02d min.", Int(p.totalDuration) / 60, Int(p.totalDuration) % 60) + (p.soloWikipedia ? " Attenzione: ho trovato i fatti solo su Wikipedia, ricontrollali." : ""))
            } else {
                post(Self.nonPronto(p) + " Per riprendere scrivi \"rifai il video\" o tocca Fallo nella scheda Video.", projectId: p.id)
                if fermo("video \(p.id)") > 1 { chiediAiuto(.init(.video, .video, provate: [.ripetuto], argomento: p.topic)) }
            }
        case CopioneMio.azione: await creaCopione(a, canale: channel(), detto: said, store: store)
        case "crea_storia":
            corrente?.azione = a
            if !store.libero { rimanda(a, detto: said, "Sto lavorando (\(store.busy ?? "autopilota")): la storia e' in coda, la faccio appena finisco."); return }
            guard let c = channel() else { post("Prima serve un canale: dimmi \"crea un canale\" e di cosa parla."); return }
            let titolo = pages.first?.title
            pages = []
            await creaStoria([said, a.topic ?? "", "una storia su " + (a.topic ?? "")].first { Storie.richiesta($0, titolo: titolo) != nil } ?? said, titolo: titolo, channel: c, store: store)
        case "pubblica":
            // l'azione puo' averla inventata il modello: senza un ordine nelle tue parole si vede l'anteprima e si chiede
            // `subito` = si carica adesso; un comando rimasto fermo in coda e poi ripreso richiede l'ok
            let subito = OrdineChiaro.pubblica(said) && inMano?.ripreso != true, ordine = subito || OrdineChiaro.vuoleOnline(said)
            let (c, detto) = canaleEFrase(said, store)
            let mio = c?.id ?? (a.channel != nil ? channel()?.id : nil)
            let pronti = store.projects.filter { $0.status == .rendered && $0.youtubeVideoId == nil && (mio == nil || $0.channelId == mio) && $0.createdAt >= inMano?.nuovoDopo ?? .distantPast }
                .sorted { $0.createdAt > $1.createdAt }
            if ordine, OrdineChiaro.vago(detto) { post("Dimmi il giorno e l'ora, per esempio \"pubblica domani alle 18\". Per adesso non ho caricato niente."); return }
            let parole = ordine ? OrdineChiaro.quale(detto) : ScriptParser.find(#"\b(?:pubblic|caric)"#, in: said) != nil ? ChatBrain.extractTopic(detto).map(ScriptParser.content) ?? [] : []
            // "pubblica l'ultimo" mentre quello che hai fatto rifare non c'e' ancora: uscirebbe quello di prima
            if parole.isEmpty, let r = rifacendo.flatMap({ id in store.projects.first { $0.id == id } }), mio == nil || r.channelId == mio, r.status == .rendering || r.status == .draft && (!store.libero || store.haOrdini(r.channelId) || !Gestione.shared.inCoda.isEmpty) {
                post("Sto ancora rifacendo \"\(r.youtubeTitle)\": appena e' pronto te lo mostro qui, e poi lo pubblichiamo."); return
            }
            // senza un titolo "pubblica" vuol dire il video che hai davanti: se non e' girato non esce quello di prima al suo posto
            let visti = parole.isEmpty && !OrdineChiaro.ultimo(said) ? messages.di(conversazioneOra).reversed().drop { $0.fromUser || $0.projectId == nil }.prefix { !$0.fromUser && $0.projectId != nil }.compactMap { m in store.projects.first { $0.id == m.projectId && $0.youtubeVideoId == nil && (mio == nil || $0.channelId == mio) } } : []
            if let q = visti.max(by: { $0.createdAt < $1.createdAt }), [.draft, .failed, .rendering].contains(q.status) {
                post((q.status == .rendering ? "\"\(q.youtubeTitle)\" lo sto ancora girando, quindi non pubblico niente." : "\"\(q.youtubeTitle)\" non e' ancora girato, quindi non pubblico niente: tocca Fallo nella scheda.") + (pronti.isEmpty ? "" : " Per quello gia' pronto scrivi \"pubblica l'ultimo\".")); return
            }
            guard !pronti.isEmpty else {
                post(inMano?.nuovoDopo == nil ? "Non c'e' nessun video pronto da pubblicare." : "Il video nuovo non e' pronto, quindi non pubblico niente. Se vuoi quello di prima scrivi \"pubblica l'ultimo\"."); return
            }
            let trovati = OrdineChiaro.trova(parole, in: pronti)
            guard var p = trovati.first, parole.isEmpty || trovati.count == 1 else {
                let q = trovati.isEmpty ? pronti : trovati
                post((trovati.isEmpty ? "Fra i video pronti non ne trovo uno su \"\(parole.joined(separator: " "))\"." : "Ce n'e' piu' di uno.") + " Non ho caricato niente. Quale pubblico? Scrivi \"pubblica il video su …\" con le parole del titolo, oppure tocca Pubblica sotto quello giusto:")
                for x in q.prefix(4) { post(x.youtubeTitle, projectId: x.id) }
                return
            }
            // si parlava di un altro video pronto, non del piu' nuovo: si fa vedere quello, e si chiede
            let altro = visti.first.flatMap { v in v.id == p.id ? nil : pronti.first { $0.id == v.id } }
            if let altro, Set(visti.map(\.id)).count == 1 { p = altro }      // dopo un elenco ("mostra") resta il piu' nuovo
            guard store.channel(p.channelId)?.isConnected == true else { await carica(p, store: store); return }     // lo dice e si ferma
            let ora = ordine ? OrdineChiaro.momento(detto) : nil
            if ordine, ora != nil || Quando.uscita(detto) != nil, let c = store.channel(p.channelId) {
                // "pubblica alle 18" sotto un'anteprima: quel video
                if parole.isEmpty, !OrdineChiaro.ultimo(said), case .pubblica(let v)? = Gestione.shared.domande.ultima(in: conversazioneOra)?.cosa, let y = pronti.first(where: { $0.id == v }) { p = y }
                var d: Date?, no: String?, nota: String?
                if let ora {      // un'ora si legge come sotto "quando lo pubblico?": "alle 8 di sera" sono le 20
                    switch SceltaUscita.leggi(ora, proposta: .init(video: p.id, quando: Date(), perche: ""), ore: []) {
                    case .programma(let x, let n)?: d = x; nota = n.map { "\($0.prefix(1).uppercased() + $0.dropFirst())." }
                    case .no(let t)?: no = t
                    default: no = "Non ho capito l'ora: scrivimi per esempio \"pubblica domani alle 18\"."
                    }
                } else if let q = Quando.uscita(detto) { (d, no) = dataDetta(q, canale: c, lungo: p.isLong, store: store) }
                guard let d else { post((no ?? "Non riesco a leggere la data.") + " Non ho caricato niente."); return }
                guard d > Date().addingTimeInterval(20 * 60) else { post("E' troppo presto per programmarlo: mi servono almeno 20 minuti per caricarlo. Dimmi un'ora piu' avanti, oppure scrivi \"pubblica\" per farlo adesso."); return }
                p.publishAt = d
                store.update(p)
                chiediOk(p, store: store, prima: nota)
                return
            }
            // "adesso" vuol dire adesso, anche se c'era un'ora segnata
            if subito, p.publishAt != nil, said.range(of: #"\b(?:adesso|ora|subito)\b"#, options: [.regularExpression, .caseInsensitive]) != nil { p.publishAt = nil; store.update(p) }
            if subito, altro == nil { await carica(p, store: store) } else { chiediOk(p, store: store) }
        case "mostra":
            let mio = canaleDellaChat(detto: said, store: store)?.id
            let last = store.projects.filter { mio == nil || $0.channelId == mio }.sorted { $0.createdAt > $1.createdAt }.prefix(3)
            if last.isEmpty { post("Ancora nessun video. Vuoi che ne faccia uno?") }
            for p in last { post("\(p.youtubeTitle) · \(p.status.label)\(p.views.map { " · \($0) visualizzazioni" } ?? "")", projectId: p.id) }
        case "stato":
            post(statoBreve(store))
        case "cerca":
            let q = (a.topic ?? a.value).flatMap { $0.isEmpty ? nil : $0 } ?? said
            let scheda = apri(.ricerca, "Cerco: \(q)")
            let results = await WebFinder.search(q).map { WebFinder.Result(title: Iniezioni.riga($0.title).testo, url: $0.url, snippet: Iniezioni.pulisci($0.snippet).testo) }
            for r in results.prefix(3) { passo(scheda, "trovato: \(r.title)") }
            chiudi(scheda, ok: !results.isEmpty, nota: results.isEmpty ? "nessun risultato" : nil)
            guard !results.isEmpty else { post("Non trovo risultati (niente rete o ricerca bloccata). Prova a mandarmi direttamente un link."); return }
            var read: [LinkReader.Page] = []
            for r in results.prefix(2) {
                if let pg = await guarda(r.url) { read.append(pg) }
            }
            pages = read
            if let engine = store.engine {
                let system = "Sei l'assistente di YT Manager AI. Rispondi in italiano, breve e chiaro, usando SOLO le fonti qui sotto. Cita le fonti con [1], [2]. Se le fonti non bastano, dillo."
                let answer = (try? await engine.complete(system: system, prompt: "Domanda: \(q)\n\n" + WebFinder.block(results, pages: read))) ?? ""
                let (letta, come) = ChatBrain.leggi(answer), clean = come.errore == nil ? letta.reply : ""
                post(clean.isEmpty ? "Ecco cosa ho trovato:" : clean)
            } else {
                post("Ecco cosa ho trovato:")
            }
            for (i, r) in results.prefix(3).enumerated() { post("[\(i + 1)] **\(r.title)**\n\(r.snippet)", link: r.url.absoluteString) }
            post("Vuoi che ci faccia uno Short o un video lungo? Uso queste pagine come fonti.", tasti: chiediCheFarne())
        case "apri":
            guard let u = ChatBrain.indirizzo(a.value) ?? ChatBrain.indirizzo(a.topic) else {
                post("Mandami l'indirizzo da aprire."); return
            }
            if let pg = await guarda(u) {
                pages = [pg]
                post("**\(pg.title)**\n\(pg.text.prefix(500))…\nVuoi che ne parli o che ci faccia un video?", tasti: chiediCheFarne())
            } else { post("Non riesco ad aprirla (sito bloccato o niente rete).") }
        case "naviga":
            pages = await naviga(a.topic ?? said, said: said, hint: a.value, store: store)
        case "tendenze":
            guard let c = channel() else { post("Prima crea un canale (dimmi \"crea il canale AI\")."); return }
            guard c.isConnected else { post("Per guardare i video piu' visti uso l'API di YouTube: collega \(c.title) a YouTube in Canali."); return }
            let top = await store.trending(for: c, force: true)
            if top.isEmpty { post("Non sono riuscita a leggere le tendenze (quota YouTube o rete). Riprovo piu' tardi."); return }
            post("I piu' visti del mese su \"\(c.niche.components(separatedBy: ":").first ?? c.niche)\". Li uso come ispirazione per i prossimi argomenti (mai copiati):")
            if let righe = store.tendenzeLette(c.id)?.studio?.righe, !righe.isEmpty { post("Che cosa funziona adesso:\n" + righe.map { "- " + $0 }.joined(separator: "\n")) }
            for v in top.prefix(5) {
                post("**\(v.title)** · \(v.channel) · \(v.views.formatted()) visualizzazioni", link: "https://www.youtube.com/watch?v=\(v.id)")
            }
        case "statistiche":
            await store.refreshStats()
            let mio = canaleDellaChat(detto: said, store: store)?.id
            let seen = store.projects.filter { $0.views != nil && (mio == nil || $0.channelId == mio) }.sorted { ($0.views ?? 0) > ($1.views ?? 0) }
            if seen.isEmpty { post("Non ho ancora statistiche: servono video pubblicati su un canale collegato.") }
            else {
                post("I migliori:\n" + seen.prefix(5).map { "• \($0.youtubeTitle): \($0.views ?? 0) visualizzazioni" }.joined(separator: "\n")
                     + "\nGli agenti usano questi risultati per scegliere i prossimi argomenti.")
            }
        case "impara":
            // il modello puo' aver letto una pagina web: si impara solo quello che somiglia alle tue parole
            guard var c = channel(), let v = a.value, !v.isEmpty, let lesson = Curatore.dettata(v, detto: said) else { post("Dimmi con parole tue cosa vuoi che impari."); return }
            c.learn(lesson)
            store.update(c)
            post("Salvato nella memoria di \(c.title): \"\(lesson)\". Lo seguo da ora in ogni video.")
        case "imposta":
            guard let c = channel(), let f = a.field, let v = a.value else { post("Cosa vuoi cambiare?"); return }
            // chi vede i video si cambia solo se ne hai parlato tu: il modello puo' averlo letto in una pagina
            if ["privacy", "visibilita"].contains(f.lowercased()), ScriptParser.find(#"\b(?:ved\w+|vist\w+|guard\w+|pubblic\w+|privat\w+|nascos\w+|nascond\w+|elenco|link|visibil\w+|privacy|tutti|nessuno|solo)\b"#, in: ScriptParser.fold(said)) == nil {
                post("Non cambio chi vede i video se non me lo dici tu. Chi li deve vedere? Tutti, solo chi ha il link, o solo tu?"); return
            }
            // una domanda non e' un ordine: si dice com'e' adesso e come cambiarlo
            if ["privacy", "visibilita"].contains(f.lowercased()), ComandoCanale.soloDomanda(said) {
                post("Adesso i prossimi video di \(c.title) si caricano cosi': \(c.privacy.label.lowercased()). Per cambiarlo scrivimi \"metti i video pubblici\", \"non in elenco\" (li vede chi ha il link) oppure \"privati\"."); return
            }
            imposta(c, f, v, aggiunge: ScriptParser.find(#"\b(?:anche|pure|aggiung\w+)\b"#, in: said) != nil, said: said, store: store)
        case "autopilota":
            // vale quello che hai detto tu; se non l'hai ordinato (l'ha capito il modello) prima si chiede
            guard let acceso = OrdineChiaro.autopilota(said) else { chiediAutopilota(a.value?.lowercased() != "off"); return }
            if !acceso { store.stopAutopilot(); post("Autopilota fermato.") }
            else {
                var any = false
                let questo = canaleDellaChat(detto: said, store: store) ?? (store.channels.contains(where: \.autopilot) ? nil : channel())
                if let c = questo, !c.autopilot, !c.pilotaPermesso { post(Channel.mancaPilota(c)); return }
                // nella chat di un canale si accende per quel canale (gli altri gia' accesi restano accesi)
                if let c = canaleDellaChat(detto: said, store: store), !c.autopilot { var c = c; c.autopilot = true; store.update(c); any = true }
                if !store.channels.contains(where: \.autopilot), var c = channel() { c.autopilot = true; store.update(c); any = true }
                if !store.channels.contains(where: \.autopilot) { post("Non hai ancora canali: dimmi \"crea il canale AI\"."); return }
                ContestoChat.$conversazione.withValue(nil) { store.runAutopilot() }   // ogni canale lavora nella sua conversazione
                post("Autopilota avviato\(any ? " (l'ho attivato sul canale)" : ""): dove fa tutto lui preparo e pubblico da sola, dove si decide insieme faccio le idee approvate e ti chiedo prima di pubblicare. Tieni l'app aperta e il telefono in carica.")
            }
        case "aggiorna_canale":
            guard let c = channel() else { post("Prima crea un canale (dimmi \"crea il canale AI\")."); return }
            post("Scrivo descrizione e parole chiave di \(c.title) guardando i video che vanno…")
            post(await store.refreshBranding(c))
            chiediModifica(c.id)
        case "copertina":
            guard let c = channel() else { post("Prima crea un canale."); return }
            let scheda = apri(.copertina, "Copertina di \(c.title)")
            let (file, msg) = await store.applyBanner(c, tagline: a.value)
            chiudi(scheda, ok: file != nil, immagine: file.map { String($0.path.dropFirst(store.docs.path.count + 1)) })
            post(msg, image: file.map { String($0.path.dropFirst(store.docs.path.count + 1)) })
            if let m = Gestione.shared.modifiche.last(where: { if case .copertina = $0.cosa { $0.canale == c.id } else { false } }), file != nil { chiedi(m.testo + "\n" + Gestione.domanda, .modifica(m.id)) }
        case "calendario":
            guard let c = channel() else { post("Prima crea un canale (dimmi \"crea il canale AI\")."); return }
            if !store.libero { rimanda(a, detto: said, "Sto lavorando (\(store.busy ?? "autopilota")): il calendario e' in coda, lo faccio appena finisco."); return }
            let days = Int((a.value ?? "").filter(\.isNumber)).map { max(1, min(14, $0)) } ?? 7
            post("Lo Stratega pianifica \(days) giorni di \(c.title) (argomenti nuovi, orari studiati)…")
            let calendario = await store.makeCalendar(c, days: days)
            if store.channel(c.id)?.guidato == true { mostraProposte(calendario, canale: c.id); return }
            post(calendario + "\nL'autopilota li fa in quest'ordine e li programma su YouTube. Vuoi cambiare qualcosa? Dimmelo.")
        case "orari":
            guard let c = channel() else { post("Prima crea un canale."); return }
            let mine = store.projects.filter { $0.channelId == c.id }
            let next = ScheduleStudy.nextSlot(channel: c, long: store.nextKind(for: c) == .long, all: store.projects)
            post("**Orari di \(c.title)**\n" + (ScheduleStudy.scelte(c).map { $0 + "\n" } ?? "") + ScheduleStudy.report(mine)
                 + "\nProssima uscita: \(ChannelFolder.dateFormat.string(from: next)).\n"
                 + (ScheduleStudy.scelte(c) != nil ? "Uso solo le ore che hai scelto: si cambiano nelle impostazioni del canale." : "All'inizio uso gli orari che rendono di piu' in Italia; con le visualizzazioni dei tuoi video li correggo da sola.") + " Canali diversi non escono mai insieme.")
            store.writeChannelFolder(c)
        case "nuovo_canale":
            let title = (a.channel ?? a.topic ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let brief = (a.value ?? said).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { post("Come si chiama il canale e di cosa parla?"); return }
            let c = store.newChannel(title: title, brief: brief)
            post("Creato \"\(c.title)\" (\(c.contentMix.label)). La sua memoria e' in \(Cartella.inFile) > Canali > \(ChannelFolder.name(c)). Nel menu in alto a sinistra ha la sua conversazione. Ora dimmi \"collega \(c.title)\" per collegarlo al tuo account YouTube, poi \"fai il calendario\".")
        case "collega":
            let target = channel().flatMap { $0.isConnected ? nil : $0 }
            post("Apro l'accesso Google\(target.map { " per \($0.title)" } ?? ""): scegli l'account del canale.")
            let before = Set(store.channels.filter(\.isConnected).map(\.id))
            store.erroreChat = nil
            await store.connectChannel(into: target?.id, istruisci: false)
            if let c = store.channels.first(where: { $0.isConnected && !before.contains($0.id) }) {
                post("Collegato **\(c.title)**. Da ora posso pubblicare e programmare i video, e aggiornare descrizione e copertina.")
                await store.invitaIstruzioni(c.id)      // dopo questo messaggio: la domanda deve restare l'ultima cosa detta
            } else if let e = store.erroreChat { post("Non collegato: \(e)"); store.erroreChat = nil }
        case "nuovo_canale_ai":
            store.update(Channel.aiPreset())
            post("Creato \"AI Spiegata\": Shorts + video lunghi in italiano, le idee le propongo io e le approvi tu (o dimmi \"fai tutto tu\"). Collegalo a YouTube da Canali quando vuoi.")
        case "addestra":
            guard AddestramentoMac.acceso else { post(AddestramentoMac.spento); return }
            do {
                _ = try store.exportTrainingData(quiet: true)
                USBLink.shared.request(full: false)
                post("Richiesta pronta (anche le chat con 👍). Collega l'iPhone al Mac col cavo: il Mac addestra da solo, fa l'esame e mi rimette il modello nuovo. Lo stato lo vedi qui in alto e in Impostazioni > Aiuto dal Mac.")
            } catch { post("Non riesco a preparare i dati: \(error.localizedDescription)") }
        default:
            await azioneGestione(a, canale: channel(), said: said, store: store)
        }
    }

    /// "voce da uomo" dentro una richiesta: qui non si cambia, ma si dice dove.
    static func doveVoce(_ ignote: [String]) -> String {
        ignote.contains { ScriptParser.fold($0).range(of: #"\bvoc[ei]\b"#, options: .regularExpression) != nil } ? " La voce si sceglie in Canali > Voce." : ""
    }

    /// Esempi di training dalla chat: solo le risposte con 👍, senza quello che arriva da pagine web o dal programmatore.
    func trainingExamples() -> [(PromptRecord, String)] {
        let suoi = RulesStore.shared.testiDelProgrammatore
        return MemoriaEsempi.unici(messages.compactMap { m in
            guard let r = m.record, let a = m.answer, m.rating != -1, !MemoriaEsempi.daPagina(r), !MemoriaEsempi.delProgrammatore([r.system, r.prompt, a], suoi) else { return nil }
            let good = m.rating == 1  // solo le risposte che hai approvato con 👍: il modello non impara dai suoi errori
            return good ? (r, a) : nil
        })
    }
}

extension JSONEncoder {
    static var sorted: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return e
    }
}

extension AppStore {
    /// Lo stato scritto come nella misura delle istruzioni (ChatBrain.istruzioni): una prova lo confronta byte per byte con quello della gara.
    func statoMisurato(_ solo: Channel?) -> String {
        func corto(_ p: VideoProject) -> String { p.isLong ? "lungo" : "Short" }
        func elenco(_ v: [VideoProject], _ quanti: Int, _ dentro: (Int, VideoProject) -> String) -> String {
            v.isEmpty ? "nessuno" : (v.prefix(quanti).enumerated().map { "\"\($1.youtubeTitle)\" (\(dentro($0, $1)))" } + (v.count > quanti ? ["altri \(v.count - quanti)"] : [])).joined(separator: "; ")
        }
        let film = "Faccio il video: "
        var r = ["ADESSO: " + (busy.map { b in b.hasPrefix(film) ? "sta montando il video \"\(b.dropFirst(film.count))\"" + (progress > 0 ? ", \(Int(progress * 100))% fatto" : "") : "sta lavorando: \(b)" } ?? (libero ? "non sta facendo niente" : "l'autopilota sta lavorando"))]
        if let c = solo {
            r.append("CONVERSAZIONE: canale \"\(c.title)\", tutto vale per questo canale." + (c.niche.isEmpty ? "" : " Parla di \(c.niche.prefix(160))" + (c.tone.isEmpty ? "" : ", tono \(c.tone.prefix(80))")))
        } else if channels.count > 1 { r.append("CONVERSAZIONE: generale, vale per tutti i canali") }
        let tipi: [ContentMix: String] = [.shorts: "solo Short", .long: "solo video lunghi", .both: "Short e lunghi"]
        r.append("CANALI: " + (channels.isEmpty ? "nessuno, va ancora creato il primo" : (solo.map { [$0] } ?? channels).map { c in
            "\"\(c.title)\" (\(tipi[c.contentMix]!), \(c.isConnected ? "collegato a YouTube" : "NON collegato"), autopilota \(c.autopilot ? "acceso" : "spento"))" }.joined(separator: "; ")))
        let miei = projects.filter { solo == nil || $0.channelId == solo?.id }.sorted { $0.createdAt > $1.createdAt }
        let pronti = miei.filter { $0.status == .rendered || $0.status == .uploading }, usciti = miei.filter { $0.status == .uploaded }
        if solo == nil, pronti.isEmpty, usciti.isEmpty { r.append("VIDEO: nessuno") } else {
            r.append("VIDEO PRONTI, non ancora pubblicati: " + elenco(pronti, 5) { corto($1) + ($1.status == .uploading ? ", si sta caricando" : "") })
            r.append("VIDEO PUBBLICATI: " + elenco(usciti, 3) { n, p in corto(p) + (p.views.map { ", \($0)" + (n == 0 ? " visualizzazioni" : "") } ?? "") })
        }
        let storti = miei.prefix(5).filter { $0.status == .failed }
        if !storti.isEmpty { r.append("VIDEO NON RIUSCITI: " + elenco(storti, 5) { corto($1) }) }
        return r.joined(separator: "\n")
    }

    /// La risposta a "stato": canali, ultimi video, cosa sta facendo.
    /// `solo`: un canale soltanto (la chat di quel canale).
    func chatState(solo: UUID? = nil) -> String {
        var s = "Adesso: \(busy ?? (libero ? "libera" : "autopilota in corso"))\n"
        if channels.isEmpty { s += "Nessun canale.\n" }
        for c in channels where solo == nil || c.id == solo {
            let mine = projects.filter { $0.channelId == c.id }
            s += "Canale \"\(c.title)\" (\(c.contentMix.label), \(c.isConnected ? "collegato a YouTube" : "non collegato"), autopilota \(c.autopilot ? "on" : "off")): "
            s += "\(mine.filter { $0.status == .rendered }.count) pronti, \(mine.filter { $0.status == .uploaded }.count) pubblicati\n"
        }
        let last = projects.filter { solo == nil || $0.channelId == solo }.sorted { $0.createdAt > $1.createdAt }.prefix(5)
        if !last.isEmpty {
            s += "Ultimi video: " + last.map { "\"\($0.youtubeTitle)\" (\($0.isLong ? "lungo" : "Short"), \($0.status.label)\($0.views.map { ", \($0) visual." } ?? ""))" }.joined(separator: "; ")
        }
        return s
    }
}
