import Foundation

extension VideoProject {
    /// Si impara solo da testi controllati sulle fonti e mai bocciati.
    var insegna: Bool { factsChecked == true && voto != -1 }
    /// Diventa un esempio di addestramento solo con il tuo pollice in su: le visualizzazioni e il silenzio non sono un si'.
    /// Vale per il testo che avevi davanti: rifatto dopo, serve un altro pollice.
    var testoApprovato: Bool { insegna && voto == 1 && MemoriaEsempi.approvati[id.uuidString] == MemoriaEsempi.impronta(self) && !shots.isEmpty && !ScriptParser.isTemplateScript(shots.map(\.narration)) }
}

/// Le parole che spiegano una lezione all'utente (schermata e memoria.md).
enum MemoriaTesti {
    static func origine(_ s: SchedaLezione?) -> String {
        switch s?.origine {
        case .utente: "detta da te"
        case .stile: "da una tua foto o video"
        case .critico: "consiglio del Critico"
        case .regole: "dal controllo delle regole"
        case .pubblico: "dalle visualizzazioni"
        case .vecchia, nil: "imparata in passato"
        }
    }
    static func nota(_ testo: String, _ c: Channel) -> String? {
        guard let s = c.quaderno?.schede[Curatore.chiave(testo)] else { return nil }
        var n = [origine(s)]
        if s.fissata == true, s.origine != .utente { n.append("fissata") }
        if let b = s.bene, b > 0 { n.append(b == 1 ? "1 video andato bene" : "\(b) video andati bene") }
        if let m = s.male, m > 0 { n.append(m == 1 ? "1 andato male" : "\(m) andati male") }
        return n.joined(separator: " · ")
    }
    static func ruoli(_ testo: String) -> String {
        let r = Curatore.ruoli(testo)
        if r.isEmpty { return "non entra nei testi: voce e musica si regolano nelle impostazioni del canale" }
        return "la usa " + RuoloLezione.allCases.filter(r.contains).map { ["copione": "chi scrive", "regia": "il Regista", "strategia": "lo Stratega"][$0.rawValue]! }.joined(separator: ", ")
    }
}

/// Esempi con 👍 dalla chat che diventano addestramento.
enum MemoriaEsempi {
    /// Video -> impronta del testo a cui hai messo il pollice in su.
    static var approvati: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "testiApprovati") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "testiApprovati") }
    }
    static func impronta(_ p: VideoProject) -> String { LibroRegole.idDalTesto(([p.youtubeTitle] + p.shots.map(\.narration)).joined(separator: "\n")) }
    /// La domanda conteneva una pagina web: il testo non e' controllato, non diventa un esempio.
    static func daPagina(_ r: PromptRecord) -> Bool { r.prompt.contains(LinkReader.segno) }
    /// Dentro c'e' una regola del programmatore, o la sua risposta incollata: non e' roba tua ne' di un modello aperto.
    static func delProgrammatore(_ testi: [String], _ regole: [String]) -> Bool {
        let k = regole.map(LibroRegole.chiave).filter { !$0.isEmpty }
        return testi.contains { t in RispostaAiuto.sembra(t) || !k.isEmpty && { let x = LibroRegole.chiave(t); return k.contains { x.contains($0) } }() }
    }

    /// Stessa frase e stessa risposta = un esempio solo, il piu' recente.
    static func unici(_ e: [(PromptRecord, String)]) -> [(PromptRecord, String)] {
        var visti: Set<String> = [], out: [(PromptRecord, String)] = []
        for x in e.reversed() {
            let domanda = x.0.prompt.components(separatedBy: "Utente: ").last ?? x.0.prompt
            if visti.insert(Curatore.chiave(domanda) + "|" + x.1).inserted { out.append(x) }
        }
        return out.reversed()
    }
}

/// Com'e' andato ogni video di un canale: il tuo voto prima di tutto, poi le visualizzazioni rispetto agli altri dello stesso tipo.
enum EsitiCanale {
    static func calcola(_ mine: [VideoProject], adesso: Date = Date()) -> [EsitoVideo] {
        func giudicabile(_ p: VideoProject) -> Bool { p.views != nil && (p.publishAt ?? p.createdAt) < adesso.addingTimeInterval(-3 * 86_400) }
        var mediane: [Bool: Double] = [:]
        for lungo in [false, true] {
            let v = mine.filter { $0.isLong == lungo && giudicabile($0) }.compactMap(\.views).sorted()
            if v.count >= 4 { mediane[lungo] = Double(v[(v.count - 1) / 2] + v[v.count / 2]) / 2 }   // con meno video il confronto non dice niente
        }
        return mine.map { p in
            var e = EsitoVideo(id: p.id, lezioni: p.lezioni ?? [])
            if let voto = p.voto { e.bene = voto > 0; e.bocciato = voto < 0 }
            else if giudicabile(p), let m = mediane[p.isLong], m > 0 {
                let v = Double(p.views ?? 0)
                e.bene = v >= m * 1.2 ? true : v <= m * 0.5 ? false : nil   // in mezzo: non si sa
            }
            return e
        }
    }
}

#if canImport(SwiftUI)
@MainActor
extension AppStore {
    /// Le lezioni che servono a ogni ruolo per questo argomento.
    func lezioni(per c: Channel, argomento: String = "", lungo: Bool = false) -> [RuoloLezione: [String]] {
        Dictionary(uniqueKeysWithValues: RuoloLezione.allCases.map { ($0, Curatore.scegli(c.lessons, c.quaderno, ruolo: $0, argomento: argomento, lungo: lungo)) })
    }

    /// Dopo un video scritto: il consiglio del Critico resta solo se il testo e' stato controllato e vale anche per altri argomenti.
    /// Si parte dal canale salvato: le modifiche fatte nel frattempo non si perdono.
    func imparaDa(_ p: VideoProject, consiglio: String?, qa: [String]) {
        guard var c = channel(p.channelId) else { return }
        if let consiglio, p.insegna, Curatore.generale(consiglio, argomento: p.topic) { c.learn(consiglio, da: .critico, video: p.id) }
        for l in qa { c.learn(l, da: .regole, video: p.id) }
        if c.lessons != channel(p.channelId)?.lessons || c.quaderno != channel(p.channelId)?.quaderno { update(c) }
    }

    /// Rimette in ordine la memoria del canale con i risultati veri dei video.
    func curaMemoria(_ id: UUID) {
        guard var c = channel(id) else { return }
        let prima = c, esiti = EsitiCanale.calcola(projects.filter { $0.channelId == id })
        (c.lessons, c.quaderno) = Curatore.cura(c.lessons, c.quaderno, esiti: esiti)
        guard c.lessons != prima.lessons || c.quaderno != prima.quaderno else { return }
        update(c)
        writeChannelFolder(c)
        if c.lessons.count < prima.lessons.count { log("Memoria", "\(c.title): messe da parte \(prima.lessons.count - c.lessons.count) lezioni (Canali > \(c.title) > Memoria)") }
    }

    /// 👍 e 👎 sotto un video; nil = voto tolto.
    func vota(_ id: UUID, _ v: Int?) {
        guard let i = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[i].voto = v
        MemoriaEsempi.approvati[id.uuidString] = v == 1 ? MemoriaEsempi.impronta(projects[i]) : nil
        save()
        curaMemoria(projects[i].channelId)
    }

    func modificaMemoria(_ id: UUID, _ cambia: (inout Channel) -> Void) {
        guard var c = channel(id) else { return }
        cambia(&c)
        update(c)
        writeChannelFolder(c)
    }
}
#endif
