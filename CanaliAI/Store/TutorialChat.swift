import Foundation

// "Impara da questo video": i fotogrammi dove cambia, uno alla volta, con le pause per il caldo. Le regole: Agents/Tutorial.swift. I fotogrammi: FotogrammiTutorial.swift.
extension ChatStore {
    /// Un video tuo mandato in chat con "impara", "tutorial", "passaggi". true = servito.
    func tutorialMio(_ testo: String, media: [ChatMedia], store: AppStore) async -> Bool {
        guard let m = media.first(where: \.video), let cosa = Tutorial.leggi(testo) else { return false }
        await studia(m, cosa: cosa, detto: testo, fonte: nil, store: store)
        return true
    }
    /// Il link diretto di un video libero. Di YouTube e dei social non si prende niente qui: resta la strada della trascrizione.
    func tutorialDaLink(_ testo: String, urls: [URL], store: AppStore) async -> Bool {
        guard let u = urls.first(where: { VideoLibero.posto($0) != nil }), let cosa = Tutorial.leggi(testo) else { return false }
        guard Permessi.ora.internet else { post(Permessi.spento(.internet)); return true }
        store.busy = "Leggo la licenza del video"; defer { store.busy = nil }
        guard let e = await VideoLibero.cerca(u, prendi: { await FotogrammiTutorial.pagina($0) }) else { return false }
        switch e {
        case .no(let perche): post(perche)
        case .si(let v):
            store.busy = "Scarico il video"
            do {
                let m = try await FotogrammiTutorial.scarica(v.file)
                defer { MediaFiles.elimina(m); FotogrammiTutorial.togli(m.id) }
                await studia(m, cosa: cosa, detto: testo, fonte: FonteAbilita(titolo: "\(v.titolo), \(v.autore), \(v.licenza.nome)", url: v.pagina, sito: v.sito), store: store)
            } catch { if !Task.isCancelled { post("Non riesco a scaricare il video: \(error.localizedDescription)") } }
        }
        return true
    }

    private func studia(_ m: ChatMedia, cosa: String, detto: String, fonte: FonteAbilita?, store: AppStore) async {
        let f = Tutorial.tenuti(m.id, docs: MediaFiles.docs)
        guard !f.isEmpty else { post("Non riesco a prendere i fotogrammi di questo video. Prova a mandarmelo di nuovo."); return }
        store.busy = "Guardo il tutorial"; defer { store.busy = nil }
        let scheda = apri(.altro, "Imparo dal video")
        defer { chiudi(scheda, ok: false) }
        var visti: [Tutorial.Visto] = [], fermo: String?
        for (i, x) in f.enumerated() {
            do {
                // fra uno e l'altro il telefono si raffredda; se resta caldo ci si ferma con quello che c'e'
                try await FotogrammiTutorial.respira(i)
                passo(scheda, "guardo il fotogramma \(i + 1) di \(f.count), a \(Tutorial.minuto(x.t))")
                let r = try await MLXEngine.shared.look(images: [MediaFiles.url(x.file)], prompt: Tutorial.domanda(i, di: f.count, t: x.t, cosa: cosa, prima: visti.last?.vedo))
                visti.append(Tutorial.leggiRisposta(r, t: x.t))
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                fermo = error.localizedDescription; break
            }
        }
        guard !Task.isCancelled else { return }
        guard let a = Tutorial.abilita(visti, cosa: cosa, detto: detto, fonte: fonte) else {
            chiudi(scheda, ok: false, nota: fermo)
            post(fermo.map { "Non sono riuscita a guardare il video: \($0)" } ?? "Ho guardato \(visti.count) immagini ma non ho capito i passi, quindi non salvo niente. Funziona meglio una registrazione dello schermo, o un video dove si vedono bene i tasti."); return
        }
        ImparaStore.shared.metti(a)
        chiudi(scheda, ok: true)
        let titolo = a.nome.replacingOccurrences(of: "Tutorial: ", with: "")
        let elenco: String = a.consigli.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        var t = "Ho imparato: \(titolo).\n\(elenco)\n\nLi ho ricavati da \(visti.count) immagini, senza l'audio: controllali, qualcosa puo' mancare."
        if let fermo { t += " Mi sono fermata prima: \(fermo)" }
        if let fonte { t += "\nVideo: \(fonte.titolo), \(fonte.url)" }
        post(t + "\nLi trovi in Cosa ha imparato. Puoi cambiarli o cancellarli.")
    }
}
