import Foundation

// Quanto un video somiglia alla regia di quello del finestrino dell'aereo, quello che e' piaciuto. Solo conti sulla scena finita: niente modello, niente pagina.
// Le soglie sono tarate su Resources/Esempi/esempio-finestrino (la scena di quel video) e sui casi di tools/prove/intero. Valgono per qualsiasi argomento.

/// Un piano: quello che si vede fra uno stacco e l'altro.
struct PianoVideo: Hashable, Sendable {
    var da: Double, a: Double, atto: Int, immagini: [Scena.Immagine]
    /// Quando parte l'evento di ogni immagine, nello stesso ordine.
    var partenze: [Double]
    var dura: Double { a - da }
}

extension PianoVideo {
    /// Gli stacchi li decide la pagina (`compila` in Resources/Scene/lib/scena.js). Qui ci sono gli stessi conti e gli stessi anticipi: una prova li confronta.
    static let anticipoEvento = 0.14, anticipoFrase = 0.12, anticipoParola = 0.32, anticipoTaglio = 0.12, corto = 0.8
    static func quadro(_ t: Double) -> Double { (t * 30).rounded() / 30 }

    static func conta(_ s: Scena, _ te: TempiScena, _ cat: Catalogo) -> [PianoVideo] {
        let T = Dictionary(te.frasi.map { ($0.id, $0) }) { a, _ in a }, fine = quadro(te.durata), ritmo = passo(s)
        var out: [PianoVideo] = [], prima: Scena.Immagine?
        for (ia, a) in s.atti.enumerated() { for f in a.frasi {
            guard let tf = T[f.id] else { continue }
            func quando(_ p: String, _ n: Int) -> Double { let w = tf.parole.filter { ControlloScena.norma($0.testo) == ControlloScena.norma(p) }; return (w.indices.contains(n - 1) ? w[n - 1] : w.first)?.da ?? tf.inizio }
            for m in f.immagini {
                let w = quando(m.parola, m.volta), dura = m.durata ?? durata(m.evento, ritmo, cat).solita
                var evento = prima == nil ? 0 : quadro(w - anticipoEvento), taglio: Double?
                switch m.taglio {
                case "frase": taglio = quadro(tf.inizio - anticipoFrase)
                case "parola": taglio = m.taglioParola.map { quadro(quando($0, 1) - anticipoTaglio) } ?? quadro(w - anticipoParola)
                default: taglio = prima.map { nome($0.parte) != nome(m.parte) } == true ? quadro(w - anticipoParola) : nil
                }
                if m.evento == "zoom_scala" { evento = max(ia == 0 ? 0 : quadro((T[a.frasi[0].id]?.inizio ?? 0) - anticipoFrase), evento); taglio = quadro(evento + dura / 2) }
                if prima == nil { taglio = 0 }
                if let t = taglio { out.append(.init(da: t, a: fine, atto: ia, immagini: [m], partenze: [evento])) } else { out[out.count - 1].immagini.append(m); out[out.count - 1].partenze.append(evento) }
                prima = m
            }
        } }
        out = out.enumerated().sorted { ($0.element.da, $0.offset) < ($1.element.da, $1.offset) }.map(\.element)
        var i = 0
        while i < out.count {
            let a = i + 1 < out.count ? out[i + 1].da : fine
            // troppo corto per vederlo: la pagina lo unisce a quello prima, se e' la stessa cosa nello stesso posto
            if a - out[i].da < corto - 1e-6, i > 0, let p = out[i - 1].immagini.first, let q = out[i].immagini.first, nome(p.parte) == nome(q.parte), p.vista.ambiente == q.vista.ambiente, out[i - 1].atto == out[i].atto, q.evento != "zoom_scala" {
                out[i - 1].immagini += out[i].immagini; out[i - 1].partenze += out[i].partenze; out[i - 1].a = a; out.remove(at: i); continue
            }
            out[i].a = a; out[i].partenze = out[i].partenze.map { max(out[i].da, $0) }
            i += 1
        }
        return out
    }
    static func passo(_ s: Scena) -> Double { s.aspetto.ritmo == "calmo" ? 1.2 : s.aspetto.ritmo == "serrato" ? 0.85 : 1 }
    /// Quanto dura un evento e quanto gli serve almeno per capirsi.
    static func durata(_ e: String, _ ritmo: Double, _ cat: Catalogo) -> (almeno: Double, solita: Double) {
        guard let d = cat.eventi[e]?.durata, d.count == 3 else { return (0.5, 1) }
        return (d[0], min(d[2], max(d[0], d[1] * ritmo)))
    }
    static func nome(_ parte: String) -> String { String(parte.prefix { $0 != "." }) }
    static func resto(_ parte: String) -> String { String(parte.drop { $0 != "." }.dropFirst()) }
}

/// Da quanto vicino si guarda, come lo vede chi guarda e non come e' scritto: una figura ritagliata intera "da vicino" e' quasi la stessa immagine di quella intera.
enum Scala: String, Hashable, Sendable, CaseIterable {
    case lontano, intero, aperto, vicino, vicinissimo, dentro, schema
    static func di(_ m: Scena.Immagine, _ s: Scena, _ cat: Catalogo) -> Scala {
        if SchemaVideo.suo(m.parte) || DisegnoVideo.suo(m.parte) { return .schema }
        let k = s.soggetti[PianoVideo.nome(m.parte)]?.costruttore ?? "", tutto = PianoVideo.resto(m.parte) == "insieme"
        if cat.creati?[k]?.interna(PianoVideo.resto(m.parte)) == true, recipiente(m.parte, s) { return .dentro }
        switch m.vista.piano {
        case "sezione": return .dentro
        case "macro": return .vicinissimo
        case "panorama": return .lontano
        case "esploso": return .aperto
        case "medio" where tutto && cat.creati?[k]?.ritagliata != true: return .vicino
        default: return tutto ? (k.hasSuffix(SoggettoCreato.dentro) ? .dentro : .intero) : .vicino
        }
    }
}

/// Le sette cose del finestrino, ognuna da 0 a 1, e il voto su 100.
struct RegiaFinestrino: Hashable, Sendable {
    /// Le soglie. Il finestrino ci sta dentro con margine (prova "regia: il finestrino").
    static let lungo = 4.0, giusto = 2.6, passaVoto = 75.0, scaleGiuste = 4
    var scale: Set<Scala> = []
    /// Coppie di piani vicini con la stessa cosa alla stessa grandezza; `simili` = lo stesso oggetto, un'altra sua parte, stessa grandezza.
    var uguali: [String] = [], simili: [String] = []
    /// Frasi in cui non succede niente (si muove solo la camera, o non c'e' immagine), e quelle in cui niente prende il colore forte.
    var ferme: [String] = [], spente: [String] = []
    /// Piani che durano troppo: la prima immagine, e i secondi.
    var lunghi: [String: Double] = [:]
    var piani = 0, media = 0.0
    /// Il colore forte si perde nel posto; troppi colori diversi.
    var confuso = false, colori = 0
    /// Quanto finisce dove era cominciato: 1 = stessa cosa, stesso posto, stessa grandezza.
    var cornice = 0.0
    var piccoli: [String] = []
    /// Le voci, nell'ordine in cui si spiegano.
    var voci: [String: Double] = [:]
    var voto = 0.0
    var passa: Bool { voto >= Self.passaVoto && scale.count >= 3 && uguali.isEmpty && (voci["succede"] ?? 0) >= 0.6 && (voci["ritmo"] ?? 0) >= 0.6 }

    private static let pesi: [(String, Double)] = [("scale", 20), ("diversi", 15), ("succede", 20), ("ritmo", 20), ("colore", 10), ("cornice", 8), ("grande", 7)]

    /// `copertura`: quanto schermo prende la cosa, dai conti della pagina (ContiScena), se ci sono.
    static func misura(_ s: Scena, tempi te: TempiScena? = nil, _ cat0: Catalogo, copertura: [String: Double] = [:]) -> RegiaFinestrino {
        let cat = cat0.creati == nil ? cat0.con(s.creati) : cat0, t = te ?? .stima(s), P = PianoVideo.conta(s, t, cat)
        var r = RegiaFinestrino()
        guard !P.isEmpty else { return r }
        func scala(_ m: Scena.Immagine) -> Scala { Scala.di(m, s, cat) }
        r.piani = P.count; r.media = t.durata / Double(P.count)
        r.scale = Set(P.flatMap(\.immagini).map(scala))
        for (p, q) in zip(P, P.dropFirst()) {
            guard let a = p.immagini.last, let b = q.immagini.first, scala(a) == scala(b), a.vista.ambiente == b.vista.ambiente, PianoVideo.nome(a.parte) == PianoVideo.nome(b.parte) else { continue }
            if a.parte == b.parte { r.uguali.append(b.id) } else { r.simili.append(b.id) }
        }
        // la domanda iniziale mostra la cosa e basta: li' non deve succedere niente
        let dette = s.frasi.filter { !$0.testo.hasSuffix("?") }
        func succede(_ f: Scena.Frase) -> Bool { f.immagini.contains { m in cat.spiega(evento: m.evento) || m.insieme.contains { cat.spiega(evento: $0.evento) } } }
        r.ferme = dette.filter { !succede($0) }.map(\.id)
        r.spente = dette.filter { f in !succede(f) && !f.immagini.contains { m in m.evento == "accende" || m.insieme.contains { $0.evento == "accende" } } }.map(\.id)
        for p in P where p.dura > lungo + 0.05 { r.lunghi[p.immagini[0].id] = (p.dura * 10).rounded() / 10 }
        let detti = Set(s.immagini.compactMap { m -> String? in if case .testo(let c)? = m.argomenti["colore"] { return c }; return nil })
        r.colori = detti.count
        if let c = cat.tinte[s.aspetto.tinta]?.hex { r.confuso = confonde(c, s, P) }
        if let a = P[0].immagini.first, let z = P[P.count - 1].immagini.last, P.count > 1 {
            func dove(_ m: Scena.Immagine, _ i: Int) -> String { m.vista.ambiente + "|" + (s.atti[i].posto ?? "") }
            r.cornice = (PianoVideo.nome(a.parte) == PianoVideo.nome(z.parte) ? 0.5 : 0) + (dove(a, P[0].atto) == dove(z, P[P.count - 1].atto) ? 0.25 : 0)
            // la stessa grandezza vale solo se e' la stessa cosa; il primo piano del video puo' cominciare largo e avvicinarsi
            if r.cornice >= 0.5, P[0].immagini.contains(where: { scala($0) == scala(z) }) { r.cornice += 0.25 }
        }
        r.piccoli = s.immagini.filter { m in copertura[m.id].map { $0 < min(0.25, cat.piani[m.vista.piano]?.copre ?? 0.25) } ?? (scala(m) == .lontano) }.map(\.id)

        let n = Double(P.count), d = Double(max(1, dette.count)), larghi = P.filter { p in p.immagini.allSatisfy { [.intero, .lontano].contains(scala($0)) } }.reduce(0) { $0 + $1.dura } / max(1, t.durata)
        let oltre = P.reduce(0) { $0 + max(0, $1.dura - lungo) } / max(1, t.durata)
        r.voci = [
            "scale": min(1, Double(r.scale.count) / Double(scaleGiuste)),
            "diversi": max(0, 1 - (Double(r.uguali.count) * 2 + Double(r.simili.count) * 0.5) / max(1, n - 1)),
            "succede": 1 - Double(r.ferme.count) / d,
            "ritmo": max(0, min(1, (6 - r.media) / (6 - giusto))) * 0.6 + max(0, 1 - oltre * 4) * 0.4,
            "colore": (r.confuso ? 0 : 0.4) + (r.colori <= 2 ? 0.2 : 0) + 0.4 * (1 - Double(r.spente.count) / d),
            "cornice": r.cornice,
            "grande": max(0, 1 - Double(r.piccoli.count) * 2 / Double(max(1, s.immagini.count)) - max(0, larghi - 0.5) * 2),
        ]
        r.voto = pesi.reduce(0) { $0 + $1.1 * max(0, min(1, r.voci[$1.0] ?? 0)) }
        return r
    }

    /// Il colore forte e il terreno (o l'aria attorno) hanno la stessa tinta: chi guarda non sa dove guardare. Senza posti il fondo lo fa la pagina, dall'altra parte dei colori.
    static func confonde(_ hex: String, _ s: Scena, _ P: [PianoVideo]) -> Bool {
        guard let c = tinta(hex), let posti = s.posti else { return false }
        var male = 0.0, tutto = 0.0
        for p in P { tutto += p.dura; if let x = s.atti[p.atto].posto.flatMap({ posti[$0] }), [x.colori.orizzonte, x.colori.terra].contains(where: { tinta($0).map { simile($0, c) } ?? false }) { male += p.dura } }
        return male > tutto * 0.4
    }
    /// Giro dei colori (0-360), quanto e' vivo, quanto e' chiaro.
    static func tinta(_ hex: String) -> (h: Double, s: Double, v: Double)? {
        guard hex.count == 7, let n = Int(hex.dropFirst(), radix: 16) else { return nil }
        let r = Double(n >> 16 & 255) / 255, g = Double(n >> 8 & 255) / 255, b = Double(n & 255) / 255, a = max(r, g, b), z = min(r, g, b), d = a - z
        guard d > 0 else { return (0, 0, a) }
        let h = a == r ? (g - b) / d : a == g ? 2 + (b - r) / d : 4 + (r - g) / d
        return ((h * 60 + 360).truncatingRemainder(dividingBy: 360), d / a, a)
    }
    private static func simile(_ x: (h: Double, s: Double, v: Double), _ c: (h: Double, s: Double, v: Double)) -> Bool { let d = abs(x.h - c.h); return x.s > 0.45 && x.v > 0.35 && min(d, 360 - d) < 25 }

    /// Una riga per ogni cosa che non va, detta semplice.
    func difetti(_ s: Scena) -> [String] {
        func n(_ v: [String]) -> String { v.map(s.nome).joined(separator: ", ") }
        var out: [String] = []
        if scale.count < Self.scaleGiuste { out.append("si guarda da \(scale.count) distanze, ne servono \(Self.scaleGiuste)") }
        if !uguali.isEmpty { out.append("stessa cosa e stessa grandezza di quella prima: \(n(uguali))") }
        if !ferme.isEmpty { out.append("frasi in cui non succede niente: \(ferme.joined(separator: ", "))") }
        if !lunghi.isEmpty { out.append("piani oltre \(NumeriIt.corto(Self.lungo)) secondi: " + lunghi.sorted { $0.key < $1.key }.map { "\(s.nome($0.key)) \(NumeriIt.corto($0.value))" }.joined(separator: ", ")) }
        if confuso { out.append("il colore forte si perde nel posto") }
        if colori > 2 { out.append("\(colori) colori forti diversi") }
        if cornice < 1 { out.append("non finisce dove era cominciato") }
        if !piccoli.isEmpty { out.append("la cosa e' piccola: \(n(piccoli))") }
        return out
    }
}
