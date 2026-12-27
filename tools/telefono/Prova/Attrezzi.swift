import Foundation
import UIKit
import XCTest

struct Guasto: Error, CustomStringConvertible { let description: String; init(_ s: String) { description = s } }

/// Attrezzi della prova. Nel simulatore i file del Mac si leggono e si scrivono: la prova guarda direttamente i Documenti
/// dell'app (progetti, registro, video), quindi nell'app non serve nessun comando nascosto.
@MainActor
enum T {
    static let app = XCUIApplication()
    static let bundle = "com.canaliai.app.ci"
    /// <progetto>/uscita, la cartella che GitHub salva
    static let uscita: URL = {
        let u = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("uscita", isDirectory: true)
        try? FileManager.default.createDirectory(at: u.appendingPathComponent("schermate"), withIntermediateDirectories: true)
        return u
    }()
    /// Quando bisogna aver finito: lo scrive il workflow. Meglio un passo segnato "scaduto" che GitHub che taglia tutto.
    static let fine: Date = {
        let s = (try? String(contentsOf: uscita.appendingPathComponent("fine.txt"), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.flatMap(Double.init).map { Date(timeIntervalSince1970: $0) } ?? Date().addingTimeInterval(19 * 60)
    }()
    static var resta: Double { max(0, fine.timeIntervalSinceNow) }

    // MARK: esiti

    static func riga(_ esito: String, _ nome: String, _ testo: String, _ secondi: Double = 0) {
        let pulito = testo.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ")
        let r = "\(esito)\t\(nome)\t\(pulito.prefix(400))\t\(Int(secondi))\n"
        print("ESITO \(r)", terminator: "")
        let u = uscita.appendingPathComponent("esiti.tsv")
        if let h = try? FileHandle(forWritingTo: u) { h.seekToEndOfFile(); h.write(Data(r.utf8)); try? h.close() } else { try? Data(r.utf8).write(to: u) }
    }

    /// I guasti che XCTest segna da solo (un tocco o una scrittura non riusciti non lanciano errori): li scrive ProvaTelefono.record.
    nonisolated(unsafe) static var guastiXCTest: [String] = []

    /// Un passo: se va male lo scrive, fotografa lo schermo e si va avanti col prossimo.
    @discardableResult
    static func passo(_ nome: String, _ lavoro: () throws -> String) -> Bool {
        let t = Date(), prima = guastiXCTest.count
        do {
            guard resta > 5 else { throw Guasto("tempo finito prima di provarlo") }
            let testo = try lavoro()
            guard guastiXCTest.count == prima else { throw Guasto("un gesto non e' riuscito") }
            riga("OK", nome, testo, Date().timeIntervalSince(t))
            return true
        } catch {
            let perche = "\(error)" + (guastiXCTest.count > prima ? " [XCTest: \(guastiXCTest[prima])]" : "")
            riga("NO", nome, perche, Date().timeIntervalSince(t))
            foto("errore-" + nome)
            XCTFail("\(nome): \(perche)")
            return false
        }
    }
    static func avviso(_ nome: String, _ testo: String) { riga("AVVISO", nome, testo) }

    static func foto(_ nome: String) {
        let img = XCUIScreen.main.screenshot().image
        let file = String(nome.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }) + ".jpg"
        // meta' misura: si legge bene e pesa poco
        let s = CGSize(width: img.size.width * 1.5, height: img.size.height * 1.5)
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        let piccola = UIGraphicsImageRenderer(size: s, format: f).image { _ in img.draw(in: CGRect(origin: .zero, size: s)) }
        try? piccola.jpegData(compressionQuality: 0.75)?.write(to: uscita.appendingPathComponent("schermate/" + file))
    }

    // MARK: attese e tocchi

    @discardableResult
    static func aspetta(_ secondi: Double, ogni: Double = 0.5, _ vero: () -> Bool) -> Bool {
        let stop = min(Date().addingTimeInterval(secondi), fine)
        repeat {
            if vero() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(ogni))
        } while Date() < stop
        return vero()
    }

    static var viva: Bool { app.state == .runningForeground }

    /// Le impostazioni vere dell'app "Nessuna AI (solo comandi semplici)", e niente passaggio dalle versioni vecchie
    /// (toglierebbe al canale di prova la voce di Apple e vorrebbe scaricare quella da 400 MB).
    static let semplice = ["-engine", "templates", "-migratedNaturalVoice", "YES", "-migratedOnDeviceAI", "YES"]

    static func avvia(_ altri: [String] = []) throws {
        app.launchArguments = ["-AppleLanguages", "(it)", "-AppleLocale", "it_IT", "-chiDecideChiesto", "YES"] + altri   // senza il foglio "Chi decide?" dei canali vecchi
        app.launch()
        guard scheda("Chat").waitForExistence(timeout: 60) else { throw Guasto("l'app non mostra le schede (stato \(app.state.rawValue))") }
    }

    /// Riapre l'app sulla chat col mappamondo spento: l'app lo ricorda, e un passo andato male lo lascerebbe acceso ai successivi.
    static func avviaChat() throws {
        try avvia(semplice)
        guard aspetta(10, { app.buttons["Browser spento"].exists || app.buttons["Browser acceso"].exists }) else { throw Guasto("manca il mappamondo") }
        guard app.buttons["Browser acceso"].exists else { return }
        app.buttons["Browser acceso"].tap()
        guard app.buttons["Browser spento"].waitForExistence(timeout: 10) else { throw Guasto("il mappamondo non si spegne") }
    }

    static func scheda(_ nome: String) -> XCUIElement {
        let b = app.tabBars.buttons[nome]
        return b.exists ? b : app.buttons[nome].firstMatch
    }
    /// Le Impostazioni sono un foglio che copre le schede: prima di cambiarne una si chiude.
    static func chiudiImpostazioni() throws {
        let fine = app.buttons["Fine"].firstMatch
        for _ in 0..<3 where !fine.exists && app.navigationBars.buttons.firstMatch.exists && scheda("Chat").exists == false { app.navigationBars.buttons.firstMatch.tap(); _ = fine.waitForExistence(timeout: 2) }
        guard fine.exists else { return }
        fine.tap()
        guard aspetta(10, { !fine.exists }) else { throw Guasto("le Impostazioni non si chiudono") }
    }
    /// Una scheda in basso, o "Impostazioni" (l'ingranaggio in alto).
    static func apri(_ nome: String) throws {
        try chiudiImpostazioni()
        guard aspetta(15, { scheda(nome).exists }) else { throw Guasto("manca la scheda \(nome)") }
        scheda(nome).tap()
        chiudiAvviso()
        guard viva else { throw Guasto("l'app si e' chiusa aprendo \(nome)") }
    }

    /// Il primo elemento il cui testo comincia con (o contiene) queste parole.
    static func testo(_ s: String, inizio: Bool = false) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: inizio ? "label BEGINSWITH[c] %@" : "label CONTAINS[c] %@", s)).firstMatch
    }
    /// Proprio queste parole e basta: una frase piu' in alto che le contiene non vale.
    static func esatto(_ s: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", s)).firstMatch
    }
    static func pulsante(_ s: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", s)).firstMatch
    }

    /// Scorre in giu', un terzo di schermo alla volta e senza slancio, finche' si vede e si puo' toccare (non sotto la barra delle schede).
    /// `fondo`: quanto e' coperto in basso; nell'editor c'e' anche il tasto fisso.
    static func scorri(_ e: XCUIElement, volte: Int = 16, fondo: CGFloat = 110) throws -> XCUIElement {
        for _ in 0..<volte {
            if e.exists && e.isHittable && e.frame.maxY < app.frame.maxY - fondo { return e }
            trascina()
        }
        if e.waitForExistence(timeout: 2) { return e }
        throw Guasto("non trovo \(e) scorrendo la pagina")
    }

    /// Di suo dal bordo sinistro, dove non ci sono campi, interruttori o video che si prendono il gesto.
    static func trascina(da inizio: CGVector = CGVector(dx: 0.02, dy: 0.7), a arrivo: CGVector = CGVector(dx: 0.02, dy: 0.35)) {
        let da = app.coordinate(withNormalizedOffset: inizio), a = app.coordinate(withNormalizedOffset: arrivo)
        da.press(forDuration: 0.05, thenDragTo: a, withVelocity: .default, thenHoldForDuration: 0.1)
    }

    static func tocca(_ e: XCUIElement, _ nome: String, attesa: Double = 15) throws {
        guard e.waitForExistence(timeout: min(attesa, resta)) else { throw Guasto("non trovo \(nome)") }
        e.tap()
    }

    /// L'avviso "Attenzione" dell'app coprirebbe tutto: si legge, si annota e si chiude.
    static func chiudiAvviso() {
        let a = app.alerts.firstMatch
        guard a.exists else { return }
        avviso("Avviso dell'app", a.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " - "))
        foto("avviso")
        a.buttons.firstMatch.tap()
    }

    // MARK: i file dell'app

    static func documenti() -> URL? {
        let fm = FileManager.default
        var posti = [URL(fileURLWithPath: NSHomeDirectory()).deletingLastPathComponent()]
        if let s = try? String(contentsOf: uscita.appendingPathComponent("dati.txt"), encoding: .utf8) {
            posti.append(URL(fileURLWithPath: s.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        for p in posti {
            for d in (try? fm.contentsOfDirectory(at: p, includingPropertiesForKeys: nil)) ?? [] {
                let m = d.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
                if NSDictionary(contentsOf: m)?["MCMMetadataIdentifier"] as? String == bundle { return d.appendingPathComponent("Documents", isDirectory: true) }
            }
        }
        return nil
    }
    /// Da quanti secondi il filo principale dell'app non batte (Store/Battito.swift).
    static func fermo() -> Double {
        documenti().flatMap { try? String(contentsOf: $0.appendingPathComponent("battito.txt"), encoding: .utf8) }.flatMap(Double.init).map { Date().timeIntervalSince1970 - $0 } ?? 0
    }
    static func registro() -> String {
        documenti().flatMap { try? String(contentsOf: $0.appendingPathComponent("canaliai-log.txt"), encoding: .utf8) } ?? ""
    }
    static func progetti() -> [[String: Any]] {
        guard let u = documenti()?.appendingPathComponent("canaliai.json"), let d = try? Data(contentsOf: u),
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] else { return [] }
        return j["projects"] as? [[String: Any]] ?? []
    }
    static func progetto(_ id: String) -> [String: Any]? { progetti().first { $0["id"] as? String == id } }
    static func stato(_ id: String) -> String { progetto(id)?["status"] as? String ?? "assente" }
    /// Le risposte dell'AI in chat, dalla piu' vecchia.
    static func risposte() -> [String] {
        guard let u = documenti()?.appendingPathComponent("canaliai-chat.json"), let d = try? Data(contentsOf: u),
              let j = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] else { return [] }
        return j.filter { $0["fromUser"] as? Bool == false }.compactMap { $0["text"] as? String }
    }

    // MARK: il video di prova

    /// Scrive un canale e un progetto gia' pronti da girare, ad app chiusa: e' il copione che di solito scrive l'AI.
    static func semina(_ id: String, titolo: String, look: String, frasi: [(String, String)]) throws {
        if documenti() == nil { try avvia(semplice) }     // prova corta: l'app non e' mai stata aperta
        app.terminate()
        guard let docs = documenti() else { throw Guasto("non trovo i Documenti dell'app nel simulatore") }
        let d = try JSONSerialization.data(withJSONObject: Copione.db(id: id, titolo: titolo, look: look, frasi: frasi))
        try FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        try d.write(to: docs.appendingPathComponent("canaliai.json"), options: .atomic)
    }

    /// Video > progetto > Renderizza, con le dita come farebbe una persona. Torna la lunghezza del registro prima di partire.
    static func gira(_ id: String, titolo: String, foto nome: String? = nil) throws -> Int {
        try avvia(semplice)
        guard stato(id) == "draft" else { throw Guasto("il progetto di prova non e' stato letto dall'app (stato: \(stato(id)))") }
        try apri("Video")
        try tocca(testo(titolo, inizio: true), "il progetto \(titolo)")
        guard pulsante("Fallo").waitForExistence(timeout: 15) else { throw Guasto("l'editor non si apre") }
        if let nome { foto(nome) }
        let prima = registro().count
        pulsante("Fallo").tap()      // sta fisso in fondo: non serve scorrere
        // prima di disegnare l'app cerca foto vere con licenza libera: puo' metterci piu' di un minuto
        guard aspetta(min(150, resta), { stato(id) != "draft" }) else { foto("non-parte-" + id.suffix(2)); chiudiAvviso(); throw Guasto("il rendering non parte; registro: \(nuove(prima).suffix(400))") }
        return prima
    }

    /// Le righe del registro scritte dopo `da`.
    static func nuove(_ da: Int) -> String { String(registro().dropFirst(da)) }
    /// L'ultima percentuale del 3D scritta dopo `da`; nil = i fotogrammi non sono ancora cominciati.
    static func percento(_ da: Int) -> Int? {
        let t = nuove(da)
        // ".backwards" con le espressioni regolari non vale: tornava sempre la prima, cioe' 0%
        return t.components(separatedBy: "Rendering: ").dropFirst().reversed().lazy.compactMap { p -> Int? in
            let n = p.prefix { $0.isNumber }
            return !n.isEmpty && p.dropFirst(n.count).first == "%" ? Int(n) : nil
        }.first
    }
    static func punto(_ da: Int) -> String { percento(da).map { "\($0)%" } ?? "prima del 3D" }
}
