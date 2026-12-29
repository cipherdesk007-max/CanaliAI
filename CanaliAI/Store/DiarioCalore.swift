import Foundation

// Quanto costa davvero un video su questo telefono: tempi, parole, calore e batteria MISURATI. Niente titoli ne' argomenti.
// Logica e file; chi misura e' RitmoVivo (prove in tools/prove/fresco).

/// La parte fatta da un modello dentro un video.
struct LavoroModello: Codable, Equatable, Sendable {
    var scritti = 0
    var secondiAI = 0.0, secondiScrittura = 0.0
    /// risposte che non sono passi semplici (traduzioni): copione, idee, capitoli
    var principali = 0
}

struct MisuraVideo: Codable, Equatable, Sendable {
    var id: UUID
    var inizio: Date
    var fine: Date?
    var lungo = false
    var modelli: [String: LavoroModello] = [:]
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
    /// i posti disegnati dietro alle figure: tempo in tutto (anche quello gia' contato nell'AI) e quanti ne sono usciti. nil = misura di prima, o video senza posti
    var secondiPosti: Double?, posti: Int?
    var scritto = false, girato = false
    /// l'app si e' chiusa a meta', o il lavoro e' stato fermato: non conta nei confronti
    var interrotto = false
    /// perche' si e' interrotto. nil = misura di prima, o finito bene
    var perche: String?
    /// i disegni dell'AI (figure e posti) riusciti, e quelli saltati: motivo -> quanti. nil = misura di prima, o video senza disegni
    var disegniFatti: Int?, disegniSaltati: [String: Int]?
    /// secondi del disegnatore e dello scultore 3D, senza le pause, e secondi passati ad aspettare che il telefono si raffreddasse
    var secondiDisegno: Double?, secondiAttesa: Double?
    /// chi ha girato: atti del telefono e atti del Mac. nil = non si sa
    var attiTelefono: Int?, attiMac: Int?

    var minuti: Double { stati.reduce(0, +) / 60 }
    /// Chi ha fatto il video, per i confronti: "Bonsai", oppure "Bonsai + 2B per le traduzioni" se l'altro ha fatto solo quelle.
    var modello: String? {
        let nomi = modelli.sorted { ($0.value.principali, $0.value.secondiAI, $1.key) > ($1.value.principali, $1.value.secondiAI, $0.key) }
        guard let primo = nomi.first else { return nil }
        let altri = nomi.dropFirst().map { $0.key + ($0.value.principali == 0 ? " per le traduzioni" : "") }
        return ([primo.key] + altri).joined(separator: " + ")
    }
}

struct DiarioCalore: Codable, Sendable {
    static let massimo = 40
    private(set) var video: [MisuraVideo] = []
    /// I video che si stanno misurando adesso, dal primo aperto. Possono essere due: uno aspetta che il telefono si raffreddi e intanto se ne scrive un altro. nil = diario di prima.
    private struct Aperto: Codable { var id: UUID, segno: Date, batteria: Double? }
    private var aperti: [Aperto]?
    /// l'ultimo aperto: a lui va quello che non dice di quale video e'
    private(set) var aperto: UUID?

    private mutating func cambia(_ id: UUID?, _ f: (inout MisuraVideo) -> Void) {
        guard let a = id ?? aperto, a == aperto || aperti?.contains(where: { $0.id == a }) == true, let i = video.firstIndex(where: { $0.id == a }) else { return }
        f(&video[i])
    }
    private mutating func togli(_ id: UUID) {
        aperti?.removeAll { $0.id == id }
        aperto = aperti?.last?.id
    }

    /// Comincia (o riprende, per il rendering) la misura di un video. Se ce n'e' un altro aperto va avanti anche lui: ognuno si chiude da se'.
    mutating func apri(_ id: UUID, lungo: Bool = false, calore: Calore, batteria: Double?, inCarica: Bool, ora: Date) {
        if let i = video.firstIndex(where: { $0.id == id }) { video[i].interrotto = false; video[i].perche = nil; video[i].fine = nil } else {
            video.append(MisuraVideo(id: id, inizio: ora, lungo: lungo, caloreInizio: calore, caloreFine: calore, caloreMassimo: calore))
            video = Array(video.suffix(Self.massimo))
        }
        let vivi = Set(video.map(\.id))
        aperti = (aperti ?? []).filter { $0.id != id && vivi.contains($0.id) } + [Aperto(id: id, segno: ora, batteria: batteria)]
        aperto = id
        cambia(id) { $0.inCarica = $0.inCarica || inCarica; if batteria != nil, $0.batteria == nil { $0.batteria = 0 } }
    }

    /// Il tempo passato dall'ultimo segno va allo stato in cui era il telefono. Un buco lungo (app ferma dietro) non si conta. `id` nil = tutti quelli aperti.
    /// `fermi`: chi sta solo aspettando non consuma, se intanto lavora un altro.
    mutating func segna(calore: Calore, batteria: Double?, inCarica: Bool, ora: Date, in id: UUID? = nil, fermi: Set<UUID> = []) {
        for (k, a) in (aperti ?? []).enumerated() where id == nil || a.id == id {
            let d = ora.timeIntervalSince(a.segno), fermo = fermi.contains(a.id) && (aperti?.count ?? 0) > 1
            aperti?[k].segno = ora
            aperti?[k].batteria = batteria
            cambia(a.id) { v in
                if d > 0, d < 900 { v.stati[v.caloreFine.rawValue] += d }
                v.caloreFine = calore
                v.caloreMassimo = max(v.caloreMassimo, calore)
                v.inCarica = v.inCarica || inCarica
                if !inCarica, !fermo, let a = a.batteria, let b = batteria, a > b { v.batteria = (v.batteria ?? 0) + (a - b) * 100 }
            }
        }
    }

    mutating func risposta(_ m: MisuraRisposta, modello: String, semplice: Bool = false, in id: UUID? = nil) {
        cambia(id) { v in
            v.chiamate += 1
            v.letti += m.tokenDomanda; v.riusati += m.tokenRiusati; v.scritti += m.tokenRisposta
            let riposo = m.secondiRiposo ?? 0
            let ai = max(0, m.secondiLettura + m.secondiScrittura - riposo), scrittura = max(0, m.secondiScrittura - riposo)
            v.secondiAI += ai
            v.secondiScrittura += scrittura
            v.secondiRiposo += riposo
            var l = v.modelli[modello] ?? .init()
            l.scritti += m.tokenRisposta; l.secondiAI += ai; l.secondiScrittura += scrittura
            if !semplice { l.principali += 1 }
            v.modelli[modello] = l
        }
    }
    /// Una risposta di cui si conosce solo il tempo (modelli importati): i token restano "non misurati", non zero.
    mutating func risposta(secondi: Double, modello: String, in id: UUID? = nil) {
        cambia(id) { v in
            v.chiamate += 1
            v.secondiAI += max(0, secondi)
            v.modelli[modello, default: .init()].secondiAI += max(0, secondi)
            v.modelli[modello, default: .init()].principali += 1
        }
    }
    mutating func caricato(in id: UUID? = nil) { cambia(id) { $0.caricamenti += 1 } }
    mutating func riposato(_ s: Double, in id: UUID? = nil) { cambia(id) { $0.secondiRiposo += s } }
    mutating func rendering(_ s: Double, in id: UUID? = nil) { cambia(id) { $0.secondiRendering += s } }
    /// Seconda parte dello stesso video: i conti si sommano.
    mutating func disegnato(_ quanti: Int = 1, in id: UUID? = nil) { cambia(id) { $0.disegniFatti = ($0.disegniFatti ?? 0) + quanti } }
    mutating func saltato(_ perche: String, in id: UUID? = nil) { cambia(id) { $0.disegniFatti = $0.disegniFatti ?? 0; $0.disegniSaltati = ($0.disegniSaltati ?? [:]).merging([perche: 1], uniquingKeysWith: +) } }
    mutating func disegno(secondi s: Double, in id: UUID? = nil) { cambia(id) { $0.secondiDisegno = ($0.secondiDisegno ?? 0) + max(0, s) } }
    mutating func atteso(_ s: Double, in id: UUID? = nil) { cambia(id) { $0.secondiAttesa = ($0.secondiAttesa ?? 0) + max(0, s) } }
    /// `id`: il video, anche se adesso non e' aperto (l'ha fatto il Mac per conto suo).
    mutating func montato(_ id: UUID, telefono: Int, mac: Int) { if let i = video.firstIndex(where: { $0.id == id }) { video[i].attiTelefono = telefono; video[i].attiMac = mac; if telefono + mac > 0 { video[i].girato = true } } }

    /// `disegnati`: 0 se li ha fatti tutti il motore.
    mutating func posti(_ s: Double, disegnati: Int, in id: UUID? = nil) { cambia(id) { $0.secondiPosti = ($0.secondiPosti ?? 0) + max(0, s); $0.posti = max($0.posti ?? 0, disegnati) } }

    /// `nuovo`: l'id vero del video, che si conosce solo quando e' scritto.
    mutating func chiudi(ora: Date, riuscito: Bool, nuovo: UUID? = nil, scritto: Bool = false, girato: Bool = false, perche: String? = nil, in id: UUID? = nil) {
        cambia(id) { v in
            v.fine = ora
            v.interrotto = !riuscito
            v.perche = riuscito ? nil : perche
            v.scritto = v.scritto || scritto
            v.girato = v.girato || girato
            if let nuovo { v.id = nuovo }
        }
        if let x = id ?? aperto { togli(x) }
    }

    /// All'avvio: chi e' ancora aperto e' di quando l'app si e' chiusa. Si tiene quello che era misurato, senza inventare il resto.
    mutating func riapre() {
        for x in Set((aperti ?? []).map(\.id) + [aperto].compactMap { $0 }) { cambia(x) { $0.interrotto = true; $0.perche = "l'app si e' chiusa" } }
        aperti = nil; aperto = nil
    }

    /// Perche' un video non e' arrivato in fondo, in poche parole fisse: il messaggio vero puo' nominare l'argomento, e nel rapporto non ci va.
    static func perche(fermato: Bool, detto: String?) -> String {
        let t = (detto ?? "").lowercased()
        func c(_ p: String...) -> Bool { p.contains(where: t.contains) }
        if fermato || t.hasPrefix("fermato") || c("creazione del video fermata") { return "fermato da te" }
        if c("memoria") { return "memoria poca" }
        if c("scheda grafica", "secondo piano", "app davanti") { return "app non davanti" }
        if t.range(of: #"\bmac\b"#, options: .regularExpression) != nil { return "aspetta il Mac" }
        if c("spazio libero", "spazio finito") { return "spazio finito" }
        if c("fonti", "conferma", "fatti trovati") { return "le fonti non bastano" }
        return t.isEmpty ? "motivo non registrato" : "errore"
    }

    // MARK: quello che si legge

    private static func mediana(_ x: [Double]) -> Double? {
        let s = x.sorted()
        guard !s.isEmpty else { return nil }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
    private static func tempo(_ s: Double) -> String { s < 90 ? "\(Int(s.rounded())) s" : "\(Int((s / 60).rounded())) min" }

    static func riga(_ v: MisuraVideo) -> String {
        var r = [v.lungo ? "video lungo" : "Short", v.modello ?? ""].filter { !$0.isEmpty }
        r.append("AI \(tempo(v.secondiAI))" + (v.secondiRendering > 0 ? ", rendering \(tempo(v.secondiRendering))" : "") + (v.secondiRiposo >= 1 ? ", riposo \(tempo(v.secondiRiposo))" : ""))
        if let s = v.secondiPosti { r.append("posti \(tempo(s)) (\((v.posti ?? 0) == 0 ? "fatti dal motore" : "\(v.posti ?? 0) disegnati"))") }
        if v.disegniFatti != nil || v.disegniSaltati != nil {
            let s = (v.disegniSaltati ?? [:]).sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            r.append("disegni \(v.disegniFatti ?? 0) fatti, \(s.reduce(0) { $0 + $1.value }) saltati" + (s.isEmpty ? "" : " (" + s.map { "\($0.key): \($0.value)" }.joined(separator: ", ") + ")"))
        }
        if let s = v.secondiDisegno, s >= 1 { r.append("tempo di disegno \(tempo(s))") }
        if let s = v.secondiAttesa, s >= 1 { r.append("fermo per il caldo \(tempo(s))") }
        if let t = v.attiTelefono, let m = v.attiMac { r.append(m == 0 ? "montato dal telefono" : t == 0 ? "montato dal Mac" : "montato da tutti e due (atti: telefono \(t), Mac \(m))") }
        if v.minuti >= 1 { r.append("in tutto \(tempo(v.minuti * 60))") }
        let parole = v.scritti > 0 ? "letti \(v.letti - v.riusati) token (+\(v.riusati) riusati), scritti \(v.scritti)" : "parole non misurate con questo modello"
        if v.chiamate > 0 { r.append("\(parole), \(v.chiamate) domande, \(v.caricamenti) caricamenti") }
        let stati = zip([Calore.normale, .tiepido, .caldo, .critico], v.stati).filter { $0.1 >= 1 }.map { "\($0.0.nome) \(tempo($0.1))" }
        r.append("calore da \(v.caloreInizio.nome) a \(v.caloreFine.nome)" + (stati.isEmpty ? "" : " (\(stati.joined(separator: ", ")))"))
        r.append(v.inCarica ? "in carica" : v.batteria.map { "batteria -\(Int($0.rounded()))%" } ?? "batteria non misurata")
        if v.interrotto { r.append("interrotto" + (v.perche.map { ": \($0)" } ?? "")) }
        return r.joined(separator: "; ")
    }

    /// Un modello contro l'altro, solo su video finiti. Calore e batteria vanno a chi ha scritto il copione, la velocita' si misura per ogni modello.
    var confronto: [String] {
        let buoni = video.filter { !$0.interrotto && $0.fine != nil && !$0.modelli.isEmpty }
        guard !buoni.isEmpty else {
            return [video.contains { !$0.interrotto && $0.fine != nil } ? "I video misurati finora sono stati solo girati: per il confronto ne serve uno scritto dall'AI su questo telefono."
                : "Nessun video finito da confrontare: i numeri arrivano col prossimo."]
        }
        var r: [String] = []
        for lungo in [false, true] {
            let gruppi = Dictionary(grouping: buoni.filter { $0.lungo == lungo }) { $0.modello ?? "" }
            for (m, v) in gruppi.sorted(by: { $0.key < $1.key }) {
                let caldi = v.filter { $0.caloreMassimo >= .caldo }.count
                let batt = Self.mediana(v.filter { !$0.inCarica && $0.girato }.compactMap(\.batteria))
                r.append("\(m), \(lungo ? "video lunghi" : "Short") (\(v.count)): AI \(Self.tempo(Self.mediana(v.map(\.secondiAI)) ?? 0)), telefono caldo in \(caldi) su \(v.count)"
                         + (batt.map { ", batteria -\(Int($0.rounded()))%" } ?? ""))
            }
        }
        let nomi = Set(buoni.flatMap(\.modelli.keys)).sorted()
        for m in nomi {
            let l = buoni.compactMap { $0.modelli[m] }.filter { $0.scritti > 0 && $0.secondiScrittura > 0 }
            guard let vel = Self.mediana(l.map { Double($0.scritti) / $0.secondiScrittura }) else { r.append("Velocita' di \(m): parole non misurate con questo modello"); continue }
            r.append("Velocita' di \(m): scrive \(String(format: "%.1f", vel)) token al secondo (\(l.count) video)")
        }
        if nomi.count < 2 { r.append("Un solo modello misurato finora: per confrontarlo fai un video simile scegliendo l'altro.") }
        return r
    }

    /// Da copiare: solo numeri, niente titoli.
    var riassunto: String {
        guard !video.isEmpty else { return "Nessun video misurato finora." }
        return (["Ultimi video (dal piu' nuovo):"] + video.reversed().prefix(12).map { "- " + Self.riga($0) } + ["Confronto (valori a meta' classifica):"] + confronto.map { "- " + $0 }).joined(separator: "\n")
    }
}
