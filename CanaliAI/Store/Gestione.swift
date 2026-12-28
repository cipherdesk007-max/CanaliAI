import Foundation
import SwiftUI

/// Quello che aspetta una risposta e quello che si e' letto da YouTube per gestire i canali. I commenti restano solo in memoria.
@MainActor
final class Gestione: ObservableObject {
    static let shared = Gestione()
    /// Modifiche pronte, da confermare una per una. Niente di quello che c'e' qui e' gia' in pubblico.
    @Published var modifiche: [ModificaPubblica] = [] { didSet { salva() } }
    @Published var profili: [UUID: DatiCanale] = [:] { didSet { salva() } }
    @Published var commenti: [UUID: [Commento]] = [:]
    @Published var bozze: [String: String] = [:]
    /// Il video di cui si sta mostrando l'anteprima prima di pubblicare.
    @Published var daPubblicare: DaVedere?
    @Published var lavoro: String?
    /// Le domande aperte in chat e gli ok in fila (vedi Domande).
    var domande = Domande() { didSet { if domande != oldValue { salva() } } }
    var mandate: [String] = [] { didSet { salva() } }        // le ultime risposte: servono a non mandarne di uguali
    var avvisati: Set<UUID> = []
    var inCoda: Set<UUID> = []                              // canali che aspettano che l'app sia libera
    var sveglia: Set<UUID> = []                             // canali da fare subito mentre l'autopilota continuo riposa
    var adesso: Set<UUID> = []                              // idee ordinate da te dove l'autopilota e' spento: solo queste
    var caricando: Set<UUID> = []
    var riprova: Task<Void, Never>?
    /// "Ferma" ferma anche quello che aspettava il turno: le idee restano approvate nel piano.
    func fermaOrdini() { inCoda = []; sveglia = []; adesso = [] }

    struct DaVedere: Identifiable { let id: UUID }
    fileprivate struct Disco: Codable { var modifiche: [ModificaPubblica]; var profili: [UUID: DatiCanale]; var domande: Domande?; var mandate: [String] }
    private let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("canaliai-gestione.json")
    private var pronto = false

    init() {
        if FileManager.default.fileExists(atPath: file.path) {
            let d = try? Data(contentsOf: file)
            if d.map(Self.leggibile) != true { Aggiornamento.rovinato(Migrazione.gestione) }     // originale da parte: si salva quello che si legge
            let x = d.map(Self.leggi) ?? Disco(modifiche: [], profili: [:], domande: nil, mandate: [])
            modifiche = x.modifiche; domande = x.domande ?? Domande(); mandate = x.mandate
            profili = x.profili.filter { $0.value.letto > Date().addingTimeInterval(-30 * 86400) }     // regole di YouTube: niente dati vecchi di oltre 30 giorni
        }
        pronto = true
    }
    nonisolated static func leggibile(_ d: Data) -> Bool { (try? JSONDecoder().decode(Disco.self, from: d)) != nil }
    /// Senza le domande che non hanno piu' il loro messaggio (`Domande.solo`); modifiche, regole e video in attesa del tuo ok restano.
    nonisolated static func senzaAperte(_ d: Data, messaggi: Set<UUID>) -> Data? {
        guard var x = try? JSONDecoder().decode(Disco.self, from: d), let q = x.domande else { return nil }
        x.domande?.solo(messaggi)
        return x.domande == q ? nil : try? JSONEncoder().encode(x)
    }
    nonisolated static func aperte(_ d: Data) -> (domande: Domande, modifiche: Set<UUID>) {
        let x = leggi(d)
        return (x.domande ?? Domande(), Set(x.modifiche.map(\.id)))
    }
    /// Un pezzo rovinato non fa perdere gli altri.
    nonisolated private static func leggi(_ d: Data) -> Disco {
        if let x = try? JSONDecoder().decode(Disco.self, from: d) { return x }
        struct Largo: Decodable { var modifiche: [Tollerante<ModificaPubblica>]?; var domande: Tollerante<Domande>?; var mandate: Tollerante<[String]>? }
        let l = try? JSONDecoder().decode(Largo.self, from: d)
        return Disco(modifiche: l?.modifiche?.compactMap(\.valore) ?? [], profili: [:], domande: l?.domande?.valore, mandate: l?.mandate?.valore ?? [])
    }
    /// Appena rimesso dalla copia di riserva: quello di adesso vince, il resto torna. Ogni modifica chiede comunque il tuo si'.
    func riprendiDallaCopia() {
        guard let x = (try? Data(contentsOf: file)).map(Self.leggi) else { return }
        let ora = modifiche
        x.modifiche.forEach(metti)
        ora.forEach(metti)
        mandate = x.mandate + mandate
    }
    private func salva() {
        guard pronto, let d = try? JSONEncoder().encode(Disco(modifiche: modifiche, profili: profili, domande: domande, mandate: Array(mandate.suffix(50)))) else { return }
        try? d.write(to: file, options: .atomic)
    }

    /// Una sola modifica in attesa per la stessa cosa: la nuova sostituisce la vecchia.
    func metti(_ m: ModificaPubblica) {
        func tipo(_ x: ModificaPubblica) -> String {
            switch x.cosa { case .testi: "t"; case .copertina: "c"; case .video(let id, _): "v" + id; case .playlist(let t, _, _): "p" + t; case .inPlaylist(let id, _): "i" + id; case .risposta(let c, _): "r" + c; case .dopoOk(let v, _): "o\(v)" }
        }
        modifiche = modifiche.filter { !($0.canale == m.canale && tipo($0) == tipo(m)) } + [m]
    }
    /// Canale tolto dall'app: via anche quello che si era letto da YouTube.
    func dimentica(_ canale: UUID) { modifiche.removeAll { $0.canale == canale }; profili[canale] = nil; commenti[canale] = nil }
    func togli(_ id: UUID) { modifiche.removeAll { $0.id == id } }
    static let domanda = "Va bene? Scrivi \"sì\" per metterlo su YouTube, \"no\" per lasciar perdere."
}

// MARK: - Chi decide: fare e pubblicare

extension IdeaPiano {
    /// Se non ci sono dati lo si dice: i motivi non si inventano.
    var motivo: String { (perche ?? []).isEmpty ? "e' un tema del canale che non hai ancora fatto; non ho dati per dire se andra' bene" : perche!.joined(separator: "; ") }
}
extension Channel {
    /// Qui niente parte senza un'idea approvata.
    var guidato: Bool { decide == .insieme || decide == .io }
    var lingua2: String { String(language.prefix(2)).lowercased() }
}

@MainActor
extension AppStore {
    /// Mette d'accordo il piano col vecchio calendario e con i video fatti.
    func allineaPiani(avvio: Bool = false) {
        var cambiato = false
        for i in channels.indices { cambiato = Piano.allinea(&channels[i], progetti: projects, avvio: avvio) || cambiato }
        if cambiato { save() }
    }
    func modificaPiano(_ id: UUID, _ f: (inout Channel) -> Void) {
        guard var c = channel(id) else { return }
        Piano.allinea(&c, progetti: projects)
        f(&c)
        update(c)
        writeChannelFolder(c)
    }
    func scegliChiDecide(_ id: UUID, _ d: ChiDecide) {
        guard var c = channel(id), c.decide != d else { return }
        Piano.allinea(&c, progetti: projects)
        c.decide = d
        // da "fa tutto lui" a "insieme": le idee dell'AI non ancora fatte tornano proposte; le tue restano approvate
        if c.guidato { Piano.salva(&c, (c.piano ?? []).map { var x = $0; if x.stato == .approvata && !x.tua { x.stato = .proposta }; return x }); Piano.numera(&c) }
        update(c)
        log("Regole", "\(c.title): \(d.label.lowercased())")
    }

    private func firma(_ p: VideoProject) -> String {
        guard let t = p.thumbnailFile, let a = try? FileManager.default.attributesOfItem(atPath: videosDir.appendingPathComponent(t).path) else { return "" }
        return "\(t) \(a[.size] ?? 0) \((a[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"
    }
    /// Titoli e descrizioni tradotti pronti: l'ok copre anche quelli, e l'anteprima li mostra.
    func altriTesti(_ p: VideoProject) -> [String] {
        guard let c = channel(p.channelId) else { return [] }
        return Traduttore.buone(p, c).map { "\(Traduttore.lingua($0.lingua)?.nome ?? $0.lingua): \($0.titolo)\n\(Traduttore.descrizione($0, p))" }
    }
    func impronta(_ p: VideoProject) -> String { Regia.impronta(p, copertina: firma(p), altri: altriTesti(p)) }
    func approvatoValido(_ p: VideoProject) -> Bool { p.approvato != nil && p.approvato == impronta(p) }
    /// Tutto passa da Regia.decidi: qui si raccolgono solo i fatti. Il confronto con gli altri video si fa solo se il resto va bene (e' il piu' lento).
    func decisione(_ p: VideoProject, _ ordine: Regia.Ordine) -> Regia.Esito {
        let c = channel(p.channelId), m = Pubblicazione.motivi(p), lavori = LavoriStore.shared
        var u = Regia.Uscita(
            modo: c.flatMap(chiDecide), ordine: ordine, originale: true,
            pronto: (projects.first { $0.id == p.id } ?? p).status == .rendered && !lavori.ciLavora(p.id) && videoURL(p).map { FileManager.default.fileExists(atPath: $0.path) } ?? false,
            testoVero: !m.contains(.modello), giaSu: p.youtubeVideoId != nil, collegato: c?.isConnected ?? false, daSolo: autoUpload,
            approvato: approvatoValido(p), fatti: !m.contains(.fatti), richieste: p.indicazioni?.problemi(p).isEmpty ?? true, aMano: m.contains(.aMano), fantasia: m.contains(.fantasia),
            dubbio: m.first { $0 == .bocciato || $0 == .immagini || $0 == .semplici || $0 == .delicato || $0 == .creato || $0 == .inProva }.map { "\($0.testo.prefix(1).uppercased() + $0.testo.dropFirst()): decidi tu." } ?? lavori.dubbio(p.id) ?? RegoleVive.problemi(p).first.map { "\($0.prefix(1).uppercased() + $0.dropFirst()). Decidi tu." })
        let r = Regia.decidi(.caricare(u))
        guard r.ok, ordine == .autopilota || u.modo == .io, !u.approvato else { return r }
        let g = Originalita.valuta(p, tutti: projects + (c?.soloTitoli ?? []), scelti: c?.videosPerDay ?? 1)
        u.originale = g.daSolo
        if !g.testo.isEmpty { u.somiglia = g.testo }
        return Regia.decidi(.caricare(u))
    }
    /// Tutto quello che va guardato prima di dire si': lo mostrano la chat e l'anteprima.
    func dubbi(_ p: VideoProject) -> [String] {
        let g = Originalita.valuta(p, tutti: projects, scelti: channel(p.channelId)?.videosPerDay ?? 1)
        var out: [String] = Pubblicazione.motivi(p).filter { $0 != .aMano }.map { $0 == .fatti ? "i fatti non sono tutti ritrovati nelle fonti: leggilo bene" : $0.testo }
        if g.livello > .bene { out.append(g.testo) }
        if let d = LavoriStore.shared.dubbio(p.id) { out.append(d) }
        out += p.indicazioni?.problemi(p) ?? []
        out += RegoleVive.problemi(p)
        return out
    }
    /// Si puo' fare un video nuovo su questo canale, senza un'idea gia' nel piano?
    func puoProdurre(_ c: Channel, _ ordine: Regia.Ordine) -> Bool { Regia.decidi(.produrre(.init(modo: c.decide, ordine: ordine, idea: nil, acceso: c.autopilot))).ok }
    /// Per l'autopilota: puo' caricarlo da solo? Il perche' va nel registro una volta sola.
    func decisioneTua(_ p: VideoProject) -> Bool {
        let r = decisione(p, .autopilota)
        if !r.ok { if Gestione.shared.avvisati.insert(p.id).inserted { log("Editore", "\"\(p.youtubeTitle)\" non lo carico da solo: \(r.perche)") } }
        else if case let g = Originalita.valuta(p, tutti: projects, scelti: channel(p.channelId)?.videosPerDay ?? 1), g.livello > .bene { log("Editore", "\"\(p.youtubeTitle)\": \(g.testo)") }
        return r.ok
    }
    /// Prima di ogni caricamento. true = fermati: serve il tuo ok (si apre l'anteprima) o non si puo'.
    func fermaPubblicazione(_ p: VideoProject) -> Bool {
        switch decisione(p, .utente) {
        case .si: return false
        case .chiedi: Gestione.shared.daPubblicare = .init(id: p.id); return true
        case .no(let s): errorMessage = s; return true
        }
    }

    /// Hai visto titolo, copertina e testo e hai detto di si'.
    func pubblicaApprovato(_ id: UUID) async -> String {
        guard var p = projects.first(where: { $0.id == id }) else { return "Non trovo piu' questo video." }
        guard p.youtubeVideoId == nil else { return "E' gia' su YouTube: https://youtu.be/\(p.youtubeVideoId!)" }
        guard let c = channel(p.channelId), c.isConnected else { return "Prima collega \(channel(p.channelId)?.title ?? "il canale") a YouTube, in Canali." }
        let guai = TestiYouTube.problemi(titolo: p.youtubeTitle, descrizione: VoiceDisclosure.description(p.description, language: c.language), tag: p.tags)
        guard guai.isEmpty else { return "YouTube non accetterebbe questi testi: \(guai.joined(separator: "; ")). Correggili e riprova." }
        p = conOrarioBuono(p)
        p.approvato = impronta(p)
        p.tenuto = nil
        update(p)
        Gestione.shared.domande.togli(video: id)
        guard Gestione.shared.caricando.insert(id).inserted else { return "Lo sto gia' caricando." }
        defer { Gestione.shared.caricando.remove(id) }
        return await caricaEDici(p) ?? "E' cambiato qualcosa dopo il tuo ok: guarda di nuovo l'anteprima."
    }

    /// "No" o "lo tengo": un ok di prima non vale piu' e nessuno lo carica da solo finche' non lo chiedi tu.
    func tieni(_ id: UUID) {
        guard var p = projects.first(where: { $0.id == id }) else { return }
        p.tenuto = true; p.approvato = nil
        update(p)
    }

    /// L'ora prevista e' passata (ok arrivato tardi, quota finita, niente rete): il prossimo posto buono, mai fuori all'improvviso.
    /// La chiama `upload`, quindi vale per ogni strada.
    func conOrarioBuono(_ p: VideoProject) -> VideoProject {
        guard let q = p.publishAt, q < Date().addingTimeInterval(20 * 60), let c = channel(p.channelId) else { return p }
        var p = p
        p.publishAt = ScheduleStudy.nextSlot(channel: c, long: p.isLong, all: projects.filter { $0.id != p.id })
        return p
    }

    /// Carica e dice la verita': fatto, quota finita o errore. nil = serve il tuo ok, e l'ha gia' chiesto.
    func caricaEDici(_ p: VideoProject) async -> String? {
        switch decisione(p, .utente) {
        case .chiedi: ChatStore.shared.chiediOk(p, store: self); return nil
        case .no(let s): return "Non l'ho caricato. " + s
        case .si: break
        }
        await upload(p)
        let f = projects.first { $0.id == p.id } ?? p
        if f.status == .uploaded, let y = f.youtubeVideoId {
            // si dice quello che risponde YouTube, non quello che si e' chiesto
            let vero = await visibilitaVera(f)
            return SceltaUscita.esito(link: "https://youtu.be/\(y)", visibilita: vero?.visibilita, esce: vero?.esce, chiesto: f.publishAt.flatMap { $0 > Date() ? $0 : nil })
        }
        let resta = approvatoValido(f) ? " Il tuo ok resta valido." : ""
        if let q = quotaBlockedUntil, q > Date() {
            if approvatoValido(f) { riprovaDopo(q) }
            return "Non e' ancora su YouTube: la quota di oggi e' finita, si azzera \(ChannelFolder.dateFormat.string(from: q)). " + (approvatoValido(f) ? "Lo carico da sola se l'app e' aperta, se no appena la riapri." : "Riprova dopo.") + resta
        }
        let dove = daRiprovare(f) || daRiprendere(f) ? "Lo trovi in Oggi, con il tasto Riprova." : "Scrivimi \"pubblica\" per riprovare."
        return "Non e' ancora su YouTube: \(f.lastError ?? "il caricamento non e' partito"). " + dove + resta
    }
    /// Approvato da te ma non ancora su YouTube (rete, quota).
    func daRiprovare(_ p: VideoProject) -> Bool { p.status == .rendered && p.youtubeVideoId == nil && p.tenuto != true && approvatoValido(p) && channel(p.channelId)?.isConnected == true }
    /// Un caricamento non riuscito dove il tuo ok non serve (fa tutto lui, o non hai ancora scelto). Un video pronto ha `lastError` solo per questo.
    /// Non riparte da solo come quelli approvati: lo ritenta l'autopilota se e' acceso, o tu da Oggi.
    func daRiprendere(_ p: VideoProject) -> Bool {
        guard p.status == .rendered, p.youtubeVideoId == nil, p.tenuto != true, p.lastError != nil, !ChatStore.shared.aspettaRisposta(p.id), case .si = decisione(p, .utente) else { return false }
        return true
    }
    /// All'apertura dell'app, quando si azzera la quota e a ogni giro. L'ok l'hai gia' dato, quindi non dipende da "carica da solo".
    func riprovaApprovati(_ canale: UUID? = nil) async {
        for p in projects.filter({ daRiprovare($0) && (canale == nil || $0.channelId == canale) }) {
            if let q = quotaBlockedUntil, q > Date() { riprovaDopo(q); return }
            if Task.isCancelled { return }
            let t = await pubblicaApprovato(p.id)
            if projects.first(where: { $0.id == p.id })?.status == .uploaded { ContestoChat.nelCanale(p.channelId) { ChatStore.shared.post(t, projectId: p.id) } }
        }
    }
    private func riprovaDopo(_ q: Date) {
        Gestione.shared.riprova?.cancel()
        Gestione.shared.riprova = Task { do { try await Task.sleep(nanoseconds: UInt64(max(1, q.timeIntervalSinceNow + 60)) * 1_000_000_000) } catch { return }; await riprovaApprovati() }
    }

    // MARK: fare i video

    /// Le richieste per questo argomento: quelle appena dette, o quelle scritte nel piano.
    func richieste(_ ind: Indicazioni?, canale: UUID, argomento: String) -> Indicazioni? {
        let r = ind ?? ideaPer(canale, argomento)?.indicazioni
        return r?.vuote == false ? r : nil
    }
    private func ideaPer(_ canale: UUID, _ argomento: String) -> IdeaPiano? {
        channel(canale)?.piano?.first { ($0.stato == .inCorso || $0.stato == .approvata || $0.stato == .ferma) && $0.testo.caseInsensitiveCompare(argomento) == .orderedSame }
    }
    /// Alla fine del copione: testi nei limiti, orario, richieste e piano. Sostituisce la chiamata diretta all'Editore.
    func rifinisci(_ p: inout VideoProject, team: AgentTeam, canale c: Channel, richieste r: Indicazioni?) async {
        let studio = c.isConnected ? await studiaTendenze(c) : nil
        for x in scriviTesti(&p, canale: channel(c.id) ?? c, studio: studio) { log("Testi", x) }
        await team.publisher(&p, channel: c, all: projects)
        if let q = ideaPer(c.id, p.topic)?.quando, q > Date(), c.privacy == .public { p.publishAt = q; log("Editore", "all'ora che hai chiesto: \(ChannelFolder.dateFormat.string(from: q))") }
        guard let r else { return }
        p.indicazioni = r
        // le frasi dettate da te sono parole tue: si controllano le altre
        if p.factsChecked != true, !r.obbligatorie.isEmpty {
            let dette = r.obbligatorie + RegoleVive.di(c.id).frasiFisse, mie = Set(dette.map(Indicazioni.piega)), altre = p.shots.map(\.narration).filter { !mie.contains(Indicazioni.piega($0)) }
            p.factsChecked = Grounding.trusted([p.youtubeTitle] + altre, facts: team.memory.library, topic: p.topic, extra: ([c.title, c.niche, team.memory.extraResearch] + r.obbligatorie).joined(separator: " "))
        }
        let g = r.problemi(p)
        log("Richieste", g.isEmpty ? "rispettate tutte" : "da guardare: " + g.joined(separator: "; "))
    }

    enum DalPiano { case niente, fermata, motoreFermo, fatto(VideoProject) }
    /// Il copione della prossima idea approvata, con il suo tipo, la data e le richieste (se il copione c'e' gia' si rifa' solo il video).
    /// Lo usano tutti i giri: anche dove fa tutto lui, quello che hai dettato viene prima degli argomenti inventati.
    func scriviDalPiano(_ id: UUID, ordine: Regia.Ordine = .autopilota, solo: Set<UUID>? = nil) async -> DalPiano {
        allineaPiani()
        guard let c = channel(id), let idea = Piano.inOrdine(c.piano ?? []).first(where: { $0.stato == .approvata && solo?.contains($0.id) ?? true }),
              Regia.decidi(.produrre(.init(modo: c.decide, ordine: ordine, idea: idea.stato, acceso: c.autopilot))).ok else { return .niente }
        let prevista = Piano.date(c, tutti: projects)[idea.id]
        Gestione.shared.adesso.remove(idea.id)
        var p = projects.first { $0.id == idea.video && ($0.status == .failed || $0.status == .draft) && !$0.shots.isEmpty }
        if var v = p {
            v.status = .draft; v.lastError = nil
            if let q = v.publishAt, q < Date().addingTimeInterval(3600) { v.publishAt = prevista }
            update(v); p = v
        }
        modificaPiano(id) { Piano.cambia(&$0, idea.id) { $0.stato = .inCorso; if p == nil { $0.video = nil } } }
        if p == nil { p = await createProject(channel: c, topic: idea.testo, kind: idea.lungo ? .long : .short, indicazioni: idea.indicazioni) }
        guard let p else {
            let colpa = provaAltroArgomento, perche = createFailure
            modificaPiano(id) { Piano.cambia(&$0, idea.id) { $0.stato = colpa ? .ferma : .approvata; $0.nota = colpa ? perche : nil } }
            if colpa { ContestoChat.nelCanale(id) { ChatStore.shared.post("L'idea \"\(idea.testo)\" si e' fermata. \(perche) Puoi cambiarla o scartarla nel piano.") }; return .fermata }
            return .motoreFermo
        }
        modificaPiano(id) { Piano.cambia(&$0, idea.id) { $0.video = p.id; $0.quando = p.publishAt ?? prevista } }     // "fatta" lo diventa col video pronto
        return .fatto(p)
    }
    /// Dopo il rendering: l'idea e' fatta solo se il video c'e'. Se no si ferma, e si dice.
    func dopoIlVideo(_ video: UUID) {
        allineaPiani()
        guard let f = projects.first(where: { $0.id == video }), f.status == .failed || f.status == .draft, let c = channel(f.channelId), let i = c.piano?.first(where: { $0.video == video }) else { return }
        if i.stato == .inCorso { modificaPiano(c.id) { Piano.cambia(&$0, i.id) { $0.stato = .ferma; $0.nota = "il video non e' stato finito: da rifare" } } }
        ContestoChat.nelCanale(f.channelId) { ChatStore.shared.post("Il video \"\(i.testo)\" non e' riuscito: \(f.lastError ?? "si e' fermato a meta'"). Il copione c'e': lo trovi in Oggi, \"Video da rifare\".", projectId: video) }
    }
    /// Un video pronto: dove serve il tuo ok lo chiede, dove fa tutto lui lo carica, altrimenti lo mostra.
    func consegna(_ id: UUID) async {
        guard let f = projects.first(where: { $0.id == id }), f.status == .rendered, let c = channel(f.channelId) else { return }
        if c.guidato { ChatStore.shared.chiediOk(f, store: self, daSola: true); return }
        if case .chiedi = decisione(f, .autopilota) { ChatStore.shared.chiediOk(f, store: self, daSola: true); return }
        if c.decide == .lui, c.isConnected, autoUpload, caricaDaSolo(f) { if let t = await caricaEDici(f) { ChatStore.shared.post(t, projectId: id) }; return }
        ChatStore.shared.post("Pronto: \"\(f.youtubeTitle)\". Guardalo qui sotto.", projectId: id)
    }
    /// "Video da rifare": riparte dal copione che c'e'.
    func rifaiVideo(_ video: UUID) -> String {
        guard let p = projects.first(where: { $0.id == video }) else { return "Non trovo piu' questo video." }
        if let c = channel(p.channelId), let i = c.piano?.first(where: { $0.video == video }) {
            if p.status == .rendered { var v = p; v.status = .draft; update(v) }     // il copione c'e': non se ne scrive un altro, e intanto non si pubblica quello vecchio
            modificaPiano(c.id) { Piano.cambia(&$0, i.id) { $0.stato = .approvata; $0.nota = nil } }
            return faiAdesso(c.id, [i.id])
        }
        guard libero else { return "Sto lavorando: riprova appena finisco." }
        var v = p
        if v.status == .rendered { v.status = .draft; update(v) }
        Task { [v] in await ContestoChat.$conversazione.withValue(v.channelId) { await render(v); await consegna(video) } }
        return "Lo rifaccio adesso."
    }

    /// Idee ordinate da te da fare adesso, anche se l'autopilota del canale e' spento.
    func haOrdini(_ id: UUID) -> Bool { channel(id)?.piano?.contains { $0.stato == .approvata && Gestione.shared.adesso.contains($0.id) } ?? false }

    /// Il giro dove decidi tu: solo idee approvate, niente esce senza ok, e se mancano idee le propone.
    /// Con l'autopilota del canale spento, o se hai ordinato un video preciso, fa soltanto quello.
    func giroGuidato(_ id: UUID) async {
        allineaPiani()
        guard let inizio = channel(id) else { return }
        guard ContestoChat.conversazione == id else { await ContestoChat.$conversazione.withValue(id) { await giroGuidato(id) }; return }     // scrive nella conversazione del canale
        let g = Gestione.shared, soloOrdini = !inizio.autopilot || !inizio.guidato || haOrdini(id)     // "solo questo video" vuol dire solo questo
        await riprovaApprovati(id)
        for _ in 0..<max(1, soloOrdini ? max(20, g.adesso.count) : regolato(inizio).daPreparare) {
            if Task.isCancelled || (soloOrdini && !haOrdini(id)) { break }
            guard await siPuoContinuare(soloOrdini ? id : nil) else { break }
            let r = haOrdini(id) ? await scriviDalPiano(id, ordine: .utente, solo: g.adesso) : await scriviDalPiano(id)
            if case .fermata = r { continue }
            guard case .fatto(let p) = r else { if case .motoreFermo = r, !Task.isCancelled { errorMessage = createFailure }; break }
            await render(p)
            dopoIlVideo(p.id)
            await consegna(p.id)
        }
        await MacStudio.shared.raccogli(self)
        // finche' c'e' un video che aspetta il tuo ok non si aggiungono altre domande
        let attesa = g.domande.video.contains { v in projects.first { $0.id == v }?.channelId == id }
        if let c = channel(id), !soloOrdini, c.decide == .insieme, !attesa, !Task.isCancelled, Piano.proposte(c).isEmpty, Piano.prossima(c) == nil {
            ChatStore.shared.mostraProposte(await proponi(id), canale: id, daSola: true)
        }
    }
    /// L'autopilota continuo fra un giro e l'altro: dorme, ma se approvi qualcosa si sveglia per quel canale e poi torna a dormire.
    func riposo(fino: Date) async {
        autopilotRiposa = true
        while Date() < fino && !Task.isCancelled {
            if busy == nil, !ChatStore.shared.thinking, let id = Gestione.shared.sveglia.popFirst() { autopilotRiposa = false; await giroGuidato(id); if Task.isCancelled { return }; autopilotRiposa = true; continue }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
        // nel frattempo la chat puo' aver iniziato un video (fra il copione e il rendering `busy` e' vuoto): si aspetta che finisca
        while (busy != nil || ChatStore.shared.thinking) && !Task.isCancelled { try? await Task.sleep(nanoseconds: 1_000_000_000) }
        if !Task.isCancelled { autopilotRiposa = false }
    }

    /// Poche idee, ognuna con i suoi motivi veri. Quelle senza abbastanza fatti nelle fonti non si propongono.
    func proponi(_ id: UUID, quante: Int = 3, serie: (nome: String, lungo: Bool)? = nil) async -> String {
        allineaPiani()
        guard let c = channel(id) else { return "Non trovo il canale." }
        guard engine != nil else { return "Per proporre idee serve il modello AI (Impostazioni). Intanto dettale tu: \"domani fai un video su…\"." }
        let mio = busy == nil
        if mio { busy = "Cerco idee per \(c.title)" }
        defer { if mio { busy = nil } }
        let miei = projects.filter { $0.channelId == id }, storia = c.argomentiFatti(miei) + (c.piano ?? []).map(\.testo)
        let tendenze = c.isConnected ? await trending(for: c) : []
        var team = self.team
        team.memory = memory(for: c, projects: miei)
        team.memory.trending = tendenze.map(\.title)
        team.memory.tendenze = tendenzeLette(id)?.studio?.perStratega ?? ""
        var nuove: [IdeaPiano] = []
        func cerca(_ canale: Channel, _ n: Int, lungo: Bool, _ f: (inout IdeaPiano) -> Void = { _ in }) async {
            guard n > 0 else { return }
            let perf = miei.compactMap { p in p.views.map { (p.youtubeTitle, $0) } }
            for t in await team.strategist(channel: canale, history: storia + nuove.map(\.testo), count: n, performance: perf, long: lungo) where !Task.isCancelled {
                let fatti = WebResearch.enabled ? await team.researcher(topic: t, channel: c).count : nil
                if let fatti, fatti < Grounding.minFacts { log("Stratega", "\"\(t)\" non la propongo: \(fatti) fatti trovati"); continue }
                var i = IdeaPiano(testo: t, lungo: lungo)
                f(&i)
                i.perche = (i.perche ?? []) + Piano.motivi(t, lungo: lungo, canale: c, miei: miei, tendenze: tendenze.map { ($0.title, $0.views) }, fatti: fatti)
                nuove.append(i)
            }
        }
        if let serie {
            var x = c; x.niche = serie.nome
            var n = (c.piano ?? []).filter { $0.serie == serie.nome && $0.stato != .scartata }.count
            await cerca(x, quante, lungo: serie.lungo) { n += 1; $0.serie = serie.nome; $0.puntata = n; $0.perche = ["puntata \(n) della serie \"\(serie.nome)\" che hai chiesto"] }
        } else {
            for (r, giorno) in Piano.daRiempire(c) {
                var x = c; x.niche = r.nome
                let q = Piano.ora(giorno: giorno, canale: c, lungo: r.lungo, tutti: projects, occupate: Piano.occupate(channels) + nuove.compactMap(\.quando))
                await cerca(x, 1, lungo: r.lungo) { $0.serie = r.nome; $0.quando = q; $0.perche = ["e' l'appuntamento fisso \"\(r.nome)\""] }
            }
            // quello che chiede chi commenta, se i commenti li hai fatti leggere
            let com = Gestione.shared.commenti[id] ?? []
            for a in Commenti.unici(com.compactMap { Commenti.argomento($0.testo) }).filter({ a in !storia.contains { ScriptParser.similar($0, a) } }).prefix(1) {
                nuove.append(IdeaPiano(testo: a, perche: Piano.motivi(a, lungo: false, canale: c, miei: miei, tendenze: [], richieste: Commenti.quanti(a, com))))
            }
            let mix = RegoleVive.di(id).applicate(a: c).contentMix, resto = max(0, quante - nuove.count), lunghi = mix == .long ? resto : mix == .both ? (nextKind(for: c) == .long || resto >= 3 ? min(1, resto) : 0) : 0
            await cerca(c, resto - lunghi, lungo: false)
            await cerca(c, lunghi, lungo: true)
        }
        await MLXEngine.shared.unload()
        guard !nuove.isEmpty else { return "Non ho trovato idee nuove con abbastanza fatti. Dimmi tu un argomento, o descrivi meglio di cosa parla il canale." }
        // una serie chiesta da te dove fa tutto lui: le puntate sono gia' approvate
        if serie != nil && !c.guidato { for i in nuove.indices { nuove[i].stato = .approvata } }
        modificaPiano(id) { c in Piano.salva(&c, (c.piano ?? []) + nuove); Piano.numera(&c) }
        log("Stratega", "\(nuove.count) idee \(nuove[0].stato == .approvata ? "nel piano" : "da approvare") per \(c.title)")
        return nuove[0].stato == .approvata ? testoPiano(id) : testoProposte(id)
    }
    func testoProposte(_ id: UUID) -> String {
        guard let c = channel(id) else { return "" }
        let p = Piano.proposte(c), d = Piano.date(c, tutti: projects)
        guard !p.isEmpty else { return "Nessuna idea in attesa per \(c.title)." }
        var t = ["**Idee per \(c.title)**"]
        for i in p {
            let esce = d[i.id].map { ", uscirebbe " + ChannelFolder.dateFormat.string(from: $0) } ?? ""
            t.append("\(i.numero ?? 0). **\(i.testo)** (\(i.lungo ? "video lungo" : "Short")\(esce))\n   Perche': \(i.motivo).")
        }
        return t.joined(separator: "\n") + "\nRispondi per esempio \"ok la 1 e la 3\", \"no la 2\", \"la 2 cambiala in…\", o dimmi la tua."
    }
    func testoPiano(_ id: UUID) -> String {
        allineaPiani()
        guard let c = channel(id) else { return "" }
        let d = Piano.date(c, tutti: projects)
        func righe(_ s: StatoIdea) -> [String] {
            (c.piano ?? []).filter { $0.stato == s }.sorted { (d[$0.id] ?? .distantFuture) < (d[$1.id] ?? .distantFuture) }.map { i -> String in
                let n = i.numero.map { "\($0). " } ?? "", q = d[i.id].map { ", " + ChannelFolder.dateFormat.string(from: $0) } ?? "", nota = i.nota.map { ": " + $0 } ?? ""
                return "• " + n + i.testo + (i.lungo ? " (lungo)" : "") + q + nota
            }
        }
        var s = "**Piano di \(c.title)** · \(c.decide?.label ?? "come prima")"
        for (nome, stato) in [("In lavorazione", StatoIdea.inCorso), ("Approvate", .approvata), ("Aspettano te", .proposta), ("Ferme", .ferma)] { let r = righe(stato); if !r.isEmpty { s += "\n\(nome):\n" + r.joined(separator: "\n") } }
        for r in c.rubriche ?? [] { s += "\nSerie: \(r.nome)" + (r.giorno.map { ", ogni \(Quando.settimana[$0 - 1])" } ?? "") }
        return (c.piano ?? []).contains { Piano.viva($0) || $0.stato == .inCorso } ? s : s + "\nE' vuoto. Dimmi \"dammi 3 idee\" oppure \"domani fai un video su…\"."
    }

    // MARK: profilo su YouTube

    func leggiProfilo(_ id: UUID, forza: Bool = false) async throws -> DatiCanale {
        if !forza, let d = Gestione.shared.profili[id], d.letto > Date().addingTimeInterval(-6 * 3600) { return d }
        guard let c = channel(id), c.isConnected else { throw GoogleAuth.AuthError.failed("collega prima il canale a YouTube") }
        let d = try await YouTubeGestione.leggi(canale: c.youtubeChannelId, token: try await GoogleAuth.shared.accessToken(for: c))
        let g = Gestione.shared
        g.profili[id] = d
        // un "prima" che non e' piu' quello vero non si puo' confermare: la modifica si toglie
        for m in g.modifiche where m.canale == id && !m.valida(d) { g.togli(m.id); log("Profilo", "\(m.titolo): i testi su YouTube sono cambiati, tolta la modifica in attesa") }
        return d
    }
    func copioni(_ id: UUID) -> [String: String] {
        Dictionary(projects.filter { $0.channelId == id }.compactMap { p in p.youtubeVideoId.map { ($0, ([p.topic] + p.shots.map(\.narration)).joined(separator: " ")) } }, uniquingKeysWith: { a, _ in a })
    }

    /// Descrizione e parole chiave scritte dall'agente, pronte da confermare.
    func preparaTesti(_ c: Channel, descrizione: String, parole: [String]) async throws -> ModificaPubblica? {
        let d = try await leggiProfilo(c.id, forza: true)
        var testo = descrizione.replacingOccurrences(of: "<", with: "").replacingOccurrences(of: ">", with: "")
        testo = testo.components(separatedBy: "\n").map { ScriptParser.splitSentences($0).filter { TestiYouTube.promette($0, copione: c.niche) == nil }.joined(separator: " ") }.joined(separator: "\n")
        testo = TestiYouTube.accorcia(testo.trimmingCharacters(in: .whitespacesAndNewlines), 1000)
        let chiavi = YouTubeAPI.keywordString(parole)
        var r: [ModificaPubblica.Riga] = []
        if testo != d.descrizione { r.append(.init(nome: "Descrizione", prima: d.descrizione.isEmpty ? "(vuota)" : d.descrizione, dopo: testo)) }
        if chiavi != d.parole { r.append(.init(nome: "Parole chiave", prima: d.parole.isEmpty ? "(nessuna)" : d.parole, dopo: chiavi)) }
        guard !r.isEmpty else { return nil }
        return ModificaPubblica(canale: c.id, titolo: "Testi di \(c.title)", cosa: .testi(descrizione: testo, parole: chiavi), righe: r, primaCanale: .init(descrizione: d.descrizione, parole: d.parole))
    }
    func preparaVideo(_ c: Channel, _ v: DatiCanale.Video, _ nuovi: TestiVideo) -> ModificaPubblica? {
        let r = Profilo.differenze(v.testi, nuovi)
        return r.isEmpty ? nil : ModificaPubblica(canale: c.id, titolo: "Video \"\(v.titolo)\"", cosa: .video(id: v.id, nuovi: nuovi), righe: r, primaVideo: v.testi)
    }
    /// Testi sistemati per un video gia' online: dal suo copione, senza inventare. nil = non c'e' niente da migliorare con sicurezza.
    func testiMigliori(_ v: DatiCanale.Video, _ c: Channel) -> TestiVideo? {
        guard var p = projects.first(where: { $0.youtubeVideoId == v.id }), !p.shots.isEmpty else { return nil }
        p.youtubeTitle = v.titolo; p.description = v.descrizione; p.tags = v.tag.isEmpty ? ScriptParser.content(p.topic) : v.tag
        if v.descrizione.trimmingCharacters(in: .whitespacesAndNewlines).count < 40 {
            p.description = VoiceDisclosure.description(p.shots.prefix(3).map(\.narration).joined(separator: " "), language: c.language)
        }
        TestiYouTube.sistema(&p, canale: c)
        let t = TestiVideo(titolo: p.youtubeTitle, descrizione: p.description, tag: p.tags)
        return t == v.testi ? nil : t
    }
    func preparaPlaylist(_ id: UUID) async throws -> [ModificaPubblica] {
        guard let c = channel(id) else { return [] }
        let d = try await leggiProfilo(id)
        func nome(_ v: String) -> String { d.video.first { $0.id == v }?.titolo ?? v }
        return Profilo.gruppi(d, miei: projects.filter { $0.channelId == id }, piano: c.piano ?? []).map { g in
            let testo = "\(g.titolo): tutti i video di \(c.title) su questo tema."
            return ModificaPubblica(canale: id, titolo: "Nuova playlist pubblica \"\(g.titolo)\"", cosa: .playlist(titolo: g.titolo, descrizione: testo, video: g.video),
                                    righe: [.init(nome: "Descrizione", prima: "", dopo: testo), .init(nome: "Video", prima: "", dopo: g.video.map(nome).joined(separator: " · "))])
        }
    }

    /// Si chiama SOLO dopo il si' di una persona che ha visto prima e dopo.
    func applica(_ m: ModificaPubblica) async -> String {
        let g = Gestione.shared
        guard g.modifiche.contains(where: { $0.id == m.id }) else { return "Questa modifica non c'e' piu'." }
        guard g.lavoro == nil else { return "Sto gia' parlando con YouTube: un attimo e riprova." }
        guard let c = channel(m.canale), c.isConnected else { return "Il canale non e' collegato a YouTube." }
        guard Quota.basta(m.costo), quotaBlockedUntil.map({ $0 < Date() }) ?? true else { return "Oggi non c'e' abbastanza quota di YouTube (servono \(m.costo) unita'). La modifica resta pronta per domani." }
        g.lavoro = m.titolo
        defer { g.lavoro = nil }
        do {
            let token = try await GoogleAuth.shared.accessToken(for: c)
            switch m.cosa {
            case .testi(let d, let k):
                // il confronto e' col "prima" che hai visto, non con l'ultima lettura
                guard let prima = m.primaCanale else { throw YouTubeGestione.Cambiato() }
                try await YouTubeGestione.cambiaCanale(c.youtubeChannelId, descrizioneVista: prima.descrizione, paroleViste: prima.parole, descrizione: d, parole: k, lingua: c.lingua2, token: token)
                g.profili[c.id]?.descrizione = d; g.profili[c.id]?.parole = k
            case .copertina(let f):
                _ = try await YouTubeAPI.uploadBanner(file: docs.appendingPathComponent(f), token: token)    // la carica e la mette
                g.profili[c.id]?.copertina = "nuova"
            case .video(let id, let n):
                let guai = TestiYouTube.problemi(titolo: n.titolo, descrizione: n.descrizione, tag: n.tag)
                guard guai.isEmpty else { return "YouTube non l'accetterebbe: \(guai.joined(separator: "; "))." }
                guard let prima = m.primaVideo else { throw YouTubeGestione.Cambiato() }
                try await YouTubeGestione.cambiaVideo(id, prima: prima, nuovi: n, lingua: c.lingua2, token: token)
                if let i = g.profili[c.id]?.video.firstIndex(where: { $0.id == id }) { g.profili[c.id]?.video[i].titolo = n.titolo; g.profili[c.id]?.video[i].descrizione = n.descrizione; g.profili[c.id]?.video[i].tag = n.tag }
                if var p = projects.first(where: { $0.youtubeVideoId == id }) { p.youtubeTitle = n.titolo; p.description = n.descrizione; p.tags = n.tag; update(p) }
            case .playlist(let t, let d, let v):
                let id = try await YouTubeGestione.nuovaPlaylist(t, descrizione: d, lingua: c.lingua2, token: token)
                g.profili[c.id]?.liste.append(.init(id: id, titolo: t, descrizione: d))
                if let resto = await riempi(id, v, token) {
                    // la playlist c'e' gia': resta da confermare solo quello che manca, senza crearne un'altra
                    g.togli(m.id); g.metti(ModificaPubblica(canale: c.id, titolo: "Completa la playlist \"\(t)\"", cosa: .inPlaylist(id: id, video: resto.video), righe: [.init(nome: "Video da aggiungere", prima: "", dopo: "\(resto.video.count)")]))
                    return "Playlist \"\(t)\" creata, ma mancano \(resto.video.count) video: \(resto.perche)"
                }
            case .inPlaylist(let id, let v):
                let dentro = Set(try await YouTubeGestione.inPlaylist(id, token: token))
                if let resto = await riempi(id, v.filter { !dentro.contains($0) }, token) { return "Ne mancano ancora \(resto.video.count): \(resto.perche)" }
            case .dopoOk(let v, let cose):
                modifica(v) { $0.approvato = impronta($0); $0.daFinire = Array(Set(($0.daFinire ?? []) + cose)).sorted { a, b in cose.firstIndex(of: a) ?? 99 < cose.firstIndex(of: b) ?? 99 }; $0.tentativi = nil }
                Task { await finisciPubblicazione(v) }
            case .risposta(let id, let testo):
                let com = g.commenti[c.id]?.first { $0.id == id }
                if com?.risposto == true { g.togli(m.id); return "A questo commento hai gia' risposto." }
                if let x = Commenti.problema(testo, commento: com?.testo ?? "", gia: g.mandate, tua: true) { return "Non la mando: \(x)." }
                try await YouTubeGestione.rispondi(id, testo, token: token)
                g.mandate.append(testo)
                if let i = g.commenti[c.id]?.firstIndex(where: { $0.id == id }) { g.commenti[c.id]?[i].risposto = true }
                g.bozze[id] = nil
            }
            g.togli(m.id)
            log("Profilo", "\(m.titolo): fatto (\(Quota.oggi.unita) unita' usate oggi)")
            return "Fatto: \(m.titolo)."
        } catch is YouTubeGestione.Cambiato {
            g.togli(m.id)
            _ = try? await leggiProfilo(c.id, forza: true)
            return "Intanto su YouTube qualcosa e' cambiato, quindi non ho toccato niente. Ho riletto il canale: chiedimelo di nuovo e ti mostro il prima e dopo giusto."
        } catch {
            if "\(error)".contains("quotaExceeded") { quotaBlockedUntil = Self.nextQuotaReset() }
            return "Non riuscito, non ho cambiato niente: \(error.localizedDescription)"
        }
    }
    private func riempi(_ lista: String, _ video: [String], _ token: String) async -> (video: [String], perche: String)? {
        for (i, v) in video.enumerated() {
            do { try await YouTubeGestione.aggiungi(v, a: lista, token: token) } catch { return (Array(video[i...]), error.localizedDescription) }
        }
        if let c = Gestione.shared.profili.first(where: { $0.value.liste.contains { $0.id == lista } })?.key, let i = Gestione.shared.profili[c]?.liste.firstIndex(where: { $0.id == lista }) { Gestione.shared.profili[c]?.liste[i].quanti += video.count }
        return nil
    }

    // MARK: commenti

    /// Restituisce nil se li ha letti, altrimenti perche' no.
    func leggiCommenti(_ id: UUID) async -> String? {
        guard let c = channel(id), c.isConnected else { return "Collega prima il canale a YouTube." }
        guard GoogleAuth.puoCommenti(c) else { return "Per leggere e rispondere ai commenti Google vuole un permesso in piu'. Puoi darlo in Canali > \(c.title) > Commenti, oppure li apri in YouTube Studio." }
        do {
            Gestione.shared.commenti[id] = try await YouTubeGestione.commenti(canale: c.youtubeChannelId, token: try await GoogleAuth.shared.accessToken(for: c))
            return nil
        } catch {
            if YouTubeGestione.senzaPermesso(error) { return "Google dice che manca il permesso per i commenti: ricollega l'account da Canali > \(c.title) > Commenti." }
            return "\(error)".contains("commentsDisabled") ? "I commenti di questo canale sono spenti." : error.localizedDescription
        }
    }
    /// Una bozza alla volta. Non la manda: la fa vedere. nil = il modello non ha scritto niente di buono.
    func bozza(_ com: Commento, canale c: Channel) async -> String? {
        guard let engine else { return nil }
        let p = projects.first { $0.youtubeVideoId != nil && $0.youtubeVideoId == com.video }
        let titolo = p?.youtubeTitle ?? Gestione.shared.profili[c.id]?.video.first { $0.id == com.video }?.titolo ?? c.title
        for _ in 0..<2 {
            guard let r = try? await engine.complete(system: Commenti.sistema, prompt: Commenti.domanda(com, titolo: titolo, copione: p?.shots.map(\.narration).joined(separator: " ") ?? "", tono: c.tone)) else { return nil }
            let t = Commenti.pulisci(r)
            guard let x = Commenti.problema(t, commento: com.testo, gia: Gestione.shared.mandate) else { return t }
            log("Commenti", "bozza scartata: \(x)")
        }
        return nil
    }
    /// Un accesso in piu' con il permesso dei commenti, per lo stesso canale.
    func daiPermessoCommenti(_ id: UUID) async -> String? {
        guard let c = channel(id) else { return nil }
        do {
            let t = try await GoogleAuth.shared.signIn(inPiu: [YouTubeGestione.permessoCommenti] + GoogleAuth.facoltativi([c]))
            guard try await YouTubeAPI.myChannel(token: t.accessToken).id == c.youtubeChannelId else { return "Hai scelto un altro canale: riprova scegliendo \(c.title)." }
            guard Keychain.save(t, for: id) else { return "Non riesco a salvare l'accesso sul telefono." }
            return GoogleAuth.puoCommenti(c) ? nil : "Il permesso per i commenti non e' stato dato: nella pagina di Google lascia la spunta."
        } catch { return error.localizedDescription }
    }

    /// Altri titoli per un video, controllati sul copione. [] = niente di buono.
    func altriTitoli(_ p: VideoProject) async -> [String] {
        guard let engine, let c = channel(p.channelId) else { return [] }
        let copione = p.shots.map(\.narration).joined(separator: " ")
        let r = (try? await engine.complete(system: "Scrivi titoli per video YouTube: chiari, curiosi e veri. Niente promesse, niente maiuscole urlate. Rispondi solo con righe numerate.",
                                            prompt: "Tono del canale: \(c.tone)\nLingua: \(c.language)\nCopione: \(copione.prefix(1500))\nTitolo di adesso: \(p.youtubeTitle)\n\nScrivi 4 titoli diversi, massimo 70 caratteri l'uno, usando solo cose dette nel copione.\(tendenzeLette(c.id)?.studio?.perTitolo ?? "")")) ?? ""
        await MLXEngine.shared.unload()
        return Array(ScriptParser.topics(r).map { ScriptParser.capitalized($0) }.filter { t in
            t.count <= 80 && !ScriptParser.similar(t, p.youtubeTitle) && !ScriptParser.wrongScript(t) && TestiYouTube.problemi(titolo: t, descrizione: "", tag: [], copione: p.topic + " " + copione).isEmpty
                && !(tendenzeLette(c.id)?.videos ?? []).contains { AntiCopia.titoloCopiato(t, $0.title) }
                && Grounding.numbers(t).allSatisfy { n in Grounding.numbers(copione + " " + p.topic).contains { $0.what == n.what } }
        }.prefix(3))
    }

    // MARK: oggi

    struct VoceOggi: Identifiable {
        enum Cosa: Hashable { case scelta(UUID), proposte(UUID), video(UUID), riprova(UUID), rifai(UUID), ferma(UUID), modifica(UUID) }
        var id: String; var cosa: Cosa; var titolo: String; var dice: String
    }
    /// Cosa aspetta una tua risposta, su tutti i canali.
    func aspettaTe() -> [VoceOggi] {
        var v: [VoceOggi] = []
        for c in channels {
            if c.decide == nil { v.append(.init(id: "s\(c.id)", cosa: .scelta(c.id), titolo: "Chi decide su \(c.title)?", dice: "Finche' non scegli resta come prima.")) }
            let p = Piano.proposte(c)
            if !p.isEmpty { v.append(.init(id: "p\(c.id)", cosa: .proposte(c.id), titolo: p.count == 1 ? "1 idea da approvare" : "\(p.count) idee da approvare", dice: "\(c.title): \(p[0].testo)")) }
            for i in c.piano ?? [] where i.stato == .ferma && i.video == nil { v.append(.init(id: "f\(i.id)", cosa: .ferma(c.id), titolo: "Idea ferma: \(i.testo)", dice: i.nota ?? c.title)) }
        }
        for p in projects {
            let chi = channel(p.channelId), idea = chi?.piano?.first { $0.video == p.id }
            if p.status == .rendered && p.youtubeVideoId == nil {
                if daRiprovare(p) { v.append(.init(id: "a\(p.id)", cosa: .riprova(p.id), titolo: "Approvato, da caricare: \(p.youtubeTitle)", dice: quotaBlockedUntil.map { $0 > Date() } == true ? "La quota di oggi e' finita: riparte da sola." : p.lastError ?? "Tocca per riprovare.")); continue }
                if daRiprendere(p) { v.append(.init(id: "a\(p.id)", cosa: .riprova(p.id), titolo: "Non ancora caricato: \(p.youtubeTitle)", dice: quotaBlockedUntil.map { $0 > Date() } == true ? "La quota di oggi e' finita: riprova quando si azzera." : p.lastError ?? "Tocca per riprovare.")); continue }
                // dove decidi tu ogni video pronto aspetta te, anche con "carica da solo" spento
                let d = decisione(p, .autopilota)
                let aspetta: String? = if case .chiedi(let s) = d { s } else if chi?.guidato == true, !ScriptParser.isTemplateScript(p.shots.map(\.narration)) { chi?.isConnected == true ? "Guarda titolo, copertina e testo." : "Prima collega il canale a YouTube." } else { nil }
                if let aspetta { v.append(.init(id: "v\(p.id)", cosa: .video(p.id), titolo: "Da pubblicare: \(p.youtubeTitle)", dice: aspetta)) }
            } else if idea?.stato == .ferma || (idea == nil && p.lastError != nil && (p.status == .failed || p.status == .draft) && p.createdAt > Date().addingTimeInterval(-7 * 86400)) {
                v.append(.init(id: "r\(p.id)", cosa: .rifai(p.id), titolo: "Video da rifare: \(p.youtubeTitle.isEmpty ? p.topic : p.youtubeTitle)", dice: p.lastError ?? idea?.nota ?? "Il copione c'e'."))
            }
        }
        for m in Gestione.shared.modifiche { v.append(.init(id: "m\(m.id)", cosa: .modifica(m.id), titolo: m.titolo, dice: "Pronta: guarda prima e dopo.")) }
        return v
    }
    struct Uscita: Identifiable { var id: String; var quando: Date; var titolo: String; var canale: String; var certa: Bool }
    /// Certe = gia' su YouTube con l'orario; le altre sono idee approvate, con la data prevista.
    func uscite(giorni: Int = 7) -> [Uscita] {
        let fine = Date().addingTimeInterval(Double(giorni) * 86400)
        var u = projects.filter { $0.youtubeVideoId != nil }.compactMap { p in p.publishAt.map { Uscita(id: "\(p.id)", quando: $0, titolo: p.youtubeTitle, canale: channel(p.channelId)?.title ?? "", certa: true) } }
        for c in channels { let d = Piano.date(c, tutti: projects); for i in c.piano ?? [] where i.stato == .approvata || i.stato == .inCorso { if let q = d[i.id] { u.append(Uscita(id: "\(i.id)", quando: q, titolo: i.testo, canale: c.title, certa: false)) } } }
        return u.filter { $0.quando > Date() && $0.quando < fine }.sorted { $0.quando < $1.quando }
    }
}

extension GoogleAuth {
    /// Lo stesso permesso dei sottotitoli: chi ha gia' dato quello non lo deve ridare.
    static func puoCommenti(_ c: Channel) -> Bool { Keychain.load(c.id)?.ha(YouTubeGestione.permessoCommenti) ?? false }
}
