import Foundation

/// Una ricetta: come sono fatti i video riusciti, per tipo di domanda (Resources/Esempi/ricette.json). Solo inquadrature e ritmo: mai parole, fatti o soggetti di un esempio.
struct RicettaVideo: Codable, Hashable, Sendable {
    var id: String, nome: String, perche: String
    /// Come comincia la domanda.
    var domande: [String]
    /// Piani dell'oggetto vero in apertura e in chiusura, e del secondo sguardo nelle frasi lunghe: vale il primo che il soggetto sa fare.
    var apertura: [String], chiusura: [String], dettaglio: [String]
    var camera: [String]
    /// Se di questo tipo non ci sono esempi, valgono quelli di quest'altra ricetta.
    var vicina: String? = nil
    /// Secondi oltre i quali una sola immagine e' troppo ferma.
    var fermaAlMassimo: Double
    /// Solo se la persona ha detto "come quello": anche luce e colore dell'esempio.
    var aspetto: Scena.Aspetto? = nil

    func adatta(_ domanda: String) -> Bool {
        let q = domanda.lowercased().replacingOccurrences(of: "\u{2019}", with: "'").replacingOccurrences(of: "perche'", with: "perche").trimmingCharacters(in: .whitespacesAndNewlines)
        return domande.contains { q.range(of: $0, options: .regularExpression) != nil }
    }
}

/// Un video fatto bene: la scena si ridisegna sul telefono, quindi pesa pochi KB. `mio` = l'ha tenuto la persona.
struct EsempioVideo: Codable, Hashable, Identifiable, Sendable {
    var id: String, titolo: String, perche: String
    /// Come lo chiama la persona: "quello del finestrino".
    var nomi: [String]
    var ricetta: String?
    var fonti: [String]
    var mio: Bool? = nil
}

struct RicettarioVideo: Sendable {
    struct Voce: Sendable { var esempio: EsempioVideo, scena: Scena, tempi: TempiScena? }
    var ricette: [RicettaVideo] = [], esempi: [Voce] = []

    static func leggiRicette(_ d: Data) -> [RicettaVideo] { (try? JSONDecoder().decode([RicettaVideo].self, from: d)) ?? [] }
    func tipo(_ domanda: String) -> RicettaVideo? { ricette.first { $0.adatta(domanda) } }

    /// nil = nessuna ricetta calza: il video resta com'e'. `scelto`: l'esempio indicato dalla persona, che vale anche se la domanda e' di un altro tipo.
    func per(_ domanda: String, scena: Scena, scelto: String? = nil) -> (ricetta: RicettaVideo, esempio: String?)? {
        if let id = scelto, let v = esempi.first(where: { $0.esempio.id == id }), let base = ricette.first(where: { $0.id == v.esempio.ricetta }) ?? tipo(v.scena.domanda) ?? ricette.last {
            var r = Self.da(v, base); r.aspetto = v.scena.aspetto
            return (r, id)
        }
        guard let r = tipo(domanda) else { return nil }
        var vicini = esempi.filter { $0.esempio.ricetta == r.id }
        if vicini.isEmpty, let v = r.vicina { vicini = esempi.filter { $0.esempio.ricetta == v } }
        guard !vicini.isEmpty else { return (r, nil) }
        // fatto delle stesse cose (oggetti veri o schemi), poi quello tenuto dalla persona; a pari merito il seme, cosi' i video non si somigliano tutti
        let fatto = Self.schemi(scena)
        let ordine = vicini.sorted { abs(Self.schemi($0.scena) - fatto) - ($0.esempio.mio == true ? 0.2 : 0) < abs(Self.schemi($1.scena) - fatto) - ($1.esempio.mio == true ? 0.2 : 0) }
        let primi = ordine.filter { abs(abs(Self.schemi($0.scena) - fatto) - abs(Self.schemi(ordine[0].scena) - fatto)) < 0.25 }
        let v = primi[abs(scena.seme) % primi.count]
        return (Self.da(v, r), v.esempio.id)
    }
    /// Quanta parte delle figure e' uno schema.
    static func schemi(_ s: Scena) -> Double { let m = s.immagini; return Double(m.filter { SchemaVideo.suo($0.parte) }.count) / Double(max(1, m.count)) }

    /// La ricetta del tipo, con camera, piani e ritmo di quel video.
    static func da(_ v: Voce, _ base: RicettaVideo) -> RicettaVideo {
        var r = base
        let m = v.scena.immagini
        if let a = m.first?.vista.piano, a != "medio" { r.apertura = [a] + base.apertura.filter { $0 != a } }
        if let z = m.last?.vista.piano, ["intero", "panorama"].contains(z) { r.chiusura = [z] + base.chiusura.filter { $0 != z } }
        let mosse = m.dropFirst().dropLast().filter { $0.taglio != "no" && !SchemaVideo.suo($0.parte) }.compactMap(\.vista.mossa).filter { ["entra", "gira", "esce"].contains($0) }
        if mosse.count >= 4, Set(mosse).count > 1 { r.camera = Array(mosse.prefix(8)) }
        let durata = v.tempi?.durata ?? TempiScena.stima(v.scena).durata
        if !m.isEmpty { r.fermaAlMassimo = min(3.6, max(2.8, durata / Double(m.count) + 0.6)) }
        return r
    }
}

extension Compilatore {
    /// Applica la ricetta a una scena gia' scritta e controllata. Cambia solo inquadrature e stacchi: testo, fatti ed eventi che spiegano restano quelli.
    /// Ogni passo vale solo se la scena passa ancora gli stessi controlli.
    func conRicetta(_ s0: Scena, _ r: RicettaVideo) -> (scena: Scena, passi: [String]) {
        var s = s0, passi: [String] = []
        let spiegava = ControlloScena.nonSpiega(s0, catalogo) == nil
        func prova(_ nome: String, _ fai: (inout Scena) -> Bool) {
            var x = s
            guard fai(&x) else { return }
            x.rinumera()
            for a in x.atti.indices { for f in x.atti[a].frasi.indices where x.atti[a].frasi[f].immagini.map(\.parola) != s.atti[a].frasi[f].immagini.map(\.parola) {
                x.atti[a].frasi[f].sottotitoli = []; x.atti[a].frasi[f].sottotitoli = RigheSchermo.fai(x.atti[a].frasi[f])
            } }
            guard case .success(let y) = verificata(x), !spiegava || ControlloScena.nonSpiega(y, catalogo) == nil else { return }
            s = y; passi.append(nome)
        }
        func sog(_ m: Scena.Immagine) -> (nome: String, parte: String, s: Scena.Soggetto, c: Catalogo.Costruttore)? {
            let n = String(m.parte.prefix { $0 != "." })
            guard !SchemaVideo.suo(m.parte), let x = s0.soggetti[n], let c = catalogo.costruttori[x.costruttore] else { return nil }
            return (n, String(m.parte.dropFirst(n.count + 1)), x, c)
        }
        func piano(_ voluti: [String], _ c: Catalogo.Costruttore) -> String? { voluti.first { c.piani.contains($0) } }
        func soloCamera(_ m: Scena.Immagine) -> Bool { catalogo.eventi[m.evento]?.tipo == "camera" }
        func sa(_ x: Scena.Soggetto, _ p: String, _ e: String) -> Bool { catalogo.parte(x, p)?.eventi[e] != nil }
        func ultima(_ x: Scena) -> (a: Int, f: Int)? { x.atti.indices.last.flatMap { a in x.atti[a].frasi.indices.last.map { (a, $0) } } }

        // la cosa della domanda: quella con cui si apre, se no un soggetto vero nominato dalla domanda
        let veri = s0.immagini.compactMap(sog)
        let suoi = Set(catalogo.scelti(s0.domanda))
        let cosa = (veri.first { suoi.contains($0.s.costruttore) } ?? s0.immagini.first.flatMap(sog)).flatMap { x in catalogo.parte(x.s, "insieme") != nil ? x : nil }
        // di quella cosa, il pezzo con cui si e' aperto (il fulmine, non la nuvola)
        let pezzo = s0.immagini.first.flatMap(sog).flatMap { q in q.nome == cosa?.nome && sa(q.s, q.parte, "allontana") ? q.parte : nil } ?? "insieme"
        func intera(_ evento: String, parola: String, piano p: String, mossa: String, ambiente: String?) -> Scena.Immagine? {
            guard let cosa, sa(cosa.s, pezzo, evento) else { return nil }
            let dice = pezzo == "insieme" ? cosa.c.dice : catalogo.parte(cosa.s, pezzo).map { chiama($0, pezzo) } ?? cosa.c.dice, amb = catalogo.ambienti(cosa.s)
            let via = evento == "allontana", prima = dice + (via ? ", da vicino" : ", da lontano"), dopo = dice + (via ? ", da lontano" : ", da vicino")
            let luogo: String = ambiente.flatMap { amb.contains($0) ? $0 : nil } ?? amb.first ?? "vuoto"
            let v = Scena.Vista(piano: p, ambiente: luogo, lato: "tre_quarti", mossa: mossa)
            return Scena.Immagine(id: "I0", parola: parola, parte: cosa.nome + "." + pezzo, evento: evento, argomenti: [:], prima: String(prima.prefix(80)), dopo: String(dopo.prefix(80)), taglio: "frase", vista: v)
        }

        // apertura: la cosa vera e intera, la camera entra
        prova("apertura") { x in
            guard let m = x.atti.first?.frasi.first?.immagini.first else { return false }
            var n = m
            if let q = sog(m) {
                guard soloCamera(m), let p = piano(r.apertura, q.c), !["sezione", "esploso"].contains(m.vista.piano) else { return false }
                n.vista.piano = p; n.vista.mossa = "entra"
            } else if let cosa, let p = piano(r.apertura, cosa.c), let k = intera("avvicina", parola: m.parola, piano: p, mossa: "entra", ambiente: "luogo") { n = k; n.parola = m.parola } else { return false }
            if n == m { return false }
            x.atti[0].frasi[0].immagini[0] = n; return true
        }
        // chiusura: si torna alla cosa della domanda, che si allontana
        prova("chiusura") { x in
            guard let (a, f) = ultima(x), let m = x.atti[a].frasi[f].immagini.last, let cosa, let p = piano(r.chiusura, cosa.c) else { return false }
            let amb = x.immagini.first { $0.parte == cosa.nome + "." + pezzo }?.vista.ambiente
            if soloCamera(m), sog(m) != nil {
                guard let k = intera("allontana", parola: m.parola, piano: p, mossa: "esce", ambiente: amb) else { return false }
                x.atti[a].frasi[f].immagini[x.atti[a].frasi[f].immagini.count - 1] = k; return true
            }
            let g = x.atti[a].frasi[f]
            guard x.atti[a].immagini.count < 5, g.immagini.count < 3, let w = Self.dopo(g, m.parola, almeno: 1.7, resta: 0.7), let k = intera("allontana", parola: w, piano: p, mossa: "esce", ambiente: amb) else { return false }
            x.atti[a].frasi[f].immagini.append(k); return true
        }
        // ritmo: una frase lunga con una sola immagine ne prende una seconda, su un'altra cosa che la frase nomina; se non c'e', la stessa da piu' vicino
        let giro = Giro(catalogo: catalogo, controllo: controllo, chiedi: { _, _, _, _ in "" })
        let S = Array(s0.soggetti.filter { $0.value.costruttore != SoggettoCreato.chiaveSchema }.sorted { $0.key < $1.key }.map { (nome: $0.key, sog: $0.value) })
        for id in s0.frasi.map(\.id) {
            prova("ritmo \(id)") { x in
                guard let a = x.atti.firstIndex(where: { $0.frasi.contains { $0.id == id } }), let i = x.atti[a].frasi.firstIndex(where: { $0.id == id }) else { return false }
                let f = x.atti[a].frasi[i]
                guard f.immagini.count == 1, x.atti[a].immagini.count < 5, let m = f.immagini.first, let q = sog(m), Self.ferma(f, m.parola) > r.fermaAlMassimo else { return false }
                let w = ControlloScena.taglia(f.testo).map(ControlloScena.norma), qui = w.firstIndex(of: ControlloScena.norma(m.parola)) ?? 0
                var colori = Colori(futuri: []), note: [String] = []
                for o in giro.opzioni(f.testo, S, domanda: Set(S.map(\.nome))) where o.nome + "." + o.parte != m.parte && o.parte != "insieme" {
                    guard let k = w.firstIndex(of: ControlloScena.norma(o.parola)), k > qui, Self.dopo(f, m.parola, almeno: 1.4, resta: 0.6, proprio: o.parola) != nil, let c = s0.soggetti[o.nome].flatMap({ catalogo.costruttori[$0.costruttore] }) else { continue }
                    let y = semplice(o, frase: f.testo, S, dopo: nil, colori: &colori)
                    guard y.evento != "trasforma" else { continue }
                    var n = immagine(y, id: "I0", frase: f, prima: m, principale: o.nome, soggetti: s0.soggetti, schede: [], note: &note)
                    if !catalogo.spiega(evento: n.evento), let p = piano(r.dettaglio, c) { n.vista.piano = p }
                    x.atti[a].frasi[i].immagini.append(n); return true
                }
                guard let p = r.dettaglio.first(where: { $0 != m.vista.piano && $0 != "sezione" && q.c.piani.contains($0) }), sa(q.s, q.parte, "avvicina"), let k = Self.dopo(f, m.parola, almeno: 1.6, resta: 0.7) else { return false }
                var n = m
                let dice = q.parte == "insieme" ? q.c.dice : catalogo.parte(q.s, q.parte).map { chiama($0, q.parte) } ?? q.c.dice
                n.parola = k; n.evento = "avvicina"; n.argomenti = [:]; n.etichette = []; n.misura = nil; n.insieme = []; n.volta = 1; n.vista.piano = p; n.vista.mossa = "entra"
                n.prima = String("\(dice), da lontano".prefix(80)); n.dopo = String("\(dice), da vicino".prefix(80))
                x.atti[a].frasi[i].immagini.append(n); return true
            }
        }
        // camera: le mosse dell'esempio a turno, solo sulle cose vere, mai dove l'evento e' gia' la camera, sulla prima e sull'ultima
        prova("camera") { x in
            var k = 0, fatto = false
            let ids = x.immagini.map(\.id)
            for a in x.atti.indices { for f in x.atti[a].frasi.indices { for i in x.atti[a].frasi[f].immagini.indices {
                let m = x.atti[a].frasi[f].immagini[i]
                guard m.id != ids.first, m.id != ids.last, m.taglio != "no", sog(m) != nil, m.vista.mossa == "entra", !r.camera.isEmpty else { continue }
                let y = r.camera[k % r.camera.count]; k += 1
                if y != "entra", !soloCamera(m) { x.atti[a].frasi[f].immagini[i].vista.mossa = y; fatto = true }
            } } }
            return fatto
        }
        // niente nomi scritti sui pezzi: provati, senza un punto preciso a cui attaccarsi finiscono in mezzo al soggetto e lo coprono
        if let v = r.aspetto {
            prova("luce e colore") { x in
                var ammesse: Set<String> = []
                for m in x.immagini where m.vista.ambiente == "vuoto" { if let y = x.soggetti[String(m.parte.prefix { $0 != "." })] { ammesse.formUnion(catalogo.costruttori[y.costruttore]?.ambienti["vuoto"] ?? []) } }
                if catalogo.tinte[v.tinta]?.stato == "pronto" { x.aspetto.tinta = v.tinta }
                if ammesse.contains(v.luce), catalogo.luci[v.luce]?.stato == "pronto" { x.aspetto.luce = v.luce }
                return x.aspetto != s.aspetto
            }
        }
        s.struttura = Self.struttura(s)
        return (s, passi)
    }

    /// Secondi, stimati, dalla parola alla fine della frase.
    static func ferma(_ f: Scena.Frase, _ parola: String) -> Double {
        let t = TempiScena.stima("x", [f]).frasi[0], w = ControlloScena.norma(parola)
        return t.fine - (t.parole.first { ControlloScena.norma($0.testo) == w }?.da ?? t.inizio)
    }
    /// Una parola forte, unica nella frase, che viene abbastanza dopo e lascia il tempo di vedere. `proprio`: solo quella.
    static func dopo(_ f: Scena.Frase, _ parola: String, almeno: Double, resta: Double, proprio: String? = nil) -> String? {
        let t = TempiScena.stima("x", [f]).frasi[0], n = t.parole.map { ControlloScena.norma($0.testo) }
        let da = n.firstIndex(of: ControlloScena.norma(parola)).map { t.parole[$0].da } ?? t.inizio
        let buone = t.parole.indices.filter { i in t.parole[i].da - da >= almeno && t.fine - t.parole[i].da >= resta - 0.42 && n.filter { $0 == n[i] }.count == 1 && ParolaForte.buona(t.parole[i].testo) && (proprio == nil || n[i] == ControlloScena.norma(proprio!)) }
        // verso la meta' di quello che resta: cosi' le due immagini durano uguali
        let meta = da + (t.fine - da) / 2
        return buone.min { abs(t.parole[$0].da - meta) < abs(t.parole[$1].da - meta) }.map { t.parole[$0].testo.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;?!\"«»")) }
    }
}

extension Giro {
    /// Dopo le immagini: la ricetta che va bene per questa domanda. Nessuna = niente cambia.
    func conRicetta(_ l: inout Lavoro) async {
        guard let s = l.scena, let (r, e) = ricettario.per(l.domanda, scena: s, scelto: l.esempio) else { return }
        let c = catalogo.con(l.creati), k = ControlloScena(catalogo: c, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi)
        let (x, passi) = Compilatore(c, controllo: k, comeScritto: l.tuo == true).conRicetta(s, r)
        guard !passi.isEmpty else { return }
        l.scena = x; l.immaginiSemplici = con(c).immaginiSemplici(x, senza: l.senzaImmagine ?? [])
        await log("Regista", "ricetta \"\(r.nome)\"" + (e.map { ", come l'esempio \($0)" } ?? "") + ": " + passi.joined(separator: ", "))
    }
}
