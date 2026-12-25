import Foundation

/// Quanto costa davvero un video su questo telefono: tempi, parole, calore e batteria MISURATI. Niente titoli ne' argomenti.
/// Logica e file; chi misura e' RitmoVivo (prove in tools/prove/fresco).
struct MisuraVideo: Codable, Equatable, Sendable {
    var id: UUID
    var inizio: Date
    var fine: Date?
    var lungo = false
    /// modello -> token scritti
    var modelli: [String: Int] = [:]
    var chiamate = 0, caricamenti = 0
    var letti = 0, riusati = 0, scritti = 0
    /// secondi di lavoro vero dell'AI, di riposo e di rendering
    var secondiAI = 0.0, secondiScrittura = 0.0, secondiRiposo = 0.0, secondiRendering = 0.0
    var caloreInizio = Calore.normale, caloreFine = Calore.normale, caloreMassimo = Calore.normale
    /// secondi passati in ogni stato (rawValue di Calore)
    var stati = [0.0, 0, 0, 0]
    /// punti di batteria persi senza caricatore; nil = non si sa
    var batteria: Double?
    var inCarica = false
    var scritto = false, girato = false
    /// l'app si e' chiusa a meta', o il lavoro e' stato fermato: non conta nei confronti
    var interrotto = false

    var minuti: Double { stati.reduce(0, +) / 60 }
    var modello: String? { modelli.count == 1 ? modelli.keys.first : nil }
}

struct DiarioCalore: Codable, Sendable {
    static let massimo = 40
    private(set) var video: [MisuraVideo] = []
    /// il video che si sta misurando adesso
    private(set) var aperto: UUID?
    private var ultimoSegno: Date?
    private var ultimaBatteria: Double?

    private mutating func cambia(_ f: (inout MisuraVideo) -> Void) {
        guard let a = aperto, let i = video.firstIndex(where: { $0.id == a }) else { return }
        f(&video[i])
    }

    /// Comincia (o riprende, per il rendering) la misura di un video. Quello rimasto aperto resta segnato come interrotto.
    mutating func apri(_ id: UUID, lungo: Bool = false, calore: Calore, batteria: Double?, inCarica: Bool, ora: Date) {
        if aperto != nil, aperto != id { chiudi(ora: ora, riuscito: false) }
        if let i = video.firstIndex(where: { $0.id == id }) { video[i].interrotto = false; video[i].fine = nil } else {
            video.append(MisuraVideo(id: id, inizio: ora, lungo: lungo, caloreInizio: calore, caloreFine: calore, caloreMassimo: calore))
            video = Array(video.suffix(Self.massimo))
        }
        aperto = id
        ultimoSegno = ora
        ultimaBatteria = batteria
        cambia { $0.inCarica = $0.inCarica || inCarica; if batteria != nil, $0.batteria == nil { $0.batteria = 0 } }
    }

    /// Il tempo passato dall'ultimo segno va allo stato in cui era il telefono. Un buco lungo (app ferma dietro) non si conta.
    mutating func segna(calore: Calore, batteria: Double?, inCarica: Bool, ora: Date) {
        guard aperto != nil else { return }
        let d = ora.timeIntervalSince(ultimoSegno ?? ora), prima = ultimaBatteria
        ultimoSegno = ora
        ultimaBatteria = batteria
        cambia { v in
            if d > 0, d < 900 { v.stati[v.caloreFine.rawValue] += d }
            v.caloreFine = calore
            v.caloreMassimo = max(v.caloreMassimo, calore)
            v.inCarica = v.inCarica || inCarica
            if !inCarica, let a = prima, let b = batteria, a > b { v.batteria = (v.batteria ?? 0) + (a - b) * 100 }
        }
    }

    mutating func risposta(_ m: MisuraRisposta, modello: String) {
        cambia { v in
            v.chiamate += 1
            v.letti += m.tokenDomanda; v.riusati += m.tokenRiusati; v.scritti += m.tokenRisposta
            v.modelli[modello, default: 0] += m.tokenRisposta
            let riposo = m.secondiRiposo ?? 0
            v.secondiAI += max(0, m.secondiLettura + m.secondiScrittura - riposo)
            v.secondiScrittura += max(0, m.secondiScrittura - riposo)
            v.secondiRiposo += riposo
        }
    }
    mutating func caricato() { cambia { $0.caricamenti += 1 } }
    mutating func riposato(_ s: Double) { cambia { $0.secondiRiposo += s } }
    mutating func rendering(_ s: Double) { cambia { $0.secondiRendering += s } }

    /// `nuovo`: l'id vero del video, che si conosce solo quando e' scritto.
    mutating func chiudi(ora: Date, riuscito: Bool, nuovo: UUID? = nil, scritto: Bool = false, girato: Bool = false) {
        cambia { v in
            v.fine = ora
            v.interrotto = !riuscito
            v.scritto = v.scritto || scritto
            v.girato = v.girato || girato
            if let nuovo { v.id = nuovo }
        }
        aperto = nil; ultimoSegno = nil; ultimaBatteria = nil
    }

    /// All'avvio: un video ancora aperto e' di quando l'app si e' chiusa. Si tiene quello che era misurato, senza inventare il resto.
    mutating func riapre() {
        cambia { $0.interrotto = true }
        aperto = nil; ultimoSegno = nil; ultimaBatteria = nil
    }

    // MARK: quello che si legge

    private static func mediana(_ x: [Double]) -> Double? {
        let s = x.sorted()
        guard !s.isEmpty else { return nil }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
    private static func tempo(_ s: Double) -> String { s < 90 ? "\(Int(s.rounded())) s" : "\(Int((s / 60).rounded())) min" }

    static func riga(_ v: MisuraVideo) -> String {
        var r = [v.lungo ? "video lungo" : "Short", v.modelli.keys.sorted().joined(separator: " + ")].filter { !$0.isEmpty }
        r.append("AI \(tempo(v.secondiAI))" + (v.secondiRendering > 0 ? ", rendering \(tempo(v.secondiRendering))" : "") + (v.secondiRiposo >= 1 ? ", riposo \(tempo(v.secondiRiposo))" : ""))
        r.append("letti \(v.letti - v.riusati) token (+\(v.riusati) riusati), scritti \(v.scritti), \(v.chiamate) domande, \(v.caricamenti) caricamenti")
        let stati = zip([Calore.normale, .tiepido, .caldo, .critico], v.stati).filter { $0.1 >= 1 }.map { "\($0.0.nome) \(tempo($0.1))" }
        r.append("calore da \(v.caloreInizio.nome) a \(v.caloreFine.nome)" + (stati.isEmpty ? "" : " (\(stati.joined(separator: ", ")))"))
        r.append(v.inCarica ? "in carica" : v.batteria.map { "batteria -\(Int($0.rounded()))%" } ?? "batteria non misurata")
        if v.interrotto { r.append("interrotto") }
        return r.joined(separator: "; ")
    }

    /// Un modello contro l'altro, solo su video finiti e fatti con un modello solo.
    var confronto: [String] {
        let buoni = video.filter { !$0.interrotto && $0.fine != nil && $0.scritti > 0 && $0.modello != nil }
        guard !buoni.isEmpty else { return ["Nessun video finito da confrontare: i numeri arrivano col prossimo."] }
        var r: [String] = []
        for lungo in [false, true] {
            let gruppi = Dictionary(grouping: buoni.filter { $0.lungo == lungo }) { $0.modello ?? "" }
            for (m, v) in gruppi.sorted(by: { $0.key < $1.key }) {
                let vel = Self.mediana(v.filter { $0.secondiScrittura > 0 }.map { Double($0.scritti) / $0.secondiScrittura })
                let caldi = v.filter { $0.caloreMassimo >= .caldo }.count
                let batt = Self.mediana(v.filter { !$0.inCarica && $0.girato }.compactMap(\.batteria))
                r.append("\(m), \(lungo ? "video lunghi" : "Short") (\(v.count)): AI \(Self.tempo(Self.mediana(v.map(\.secondiAI)) ?? 0))"
                         + (vel.map { String(format: ", %.1f token al secondo", $0) } ?? "") + ", telefono caldo in \(caldi) su \(v.count)"
                         + (batt.map { ", batteria -\(Int($0.rounded()))%" } ?? ""))
            }
        }
        if Set(buoni.compactMap(\.modello)).count < 2 { r.append("Un solo modello misurato finora: per confrontarlo fai un video simile scegliendo l'altro.") }
        return r
    }

    /// Da copiare: solo numeri, niente titoli.
    var riassunto: String {
        guard !video.isEmpty else { return "Nessun video misurato finora." }
        return (["Ultimi video (dal piu' nuovo):"] + video.reversed().prefix(8).map { "- " + Self.riga($0) } + ["Confronto (valori a meta' classifica):"] + confronto.map { "- " + $0 }).joined(separator: "\n")
    }
}
