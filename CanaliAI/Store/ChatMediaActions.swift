import Foundation

/// Foto e video in chat: l'AI li guarda, dice cosa vede e salva lo stile nella memoria del canale scelto.
extension ChatStore {
    static let istruzioniStile = "Guarda con attenzione. Descrivi in italiano, in 4-6 frasi semplici, solo quello che si vede davvero: soggetto, colori, luce, inquadratura, movimento, scritte. Se una cosa non si vede bene, dillo invece di inventarla. Poi vai a capo e scrivi un'ultima riga che inizia con STILE: e in meno di 30 parole dice come rifare quello stile in un video (colori, luce, ritmo, atmosfera)."

    func sendMedia(_ raw: String, media: [ChatMedia], channelId: UUID?, store: AppStore) async {
        let testo = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !media.isEmpty, !thinking else { return }
        var mio = ChatMessage(fromUser: true, text: testo)
        mio.media = media
        messages.append(mio)
        save()
        if store.working {
            post("Sto lavorando (\(store.busy ?? "autopilota")) e non posso guardare le immagini nello stesso momento. Rimandamele appena finisco.")
            return
        }
        if MediaScena.vuole(testo) { MediaScena.shared.chiedi(media); post(MediaScena.domanda); return }
        thinking = true
        store.busy = "Guardo \(media.count == 1 ? media[0].descrizione : "\(media.count) allegati")"
        defer { thinking = false; store.busy = nil }

        let scelte = MediaFiles.scelte(media)
        let elenco = scelte.map { s in
            s.media.video ? "\(s.file.count) fotogrammi in ordine dallo stesso video" : "una foto"
        }.joined(separator: ", poi ")
        var domanda = "Ecco \(elenco). " + Self.istruzioniStile
        if !testo.isEmpty { domanda += "\nL'utente ha scritto: \"\(testo.prefix(500))\". Se e' una domanda sulle immagini, rispondi prima a quella." }

        let visto: String
        do {
            visto = try await MLXEngine.shared.look(images: scelte.flatMap(\.file).map { MediaFiles.url($0) }, prompt: domanda)
        } catch is CancellationError { return } catch {
            post("Non sono riuscita a guardare: \(error.localizedDescription)")
            return
        }
        let (descrizione, stile) = Self.separa(visto)
        guard !descrizione.isEmpty || !stile.isEmpty else {
            post("Ho guardato ma non sono riuscita a descriverlo. Prova con un'immagine piu' chiara o piu' vicina.")
            return
        }
        guard var c = channelId.flatMap({ store.channel($0) }) ?? store.channels.first, !stile.isEmpty else {
            post(descrizione + (store.channels.isEmpty ? "\n\nQuando avrai un canale potro' salvare questo stile nella sua memoria." : ""))
            return
        }
        c.learn("Stile da imitare (\(media.contains { $0.video } ? "da un tuo video" : "da una tua foto")): \(stile)", da: .stile)
        store.update(c)
        let salvato = Self.scriviStile(stile, descrizione, media, canale: c, docs: store.docs)
        store.writeChannelFolder(c)
        post((descrizione.isEmpty ? "" : descrizione + "\n\n")
             + "**Stile salvato per \(c.title)**: \(stile)\nLo seguono i prossimi video. Se non ti convince, toglilo in Canali > \(c.title) > Memoria."
             + (salvato ? "" : "\n(Non sono riuscita a scrivere il file stile.md, ma nella memoria c'e'.)"))
        // "fammi uno short cosi'": dopo aver imparato lo stile si fa anche il video
        if let q = ChatBrain.quickIntent(testo), q.name.hasPrefix("crea") {
            store.busy = nil
            await perform(q, store: store, said: testo)
        }
    }

    /// Divide la risposta in descrizione e riga "STILE:". Se il modello non l'ha scritta si usa l'inizio della descrizione.
    nonisolated static func separa(_ risposta: String) -> (descrizione: String, stile: String) {
        func pulisci(_ s: String) -> String { s.trimmingCharacters(in: CharacterSet(charactersIn: "*#\"“” ").union(.whitespacesAndNewlines)) }
        var t = risposta
        if let r = t.range(of: "</think>") { t = String(t[r.upperBound...]) }
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let r = t.range(of: "STILE:", options: [.caseInsensitive, .backwards]) else {
            return (t, t.count > 20 ? corto(pulisci(t)) : "")
        }
        let prima = pulisci(String(t[..<r.lowerBound]))
        let dopo = pulisci(String(t[r.upperBound...]).components(separatedBy: "\n").map(pulisci).filter { !$0.isEmpty }.joined(separator: " "))
        return (prima, dopo.count > 8 ? corto(dopo) : (prima.count > 20 ? corto(prima) : ""))
    }

    /// Al massimo 220 caratteri, tagliati a fine parola: la memoria del canale entra tutta nel contesto del modello.
    nonisolated private static func corto(_ s: String) -> String {
        let una = s.components(separatedBy: .newlines).joined(separator: " ")
        guard una.count > 220 else { return una }
        let t = una.prefix(220)
        return (t.lastIndex(of: " ").map { String(t[..<$0]) } ?? String(t)) + "…"
    }

    /// Diario degli stili in File > CanaliAI > Canali > <canale> > stile.md
    private static func scriviStile(_ stile: String, _ descrizione: String, _ media: [ChatMedia], canale: Channel, docs: URL) -> Bool {
        let cartella = ChannelFolder.folder(canale, docs: docs)
        let f = cartella.appendingPathComponent("stile.md")
        do {
            try FileManager.default.createDirectory(at: cartella, withIntermediateDirectories: true)
            let prima = (try? String(contentsOf: f, encoding: .utf8)) ?? "# \(canale.title) — stili da imitare\n"
            let nuovo = "\n## \(Date().formatted(date: .numeric, time: .shortened))\n\(stile)\n\n\(descrizione)\n\nImmagini: \(media.map(\.anteprima).joined(separator: ", "))\n"
            try Curatore.sfoltisci(diario: prima + nuovo).write(to: f, atomically: true, encoding: .utf8)
            return true
        } catch { return false }
    }
}
