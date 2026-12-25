import Foundation

/// Quante voci diverse trova la ricerca per argomenti NON di attualita' (storia, scienza, luoghi): qui finiva quasi sempre solo su Wikipedia.
/// Rete finta: enciclopedia, un giornale locale e un'universita' citati dalla voce, notizie vecchie, archivio scientifico, un forum.
actor Mondo {
    var chieste: [String] = [], spenti: Set<String> = []
    func spegni(_ s: Set<String>) { spenti = s; chieste = [] }
    static func pagina(_ t: String, _ righe: [String], link: String = "") -> Data { Data("<html lang=it><head><title>\(t)</title></head><body><article><h1>\(t)</h1>\(righe.map { "<p>\($0)</p>" }.joined())\(link)</article></body></html>".utf8) }
    static let fari = ["Il faro di Capo Sereno fu costruito nel 1874 su uno scoglio alto 38 metri.", "La lanterna del faro di Capo Sereno era visibile a 22 miglia di distanza.", "Il faro di Capo Sereno resistette alla tempesta del 1911, che distrusse il molo."]
    func rispondi(_ q: URLRequest) throws -> (Int, [String: String], Data) {
        let s = q.url!.absoluteString, h = q.url!.host!, html = ["content-type": "text/html; charset=utf-8"], json = ["content-type": "application/json"]
        chieste.append(s)
        if spenti.contains(h) { throw URLError(.timedOut) }
        if s.hasSuffix("/robots.txt") { return h == "html.duckduckgo.com" ? (200, [:], Data("User-agent: *\nDisallow: /html".utf8)) : (404, [:], Data()) }
        switch h {
        case "it.wikipedia.org":
            if s.contains("list=search") { return (200, json, Data(#"{"query":{"search":[{"title":"Capo Sereno"}]}}"#.utf8)) }
            let testo = (Self.fari + ["Capo Sereno e' un promontorio con un piccolo borgo di pescatori sulla costa.", "Il faro di Capo Sereno fu abitato da quattro famiglie di guardiani fino al 1962.", "Oggi il faro di Capo Sereno ospita una stazione meteorologica automatica."]).joined(separator: "\\n")
            return (200, json, Data(#"{"query":{"pages":[{"title":"Capo Sereno","fullurl":"https://it.wikipedia.org/wiki/Capo_Sereno","extlinks":[{"url":"https://www.costanotizie.example/faro"},{"url":"https://storia.uniesempio.edu/faro"},{"url":"https://www.reddit.com/r/fari/1"},{"url":"https://negozio.example/compra"}],"extract":"\#(testo)"}]}}"#.utf8))
        case "www.costanotizie.example": return (200, html, Self.pagina("Il faro di Capo Sereno compie gli anni", [Self.fari[0], "Il faro di Capo Sereno fu acceso per la prima volta da Pietro Landi, il primo guardiano.", "Secondo l'archivio di stato, il faro di Capo Sereno costo' 90 mila lire."], link: "<p>Fonte: <a href=\"https://archivio.esempio.gov.it/faro-1874\">Archivio di Stato</a></p>"))
        case "storia.uniesempio.edu": return (200, html, Self.pagina("Fari dell'Ottocento: Capo Sereno", [Self.fari[1], "Il faro di Capo Sereno usava una lente di Fresnel alta due metri, arrivata da Parigi.", "Il guardiano del faro di Capo Sereno teneva un registro delle navi."]))
        case "archivio.esempio.gov.it": return (200, html, Self.pagina("Faro di Capo Sereno, atti del 1874", ["Il faro di Capo Sereno costo' 90 mila lire, pagate dal comune in tre anni.", "I lavori del faro di Capo Sereno durarono undici mesi.", "Il progetto del faro di Capo Sereno e' conservato nel fondo dei lavori pubblici."]))
        case "api.gdeltproject.org": return s.contains("italian") && !s.contains("timespan=3m") ? (200, json, Data(#"{"articles":[{"url":"https://giornaleisola.example/faro-restauro","title":"Capo Sereno, il faro restaurato","seendate":"20260301T080000Z"}]}"#.utf8)) : (200, html, Data("niente".utf8))
        case "giornaleisola.example": return (200, html, Self.pagina("Capo Sereno, il faro restaurato", ["Il faro di Capo Sereno e' stato restaurato con 400 mila euro.", Self.fari[2], "Il restauro del faro di Capo Sereno e' durato un anno e ha riaperto la scala interna ai visitatori del borgo."]))
        case "www.reddit.com": return (200, html, Self.pagina("Faro di Capo Sereno infestato", ["Il faro di Capo Sereno e' pieno di fantasmi, lo giuro.", "Il faro di Capo Sereno fu costruito dagli alieni nel 1500.", "Il faro di Capo Sereno e' alto 300 metri."]))
        default: return (404, [:], Data())
        }
    }
}

func provaLargo(_ tmp: URL) async {
    let mondo = Mondo(), c = Cassetto(tmp.appendingPathComponent("largo")), lib = Libreria(tmp.appendingPathComponent("largo.json"))
    var k = 0
    func cerca(_ t: String) async -> Fonti.Esito { k += 1; return await Fonti.cerca(tema: t, lingua: "it-IT", rete: ReteFonti(cassetto: Cassetto(tmp.appendingPathComponent("largo\(k)"))) { try await mondo.rispondi($0) }, libreria: lib, cassetto: c, adesso: adesso) }
    func gruppi(_ e: Fonti.Esito) -> Set<String> { Set(e.fatti.compactMap { $0.da.map { Fiducia.gruppo($0.host) } }) }
    var soli = 0
    let temi = ["Il faro di Capo Sereno", "La storia del faro di Capo Sereno", "Perche' il faro di Capo Sereno resistette alla tempesta", "Capo Sereno"]
    for t in temi { let e = await cerca(t), g = gruppi(e); print("  \(t): \(g.sorted().joined(separator: ", "))"); if g == ["wikipedia.org"] { soli += 1 } }
    print("ARGOMENTI SENZA ATTUALITA' FINITI SOLO SU WIKIPEDIA: \(soli) su \(temi.count)")
    if CommandLine.arguments.contains("misura") { return }
    prova(soli == 0, "ancora solo Wikipedia: \(soli)")
    let e = await cerca(temi[0]), g = gruppi(e), chieste = await mondo.chieste
    prova(g.isSuperset(of: ["costanotizie.example", "uniesempio.edu", "giornaleisola.example"]), "siti: \(g) \(e.scartate) \(chieste.suffix(24))")
    prova(g.contains("esempio.gov.it"), "la fonte prima indicata dall'articolo si apre: \(g)")
    prova(e.fatti.first { $0.text.contains("nel 1874 su uno scoglio") }?.da?.stato == .confermato, "due siti indipendenti = confermato")
    prova(e.fatti.first { $0.text.contains("90 mila lire") }?.da?.stato == .confermato, "confermato dalla fonte prima")
    prova(!e.fatti.contains { $0.text.contains("alieni") || $0.text.contains("fantasmi") }, "un forum non e' un fatto")
    prova(!chieste.contains { $0.contains("duckduckgo.com/html") || $0.contains("negozio.example") && $0.contains("carrello") }, "robots rispettato")
    let presi = Grounding.pick(e.fatti, topic: temi[0])
    print("  dati a chi scrive: \(presi.map { $0.da?.sito ?? "?" })")
    prova(Set(presi.compactMap { $0.da.map { Fiducia.gruppo($0.host) } }).count >= 3, "a chi scrive arrivano fatti di piu' siti")
    // una voce lunghissima non si prende tutti i posti
    let lunga = (0..<60).map { Grounding.Fact(title: "Capo Sereno", text: "Il faro di Capo Sereno nel \(1800 + $0) ebbe \($0 + 3) \(["lampade", "guardiani", "visite", "tempeste", "restauri", "navi"][$0 % 6]) numero \($0 * 7).", article: 0, index: $0, url: "", da: Provenienza(sito: "Wikipedia", host: "it.wikipedia.org", tipo: .enciclopedia, punti: 78), pertinente: true) }
    let spinta = Grounding.pick(lunga + e.fatti.filter { !($0.da?.host.hasSuffix("wikipedia.org") ?? true) }.map { Grounding.Fact(title: $0.title, text: $0.text, article: $0.article + 3, index: $0.index, url: $0.url, da: $0.da, pertinente: $0.pertinente) }, topic: temi[0])
    prova(spinta.filter { $0.da?.sito != "Wikipedia" }.count >= 3, "voce lunga: \(spinta.map { $0.da?.sito ?? "?" })")
    prova(Grounding.pick(lunga, topic: temi[0]).count == 10, "se c'e' solo la voce, si usa tutta")
    prova(!e.soloWikipedia && e.siti.count >= 4, "siti detti: \(e.siti)")
    // tutto il resto spento: resta Wikipedia, e si dice
    await mondo.spegni(["www.costanotizie.example", "storia.uniesempio.edu", "archivio.esempio.gov.it", "api.gdeltproject.org", "giornaleisola.example", "www.ebi.ac.uk"])
    let vuoto = Cassetto(tmp.appendingPathComponent("vuoto"))
    let w = await Fonti.cerca(tema: temi[0], lingua: "it-IT", rete: ReteFonti(cassetto: vuoto) { try await mondo.rispondi($0) }, libreria: Libreria(tmp.appendingPathComponent("v.json")), cassetto: vuoto, adesso: adesso)
    prova(w.soloWikipedia && Fonti.detto(w).contains("solo su Wikipedia"), "resta solo Wikipedia: \(w.siti) \(Fonti.detto(w))")
    prova(Fonti.detto(e).contains("letto su: ") && Fonti.detto(Fonti.Esito()).contains("non ho trovato"), Fonti.detto(e))
    let pmc = Cercatori.leggiScienza(Data(#"{"resultList":{"result":[{"id":"1","source":"MED","title":"Lighthouse lenses.","doi":"10.1/x","journalTitle":"J Optics","firstPublicationDate":"2020-05-01","isOpenAccess":"Y","abstractText":"<h4>Aim</h4>The lens of the old lighthouse was studied for ten years. It focused the light better than any lamp of the time, and sailors saw it from far away."}]}}"#.utf8))
    prova(pmc.count == 1 && pmc[0].testo.hasPrefix("Aim") == false && pmc[0].testo.contains("The lens of the old") && pmc[0].url.absoluteString == "https://europepmc.org/article/MED/1" && pmc[0].sito == "J Optics", "studi: \(pmc)")
}
