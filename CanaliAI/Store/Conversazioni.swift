import Foundation

/// La conversazione in cui si sta lavorando. Tutto quello che si scrive durante un lavoro (messaggi, schede, pagine lette)
/// finisce li', anche se intanto l'utente ne guarda un'altra.
enum ContestoChat {
    @TaskLocal static var conversazione: UUID?
    /// Il messaggio a cui la chat sta rispondendo (`ChatStore.corrente`): distingue il suo lavoro da quelli partiti da un tasto.
    @TaskLocal static var messaggio: UUID?
    /// Il tasto toccato (Store/ChatTasti.swift): la domanda a cui risponde, anche se dopo ho detto altro.
    @TaskLocal static var tasto: Tocco?
    /// Un messaggio che nessuno ha chiesto dalla chat (autopilota, Oggi, Editor) va nella conversazione del suo canale.
    static func nelCanale<T>(_ c: UUID, _ f: () -> T) -> T { conversazione == nil ? $conversazione.withValue(c, operation: f) : f() }
}

/// Una conversazione per canale (stesso id del canale) piu' quella generale. I messaggi stanno tutti in canaliai-chat.json,
/// ognuno con la sua `conversazione`: quelli della vecchia chat unica non ce l'hanno e sono della generale.
struct Conversazione: Codable, Identifiable, Hashable {
    static let generale = UUID(uuidString: "00000000-0000-4000-8000-00000000CA11")!
    var id: UUID
    var titolo: String
    /// Il canale non c'e' piu': si puo' rileggere, non scrivere.
    var archiviata: Date? = nil
    /// Fin dove l'hai letta.
    var letta: Date? = nil
    var eGenerale: Bool { id == Self.generale }
}

/// Un messaggio che aspetta il suo turno.
struct InAttesa: Codable, Identifiable, Hashable {
    var id = UUID()
    var conversazione: UUID
    var testo: String
    var media: [ChatMedia]? = nil
    var canale: UUID? = nil
    /// Gia' capito (e gia' in conversazione): si esegue senza ripassare dal modello.
    var azione: ChatBrain.Action? = nil
    /// Un altro video: non basta che l'app sia libera un momento, deve aver finito anche l'autopilota.
    var tuttoLibero: Bool? = nil
    /// "pubblica" detto mentre il video si sta facendo: vale solo per un video nato da qui in poi.
    var nuovoDopo: Date? = nil
    /// L'ultima cosa detta dall'app quando l'hai scritto: un "si'" vale solo per quella, anche se intanto e' cambiata.
    var vista: UUID? = nil
    /// Scritto mentre la coda era in pausa: parte lui, quelli di prima restano fermi fino a "Riprendi".
    var dopoPausa: Bool? = nil
    /// Era rimasto fermo (Stop o app chiusa): prima di mettere un video online si richiede conferma.
    var ripreso: Bool? = nil
    /// Non l'hai scritto, hai toccato un tasto: il messaggio con la domanda e la risposta da dare.
    var tasto: UUID? = nil
    var frase: String? = nil
    /// Quel tasto fa un video: un "pubblica" detto dopo aspetta quello.
    var creaVideo: Bool? = nil
    var data = Date()
}

/// Un lavoro che si vede in conversazione: passi, stato, anteprima.
struct Attivita: Codable, Hashable {
    enum Tipo: String, Codable {
        case ricerca, browser, copione, voce, rendering, copertina, caricamento, altro
        init(from d: Decoder) throws { self = Tipo(rawValue: try d.singleValueContainer().decode(String.self)) ?? .altro }
    }
    enum Stato: String, Codable {
        case inCorso, fatta, fallita, fermata
        init(from d: Decoder) throws { self = Stato(rawValue: try d.singleValueContainer().decode(String.self)) ?? .fatta }
    }
    struct Passo: Codable, Hashable { var testo: String; var data = Date(); /* miniatura della pagina, vedi Immagini.url */ var immagine: String? = nil }

    var tipo: Tipo
    var titolo: String
    var stato = Stato.inCorso
    var passi: [Passo] = []
    var progetto: UUID? = nil
    var link: String? = nil
    /// Percorso dentro Documents.
    var immagine: String? = nil
    /// I fotogrammi guardati, con cosa e' stato trovato e corretto (Agents/Visti.swift).
    var visti: [FotogrammaVisto]? = nil
    var inizio = Date()
    var fine: Date? = nil

    mutating func passo(_ t: String) {
        let t = String(t.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        guard !t.isEmpty, passi.last?.testo != t else { return }
        passi.append(Passo(testo: t))
        if passi.count > 40 { passi.removeFirst(passi.count - 40) }
    }

    mutating func chiudi(_ s: Stato, nota: String? = nil) {
        if let nota { passo(nota) }
        stato = s
        fine = Date()
    }

    /// Chi scrive nel registro -> a quale scheda aperta va la riga (la prima che c'e').
    static func tipi(agente: String) -> [Tipo] {
        switch agente {
        case "Browser": return [.browser]
        case "Voce", "Audio": return [.voce, .rendering]
        case "Rendering", "Controllo immagini", "Mac": return [.rendering, .voce, .copione]
        case "Editore": return [.caricamento, .copione]
        case "Brand": return [.copertina]
        case "Copertinista": return [.copertina, .rendering, .copione]
        case "Doppiaggio": return [.rendering, .voce]
        case "Traduttore": return [.copione, .caricamento]
        case "Ricercatore": return [.ricerca, .copione]
        case "Autopilota", "Spazio", "Account", "Impostazioni", "Addestramento": return []
        default: return [.copione]
        }
    }
}

// MARK: - Salvataggio

/// Le conversazioni e la coda (canaliai-conversazioni.json).
struct ArchivioConversazioni: Codable {
    var conversazioni: [Conversazione] = []
    var coda: [InAttesa]? = nil
}

/// Un elemento rovinato non fa perdere gli altri.
struct Tollerante<T: Decodable>: Decodable {
    let valore: T?
    init(from d: Decoder) throws { valore = try? T(from: d) }
}

extension Array where Element == ChatMessage {
    static func leggi(_ d: Data) -> [ChatMessage]? {
        (try? JSONDecoder().decode([Tollerante<ChatMessage>].self, from: d))?.compactMap(\.valore)
    }

    func di(_ conversazione: UUID) -> [ChatMessage] {
        filter { ($0.conversazione ?? Conversazione.generale) == conversazione }
    }

    /// Gli ultimi `massimo` di ogni conversazione, piu' tutte le risposte col 👍: sono gli esempi per l'addestramento.
    /// Le domande intere fatte al modello pesano: senza voto restano solo agli ultimi `massimo` messaggi in tutto.
    func daTenere(massimo: Int = 400) -> [ChatMessage] {
        var visti: [UUID: Int] = [:], out: [ChatMessage] = []
        for (i, m) in reversed().enumerated() {
            let c = m.conversazione ?? Conversazione.generale
            visti[c, default: 0] += 1
            guard visti[c]! <= massimo || (m.rating == 1 && m.record != nil) else { continue }
            var m = m
            if i >= massimo, m.rating == nil { m.record = nil; m.answer = nil }
            out.append(m)
        }
        return out.reversed()
    }

    /// L'app si era chiusa a meta': quei lavori non vanno piu' avanti.
    func senzaLavoriAppesi() -> [ChatMessage] {
        map { m in
            guard m.attivita?.stato == .inCorso else { return m }
            var m = m
            // il copione di un video che non c'e' ancora: con la stessa domanda si riprende quello gia' salvato (AppStore+Giro)
            let nuovo = m.attivita?.tipo == .copione && m.attivita?.progetto == nil
            m.attivita?.chiudi(.fermata, nota: "l'app si e' chiusa durante questo lavoro" + (nuovo ? ". Se il video non c'e', scrivi di nuovo la stessa richiesta: riparto da quello che avevo salvato" : ""))
            return m
        }
    }
}

extension Array where Element == Conversazione {
    /// Una per canale: nuove se mancano, archiviate se il canale non c'e' piu', di nuovo attive se torna.
    func allineate(canali: [(id: UUID, titolo: String)], ora: Date = Date()) -> [Conversazione] {
        var out = self
        if !out.contains(where: \.eGenerale) { out.insert(Conversazione(id: Conversazione.generale, titolo: "Generale", letta: ora), at: 0) }
        for c in canali {
            if let i = out.firstIndex(where: { $0.id == c.id }) { out[i].titolo = c.titolo; out[i].archiviata = nil }
            else { out.append(Conversazione(id: c.id, titolo: c.titolo, letta: ora)) }
        }
        for i in out.indices where !out[i].eGenerale && out[i].archiviata == nil && !canali.contains(where: { $0.id == out[i].id }) {
            out[i].archiviata = ora
        }
        return out
    }
}

// MARK: - Comandi capiti subito, senza modello

/// Valgono anche mentre l'app lavora. Solo frasi intere e chiare: "stato" si', "dimmi lo stato dell'arte dell'AI" no.
enum ComandoVeloce: Equatable {
    enum Cosa { case risposta, video, autopilota, tutto }
    case stato, mostra, pubblica, svuotaCoda
    case ferma(Cosa)

    static func leggi(_ testo: String) -> ComandoVeloce? {
        var t = testo.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "it_IT"))
            .replacingOccurrences(of: "’", with: "'")
        t = t.components(separatedBy: CharacterSet(charactersIn: ".,;:!?…\n")).joined(separator: " ")
        t = " " + t.split(separator: " ").joined(separator: " ") + " "
        for k in [" per favore ", " per piacere ", " grazie ", " adesso ", " ora ", " subito "] { t = t.replacingOccurrences(of: k, with: " ") }
        t = t.trimmingCharacters(in: .whitespaces)
        func e(_ p: String) -> Bool { t.range(of: "^(\(p))$", options: .regularExpression) != nil }

        if e(#"(svuota|cancella|pulisci) la coda|annulla (la coda|i messaggi in attesa)"#) { return .svuotaCoda }
        if e("no annulla|annullalo|fermalo") { return .ferma(.risposta) }
        let via = "(ferma|fermati|fermate|stop|blocca|interrompi|annulla|basta)"
        if e("\(via) (tutto|tutti)") { return .ferma(.tutto) }
        if e("(\(via)|spegni) (l'|con l'|all'|il )?(autopilota|pilota automatico)") { return .ferma(.autopilota) }
        if e("\(via) (il |con il |questo |lo |al )?(video|rendering|short|3d)") { return .ferma(.video) }
        if e("\(via)( (la risposta|il lavoro|cosi|qui|il browser))?") { return .ferma(.risposta) }
        if e(#"stato|a che punto (sei|siamo|e'|e)( (il|lo|la|con il) \w+)?|(che )?(cosa )?stai facendo|quanto manca( ancora| alla fine)?|(ma )?(perche'? )?ci (metti|stai mettendo) (tanto|cosi'? tanto)|(ma )?quanto ci (vuole|metti)( ancora)?|dove sei arrivat[oa]|(hai|non hai ancora) finito|ci sei|come va (il video|il rendering|lo short)|a quanto (sei|siamo)"#) { return .stato }
        if e(#"mostra(mi)?( gli)?( ultimi)?( video)?|(fammi|fammeli) vedere( gli)?( ultimi)?( video)?|ultimi video"#) { return .mostra }
        if OrdineChiaro.pubblica(testo), e(#"(pubblica|carica)(lo)?( (l'ultimo|il video|lo short|l'ultimo video|l'ultimo short))?( su youtube)?|mettilo su youtube"#) { return .pubblica }
        return nil
    }
}

// MARK: - Coda e canale

enum Smistamento {
    /// Il primo messaggio che puo' partire. `libera`: nessun lavoro in corso adesso; `tuttoLibero`: nemmeno l'autopilota.
    /// `aspettaVideo`: le conversazioni con un video che aspetta il telefono fresco: li' "pubblica" vale per quello, e si fa dopo.
    static func prossimo(_ coda: [InAttesa], inPausa: Bool, libera: Bool, tuttoLibero: Bool, aspettaVideo: [UUID] = []) -> Int? {
        coda.firstIndex { !($0.azione?.name == "pubblica" && aspettaVideo.contains($0.conversazione)) && (!inPausa || $0.dopoPausa == true) && ($0.tuttoLibero == true ? tuttoLibero : libera) }
    }

    /// "pubblica" si fa subito o aspetta? Aspetta se in questa conversazione c'e' un video in lavorazione o altro in coda:
    /// altrimenti andrebbe online quello di prima.
    static func pubblicaAspetta(inCorso: InAttesa?, coda: [InAttesa], conversazione: UUID) -> (aspetta: Bool, nuovoDopo: Date?) {
        let mie = coda.filter { $0.conversazione == conversazione }
        let corrente = inCorso.flatMap { $0.conversazione == conversazione ? $0 : nil }
        let tutte = (corrente.map { [$0] } ?? []) + mie
        return (!tutte.isEmpty, tutte.first { creaVideo($0) }?.data)
    }

    static func creaVideo(_ m: InAttesa) -> Bool {
        m.creaVideo == true || (m.azione ?? ChatStore.comandoSicuro(m.testo))?.name.hasPrefix("crea_") == true
    }

    /// Nella conversazione di un canale i comandi valgono per quel canale, qualunque cosa scriva il modello. Un altro canale
    /// solo se l'utente lo nomina: "canale X", tra virgolette, o un nome di piu' parole ("cucina" puo' essere l'argomento).
    static func canale(_ conversazione: UUID?, detto: String, canali: [(id: UUID, titolo: String)]) -> UUID? {
        guard let conversazione, canali.contains(where: { $0.id == conversazione }) else { return nil }
        func piega(_ s: String) -> String {
            let t = s.lowercased().folding(options: .diacriticInsensitive, locale: Locale(identifier: "it_IT"))
            return " " + t.split { !$0.isLetter && !$0.isNumber && $0 != "\"" }.joined(separator: " ").replacingOccurrences(of: "\"", with: " \" ") + " "
        }
        let t = piega(detto.replacingOccurrences(of: "“", with: "\"").replacingOccurrences(of: "”", with: "\"")
            .replacingOccurrences(of: "«", with: "\"").replacingOccurrences(of: "»", with: "\""))
        let altro = canali.filter { c in
            let n = piega(c.titolo).trimmingCharacters(in: .whitespaces)
            guard c.id != conversazione, !n.isEmpty else { return false }
            return t.contains(" canale \(n) ") || t.contains(" \" \(n) \" ") || (n.contains(" ") && t.contains(" \(n) "))
        }.max { $0.titolo.count < $1.titolo.count }
        return altro?.id ?? conversazione
    }
}
