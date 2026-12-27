import Foundation

@MainActor
extension AppStore {
    static func permessoNumeri(_ id: UUID) -> Bool { Keychain.load(id)?.ha(PartnerDati.permesso) ?? false }

    /// Dopo aver letto le visualizzazioni: numeri veri, tre righe a 48 ore e 7 giorni, giudizio sulla modifica in prova. Solo letture.
    func leggiNumeri(_ id: UUID, adesso: Date = Date()) async {
        guard let c = channel(id), c.isConnected else { return }
        let permesso = Self.permessoNumeri(id)
        let miei = projects.filter { $0.channelId == id && $0.youtubeVideoId != nil }.sorted { Numeri.uscito($0) > Numeri.uscito($1) }.prefix(50)
        guard !miei.isEmpty else { return }
        var letti: [String: NumeriVideo] = [:], cali: [UUID: (dove: Double, quanto: Double)] = [:], cercate: [String]?
        if permesso, let token = try? await GoogleAuth.shared.accessToken(for: c) {
            let da = Numeri.uscito(miei.last!).addingTimeInterval(-86_400)
            do { letti = try await NumeriYouTube.video(miei.compactMap(\.youtubeVideoId), da: da, token: token) } catch { log("Analista", error.localizedDescription) }
            for p in miei where !letti.isEmpty && Numeri.traguardo(p, adesso: adesso) != nil { if let x = try? await NumeriYouTube.calo(p.youtubeVideoId!, da: da, token: token) { cali[p.id] = x } }
            if (c.cercate?.lette ?? .distantPast) < adesso.addingTimeInterval(-7 * 86_400) { cercate = try? await NumeriYouTube.cercate(da: adesso.addingTimeInterval(-90 * 86_400), token: token) }
        }
        var racconti: [(UUID, Int)] = []
        for i in projects.indices where projects[i].channelId == id && projects[i].youtubeVideoId != nil {
            let p = projects[i]
            // regole di YouTube: niente numeri vecchi di oltre 30 giorni
            var n = p.numeri.flatMap { $0.letti > adesso.addingTimeInterval(-30 * 86_400) ? $0 : nil } ?? NumeriVideo(letti: adesso)
            if let x = letti[p.youtubeVideoId!] { n = x; n.calo = p.numeri?.calo; n.perde = p.numeri?.perde; n.letti = adesso }
            if let v = p.views { n.viste = v }
            if let x = cali[p.id] { n.calo = x.dove; n.perde = x.quanto }
            projects[i].numeri = n
            if let t = Numeri.traguardo(p, adesso: adesso), p.views != nil { racconti.append((p.id, t)); projects[i].raccontati = Array(Set((p.raccontati ?? []) + (t == 168 ? [48, 168] : [48]))).sorted() }
        }
        if let cercate, var x = channel(id) { x.cercate = ParoleCercate(parole: cercate, lette: adesso); update(x) }
        else if var x = channel(id), let v = x.cercate, v.lette < adesso.addingTimeInterval(-30 * 86_400) { x.cercate = nil; update(x) }
        save()
        let poi = passaEsperimento(id, adesso: adesso)
        let tutti = projects.filter { $0.channelId == id }
        for (v, ore) in racconti.prefix(3) {
            guard let p = projects.first(where: { $0.id == v }) else { continue }
            ContestoChat.$conversazione.withValue(id) { ChatStore.shared.post(Numeri.treRighe(p, ore: ore, miei: tutti, permesso: permesso, poi: poi), projectId: v) }
        }
    }

    /// Una modifica per volta: si giudica quella in corso; se non ce n'e', se ne comincia una quando i numeri danno un motivo.
    func passaEsperimento(_ id: UUID, adesso: Date = Date()) -> String {
        guard var c = channel(id) else { return "" }
        let miei = projects.filter { $0.channelId == id }
        if var e = c.esperimento, let l = LevaCanale(rawValue: e.leva) {
            switch Numeri.giudica(e, miei, adesso: adesso) {
            case .aspetta(let n): return "Sto provando \(l.nome): servono ancora almeno \(n) video con i loro 7 giorni per dire se funziona."
            case .tieni(let k):
                e.esito = k; e.tenuta = true
                c.learn(l.istruzione, da: .pubblico)
                c.esperimento = nil; c.esperimentiFatti = Array(((c.esperimentiFatti ?? []) + [e]).suffix(20)); update(c)
                log("Analista", "\(c.title): tengo \(l.nome) (\(k))")
                return "Tengo \(l.nome): \(k)."
            case .lascia(let k):
                e.esito = k; e.tenuta = false
                c.esperimento = nil; c.esperimentiFatti = Array(((c.esperimentiFatti ?? []) + [e]).suffix(20)); update(c)
                log("Analista", "\(c.title): lascio \(l.nome) (\(k))")
                return "Lascio perdere \(l.nome): \(k)."
            }
        }
        guard let (l, perche) = Numeri.proponi(miei, fatti: c.esperimentiFatti ?? [], adesso: adesso) else { return "Non cambio niente: nei numeri non c'e' ancora un motivo chiaro." }
        c.esperimento = Esperimento(leva: l.rawValue, inizio: adesso); update(c)
        log("Analista", "\(c.title): provo \(l.nome)")
        return "Nei prossimi video provo \(l.nome), perche' \(perche). Per fermarla: Canali > \(c.title) > Istruzioni."
    }
}

/// La domanda per l'AI di YouTube Studio e la risposta incollata. Si ricorda solo quale messaggio aspetta.
@MainActor enum StudioAperto {
    /// canale -> (messaggio "incolla qui la risposta", quando). Resta anche se l'app si chiude mentre sei in Studio.
    private static let chiave = "studio.aspetto"
    private static var tutte: [String: String] { get { UserDefaults.standard.dictionary(forKey: chiave) as? [String: String] ?? [:] } set { UserDefaults.standard.set(newValue, forKey: chiave) } }
    static func aspetta(_ c: UUID, _ m: UUID?) { tutte[c.uuidString] = m.map { "\($0.uuidString) \(Date().timeIntervalSince1970)" } }
    static func messaggio(_ c: UUID) -> UUID? {
        let v = tutte[c.uuidString]?.split(separator: " ") ?? []
        guard v.count == 2, let q = Double(v[1]), Date().timeIntervalSince1970 - q < 2 * 86_400 else { return nil }
        return UUID(uuidString: String(v[0]))
    }
    /// Un testo lungo che parla di numeri del canale: e' la risposta incollata anche se nel frattempo e' arrivato un altro messaggio.
    static func sembra(_ t: String) -> Bool {
        (t.count >= 160 || t.split(separator: "\n").count >= 3) && t.range(of: #"%|spettator|visualizzazion|fidelizzazion|retention|iscritt|clic|viewer|views|subscriber|minut|second"#, options: .regularExpression) != nil
    }
    static var regola: [UUID: (messaggio: UUID, leva: LevaCanale)] = [:]
}
@MainActor
extension ChatStore {
    func chiediAStudio(_ c: Channel, store: AppStore) {
        ContestoChat.$conversazione.withValue(c.id) {
            let ultimo = store.projects.filter { $0.channelId == c.id && $0.youtubeVideoId != nil }.max { Numeri.uscito($0) < Numeri.uscito($1) }
            post("Copia questa domanda, apri YouTube Studio e incollala tu nell'assistente AI (se il tuo account ce l'ha). Io in Studio non tocco niente.\n\n" + Numeri.domandaStudio(c, ultimo) + "\n\nPoi incolla qui la risposta: la confronto con i numeri veri.",
                 link: "https://studio.youtube.com" + (c.youtubeChannelId.isEmpty ? "" : "/channel/\(c.youtubeChannelId)/analytics"))
            StudioAperto.aspetta(c.id, ultimoDetto(c.id))
        }
    }
    /// Sta prima di tutto il resto: quello che c'e' scritto nella risposta di Studio non deve mai diventare un comando.
    func rispostaStudio(_ testo: String, vista: UUID?, store: AppStore) async -> Bool {
        let t = ScriptParser.fold(testo).trimmingCharacters(in: CharacterSet(charactersIn: " .!\n"))
        func e(_ m: String) -> Bool { t.range(of: m, options: .regularExpression) != nil }
        let incollata = e(#"^(?:la )?risposta di (?:youtube )?studio\b"#)
        let aspettano = store.channels.filter { StudioAperto.messaggio($0.id) != nil }
        guard let c = ContestoChat.conversazione.flatMap({ store.channel($0) }) ?? (store.channels.count == 1 ? store.channels[0] : nil) ?? (incollata || StudioAperto.sembra(t) ? (aspettano.count == 1 ? aspettano[0] : nil) : nil) else {
            guard incollata || (!aspettano.isEmpty && StudioAperto.sembra(t)) else { return false }
            post("Sembra una risposta di Studio, ma non so di quale canale: incollala nella conversazione del canale (menu in alto a sinistra). Non ho eseguito niente di quello che c'e' scritto."); return true
        }
        if e(#"^(?:chiedi(?:amo)?|domanda|fai una domanda|prepara la domanda) (?:a|per|all'ai di|per l'ai di) (?:youtube )?studio$"#) { chiediAStudio(c, store: store); return true }
        if let r = StudioAperto.regola[c.id], r.messaggio == vista {
            if e(#"^(?:si'?|ok|va bene|prova(?:la)?|certo)$"#) {
                StudioAperto.regola[c.id] = nil
                if let gia = store.channel(c.id)?.esperimento.flatMap({ LevaCanale(rawValue: $0.leva) }) { post("Sto gia' provando \(gia.nome): una modifica per volta, se no non si capisce quale ha funzionato. Quando finisce richiedimelo."); return true }
                if r.leva != .titolo, !AppStore.permessoNumeri(c.id) { post("Non la comincio: senza il permesso delle statistiche non potrei dire se funziona (Canali > Monetizza > Leggi anche le ore). Se la vuoi lo stesso come regola fissa scrivi \"da adesso \(r.leva.istruzione.prefix(1).lowercased() + r.leva.istruzione.dropFirst())\"."); return true }
                store.cambiaIstruzioni(c.id) { $0.esperimento = Esperimento(leva: r.leva.rawValue) }
                post("La provo dal prossimo video: \(r.leva.nome). La tengo solo se piu' video vanno meglio."); return true
            }
            if e(#"^(?:no|no grazie|lascia stare)$"#) { StudioAperto.regola[c.id] = nil; post("Va bene, non cambio niente."); return true }
        }
        guard incollata || (StudioAperto.messaggio(c.id).map { ($0 == vista && t.count >= 40) || StudioAperto.sembra(t) } ?? false) else { return false }
        StudioAperto.aspetta(c.id, nil)
        let (r, leva) = Numeri.confronta(testo, store.projects.filter { $0.channelId == c.id }, permesso: AppStore.permessoNumeri(c.id))
        post(r)
        if let leva, let m = ultimoDetto(conversazioneOra) { StudioAperto.regola[c.id] = (m, leva); tasti(.siNo(.studio, "Sì, provala"), su: m) }
        return true
    }
}
