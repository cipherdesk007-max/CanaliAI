import Foundation

// Gli oggetti che l'AI si procura da sola per gli schemi: parole coperte, modelli 3D liberi letti e ridotti, archivio e licenze, controllo dei dati, giro con modello, rete, pagina e occhio finti.
func provaOggetti() async {
    let cat = try! JSONDecoder().decode(Catalogo.self, from: Data(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/catalogo.json"))), P = cat.oggetti!

    // la stessa lettura delle parole che fa la pagina (pagina-prova.js controlla lo stesso file)
    struct Caso: Codable { var nome: String, altri: [String], oggetto: String? }
    let casi = try! JSONDecoder().decode([Caso].self, from: file("parole.esempio.json"))
    let diversi = casi.filter { P.quale($0.nome, fra: [$0.nome] + $0.altri) != $0.oggetto }
    ok("oggetti: Swift e pagina leggono le parole allo stesso modo (\(casi.count))", casi.count > 60 && diversi.isEmpty, "\(diversi.map { "\($0.nome) = \(P.quale($0.nome, fra: [$0.nome] + $0.altri) ?? "niente")" })")
    ok("oggetti: ognuno dei pronti ha la sua descrizione", P.dice.count >= 117 && Set(P.parole.values).isSubset(of: Set(P.dice.keys)), "\(P.dice.count)")

    // un GLB piccolo fatto qui: un cubo (o una palla fitta) su un pavimento largo, con un colore
    struct G { var p: [Float], i: [UInt32] }
    func cubo(_ s: Float, _ y: Float) -> G { G(p: (0..<8).flatMap { k -> [Float] in [k & 1 == 0 ? -s : s, (k & 2 == 0 ? -s : s) + y, k & 4 == 0 ? -s : s] }, i: [0, 2, 1, 1, 2, 3, 4, 5, 6, 5, 7, 6, 0, 1, 4, 1, 5, 4, 2, 6, 3, 3, 6, 7, 0, 4, 2, 2, 4, 6, 1, 3, 5, 3, 7, 5]) }
    func palla(_ n: Int, _ x: Float = 1) -> G {
        var g = G(p: [], i: [])
        for a in 0...n { for b in 0...n { let u = Float(a) / Float(n) * .pi, v = Float(b) / Float(n) * 2 * .pi; g.p += [sin(u) * cos(v) * x, cos(u), sin(u) * sin(v)] } }
        for a in 0..<n { for b in 0..<n { let k = UInt32(a * (n + 1) + b), l = k + UInt32(n + 1); g.i += [k, k + 1, l, l, k + 1, l + 1] } }
        return g
    }
    let piano = G(p: [-9, 0, -9, 9, 0, -9, -9, 0, 9, 9, 0, 9], i: [0, 2, 1, 1, 2, 3])
    func glb(_ Q: [G], ritocca: ((inout [String: Any]) -> Void)? = nil) -> Data {
        var bin = Data(), viste: [[String: Any]] = [], acc: [[String: Any]] = [], prim: [[String: Any]] = []
        for (k, g) in Q.enumerated() {
            viste.append(["buffer": 0, "byteOffset": bin.count, "byteLength": g.p.count * 4]); g.p.forEach { withUnsafeBytes(of: $0) { bin.append(contentsOf: $0) } }
            viste.append(["buffer": 0, "byteOffset": bin.count, "byteLength": g.i.count * 4]); g.i.forEach { withUnsafeBytes(of: $0) { bin.append(contentsOf: $0) } }
            acc.append(["bufferView": 2 * k, "componentType": 5126, "count": g.p.count / 3, "type": "VEC3"]); acc.append(["bufferView": 2 * k + 1, "componentType": 5125, "count": g.i.count, "type": "SCALAR"])
            prim.append(["attributes": ["POSITION": 2 * k], "indices": 2 * k + 1, "material": k])
        }
        var j: [String: Any] = ["asset": ["version": "2.0"], "scene": 0, "scenes": [["nodes": [0]]], "nodes": [["mesh": 0]], "meshes": [["primitives": prim]], "materials": Q.indices.map { ["pbrMetallicRoughness": ["baseColorFactor": $0 == 1 ? [0.01, 0.01, 0.01, 1] : [0.5, 0.5, 0.5, 1]]] }, "accessors": acc, "bufferViews": viste, "buffers": [["byteLength": bin.count]]]
        ritocca?(&j)
        var t = try! JSONSerialization.data(withJSONObject: j); while t.count % 4 != 0 { t.append(0x20) }
        func w(_ x: Int) -> Data { withUnsafeBytes(of: UInt32(x).littleEndian) { Data($0) } }
        return w(0x46546C67) + w(2) + w(28 + t.count + bin.count) + w(t.count) + w(0x4E4F534A) + t + w(bin.count) + w(0x004E4942) + bin
    }
    let cr = SoggettoCreato.Credito(id: "objaverse_x", titolo: "Teapot", autore: "autrice di prova", licenza: "CC BY 4.0", archivio: "Objaverse", pagina: "https://sketchfab.com/3d-models/x")
    func punti(_ m: Modello3D) -> [[Int]] { let d = [UInt8](Data(base64Encoded: m.punti)!); return stride(from: 0, to: d.count, by: 6).map { i in (0..<3).map { Int(Int16(bitPattern: UInt16(d[i + $0 * 2]) | UInt16(d[i + $0 * 2 + 1]) << 8)) } } }
    func largo(_ m: Modello3D, _ k: Int) -> Int { let v = punti(m).map { $0[k] }; return v.max()! - v.min()! }
    var a = OggettoCreato(nome: "x")
    do {
        let c = try Tornio.fai(glb([cubo(1, 3)]), credito: cr)
        ok("modello: un cubo resta un cubo, centrato e grande uguale", c.gruppi == [.init(materia: "grigio", triangoli: 12)] && punti(c).count == 8 && punti(c).allSatisfy { $0.allSatisfy { abs($0) == 32767 } } && c.guasti.isEmpty, "\(c.gruppi) \(punti(c))")
        let f = try Tornio.fai(glb([palla(20), piano]), credito: cr)
        ok("modello: il pavimento si toglie", largo(f, 0) > 65000 && largo(f, 1) > 65000 && f.gruppi.count == 1, "\(f.gruppi) \(largo(f, 1))")
        let g = try Tornio.fai(glb([palla(260)]), credito: cr), n = g.gruppi.map(\.triangoli).reduce(0, +)
        ok("modello: 135 mila triangoli diventano al massimo 12 mila, e la palla resta tonda", n <= Modello3D.maxTriangoli && n > 4000 && punti(g).allSatisfy { p in let r = p.map { Double($0) / 32767 }.map { $0 * $0 }.reduce(0, +).squareRoot(); return r > 0.97 && r < 1.03 }, "\(n)")
        let l = try Tornio.fai(glb([palla(20)]) , credito: cr, verso: 1); ok("modello: girato di un quarto resta in ordine", l.guasti.isEmpty)
        // lungo in profondita': si gira di fianco. Sdraiato e sottile: si alza
        var z = palla(16); for i in stride(from: 2, to: z.p.count, by: 3) { z.p[i] *= 3 }
        var y = palla(16); for i in stride(from: 1, to: y.p.count, by: 3) { y.p[i] *= 0.1 }
        let zz = try Tornio.fai(glb([z]), credito: cr), yy = try Tornio.fai(glb([y]), credito: cr)
        ok("modello: il lato lungo si vede di fianco, quello sdraiato si alza", largo(zz, 0) > 2 * largo(zz, 2) && largo(yy, 1) > 5 * largo(yy, 2), "\(largo(zz, 0)) \(largo(zz, 2)) \(largo(yy, 1)) \(largo(yy, 2))")
        let nero = try Tornio.fai(glb([palla(20), cubo(0.6, 1)]), credito: cr)
        ok("modello: solo le nostre materie", nero.gruppi.map(\.materia) == ["grigio", "nero"], "\(nero.gruppi)")
        a = .init(nome: "x", modello: c)
        var q = c; q.credito.licenza = "CC BY-NC 4.0"; ok("modello: licenza non libera rifiutata", !q.guasti.isEmpty)
        q = c; q.credito.autore = ""; ok("modello: senza autore rifiutato", !q.guasti.isEmpty)
        q = c; q.gruppi[0].materia = "eval"; ok("modello: materia fuori elenco rifiutata", !q.guasti.isEmpty)
        q = c; q.gruppi[0].triangoli = 13; ok("modello: conti sbagliati rifiutati", !q.guasti.isEmpty)
        q = c; q.facce = Data([9, 0, 1, 0, 2, 0] + Data(base64Encoded: c.facce)!.dropFirst(6)).base64EncodedString(); ok("modello: triangolo senza punto rifiutato", !q.guasti.isEmpty)
    } catch { ok("modello: il cubo di prova", false, "\(error)") }
    // un file scaricato e' un dato non fidato
    func rotto(_ n: String, _ d: Data) { do { _ = try Tornio.fai(d, credito: cr); ok("file rifiutato: \(n)", false) } catch { ok("file rifiutato: \(n)", true) } }
    let buono = glb([cubo(1, 0)])
    rotto("vuoto", Data()); rotto("non e' un GLB", Data("<script>alert(1)</script> e altro testo qui".utf8)); rotto("tagliato", buono.dropLast(40)); rotto("lungo piu' del vero", { var d = buono; d[12] = 0xFF; d[13] = 0xFF; d[14] = 0xFF; d[15] = 0xFF; return d }())
    rotto("dati da un indirizzo", glb([cubo(1, 0)]) { $0["buffers"] = [["byteLength": 9, "uri": "https://a.it/x.bin"]] })
    rotto("compressione che non leggiamo", glb([cubo(1, 0)]) { $0["extensionsRequired"] = ["KHR_draco_mesh_compression"] })
    rotto("punti fuori dal file", glb([cubo(1, 0)]) { var v = $0["accessors"] as! [[String: Any]]; v[0]["count"] = 900_000; $0["accessors"] = v })
    rotto("indici fuori dai punti", glb([G(p: cubo(1, 0).p, i: Array(repeating: 77, count: 36))]))
    rotto("nodi in cerchio", glb([cubo(1, 0)]) { $0["nodes"] = [["mesh": 0, "children": [0]]] })
    rotto("punti infiniti", glb([G(p: Array(repeating: .infinity, count: 24), i: cubo(1, 0).i)]))
    rotto("posizione negativa", glb([cubo(1, 0)]) { var v = $0["bufferViews"] as! [[String: Any]]; v[0]["byteOffset"] = -8; $0["bufferViews"] = v })

    // l'elenco dell'archivio
    let arch = Archivio3D(try! String(contentsOf: URL(fileURLWithPath: "CanaliAI/Resources/Scene/archivio3d.txt"), encoding: .utf8))
    ok("archivio: migliaia di nomi, da due a sei modelli l'uno", arch.nomi.count > 3500 && arch.nomi.values.allSatisfy { (1...6).contains($0.count) }, "\(arch.nomi.count)")
    ok("archivio: singolari, articoli e nomi composti", arch.nome("The Teapots") == "teapot" && arch.nome("steam locomotive") == "locomotive" && arch.nome("wine bottle") == "wine bottle" && arch.nome("qwertyuiop") == nil && arch.nome("") == nil)
    ok("archivio: niente armi, persone, marche", ["gun", "pistol", "rifle", "sword", "grenade", "tank", "soldier", "man", "woman", "person", "lamborghini", "batman", "lego", "nude"].allSatisfy { arch.nomi[$0] == nil })
    ok("archivio: i nomi diversi della stessa cosa", arch.altri("refrigerator").contains("icebox") && !arch.altri("refrigerator").contains("refrigerator"))
    let voce = arch.nomi["teapot"]![0]
    func scheda(_ l: String, _ autore: String = "Autrice \\\"X\\\" <b> https://a.it/z") -> Data { Data("{\"\(String(repeating: "0", count: 32))\": {\"uid\": \"0\"}, \"\(voce.codice)\": {\"uid\": \"\(voce.codice)\", \"name\": \"Te } iera\", \"license\": \"\(l)\", \"user\": {\"displayName\": \"\(autore)\", \"username\": \"\"}}}".utf8) }
    let letto = Archivio3D.credito(voce, in: scheda("by"))
    ok("archivio: autore e licenza letti dalla scheda, senza indirizzi ne' codice", letto?.autore == "Autrice \"X\" b" && letto?.licenza == "CC BY 4.0" && letto?.titolo == "Te iera (semplificato)" && letto?.pagina.hasSuffix(voce.codice) == true && CreditoPezzo(id: "a", titolo: "b", autore: "c", licenza: letto!.licenza, archivio: "d", pagina: "e", eventi: []).credito != nil, "\(String(describing: letto))")
    ok("archivio: CC0 va bene, le altre licenze e chi non ha autore no", Archivio3D.credito(voce, in: scheda("cc0"))?.licenza == "CC0" && ["by-nc", "by-sa", "by-nd", ""].allSatisfy { Archivio3D.credito(voce, in: scheda($0)) == nil } && Archivio3D.credito(voce, in: scheda("by", "")) == nil && Archivio3D.credito(voce, in: Data("{}".utf8)) == nil)

    let fotina = SoggettoCreato.Foto(immagine: "data:image/jpeg;base64,AA", maschera: "data:image/jpeg;base64,AA", credito: .init(id: "f", titolo: "t", autore: "chi", licenza: "CC BY 4.0", archivio: "Commons", pagina: "https://a.it/f"))
    ok("oggetto: uno solo dei tre modi, e solo oggetti che ci sono", OggettoCreato.guasti([a]).isEmpty && !OggettoCreato.guasti([.init(nome: "x")]).isEmpty && !OggettoCreato.guasti([.init(nome: "x", simile: "casa", modello: a.modello)]).isEmpty && !OggettoCreato.guasti([.init(nome: "x", simile: "drago")], pronti: Set(P.dice.keys)).isEmpty && !OggettoCreato.guasti([a, a]).isEmpty && OggettoCreato.guasti([.init(nome: "casetta", simile: "casa")], pronti: Set(P.dice.keys)).isEmpty)
    ok("oggetto: una foto senza provenienza o da un indirizzo non passa", !OggettoCreato.guasti([.init(nome: "x", foto: .init(immagine: "data:image/jpeg;base64,AA", maschera: "data:image/jpeg;base64,AA"))]).isEmpty && !OggettoCreato.guasti([.init(nome: "x", foto: .init(immagine: "https://a.it/b.jpg", maschera: "data:image/jpeg;base64,AA", propria: true))]).isEmpty)

    // il provino e' una scena in ordine, con una cosa o con cinque
    let controllo = ControlloScena(catalogo: cat, schemaScena: try? SchemaJSON.leggi(file("scena.schema.json")), schemaTempi: nil)
    for n in [1, 5] {
        let s = Provino.scena((0..<n).map { .init(nome: "teiera \($0)", modello: a.modello) }, catalogo: cat), e = controllo.controlla(s, tempi: .stima(s)).filter(\.blocca)
        ok("provino da \(n): scena in ordine, senza il nome della cosa", e.isEmpty && !String(decoding: try! s.json(), as: UTF8.self).contains("teiera"), "\(e.map { $0.codice + " " + $0.messaggio })")
    }

    // il giro: modello, rete, pagina e occhio finti
    final class Finto: @unchecked Sendable {
        var genere: [String: String] = [:], simile = "0", conferma = "2", visto: [String] = [], disegni = 0, prompt: [String] = [], scaricati: [URL] = [], licenza = true, foto: SoggettoCreato.Foto?, scartate: Set<String> = [], ora = Date(timeIntervalSince1970: 0), lentezza = 0.0
    }
    let cubetto = glb([cubo(1, 0)])
    func mastro(_ f: Finto, _ l: LibreriaOggetti? = nil) -> Attrezzista {
        Attrezzista(parole: P, chiedi: { _, s, p, _ in
            f.prompt.append(p); f.ora += f.lentezza
            if p.contains("che cos'e' \"") { return f.genere.first { p.contains("\"\($0.key)\"?") }?.value ?? "1" }
            if p.contains("e' il nome di una persona") { return p.contains("fornaio") ? "SI" : "NO" }
            if p.contains("figure gia' disegnate") { return f.simile }
            if p.contains("Chi lo guarda dice") || p.contains("accanto alla parola") { return f.conferma }
            return p.contains("teiera") ? "Teapot" : "Refrigerator"
        }, disegna: { O in f.disegni += 1; return O.map { _ in Data([1]) } }, guarda: { _, _, _ in if f.visto.isEmpty { return "rock" }; return f.visto.removeFirst() }, archivio: arch, scarica: { u in f.scaricati.append(u); return cubetto }, credito: { v in f.licenza ? .init(id: "objaverse_" + v.codice, titolo: "t", autore: "chi l'ha fatto", licenza: "CC0", archivio: "Objaverse", pagina: v.pagina) : nil }, foto: { _, no in f.scartate = no; return f.foto }, libreria: l, adesso: { f.ora })
    }
    let casa = FileManager.default.temporaryDirectory.appendingPathComponent("oggetti-\(UUID().uuidString)"); defer { try? FileManager.default.removeItem(at: casa) }
    let L = LibreriaOggetti(cartella: casa), tutti = arch.nomi["teapot"]!
    do {
        var f = Finto(); f.visto = ["rock", "roccia", "teapot"]
        var e = try await mastro(f, L).trova(["teiera"], domanda: "Perche' il te' si scalda?")
        ok("oggetti: il secondo modello si riconosce ed e' lui, col credito vero", e.oggetti.first?.modello?.credito.pagina == tutti[1].pagina && e.oggetti.first?.modello?.credito.autore == "chi l'ha fatto" && e.vie["teiera"] == "modello" && f.disegni == 1, "\(e.vie) \(f.disegni)")
        ok("oggetti: si scarica solo dall'archivio scelto", f.scaricati.count == min(3, tutti.count) && f.scaricati.allSatisfy { $0.absoluteString.hasPrefix("https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/") })
        let trovato = e.oggetti[0]
        f = Finto(); e = try await mastro(f, L).trova(["teiera"], domanda: "x")
        ok("libreria: quello che nessuno ha approvato non resta", e.vie["teiera"] != "libreria" && L.tutti.isEmpty)
        try L.salva(trovato); f = Finto(); e = try await mastro(f, L).trova(["teiere"], domanda: "x")
        ok("libreria: approvato, la volta dopo c'e' gia', senza chiedere niente", e.oggetti.first?.nome == "teiere" && e.oggetti.first?.modello == trovato.modello && f.prompt.isEmpty && L.cerca("teiera elettrica") == nil)
        L.boccia(trovato); f = Finto(); f.visto = ["teapot"]; e = try await mastro(f, L).trova(["teiera"], domanda: "x", rifai: true)
        ok("libreria: bocciato non torna, Rifallo ne prova un altro", L.tutti.isEmpty && L.bocciati("teiera") == [tutti[1].pagina] && e.oggetti.first?.modello?.credito.pagina == tutti[0].pagina && !f.scaricati.contains(tutti[1].file), "\(L.bocciati("teiera"))")
        L.boccia(.init(nome: "teiera", foto: fotina)); f = Finto(); f.foto = fotina; _ = try await mastro(f, L).trova(["teiera"], domanda: "x")
        ok("libreria: anche le foto bocciate non tornano", f.scartate.contains(fotina.credito!.pagina))
        f = Finto(); f.visto = ["teapot"]; e = try await mastro(f).trova(["fornaio"], domanda: "Come si fa il pane?")
        ok("oggetti: una persona non si cerca, non si disegna e non se ne prende una foto", e.oggetti.isEmpty && f.scaricati.isEmpty && f.disegni == 0 && e.vie["fornaio"] == "blocco: e' una persona", "\(e.vie)")
        f = Finto(); f.simile = "\((P.dice.keys.sorted().firstIndex(of: "persona") ?? -1) + 1)"; f.conferma = "1"; e = try await mastro(f).trova(["fornaio"], domanda: "Come si fa il pane?")
        ok("oggetti: per un mestiere va bene l'omino gia' pronto", e.oggetti.first?.simile == "persona", "\(e.vie)")
        f = Finto(); e = try await mastro(f).trova(["teiera"], domanda: "x")
        ok("oggetti: mai riconosciuto = resta la scritta", e.oggetti.isEmpty && f.disegni <= Attrezzista.giri && f.scaricati.count == tutti.count && e.vie["teiera"]!.hasPrefix("blocco"), "\(f.disegni) \(e.vie)")
        f = Finto(); f.foto = fotina; e = try await mastro(f).trova(["teiera"], domanda: "x")
        ok("oggetti: se nessun modello va bene, la foto", e.vie["teiera"] == "foto" && e.oggetti.first?.foto != nil)
        f = Finto(); f.visto = Array(repeating: "teapot", count: 9); f.licenza = false; e = try await mastro(f).trova(["teiera"], domanda: "x")
        ok("oggetti: licenza che non si legge = non si usa", e.oggetti.isEmpty)
        f = Finto(); f.genere = ["fiducia": "5", "tale": "2", "marca": "3"]
        e = try await mastro(f).trova(["fiducia", "tale", "marca"], domanda: "x")
        ok("oggetti: un'idea, una persona e una marca restano scritte", e.oggetti.isEmpty && f.scaricati.isEmpty && e.vie.values.allSatisfy { $0.hasPrefix("blocco") })
        let cerv = P.dice.keys.sorted().firstIndex(of: "cervello")! + 1
        f = Finto(); f.genere = ["saggezza": "5"]; f.simile = "\(cerv)"; f.conferma = "1"; e = try await mastro(f).trova(["saggezza"], domanda: "x")
        ok("oggetti: un'idea prende la figura pronta che la fa capire", e.oggetti == [.init(nome: "saggezza", simile: "cervello")] && f.scaricati.isEmpty, "\(e.vie)")
        f.conferma = "2"; e = try await mastro(f).trova(["saggezza"], domanda: "x"); ok("oggetti: se confonde resta la scritta", e.oggetti.isEmpty && f.scaricati.isEmpty)
        f = Finto(); f.genere = ["teiera": "boh"]; f.visto = ["teapot"]; e = try await mastro(f).trova(["teiera"], domanda: "x"); ok("oggetti: senza una risposta chiara si prova lo stesso", e.vie["teiera"] == "modello", "\(e.vie)")
        let casaN = P.dice.keys.sorted().firstIndex(of: "casa")! + 1
        f = Finto(); f.simile = "\(casaN)"; f.conferma = "1"; e = try await mastro(f).trova(["villetta"], domanda: "x")
        ok("oggetti: la stessa cosa gia' pronta si usa", e.oggetti == [.init(nome: "villetta", simile: "casa")] && f.scaricati.isEmpty)
        for (s, n) in [("\(casaN)", "senza la conferma il simile non si usa"), ("900", "un numero fuori elenco vale nessuno")] { f = Finto(); f.simile = s; f.visto = ["teapot"]; e = try await mastro(f).trova(["teiera"], domanda: "x"); ok("oggetti: \(n)", e.oggetti.first?.modello != nil) }
        f = Finto(); e = try await mastro(f).trova(["aaa", "bbb", "ccc", "ddd", "eee"], domanda: "x")
        ok("oggetti: al massimo quattro nuovi per video", e.vie.values.filter { $0.contains("troppi") }.count == 1 && e.vie.count == 5, "\(e.vie)")
        f = Finto(); f.lentezza = 200; e = try await mastro(f).trova(["teiera", "bbb", "ccc"], domanda: "x")
        ok("oggetti: finito il tempo resta la scritta, senza scaricare", e.oggetti.isEmpty && f.scaricati.isEmpty && e.vie.count == 3 && e.vie.values.allSatisfy { $0.contains("tempo") }, "\(e.vie)")
        var solo = mastro(Finto()); solo.scarica = { _ in nil }; e = try await solo.trova(["teiera"], domanda: "x")
        ok("oggetti: senza rete resta la scritta", e.oggetti.isEmpty && e.vie["teiera"]!.hasPrefix("blocco"))
        f = Finto(); f.foto = fotina; var cieco = mastro(f); cieco.guarda = { _, _, _ in throw ErroreGiro.nonRiuscito("niente occhio") }
        e = try await cieco.trova(["teiera"], domanda: "x")
        ok("oggetti: se nessuno puo' guardare, niente di nuovo si usa", e.oggetti.isEmpty && e.vie["teiera"]!.contains("guardare"))
    } catch { ok("oggetti: il giro finto", false, "\(error)") }

    // quali parole mancano, e come entrano nella scena vera
    let g = Giro(catalogo: cat, controllo: controllo, chiedi: { _, s, _, _ in s == Giro.formaSystem ? "2" : "" })
    var l = TestoTuo.lavoro(id: "oggetti", seme: 3, domanda: "Come arriva l'acqua in casa?", frasi: ["L'acqua parte dal serbatoio e arriva alla casa.", "L'acqua passa dal serbatoio al rubinetto quando qualcuno apre.", "Il serbatoio si riempie di notte, quando nessuno usa l'acqua.", "Se il serbatoio si svuota, il rubinetto resta a secco per tutta la giornata.", "Così l'acqua torna nella casa ogni giorno, senza che nessuno ci debba mai pensare davvero."])
    l.schema = true
    do {
        l = try await g.scrivi(l) { _ in }
        let m = mastro(Finto()).mancanti(l.passiSchema)
        ok("oggetti: mancano serbatoio e rubinetto, non la casa", m.contains("serbatoio") && m.contains("rubinetto") && !m.contains("casa"), "\(m)")
        let prima = l.scena!
        ok("oggetti: entrano nella scena senza toccare il resto", l.monta([.init(nome: "serbatoio", modello: a.modello)], vie: ["serbatoio": "modello"]) && l.scena!.atti == prima.atti && l.scena!.creati!["creato_schema"]!.schema!.oggetti!.count == 1 && l.oggettiFatti.count == 1)
        let e = controllo.controlla(l.scena!, tempi: .stima(l.scena!)).filter(\.blocca)
        ok("oggetti: la scena resta in ordine", e.isEmpty, "\(e.map(\.messaggio))")
        ok("oggetti: uno storto non entra", !l.monta([.init(nome: "rubinetto")], vie: [:]) && l.oggettiFatti.count == 1)
        ok("oggetti: il credito del modello arriva nella descrizione", Attribuzioni.unisci("Il video.", cat.con(l.creati).crediti(l.scena!)).contains("autrice di prova"), "\(cat.con(l.creati).crediti(l.scena!))")
        ok("oggetti: rifatto lo schema, restano quelli delle parole rimaste", Giro.tieni(l.oggettiFatti, l.passiSchema)?.count == 1 && Giro.tieni(l.oggettiFatti, []) == nil)
        ok("oggetti: tolto, torna la scritta", l.monta([], vie: ["serbatoio": "blocco"], togli: ["serbatoio"]) && l.oggettiFatti.isEmpty && l.oggetti?["serbatoio"] == "blocco")

        // "Chiedi all'AI" su una figura di schema
        let k = RitoccoSchema(catalogo: cat, controllo: controllo), base = l
        func di(_ i: Int) -> (id: String, passo: SchemaVideo.Passo)? { let m = base.scena!.frasi[i].immagini[0]; return base.passiSchema.first { "schema." + $0.id == m.parte }.map { (m.id, $0) } }
        func chiesto(_ i: Int, _ r: String) -> String {
            guard let d = di(i) else { return "niente schema" }
            switch k.leggi(base, d.id, r) {
            case .no(let t): return "no: " + t
            case .cerca(let x, let per, _): return "cerca \(x) per \(per)"
            case .fatto(let n, let nota):
                let p = n.passiSchema.first { $0.id == d.passo.id }!, o = n.oggettiFatti.map { "\($0.nome)=\($0.simile ?? "?")" }.joined(separator: ",")
                let sano = controllo.controlla(n.scena!, tempi: .stima(n.scena!)).filter(\.blocca).isEmpty && n.scena!.frasi.map(\.testo) == base.scena!.frasi.map(\.testo) && n.passiSchema.filter { $0.id != p.id } == base.passiSchema.filter { $0.id != p.id }
                return "\(sano ? "" : "GUASTO ")\(p.azione.rawValue) \(p.nomi.joined(separator: "+")) \(o)\(nota == nil ? "" : " nota")"
            }
        }
        let attesi: [(Int, String, String)] = [
            (0, "un lucchetto al posto di serbatoio", "viaggia acqua+serbatoio+casa serbatoio=lucchetto"),
            (0, "metti un lucchetto rosso al posto del serbatoio", "viaggia acqua+serbatoio+casa serbatoio=lucchetto nota"),
            (0, "invece della casa voglio un server", "viaggia acqua+serbatoio+casa casa=server"),
            (0, "metti una clessidra", "no: Al posto di che cosa"),
            (0, "un samovar al posto del serbatoio", "cerca samovar per serbatoio"),
            (0, "il serbatoio si rompe", "rompe serbatoio "),
            (0, "fai vedere che la casa si riempie di acqua", "riempie "),
            (0, "piu' bello", "no: "),
        ]
        for (i, r, x) in attesi { let y = chiesto(i, r); ok("ritocco schema: \(r)", y.hasPrefix(x), y) }
    } catch { ok("oggetti: lo schema di prova", false, "\(error)") }
}
