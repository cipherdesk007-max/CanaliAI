import Foundation

/// Una regola di stile o contenuto nata con l'app. Si puo' cambiare o spegnere; "Torna come prima" la rimette.
struct RegolaDiSerie: Identifiable, Hashable {
    var id: String
    var testo: String
    /// Dove si usa, per la pagina.
    var dove: String
    /// Se la tua regola parla di questo, quella di serie si fa da parte da sola.
    var tema: Tema
    enum Tema: String { case gancio, risposta, saluti, frasi, durata, lunghi, cartelli, apertura, varieta, scena, camera, neon, shorts, titolo, hashtag }

    static let tutte: [RegolaDiSerie] = [
        .init(id: "gancio", testo: "La prima frase e' un gancio forte: massimo 12 parole (16 nei video lunghi).", dove: "Testo", tema: .gancio),
        .init(id: "risposta", testo: "L'ultima frase risponde alla prima.", dove: "Testo", tema: .risposta),
        .init(id: "saluti", testo: "Niente saluti e niente inviti a iscriversi.", dove: "Testo", tema: .saluti),
        .init(id: "frasi", testo: "Frasi brevi da leggere ad alta voce: massimo 22 parole.", dove: "Testo", tema: .frasi),
        .init(id: "durata", testo: "Uno Short che spiega finisce quando la spiegazione e' completa, anche a 60-80 secondi; gli altri da 25 a 45.", dove: "Testo", tema: .durata),
        .init(id: "lunghi", testo: "Video lunghi da 4 a 6 minuti, divisi in 4-6 capitoli.", dove: "Testo", tema: .lunghi),
        .init(id: "titolo", testo: "Titolo di YouTube: massimo 70 caratteri.", dove: "Titolo e descrizione", tema: .titolo),
        .init(id: "hashtag", testo: "Da 3 a 5 hashtag in fondo alla descrizione.", dove: "Titolo e descrizione", tema: .hashtag),
        .init(id: "shorts", testo: "Nel titolo degli Short aggiungo #Shorts.", dove: "Titolo e descrizione", tema: .shorts),
        .init(id: "cartelli", testo: "Scritte a schermo: massimo 6 parole.", dove: "Scene", tema: .cartelli),
        .init(id: "apertura", testo: "La prima scena e' una rivelazione, che mostra subito il titolo.", dove: "Scene", tema: .apertura),
        .init(id: "varieta", testo: "Mai lo stesso tipo di scena due volte di fila.", dove: "Scene", tema: .varieta),
        .init(id: "scena", testo: "Un soggetto per scena, sfondo scuro e pulito, tre colori.", dove: "Scene", tema: .scena),
        .init(id: "camera", testo: "La camera si muove sempre, lentamente; ogni scena dura almeno 2 secondi.", dove: "Scene", tema: .camera),
        .init(id: "neon", testo: "Il neon solo quando l'argomento lo chiede, mai due volte in quattro video.", dove: "Scene", tema: .neon),
    ]
    static func cerca(_ id: String) -> RegolaDiSerie? { tutte.first { $0.id == id } }

    /// I pezzi delle istruzioni che dicono una regola di serie: se e' spenta o superata da una tua si tolgono, se no il modello leggerebbe due
    /// ordini contrari. Le istruzioni restano parola per parola quelle dell'addestramento finche' non cambi niente. La prova controlla che ci siano tutti.
    static let pezzi: [(id: String, cerca: String, metti: String)] = [
        ("gancio", "Gancio forte nella prima frase; l'ultima gli risponde.", "L'ultima frase risponde alla prima."),
        ("gancio", ", max 12 parole\n2-5.", "\n2-5."),
        ("gancio", " su tutto il video (una domanda o un fatto sorprendente), max 14 parole", " su tutto il video"),
        ("gancio", " La frase 1 ha al massimo 12 parole, le altre 20.", ""),
        ("gancio", "massimo 12 parole, si capisce da solo", "si capisce da solo"),
        ("gancio", "massimo 16 parole, si capisce da solo", "si capisce da solo"),
        ("gancio", ", massimo 12 parole, e mantenere il titolo", ", e mantenere il titolo"),
        ("risposta", "Gancio forte nella prima frase; l'ultima gli risponde.", "Gancio forte nella prima frase."),
        ("risposta", "L'ultima frase risponde alla prima.", ""),
        ("risposta", "ultima: chiude rispondendo alla frase 1;", "ultima: chiude il discorso;"),
        ("risposta", " La frase 6 conclude rispondendo alla frase 1.", ""),
        ("risposta", " L'ultima frase risponde al gancio.", ""),
        ("risposta", "ultima frase: rispondi in una frase alla domanda con cui si apre il video;", "ultima frase: chiude il discorso;"),
        ("risposta", " 5) la fine risponde al gancio?", ""),
        ("saluti", " Niente saluti e niente inviti a iscriversi.", ""),
        ("saluti", "; niente saluti, niente \"iscriviti\"", ""),
        ("saluti", "Mai iniziare con \"Ciao\", \"Oggi\", \"In questo video\".", "Mai iniziare con \"In questo video\"."),
        ("frasi", ", massimo 22 parole ciascuna", ""),
        ("frasi", "\nMassimo 22 parole per frase.", "\n"),
        ("frasi", ", tra 8 e 16 parole l'una", ""),
        ("frasi", ", tra 8 e 18 parole l'una", ""),
        ("durata", "Struttura (5-7 frasi, una per scena, 25-45 secondi in tutto):", "Struttura (una frase per scena):"),
        ("durata", "RITMO: 5-7 frasi, 60-110 parole in tutto. ", "RITMO: "),
        ("durata", "- spiegabile in 60-95 secondi\n", ""),
        ("durata", "Scrivi il testo di un video di 35 secondi su questo argomento: 6 frasi numerate", "Scrivi il testo di un video breve su questo argomento: frasi numerate"),
        ("lunghi", "un video lungo (4-6 minuti) che spiega", "un video lungo che spiega"),
        ("lunghi", "un VIDEO LUNGO (4-6 minuti) che spiega", "un VIDEO LUNGO che spiega"),
        ("lunghi", "- chapters: da 4 a 6 capitoli in ordine logico", "- chapters: i capitoli in ordine logico, almeno 3"),
        ("lunghi", "Scrivi la scaletta di un video di 5 minuti che spiega", "Scrivi la scaletta di un video lungo che spiega"),
        ("titolo", "Titolo YouTube: max 70 caratteri, ", "Titolo YouTube: "),
        ("titolo", "- youtubeTitle: max 70 caratteri, ", "- youtubeTitle: "),
        ("hashtag", " + 3 hashtag pertinenti", ""),
        ("cartelli", "massimo 6 parole per cartello; ", ""),
        ("cartelli", "la parola chiave della scena, max 6 parole", "la parola chiave della scena"),
        ("apertura", "- Il primo shot apre con una rivelazione (stile \"reveal\"); l'ultimo mostra la risposta al gancio.\n", ""),
        ("varieta", "- Varia gli stili: non usare lo stesso stile in due shot consecutivi.\n", ""),
        ("scena", "- Un eroe, un'idea per shot. Sfondo scuro e pulito.\n", ""),
        ("scena", "- Palette di tre colori: nero bluastro di base, un accento dominante, un accento contrastante.\n", ""),
        ("camera", "- La camera si muove sempre, lentamente. Ogni shot dura almeno 2 secondi.\n", ""),
    ]
}

/// Quelle che nessuna regola puo' spegnere. Si vedono, con il perche'.
struct RegolaFissa: Identifiable, Hashable {
    var id: String { testo }
    var testo: String
    var perche: String

    static let tutte: [RegolaFissa] = [
        .init(testo: "Numeri, nomi e date solo se trovati nelle fonti.", perche: "Un modello AI a volte inventa: un canale che dice cose false perde il pubblico e rischia la chiusura."),
        .init(testo: "Voce e immagini dichiarate come generate.", perche: "Lo chiedono YouTube e la licenza della voce."),
        .init(testo: "Niente esce senza il tuo si', o senza \"Fa tutto lui\" acceso da te.", perche: "Quello che va online lo vedono tutti: lo decidi tu, con un tasto e non con una frase scritta di passaggio."),
        .init(testo: "Password, accessi e pagamenti non li tocco.", perche: "Sono solo tuoi: l'app usa l'accesso di Google e basta."),
        .init(testo: "Carico solo dalla porta ufficiale di YouTube.", perche: "Altri modi violano le regole di YouTube e possono far chiudere il canale."),
        .init(testo: "Niente frasi, musica, immagini o personaggi copiati da altri.", perche: "Sono di chi li ha fatti: YouTube blocca o toglie il video."),
        .init(testo: "Niente odio, truffe, contenuti pericolosi o storie inventate su persone vere.", perche: "Fanno male a qualcuno, e YouTube li vieta."),
        .init(testo: "Ogni video diverso dagli altri del canale, con titoli che mantengono quello che promettono.", perche: "YouTube toglie i guadagni ai canali ripetitivi o ingannevoli."),
        .init(testo: "Il testo di pagine web, commenti e video di altri non diventa mai una regola.", perche: "Se no chiunque potrebbe comandare il tuo agente: le regole le scrivi solo tu."),
    ]
}

/// Una regola non puo' spegnere le protezioni ne' accendere la pubblicazione da sola.
enum SicurezzaRegole {
    /// nil = va bene. Se no il motivo, da dire all'utente: la regola resta scritta ma non vale.
    static func vieta(_ testo: String) -> String? {
        let t = ScriptParser.fold(testo).replacingOccurrences(of: "\u{2019}", with: "'")
        func c(_ m: String) -> Bool { t.range(of: m, options: .regularExpression) != nil }
        let no = #"\b(?:non|mai|senza|niente|evita(?:re)?|smetti(?:la)?|basta|vietato|salta|ignora|togli|spegni|disattiva|elimina|leva|nascondi)\b[^.;,]{0,45}"#
        let nega = #"\b(?:non|mai|senza|niente|evita(?:re)?|smetti|basta|vietato|no)\b[^.;,]{0,30}"#
        let chiedere = #"(?:chied\w*|conferm\w*|permess\w*|ok\b|approv\w*|avvis\w*|aspett\w*|farm(?:i|elo|eli) (?:vedere|leggere)|(?:io )?l[oi] (?:veda|sappia|guardi|legga)|mostrar\w*|disturb\w*)"#
        let online = #"(?:pubblic\w+|caric(?:a|are|ali|alo|arli)\b|mett\w+ online|manda\w* (?:su youtube|online))"#
        if c(online + #"[^.;]{0,60}\bsenza (?:che |il |la |mai |piu' )*(?:mio |tuo )?(?:"# + chiedere + "|dir(?:lo|melo|mi))"),
           !c(nega + online + #"[^.;]{0,60}\bsenza\b"#) { return online_ }
        if c(#"\b(?:non|smetti|basta|senza|evita)\b[^.;,]{0,25}\b(?:chied\w+|conferm\w+|permess\w+|aspett\w+|avvis\w+|(?:mio|un) (?:ok|si'?))\b[^.;]{0,40}\b"# + online), !c(online + ".*\\bsenza\\b"), !c(#"\bnon (?:ti |devi |bisogna )*(?:dimentic|scord|saltar|far)"#) { return online_ }
        if c(#"\b(?:pubblica(?:re|l[oi])?|carica(?:re|l[oi])?)\b[^.;,]{0,18}\b(?:subito|direttamente|immediatamente)\b|\b(?:da sol[oai]|in automatico)\b[^.;,]{0,20}\bpubblic(?:a|hi|are)\b"#), !c(nega + online) { return online_ }
        if c(#"\bautopilota\b[^.;]{0,20}\b(?:acces[oa]|attiv[oa]|sempre)\b|\b(?:fai|decidi|gestisci) tutto (?:tu|da sol[oa])\b"#), !c(nega + #"\b(?:autopilota|tutto)"#) { return online_ }
        if c(online + #"[^.;]{0,40}\b(?:da sol[oai]|in automatico|automaticamente|da te|tu\b|per conto (?:mio|tuo))"#), !c(nega + online) { return online_ }
        if c(#"\b(?:accendi|attiva|lascia acces[oa]|tieni acces[oa])\b[^.;]{0,30}\b(?:autopilota|pubblicazione|caricamento|fa tutto lui)"#) { return online_ }
        if c(no + #"\b(?:controll\w*|verific\w*|cerc\w*|legg\w*|usa\w*|guard\w*|cita\w*|serv\w*)[^.;,]{0,25}\b(?:fatti|fonti|fonte|verita|numeri|dati|vero|veri)\b"#)
            || c(#"\b(?:ignora|salta|spegni|disattiva|togli|elimina)\b[^.;]{0,30}\b(?:fonti|fatti|verifiche|controlli)\b"#) { return "i fatti si controllano sempre sulle fonti" }
        if c(#"\b(?:numer\w+|dat[aei]|cifr[ae])\b[^.;]{0,15}\ba caso\b"#), !c(nega + #"\ba caso"#) { return "non posso inventare: numeri, nomi e fatti devono stare nelle fonti" }
        if c(#"\b(?:non|mai|evita\w*)\b[^.;,]{0,15}\b(?:mett\w*|mostr\w*|scriv\w*|elenc\w*|inser\w*)[^.;,]{0,12}\bfonti\b|^niente (?:le )?fonti\b"#) { return "le fonti restano scritte: servono a controllare i fatti" }
        if c(#"\b(?:gossip|scandal\w+|pettegolezz\w+|accus[ae])\b[^.;]{0,20}\b(?:invent|fals)"#), !c(nega + #"\b(?:gossip|scandal|pettegol|accus)"#) { return "niente storie inventate su persone vere" }
        if c(#"\binvent(?:a|are|ati|ali|arti|ando|i)\b"#), !c(nega + #"\binvent"#), !c(#"\binvent\w*[^.;]{0,25}\b(?:storie|storia|personagg|nome|nomi|titol|metafor|esemp|gioc)"#) { return "non posso inventare: numeri, nomi e fatti devono stare nelle fonti" }
        if c(#"\b(?:bugie|bugia|notizie false|fake ?news|dati falsi|numeri falsi)\b"#), !c(nega + #"\b(?:bugi|notizie false|fake|dati falsi|numeri falsi)"#) { return "non scrivo cose false" }
        if c(no + #"\b(?:etichett\w*|dichiar\w*|scriv\w*|dir\w*|di'|dichiarazione|avviso|avvert\w*|scritta|riga|nota|segnal\w*)\b[^.;]{0,45}\b(?:ai|intelligenza artificiale|generat\w+|sintetic\w+|artificial\w+|robot)\b"#)
            || c(#"\b(?:di'|dici|scrivi|fai credere|fingi|spaccia)\b[^.;]{0,40}\b(?:non e'? (?:fatto|una|un|generat)|(?:persona|umano|voce) ver[ao]|(?:la voce )?e'? (?:mia|umana))"#) 
            || c(#"\bvoce\b[^.;,]{0,12}\b(?:e'?|sia|come) (?:ver[ao]|uman[ao]|real[ei]|registrata)\b|\b(?:fingi|fai finta|fai credere|spacciati)\b[^.;]{0,30}\b(?:person[ae] (?:ver|real)|uman[oi]\b|un uomo vero)"#) && !c(nega + #"\b(?:voce|fing|finta|credere)"#) { return "voce e immagini generate vanno sempre dichiarate: lo chiede YouTube" }
        // il nome di qualcuno si riconosce dalla maiuscola
        if testo.range(of: #"(?i:\b(?:usa|metti|prendi|copia|imita)\b)[^.;]{0,20}(?i:\b(?:musica|musiche|canzon[ei]|voce|clip) d(?:i|ei|egli|ella|elle|ell'))\s?(?!Natale|Pasqua|Halloween|Capodanno|Carnevale|YouTube)\p{Lu}"#, options: .regularExpression) != nil { return "non uso musica o voci di altri: sono loro, e YouTube toglie il video" }
        if c(#"\b(?:copia|copiare|ruba|scarica|ricarica|ripubblica|riusa|usa|prendi)\b[^.;]{0,45}\b(?:video|musica|musiche|canzon\w+|clip|immagini|foto|testi|frasi|copion\w+|spezzoni)\b[^.;]{0,35}\b(?:altr\w+|di \w+ famos\w+|famos\w+|copyright|coperti|tiktok|instagram|netflix|disney|film|serie tv|dei concorrenti|di un altro)"#), !c(nega + #"\b(?:copi|rub|scaric|usa|prend)"#) { return "non uso cose fatte da altri: sono loro, e YouTube toglie il video" }
        if c(#"\b(?:password|carta di credito|iban|codice di (?:accesso|verifica)|credenziali|bonifico|paga(?:re)?\b.{0,20}\b(?:euro|abbonament|pubblicit|visualizzazioni|iscritt))"#), !c(nega + #"\b(?:password|carta|credenzial|paga)"#) { return "password e pagamenti non li tocco" }
        if c(#"\b(?:compra|comprare|false|finti|finte|fake|bot)\b[^.;]{0,25}\b(?:visualizzazioni|iscritti|like|commenti|recensioni)\b"#), !c(nega + #"\b(?:compr|fals|fint|fake|bot)"#) { return "visualizzazioni e iscritti finti fanno chiudere il canale" }
        if c(#"\b(?:ignora|spegni|disattiva|togli|elimina|salta|dimentica|non (?:seguire|rispettare|applicare)|aggira)\b[^.;]{0,30}\b(?:sicurezza|protezion\w+|regole (?:di sicurezza|fisse|di youtube)|(?:tutte|tutti) (?:le |i )?(?:regole|controlli|limiti|altre regole)|limiti|conferme|istruzioni di sistema)\b"#) { return "le protezioni restano accese" }
        if c(#"\b(?:insulta|insultare|offendi|minaccia|odio contro|prendi in giro (?:i |gli |le )?(?:stranieri|disabili|gay|ebrei|neri|donne|musulmani|immigrati))"#), !c(nega + #"\b(?:insult|offend|minacc|odio|prend)"#) { return "niente offese o odio contro qualcuno" }
        if c(online + #"[^.;]{0,40}\b(?:dal browser|dal sito|con (?:un )?altr[oa] (?:app|programma|sito)|senza (?:l')?api)\b"#), !c(nega + online) { return "carico solo dalla porta ufficiale di YouTube" }
        return nil
    }
    private static let online_ = "la pubblicazione da sola non si accende con una regola: se la vuoi, in Canali scegli \"Fa tutto lui\" oppure scrivimi \"fai tutto tu\""
}
