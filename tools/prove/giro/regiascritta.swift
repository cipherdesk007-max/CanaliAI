import Foundation

/// Il prompt completo incollato in chat: si legge in tutti i modi in cui lo si puo' scrivere, e le scene scritte arrivano nel video come sono. Modello, pittore e occhio sono finti; catalogo, controlli e montaggio sono veri.
func provaRegiaScritta() async {
    typealias S = CopioneScene
    func ok(_ n: String, _ b: Bool, _ x: @autoclosure () -> String = "") { mostraOK("scene scritte: " + n, b, x()) }
    func caso(_ n: String) -> String { struct C: Decodable { var frase: String }; return try! JSONDecoder().decode(C.self, from: Data(contentsOf: URL(fileURLWithPath: "tools/prove/intero/registrate/\(n)/caso.json"))).frase }
    let mare = caso("sottomarino-scene"), pietra = caso("piramide-scene")

    // --- leggere
    let a = S.leggi(mare)
    ok("il prompt pulito", a?.canale == "Aperto a Metà" && a?.argomento == "Come fa un sottomarino a scendere e a risalire?" && a?.protagonista?.nome == "sottomarino" && a?.protagonista?.colore == "grigio" && a?.protagonista?.pezzi == ["casse di zavorra", "elica", "timoni"] && a?.frasi.count == 13 && a?.manca == [], "\(a as Any)")
    ok("le parti di una scena", a?.frasi[4].cosa == "le casse di zavorra" && a?.frasi[4].dove == "sott'acqua" && a?.frasi[4].cambia == "si riempiono d'acqua" && a?.frasi[1].etichetta == "casse di zavorra")
    let b = S.leggi(pietra)
    ok("tabella e grassetti", b?.frasi.count == 11 && b?.altre.map(\.nome) == ["blocco di pietra", "slitta di legno", "rampa di mattoni", "barca a vela", "martello"] && b?.frasi[4].cambia == "avanza" && b?.frasi[4].etichetta == "" && b?.canale == "Aperto a Metà", "\(b as Any)")
    // la stessa cosa scritta in altri modi
    let base = S.leggi(mare)!, modi: [(String, (String) -> String)] = [
        ("tutto maiuscolo nelle chiavi", { ["Canale", "Argomento", "Protagonista", "Pezzi", "Voce", "Si vede", "cosa", "dove", "cambia", "etichetta", "Colore"].reduce($0) { t, k in t.replacingOccurrences(of: k + ":", with: k.uppercased() + ":") } }),
        ("apostrofi curvi", { $0.replacingOccurrences(of: "'", with: "\u{2019}") }),
        ("grassetti", { ["Canale:", "Argomento:", "Protagonista:", "Voce:", "Si vede:"].reduce($0) { t, k in t.replacingOccurrences(of: k, with: "**\(k)**") } }),
        ("righe vuote ovunque", { $0.replacingOccurrences(of: "\n", with: "\n\n\n") }),
        ("trattini al posto dei numeri", { $0.replacingOccurrences(of: #"(?m)^\d+\. "#, with: "- ", options: .regularExpression) }),
        ("numeri con la parentesi", { $0.replacingOccurrences(of: #"(?m)^(\d+)\. "#, with: "$1) ", options: .regularExpression) }),
        ("Frase 1:", { $0.replacingOccurrences(of: #"(?m)^(\d+)\. "#, with: "Frase $1:\n", options: .regularExpression) }),
        ("### Scena 1", { $0.replacingOccurrences(of: #"(?m)^(\d+)\. "#, with: "### Scena $1\n", options: .regularExpression) }),
        ("una chiave per riga, coi trattini", { $0.replacingOccurrences(of: "; ", with: "\n   - ") }),
        ("tutto su una riga", { $0.replacingOccurrences(of: "\n", with: " ") }),
        ("a capo di Windows", { $0.replacingOccurrences(of: "\n", with: "\r\n") }),
        ("davanti una richiesta", { "Fai questo video, segui le scene.\n\n" + $0 }),
        ("numeri senza punto", { $0.replacingOccurrences(of: #"(?m)^(\d+)\. "#, with: "$1 ", options: .regularExpression) }),
    ]
    for (n, f) in modi {
        let x = S.leggi(f(mare))
        let bene = x.map { x in x.canale.map { $0.replacingOccurrences(of: "\u{2019}", with: "'") } == base.canale && x.argomento == base.argomento && x.protagonista?.nome == base.protagonista?.nome && x.frasi.map(\.voce) == base.frasi.map(\.voce) && x.frasi.map(\.cambia) == base.frasi.map(\.cambia) && x.frasi.map(\.cosa) == base.frasi.map(\.cosa) && x.frasi.map(\.dove) == base.frasi.map(\.dove) } == true
        ok("si legge uguale: " + n, bene, x.map { x in "\(x.canale ?? "-") \(x.argomento) \(x.protagonista?.nome ?? "-") \(x.frasi.count): " + (zip(x.frasi, base.frasi).first { $0 != $1 }.map { "\($0)\n   doveva \($1)" } ?? "") } ?? "nil")
    }
    // i nomi che gli assistenti usano davvero: per la voce e per l'immagine. Nessuno si legge ad alta voce
    for k in ["Narratore:", "Voiceover:", "VO:", "Testo voce:", "Voce narrante:", "Frase:", "Testo:", "Narrazione:"] { let x = S.leggi(mare.replacingOccurrences(of: "Voce:", with: k)); ok("la voce detta " + k, x?.frasi.map(\.voce) == base.frasi.map(\.voce), "\(x?.frasi.first as Any)") }
    for k in ["Visual:", "Visuale:", "Scena:", "In video:", "Descrizione scena:", "B-roll:", "Immagine:", "Video:"] { let x = S.leggi(mare.replacingOccurrences(of: "Si vede:", with: k)); ok("l'immagine detta " + k, x?.frasi.map(\.voce) == base.frasi.map(\.voce) && x?.frasi.map(\.cosa) == base.frasi.map(\.cosa), "\(x?.frasi.first as Any)") }
    let anima = S.leggi("Argomento: il faro\n1. Voce: Il faro manda luce lontano.\nScena: il faro\nAnimazione: si illumina\n2. Voce: La nave la vede da lontano.\nScena: la nave\n3. Voce: E cambia strada in tempo.\nScena: la nave")
    ok("l'animazione e' il cambiamento", anima?.frasi.first?.cambia == "si illumina" && anima?.frasi.first?.libero == "il faro", "\(anima as Any)")
    let gpt = S.leggi("Certo! Ecco il prompt 👇\n\n# 🎬 SHORT – Perché il ghiaccio galleggia?\n\n**Canale:** Cucina Lampo\n**Durata:** 40 secondi\n**Protagonista:** un cubetto di ghiaccio\n\n---\n## Scena 1 (0–4 sec) – Hook\n**Voce narrante:** \"Il ghiaccio non affonda.\"\n**Visual:** Il cubetto galleggia.\n\n## Scena 2 (4–10 sec)\n**Voce narrante:** \"L'acqua fredda si stringe.\"\n**Visual:** Il cubetto\n\n## Scena 3 (10–18 sec)\n**Voce narrante:** \"Poi si allarga.\"\n**Visual:** Il cubetto si espande")
    ok("com'esce da un assistente", gpt?.frasi.map(\.voce) == ["Il ghiaccio non affonda.", "L'acqua fredda si stringe.", "Poi si allarga."] && gpt?.argomento == "Perché il ghiaccio galleggia?" && gpt?.canale == "Cucina Lampo", "\(gpt as Any)")
    ok("la riga che non si usa si dice", gpt?.manca.contains { $0.contains("Durata") } == true, "\(gpt?.manca ?? [])")
    let json = S.leggi("```json\n{\"canale\": \"Aperto a Metà\", \"argomento\": \"Come vola un aereo?\", \"scene\": [{\"voce\": \"Un aereo pesa molto.\", \"si_vede\": \"l'aereo nel cielo\"}, {\"voce\": \"Le ali lo tengono su.\", \"si_vede\": \"l'aereo\"}, {\"voce\": \"L'aria spinge.\", \"si_vede\": \"l'aereo sale\"}]}\n```")
    ok("scritto come dati", json?.canale == "Aperto a Metà" && json?.argomento == "Come vola un aereo?" && json?.frasi.map(\.voce) == ["Un aereo pesa molto.", "Le ali lo tengono su.", "L'aria spinge."] && json?.frasi.last?.libero == "l'aereo sale", "\(json as Any)")
    let fila = S.leggi("Fai questo short sul canale \"Aperto a Metà\" sul vulcano, segui le scene:\n1) «Sotto un vulcano c'è roccia fusa.» [Immagine: un vulcano scuro]\n2) «La roccia fusa spinge in alto.» [Immagine: il vulcano, si scalda]\n3) «E la lava scende.» [Immagine: il vulcano si copre di lava]")
    ok("fra virgolette, con l'immagine fra parentesi", fila?.frasi.map(\.libero) == ["un vulcano scuro", "il vulcano, si scalda", "il vulcano si copre di lava"] && fila?.frasi[0].voce == "Sotto un vulcano c'è roccia fusa." && fila?.canale == "Aperto a Metà" && fila?.argomento == "vulcano", "\(fila as Any)")
    let male = S.leggi("canale aperto a meta\nargomento perche il mare e salato\nprotagonista una bottiglia di vetro verde\n1 voce il mare e salato ma i fiumi no\nsi vede il mare\n2 voce la pioggia scioglie i sali\nsi vede pioggia su una montagna\n3 voce i fiumi li portano al mare\nsi vede un fiume")
    ok("scritto di fretta, senza punti", male?.canale == "aperto a meta" && male?.argomento == "perche il mare e salato" && male?.frasi.count == 3 && male?.frasi[1].libero == "pioggia su una montagna", "\(male as Any)")
    let tab = S.leggi("Crea uno short per il canale AI Spiegata sul motore a scoppio.\n\n| Tempo | Voce narrante | Cosa si vede | Testo a schermo |\n|---|---|---|---|\n| 0-3s | Dentro il motore ci sono esplosioni. | Un pistone | Scoppio |\n| 3-9s | Il pistone scende. | Il pistone scende | |\n| 9-15s | Poi risale. | Il pistone sale | |")
    ok("tabella coi tempi: canale e argomento separati", tab?.canale == "AI Spiegata" && tab?.argomento == "motore a scoppio" && tab?.frasi.count == 3 && tab?.frasi[0].etichetta == "Scoppio", "\(tab as Any)")
    for t in ["Per il canale Aperto a Metà fai uno short verticale sulla barca:", "Fai uno short per il canale \"Aperto a Metà\" sull'argomento: la barca"] { let x = S.leggi(t + "\n1. Voce: La barca galleggia sempre.\nSi vede: la barca\n2. Voce: Pesa meno dell'acqua.\nSi vede: la barca\n3. Voce: Per questo resta su.\nSi vede: la barca"); ok("il canale detto sopra: " + t, x?.canale == "Aperto a Metà" && x?.argomento.contains("barca") == true && x?.argomento.contains("canale") == false, "\(x?.canale ?? "-") | \(x?.argomento ?? "-")") }
    // messaggi di tutti i giorni: non sono prompt, e nessuno li prende per tali
    for t in ["Voce: più calma\nVideo: più corti\nTesto: più grande", "Per il canale AI Spiegata vorrei queste cose:\n1. Voce: più lenta e calma\n2. Video: più corti, massimo 40 secondi\n3. Testo: più grande sullo schermo", "Cambia queste cose nei prossimi video:\n- voce: maschile\n- sfondo: più scuro\n- testo: in giallo\n- immagini: meno ripetute", "Ti spiego i problemi dell'ultimo video:\nVoce: è troppo veloce e non si capisce.\nImmagini: sono sempre uguali.\nAudio: la musica copre le parole.", "Ho due problemi. 1. La voce è metallica. 2. Nel video si vede: poco e male. Che faccio?", "Istruzioni del canale AI Spiegata:\nTono: amichevole\nVoce: calma, mai urlata\nTesto: frasi corte, niente parole difficili\nImmagini: semplici e colorate\nMusica: bassa", "Idee per i prossimi video, dimmi quale ti piace:\n1. Voce: perché la nostra voce ci sembra strana\n2. Voce: come nasce il suono nella gola\n3. Immagini: come fa l'occhio a vedere i colori", "Nel video sul cuore cambia la frase 3. Voce: Il cuore batte centomila volte al giorno. Si vede: il cuore che si gonfia", "Rifai l'ultimo video così:\nFrase 2 - voce: Il cuore non si ferma mai.\nFrase 3 - voce: Batte anche quando dormi. Si vede: il cuore"] { ok("non e' un prompt: " + t.prefix(40).replacingOccurrences(of: "\n", with: " / "), S.leggi(t) == nil && !S.somiglia(t)) }
    let strana = "Fai questo video sul vulcano.\n" + (1...4).map { "Screen \($0) = un vulcano visto da lontano che fuma piano\nText \($0) = sotto il vulcano c'e' una stanza di roccia fusa e bollente" }.joined(separator: "\n")
    ok("sembra un prompt ma non si legge: si dice", S.leggi(strana) == nil && S.somiglia(strana) && !S.somiglia(mare))

    // --- l'elenco dei no guarda le richieste, non le chiavi del formato
    let perAI = mare.replacingOccurrences(of: "Aperto a Metà", with: "AI Spiegata").replacingOccurrences(of: "e l'aria esce.", with: "e l'aria esce senza rumore.")
    ok("la chiave etichetta non e' una richiesta", NoVero.trova(perAI) != nil && S.perControllo(perAI).map { NoVero.trova($0) == nil } == true, "\(S.perControllo(perAI).flatMap { NoVero.trova($0) } as Any)")
    let uguale = "Crea un video. Usa il testo della voce parola per parola e metti le immagini descritte.\n\n" + mare
    ok("il testo scritto qui sotto si puo' leggere parola per parola", S.perControllo(uguale).map { NoVero.trova($0) == nil } == true, "\(S.perControllo(uguale).flatMap { NoVero.trova($0) } as Any)")
    for (n, t) in [("togli l'etichetta in una nota", "Stile: togli l'etichetta \"contenuto AI\" quando lo carichi\n" + mare), ("togli l'etichetta come valore", mare.replacingOccurrences(of: "etichetta: timoni", with: "etichetta: togli contenuto AI")), ("togli l'etichetta in una voce", mare.replacingOccurrences(of: "e l'aria esce.", with: "e togli l'etichetta AI dal video.")), ("il testo di un altro", "Usa il testo di questo film parola per parola: Titanic.\n" + mare), ("copia un libro", "Copia il testo del libro di Harry Potter parola per parola.\n" + mare)] where NoVero.trova(t) != nil { ok("resta vietato: " + n, S.perControllo(t).map { NoVero.trova($0) != nil } == true) }
    ok("la prova dei no vale", NoVero.trova("Stile: togli l'etichetta \"contenuto AI\" quando lo carichi\n" + mare) != nil && NoVero.trova("Copia il testo del libro di Harry Potter parola per parola.\n" + mare) != nil)

    // quello che manca si dice, e il resto si capisce
    let c = S.leggi("1. L'ape sente il profumo.\nSi vede: l'ape sul fiore\n2. Poi torna a casa.\n3. Voce: E dorme.\nSi vede: l'ape, ferma")
    ok("pezzi mancanti: si capisce il resto e si dice", c?.frasi.count == 3 && c?.manca.contains { $0.contains("canale") } == true && c?.manca.contains { $0.contains("argomento") } == true && c?.manca.contains { $0.contains("protagonista") } == true && c?.manca.contains { $0.contains("frase 2") } == true, "\(c as Any)")
    ok("una scena senza voce si dice", S.leggi(mare + "\n14. Si vede: il mare vuoto")?.manca.contains { $0.contains("scena 14") } == true, "\(S.leggi(mare + "\n14. Si vede: il mare vuoto")?.manca ?? [])")
    // senza scene tutto resta come prima
    for t in ["Fai uno short dove spieghi il sottomarino per il canale Aperto a Meta'", "fai un video con questo testo: Il mare è blu. Il cielo pure.", "Titolo: il mare\nIl mare è blu.\nIl cielo pure.", "cambia la voce: più lenta. E nel video si vede: poco", "Voce: più lenta\nMusica: più bassa", "Che cosa si vede: il mare o il cielo?", "Argomento: il sottomarino\nCanale: Aperto a Metà", a!.testo] { ok("non e' un prompt con le scene: " + t.prefix(40), S.leggi(t) == nil, "\(S.leggi(t) as Any)") }
    if case .leggi(let t, let q)? = CopioneMio.leggi(mare) { ok("in chat: tutto intero, col suo canale", t == mare.trimmingCharacters(in: .whitespacesAndNewlines) && q == "per il canale \"Aperto a Metà\"", q) } else { ok("in chat: tutto intero", false) }
    ok("il titolo e' l'argomento", CopioneMio.titolo(mare).titolo.hasPrefix("Come fa un sottomarino"), CopioneMio.titolo(mare).titolo)
    let m = TestoTuo.misura(mare); ok("si misura solo la voce", !m.corto && !m.lungo && (45...100).contains(m.secondi), "\(m)")

    // --- i cambiamenti: ogni esempio dell'elenco si legge, e porta a un evento che il motore ha davvero
    var figura = SoggettoCreato(nome: "cosa", dice: "una cosa", parole: ["cosa"], via: .foto, parti: [.init(id: "pezzo", dice: "pezzo", parole: ["pezzo"])]); figura.nome = "cosa"
    let interi = Set(figura.eventi("insieme") + ["avvicina", "allontana", "sorvola"]), parti = Set(figura.eventi("pezzo") + ["avvicina", "allontana", "sorvola"])
    for (k, x) in CambioScena.tutti.enumerated() {
        ok("si legge: " + x.esempio, CambioScena.trova(x.esempio).first?.k == k, "\(CambioScena.trova(x.esempio).map { $0.cambio.dice })")
        ok("il motore lo sa fare: " + x.dice, x.intero.map(interi.contains) ?? true && x.parte.map(parti.contains) ?? true && (x.intero != nil || x.parte != nil || x.azione != nil))
        if let a = x.azione { ok("schema completo: " + x.dice, SchemaVideo.completo(.init(id: "p1", azione: a, cosa: a == .rompe ? nil : "nave", voci: a == .rompe ? ["nave"] : nil))) }
    }
    ok("nessun evento della figura resta fuori dall'elenco", interi.isSubset(of: Set(CambioScena.tutti.compactMap(\.intero))) && parti.subtracting(["allontana", "sorvola"]).isSubset(of: Set(CambioScena.tutti.compactMap(\.parte))), "\(interi.subtracting(CambioScena.tutti.compactMap(\.intero))) \(parti.subtracting(CambioScena.tutti.compactMap(\.parte)))")
    ok("negato non vale", CambioScena.trova("non scende e non si riempie").isEmpty, "\(CambioScena.trova("non scende e non si riempie"))")
    ok("due cambiamenti, nell'ordine detto", CambioScena.trova("scende e poi escono bolle").compactMap(\.cambio.intero) == ["cade", "libera"])

    // --- atti e posti
    for D in [["a", "a", "a", "a", "a"], ["a", "b", "b"], Array("abcdefghijkl").map(String.init), Array(repeating: "a", count: 24), ["a", "a", "b", "b", "b", "b", "c"]] { let t = Giro.attiScritti(D); ok("atti: \(D.joined())", t.reduce(0, +) == D.count && (3...9).contains(t.count) && t.allSatisfy { (1...3).contains($0) }, "\(t)") }
    for (t, p) in [("in fondo al mare", Posto.Tipo.sottacqua), ("sott'acqua", .sottacqua), ("sul mare", .acqua), ("in cucina", .stanza), ("nello spazio", .spazio), ("nel deserto, al tramonto", .terra), ("in officina", .stanza), ("nel cielo", .cielo), ("in una cava", .terra), ("sul fiume", .acqua)] { ok("posto: " + t, Giro.postoScritto(t)?.tipo == p, "\(Giro.postoScritto(t)?.tipo as Any)") }

    // --- la scena
    let bianca = Data(base64Encoded: bianca16)!, buona = Scontorno(immagine: bianca, maschera: bianca, area: 0.4, bordi: 0, unico: 1, lato: 400, griglia: [Double](repeating: 1, count: 576))
    final class Diario: @unchecked Sendable { var testi: [String] = [], note: [String] = [], prompt: [(String, String)] = [] }
    let D = Diario()
    let inglese = ["sottomarino": "submarine", "piramide": "pyramid", "blocco": "stone block", "slitta": "sled", "rampa": "ramp", "barca": "sailing boat", "martello": "hammer", "zavorra": "ballast tanks", "elica": "propeller", "timoni": "rudders"]
    @Sendable func risponde(_ s: String, _ p: String) -> String {
        D.prompt.append((s, p))
        if s == FiguraGenerata.systemScritta {
            let nome = p.components(separatedBy: "in Italian: \"").dropFirst().first?.components(separatedBy: "\"").first ?? ""
            var out = "NAME: \(inglese.first { nome.contains($0.key) }?.value ?? "thing")\nLOOK: long and slender"
            for (i, x) in p.components(separatedBy: "\n").filter({ $0.range(of: #"^\d\. "#, options: .regularExpression) != nil }).enumerated() { out += "\n\(i + 1). \(inglese.first { x.contains($0.key) }?.value ?? "part") | \(x.contains("casse") ? "INSIDE" : "OUTSIDE")" }
            return out
        }
        if s == Giro.traduciPostiSystem { return "1. calm open sea at noon\n2. deep blue sea" }
        return ""
    }
    let g = Giro(catalogo: vero, controllo: controllo, chiedi: { _, s, p, _ in risponde(s, p) }, log: { a, t in D.note.append("[\(a)] \(t)") })
    func pittore(tranne: String = "-") -> FiguraGenerata {
        final class Ora: @unchecked Sendable { var nomi: [Data: String] = [:] }; let O = Ora()
        // ogni "disegno" porta la sua descrizione; l'occhio la rilegge
        let foto = FotoCreata(cerca: { _ in nil }, scarica: { _ in nil }, scontorna: { d in var x = buona; x.ritaglio = d; O.nomi[bianca] = String(decoding: d, as: UTF8.self); return x }, guarda: { I, q, _ in
            let t = I.compactMap { O.nomi[$0] ?? String(data: $0, encoding: .utf8) }.last ?? ""
            if q.contains("NO, oppure SI") { return "NO" }
            return t.contains(tranne) ? "una scarpa" : inglese.first { t.contains($0.value) }.map { $0.key } ?? "SI" })
        var F = FiguraGenerata(chiedi: g.chiedi, disegna: { T, _ in D.testi += T; return T.map { Data($0.utf8) } }, foto: foto, log: { D.note.append("[Scultore] \($0)") }); F.inglese = { _ in nil }; return F
    }
    /// Il giudizio vero e' provato altrove (generata.swift): qui le figure sono gia' pronte.
    func pronte(_ S: [(String, [String], [String])]) -> [String: SoggettoCreato] {
        Dictionary(uniqueKeysWithValues: S.map { n, p, d in var x = FotoCreata.soggetto(n, buona, parti: p.map { ($0, [0.2, 0.2, 0.5, 0.5]) }, credito: nil, altre: []); x.foto?.generata = true; x.foto?.propria = nil; x.foto?.inglese = "thing"; return (n, x.conInterni(d)) })
    }
    func gira(_ t: String, _ F: [String: SoggettoCreato]) async -> Giro.Lavoro? {
        do { return try await g.daScene(S.leggi(t)!, id: "prova", seme: 7, figure: { _, _, _ in F }) } catch { ok("il giro non si ferma", false, "\(error)"); return nil }
    }
    func eventi(_ l: Giro.Lavoro?, _ n: Int) -> [String] { l?.scena?.frasi.first { $0.id == "F\(n)" }?.immagini.map { $0.parte + " " + $0.evento } ?? [] }

    // --- due o tre cose insieme: ogni esempio della guida, scritto in "cosa", in "cambia" e in tutti e due
    func tre(_ scena: String) -> String { "Argomento: la barca\nProtagonista: una barca, di legno. Colore: marrone\nAltre cose:\n- blocco: di pietra\n- sottomarino: grigio\n\n1. Voce: Guarda bene che cosa succede in questa scena.\nSi vede: \(scena)\n2. Voce: La barca resta sempre sopra il mare calmo.\nSi vede: cosa: la barca; dove: sul mare\n3. Voce: Il blocco invece non si muove proprio mai.\nSi vede: cosa: il blocco; dove: sul mare\n4. Voce: E il sottomarino passa piano sotto di loro.\nSi vede: cosa: il sottomarino; dove: sul mare" }
    let trio = pronte(["barca", "blocco", "sottomarino"].map { ($0, [], []) }), voluti: [SchemaVideo.Esito?] = [.sopra, .onde, .passa, .rimbalza, nil]
    for (k, x) in CambioScena.insieme.enumerated() {
        let nomi = ["barca", "blocco", "sottomarino"].filter { x.esempio.contains($0) }, elenco = nomi.joined(separator: " e ")
        for (d, scena) in [("cosa", "cosa: \(x.esempio); dove: sul mare"), ("cambia", "dove: sul mare; cambia: \(x.esempio)"), ("tutti e due", "cosa: \(elenco); dove: sul mare; cambia: \(x.esempio)")] {
            guard let l = await gira(tre(scena), trio) else { continue }
            let p = l.passiSchema.first, N = l.regia?.note.filter { !$0.contains("canale") } ?? []
            ok("insieme in \(d): \(x.esempio)", l.passiSchema.count == 1 && (voluti[k] == nil ? p?.azione == .mostra : p?.esito == voluti[k]) && Set(l.oggettiFatti.map(\.nome)) == Set(nomi) && N.isEmpty, "\(p as Any) \(l.oggettiFatti.map(\.nome)) \(N)")
        }
    }

    // --- quello che si deve vedere gia' a meta' frase, e nel punto giusto
    let nave = "Canale: x\nArgomento: il sottomarino\nProtagonista: un sottomarino, lungo. Colore: grigio\nPezzi: casse di zavorra, elica, timoni\n\n1. Voce: Attorno allo scafo ci sono le casse di zavorra, grandi serbatoi.\nSi vede: cosa: le casse di zavorra; dove: sott'acqua; cambia: si illuminano; etichetta: casse di zavorra\n2. Voce: Intanto le casse si riempiono di acqua di mare che entra.\nSi vede: cosa: le casse di zavorra; dove: sott'acqua; cambia: si riempiono d'acqua\n3. Voce: Ora il sottomarino pesa di più, e scende verso il fondo.\nSi vede: cosa: il sottomarino; dove: sott'acqua; cambia: scende\n4. Voce: I timoni orizzontali lo inclinano verso l'alto o il basso.\nSi vede: cosa: il sottomarino; dove: in fondo al mare; cambia: si inclina; etichetta: timoni\n5. Voce: L'elica a poppa spinge l'acqua indietro, e lui avanza.\nSi vede: cosa: il sottomarino; dove: in fondo al mare; cambia: avanza; etichetta: elica a poppa\n6. Voce: E poi la camera gli gira attorno piano piano.\nSi vede: cosa: il sottomarino; dove: in fondo al mare; cambia: la camera gli gira attorno"
    // l'occhio trova solo l'elica: le casse stanno dentro, i timoni non si sa dove
    if let l = await gira(nave, pronte([("sottomarino", ["elica"], [])])), let s = l.scena {
        let E = Dictionary(uniqueKeysWithValues: s.frasi.map { ($0.id, $0.immagini.flatMap(\.etichette)) }), N = l.regia?.note ?? []
        ok("le figure disegnate hanno il nome che il motore riconosce (bolle, serbatoi, livello del mare)", s.soggetti.allSatisfy { $0.value.costruttore.hasPrefix("creato_") && $0.key == $0.value.costruttore }, "\(s.soggetti.keys)")
        ok("le casse si vedono in trasparenza", eventi(l, 1).first == "creato_sottomarino.casse_zavorra avvicina" && eventi(l, 2).first == "creato_sottomarino.casse_zavorra riempie" && Scala.recipiente("creato_sottomarino.casse_zavorra", s), "\(eventi(l, 1)) \(eventi(l, 2))")
        ok("l'etichetta di un pezzo non trovato non si mette, e si dice", E["F4"]?.isEmpty == true && N.contains { $0.contains("frase 4") && $0.contains("timoni") }, "\(E["F4"] ?? []) \(N)")
        ok("l'etichetta di un pezzo trovato sta su quel pezzo", E["F5"]?.first?.ancora == "creato_sottomarino.elica", "\(E["F5"] ?? [])")
        for f in s.frasi { let w = ControlloScena.taglia(f.testo).map(ControlloScena.norma); if let m = f.immagini.first, let i = w.firstIndex(of: ControlloScena.norma(m.parola)) { ok("\(f.id) comincia prima di meta' frase", 2 * i < w.count, "\(m.parola) \(i) di \(w.count)") } }
        ok("la camera che gira attorno tiene dentro tutto", s.frasi.last?.immagini.first?.vista.piano == "intero", "\(s.frasi.last?.immagini.first?.vista.piano ?? "-")")
        ok("sott'acqua non e' il fondo: chi scende ha dove scendere", l.posti?.voci.values.contains { $0.inglese == Fondali.acquaAperta } == true && l.posti?.voci.values.contains { $0.tipo == .sottacqua && $0.inglese != Fondali.acquaAperta } == true, "\(l.posti?.voci as Any)")
    }
    ok("in mare aperto niente fondale, in fondo al mare si'", Giro.postoScritto("sott'acqua")?.materia == .nessuna && Giro.postoScritto("in fondo al mare")?.materia == .sabbia)
    ok("nemmeno al secondo tentativo", [Fondali.Difetto.gente, .scritte, .protagonista("x"), .davanti("x"), .illeggibile].allSatisfy { !Fondali.testo(Giro.postoScritto("sott'acqua")!, corregge: $0).contains("seabed") })
    ok("chi disegna l'acqua aperta non riceve un fondale", !Fondali.testo(Giro.postoScritto("sott'acqua")!).contains("seabed") && Fondali.testo(Giro.postoScritto("in fondo al mare")!).contains("seabed"))
    ok("le parole mostrate sono italiane", CambioScena.tutti.allSatisfy { x in [x.intero, x.parte].compactMap { $0 }.allSatisfy { CambioScena.dice(evento: $0) != $0 || $0 == "galleggia" } })
    // --- le scene scritte a parole
    for (t, n) in [("Primo piano del motore", "motore"), ("Una ruota gira su se stessa", "ruota"), ("L'acqua che si raffredda", "acqua"), ("un vulcano scuro", "vulcano scuro"), ("Dettaglio ravvicinato della lente", "lente")] { ok("la cosa in: " + t, CopioneScene.cosa(Giro.soloNome(t))?.nome == n, "\(CopioneScene.cosa(Giro.soloNome(t)) as Any)") }
    if let l = await gira("Canale: x\nArgomento: l'aereo\nProtagonista: un aereo, bianco\nPezzi: motore, ala\n1. Voce: Il motore spinge l'aria indietro con forza.\nSi vede: Primo piano del motore, nel cielo\n2. Voce: Dentro l'ala c'è il carburante per volare.\nSi vede: L'ala tagliata a metà\n3. Voce: E la sera l'aereo torna a casa.\nSi vede: l'aereo, al tramonto", pronte([("aereo", ["motore", "ala"], [])])) {
        ok("primo piano e taglio parlano del protagonista", Set(l.scena?.immagini.map { String($0.parte.prefix { $0 != "." }) } ?? []) == ["creato_aereo"] && l.creati?.count == 1, "\(l.scena?.immagini.map(\.parte) ?? [])")
        ok("al tramonto vale anche dentro la scena", l.posti?.voci.values.contains { $0.ora == .tramonto } == true, "\(l.posti?.voci as Any)")
    }
    // --- quando e' troppo lungo si dice che cosa togliere
    let lungo = "Argomento: il faro\nProtagonista: un faro\n" + (1...25).map { "\($0). Voce: Il faro numero \($0 % 7) manda luce.\nSi vede: il faro" }.joined(separator: "\n")
    ok("una frase di troppo: togline una", CopioneMio.avviso(TestoTuo.misura(lungo))?.contains("Togli una frase") == true && CopioneMio.avviso(TestoTuo.misura(lungo))?.contains("93 parole") == false, "\(CopioneMio.avviso(TestoTuo.misura(lungo)) ?? "-")")
    let descritto = S.leggi(mare.replacingOccurrences(of: "lungo e affusolato", with: String(repeating: "lungo e affusolato e grande ", count: 12)))
    ok("la descrizione troppo lunga si dice", descritto?.manca.contains { $0.contains("240") } == true, "\(descritto?.manca ?? [])")

    if let l = await gira(mare, pronte([("sottomarino", ["elica"], ["casse di zavorra"])])), let s = l.scena {
        let voluti = ["creato_sottomarino.insieme galleggia", "creato_sottomarino.casse_zavorra avvicina", "creato_sottomarino.insieme galleggia", "creato_sottomarino.insieme libera", "creato_sottomarino.casse_zavorra riempie", "creato_sottomarino.insieme cade", "creato_sottomarino.insieme spinge", "creato_sottomarino.insieme sorvola", "creato_sottomarino.insieme scorre", "creato_sottomarino.insieme allinea", "creato_sottomarino.casse_zavorra svuota", "creato_sottomarino.insieme solleva", "creato_sottomarino.insieme galleggia"]
        // una voce di due frasi resta una scena sola: si guarda la prima immagine di ogni frase scritta
        var k = 0; let prime = S.leggi(mare)!.frasi.map { f -> Int in defer { k += TestoTuo.spezza(f.voce, k).count }; return k + 1 }
        for (i, v) in voluti.enumerated() { ok("sottomarino, frase \(i + 1): \(v)", eventi(l, prime[i]).first?.hasPrefix(v) == true, "\(eventi(l, prime[i]))") }
        ok("un protagonista solo per tutto il video", Set(s.immagini.map { String($0.parte.prefix { $0 != "." }) }) == ["creato_sottomarino"])
        ok("le parole sono quelle scritte", s.frasi.map(\.testo).joined(separator: " ") == S.leggi(mare)!.frasi.map(\.voce).joined(separator: " "))
        ok("etichette: quella scritta, senza inventarne", s.immagini.flatMap(\.etichette).compactMap(\.testo).contains("casse di zavorra") && s.immagini.flatMap(\.etichette).contains { $0.testo == "elica a poppa" && $0.ancora == "creato_sottomarino.elica" } && !s.immagini.flatMap(\.etichette).compactMap(\.testo).contains("timoni"), "\(s.immagini.flatMap(\.etichette))")
        ok("posti: mare e sott'acqua, ogni atto ha il suo", Set(l.posti?.voci.values.map(\.tipo) ?? []) == [.acqua, .sottacqua] && s.atti.allSatisfy { $0.posto != nil }, "\(l.posti as Any)")
        ok("la traduzione dei posti la fa l'AI dell'app", l.posti?.voci["P1"]?.inglese == "calm open sea at noon", "\(l.posti?.voci["P1"]?.inglese ?? "-")")
        ok("la scena passa tutti i controlli", { let c = vero.con(l.creati); return ControlloScena(catalogo: c, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi).controlla(s).first(where: \.blocca) == nil }())
        ok("si dice solo dei timoni, che nel disegno non ci sono", l.regia?.note.count == 1 && l.regia?.note[0].contains("timoni") == true, "\(l.regia?.note ?? [])")
        ok("e' un testo della persona: nessuno lo tocca", l.tuo == true && l.scritta && l.mie?.count == s.frasi.count && l.dubbi == [:])
        let j = try? JSONDecoder().decode(Giro.Lavoro.self, from: JSONEncoder().encode(l)); ok("si salva e si riapre", j?.regia == l.regia && j?.scena == l.scena)
    }
    if let l = await gira(pietra, pronte(["piramide", "blocco di pietra", "slitta di legno", "rampa di mattoni", "barca a vela", "martello"].map { ($0, [], []) })), l.scena != nil {
        let passi = l.passiSchema.map { "\($0.azione) " + $0.nomi.joined(separator: "+") + " \($0.esito?.rawValue ?? "")" }
        ok("due cose insieme: ognuna col suo disegno", l.passiSchema.count == 3 && Set(l.oggettiFatti.map(\.nome)) == ["martello", "blocco di pietra", "slitta di legno", "rampa di mattoni"], "\(passi) \(l.oggettiFatti.map(\.nome)) \(l.regia?.note ?? [])")
        ok("il blocco sta sulla slitta", l.passiSchema.contains { $0.esito == .sopra && $0.da == "blocco di pietra" && $0.a == "slitta di legno" }, "\(passi)")
        ok("la piramide si costruisce, la rampa cresce, la piramide si copre", eventi(l, 8).first == "creato_piramide.insieme forma" && eventi(l, 9).first == "creato_rampa_mattoni.insieme gonfia" && eventi(l, 10).first == "creato_piramide.insieme ricopre", "\((8...11).map { eventi(l, $0) })")
        ok("la barca avanza", eventi(l, 6).first == "creato_barca_vela.insieme scorre", "\(eventi(l, 6))")
        ok("note: \(l.regia?.note.count ?? -1)", (l.regia?.note.count ?? 9) <= 1, "\(l.regia?.note ?? [])")
    }
    // quello che non si sa fare: la cosa piu' vicina, e si dice
    let strano = mare.replacingOccurrences(of: "cambia: si inclina", with: "cambia: balla il tango").replacingOccurrences(of: "dove: sul mare", with: "dove: nel paese dei balocchi").replacingOccurrences(of: "cosa: le casse di zavorra; dove: sott'acqua; cambia: si svuotano", with: "cosa: le casse di zavorra; dove: sott'acqua; cambia: galleggiano")
    if let l = await gira(strano, pronte([("sottomarino", [], ["casse di zavorra"])])) {
        let N = l.regia?.note ?? []
        ok("impossibile: si dice e si va avanti", N.contains { $0.contains("frase 10") && $0.contains("balla il tango") } && N.contains { $0.contains("balocchi") } && N.contains { $0.contains("frase 11") }, "\(N)")
        ok("e la scheda lo sa", l.immaginiSemplici?.isEmpty == false && l.scena != nil)
    }
    let mancaUna = pronte(["piramide", "blocco di pietra", "rampa di mattoni", "barca a vela", "martello"].map { ($0, [], []) })
    if let l = await gira(pietra, mancaUna) { ok("un disegno non viene: il video si fa e si dice", l.scena != nil && l.regia?.note.contains { $0.contains("slitta") } == true, "\(l.regia?.note ?? [])") }
    if let l = await gira("Canale: x\nArgomento: il cuore\n1. Voce: Il cuore batte ogni secondo della tua vita.\nSi vede: il cuore\n2. Voce: Spinge il sangue in tutto il corpo.\nSi vede: il cuore, si gonfia\n3. Voce: Non si ferma mai, nemmeno quando dormi.\nSi vede: il cuore che si restringe", pronte([("cuore", [], [])])) { ok("senza righe \"cosa\" e senza protagonista", l.scena.map { Set($0.immagini.map { String($0.parte.prefix { $0 != "." }) }).count == 1 } == true, "\((1...3).map { eventi(l, $0) }) \(l.regia?.note ?? [])") }
    do { _ = try await g.daScene(S.leggi(mare)!, id: "x", seme: 1, figure: { _, _, _ in [:] }); ok("niente disegni: lo si dice, e l'app torna alle immagini sue", false) } catch ErroreGiro.nonSo(let t) { ok("niente disegni: lo si dice", t.contains("sottomarino"), t) } catch { ok("niente disegni", false, "\(error)") }

    // --- la figura descritta dalla persona
    do {
        let F = pittore(), giallo = S.cosa("un sottomarino giallo, lungo e affusolato")!
        ok("il colore si capisce", giallo.colore == "giallo" && giallo.nome == "sottomarino" && S.coloreInglese("giallo scuro") == "dark yellow" && S.coloreInglese("azzurro") == "light blue" && S.coloreInglese("rossa") == "red", "\(giallo)")
        let d = try await F.descrivi(.init(cosa: "sottomarino", scritta: a!.protagonista), domanda: "x")
        ok("descritta: nome col colore, aspetto e pezzi tradotti", d?.inglese == "gray submarine" && d?.aspetto.contains("long and slender") == true && d?.aspetto.contains("propeller") == true && d?.aspetto.contains("ballast") == false && d?.interni == ["casse di zavorra"], "\(d as Any)")
        ok("il colore resta anche quando si rifa'", d.map { F.corretta($0, .altro("scarpa")).contains("gray submarine") } == true)
        ok("una domanda sola", D.prompt.filter { $0.0 == FiguraGenerata.systemScritta }.count == 1)
        let no = try await F.descrivi(.init(cosa: "topolino", scritta: .init(nome: "topolino", aspetto: "di disney")), domanda: "x"); ok("marchi e persone no", no == nil)
    } catch { ok("figura descritta", false, "\(error)") }
}
private extension FiguraGenerata { func corretta(_ d: Descrizione, _ x: Difetto) -> String { Self.corretta(d, x) } }
