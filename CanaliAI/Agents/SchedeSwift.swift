import Foundation

/// Poche schede scritte da noi su Swift, SwiftUI e iOS, ognuna con la pagina ufficiale. Si danno al modello solo quando chiedi di programmazione Apple:
/// cosi' un modello piccolo parte da cose giuste. Il codice che scrive non lo prova nessuno: sul telefono Swift non si compila, e lo si dice sempre.
struct SchedaSwift: Sendable {
    var titolo: String, chiavi: [String], testo: String, pagina: String
    var url: String { "https://developer.apple.com/documentation/" + pagina }
}

enum SchedeSwift {
    static let avviso = "Sul telefono non posso compilare Swift: questo codice non l'ho provato. Provalo in Xcode, su un Mac."

    static let tutte: [SchedaSwift] = [
        .init(titolo: "Valori che possono mancare (optional)", chiavi: ["optional", "opzional", "nil", "unwrap", "guard", "if let", "punto interrogativo", "found nil"], testo: """
        `String?` puo' essere un testo o nil. Prima di usarlo si apre: `if let nome { ... }` oppure `guard let nome else { return }`. Con un valore di riserva: `nome ?? "Senza nome"`. Il punto esclamativo (`nome!`) chiude l'app se c'e' nil: e' la causa di "unexpectedly found nil".
        """, pagina: "swift/optional"),
        .init(titolo: "struct o class", chiavi: ["struct", "class", "classe", "classi", "differenza fra struct", "riferimento", "copia"], testo: """
        Una struct si copia: cambiando la copia, l'originale resta uguale. Una class e' condivisa: chi la tiene vede le stesse modifiche. Si parte da struct; class serve quando piu' parti devono avere proprio lo stesso oggetto, o quando un framework la chiede. Le viste SwiftUI sono struct.
        """, pagina: "swift/choosing-between-structures-and-classes"),
        .init(titolo: "Errori con try", chiavi: ["try", "catch", "throw", "throws", "errore da gestire", "do catch"], testo: """
        Una funzione che puo' fallire si segna `throws` e lancia un tipo `Error`. Chi la chiama scrive `do { let x = try leggi() } catch { print(error.localizedDescription) }`. `try?` trasforma l'errore in nil e il motivo si perde; `try!` chiude l'app se fallisce.
        """, pagina: "swift/error"),
        .init(titolo: "async/await e schermo", chiavi: ["async", "await", "task", "mainactor", "thread", "concorrenza", "si blocca", "background thread", "actor"], testo: """
        `await` aspetta senza bloccare l'app. Si chiama da una funzione `async`; da un bottone si apre `Task { await carica() }`, e in SwiftUI il modificatore `.task { await carica() }` parte quando la vista compare e si ferma quando sparisce. Quello che cambia lo schermo sta su `@MainActor`. I lavori pesanti non vanno sul MainActor, se no l'app si blocca.
        """, pagina: "swift/mainactor"),
        .init(titolo: "Stato in SwiftUI", chiavi: ["@state", "@binding", "state", "binding", "observable", "stateobject", "observedobject", "la vista non si aggiorna", "non si aggiorna", "swiftui"], testo: """
        SwiftUI ridisegna quando cambia lo stato. `@State private var n = 0`: valore semplice, tenuto da quella vista. `@Binding var n: Int`: una vista figlia che cambia il valore della madre, che le passa `$n`. Da iOS 17 un modello condiviso e' una `@Observable class`, tenuta con `@State` da chi la crea; prima si usava `ObservableObject` con `@Published` e `@StateObject`. Una variabile normale dentro la vista non si puo' cambiare.
        """, pagina: "swiftui/state"),
        .init(titolo: "Elenchi e pagine", chiavi: ["list", "lista", "navigationstack", "navigationlink", "navigazione", "foreach", "schermata", "pagina successiva", "elenco"], testo: """
        `NavigationStack { List(note) { n in NavigationLink(n.titolo, value: n) }.navigationDestination(for: Nota.self) { n in Dettaglio(nota: n) } }`. Il tipo deve essere `Identifiable` per List e `Hashable` per value. L'id non deve cambiare a ogni disegno, se no le righe saltano. NavigationStack c'e' da iOS 16; NavigationView e' quella vecchia.
        """, pagina: "swiftui/navigationstack"),
        .init(titolo: "Leggere da internet", chiavi: ["urlsession", "json", "api", "internet", "scaricare", "rete", "codable", "decodable", "http"], testo: """
        `let (dati, risposta) = try await URLSession.shared.data(from: url)`, poi si controlla `(risposta as? HTTPURLResponse)?.statusCode == 200` e si legge con `try JSONDecoder().decode([Nota].self, from: dati)`, dove `struct Nota: Codable`. iOS vuole https; un indirizzo http viene bloccato se non si mette un'eccezione in Info.plist. Le chiavi segrete non si scrivono nell'app: si possono estrarre.
        """, pagina: "foundation/urlsession"),
        .init(titolo: "Salvare i dati", chiavi: ["salvare", "salva", "userdefaults", "swiftdata", "core data", "coredata", "database", "appstorage", "file", "memorizzare", "keychain"], testo: """
        Una preferenza: `UserDefaults` o `@AppStorage("tema")`. File e foto: la cartella Documents, con `FileManager`. Un elenco di oggetti: SwiftData da iOS 17, con `@Model final class Nota`, `.modelContainer(for: Nota.self)` sulla scena, `@Query var note: [Nota]` e `context.insert(nota)`; prima si usava Core Data. Password e accessi: solo nel Keychain, mai in UserDefaults.
        """, pagina: "swiftdata"),
        .init(titolo: "Permessi", chiavi: ["info.plist", "permess", "fotocamera", "microfono", "usage description", "posizione", "galleria"], testo: """
        Prima di usare camera, microfono, posizione o tutta la galleria serve una frase in Info.plist (per la camera `NSCameraUsageDescription`): se manca, iOS chiude l'app. La domanda si fa quando serve, non all'avvio, e l'app deve funzionare anche con un no. Per far scegliere delle foto basta `PhotosPicker`, che non chiede il permesso.
        """, pagina: "bundleresources/information-property-list"),
        .init(titolo: "App chiusa o in sottofondo", chiavi: ["sottofondo", "background", "scenephase", "app chiusa", "bgtask", "notifica"], testo: """
        `@Environment(\\.scenePhase) private var fase` dice se l'app e' `.active`, `.inactive` o `.background`: quando va in background si salva. iOS poi la ferma dopo pochi secondi. Con BackgroundTasks si chiede un po' di tempo piu' tardi, ma lo decide iOS e non c'e' un'ora sicura.
        """, pagina: "backgroundtasks"),
        .init(titolo: "Usare UIKit in SwiftUI", chiavi: ["uikit", "uiviewrepresentable", "wkwebview", "uiview", "uiviewcontroller", "storyboard"], testo: """
        Una vista UIKit entra in SwiftUI con `UIViewRepresentable`: `makeUIView(context:)` la crea una volta, `updateUIView(_:context:)` la aggiorna quando cambia lo stato. I delegate stanno in un `Coordinator`. Per il contrario c'e' `UIHostingController(rootView:)`.
        """, pagina: "swiftui/uiviewrepresentable"),
        .init(titolo: "Provare e pubblicare un'app", chiavi: ["testflight", "app store", "pubblicare l'app", "pubblicare un'app", "firma", "certificat", "xcode", "installare sul telefono", "simulatore", "compilare"], testo: """
        Un'app iOS si compila con Xcode, che gira solo su Mac. Con un Apple ID gratuito si prova sul proprio iPhone, e dopo 7 giorni si reinstalla. Per TestFlight e App Store serve l'Apple Developer Program, che si paga ogni anno. La strada: Archive in Xcode, caricamento su App Store Connect, prova con TestFlight, poi la revisione di Apple.
        """, pagina: "xcode/distributing-your-app-for-beta-testing-and-releases"),
        .init(titolo: "L'app si chiude da sola", chiavi: ["crash", "si chiude", "crasha", "index out of range", "fatal error", "memoria"], testo: """
        In Xcode si guarda la prima riga della nostra app nella pila di chiamate. Cause comuni: `!` su un nil, un indice fuori dall'array (`index out of range`), una frase di permesso che manca in Info.plist, troppa memoria. Le immagini grandi si riducono prima di mostrarle. Dal telefono i rapporti si leggono in Xcode, Window, Devices and Simulators.
        """, pagina: "xcode/diagnosing-issues-using-crash-reports-and-device-logs"),
    ]

    /// Si parla di programmare per Apple? "Taylor Swift", il corriere e "fai uno short su Swift" no: li' le schede non servono.
    static func riguarda(_ testo: String) -> Bool {
        let t = ScriptParser.fold(testo)
        func c(_ r: String) -> Bool { t.range(of: r, options: .regularExpression) != nil }
        if ChatBrain.quickIntent(testo)?.name.hasPrefix("crea") == true { return false }
        if c(#"\bswiftui\b|\bxcode\b|\buikit\b|\btestflight\b|\bswiftdata\b|\burlsession\b|\bnavigationstack\b|\buiviewrepresentable\b|\bcore ?data\b|@(?:state|binding|observable|published|mainactor|main|appstorage)\b"#) { return true }
        let programma = #"\b(?:programm\w+|codice|codic\w+|svilupp\w+|compil\w+|funzion[ei]|variabil\w+|class[ei]|struct|optional|sintassi|linguaggio|errore|crash\w*|libreri[ae]|framework|script|array|async|await)\b"#
        if c(#"\bswift\b"#), !c(#"\btaylor\b|\bbonifico\b|\bbanca\b|\bbancario\b|\biban\b|\bsuzuki\b|\bcanzon\w+|\bcodice (?:swift )?(?:della|di una|bic)\b|\bbic\b"#) { return c(programma) || c(#"\b(?:in|con|imparare|usare|cos'?e'?|scriv\w+) swift\b"#) }
        return c(#"\b(?:iphone|ios|ipad|apple|app store)\b"#) && c(#"\b(?:programm\w+|codice|svilupp\w+|compil\w+|creare un'? ?app|fare un'? ?app|scrivere un'? ?app|pubblicare (?:un'|una |l'|la mia |la )?\s?app)\b"#)
    }
    /// Le due che c'entrano di piu'. Nessuna parola in comune: quella dello stato in SwiftUI se nomini SwiftUI, se no niente.
    static func scegli(_ testo: String, quante: Int = 2) -> [SchedaSwift] {
        let t = " " + ScriptParser.fold(testo) + " "
        func punti(_ s: SchedaSwift) -> Int {
            var n = 0
            for k in s.chiavi {
                let r = "(?<![a-z])" + NSRegularExpression.escapedPattern(for: k)
                guard t.range(of: r, options: .regularExpression) != nil else { continue }
                n += k == "swiftui" ? 1 : 1 + min(3, k.count / 4)
            }
            return n
        }
        var voti: [(i: Int, n: Int)] = []
        for (i, s) in tutte.enumerated() { let n = punti(s); if n > 0 { voti.append((i, n)) } }
        voti.sort { $0.n != $1.n ? $0.n > $1.n : $0.i < $1.i }
        return voti.prefix(quante).map { tutte[$0.i] }
    }
    /// Da mettere in fondo alla richiesta. "" = non si parla di questo.
    static func blocco(_ testo: String) -> String {
        guard riguarda(testo) else { return "" }
        let s = scegli(testo)
        return "\n\nSi parla di programmazione Apple. " + (s.isEmpty ? "" : "Appunti giusti, usali:\n" + s.map { "- \($0.titolo): \($0.testo.trimmingCharacters(in: .whitespacesAndNewlines))" }.joined(separator: "\n") + "\n")
            + "Tu sei su un telefono: Swift non lo puoi compilare e non puoi provare il codice. Non dire mai che l'hai provato. Se non sei sicuro di un nome, dillo."
    }
    /// In fondo alla risposta: i link ufficiali e, se c'e' del codice o l'hai chiesto, che non l'ha provato nessuno. Lo scrive il codice, il modello puo' scordarselo.
    static func coda(_ testo: String, risposta: String) -> String {
        guard riguarda(testo) else { return "" }
        let s = scegli(testo), r = ScriptParser.fold(risposta), link = s.isEmpty ? "" : "\n\nDocumentazione di Apple:\n" + s.map { "- \($0.titolo): \($0.url)" }.joined(separator: "\n")
        let gia = r.contains("non posso compilare") || r.contains("non riesco a compilare")
        return (gia ? "" : "\n\n" + avviso) + link
    }
}
