import Foundation
import XCTest

private let idVideo = "00000000-0000-4000-8000-0000000000A1"
private let idDietro = "00000000-0000-4000-8000-0000000000B2"
private let idFinestra = "00000000-0000-4000-8000-0000000000F6"
private let idChiusa = "00000000-0000-4000-8000-0000000000C3"

/// La prova sul telefono simulato. Ogni test riparte da solo: se uno fallisce (o l'app si chiude) gli altri si fanno lo stesso.
/// I nomi dei passi sono gli stessi di tools/telefono/riassunto.py, che segnala quelli mai arrivati in fondo.
@MainActor
final class ProvaTelefono: XCTestCase {
    /// Ogni guasto visto da XCTest passa di qui: cosi' il passo in corso non risulta riuscito.
    nonisolated override func record(_ issue: XCTIssue) {
        // avviso di Xcode sulle priorita' dei thread: non e' un gesto fallito ne' un errore dell'app
        if issue.compactDescription.contains("priority inversions") { print("AVVISO DI XCODE: \(issue.compactDescription)"); return }
        T.guastiXCTest.append(issue.compactDescription)
        super.record(issue)
    }

    // MARK: 1. app pulita e schermate

    func test1Schermate() {
        T.passo("Primo avvio") {
            try T.avvia()
            guard T.testo("Sono l'AI di YT Manager AI").waitForExistence(timeout: 20) else { throw Guasto("manca il benvenuto in chat") }
            T.foto("01-chat")
            return "app pulita, senza chiusure"
        }
        T.passo("Schermata Canali") {
            try T.apri("Canali")
            guard T.pulsante("Collega un canale").waitForExistence(timeout: 10) else { throw Guasto("pagina vuota") }
            T.foto("02-canali")
            return "aperta"
        }
        T.passo("Guida YouTube") {
            try T.tocca(try T.scorri(T.pulsante("Configura YouTube")), "Configura YouTube")
            var due = false
            if !T.app.buttons["Chiudi"].waitForExistence(timeout: 10) {      // un tocco perso dal simulatore si riprova una volta, e si dice
                due = true; T.foto("03-guida-primo-tocco")
                try T.tocca(try T.scorri(T.pulsante("Configura YouTube")), "Configura YouTube")
            }
            guard T.app.buttons["Chiudi"].waitForExistence(timeout: 10) else { throw Guasto("la guida non si apre, nemmeno al secondo tocco") }
            T.foto("03-canali-guida-youtube")
            T.app.buttons["Chiudi"].firstMatch.tap()
            guard T.aspetta(10, { !T.app.buttons["Chiudi"].exists }) else { throw Guasto("la guida non si chiude") }
            return due ? "aperta e chiusa, ma solo al SECONDO tocco" : "aperta e chiusa"
        }
        T.passo("Impostazioni di un canale") {
            try T.avvia()
            try T.apri("Canali")
            try T.tocca(T.pulsante("Canale pronto"), "Canale pronto")
            try T.scorri(T.testo("AI Spiegata", inizio: true)).tap()
            guard T.testo("Di cosa parla").waitForExistence(timeout: 15) else { throw Guasto("la pagina del canale non si apre") }
            T.foto("04-canale")
            T.trascina()
            T.trascina()
            T.foto("05-canale-sotto")
            return "canale creato e aperto"
        }
        T.passo("Schermata Video") {
            try T.apri("Video")
            guard T.testo("Nessun video").waitForExistence(timeout: 10) else { throw Guasto("pagina vuota") }
            T.foto("06-video")
            return "aperta"
        }
        T.passo("Schermata Agenti") {
            // dall'ingranaggio: non e' piu' una scheda
            try T.apri("Impostazioni")
            try T.scorri(T.testo("Agenti e autopilota")).tap()
            guard T.app.navigationBars["Agenti e autopilota"].waitForExistence(timeout: 10) else { throw Guasto("la pagina non si apre") }
            T.foto("07-agenti")
            _ = try T.scorri(T.testo("Registro"))
            T.foto("08-agenti-sotto")
            return "aperta"
        }
        T.passo("Schermata Impostazioni") {
            try T.chiudiImpostazioni()
            try T.apri("Impostazioni")
            guard T.testo("Intelligenza artificiale").waitForExistence(timeout: 10) else { throw Guasto("pagina vuota") }
            T.foto("09-impostazioni")
            return "aperta"
        }
        T.passo("Chip e prestazioni") {
            try T.scorri(T.testo("Chip e prestazioni")).tap()
            guard T.testo("Memoria del telefono").waitForExistence(timeout: 10) else { throw Guasto("la pagina non si apre") }
            T.foto("10-chip-e-prestazioni")
            return "aperta"
        }
        T.passo("Versione 3.0") {
            try T.avvia()
            try T.apri("Impostazioni")
            // la riga, non la frase sotto a Client ID che finisce con "lo trovi in Avanzate"
            try T.scorri(T.esatto("Avanzate")).tap()
            guard T.app.navigationBars["Avanzate"].waitForExistence(timeout: 10) else { throw Guasto("la pagina Avanzate non si apre") }
            let voce = try T.scorri(T.testo("Versione", inizio: true))
            T.foto("11-impostazioni-versione")
            // secondo iOS nome e valore stanno in un elemento solo o in due
            let tutto = "\(voce.label) \(voce.value as? String ?? "")"
            // iOS 26 legge la riga anche come un testo solo, "Versione, 3.0 (1)"
            let intera = T.testo("Versione, 3.0", inizio: true)
            if intera.exists { return intera.label }
            guard tutto.contains("3.0") || T.testo("3.0 (", inizio: true).exists else {
                let vicini = T.app.staticTexts.allElementsBoundByIndex.suffix(14).map(\.label).joined(separator: " / ")
                throw Guasto("leggo \"\(tutto)\"; testi in fondo: \(vicini)")
            }
            return tutto.contains("3.0") ? tutto : "Versione " + T.testo("3.0 (", inizio: true).label
        }
    }

    // MARK: 2. browser

    func test2Browser() {
        T.passo("Mappamondo apre il browser") {
            try T.avviaChat()
            try T.tocca(T.app.buttons["Browser spento"], "il mappamondo")
            guard T.testo("Guidi tu").waitForExistence(timeout: 15) else { throw Guasto("il pannello non si apre") }
            guard T.app.webViews.firstMatch.waitForExistence(timeout: 20) else { throw Guasto("nel pannello non c'e' la pagina") }
            // il titolo vero arriva solo quando la pagina e' caricata; "duckduckgo.com" c'e' da subito
            let carica = T.aspetta(40) { T.app.webViews.firstMatch.descendants(matching: .any).matching(NSPredicate(format: "label != ''")).count > 3 }
            T.foto("20-browser")
            // un sito che non risponde al Mac di GitHub non e' colpa dell'app: si dice, ma il passo riguarda il pannello
            if !carica { T.avviso("Pagina del browser", "pannello aperto, ma la pagina non si e' vista in 40 secondi: guarda la foto 20-browser") }
            return carica ? "pannello aperto, pagina caricata" : "pannello aperto"
        }
        T.passo("Browser si chiude") {
            try T.tocca(T.app.buttons["Chiudi"].firstMatch, "Chiudi")
            guard T.aspetta(10, { !T.testo("Guidi tu").exists && T.app.buttons["Browser spento"].exists }) else { throw Guasto("il pannello resta aperto") }
            return "chiuso, mappamondo spento"
        }
        T.passo("Freccia che legge una pagina") {
            try T.avviaChat()
            try scrivi("https://it.wikipedia.org/wiki/Polpo")
            guard T.aspetta(45, ogni: 0.2, { T.testo("L'AI sta navigando").exists }) else { throw Guasto("l'AI non apre la pagina del link") }
            T.foto("21-freccia-1")
            // la freccia e' disegnata dentro la pagina: qui si vede che l'AI scorre, la freccia si guarda nelle foto
            RunLoop.current.run(until: Date().addingTimeInterval(1))
            T.foto("22-freccia-2")
            try T.tocca(T.app.buttons["Chiudi"].firstMatch, "Chiudi")
            guard T.aspetta(10, { !T.testo("L'AI sta navigando").exists }) else { throw Guasto("il pannello resta aperto") }
            return "la pagina si apre e l'AI la scorre: la freccia e' nelle foto 21 e 22"
        }
    }

    // MARK: 3. chat

    func test3Chat() {
        T.passo("Chat: stato") { try chiedi("stato", aspetto: "Adesso: libera") }
        T.passo("Chat: aiuto") { try chiedi("aiuto", aspetto: "capisco solo i comandi semplici") }
        T.passo("Chat: suggerimento toccato") {
            try T.avviaChat()
            let b = T.app.buttons["Come vanno i video?"]
            guard b.waitForExistence(timeout: 10) else { throw Guasto("mancano i suggerimenti") }
            // si trascina la riga, non un pulsante: dopo il primo giro quello sarebbe fuori dallo schermo
            let y = b.frame.midY / T.app.frame.height
            // niente isHittable: su un pulsante fuori dallo schermo XCTest segna da solo un guasto
            for _ in 0..<4 where b.frame.minX < 0 || b.frame.maxX > T.app.frame.width { T.trascina(da: CGVector(dx: 0.85, dy: y), a: CGVector(dx: 0.35, dy: y)) }
            return try risposta("Non ho ancora statistiche") { b.tap() }
        }
        T.passo("Chat: messaggio lungo") {
            // un testo lungo bloccava l'app per sempre: tre di fila, guardando se il filo principale continua a battere
            try T.avviaChat()
            let base = "Dimmi che cosa ne pensi di questa cosa, con calma. Ogni giorno dei sassi arrivano dallo spazio. Sulla Terra l'aria li frena e li brucia. La Luna invece non ha aria. Ogni sasso colpisce la Luna e lascia un cratere. Senza pioggia e senza vento, il cratere resta lì. Per questo la Luna conserva i segni di miliardi di anni."
            var peggio = 0.0
            for i in 1...3 {
                let prima = T.risposte().count
                try scrivi("\(i). " + base, controlla: false)
                T.aspetta(25, ogni: 1) { peggio = max(peggio, T.fermo()); return T.risposte().count > prima && peggio < 6 }
                guard peggio < 12 else { throw Guasto("app bloccata da \(Int(peggio)) secondi dopo il messaggio \(i)") }
                guard T.risposte().count > prima else { throw Guasto("nessuna risposta al messaggio \(i)") }
            }
            return "tre messaggi lunghi, pausa piu' lunga \(Int(peggio)) s"
        }
        T.foto("30-chat-risposte")
    }

    private func chiedi(_ domanda: String, aspetto: String) throws -> String {
        try T.avviaChat()
        return try risposta(aspetto) { try scrivi(domanda) }
    }

    private func risposta(_ aspetto: String, _ manda: () throws -> Void) throws -> String {
        let prima = T.risposte().count
        try manda()
        guard T.aspetta(25, { T.risposte().dropFirst(prima).contains { $0.contains(aspetto) } }) else {
            throw Guasto("nessuna risposta con \"\(aspetto)\"; ultima: \(T.risposte().dropFirst(prima).last ?? "nessuna")")
        }
        guard T.testo(aspetto).waitForExistence(timeout: 5) else { throw Guasto("la risposta c'e' ma non si vede sullo schermo") }
        return "risponde \"\(aspetto)…\""
    }

    private func scrivi(_ frase: String, controlla: Bool = true) throws {
        let campo = T.app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue BEGINSWITH 'Scrivi a YT Manager AI'")).firstMatch
        let c = campo.waitForExistence(timeout: 5) ? campo : (T.app.textViews.firstMatch.exists ? T.app.textViews.firstMatch : T.app.textFields.firstMatch)
        try T.tocca(c, "il campo di testo")
        c.typeText(frase)
        guard T.aspetta(5, { T.app.buttons["Invia"].isEnabled }) else { throw Guasto("il pulsante Invia resta spento") }
        T.app.buttons["Invia"].tap()
        // la tastiera inglese del simulatore puo' correggere le parole: meglio saperlo
        if controlla, !T.aspetta(5, { T.testo(frase).exists }) { T.avviso("Tastiera", "in chat non vedo esattamente \"\(frase)\"") }
    }

    // MARK: 3b. le domande della chat hanno i tasti, e i tasti restano

    /// Un tasto dentro un messaggio: se dopo e' arrivato altro si torna su a cercarlo, come farebbe una persona.
    private func tastoInChat(_ s: String) throws -> XCUIElement {
        let b = T.app.buttons.matching(NSPredicate(format: "identifier == %@", "tasto-" + s)).firstMatch
        for _ in 0..<8 {
            if b.exists, b.isHittable { return b }
            T.trascina(da: CGVector(dx: 0.02, dy: 0.3), a: CGVector(dx: 0.02, dy: 0.5))
        }
        T.foto("35-tasto-mancante")
        throw Guasto("non trovo il tasto \"\(s)\"")
    }

    func test3bDomande() {
        T.passo("Domanda: voce coi tasti") {
            try T.semina("00000000-0000-4000-8000-0000000000D5", titolo: "Prova dei tasti", look: "neon", frasi: [("Le api ballano.", "Le api")])
            try T.avviaChat()       // la prima volta nasce la conversazione del canale, la seconda si apre quella
            try T.avvia(T.semplice + ["-chatAperta", Copione.canale])
            @MainActor func dico(_ s: String, _ aspetto: String) throws {
                try scrivi(s, controlla: false)
                guard T.aspetta(25, { T.risposte().last?.contains(aspetto) == true }) else { throw Guasto("dopo \"\(s)\" non arriva \"\(aspetto)\": \(T.risposte().last ?? "nessuna")") }
            }
            try dico("istruisci il canale", "1 di 8")
            try dico("animali curiosi", "2 di 8")
            try dico("ragazzi", "3 di 8")
            try dico("documentari calmi con immagini grandi", "4 di 8")
            T.foto("31-domanda-voce")
            try dico("stato", "Adesso: libera")       // un messaggio in piu': la domanda non e' piu' l'ultima cosa detta
            RunLoop.current.run(until: Date().addingTimeInterval(4))
            let b = try tastoInChat("Uomo, senza musica")
            guard b.isEnabled else { throw Guasto("il tasto c'e' ma e' spento") }
            b.tap()
            guard T.aspetta(25, { T.risposte().last?.contains("5 di 8") == true }) else { T.foto("32-voce-ferma"); throw Guasto("toccato, ma non va avanti: \(T.risposte().last ?? "nessuna")") }
            T.foto("32-dopo-la-voce")
            return "tasto toccato dopo un messaggio in piu': passo dopo"
        }
        T.passo("Domanda: vai avanti coi tasti") {
            let domanda = "Perché i topi amano il formaggio?", id = "00000000-0000-4000-8000-0000000000D4"
            T.app.terminate()
            guard let file = T.documenti()?.appendingPathComponent("canaliai-chat.json") else { throw Guasto("non trovo i Documenti dell'app") }
            try JSONSerialization.data(withJSONObject: Copione.chat(domanda: domanda, messaggio: id)).write(to: file, options: .atomic)
            try T.avvia(T.semplice + ["-chatAperta", "00000000-0000-4000-8000-00000000CA11"])    // la chat Generale
            _ = try tastoInChat("Vai avanti lo stesso")
            RunLoop.current.run(until: Date().addingTimeInterval(6))
            guard !T.app.alerts.firstMatch.exists else { T.chiudiAvviso(); throw Guasto("si e' aperto un avviso sopra la chat") }
            let b = try tastoInChat("Vai avanti lo stesso")
            guard b.isEnabled else { throw Guasto("dopo qualche secondo il tasto e' spento") }
            T.foto("33-vado-avanti")
            b.tap()
            // senza modello il copione non si finisce: qui si guarda che il lavoro sul video parta davvero, per quella domanda
            func lavori() -> [String] {
                guard let d = try? Data(contentsOf: file), let j = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] else { return [] }
                return j.compactMap { ($0["attivita"] as? [String: Any])?["titolo"] as? String }
            }
            guard T.aspetta(30, { lavori().contains { $0.contains(domanda) } }) else { T.foto("34-non-parte"); throw Guasto("il video non parte: \(T.risposte().last ?? "nessuna")") }
            T.foto("34-video-partito")
            return "tasto ancora li' dopo 6 secondi, toccato: il video parte"
        }
    }

    // MARK: 4. un video vero

    func test4Video() {
        let titolo = "Il polpo ha tre cuori"
        T.passo("Video completo") {
            try T.semina(idVideo, titolo: titolo, look: "documentary",
                         frasi: [("Il polpo ha tre cuori.", "Tre cuori"), ("E il suo sangue è blu.", "Sangue blu")])
            let da = try T.gira(idVideo, titolo: titolo, foto: "40-editor-video"), t = Date()
            var fotografato = false
            T.aspetta(min(11 * 60, T.resta - 200), ogni: 2) {
                if !fotografato, (T.percento(da) ?? 0) >= 20 { fotografato = true; T.foto("41-rendering") }
                return !["rendering", "draft"].contains(T.stato(idVideo))
            }
            let r = T.nuove(da)
            if r.contains("PROVA voce: finta") { T.avviso("Voce", "nel simulatore la voce di Apple non parla: l'audio del video ha musica e una voce finta a sillabe") }
            guard T.stato(idVideo) == "rendered" else {
                throw Guasto("stato \(T.stato(idVideo)) (\(T.punto(da))) dopo \(Int(Date().timeIntervalSince(t))) s. \(T.progetto(idVideo)?["lastError"] as? String ?? "")")
            }
            guard let docs = T.documenti(), let nome = T.progetto(idVideo)?["videoFile"] as? String else { throw Guasto("manca il nome del file") }
            let file = docs.appendingPathComponent("Videos/" + nome), copia = T.uscita.appendingPathComponent("video.mp4")
            try? FileManager.default.removeItem(at: copia)
            try FileManager.default.copyItem(at: file, to: copia)
            let mb = Double((try? Data(contentsOf: copia))?.count ?? 0) / 1_048_576
            return String(format: "MP4 di %.1f MB in %d s", mb, Int(Date().timeIntervalSince(t)))
        }
        T.passo("Video pronto nell'editor") {
            guard T.viva else { throw Guasto("l'app non e' aperta") }
            guard T.stato(idVideo) == "rendered" else { throw Guasto("il video non c'e'") }
            let b = try T.scorri(T.testo("Condividi / Salva"), volte: 8)
            T.foto("42-video-pronto")
            guard b.exists else { throw Guasto("manca Condividi") }
            return "si vede il video con Condividi"
        }
    }

    // MARK: 5. dietro e davanti

    /// Una frase in piu' del minimo: il video non deve finire prima che l'app vada dietro.
    private static let frasiApi = [("Le api ballano.", "Le api"), ("Così trovano i fiori.", "I fiori"), ("Il ballo indica la strada.", "La strada")]

    func test5Dietro() {
        T.passo("App dietro e riaperta") {
            guard T.resta > 90 else { throw Guasto("tempo finito prima di provarlo") }
            let titolo = "Le api ballano"
            try T.semina(idDietro, titolo: titolo, look: "neon", frasi: Self.frasiApi)
            let da = try T.gira(idDietro, titolo: titolo)
            guard T.aspetta(min(120, T.resta), ogni: 0.3, { T.percento(da) != nil }) else { throw Guasto("il 3D non e' partito: \(T.nuove(da).suffix(200))") }
            guard T.stato(idDietro) == "rendering" else { throw Guasto("il video non e' in lavorazione (\(T.stato(idDietro))): prova non valida") }
            XCUIDevice.shared.press(.home)
            guard T.aspetta(15, { !T.viva }) else { throw Guasto("l'app non va dietro") }
            RunLoop.current.run(until: Date().addingTimeInterval(5))   // deve restare dietro davvero
            // qui "failed" va bene: un fotogramma non riuscito mentre e' dietro, l'app lo rifa' al ritorno
            guard T.stato(idDietro) != "rendered" else { throw Guasto("video finito prima di tornare davanti: prova non valida") }
            let quando = T.punto(da)
            T.app.activate()
            guard T.aspetta(20, { T.viva }) else { throw Guasto("l'app non torna davanti") }
            T.foto("50-tornata-davanti")
            // l'app segna "failed" e circa un secondo dopo riparte da sola: e' la fine solo se resta cosi'
            var fallito: Date?
            T.aspetta(min(6 * 60, T.resta - 60), ogni: 1) {
                guard T.viva else { return true }
                let s = T.stato(idDietro)
                if s == "failed" { fallito = fallito ?? Date() } else { fallito = nil }
                return s == "rendered" || fallito.map { Date().timeIntervalSince($0) > 8 } == true
            }
            guard T.viva else { throw Guasto("l'app si e' chiusa dopo il ritorno") }
            let rifatto = T.nuove(da).contains("rifaccio il video") ? "rifatto da capo" : "continuato"
            guard T.stato(idDietro) == "rendered" else {
                throw Guasto("stato \(T.stato(idDietro)), era a: \(quando), adesso: \(T.punto(da)). \(T.progetto(idDietro)?["lastError"] as? String ?? "")")
            }
            return "dietro a: \(quando), poi \(rifatto) e finito"
        }
    }

    // MARK: 5b. la finestrella. Il simulatore puo' non averla: allora lo si scrive, e vale il comportamento di sempre (il video finisce lo stesso)

    func test5bFinestrella() {
        let titolo = "Il polpo ha tre cuori"
        var da = 0
        T.passo("Finestrella: si apre da sola") {
            guard T.resta > 150 else { throw Guasto("tempo finito prima di provarlo") }
            try T.semina(idFinestra, titolo: titolo, look: "neon", frasi: [("Il polpo ha tre cuori.", "Tre cuori"), ("Due servono alle branchie.", "Alle branchie"), ("Uno serve al corpo.", "Al corpo")])
            da = try T.gira(idFinestra, titolo: titolo)
            guard T.aspetta(min(120, T.resta), ogni: 0.3, { T.percento(da) != nil }) else { throw Guasto("il 3D non e' partito: \(T.nuove(da).suffix(200))") }
            XCUIDevice.shared.press(.home)
            guard T.aspetta(15, { !T.viva }) else { throw Guasto("l'app non va dietro") }
            RunLoop.current.run(until: Date().addingTimeInterval(8))
            T.foto("52-finestrella")
            T.app.activate()
            guard T.aspetta(20, { T.viva }) else { throw Guasto("l'app non torna davanti") }
            let r = T.nuove(da).components(separatedBy: "\n").filter { $0.contains("Finestrella") }
            guard let ultima = r.last else { return "il simulatore non permette la finestrella: comportamento di sempre" }
            return String(ultima.suffix(160))
        }
        T.passo("Finestrella: tasto Riduci") {
            let b = T.pulsante("Riduci")
            guard T.stato(idFinestra) == "rendering" else { return "video gia' finito: tasto non provato" }
            guard b.waitForExistence(timeout: 5) else { return "il simulatore non permette la finestrella: tasto non mostrato" }
            b.tap()
            let uscita = T.aspetta(8) { !T.viva }
            T.foto("53-riduci")
            T.app.activate()
            guard T.aspetta(20, { T.viva }) else { throw Guasto("l'app non torna davanti") }
            // dopo un'uscita doppia il video deve finire da solo
            T.aspetta(min(6 * 60, T.resta - 60), ogni: 1) { !T.viva || T.stato(idFinestra) == "rendered" }
            guard T.viva, T.stato(idFinestra) == "rendered" else { throw Guasto("video non finito: \(T.stato(idFinestra)), \(T.punto(da))") }
            return (uscita ? "l'app si e' ridotta" : "finestrella non aperta, l'app e' rimasta davanti") + ", e il video e' finito"
        }
        T.passo("Prova la finestrella") {
            guard T.resta > 90 else { throw Guasto("tempo finito prima di provarlo") }
            try T.avvia(T.semplice)
            try T.apri("Impostazioni")
            try T.scorri(T.pulsante("Prova la finestrella")).tap()
            guard T.app.navigationBars["Prova la finestrella"].waitForExistence(timeout: 10) else { throw Guasto("la pagina non si apre") }
            try T.tocca(T.pulsante("Comincia la prova"), "Comincia la prova")
            guard T.testo("Esci", inizio: false).waitForExistence(timeout: 25) else { throw Guasto("la prova non chiede di uscire") }
            XCUIDevice.shared.press(.home)
            RunLoop.current.run(until: Date().addingTimeInterval(20))
            T.app.activate()
            guard T.testo("Copia il risultato").waitForExistence(timeout: 30) else { throw Guasto("manca il risultato") }
            T.foto("54-prova-finestrella")
            return "risultato in una schermata"
        }
    }

    // MARK: 6. chiusura forzata

    func test6Chiusura() {
        T.passo("Chiusa a meta' e riaperta") {
            let titolo = "La lumaca dorme tre anni"
            try T.semina(idChiusa, titolo: titolo, look: "neon",
                         frasi: [("La lumaca dorme tre anni.", "Tre anni"), ("Si chiude nel guscio.", "Nel guscio"), ("Poi aspetta la pioggia.", "La pioggia")])
            _ = try T.gira(idChiusa, titolo: titolo)
            guard T.stato(idChiusa) == "rendering" else { throw Guasto("il video non era in lavorazione (\(T.stato(idChiusa)))") }
            T.app.terminate()
            guard T.stato(idChiusa) == "rendering" else { throw Guasto("il video e' finito prima della chiusura: prova non valida") }
            try T.avvia(T.semplice)
            guard T.aspetta(15, { T.stato(idChiusa) == "draft" }) else { throw Guasto("progetto bloccato: stato \(T.stato(idChiusa))") }
            try T.apri("Video")
            guard T.testo("Bozza").waitForExistence(timeout: 10) else { throw Guasto("nell'elenco non risulta Bozza") }
            T.foto("60-riaperta")
            try T.tocca(T.testo(titolo, inizio: true), "il progetto")
            let b = T.pulsante("Fallo")
            guard b.waitForExistence(timeout: 15) else { throw Guasto("non c'e' Fallo") }
            guard b.isEnabled else { throw Guasto("Fallo resta spento") }
            T.foto("61-pronta-da-rifare")
            return "torna Bozza e si puo' rifare"
        }
    }

    // MARK: 7. uno Short spiegato, dal testo della persona: il giro nuovo (scheda, atti, unione), senza modello

    func test7Spiegato() {
        let testo = "Perché la Luna ha tanti crateri? Ogni giorno dei sassi arrivano dallo spazio. Sulla Terra l'aria li frena e li brucia. La Luna invece non ha aria. Così ogni sasso colpisce la Luna e lascia un cratere. Senza pioggia e senza vento, il cratere resta lì. Per questo la Luna conserva ancora oggi i segni di miliardi di anni, e noi li vediamo da qui."
        var id = ""
        T.passo("Short spiegato: scheda") {
            if T.documenti() == nil { try T.avvia(T.semplice); RunLoop.current.run(until: Date().addingTimeInterval(20)) }   // prova corta: il primo avvio dopo l'installazione e' lento
            try T.avviaChat()
            let prima = Set(T.progetti().compactMap { $0["id"] as? String }), da = T.registro().count, gia = T.risposte().count      // quelle del video di prima non contano
            // dopo "Invia" si guardano solo i file: se l'app fosse impegnata XCTest interromperebbe la prova senza dire perche' (lo dice tools/telefono/sonda.sh)
            try scrivi("Fai un video con questo testo: " + testo, controlla: false)
            T.aspetta(min(200, T.resta), ogni: 1) { T.risposte().dropFirst(gia).contains { $0.contains("Fallo") || $0.contains("Non ho fatto il video") } }
            T.foto("60-spiegato-chat")
            guard let p = T.progetti().first(where: { !prima.contains($0["id"] as? String ?? "") }), let i = p["id"] as? String else { throw Guasto("nessun progetto nuovo; ultima risposta: \(T.risposte().last ?? "nessuna")") }
            id = i
            guard p["giro"] as? Bool == true else { throw Guasto("fatto con le scene di prima: \(p["fuoriCatalogo"] as? String ?? "")") }
            guard T.risposte().last?.contains("La scheda e' pronta") == true else { throw Guasto("figure non pronte: \(T.risposte().last ?? ""); registro: \(T.nuove(da).suffix(300))") }
            return "scheda con le figure pronta"
        }
        T.passo("Short spiegato: video") {
            guard !id.isEmpty, let titolo = T.progetto(id)?["youtubeTitle"] as? String else { throw Guasto("manca la scheda") }
            try T.avvia(T.semplice)      // la tastiera aperta copre le schede in basso; e cosi' si prova anche che la scheda del video resta
            try T.apri("Video")
            try T.tocca(T.testo(String(titolo.prefix(24)), inizio: true), "il progetto \(titolo)")
            guard T.pulsante("Fallo").waitForExistence(timeout: 15) else { T.foto("61-non-aperto"); throw Guasto("il video non si apre; si legge: \(T.app.staticTexts.allElementsBoundByIndex.prefix(12).map(\.label).joined(separator: " / "))") }
            let b = T.pulsante("Fallo")
            guard b.waitForExistence(timeout: 15) else { throw Guasto("non c'e' Fallo") }
            T.foto("61-spiegato-scheda")
            let da = T.registro().count, t = Date()
            b.tap()
            guard T.aspetta(min(90, T.resta), { T.stato(id) != "draft" }) else { T.chiudiAvviso(); throw Guasto("il video non parte; registro: \(T.nuove(da).suffix(300))") }
            var visto = false, tappe: [Int] = []
            T.aspetta(T.resta - 60, ogni: 2) {
                if let x = T.percento(da), x / 20 > (tappe.last ?? -1) / 20 || tappe.isEmpty { tappe.append(x) }
                if !visto, (T.percento(da) ?? 0) >= 30 { visto = true; T.foto("62-spiegato-disegno") }
                return !["rendering", "draft"].contains(T.stato(id))
            }
            guard T.stato(id) == "rendered" else { throw Guasto("stato \(T.stato(id)) (\(T.punto(da))) dopo \(Int(Date().timeIntervalSince(t))) s. \(T.progetto(id)?["lastError"] as? String ?? "")") }
            guard let docs = T.documenti(), let nome = T.progetto(id)?["videoFile"] as? String else { throw Guasto("manca il nome del file") }
            let copia = T.uscita.appendingPathComponent("spiegato.mp4")
            try? FileManager.default.removeItem(at: copia)
            try FileManager.default.copyItem(at: docs.appendingPathComponent("Videos/" + nome), to: copia)
            guard tappe.count >= 3 else { throw Guasto("il video c'e', ma l'avanzamento non si muove: \(tappe)") }
            return "finito in \(Int(Date().timeIntervalSince(t))) s, avanzamento \(tappe.map { "\($0)%" }.joined(separator: " "))"
        }
    }

    /// Un argomento senza forma (informatica) diventa uno schema, e "Rifallo meglio" risponde senza toccare le parole di chi ha scritto. Il video non si gira: lo fa gia' test7.
    func test8Schema() {
        let testo = "Come viaggia un messaggio in rete? Il telefono divide il messaggio in piccoli pacchetti. Ogni pacchetto parte dal telefono e arriva al router. Se un collegamento si rompe, i pacchetti prendono un'altra strada. Alla fine il computer mette i pacchetti in ordine. Così il messaggio arriva intero, anche se ha viaggiato a pezzi."
        var id = ""
        func frasi() -> [String] { (T.progetto(id)?["shots"] as? [[String: Any]] ?? []).compactMap { $0["narration"] as? String } }
        T.passo("Schema: scheda") {
            if T.documenti() == nil { try T.avvia(T.semplice); RunLoop.current.run(until: Date().addingTimeInterval(20)) }
            try T.avviaChat()
            let prima = Set(T.progetti().compactMap { $0["id"] as? String }), da = T.registro().count, gia = T.risposte().count      // quelle del video di prima non contano
            try scrivi("Fai un video con questo testo: " + testo, controlla: false)
            T.aspetta(min(200, T.resta), ogni: 1) { T.risposte().dropFirst(gia).contains { $0.contains("Fallo") || $0.contains("Non ho fatto il video") } }
            T.foto("70-schema-chat")
            guard let p = T.progetti().first(where: { !prima.contains($0["id"] as? String ?? "") }), let i = p["id"] as? String else { throw Guasto("nessun progetto nuovo; ultima risposta: \(T.risposte().last ?? "nessuna")") }
            id = i
            guard p["giro"] as? Bool == true else { throw Guasto("fatto con le scene di prima: \(p["fuoriCatalogo"] as? String ?? "")") }
            guard T.risposte().last?.contains("schema") == true else { throw Guasto("niente schema: \(T.risposte().last ?? ""); registro: \(T.nuove(da).suffix(300))") }
            return "schema pronto, \(frasi().count) frasi"
        }
        T.passo("Rifallo meglio") {
            guard !id.isEmpty, let titolo = T.progetto(id)?["youtubeTitle"] as? String else { throw Guasto("manca la scheda") }
            let parole = frasi()
            try T.avvia(T.semplice)
            try T.apri("Video")
            try T.tocca(T.testo(String(titolo.prefix(24)), inizio: true), "il progetto \(titolo)")
            guard T.pulsante("Fallo").waitForExistence(timeout: 15) else { throw Guasto("il video non si apre") }
            try T.scorri(T.pulsante("Altro"), fondo: 230).tap()
            try T.scorri(T.pulsante("Rifallo"), fondo: 230).tap()
            try T.scorri(T.pulsante("Rifallo meglio"), fondo: 230).tap()
            let esito = T.app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'non lo rifaccio uguale' OR label CONTAINS 'Guarda le figure' OR label CONTAINS 'rimasto com' OR label CONTAINS 'Il resto' OR label CONTAINS 'Che cosa non ti piace'")).firstMatch
            guard esito.waitForExistence(timeout: min(240, T.resta)) else { T.foto("71-rifallo-niente"); throw Guasto("nessuna risposta; registro: \(String(T.registro().suffix(400)))") }
            T.foto("71-rifallo")
            guard frasi() == parole else { throw Guasto("ha cambiato le parole della persona") }
            guard !esito.label.contains("Non sono riuscito") else { throw Guasto(esito.label) }
            return String(esito.label.prefix(160))
        }
    }

    /// "Tieni solo Google e canali", chiesto in chat: prima i numeri, poi il si'. Resta un messaggio solo, e i video mai pubblicati aspettano una risposta.
    func test9Pulizia() {
        let id = "00000000-0000-4000-8000-0000000000D4", titolo = "Il gatto beve poco"
        T.passo("Pulisci tutto, scritto in chat") {
            try T.semina(id, titolo: titolo, look: "neon", frasi: [("Il gatto beve poco.", "Beve poco"), ("Viene dal deserto.", "Il deserto")])
            try T.avviaChat()
            try scrivi("Pulisci tutto, tieni solo Google e canali", controlla: false)
            guard T.aspetta(30, { T.risposte().last?.contains("per farlo") == true }) else { throw Guasto("non chiede conferma: \(T.risposte().last ?? "")") }
            T.foto("80-pulizia-domanda")
            try tastoInChat("Sì, pulisci tutto").tap()
            guard T.aspetta(min(120, T.resta), ogni: 1, { T.risposte().contains { $0.hasPrefix("Pulizia fatta") } }) else { throw Guasto("non finisce: \(T.risposte().last ?? ""); registro: \(T.registro().suffix(300))") }
            T.foto("81-pulizia-fatta")
            // resta quel messaggio, piu' le domande ancora aperte delle prove di prima
            guard T.risposte().first?.hasPrefix("Pulizia fatta") == true, !T.risposte().contains(where: { $0.contains("per farlo") }) else { throw Guasto("in chat restano \(T.risposte())") }
            guard T.stato(id) == "draft" else { throw Guasto("il video mai pubblicato e' sparito senza chiedere") }
            return T.risposte().first ?? ""
        }
        T.passo("Video mai pubblicati: Tienili") {
            try T.avvia(T.semplice)      // riaperta: il riquadro c'e' ancora
            try T.tocca(T.pulsante("Tienili"), "Tienili", attesa: 30)
            guard T.aspetta(10, { !T.pulsante("Tienili").exists }) else { throw Guasto("il riquadro non se ne va") }
            try T.avvia(T.semplice)
            guard !T.pulsante("Tienili").waitForExistence(timeout: 5) else { throw Guasto("lo chiede un'altra volta") }
            guard T.stato(id) == "draft" else { throw Guasto("il video tenuto non c'e' piu'") }
            return "tenuto, e non lo chiede piu'"
        }
    }
}
