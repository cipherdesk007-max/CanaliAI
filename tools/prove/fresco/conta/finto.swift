import Foundation

/// Il "modello" della conta: risponde come risponderebbe un modello che lavora bene, e scrive ogni chiamata. Le DOMANDE sono quelle vere
/// dell'app (le costruiscono i file veri); le RISPOSTE sono scritte a mano, lunghe come quelle attese dai formati richiesti.
actor Registratore: LLMEngine {
    nonisolated let name = "conta"
    struct Chiamata: Codable { var chi: String, sistema: String, domanda: String, risposta: String, tetto: Int, passo: String, modello: String, inizio: Bool }
    var fatte: [Chiamata] = []
    var intoppi = false                 // primo copione con una frase falsa e un voto basso del Critico
    private var volte: [String: Int] = [:]
    private var nuovo = true
    /// Tra un video e l'altro l'app toglie il modello dalla memoria (AppStore.createProject): si ricarica e rilegge tutto.
    func nuovoVideo() { nuovo = true }
    func riparti(intoppi i: Bool) { fatte = []; volte = [:]; intoppi = i }

    func complete(system: String, prompt: String) async throws -> String {
        let (chi, r) = rispondi(system, prompt)
        fatte.append(.init(chi: chi, sistema: system, domanda: prompt, risposta: r, tetto: Self.tetto, passo: Self.passo, modello: Self.passo.isEmpty ? "9B" : "2B", inizio: nuovo))
        nuovo = false
        return r
    }
    #if PRIMA
    static var tetto: Int { 1000 }
    static var passo: String { "" }
    #else
    static var tetto: Int { min(1000, PassoAI.tetto) }
    static var passo: String { PassoAI.semplice ? "semplice" : "" }
    #endif

    private func rispondi(_ s: String, _ p: String) -> (String, String) {
        func n(_ k: String) -> Int { volte[k, default: 0] += 1; return volte[k]! }
        if s.hasPrefix("Sei lo stratega") { return ("Stratega", p.contains("Proponi 1 ") ? Testi.idea : Testi.idee) }
        if s.hasPrefix("Sei l'art director") { return ("Art director", #"{"look": "cinematic", "mood": "mysterious", "hook": "domanda"}"#) }
        if s.hasPrefix("Sei uno sceneggiatore di YouTube") || s.hasPrefix("Sei uno sceneggiatore. ") {
            let k = n("copione")
            return ("Sceneggiatore", intoppi && k == 1 ? Testi.copioneSbagliato : Testi.copione)
        }
        if s.hasPrefix("Sei un critico") { return ("Critico", intoppi ? #"{"score": 6, "feedback": "Il gancio e' debole: apri con i 35 grammi e rendi piu' concreta la frase 5."}"# : #"{"score": 8, "feedback": ""}"#) }
        if s.hasPrefix("Correggi una frase") { return ("Correzione di una frase", "In ogni litro di acqua di mare ci sono in media 35 grammi di sale.") }
        if s.hasPrefix("Migliori") { return ("Ritocco del copione", "1| Un litro di mare ha 35 grammi di sale: da dove arriva?\n5| Il Sole fa evaporare l'acqua, ma il sale resta nel mare. [6]") }
        if s.hasPrefix("Sei il regista") { return ("Regista", Testi.regia(p)) }
        if s.hasPrefix("Scrivi le parole grandi") { return ("Copertinista", "1. 35 GRAMMI PER LITRO\n2. IL SALE RESTA\n3. MILIONI DI ANNI\n4. ROCCE NEL MARE\n5. IL SOLE EVAPORA") }
        if s.hasPrefix("Sei un traduttore") { return ("Traduttore", Testi.traduci(p)) }
        if s.hasPrefix("Sei l'autore di video YouTube divulgativi che") { return ("Scaletta", Testi.scaletta) }
        if s.hasPrefix("Sei l'autore di video YouTube divulgativi. ") { return ("Capitolo", Testi.capitolo(n("capitolo") - 1)) }
        fatalError("domanda senza risposta pronta: \(s.prefix(200))")
    }
}

enum Testi {
    static let tema = "Perche' il mare e' salato"
    static let fatti = ["Il mare contiene in media 35 grammi di sale per ogni litro d'acqua, soprattutto cloruro di sodio, lo stesso sale che si usa in cucina.",
        "La pioggia e' leggermente acida e scioglie piano piano i sali minerali contenuti nelle rocce delle montagne e delle colline.",
        "I fiumi trasportano fino al mare i sali disciolti da centinaia di milioni di anni, anche se la loro acqua sembra dolce.",
        "Un'altra parte dei sali arriva dalle sorgenti calde che si trovano sul fondo degli oceani, vicino ai vulcani sottomarini.",
        "L'acqua dei fiumi contiene meno di un grammo di sali per litro, troppo poco perche' la lingua se ne accorga.",
        "Quando il Sole scalda la superficie, l'acqua evapora e torna in cielo come vapore, mentre il sale resta nel mare.",
        "Il Mar Morto contiene circa 340 grammi di sali per litro: per questo le persone galleggiano senza nuotare.",
        "Il Mar Baltico e' molto meno salato della media, perche' riceve tanta acqua dolce dai fiumi e ne evapora poca.",
        "La salinita' media degli oceani resta quasi costante, perche' una parte dei sali si deposita sul fondo e forma nuove rocce.",
        "Bere acqua di mare disidrata: per eliminare il sale in piu' i reni usano piu' acqua di quella che si e' bevuta."]
        .enumerated().map { Grounding.Fact(title: "Acqua di mare", text: $0.element, article: 0, index: $0.offset, url: "https://it.wikipedia.org/wiki/Acqua_di_mare") }

    static let idea = #"{"topics": ["Perche' il mare e' salato"]}"#
    static let idee = #"{"topics": ["Perche' il mare e' salato", "Come fanno le balene a dormire senza annegare", "Il fiume che scorre sotto il mare Nero", "Perche' il Mar Morto ti tiene a galla"]}"#
    private static let righe = ["Perche' il mare e' salato e i fiumi no?", "La pioggia scioglie piano i sali nascosti nelle rocce delle montagne. [2]", "I fiumi li portano al mare da centinaia di milioni di anni. [3]",
        "Altro sale arriva dalle sorgenti calde sul fondo degli oceani. [4]", "Il Sole fa evaporare l'acqua, ma il sale resta li'. [6]", "Cosi' oggi ogni litro contiene in media 35 grammi di sale. [1]",
        "Segui il canale per altri segreti del mare."]
    private static func json(_ r: [String]) -> String {
        #"{"youtubeTitle": "Perche' il mare e' salato", "description": "La pioggia scioglie i sali delle rocce e i fiumi li portano al mare. Ecco perche' un litro contiene 35 grammi di sale. #mare #scienza #curiosita", "tags": ["mare", "sale", "oceani", "fiumi", "scienza", "natura"], "lines": ["#
            + r.map { "\"\($0)\"" }.joined(separator: ", ") + "]}"
    }
    static let copione = json(righe)
    static let copioneSbagliato = json(righe.map { $0.replacingOccurrences(of: "35 grammi", with: "90 grammi") })

    static func regia(_ p: String) -> String {
        let n = p.components(separatedBy: "Devono esserci esattamente ").last.flatMap { Int($0.prefix { $0.isNumber }) } ?? 7
        let stili = ["reveal", "flythrough", "city", "turntable", "orbs", "flythrough", "orbs"], titoli = ["Il mare salato", "Sali nelle rocce", "Milioni di anni", "Sorgenti calde", "", "35 grammi", "Segui il canale"]
        return "{\"shots\": [" + (0..<n).map { i in
            let s = stili[i % 7], forma = s == "reveal" || s == "turntable" ? "\"hero\": \"\(i == 0 ? "sphere" : "crystal")\", " : ""
            return "{\"style\": \"\(s)\", \(forma)\"title\": \"\(titoli[i % 7])\", \"subtitle\": \"\"}"
        }.joined(separator: ", ") + "]}"
    }
    static let scaletta = #"{"youtubeTitle": "Perche' il mare e' salato? Spiegato da zero", "description": "Da dove arriva il sale del mare e perche' i fiumi sembrano dolci. Vediamo rocce, pioggia, sorgenti calde e il lavoro del Sole. #mare #scienza #natura", "tags": ["mare", "sale", "oceani", "fiumi", "rocce", "scienza", "natura", "divulgazione"], "chapters": ["Il sale nel mare", "Le rocce e la pioggia", "Il viaggio dei fiumi", "Il Sole fa evaporare", "Il Mar Morto"]}"#
    static func capitolo(_ i: Int) -> String {
        let c = [["Perche' il mare e' salato e i fiumi sembrano dolci?", "In un litro di mare ci sono in media 35 grammi di sale. [1]", "Sono soprattutto cloruro di sodio, il sale della cucina. [1]", "Un fiume invece ne ha meno di un grammo per litro. [5]", "E' troppo poco perche' la lingua se ne accorga. [5]", "Ma da dove arriva tutto questo sale?"],
                 ["Tutto comincia con la pioggia che cade sulle montagne. [2]", "Quest'acqua e' leggermente acida. [2]", "Piano piano scioglie i sali minerali delle rocce. [2]", "Un'altra parte del sale arriva dalle sorgenti calde del fondo. [4]", "Si trovano negli oceani vicino ai vulcani sottomarini. [4]", "E poi chi porta il sale fino al mare?"],
                 ["A portare il sale nel mare sono i fiumi. [3]", "Lo fanno da centinaia di milioni di anni. [3]", "La loro acqua sembra dolce, ma contiene sali disciolti. [3]", "Una parte dei sali poi si deposita sul fondo. [9]", "Li' forma nuove rocce, e la salinita' resta quasi costante. [9]", "Allora perche' il mare resta cosi' salato?"],
                 ["Il segreto del mare salato e' il Sole. [6]", "Scalda la superficie e l'acqua evapora. [6]", "Torna in cielo come vapore, ma il sale resta nel mare. [6]", "Il Mar Baltico riceve tanta acqua dolce e ne evapora poca. [8]", "Per questo e' molto meno salato della media. [8]", "E dove il sale e' tantissimo?"],
                 ["Il Mar Morto e' il caso piu' estremo di mare salato. [7]", "Contiene circa 340 grammi di sali per litro. [7]", "Per questo le persone galleggiano senza nuotare. [7]", "Berla pero' disidrata, come tutta l'acqua di mare. [10]", "I reni usano piu' acqua di quella che hai bevuto. [10]", "Il sale viene dalle rocce: iscriviti al canale per altri segreti."]][i % 5]
        return "{\"lines\": [" + c.map { "\"\($0)\"" }.joined(separator: ", ") + "]}"
    }
    /// Una traduzione che passa i controlli dell'app ed e' lunga come l'originale: qui conta la lunghezza, le parole le prova tools/prove/lingue.
    static func traduci(_ p: String) -> String {
        p.split(separator: "\n").compactMap { r -> String? in
            guard let m = r.range(of: #"^\d+\| "#, options: .regularExpression) else { return nil }
            let f = String(r[m.upperBound...])
            let fermi = Traduttore.numeri(f) + Set(Grounding.names(f)).sorted() + f.split(separator: " ").map(String.init).filter { $0.hasPrefix("http") }
            let vuote = p.contains("spagnolo") ? "la sal que esta en el agua del mar y por eso los rios no tienen una historia como esta pero muy larga".split(separator: " ") : "the salt that is in the water of the sea and it is why you have this story but not from the river".split(separator: " ")
            var t = fermi.joined(separator: " "), k = 0
            while t.count < f.count - 4 { t += (t.isEmpty ? "" : " ") + vuote[k % vuote.count]; k += 1 }
            return r[m] + t
        }.joined(separator: "\n")
    }
}
