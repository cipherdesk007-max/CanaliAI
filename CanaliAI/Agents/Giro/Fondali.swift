import Foundation

/// I posti di un video: si scelgono dall'argomento e dalle frasi con una domanda sola, si fanno disegnare all'AI delle figure, si guardano, e quelli brutti si rifanno una volta.
/// Non ferma mai il video: se il modello risponde male decide il codice, se il disegno non viene il posto lo fa il motore.
/// Qui ci sono solo scelte e conti; modelli, Vision e calore arrivano da fuori (Store/AppStore+Fondali.swift).
struct Fondali: Sendable {
    /// Un disegno guardato: il JPEG pronto per la scena, i colori in piccolo riga per riga, e quello che ci vede Vision.
    struct Visto: Sendable {
        static let w = 96, h = 144
        var jpeg: Data, rgb: [UInt8]
        var volti = 0, persone = 0, testo = 0.0, etichette: [String: Double] = [:]
    }
    /// La distanza di ogni punto: PNG grigia e gli stessi grigi, chiaro = vicino.
    struct Distanza: Sendable { var png: Data, grigi: [UInt8], w: Int, h: Int }
    enum Difetto: Hashable, Sendable {
        case gente, scritte, piatto, bianco, pasticcio, orizzonte, protagonista(String), davanti(String), illeggibile
        var dice: String {
            switch self {
            case .gente: "ci sono persone"
            case .scritte: "ci sono scritte"
            case .piatto: "e' quasi tutto di un colore"
            case .bianco: "ha il fondo bianco"
            case .pasticcio: "e' un pasticcio di punti"
            case .orizzonte: "l'orizzonte e' troppo in alto o troppo in basso"
            case .protagonista(let c): "c'e' gia' la cosa spiegata (\(c))"
            case .davanti(let c): "c'e' una cosa grande davanti (\(c))"
            case .illeggibile: "non si legge"
            }
        }
    }

    /// PNG nello stesso ordine, larghe Posto.largo e alte Posto.alto. nil = niente disegnatore, o adesso non si puo'.
    var disegna: (@Sendable (_ testi: [String], _ seme: UInt64) async throws -> [Data])?
    var guarda: @Sendable (Data) async -> Visto?
    var distanze: @Sendable ([Data]) async -> [Distanza?] = { $0.map { _ in nil } }
    /// Il modello che guarda le immagini: una risposta per ognuna, nil = non ha guardato.
    var occhio: @Sendable (_ jpeg: [Data], _ domanda: String) async -> [String?] = { j, _ in j.map { _ in nil } }
    /// Quanti se ne possono disegnare adesso: dipende da quanto e' caldo il telefono. Si richiede prima di rifare.
    var quanti: @Sendable () -> Int = { Posto.massimo }
    /// Tutti: a telefono tiepido o caldo prima si riposa (RitmoVivo.fresco). Solo se dopo una lunga attesa e' ancora caldo si disegna il piu' usato, e gli altri si saltano.
    static func quanti(ancoraCaldo: Bool) -> Int { ancoraCaldo ? 1 : Posto.massimo }
    /// I posti saltati, col motivo. Per la scheda e per il rapporto.
    var saltato: @Sendable (_ dove: String, DisegnoSaltato.Perche) async -> Void = { _, _ in }
    var log: @Sendable (String) async -> Void = { _ in }

    // MARK: il testo per chi disegna

    private static let terra: [Posto.Materia: String] = [.sabbia: "sand", .erba: "grass", .roccia: "rocky ground", .neve: "snow", .terriccio: "earth", .asfalto: "concrete floor", .legno: "wooden floor", .piastrelle: "tiled floor", .acqua: "water surface"]
    /// Sott'acqua, ma non sul fondo: chi "scende" deve avere dove scendere.
    static let acquaAperta = "deep open blue water"
    static func sotto(_ p: Posto) -> String {
        let m = terra[p.materia] ?? "ground"
        switch p.tipo {
        case .terra: return "open flat clear \(m) across the whole lower half of the picture"
        case .acqua: return "open water across the whole lower half of the picture"
        case .sottacqua: return "open flat \(m) seabed across the lower third of the picture, clear blue water above"
        case .stanza: return "wide empty \(m) across the whole lower half of the picture"
        case .cielo, .spazio, .dentro: return "wide open space in the middle of the picture"
        }
    }
    static func luce(_ p: Posto) -> String {
        if p.tipo == .stanza { return p.ora == .notte ? "warm lamp light" : p.ora == .tramonto ? "golden light through a window" : "bright daylight through a window" }
        if p.tipo == .spazio || p.tipo == .dentro { return "glowing colorful light" }
        return p.ora == .notte ? "blue moonlight" : p.ora == .tramonto ? "golden sunset light" : "bright daylight"
    }
    /// Un cartone leggero, scelto guardando i disegni veri. Solo per i posti: con queste parole le figure perdono dei pezzi (le zampe dell'ape, i colori dei vasi del cuore) e restano col loro stile.
    static let stile = "Modern 3D animated movie look, real structure with gently rounded edges, smooth painted materials, bright cheerful colors"
    /// Sempre in positivo: scrivere "niente persone" a questi modelli le fa comparire.
    static func testo(_ p: Posto, corregge d: Difetto? = nil) -> String {
        var n = p.inglese ?? Posto.nomeInglese(p.tipo, p.materia), piu = ""
        switch d {
        case .gente, .scritte, .protagonista, .davanti, .illeggibile: n = Posto.nomeInglese(p.tipo, p.materia); piu = "quiet untouched scenery, clean smooth surfaces"      // il nome portava con se' quello che non si vuole
        case .piatto: piu = "strong light and shade, many layers of detail near and far"
        case .bianco: piu = "the scenery fills the whole picture from edge to edge, deep rich colors"
        case .pasticcio: piu = "simple calm composition with large clean shapes"
        case .orizzonte: piu = "the horizon line runs straight across the middle of the picture"
        case nil: break
        }
        let riga = p.tipo == .terra || p.tipo == .acqua ? ", horizon slightly above the middle" : "", coda = piu.isEmpty ? "" : ", \(piu)"
        if p.inglese == acquaAperta { return "Wide view inside \(acquaAperta), \(luce(p)). Soft rays of light from above, darker blue far below, clear blue water filling the whole picture\(coda). \(stile), vivid saturated colors, vertical composition." }
        // dove c'e' un suolo: macchina bassa e tre distanze. Provato con Bonsai sul Mac (12 posti, 3 modi): il piu' ricco. Dove il suolo non c'e' quelle parole lo fanno comparire (la neve nello spazio, le montagne in una vena)
        if p.tipo == .terra || p.tipo == .acqua || p.tipo == .sottacqua || p.tipo == .stanza {
            let capo = p.tipo == .stanza ? "Wide view of an empty spacious \(n)" : "Wide view of a vast deserted \(n)"
            return "\(capo), low camera, \(luce(p))\(riga). Foreground: \(sotto(p)). Middle and far distance: rich crisp detail in clear air\(coda). \(stile), vivid saturated colors, vertical composition."
        }
        let capo = p.tipo == .dentro ? "View of the inside of a huge \(n), seen from within" : "A vast deserted \(n)"
        return "\(capo), \(luce(p)), \(sotto(p)), deep perspective with far away details\(coda). \(stile), vertical composition."
    }

    // MARK: disegno

    /// Riempie i posti con le immagini. `cosa`: i nomi inglesi della cosa spiegata e delle figure: nel fondale non ci devono essere.
    /// Lancia solo se il lavoro e' stato fermato.
    func riempi(_ P: PostiVideo, cosa: [String], seme: UInt64) async throws -> PostiVideo {
        var P = P
        guard let disegna, P.disegnati != true else { return P }
        var peso: [String: Int] = [:]
        for n in P.atti.values { peso[n, default: 0] += 1 }
        // prima quelli che si vedono di piu'
        let vuoti = P.voci.filter { $0.value.immagine == nil }.keys.sorted { (peso[$0] ?? 0, $1) > (peso[$1] ?? 0, $0) }, q = max(0, quanti())
        var daFare = vuoti.prefix(q).map { (n: $0, t: Self.testo(P.voci[$0]!)) }, caldi = Set(vuoti.dropFirst(q)), rotto: DisegnoSaltato.Perche?
        for giro in 0..<2 where !daFare.isEmpty {
            if giro > 0, quanti() < Posto.massimo { await log("il telefono e' ancora caldo: non rifaccio i posti venuti male"); break }
            var foto: [Data] = [], fermato = false
            do { foto = try await disegna(daFare.map(\.t), seme &+ UInt64(giro * 101)) } catch let c as FermatoDalCaldo { (foto, fermato) = (c.foto, true) } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                rotto = .di(error)
                await log("posti non disegnati: \(error.localizedDescription). Li fa il motore"); break
            }
            // e' rimasto caldo a lungo mentre disegnava: gli ultimi non si sono fatti
            if fermato, foto.count < daFare.count { caldi.formUnion(daFare[foto.count...].map(\.n)); daFare.removeLast(daFare.count - foto.count) }
            try Task.checkCancellation()
            var V: [Visto?] = []
            for i in daFare.indices { V.append(foto.indices.contains(i) ? await guarda(foto[i]) : nil) }
            let D = await distanze(V.map { $0?.jpeg ?? Data() })
            var male: [Difetto?] = [], righe: [Double] = []
            for (i, x) in daFare.enumerated() {
                let p = P.voci[x.n]!, d = D.indices.contains(i) ? D[i] : nil
                let o = V[i].map { Self.orizzonte(p, $0, d) } ?? .si(Posto.orizzonteSolito)
                righe.append(o.riga ?? Posto.orizzonteSolito)
                male.append(V[i].map { Self.difetto($0, p, cosa: cosa) ?? (o.riga == nil ? .orizzonte : nil) } ?? .illeggibile)
            }
            // l'occhio costa l'apertura di un modello: guarda una volta sola, e solo quelli che hanno passato il resto
            let restano = male.indices.filter { male[$0] == nil }
            if !restano.isEmpty {
                let r = await occhio(restano.map { V[$0]!.jpeg }, Self.domanda)
                for (k, i) in restano.enumerated() where r.indices.contains(k) { male[i] = r[k].flatMap { Self.davanti($0, cosa: cosa) } }
                // al secondo giro una cosa davanti si tiene: meglio di niente. La cosa spiegata due volte no
                if giro > 0 { for i in restano { if case .davanti = male[i] { male[i] = nil } } }
            }
            var rifare: [(n: String, t: String)] = []
            for (i, x) in daFare.enumerated() {
                if let m = male[i] {
                    await log("il posto \"\(P.voci[x.n]!.dice)\" non va: \(m.dice)" + (giro == 0 ? ", lo rifaccio" : ", lo fa il motore"))
                    rifare.append((x.n, Self.testo(P.voci[x.n]!, corregge: m)))
                } else if let v = V[i] { P.voci[x.n] = Self.con(P.voci[x.n]!, v, D.indices.contains(i) ? D[i] : nil, orizzonte: righe[i]) }
            }
            daFare = rifare
        }
        for n in vuoti where P.voci[n]?.immagine == nil { await saltato(P.voci[n]!.dice, caldi.contains(n) ? .caldo : rotto ?? .riuscita) }
        if !caldi.isEmpty { await log("il telefono e' ancora caldo: \(caldi.sorted().map { P.voci[$0]!.dice }.joined(separator: ", ")) senza sfondo disegnato. Si rifa' dalla scheda, a telefono fresco") }
        P.disegnati = caldi.isEmpty ? true : nil      // nil: "Rifallo" riprende da quelli senza immagine
        await log("posti disegnati: \(P.voci.values.filter { $0.immagine != nil }.count) su \(P.voci.count)")
        return P
    }

    /// Il posto col suo fondale: colori e lato della luce si leggono dall'immagine, cosi' figure e nebbia si accordano a lei.
    static func con(_ p: Posto, _ v: Visto, _ d: Distanza?, orizzonte o: Double) -> Posto {
        var x = p
        x.inglese = p.inglese ?? Posto.nomeInglese(p.tipo, p.materia)
        x.immagine = "data:image/jpeg;base64," + v.jpeg.base64EncodedString(); x.generata = true; x.orizzonte = (o * 1000).rounded() / 1000
        x.profondita = d.map { "data:image/png;base64," + $0.png.base64EncodedString() }
        x.colori = colori(v, orizzonte: o)
        // il sole dietro o in controluce non si capisce da una foto: si sceglie solo destra o sinistra, dove il cielo e' piu' chiaro
        let W = Visto.w, su = max(1, Int(Double(Visto.h) * o))
        func meta(_ da: Int, _ a: Int) -> Double { var s = 0.0, n = 0.0; for y in 0..<su { for q in da..<a { s += luminanza(v.rgb, y * W + q); n += 1 } }; return s / max(1, n) }
        let sx = meta(0, W / 2), dx = meta(W / 2, W)
        if abs(sx - dx) > 0.015 { x.luce.az = abs(x.luce.az) * (dx > sx ? 1 : -1) }
        return x.sano ?? p
    }
    static func colori(_ v: Visto, orizzonte o: Double) -> Posto.Colori {
        let H = Double(Visto.h)
        func fascia(_ a: Double, _ b: Double) -> String {
            let y0 = max(0, min(Visto.h - 1, Int(a * H))), y1 = max(y0 + 1, min(Visto.h, Int(b * H)))
            var s = [0.0, 0.0, 0.0]
            for i in (y0 * Visto.w)..<(y1 * Visto.w) { for k in 0..<3 { s[k] += Double(v.rgb[i * 3 + k]) } }
            let n = Double((y1 - y0) * Visto.w)
            return "#" + s.map { String(format: "%02x", max(0, min(255, Int(($0 / n).rounded())))) }.joined()
        }
        return .init(alto: fascia(0, 0.15), orizzonte: fascia(o - 0.05, o + 0.02), terra: fascia(0.78, 1))
    }

    // MARK: giudizio

    static func luminanza(_ p: [UInt8], _ i: Int) -> Double { (0.2126 * Double(p[i * 3]) + 0.7152 * Double(p[i * 3 + 1]) + 0.0722 * Double(p[i * 3 + 2])) / 255 }

    /// Quello che si vede dai punti e da Vision, senza modelli.
    static func difetto(_ v: Visto, _ p: Posto, cosa: [String]) -> Difetto? {
        let W = Visto.w, H = Visto.h
        guard v.rgb.count == W * H * 3, !v.jpeg.isEmpty else { return .illeggibile }
        if v.volti > 0 || v.persone > 0 { return .gente }
        if v.testo > 0.02 { return .scritte }
        let l = (0..<W * H).map { luminanza(v.rgb, $0) }, m = l.reduce(0, +) / Double(l.count)
        // il bianco delle figure: tutto attorno, non una nuvola chiara in alto o la neve in basso
        var bordo = 0.0, bianchi = 0.0
        for y in 0..<H { for x in 0..<W where x < 3 || y < 3 || x >= W - 3 || y >= H - 3 { let i = (y * W + x) * 3; bordo += 1; if min(v.rgb[i], v.rgb[i + 1], v.rgb[i + 2]) > 243 { bianchi += 1 } } }
        if bianchi / bordo > 0.8 { return .bianco }
        // quanto cambia da un punto a quello accanto (pasticcio) e quanto e' largo il giro dei chiari e degli scuri (piatto)
        var salti = 0.0
        for y in 0..<(H - 1) { for x in 0..<(W - 1) { let i = y * W + x; salti += abs(l[i] - l[i + 1]) + abs(l[i] - l[i + W]) } }
        if salti / Double(2 * (W - 1) * (H - 1)) > 0.11 { return .pasticcio }      // 24 fondali veri del nostro disegnatore stanno fra 0,013 e 0,059
        let o = l.sorted(), largo = o[o.count * 95 / 100] - o[o.count * 5 / 100]
        var media = [0.0, 0.0, 0.0]
        for i in 0..<W * H { for k in 0..<3 { media[k] += Double(v.rgb[i * 3 + k]) / Double(W * H) } }
        let uguali = (0..<W * H).filter { i in (0..<3).allSatisfy { abs(Double(v.rgb[i * 3 + $0]) - media[$0]) < 14 } }.count
        if largo < (p.tipo == .spazio || p.ora == .notte ? 0.06 : 0.12) || Double(uguali) > 0.85 * Double(W * H) || m < 0.015 { return .piatto }
        let cosa = cosa.filter { !delPaesaggio($0) }
        for (e, c) in v.etichette.sorted(by: { $0.value > $1.value }) where c > 0.4 && p.tipo != .dentro { if let n = nomina(e.replacingOccurrences(of: "_", with: " "), cosa) { return .protagonista(n) } }
        return nil
    }

    static let domanda = "Is there one big object, vehicle, animal or person standing in front of this scenery? Answer NO, or only its name in English."
    /// Alberi, monti e muri fanno parte del posto. Il resto, davanti, ruberebbe il quadro alla figura.
    private static let paesaggio = #"\b(?:sky|clouds?|sun|moon|stars?|nebula|galaxy|planets?|mountains?|hills?|dunes?|sand|desert|rocks?|cliffs?|stones?|boulders?|caves?|canyon|valley|trees?|forest|grass|meadow|fields?|flowers?|plants?|bush(?:es)?|snow|ice|water|sea|ocean|waves?|lake|river|beach|corals?|reef|seabed|walls?|floor|ceiling|windows?|doors?|rooms?|kitchen|counter|shel(?:f|ves)|cabinets?|table|street|road|buildings?|houses?|city|town|landscape|scenery|horizon|light|ground|terrain|plains?|land|shore|coast|surface|arches|columns)\b"#
    /// Una nuvola o il mare possono essere la cosa spiegata e stare anche nel posto: non si bocciano per questo.
    static func delPaesaggio(_ n: String) -> Bool { (n.split(separator: " ").last.map(String.init) ?? "").range(of: paesaggio, options: [.regularExpression, .caseInsensitive]) != nil }
    static func davanti(_ r: String, cosa: [String]) -> Difetto? {
        let t = (r.split(whereSeparator: \.isNewline).first.map(String.init) ?? "").lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " *.\"'"))
        guard !t.isEmpty, t.range(of: #"^(?:no|none|nothing|nope)\b"#, options: .regularExpression) == nil else { return nil }
        let n = String(t.replacingOccurrences(of: #"^(?:yes)?[,:. ]*(?:(?:a|an|the|one|big|large)\s+)*"#, with: "", options: .regularExpression).prefix(40))
        if let c = nomina(n, cosa.filter { !delPaesaggio($0) }) { return .protagonista(c) }
        // una risposta lunga e' un discorso, non un nome: non boccia niente
        guard !n.isEmpty, n.split(separator: " ").count <= 4, n.range(of: paesaggio, options: .regularExpression) == nil else { return nil }
        return .davanti(n)
    }
    /// Quale di questi nomi inglesi c'e' nel testo. Vale la parola principale, che in inglese e' l'ultima: "water strider" e' un insetto, non l'acqua.
    static func nomina(_ testo: String, _ cosa: [String]) -> String? {
        let w = Scultura.piatto(testo).split(separator: " ").map(String.init)
        return cosa.first { c in
            guard let b = Scultura.piatto(c).split(separator: " ").last.map(String.init), b.count > 2 else { return false }
            return w.contains { $0 == b || $0 == b + "s" || $0 + "s" == b }
        }
    }

    // MARK: orizzonte

    enum Riga: Hashable, Sendable { case si(Double), no; var riga: Double? { if case .si(let r) = self { return r }; return nil } }
    /// Dove il terreno smette di allontanarsi. Senza mappa: il salto di colore piu' netto da una riga all'altra. Se non si capisce, quello solito. `.no` = si capisce, ed e' fuori misura.
    static func orizzonte(_ p: Posto, _ v: Visto, _ d: Distanza?) -> Riga {
        guard p.tipo == .terra || p.tipo == .acqua || p.tipo == .stanza || p.tipo == .sottacqua else { return .si(Posto.orizzonteSolito) }
        if p.inglese == acquaAperta { return .si(Posto.orizzonteSolito) }
        if let d, let r = riga(d.grigi, d.w, d.h) { return Posto.orizzonti.contains(r) ? .si(r) : .no }
        return .si(salto(v, da: p.tipo == .stanza ? 0.4 : 0.2) ?? Posto.orizzonteSolito)
    }
    /// Si sale dal fondo: finche' la meta' lontana di ogni riga si allontana e' terreno, dove resta uguale comincia lo sfondo.
    static func riga(_ g: [UInt8], _ w: Int, _ h: Int) -> Double? {
        guard w > 4, h > 20, g.count == w * h else { return nil }
        // il quarto piu' lontano di ogni riga: un albero o un muro vicino non sposta l'orizzonte
        let r = (0..<h).map { y in Double(g[(y * w)..<((y + 1) * w)].sorted()[w / 4]) }
        let giu = r[(h * 9 / 10)...].reduce(0, +) / Double(h - h * 9 / 10), su = r.min() ?? 0
        guard giu - su > 40 else { return nil }          // in basso non c'e' niente di vicino: non e' un terreno
        let soglia = su + 0.05 * (giu - su)
        guard let y = r.indices.reversed().first(where: { r[$0] <= soglia }) else { return nil }
        return Double(y) / Double(h)
    }
    /// La riga dove i colori cambiano di netto per tutta la larghezza: conta il salto della colonna di mezzo, cosi' un albero o una nuvola non bastano. Nelle stanze si parte da sotto il soffitto. E' un ripiego: su 24 fondali veri un temporale lo legge sulla nuvola.
    static func salto(_ v: Visto, da: Double) -> Double? {
        let W = Visto.w, H = Visto.h
        guard v.rgb.count == W * H * 3 else { return nil }
        func salta(_ x: Int, _ y: Int) -> Double {
            var s = 0.0
            for k in 0..<3 {
                func c(_ r: Int) -> Double { Double(v.rgb[(r * W + x) * 3 + k]) }
                s += abs(c(y - 2) + c(y - 1) - c(y) - c(y + 1)) / 510
            }
            return s
        }
        let righe = Int(da * Double(H))...Int(0.7 * Double(H))
        let s = righe.map { y in (y: y, d: (0..<W).map { salta($0, y) }.sorted()[W / 2]) }
        guard let m = s.max(by: { $0.d < $1.d }), m.d > 0.18 else { return nil }
        return Double(m.y) / Double(H)
    }
}

// MARK: - quale posto

extension Giro {
    static let postiSystem = "Scegli i posti dove si gira un video che spiega. Rispondi solo con le righe chieste."
    static let posti = ParametriAI(tetto: 420, temperatura: 0)
    /// Un modello piccolo copia la forma da una riga gia' piena. Se copia anche il posto, si vede e non vale.
    private static let esempio = "wooden attic with round windows"
    static func postiPrompt(_ domanda: String, _ s: Scena) -> String {
        "Un video spiega: \"\(domanda)\"\nE' diviso in \(s.atti.count) pezzi:\n" + s.atti.map { a in "\(a.id): " + a.frasi.map(\.testo).joined(separator: " ") }.joined(separator: "\n") + """


        Dove si gira ogni pezzo? Scegli un posto vero, grande e vuoto, dove quella cosa si trova o si usa davvero. Pezzi vicini stanno nello stesso posto: in tutto al massimo 3 posti diversi.
        Scrivi una riga per pezzo, con sei campi, come in questo esempio di un altro video:
        A1 | stanza | giorno | legno | \(esempio) | una soffitta di legno
        COSA: treno a vapore = steam train

        Campo 2, che posto e': terra (all'aperto), acqua (sul mare), sottacqua, cielo, stanza, cosmo (fra le stelle), dentro (dentro un corpo vivo).
        Campo 3: giorno, tramonto, notte.
        Campo 4, il suolo: sabbia, erba, roccia, neve, terriccio, asfalto, legno, piastrelle, acqua, nessuna.
        Campo 5: il posto descritto in inglese, da 3 a 6 parole, senza la cosa spiegata e senza persone.
        Campo 6: lo stesso posto in italiano.
        In fondo una riga COSA: la cosa spiegata in italiano = la stessa in inglese.
        """
    }

    /// Dal testo del modello ai posti. Riga che manca o storta: le parole delle frasi; se non dicono niente, una stanza. Vuoto o senza senso = tutto dal codice.
    /// `cose`: i nomi inglesi delle figure gia' disegnate.
    static func leggiPosti(_ raw: String, _ s: Scena, domanda: String, cose: [String]) -> (posti: PostiVideo, cosa: [String], scritti: Int) {
        var righe: [String: [String]] = [:], cosa = cose
        for l in raw.split(whereSeparator: \.isNewline) {
            let t = l.trimmingCharacters(in: CharacterSet(charactersIn: " *-`")).replacingOccurrences(of: "**", with: "")
            if let r = t.range(of: #"^COSA\s*:\s*"#, options: [.regularExpression, .caseInsensitive]) {
                let x = String(t[r.upperBound...]), c = parole(x.components(separatedBy: "=").last ?? "", 4)
                // ricopiata dall'esempio, in italiano o lunga come una frase: non e' un nome
                if !c.isEmpty, c != "steam train", c.split(separator: " ").count <= 3, !inItaliano(c), Scultura.piatto(c) != Scultura.piatto(domanda) { cosa.append(c) }
                continue
            }
            let c = t.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " *.\"")) }
            guard c.count >= 3, let n = c[0].range(of: #"\d+"#, options: .regularExpression).flatMap({ Int(c[0][$0]) }), (1...s.atti.count).contains(n), righe["A\(n)"] == nil else { continue }
            righe["A\(n)"] = Array(c.dropFirst())
        }
        // il posto di tutto il video, per i pezzi che non dicono dove sono
        let tutto = postoDetto(domanda + " " + s.atti.flatMap(\.frasi).map(\.testo).joined(separator: " "))?.posto
        var scritti = 0, scelti: [Posto?] = []
        for a in s.atti {
            // i campi si riconoscono da quello che dicono, non dall'ordine: un modello piccolo li scambia
            var tipo: Posto.Tipo?, ora: Posto.Ora?, materia: Posto.Materia?, testi: [String] = []
            for c in righe[a.id] ?? [] where !c.isEmpty {
                let k = ScriptParser.fold(c)
                if tipo == nil, let x = k == "cosmo" ? .spazio : Posto.Tipo(rawValue: k) { tipo = x } else if ora == nil, let x = Posto.Ora(rawValue: k) { ora = x } else if materia == nil, let x = Posto.Materia(rawValue: k) { materia = x } else { testi.append(c) }
            }
            // "acqua | giorno | sabbia": il primo nome d'acqua e' il posto. "stanza" senza altro va bene, una riga senza posto no
            // la riga dell'esempio ricopiata intera non e' una scelta
            if testi.contains(where: { parole($0, 7) == esempio }) { tipo = nil }
            // "aria", "metallo": un suolo che non c'e' non e' il nome del posto
            if testi.contains(where: { $0.contains(" ") }) { testi.removeAll { !$0.contains(" ") } }
            guard let tipo else {
                let d = postoDetto(a.frasi.map(\.testo).joined(separator: " "), ora: ora)
                scelti.append(d.flatMap { $0.voti > 1 ? $0.posto : nil }); continue
            }
            scritti += 1
            let primo = testi.first ?? "", straniero = !inItaliano(primo)
            // "terra | acqua | frozen lake": un suolo che all'aperto non c'e' farebbe disegnare un prato. Lo dice il nome del posto
            if tipo == .terra, materia == nil || materia == .acqua || materia == .nessuna, straniero { materia = suolo(primo) ?? materia }
            let grezzo = straniero ? parole(primo, 7) : "", en = tipo == .dentro ? grezzo : senza(grezzo, cosa), base = Posto.nomeInglese(tipo, Posto.materia(tipo, materia))
            // il tipo dice mare e il nome dice spiaggia: chi disegna leggerebbe la spiaggia. Il tipo e' una parola sola fra sette ed e' la scelta; il nome che lo contraddice va via, in tutte e due le lingue
            let contrario = contraddice(grezzo, tipo)
            let vale = !contrario && en.split(separator: " ").count >= 2 && !FiguraGenerata.vietata(en) && !inventato(en) && en != esempio
            scelti.append(Posto(tipo, ora ?? .giorno, materia, dice: contrario ? "" : testi.count > 1 ? senzaCon(italiano(testi[1]), en, grezzo) : !straniero ? italiano(primo) : "", inglese: vale ? en : base))
        }
        // chi non dice dove sta va dal vicino, se quello l'ha scelto il modello; se no nel posto del video
        let voluti = scelti.indices.map { i in scelti[i] ?? (scritti > 0 ? scelti[..<i].last { $0 != nil } ?? scelti[i...].first { $0 != nil } : nil).flatMap { $0 } ?? tutto ?? Posto(.stanza) }
        return (raccogli(immersi(voluti, s.atti.map { $0.frasi.map(\.testo).joined(separator: ". ") }), s.atti.map(\.id)), cosa, scritti)
    }
    /// Di che posto parla un nome inglese: la parola principale, l'ultima prima di "with", "near"... "Sandy beach with clear water" e' una spiaggia.
    static func contraddice(_ en: String, _ t: Posto.Tipo) -> Bool {
        let capo = en.replacingOccurrences(of: #" (?:with|near|by|at|under|in|on|of|and|from|seen|during|beside|behind|along)\b.*$"#, with: "", options: .regularExpression)
        func c(_ s: String, _ re: String) -> Bool { s.range(of: "\\b(?:" + re + ")", options: .regularExpression) != nil }
        let riva = c(capo, #"(?:beach|shore|shoreline|seashore|coast|coastline|desert|dunes?|forest|meadow|field|quarry|road|street|city|village|hills?|mountains?|valley|canyon|garden|island)$"#), mare = c(capo, #"(?:sea|ocean|seabed|seafloor|reef)$"#)
        switch t {
        case .acqua: return riva || c(capo, "(?:seabed|seafloor)$") || c(en, "underwater")
        case .sottacqua: return c(capo, "(?:beach|shore|shoreline|coast|coastline|desert|meadow|road|street|city|village|quarry)$") && !c(en, "underwater|submerged|undersea|sunken")
        case .terra: return mare && !c(en, "frozen|dry|ice|icy")
        case .stanza: return riva || mare
        case .cielo, .spazio, .dentro: return false
        }
    }
    /// Chi e' sott'acqua ci resta finche' la voce non dice che si torna su, o non parla di quello che sta in superficie: se no la cosa salta fuori dal mare e poi ci ritorna senza che nessuno l'abbia detto.
    static func immersi(_ P: [Posto], _ testi: [String]) -> [Posto] {
        var P = P
        for i in P.indices.dropFirst() where P[i].tipo == .acqua && P[i - 1].tipo == .sottacqua {
            let t = ScriptParser.fold(testi[i]).replacingOccurrences(of: #"(?:sotto|dentro) (?:la |le |il )?\w+"#, with: " ", options: .regularExpression)
            let su = t.range(of: #"\b(?:ri?emer\w+|emer[gs]\w+|superfici\w*|a galla|galleggi\w+|risal\w+|torna(?:no)? su|sale|salgono|cielo|sole|vento|venti|onda|onde|riva|rive|spiagg\w+|cost[ae]|port[oi]|isol[ae]|nav[ei]|barc(?:a|he)|vel[ae]|mare[ae]|pioggi\w+|nuvol[ae]|gabbian[oi]|evapor\w+)\b"#, options: .regularExpression) != nil
            if !su { P[i] = P[i - 1] }
        }
        return P
    }
    /// Il suolo che un nome inglese dice da solo.
    static func suolo(_ en: String) -> Posto.Materia? {
        let T: [(Posto.Materia, String)] = [(.neve, "frozen|ice|icy|snowy?|glaciers?|arctic|polar"), (.sabbia, "sand|sandy|deserts?|dunes?|beach|riverbank"), (.roccia, "rocky?|rocks|quarry|canyon|cliffs?|volcan\\w+|cave|mountains?"), (.asfalto, "roads?|streets?|city|asphalt|highway|airport"), (.terriccio, "soil|mud|muddy|forest|woods?"), (.erba, "grass|grassy|meadow|fields?|garden")]
        return T.first { en.range(of: "\\b(?:\($0.1))\\b", options: [.regularExpression, .caseInsensitive]) != nil }?.0
    }
    private static func inItaliano(_ t: String) -> Bool { t.range(of: #"\b(?:un[oa]?|il|lo|la|gli|di|d[ae]l(?:l[aoe])?|dei|degli|con|[sn][ue]l(?:l[aoe])?|sui|nei|all[aoe]|che|perch[eé])\b"#, options: [.regularExpression, .caseInsensitive]) != nil }
    /// "una cucina con frigorifero": se in inglese il pezzo col "with" e' andato via, va via anche qui.
    private static func senzaCon(_ it: String, _ en: String, _ prima: String) -> String {
        guard prima.contains(" with "), !en.contains(" with "), let c = it.range(of: " con ") else { return it }
        return String(it[..<c.lowerBound])
    }
    /// Solo lettere, al massimo tante parole. Le maiuscole vanno via: un nome proprio non serve a chi disegna.
    private static func parole(_ t: String, _ quante: Int) -> String {
        let u = t.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased().replacingOccurrences(of: #"[^a-z' -]+"#, with: " ", options: .regularExpression)
        return u.split(separator: " ").prefix(quante).joined(separator: " ").replacingOccurrences(of: #"^(?:an?|the)\s+"#, with: "", options: .regularExpression)
    }
    private static func italiano(_ t: String) -> String {
        let u = t.replacingOccurrences(of: #"[^\p{L}' ,’-]+"#, with: " ", options: .regularExpression).split(separator: " ").prefix(10).joined(separator: " ")
        return FiguraGenerata.vietata(u) ? "" : String(u.prefix(80)).trimmingCharacters(in: CharacterSet(charactersIn: " ,'-"))
    }
    /// Il modello ha ricopiato il modulo invece di riempirlo, o ha lasciato parole che fanno comparire scritte.
    private static func inventato(_ en: String) -> Bool { en.range(of: #"\b(?:posto|inglese|parole|tipo|suolo|text|letters?|words?|signs?|labels?|poster|screens?|book|books)\b"#, options: .regularExpression) != nil }
    /// Quello che riempie il primo piano, che deve restare libero.
    private static let ingombri = ["boat", "ship", "car", "truck", "vehicle", "sled", "airplane", "animal", "machine", "robot", "statue"]
    /// "pyramid construction site" -> "construction site": la cosa spiegata non deve stare due volte nel quadro.
    static func senza(_ en: String, _ cosa: [String]) -> String {
        // il pezzo "with a ..." si porta via intero
        let cosa = cosa + ingombri
        let vuote: Set = ["with", "of", "a", "an", "the", "in", "on", "at", "near", "next", "to", "and", "under", "inside", "from", "by", "around", "behind"]
        var w = en.split(separator: " ").map(String.init).filter { Fondali.nomina($0, cosa) == nil }
        // dopo "with" resta solo quello che fa parte di un paesaggio o di una stanza: "with fridge", "with wooden sleds" riempirebbero il primo piano
        if let d = en.range(of: " with ").map({ String(en[$0.upperBound...]) }), !Fondali.delPaesaggio(d), let k = w.firstIndex(of: "with") { w.removeSubrange(k...) }
        if let d = w.firstIndex(of: "with"), w.count > d + 1, vuote.contains(w[d + 1]) { w.remove(at: d + 1) }      // "with and sand" -> "with sand"
        while let f = w.last, vuote.contains(f) { w.removeLast() }
        while let f = w.first, vuote.contains(f) { w.removeFirst() }
        return w.joined(separator: " ")
    }

    /// Le parole che dicono dove si e', per qualsiasi argomento. Conta chi ne ha di piu'; nil = le frasi non lo dicono. Fuori quelle con due sensi: spazio, campo, costa, terra, sole, corrente.
    static func postoDetto(_ testo: String, ora: Posto.Ora? = nil) -> (posto: Posto, voti: Int)? {
        let w = Set(ScriptParser.words(ScriptParser.fold(testo)))
        func quante(_ e: String) -> Int { e.split(separator: " ").filter { w.contains(String($0)) }.count }
        let luoghi: [(Posto.Tipo, Posto.Materia?, String)] = [
            (.sottacqua, nil, "sottomarino sottomarini fondale fondali abisso abissi subacqueo subacquea sommerso sommersi immersione corallo coralli pesce pesci balena balene squalo squali polpo polpi"),
            (.acqua, nil, "mare mari oceano oceani nave navi barca barche lago fiume marea maree galleggia"),
            (.spazio, nil, "pianeta pianeti stella stelle galassia galassie orbita orbite satellite satelliti luna universo astronauta astronauti asteroide cometa razzo marte giove saturno"),
            (.cielo, nil, "cielo nuvola nuvole aereo aerei volo quota atmosfera tempesta temporale fulmine tuono grandine pioggia"),
            (.dentro, nil, "cellula cellule sangue cuore cervello stomaco polmoni polmone vene arterie neurone neuroni batterio batteri virus molecola molecole atomo atomi elettroni proteine muscolo muscoli intestino dna"),
            (.terra, .sabbia, "deserto sabbia dune piramide piramidi spiaggia cammello oasi"),
            (.terra, .neve, "neve ghiacciaio ghiacciai polo antartide artico valanga pinguino pinguini iceberg"),
            (.terra, .roccia, "montagna montagne vulcano vulcani roccia rocce lava magma cava miniera canyon terremoto terremoti"),
            (.terra, .terriccio, "bosco foresta alberi radici terreno fungo funghi"),
            (.terra, .erba, "prato erba fiore fiori ape api nettare giardino pianta piante foglia foglie farfalla farfalle"),
            (.terra, .asfalto, "strada strade auto automobile citta traffico ponte grattacielo palazzo treno ferrovia semaforo"),
            (.stanza, .piastrelle, "cucina frigorifero frigo forno pane pentola lavatrice bagno laboratorio ospedale microonde"),
            (.stanza, .legno, "casa stanza camera router wifi telefono computer schermo televisore lampadina scuola ufficio lampada")]
        let v = luoghi.enumerated().map { (i: $0.offset, n: quante($0.element.2)) }.max { ($0.n, $1.i) < ($1.n, $0.i) }!
        guard v.n > 0 else { return nil }
        let l = luoghi[v.i], o: Posto.Ora = ora ?? (quante("notte notturno buio luna") > 0 ? .notte : quante("tramonto sera alba") > 0 ? .tramonto : .giorno)
        return (Posto(l.0, o, l.1, inglese: Posto.nomeInglese(l.0, Posto.materia(l.0, l.1))), v.n)
    }

    /// Al massimo tre posti diversi: chi si somiglia sta insieme, si comincia e si finisce nello stesso, e chi avanza va in quello del vicino.
    static func raccogli(_ voluti: [Posto], _ atti: [String]) -> PostiVideo {
        guard !voluti.isEmpty, voluti.count == atti.count else { return .init(voci: [:], atti: [:]) }
        func nomi(_ p: Posto) -> Set<String> { Set((p.inglese ?? "").split(separator: " ").map(String.init).filter { $0.count > 3 }) }
        func uguali(_ a: Posto, _ b: Posto) -> Bool {
            guard a.tipo == b.tipo else { return false }
            if a.tipo == .cielo || a.tipo == .spazio || a.tipo == .acqua || a.tipo == .sottacqua { return true }      // un mare solo per video, un cielo solo
            let x = nomi(a), y = nomi(b), c = x.intersection(y).count
            return x.isEmpty || y.isEmpty || 2 * c >= min(x.count, y.count) || a.materia == b.materia && a.tipo == .terra && c > 0
        }
        var diversi: [Posto] = [], q: [Int] = []
        for p in voluti { if let k = diversi.firstIndex(where: { uguali($0, p) }) { q.append(k) } else { q.append(diversi.count); diversi.append(p) } }
        // si comincia e si finisce dove la cosa sta di piu', se ci sta per piu' di meta' del video
        let volte = { (k: Int) in q.filter { $0 == k }.count }, casa = Set(q).max { (volte($0), $1) < (volte($1), $0) }!
        if q.count >= 3, 2 * volte(casa) > q.count, volte(q[0]) < volte(casa) { let k = q[0]; for i in q.indices { if q[i] == k { q[i] = casa } else { break } } }
        if q.count >= 3 { q[q.count - 1] = q[0] }
        while Set(q).count > Posto.massimo {
            // il meno usato, mai il primo; a pari merito l'ultimo arrivato
            let via = Set(q).filter { $0 != q[0] }.min { a, b in let (x, y) = (q.filter { $0 == a }.count, q.filter { $0 == b }.count); return x != y ? x < y : a > b }!
            for i in q.indices where q[i] == via { q[i] = q[i - 1] }
        }
        var voci: [String: Posto] = [:], nome: [Int: String] = [:], A: [String: String] = [:]
        for (i, k) in q.enumerated() { if nome[k] == nil { nome[k] = "P\(nome.count + 1)"; voci[nome[k]!] = diversi[k] }; A[atti[i]] = nome[k]! }
        return .init(voci: voci, atti: A)
    }

    /// Due cose che un modello piccolo non accorda. Una cosa del catalogo che sta sopra il mare o la terra non resta appesa in un cielo vuoto: il posto e' quello che dice la sua scheda. E se le frasi parlano di temporali, il tempo e' da temporale, non sereno.
    static func accorda(_ p: PostiVideo, detto: String, catalogo: [String]) -> PostiVideo {
        var p = p
        let sotto = catalogo.compactMap { postoDetto($0)?.posto }.first { $0.tipo == .acqua || $0.tipo == .terra }
        let w = Set(ScriptParser.words(ScriptParser.fold(detto))), brutto = !w.isDisjoint(with: ["fulmine", "fulmini", "tuono", "tuoni", "temporale", "temporali", "tempesta", "tempeste", "uragano", "uragani", "grandine"])
        for (n, v) in p.voci {
            var q = v
            if q.tipo == .cielo, let s = sotto, !p.voci.values.contains(where: { $0.tipo == s.tipo }) { q = Posto(s.tipo, v.ora, s.materia, inglese: s.inglese) }
            if brutto, [.cielo, .acqua, .terra].contains(q.tipo), let e = q.inglese, !e.contains("storm") {
                let r = e.split(separator: " ").filter { !["clear", "calm", "blue", "bright", "sunny", "cloudless"].contains($0) }.joined(separator: " ")
                q.inglese = String("stormy \(r)".prefix(90)); if q.materia != .neve { q.dice = String((q.dice.replacingOccurrences(of: #"\s*\b(?:azzurro|sereno|limpido|calmo)\b"#, with: "", options: .regularExpression) + " col temporale").prefix(90)) }
            }
            p.voci[n] = q
        }
        return p
    }

    /// Il passo intero: scelta (una domanda), salvataggio, disegno, salvataggio. Chi li ha gia' non li rifa'. Lancia solo se il lavoro e' stato fermato.
    func conPosti(_ l: Lavoro, _ F: Fondali, salva: @Sendable (Lavoro) async throws -> Void = { _ in }) async throws -> Lavoro {
        guard let s = l.scena else { return l }
        var x = l
        // le figure disegnate sanno il loro nome inglese; la cosa spiegata la dice il modello
        var cosa = l.creatiUsati.filter(\.cosa).compactMap(\.inglese)
        if x.posti == nil {
            var raw = ""
            do { raw = try await chiedi("Scenografo", Self.postiSystem, Self.postiPrompt(l.domanda, s), Self.posti) } catch {
                if error is CancellationError || Task.isCancelled { throw CancellationError() }
                await log("Scenografo", "il modello non ha scelto i posti (\(error.localizedDescription)): li prendo dalle frasi")
            }
            let r = Self.leggiPosti(raw, s, domanda: l.domanda, cose: cosa)
            let suoi = s.soggetti.values.map(\.costruttore).compactMap { catalogo.costruttori[$0]?.dice }
            x.posti = Self.accorda(r.posti, detto: l.domanda + " " + s.atti.flatMap(\.frasi).map(\.testo).joined(separator: " "), catalogo: suoi); cosa = r.cosa
            if r.scritti < s.atti.count, !raw.isEmpty { await log("Scenografo", "\(s.atti.count - r.scritti) posti su \(s.atti.count) non si leggevano: li prendo dalle frasi") }
            await log("Scenografo", s.atti.map { a in "\(a.id): \(x.posti?.atti[a.id].flatMap { x.posti?.voci[$0]?.dice } ?? "?")" }.joined(separator: "; "))
            x.scena = s.con(x.posti)
            try await salva(x)
        }
        if let p = x.posti {
            x.posti = try await F.riempi(p, cosa: cosa, seme: UInt64(abs(l.seme)) &+ 41)
            x.scena = s.con(x.posti)
            if x.posti != p { try await salva(x) }
        }
        return x
    }
}
