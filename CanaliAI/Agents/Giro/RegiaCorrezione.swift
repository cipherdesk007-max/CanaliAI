import Foundation

// Avvicina una scena finita alla regia del finestrino usando solo quello che la scena ha gia': le sue figure, le loro parti, i loro piani.
// Cambia distanza, indica la parte di cui si parla, finisce dove era cominciata. Mai un movimento nuovo e mai un'immagine in piu': gli stacchi aggiunti alzavano il voto, ma nei fotogrammi erano di nuovo la stessa cosa (provati e tolti il 29/12).
// Le frasi e gli eventi che c'erano restano tutti. Una correzione resta solo se il voto sale e la scena passa gli stessi controlli di prima.
extension Giro {
    /// Lo stesso posto di `ultimaMano`, subito dopo. Solo per i video in italiano.
    func comeFinestrino(_ l: inout Lavoro) async {
        guard let s = l.scena, s.lingua == "it" else { return }
        let g = con(catalogo.con(l.creati)), comp = Compilatore(g.catalogo, controllo: g.controllo, comeScritto: l.tuo == true), (x, a, b) = g.regia(s, comp)
        guard x != s else { return }
        l.scena = x
        await log("Art director", "regia da \(Int(a.voto.rounded())) a \(Int(b.voto.rounded())) su 100" + (b.passa ? "" : "; resta: " + b.difetti(x).joined(separator: "; ")))
    }

    /// La scena migliore e i due voti. Un passo per volta: fra tutte le correzioni possibili quella che alza di piu' il voto, finche' ce n'e' una.
    func regia(_ s0: Scena, _ comp: Compilatore) -> (scena: Scena, prima: RegiaFinestrino, dopo: RegiaFinestrino) {
        let C = comp.catalogo.con(s0.creati), te = TempiScena.stima(s0), r0 = RegiaFinestrino.misura(s0, tempi: te, C)
        var s = s0, r = r0, bocciate = Set<Int>()
        for _ in 0..<Self.passiRegia {
            let m = MossaRegia(s: s, te: te, cat: C), ora = m.piani
            let prove = m.tutte().compactMap { p -> (Scena, RegiaFinestrino, Double)? in
                guard !bocciate.contains(p.scena.hashValue), m.regge(p.scena, da: ora) else { return nil }
                let v = RegiaFinestrino.misura(p.scena, tempi: te, C)
                // non si guadagna da una parte perdendo dall'altra: dove succede qualcosa deve continuare a succedere, e non nascono doppioni
                guard v.voto >= r.voto + 0.2, v.ferme.count <= r.ferme.count, v.uguali.count <= r.uguali.count else { return nil }
                return (p.scena, v, v.voto + p.gusto)
            }.sorted { $0.2 > $1.2 }
            var presa = false
            for (x, v, _) in prove.prefix(6) {
                var n = x
                n.rinumera()
                guard case .success(let y) = comp.verificata(n) else { bocciate.insert(x.hashValue); continue }
                (s, r, presa) = (y, v, true); break
            }
            if !presa { break }
        }
        return (s, r0, r)
    }
    static let passiRegia = 24
}

/// Le correzioni possibili su una scena. Ognuna e' una scena intera, ancora da misurare e da controllare.
private struct MossaRegia {
    let s: Scena, te: TempiScena, cat: Catalogo
    let piani: [PianoVideo]
    /// Un piano nuovo resta sullo schermo almeno cosi': la voce vera va piu' svelta della stima.
    static let minimo = 1.3
    struct Prova { var scena: Scena, gusto: Double }

    init(s: Scena, te: TempiScena, cat: Catalogo) {
        (self.s, self.te, self.cat) = (s, te, cat)
        piani = PianoVideo.conta(s, te, cat)
    }

    func tutte() -> [Prova] { distanze() + indica() + chiudi() + tinte() }

    // MARK: che cosa non si puo' rompere

    /// Ogni evento ha ancora il tempo di succedere, e nessuno stacco e' un lampo.
    func regge(_ x: Scena, da prima: [PianoVideo]) -> Bool {
        let ritmo = PianoVideo.passo(x), P = PianoVideo.conta(x, te, cat)
        func spazi(_ P: [PianoVideo]) -> [String: Double] {
            var out: [String: Double] = [:]
            for p in P { for (i, m) in p.immagini.enumerated() where cat.eventi[m.evento]?.tipo == "stato" { out[m.id] = (i + 1 < p.partenze.count ? p.partenze[i + 1] : p.a) - p.partenze[i] } }
            return out
        }
        let a = spazi(prima), b = spazi(P)
        for (id, q) in a { guard let m = x.immagini.first(where: { $0.id == id }), let d = b[id], d >= min(q, m.durata ?? PianoVideo.durata(m.evento, ritmo, cat).solita) - 0.04 else { return false } }
        let corti = Set(prima.filter { $0.dura < Self.minimo }.map { $0.immagini[0].id })
        guard P.allSatisfy({ $0.dura >= Self.minimo || corti.contains($0.immagini[0].id) && $0.dura >= PianoVideo.corto }) else { return false }
        return true
    }

    /// Gli stessi tagli di Compilatore.verificata, per misurare quello che poi uscira'.
    static func tagli(_ s: Scena) -> Scena {
        var x = s
        for a in x.atti.indices { for f in x.atti[a].frasi.indices { for i in x.atti[a].frasi[f].immagini.indices {
            let m = x.atti[a].frasi[f].immagini[i], p = i > 0 ? x.atti[a].frasi[f].immagini[i - 1] : nil
            x.atti[a].frasi[f].immagini[i].taglio = p == nil ? "frase" : p!.parte == m.parte && p!.vista.piano == m.vista.piano ? "no" : "parola"
            x.atti[a].frasi[f].immagini[i].taglioParola = nil
        } } }
        return x
    }
    private func cambia(_ id: String, _ f: (inout Scena.Immagine) -> Void) -> Scena {
        var x = s
        for a in x.atti.indices { for j in x.atti[a].frasi.indices { for i in x.atti[a].frasi[j].immagini.indices where x.atti[a].frasi[j].immagini[i].id == id { f(&x.atti[a].frasi[j].immagini[i]) } } }
        return Self.tagli(x)
    }
    private func camera(_ m: Scena.Immagine) -> Bool { cat.eventi[m.evento]?.tipo == "camera" && m.evento != "zoom_scala" && !SchemaVideo.suo(m.parte) }

    /// Una cosa pronta fatta di piu' pezzi, da vicinissimo e tutta insieme: la camera finirebbe in mezzo, dove non c'e' niente (fra la nuvola e il mare).
    private func vuota(_ m: Scena.Immagine) -> Bool { PianoVideo.resto(m.parte) == "insieme" && s.soggetti[PianoVideo.nome(m.parte)].flatMap { cat.creati?[$0.costruttore] } == nil }

    // MARK: distanze

    /// Due piani vicini con la stessa cosa alla stessa grandezza: cambia distanza quello in cui si muove solo la camera, o si indica soltanto. Dove succede qualcosa il piano resta quello scelto per farla vedere.
    private func distanze() -> [Prova] {
        var out: [Prova] = []
        for (p, q) in zip(piani, piani.dropFirst()) {
            guard let a = p.immagini.last, let b = q.immagini.first, PianoVideo.nome(a.parte) == PianoVideo.nome(b.parte), Scala.di(a, s, cat) == Scala.di(b, s, cat) else { continue }
            for m in [a, b] where camera(m) || m.evento == "accende" && !SchemaVideo.suo(m.parte) {
                for piano in ["macro", "medio", "intero"] where piano != m.vista.piano && !(piano == "macro" && vuota(m)) && s.soggetti[PianoVideo.nome(m.parte)].flatMap({ cat.costruttori[$0.costruttore] })?.piani.contains(piano) == true {
                    out.append(.init(scena: cambia(m.id) { $0.vista.piano = piano }, gusto: 0))
                }
            }
        }
        return out
    }

    // MARK: il colore forte sulla parte che conta

    /// La camera guarda una parte precisa: si accende anche, come il foro del finestrino. Una cosa intera no: li' il colore non indica niente.
    private func indica() -> [Prova] {
        s.frasi.filter { !$0.testo.hasSuffix("?") }.flatMap(\.immagini).compactMap { m in
            guard camera(m), m.insieme.isEmpty, PianoVideo.resto(m.parte) != "insieme", let sog = s.soggetti[PianoVideo.nome(m.parte)], let P = cat.parte(sog, PianoVideo.resto(m.parte))?.eventi["accende"], !P.values.contains(where: \.obbligatorio) else { return nil }
            return .init(scena: cambia(m.id) { $0.insieme = [.init(parte: m.parte, evento: "accende", argomenti: [:], quando: "evento")] }, gusto: 0)
        }
    }

    // MARK: si finisce dove si era cominciato

    private func chiudi() -> [Prova] {
        guard let i = s.immagini.first, !SchemaVideo.suo(i.parte), !DisegnoVideo.suo(i.parte), let sog = s.soggetti[PianoVideo.nome(i.parte)], let f = s.frasi.last else { return [] }
        var fine = i
        fine.argomenti = [:]; fine.insieme = []; fine.etichette = []; fine.misura = nil; fine.durata = nil; fine.volta = 1; fine.taglioParola = nil
        fine.prima = "quello di prima"; fine.dopo = "come all'inizio"
        // da dentro si torna fuori; se la parte dell'inizio non sa farlo, la cosa intera
        if cat.parte(sog, PianoVideo.resto(fine.parte))?.eventi["allontana"] == nil { fine.parte = PianoVideo.nome(fine.parte) + ".insieme" }
        guard cat.parte(sog, PianoVideo.resto(fine.parte))?.eventi["allontana"] != nil else { return [] }
        fine.evento = "allontana"; fine.vista.mossa = "esce"
        var out: [Prova] = []
        // l'ultima frase parla di una parte precisa: si guarda quella, anche se il voto salirebbe
        if let u = f.immagini.last, camera(u), PianoVideo.nome(u.parte) == PianoVideo.nome(i.parte), PianoVideo.resto(u.parte) == "insieme" || u.parte == i.parte {
            out.append(.init(scena: cambia(u.id) { $0.parte = fine.parte; $0.evento = fine.evento; $0.vista = fine.vista; $0.nascondi = fine.nascondi; $0.insieme = []; $0.dopo = fine.dopo; $0.etichette = [] }, gusto: 0.2))
        }
        return out
    }

    // MARK: la tinta

    /// Il colore forte si perde nel posto: un altro che si stacca. Mai se il colore e' un fatto (una cosa che si scalda, si ricopre, cambia colore).
    private func tinte() -> [Prova] {
        guard let c = cat.tinte[s.aspetto.tinta]?.hex, RegiaFinestrino.confonde(c, s, piani), !s.immagini.contains(where: { m in ["ricopre", "scalda", "raffredda", "trasforma"].contains(m.evento) || m.insieme.contains { ["ricopre", "scalda", "raffredda", "trasforma"].contains($0.evento) } }) else { return [] }
        return cat.tinte.filter { $0.key != s.aspetto.tinta && $0.value.stato == "pronto" }.sorted { $0.key < $1.key }.map { var x = s; x.aspetto.tinta = $0.key; return .init(scena: x, gusto: 0) }
    }
}
