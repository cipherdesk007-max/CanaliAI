import Combine
import Foundation

/// Quello che la tua AI ha imparato a fare, sul telefono: Documents/canaliai-abilita.json (resta con gli aggiornamenti, la pulizia non lo tocca).
/// Si impara dalla chat (ImparaChat.swift) e si usa da sola in ogni video nuovo (`applica`).
@MainActor
final class ImparaStore: ObservableObject {
    static let shared = ImparaStore()
    static let nomeFile = "canaliai-abilita.json"
    @Published private(set) var abilita: [Abilita] = []
    @Published private(set) var mancanze: [Mancanza] = []
    /// Le prove mettono qui i loro strumenti.
    static var finti: StrumentiImpara?
    /// Il laboratorio con questo motore; lo mette ImparaLaboratorio.swift.
    static var laboratorio: ((any LLMEngine) -> LaboratorioImpara)?

    private struct File: Codable {
        var abilita: [Abilita] = [], mancanze: [Mancanza] = []
        init(_ a: [Abilita], _ m: [Mancanza]) { abilita = a; mancanze = m }
        /// Una scheda rovinata si salta: le altre restano.
        private struct Forse<T: Decodable>: Decodable { var x: T?; init(from d: Decoder) throws { x = try? T(from: d) } }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: CodingKeys.self)
            abilita = ((try? c.decode([Forse<Abilita>].self, forKey: .abilita)) ?? []).compactMap(\.x)
            mancanze = ((try? c.decode([Forse<Mancanza>].self, forKey: .mancanze)) ?? []).compactMap(\.x)
        }
    }
    static var file: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(nomeFile) }
    init() { carica() }
    func carica() {
        let f = (try? Data(contentsOf: Self.file)).flatMap { try? JSONDecoder().decode(File.self, from: $0) }
        abilita = f?.abilita ?? []; mancanze = f?.mancanze ?? []
    }
    private func salva() { if let d = try? JSONEncoder().encode(File(abilita, mancanze)) { try? d.write(to: Self.file, options: .atomic) } }

    // MARK: schede

    func metti(_ a: Abilita) {
        // imparata di nuovo: una scheda sola, con la storia di prima
        if let i = abilita.firstIndex(where: { $0.id == a.id || $0.campo == a.campo && ScriptParser.fold($0.nome) == ScriptParser.fold(a.nome) }) {
            var n = a; n.id = abilita[i].id
            // la storia resta: quante volte e' andata bene o male, e quando l'avevi imparata la prima volta
            n.riuscite += abilita[i].riuscite; n.fallite += abilita[i].fallite; n.nata = abilita[i].nata
            abilita[i] = n
        } else { abilita.insert(a, at: 0) }
        mancanze.removeAll { ScriptParser.fold($0.richiesta) == ScriptParser.fold(a.richiesta) }
        salva()
    }
    func cambia(_ id: UUID, _ f: (inout Abilita) -> Void) { if let i = abilita.firstIndex(where: { $0.id == id }) { f(&abilita[i]); salva() } }
    func cancella(_ id: UUID, engine: (any LLMEngine)? = nil) {
        if let p = abilita.first(where: { $0.id == id })?.programma { Self.strumenti(engine).laboratorio?.cancella(p) }
        abilita.removeAll { $0.id == id }; salva()
    }
    func manca(_ m: Mancanza) {
        mancanze.removeAll { ScriptParser.fold($0.richiesta) == ScriptParser.fold(m.richiesta) }
        mancanze.insert(m, at: 0); mancanze = Array(mancanze.prefix(40)); salva()
    }
    func togliMancanza(_ id: UUID) { mancanze.removeAll { $0.id == id }; salva() }
    func accendi(_ id: UUID, _ si: Bool) { cambia(id) { $0.stato = si ? ($0.campo == .sito && $0.riuscite == 0 ? .daProvare : .attiva) : .spenta; if si { $0.spentaDaSola = nil; $0.fallitaDiFila = 0 } } }

    /// Quella che somiglia di piu' a queste parole.
    func cerca(_ parole: String) -> Abilita? {
        let w = ScriptParser.content(parole)
        func punti(_ a: Abilita) -> Int { let n = ScriptParser.words(a.nome + " " + a.richiesta); return w.filter { x in n.contains { ScriptParser.sameWord(x, $0) } }.count }
        guard let m = abilita.max(by: { punti($0) < punti($1) }), punti(m) > 0, punti(m) * 2 >= w.count else { return nil }
        return m
    }
    /// Gia' imparata: stesso strumento, stesso argomento e quasi le stesse parole.
    func gia(_ r: RichiestaImpara) -> Abilita? {
        let w = Set(ScriptParser.content(r.cosa).map(ScriptParser.fold))
        guard !w.isEmpty else { return nil }
        return abilita.first { a in
            let v = Set(ScriptParser.content(RichiestaImpara.leggi(a.richiesta)?.cosa ?? a.nome).map(ScriptParser.fold))
            return a.stato == .attiva && (r.campo == nil || a.campo == r.campo) && a.quando == (a.campo == .sito || a.campo == .strumento ? [] : r.tema) && w.intersection(v).count * 4 >= max(w.count, v.count) * 3
        }
    }

    // MARK: strumenti veri

    static func strumenti(_ engine: (any LLMEngine)?) -> StrumentiImpara {
        if let f = finti { return f }
        return StrumentiImpara(
            cerca: { await WebFinder.search($0) },
            // solo siti pubblici, come per i link mandati in chat
            leggi: { u in guard let u = ReteFonti.pubblico(u) else { return nil }; return await LinkReader.read(u) },
            chiedi: { s, p, n in
                guard let engine else { throw LLMError.unavailable("Serve il modello AI: scaricalo in Impostazioni.") }
                return try await PassoAI.$tetto.withValue(n) { try await PassoAI.$lungo.withValue(true) { try await engine.complete(system: s, prompt: p) } }
            },
            troppoCaldo: { caldo },
            idea: { cosa in
                guard let g = SapereStore.github, Permessi.ora.internet, let engine else { return nil }
                let chi = Risolutore<String>(chiedi: strumenti(engine).chiedi, prova: { _ in nil })
                for q in await chi.altreParole(.init(tipo: .programmino, cosa: cosa, perche: ""), .github) { if let i = await GitHub.idea(q, prendi: g) { return i.testo } }
                return nil
            },
            laboratorio: engine.flatMap { m in laboratorio?(m) })
    }
    private static var caldo: Bool {
        #if canImport(Darwin)
        ProcessInfo.processInfo.thermalState == .critical
        #else
        false
        #endif
    }

    // MARK: in ogni video nuovo

    func perVideo(_ argomento: String) -> [Abilita] { AbilitaAlLavoro.scegli(abilita, argomento: argomento) }

    /// A copione finito: titolo, copertina, descrizione, musica e aspetto come imparato. `vero`: il controllo dei fatti sul titolo nuovo.
    /// Quello che non passa il controllo non entra: resta com'era, e la scheda se lo segna.
    func applica(_ usate: [Abilita], a p: inout VideoProject, engine: (any LLMEngine)?, vero: (String) -> Bool) async {
        let s = Self.strumenti(engine)
        for a in usate {
            if Task.isCancelled { return }
            var problema: String?
            switch a.campo {
            case .musica, .aspetto: AbilitaAlLavoro.scelte(&p, [a])
            case .descrizione:
                // i capitoli hanno bisogno dei tempi della voce: li mette `conVoce`
                var b = a; b.leve.removeAll { $0.tipo == .capitoli }
                guard !b.leve.isEmpty else { continue }
                AbilitaAlLavoro.descrizione(&p, b)
                problema = ControlloAbilita.descrizione(p, b.leve).first
            case .spiegazione: problema = ControlloAbilita.spiegazione(p.shots.map(\.narration), a.leve).first
            case .titoli:
                guard !ControlloAbilita.titolo(p.youtubeTitle, a.leve, argomento: p.topic, righe: p.shots.map(\.narration)).isEmpty else { break }
                let (buone, no) = await chiedi(a, p, s)
                if let t = buone.first(where: vero) { p.youtubeTitle = t } else { problema = no ?? "i titoli dicevano cose non confermate dalle fonti" }
            case .copertine:
                guard var c = p.copertina else { continue }
                let righe = p.shots.map(\.narration)
                var testi = c.testi.filter { $0.aMano == true || ControlloAbilita.copertina($0.parole, a.leve).isEmpty }
                if testi.count < 2 {
                    let (buone, no) = await chiedi(a, p, s)
                    for t in buone { if testi.count < 3, let x = TestoCopertina.pronto(t, righe: righe, titolo: p.youtubeTitle), !testi.contains(where: { ScriptParser.similar($0.parole, x.parole) }) { testi.append(x) } }
                    if testi.isEmpty { problema = no ?? "nessun testo adatto" }
                }
                if a.leve.contains(where: { $0.tipo == .copertinaNumero }) { testi = testi.filter { $0.parole.contains(where: \.isNumber) } + testi.filter { !$0.parole.contains(where: \.isNumber) } }
                if !testi.isEmpty { c.testi = testi; p.copertina = c }
            case .sito, .strumento: continue
            }
            if Task.isCancelled { return }
            cambia(a.id) { $0.esito(problema == nil, problema) }
            ChatStore.shared.passo(agente: "Agenti", problema.map { "\(a.nome): non riuscito (\($0))" } ?? "Uso \"\(a.nome)\"")
        }
    }
    /// Due tentativi, il secondo dicendo cosa non andava.
    private func chiedi(_ a: Abilita, _ p: VideoProject, _ s: StrumentiImpara) async -> ([String], String?) {
        var difetti: [String] = []
        for _ in 0..<2 {
            let d = AbilitaAlLavoro.domanda(a, p, difetti: difetti)
            guard let r = try? await s.chiedi(d.system, d.prompt, d.tetto) else { return ([], "il modello non ha risposto") }
            let (b, no) = AbilitaAlLavoro.leggi(ScriptParser.stripNoise(r), a, p)
            if !b.isEmpty { return (b, nil) }
            difetti = Array(no.prefix(3))
        }
        return ([], difetti.first)
    }
    /// Quando la voce c'e' e i tempi sono veri. Nei video lunghi i capitoli li mette gia' l'app: qui si controlla e si completa.
    func conVoce(_ p: inout VideoProject) {
        guard let a = abilita.first(where: { a in a.vale(per: p.topic) && a.leve.contains { $0.tipo == .capitoli } }) else { return }
        guard p.isLong || p.format == .horizontal else { return }
        if Capitoli.problema(p.description, durata: p.totalDuration) != nil, case .no(let perche) = Capitoli.metti(&p) { cambia(a.id) { $0.problema = perche }; return }
        let g = Capitoli.problema(p.description, durata: p.totalDuration)
        cambia(a.id) { $0.esito(g == nil, g) }
    }
}
