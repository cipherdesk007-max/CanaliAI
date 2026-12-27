import Foundation

/// Che cosa scrivere nella finestrella. Solo logica (prove in tools/prove/finestrella).
struct FinestraTesto: Equatable, Sendable {
    var titolo: String
    var sotto: String?
    /// 0...1; nil = niente percentuale
    var frazione: Double?
    var inPausa = false

    struct Momento: Sendable {
        var lavora = false                  // c'e' un lavoro in corso
        var passo: String?                  // la scritta dell'app ("Rendering ...")
        var frazione = 0.0
        var aspettaGPU = false              // qualcuno e' fermo perche' iOS non da' la scheda grafica
        var dietro = false
        var attesa: String?                 // caldo o batteria: vale la regola di sempre
        var mac: String?                    // che cosa sta disegnando il Mac
        var intanto: String?                // il lavoro senza scheda grafica anticipato
        var prova: String?                  // "Prova la finestrella"
    }
    static let pausa = "In pausa: tocca per continuare"

    static func di(_ m: Momento) -> FinestraTesto {
        if let p = m.prova { return .init(titolo: p) }
        let quanto = m.frazione > 0 ? min(1, m.frazione) : nil
        if !m.lavora { return m.mac.map { .init(titolo: "Lavora il Mac", sotto: $0) } ?? .init(titolo: m.dietro ? "Finito: tocca per vedere" : "Nessun lavoro in corso") }
        if let a = m.attesa { return .init(titolo: a, sotto: m.passo, frazione: quanto) }
        if m.aspettaGPU {
            if let i = m.intanto { return .init(titolo: i, sotto: "Per il resto tocca qui", frazione: quanto) }
            if let x = m.mac { return .init(titolo: "Lavora il Mac", sotto: x, frazione: quanto) }
            return .init(titolo: pausa, sotto: m.passo, frazione: quanto, inPausa: true)
        }
        return .init(titolo: m.passo ?? "Sto lavorando", sotto: m.mac, frazione: quanto)
    }
}

/// Finito il lavoro la finestrella non resta li' per sempre: terrebbe sveglia l'app e coprirebbe lo schermo.
struct ChiusuraFinestrella: Sendable {
    /// Da dietro resta un minuto, il tempo di leggere "Finito"; con l'app davanti copre e basta.
    static let dietro = 60.0, davanti = 10.0
    private var da: Date?
    /// Ogni secondo. true = e' ora di chiuderla.
    mutating func tocca(aperta: Bool, serve: Bool, davanti si: Bool, _ ora: Date) -> Bool {
        guard aperta, !serve else { da = nil; return false }
        guard let d = da else { da = ora; return false }
        guard ora.timeIntervalSince(d) >= (si ? Self.davanti : Self.dietro) else { return false }
        da = ora           // se iOS non la chiude si riprova piu' tardi, non ogni secondo
        return true
    }
}

/// Se l'app e' dietro e il prossimo passo vuole la scheda grafica, si fa prima uno che non la usa. Mai se cambierebbe il risultato.
enum OrdineFurbo {
    struct Passo: Equatable, Sendable {
        var id: String
        var usaGPU: Bool
        var pronto = true
        /// Farlo prima degli altri da' lo stesso identico risultato.
        var indipendente = false
    }
    /// `gpu`: la scheda grafica si puo' usare. Con la GPU l'ordine e' sempre quello di partenza.
    static func prossimo(_ passi: [Passo], gpu: Bool) -> Passo? {
        guard let primo = passi.first else { return nil }
        if primo.pronto, gpu || !primo.usaGPU { return primo }
        if gpu { return nil }           // il primo non e' pronto: si aspetta, come sempre
        return passi.dropFirst().first { $0.pronto && !$0.usaGPU && $0.indipendente }
    }
}

/// Il risultato di "Prova la finestrella": una schermata da mandare, senza niente di personale.
struct EsitoFinestrella: Codable, Equatable, Sendable {
    enum Voto: String, Codable, Sendable { case si, no, nonProvato }
    struct Riga: Equatable, Sendable { var nome: String, voto: Voto, testo: String }
    var quando = Date()
    var telefono = "", sistema = "", versione = ""
    var aperta = false
    var problema: String?
    /// iOS ha detto all'app che era uscita (in Multitask di LiveContainer non lo dice)
    var uscita = false
    var finita = false
    /// secondi in cui l'app ha davvero lavorato da dietro, e il buco piu' lungo in cui era ferma
    var viva = 0.0, buco = 0.0
    var modello: Bool?, pagina: Bool?, voce: Bool?, rete: Bool?
    var modelloDavanti: Bool?, paginaDavanti: Bool?
    var nomeVoce = "", secondiVoce = 0.0
    var memoriaDavanti: Int64 = 0, memoriaDietro: Int64 = 0

    /// Un salto dell'orologio di piu' di 4 secondi vuol dire che iOS aveva fermato l'app.
    mutating func battito(dopo secondi: Double) { if secondi > 4 { buco = max(buco, secondi) } else { viva += secondi } }
    var continua: Bool { aperta && viva >= 10 && buco < 5 }

    var righe: [Riga] {
        func v(_ b: Bool?) -> Voto { b.map { $0 ? .si : .no } ?? .nonProvato }
        func gb(_ b: Int64) -> String { b > 0 ? String(format: "%.1f GB", Double(b) / 1_073_741_824) : "?" }
        func grafica(_ b: Bool?, _ prima: Bool?) -> String { b == true ? "continua" : b == false ? (prima == false ? "non va nemmeno con l'app aperta" : "si ferma, riprende quando torni") : "non provato" }
        let app: Voto = !uscita ? .nonProvato : continua ? .si : .no
        return [
            .init(nome: "Finestrella", voto: aperta ? .si : .no, testo: aperta ? "si apre" : (problema ?? "non si apre")),
            .init(nome: "App uscita", voto: app, testo: app == .si ? "continua (\(Int(viva)) secondi di prova)" : app == .no ? (buco >= 5 ? "iOS l'ha fermata per \(Int(buco)) secondi" : "provata solo \(Int(viva)) secondi: resta fuori di piu'") : "iOS non ha avvisato l'app"),
            .init(nome: "Modello AI", voto: v(modello), testo: grafica(modello, modelloDavanti)),
            .init(nome: "3D", voto: v(pagina), testo: grafica(pagina, paginaDavanti)),
            .init(nome: "Voce", voto: v(voce), testo: voce == true ? "continua" + (nomeVoce.isEmpty ? "" : ", \(nomeVoce)") + String(format: " (%.1f s)", secondiVoce) : voce == false ? "si ferma" : "non provato"),
            .init(nome: "Internet", voto: v(rete), testo: rete == true ? "continua" : rete == false ? "non risponde" : "non provato"),
            .init(nome: "Memoria", voto: memoriaDietro > 0 ? .si : .nonProvato, testo: "\(gb(memoriaDavanti)) con l'app aperta, \(gb(memoriaDietro)) fuori"),
        ]
    }
    /// Una frase sola che dice com'e' andata.
    var insomma: String {
        if !uscita { return "iOS non mi ha detto che sei uscito. Se eri fuori (Multitask di LiveContainer), vale quello che leggi qui; se no rifai la prova." }
        if !aperta { return "La finestrella non si apre: se esci, il lavoro si ferma e riprende quando torni." }
        if !continua { return "La finestrella si apre, ma iOS ferma l'app lo stesso." }
        // solo quello che la prova ha visto davvero
        func elenco(_ b: Bool) -> String { [("AI", modello), ("3D", pagina), ("voce", voce), ("internet", rete)].filter { $0.1 == b }.map(\.0).joined(separator: ", ") }
        let si = elenco(true), no = elenco(false)
        return (si.isEmpty ? "La finestrella tiene aperta l'app." : "Se esci vanno avanti: \(si).") + (no.isEmpty ? "" : " Aspettano che torni: \(no).")
    }
    var rapporto: String {
        let f = DateFormatter(); f.dateFormat = "dd/MM/yyyy HH:mm"
        return (["YT Manager AI \(versione) - Prova della finestrella", "\(telefono), iOS \(sistema), \(f.string(from: quando))", insomma]
                + righe.map { "\($0.voto == .si ? "SI" : $0.voto == .no ? "NO" : "--")  \($0.nome): \($0.testo)" }).joined(separator: "\n")
    }
}
