import Foundation

/// Quanto e come deve rispondere il modello a un passo. `pensa`: token al massimo per ragionare prima di rispondere, 0 = risponde subito.
struct ParametriAI: Hashable, Sendable { var tetto: Int, temperatura: Float, topP: Float = 1, topK = 0, pensa = 0 }

/// Tutto quello che il giro dice al modello, e con quali parametri, sta in questo file: quando arriva il modello addestrato si cambia solo qui.
/// I testi di Spiegatore, Autore e Porta sono quelli MISURATI (training/fatti/p1.py, ramo lavori/modello: catena2, frasi, porta3, porta4; P1b 22 e 23 coppie
/// vinte su 30): non si "migliorano" a occhio. La prova `giro` li confronta lettera per lettera col riferimento (tools/prove/giro/contratto/frasi.json).
enum MetodoFrasi {
    /// Dal 28 dicembre la lunghezza la decide la spiegazione, non un numero di frasi: sono le uniche righe diverse dal riferimento (la prova `giro` le elenca).
    // MARK: parametri
    static let spiegatore = ParametriAI(tetto: 560, temperatura: 0.3, topP: 0.8, topK: 20)
    static let autore = ParametriAI(tetto: 900, temperatura: 0.5, topP: 0.8, topK: 20)
    static let porta = ParametriAI(tetto: 6, temperatura: 0)
    // questi non sono nella prova P1b: sono controlli o scelte chiuse, quindi senza fantasia
    static let controllore = ParametriAI(tetto: 45, temperatura: 0)
    static let riparatore = ParametriAI(tetto: 400, temperatura: 0.3, topP: 0.8, topK: 20)
    static let immagini = ParametriAI(tetto: 4, temperatura: 0), passi = ParametriAI(tetto: 80, temperatura: 0)
    /// Frasi della fonte date al modello: nella prova erano al massimo dieci.
    static let fonti = 10
    /// Con i paragrafi interi scelti dal modello (FontiScelte) le frasi sono di piu', ma vengono dagli stessi pochi capoversi.
    static let frasiScelte = 16

    // MARK: Spiegatore (catena2)
    static let spiegatoreSystem = "Sei bravo a spiegare le cause delle cose a chi non sa niente dell'argomento. Usi solo le schede che ricevi. Parole semplici, frasi corte, italiano corretto con gli accenti."
    static func numerate(_ fonti: [String]) -> String { fonti.enumerated().map { "[\($0 + 1)] \($1)" }.joined(separator: "\n") }
    /// `vedere`: quello che la persona vuole vedere, solo se l'ha detto. Resta un passo da trovare nelle frasi della fonte, non un fatto.
    static func spiega(_ domanda: String, _ fonti: [String], vedere: [String] = []) -> String {
        """
        Domanda: \(domanda)

        Frasi della fonte:
        \(numerate(fonti))

        Prima rispondi in una frase, poi spiega la catena delle cause: tutti i passi che servono, da 3 a 9, ognuno causa del successivo, dall'inizio alla risposta, senza saltarne. Ogni passo finisce col numero della frase usata, per esempio [2]. Non usare storia, date o record se non servono a capire. Se un passo non sta in nessuna frase, non scriverlo.
        Formato:
        RISPOSTA: ...
        1. ... [4]
        2. ... [2]
        """ + (vedere.isEmpty ? "" : "\n\nChi ha chiesto il video ha scritto: \(vedere.joined(separator: ". ")). Metti questi passaggi nella catena, se stanno nelle frasi della fonte.")
    }

    // MARK: Autore (frasi)
    static let autoreSystem = "Scrivi video brevi in italiano corretto, con gli accenti, che spiegano UNA cosa facendola vedere. Rispondi solo con le frasi, una per riga, senza commenti."
    private static let esempio = """
    Perché il finestrino dell'aereo ha un buco? | 0
    A undicimila metri, fuori, l'aria spinge pochissimo. | 3
    Dentro la cabina, invece, l'aria spinge forte. | 3
    Questa differenza preme sul finestrino, che per sicurezza ha due lastre robuste. | 5
    Il buchino sta nella lastra interna, e lascia passare l'aria. | 1
    Così tutto lo sforzo va sulla lastra esterna. | 1
    Se si rompe, la seconda è ancora intera, pronta a reggere. | 2
    Quel buco, insomma, serve a tenere fresca la lastra di riserva. | 2
    """
    /// `difetti` e `prima`: il secondo e ultimo tentativo. `regole`: quelle del canale, solo se ci sono.
    static func racconta(_ domanda: String, _ fonti: [String], catena: String, difetti: [String] = [], prima: String = "", regole: String = "") -> String {
        var t = """
        Domanda: \(domanda)

        Frasi della fonte:
        \(numerate(fonti))

        Spiegazione da raccontare:
        \(catena)

        Racconta questa spiegazione a voce, come a un amico curioso. Una frase per riga, poi | e il numero della frase della fonte (0 per la domanda iniziale).
        Esempio su un altro argomento:
        \(esempio)

        Regole:
        - Racconta TUTTI i passi della spiegazione, uno dopo l'altro, e fermati solo quando è finita: da 6 a 18 frasi. La prima è la domanda o un gancio, massimo 12 parole. Le altre da 6 a 14 parole.
        - Scrivi per chi ascolta: una sola idea per frase. Se le idee sono due, fai due frasi. Dopo una frase lunga, una corta.
        - La punteggiatura dà il ritmo: virgola dove si prende fiato, punto dove finisce l'idea. Niente parentesi, sigle o simboli: "5 gradi", non "5 °C".
        - La parola più importante va in fondo alla frase: "Il buco sta nella lastra interna", non "Nella lastra interna sta il buco".
        - Frasi intere e naturali, con soggetto e verbo, legate fra loro (così, allora, ma, per questo). Mai appunti o titoli.
        - Ogni frase dice una cosa NUOVA e porta alla successiva. Mai ripetere la stessa idea con altre parole.
        - Solo cose scritte nelle frasi della fonte. Numeri e nomi solo se servono a capire, copiati uguali.
        - L'ultima frase dà la risposta alla domanda. Niente saluti, niente inviti, niente "scopriamo".
        """
        t += regole
        if !difetti.isEmpty {
            t += "\n\nIl tuo primo tentativo aveva questi difetti:\n- " + difetti.prefix(8).joined(separator: "\n- ")
            t += "\nPrimo tentativo:\n" + String(prima.trimmingCharacters(in: .whitespacesAndNewlines).prefix(3200)) + "\nRiscrivi tutte le frasi, corrette."
        }
        return t
    }

    // MARK: Porta (porta3, porta4). NON definitiva: in P3b ha fermato 12 false su 12 ma anche 5 vere su 30
    static let portaSystem = "Controlli se una fonte sostiene una domanda. Sei prudente: molte domande danno per vera una cosa falsa."
    static func portaCerca(_ affermazione: String, _ fonti: [String]) -> String {
        """
        Frasi della fonte:
        \(numerate(fonti))

        Affermazione: \(affermazione).

        Quale frase della fonte conferma che l'affermazione è vera, o la dà per scontata? Se la fonte la smentisce, la chiama leggenda o convinzione sbagliata, oppure non ne parla, scrivi 0.
        Rispondi solo con un numero.
        """
    }
    static func portaConferma(_ affermazione: String, _ frase: String) -> String {
        """
        Frase della fonte: \(frase)

        Secondo questa frase, è vero che \(affermazione)? Non serve che usi le stesse parole e non serve che spieghi il motivo.
        Rispondi con una parola sola: SÌ, NO oppure NON LO DICE.
        """
    }
    /// L'ultima possibilita': nessuna frase la dice da sola, ma tutte insieme la descrivono ("l'eco ripete la voce" e il suono che torna indietro in ritardo).
    static func portaInsieme(_ affermazione: String, _ fonti: [String]) -> String {
        """
        Fatti:
        \(numerate(fonti))

        Affermazione: \(affermazione)

        Mettendo insieme questi fatti, l'affermazione è vera? Rispondi SÌ se i fatti la dicono o la descrivono, anche con altre parole o spiegando come succede. Rispondi NO se i fatti dicono il contrario. Rispondi NON SI SA se ne parlano ma non basta per dirlo.
        Rispondi con SÌ, NO oppure NON SI SA.
        """
    }
    /// Un secondo parere senza fonti, che puo' solo fermare: vale insieme a quello di sopra, mai al suo posto.
    static func portaSaputa(_ affermazione: String) -> String {
        """
        Affermazione: \(affermazione)

        È una cosa vera, o è falsa, un luogo comune o una leggenda?
        Rispondi con una parola sola: VERA oppure FALSA.
        """
    }

    // MARK: Controllore e Riparatore
    /// Una frase per volta (Giro.confronta).
    static let controlloreSystem = """
    Confronti una frase di un video con la sua fonte. Rispondi con una riga sola:
    SI   se tutto quello che dice la frase c'e' nella fonte, anche con altre parole
    NO | che cosa non torna   se la frase aggiunge, cambia o rovescia qualcosa
    Attento a: causa ed effetto scambiati, cose diverse confuse, "sempre" o "solo" che la fonte non dice. Niente altro testo.
    """
    static func controlla(_ domanda: String, _ frase: String, fonte: String) -> String { "Domanda del video: \(domanda)\n\nFrase: \(frase)\nFonte: \(fonte)" }
    /// In coda, se la prima risposta non si capisce: a temperatura 0 la stessa domanda darebbe la stessa risposta.
    static let controlloreAncora = "\n\nRispondi adesso solo con SI oppure con NO | motivo"
    static let riparatoreSystem = """
    Riscrivi frasi di un video in modo che dicano solo quello che c'è nella fonte. Italiano corretto con gli accenti, parole semplici, frasi intere da 6 a 14 parole, con la parola più importante in fondo.
    Cambia solo il pezzo che non va e tieni il resto della frase. Una riga per ogni frase, col suo numero.
    """
    /// Le etichette vere in fondo alla domanda. Con un esempio fisso ("F2) la frase nuova") il modello scriveva solo quella riga: due frasi da rifare, una sola rifatta.
    static func riparatoreAncora(_ ids: [String]) -> String { "\n\nRiscrivi adesso, una riga per ogni frase:\n" + ids.map { "\($0)) la frase nuova" }.joined(separator: "\n") }

    // MARK: Immagini: solo una scelta chiusa, e solo dove il codice ha piu' possibilita'
    /// Una frase per volta: con tutte insieme il modello scambiava le righe. "Nessuna" e' una voce come le altre, sempre l'ultima.
    static let immaginiSystem = "Scegli che cosa far vedere mentre la voce dice una frase. Rispondi solo con un numero."
    static func immagini(_ domanda: String, _ frase: String, _ cose: [String]) -> String {
        "Domanda del video: \(domanda)\n\nLa voce dice: \(frase)\nSi puo' far vedere:\n" + (cose + ["nessuna: la frase parla d'altro"]).enumerated().map { "   \($0 + 1) = \($1)" }.joined(separator: "\n") + "\nQuale mostra proprio la cosa di cui parla la frase?"
    }
}
