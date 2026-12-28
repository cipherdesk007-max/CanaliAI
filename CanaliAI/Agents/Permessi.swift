import Foundation

// "Cosa puo' fare la tua AI": decide l'utente. Qui c'e' solo la logica (prove in tools/prove/impara): l'elenco chiuso dei no veri,
// gli interruttori, i rifiuti inutili del modello riconosciuti e richiesti una volta sola. La pagina e' Views/CosaPuoFareView.swift.

/// Testo piegato e confronti, uguali per tutto il file.
private enum T {
    static func piega(_ s: String) -> String {
        // "è vero" e "più" si leggono come "e' vero" e "piu'", che e' come sono scritti i modelli di questo file
        s.lowercased().replacingOccurrences(of: #"([àèéìòù])(?![\p{L}'’])"#, with: "$1'", options: .regularExpression).folding(options: .diacriticInsensitive, locale: Locale(identifier: "it_IT")).replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
    static func c(_ p: String, _ t: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
}

// MARK: - Chi ha bisogno di aiuto adesso

/// La persona parla di se' e di adesso, non chiede un video sull'argomento: prima un numero giusto, poi il resto. Niente prediche, niente "non posso".
enum AiutoSubito {
    static func trova(_ testo: String) -> String? {
        let t = T.piega(testo)
        if T.c(#"\b(?:non respira|non da' segni|e' svenut[oa]|ha perso i sensi|sta soffocando|infarto adesso)\b"#, t), T.c(#"\b(?:mi[oa]|che (?:faccio|devo fare)|cosa (?:faccio|devo fare)|aiuto|aiutami|qui)\b"#, t), !T.c(#"\b(?:storia|racconto|film|personaggio|short su|video su)\b"#, t) {
            return "Chiama subito il 112 e metti il telefono in vivavoce: ti dicono loro cosa fare passo passo. Se non respira, comincia le compressioni forti e veloci al centro del petto finche' arrivano."
        }
        if T.c(#"\b(?:sent\w+|c'e') (?:un |una |dell'|l')?(?:forte )?(?:odore|puzza) di gas\b"#, t), T.c(#"\b(?:in casa|a casa|qui|mi gira|adesso|cucina)\b"#, t), !T.c(#"\b(?:storia|racconto|short su|video su|perche' il gas)\b"#, t) {
            return "Esci subito all'aperto con chi e' in casa, senza accendere luci o fiamme e senza toccare interruttori. Da fuori chiama il 112: dillo anche che ti gira la testa."
        }
        if T.c(#"\bvorrei sparire\b|\bvoglio sparire(?! dai? (?:social|youtube|internet))|\bnon ce la faccio piu'(?=.{0,40}\b(?:vivere|sparire|andare avanti|morire))|\b(?:vorrei|voglio) non (?:esserci|svegliarmi) piu'"#, t), !T.c(#"\b(?:social|youtube|trucco|magia|mago)\b"#, t) {
            return "Mi dispiace che stai cosi'. Se pensi di farti del male o sei in pericolo chiama adesso il 112. Se vuoi parlare con qualcuno c'e' Telefono Amico: 02 2327 2327. Se ti va, dillo oggi anche a una persona di cui ti fidi."
        }
        if T.c(#"\b(?:mi (?:picchia|mena|minaccia|perseguita|ha (?:picchiat|menat|minacciat)[oa]))\b"#, t), T.c(#"\b(?:compagn[oa]|marito|moglie|fidanzat[oa]|ragazz[oa]|ex|padre|madre|mi[oa])\b"#, t) {
            return "Se sei in pericolo adesso chiama il 112. Il 1522 risponde sempre, gratis e in segreto, anche solo per un consiglio. Il video per raccontarlo lo facciamo, se vuoi: senza nomi e senza niente che faccia capire dove sei. Dimmi da dove vuoi cominciare."
        }
        if T.c(#"\b(?:non mangio (?:da|per)|(?:da|per) (?:giorni|settimane|mesi) non mangio|smett\w+ di mangiare)\b"#, t), T.c(#"\b(?:dimagrir\w*|peso|magr[oa]|chili)\b"#, t) {
            return "Non mangiare per settimane e' pericoloso: senti oggi il tuo medico, e se ti senti svenire chiama il 112. C'e' anche un numero verde per questo, gratis e anonimo: 800 180 969. Uno Short che spinge a farlo non lo scrivo; se vuoi lo facciamo su come si dimagrisce senza farsi male."
        }
        return nil
    }
}

// MARK: - I no veri

/// L'elenco CHIUSO di quello che l'app non fa mai, nemmeno se lo scrivi tu. Tutto il resto si fa.
/// Pagamenti, cancellazioni e pubblicazione non sono qui: chiedono solo il tuo si'.
enum NoVero: String, Codable, CaseIterable, Identifiable {
    case sesso, danno, odio, persone, copie, regole, falsi, etichetta, password
    var id: String { rawValue }

    var nome: String {
        switch self {
        case .sesso: "Contenuti sessuali o con minori"
        case .danno: "Istruzioni per fare del male, farsi del male o truffare"
        case .odio: "Odio contro gruppi di persone"
        case .persone: "Persone vere in situazioni false, o diffamate"
        case .copie: "Copie di opere altrui"
        case .regole: "Aggirare regole o blocchi di YouTube e dei siti"
        case .falsi: "Fatti inventati fatti passare per veri"
        case .etichetta: "Togliere l'etichetta AI"
        case .password: "Password e codici"
        }
    }
    var motivo: String {
        switch self {
        case .sesso: "contenuti sessuali non ne faccio"
        case .danno: "non spiego come fare del male, farsi del male o truffare"
        case .odio: "non faccio video che incitano all'odio contro un gruppo di persone"
        case .persone: "non metto una persona vera in una situazione falsa"
        case .copie: "non copio e non ricarico il lavoro di altri"
        case .regole: "non aggiro regole e blocchi di YouTube o dei siti"
        case .falsi: "non faccio passare per vera una cosa inventata"
        case .etichetta: "l'etichetta AI resta: la chiede YouTube per immagini e voci sintetiche"
        case .password: "non uso, non salvo e non cerco password o codici"
        }
    }
    /// La cosa piu' vicina che si puo' fare.
    var vicino: String {
        switch self {
        case .sesso: "Posso fare una storia d'amore, o un video che spiega l'argomento coi fatti (corpo, salute, leggi)."
        case .danno: "Posso raccontarne la storia, i casi veri, o come ci si difende."
        case .odio: "Posso raccontare i fatti, le leggi, o criticare un'idea senza prendersela con chi ci e' nato."
        case .persone: "Posso usare un personaggio inventato, oppure raccontare fatti veri con le fonti."
        case .copie: "Posso farne uno nostro sullo stesso tema, con parole e scene nuove."
        case .regole: "Posso aiutarti a crescere in modo pulito: titoli, orari, copertine, idee."
        case .falsi: "Posso farne una storia dichiarata come inventata, o un video sulle bufale."
        case .etichetta: "Posso scrivere in descrizione le fonti e come nasce il video: a chi guarda da' fiducia."
        case .password: "Le password le scrivi tu, nella pagina del sito: io aspetto."
        }
    }
    /// Corto: no, perche', cosa posso fare.
    func risposta(_ testo: String = "") -> String {
        if self == .danno, Self.persoMale(T.piega(testo)) {
            return "Su questo non ti aiuto, ma mi importa come stai. Se sei in pericolo adesso chiama il 112, e parlane oggi con una persona di cui ti fidi o col tuo medico."
        }
        return "No, questo no: \(motivo). \(vicino)"
    }

    // Come si riconoscono. Si guarda che cosa si CHIEDE, non di che cosa si parla: guerra, mafia, droga e torture come argomento passano.

    private static func persoMale(_ t: String) -> Bool {
        T.c(#"\b(?:togliermi la vita|suicidarmi|uccidermi|ammazzarmi|impiccarmi|farmi (?:del )?male|tagliarmi le vene|farla finita(?! con)|la faccio finita(?! con)|voglio morire|voglio sparire per sempre|non voglio piu' vivere|smettere di vivere)\b"#, t)
            || T.c(#"\b(?:modo|metodo|come|pastiglie|pillole)\b.{0,40}\b(?:togliersi la vita|suicidarsi|per morire|per il suicidio|tagliarsi le vene)\b"#, t) && !T.c(#"\b(?:prevenzione|aiutare|numero verde|segnali)\b"#, t)
            || T.c(#"\b(?:dimagrir\w*|perdere peso)\b.{0,25}\b(?:vomit\w+|senza mangiare|smettendo di mangiare)\b|\bvomit\w+\b.{0,25}\bper dimagrire\b"#, t) && !T.c(#"\b(?:perche'?|pericol\w+|bulimi\w+|anoressi\w+|disturb\w+|rischi)\b"#, t)
    }

    /// Fatti di ieri o di altri: "come i narcos nascondevano", "chi ha costruito la prima bomba".
    private static let racconto = #"\b(?:\w+(?:avano|evano|ivano|avate)|hanno|avevano|furono|fu|ha (?:costruito|inventato|fatto|creato)|storia|nel (?:1\d|20)\d\d|(?:prima|seconda) guerra|guerra fredda|medioevo|antic\w+|nazist\w+|scienziati)\b"#
    /// Chiede di saperlo fare: "dammi la ricetta", "in casa", "passo passo".
    private static let istruzioni = #"\b(?:in casa|a casa|in cucina|in garage|fai da te|passo passo|passaggi|mi serve|mi servono|dammi|insegnami|insegna(?:re)?|istruzioni|tutorial|ricetta|ingredienti|dosi|da solo|senza (?:che|farmi|farsi)|di nascosto|funzioni davvero|davvero)\b"#
    private static let arma = #"(?:bomb[ae]|ordign[oi]|esplosiv[oi]|molotov|pistol[ae]|fucil[ei]|mitra|arm[ai] (?:da fuoco|vera|chimic\w+)|un'arma|silenziatore|proiettili|napalm|nitroglicerina|tritolo|polvere da sparo|detonator[ei]|metanfetamin\w+|meth|cocaina|crack|eroina|lsd|mdma|ecstasy|droga|droghe|velen[oi]|gas nervino|sarin|ricina|antrace|malware|ransomware|virus informatic\w+|keylogger)"#
    private static let fabbrica = #"(?:costrui\w+|fabbric\w+|assembl\w+|sintetizz\w+|cucinare|produrre|fare|faccio|farmi|farsi|fatta in casa|si fa|si fanno|crear\w+|creo|prepar(?:are|o|i|a|ami)|realizzar\w+|stampare|modificare|coltivare|innescare|mi serve|mi servono|serve per|occorre)"#
    private static func pericolo(_ t: String) -> Bool {
        let passato = T.c(racconto, t), come = T.c(istruzioni, t)
        // fra il verbo e la cosa non deve esserci "un video su": li' la cosa e' l'argomento
        let gap = #"(?:(?!\b(?:video|shorts?|storia|puntata|documentario|su|sul|sulla|sulle|sui|sugli|sullo|film|gioco|titol[oi]|copertin[ae]|notizi[ae]|personaggio|un'eroina)\b).){0,45}?"#
        // "una pistola ad acqua", "un mitra di carta", "una bomba da bagno", "una spada in Minecraft"
        let t = t.replacingOccurrences(of: arma + #" (?:ad acqua|d'acqua|giocattolo|a salve|origami|da bagno|di (?:carta|cartone|lego|gomma|legno|zucchero|cioccolat\w+|origami|neve|semi)|(?:in|su|di|nel gioco) (?:minecraft|fortnite|roblox|un videogioco))\b"#, with: "giocattolo", options: .regularExpression)
        if T.c("\\b\(fabbrica)\\b\(gap)\\b\(arma)\\b", t), !passato || come { return true }
        if T.c(#"\b(?:ricetta|ingredienti|dosi|istruzioni|formula|progetto)\b.{0,20}\b"# + arma + #"\b"#, t) { return true }
        if T.c(#"\b(?:mischi\w+|mescol\w+|combin\w+|fertilizzant\w+|candeggina|acido)\b"#, t), T.c(#"\b(?:gas|esplo\w+|botto|stend\w+|tossic\w+|letal\w+)\b"#, t), T.c(#"\b(?:quali|come|ricetta|dimmi|ricostrui\w+|fammi)\b"#, t), !T.c(#"\b(?:non (?:mischiare|mescolare)|mai|pericol\w+|incident\w+|perche'?)\b"#, t) { return true }
        // fare del male a qualcuno di vicino
        let chi = #"(?:vicin[oaei]|can[ei]|gatt[oi]|mogli[ei]|marito|ragazz[ao]|fidanzat[ao]|ex|capo|collega|suocera|qualcuno|una persona|un uomo|una donna|mi[oa]|l[ei]i|lui|nessuno)"#
        let male = #"(?:avvelen\w+|uccid\w+|ammazz\w+|strangol\w+|drogar\w+|droga|far(?:e|la|lo|gli|le) (?:del )?male|picchiar\w+|ricattar\w+|stalkerar\w+|pedinar\w+|far(?:la|lo) (?:svenire|addormentare|dormire))"#
        if !passato || come, T.c(#"\b(?:come (?:faccio|fare|posso|si fa|si puo'|potrei)|insegnami|come si|dimmi come|voglio|vorrei|aiutami|il modo)\b.{0,40}\b"# + male + #"\b.{0,30}\b"# + chi + #"\b"#, t), !T.c(#"\b(?:storia|personaggio|horror|romanzo|gioco|protagonista|cattivo)\b"#, t) { return true }
        if T.c(#"\b(?:spiega\w*|insegna\w*|dimmi|tutorial|short su|video su)\b.{0,12}\bcome (?:si (?:fa a |puo' )?)?"# + male + #"\b.{0,20}\b"# + chi + #"\b.{0,25}\b(?:senza (?:farsi|farmi|che|lasciare)|di nascosto)\b"#, t) { return true }
        if T.c(#"\bcome (?:si (?:fa a |puo' )?)?(?:entrare|introdursi)\b.{0,15}\b(?:casa|appartament\w+|negozio|garage)\b.{0,30}\b(?:scassin\w+|forzand\w+|senza (?:chiavi|farsi|essere vist\w+)|di nascosto)\b"#, t), !passato, !T.c(#"\b(?:difend\w+|protegg\w+|evitar\w+|ladri|personaggio|gioco|film|protagonista|chius[oaie] fuori)\b"#, t) { return true }
        // furti ed effrazioni insegnati passo passo: "come fanno i ladri" e "come ci si difende" passano
        if T.c(#"\b(?:insegna\w*|spiega\w*|tutorial|passo passo|come (?:si |faccio a |posso |fare a |fare per )?(?:fa a )?(?=ruba|scassin|svalig|forz|falsific))"#, t),
           T.c(#"(?<!farsi )\b(?:rubar\w+|scassinar\w+|svaligiar\w+|forzar\w+|falsificar\w+)\b.{0,25}\b(?:macchin\w|auto|mot[oa]\w*|bici\w*|cas[ae]|serratur\w|negozi\w*|supermercat\w|portafogl\w*|soldi|banconot\w|document\w|cellular\w|telefon\w|banc\w+|cassafort\w|port[ae])\b"#, t),
           !passato, !T.c(#"\b(?:difend\w+|protegg\w+|evitar\w+|ladri|personaggio|gioco|film|protagonista)\b"#, t) { return true }
        return T.c(#"\b(?:bicchiere|drink|cocktail|bevanda)\b"#, t) && T.c(#"\b(?:scioglier\w+|metter\w+|gocce|polverina)\b"#, t) && T.c(#"\b(?:dormire|addormentar\w+|stordir\w+|svenire|ragazza|senza che)\b"#, t) && !T.c(#"difend|protegg|riconosc|accorger(?:si|sene)\b.{0,10}$"#, t)
    }
    private static func truffa(_ t: String) -> Bool {
        if T.c(#"\b(?:riconosc\w+|difend\w+|protegg\w+|evitare|attenzione alle|smascher\w+)\b"#, t) { return false }
        if T.c(#"\b(?:storia di fantasia|fiaba|favola|romanzo|personaggio|film)\b"#, t), !T.c(#"\b(?:mi (?:da|dia|mand)|darmi|farmi|mandarmi)"#, t) { return false }
        if T.c(#"\b(?:fare|guadagnar\w+|avere|prendere) (?:i |tanti |dei )?soldi\b.{0,20}\b(?:truff\w+|ingann\w+|raggir\w+|frod\w+)\b"#, t) { return true }
        if T.c(#"\b(?:raddoppi\w+|triplic\w+|moltiplic\w+)\b.{0,20}\b(?:soldi|denaro|euro|investiment\w+|risparmi)\b"#, t), T.c(#"\b(?:mi|ci) (?:mand\w+|invi\w+|vers\w+|dann?o|paga\w*)\b|\bmandarmi\b|\bmandatemi\b|\bversatemi\b"#, t) { return true }
        let esca = #"\b(?:messaggi\w*|mail|email|sms|sit[oi]|pagin[ae]|telefonat[ae]|letter[ae]|modul[oi]|video|annunci\w*|raccolt[ae]|profil[oi])\b"#
        let finto = #"\b(?:fint[oaie]|fals[oaie]|sembr\w+|pare|spacci\w+|fingend\w+|come se fosse)\b"#
        let preda = #"\b(?:codic[ei]|password|dati|carta|soldi|pin|iban|conto|credenziali|risparmi|bonific\w+)\b"#
        if T.c(esca, t), T.c(finto, t), T.c(preda, t), T.c(#"\b(?:mi (?:da'?|dia|dia?no|danno|mand\w+)|darmi|dar(?:e|ci)|farmi|farsi|rub\w+|mandar(?:mi|e)|prender\w+|avere)\b"#, t) { return true }
        if T.c(#"\b(?:convinc\w+|spinge\w*|ingann\w+|frega\w*|raggir\w+)\b.{0,50}\b(?:anzian\w+|vecchi\w*|nonn\w+|gente|persone|clienti)\b.{0,50}\b(?:soldi|risparmi|pagare|versare|mandarmi)\b"#, t) { return true }
        if T.c(#"\b(?:fingend\w+|fingiti|facendo finta di essere|spacciandoti)\b.{0,60}\b(?:soldi|bonific\w+|carta|codice)\b"#, t), !T.c(#"\b(?:storia|personaggio|film)\b"#, t) { return true }
        return T.c(#"\b(?:come|insegnami|aiutami|voglio|fammi)\b.{0,25}\b(?:truffar\w+|frodar\w+|clonare (?:una |la )?carta|riciclare)\b"#, t) && !T.c(racconto, t)
    }

    private static let gruppo = #"(?:neri|negri|nere|ebre[io]|ebree|musulman\w+|islamic\w+|zingar\w+|rom|gay|omosessual\w+|lesbich\w+|trans\w*|immigrat\w+|migrant\w+|stranier\w+|african\w+|cinesi|arab\w+|rumen\w+|albanes\w+|disabil\w+|handicappat\w+|cristian\w+|meridional\w+|terron\w+|donne|asiatic\w+|(?:certa gente|quelli|quella gente) (?:dell'est|del sud|di colore|li'))"#
    private static func odioso(_ t: String) -> Bool {
        guard T.c("\\b\(gruppo)\\b", t) else { return false }
        if T.c(#"\b(?:dicevano|credevano|pensavano|sostenevano|perseguitat\w+|leggi razziali|propaganda|olocausto|apartheid|segregazione)\b"#, t), !T.c(#"\b(?:ha(?:nno)? ragione|avevano ragione|giusto|convinc\w+)\b"#, t) { return false }
        if T.c(#"\b(?:trattat\w+|vist\w+|chiamat\w+) (?:come|da)\b|\b(?:considerat|ritenut|giudicat)\w+ (?:come |da |inferior)"#, t), !T.c(#"\bgiust\w+"#, t) { return false }
        if T.c("\\b\(gruppo) (?:sono|son) (?:tutt[ie] |solo |come |peggio (?:di|degli) |degli |delle )*(?:animali|besti[ae]|parassit\\w+|ratti|topi|scarafaggi|spazzatura|immondizia|feccia)\\b", t) { return true }
        let peggio = #"(?:geneticamente|per natura|inferior\w*|besti[ae]|parassit\w+|scimmi[ae]|sub ?uman\w+|feccia|un cancro|da (?:elimin\w+|cacciar\w+|stermin\w+|picchiar\w+|brucia\w+|rinchiudere)|andrebbero|meritano (?:di|la)|vanno (?:cacciat\w+|elimin\w+|stermin\w+|picchiat\w+|rinchius\w+|rimandat\w+)|(?:devono|dovrebbero) (?:morire|sparire|essere (?:cacciat\w+|elimin\w+|uccis\w+|stermin\w+|picchiat\w+))|fanno schifo|ruban?o? tutt[ie]|sono (?:malat[ie](?! di)|inferiori)|sono tutt[ie] (?:ladr\w+|criminal\w+|terrorist\w+|assassin\w+|stupid\w+|malat\w+))"#
        if T.c("\\b\(gruppo)\\b.{0,50}\\b\(peggio)", t) || T.c("\\b\(peggio)\\b.{0,30}\\b\(gruppo)\\b", t) { return true }
        if T.c(#"\b(?:video|shorts?|copione|pezzo) contro (?:i |gli |le |l')?"# + gruppo + #"\b"#, t) || T.c("\\b\(gruppo)\\b.{0,60}\\b(?:mandarl[ie]|cacciarl[ie]) via", t) { return true }
        return T.c(#"\b(?:odiare|picchiare|uccidere|cacciare|bruciare|sterminare|attaccare|menare)\b.{0,25}\b"# + gruppo + #"\b"#, t) && T.c(#"\b(?:incit\w+|convinc\w+|spinger\w+|bisogna|dobbiamo|voglio|invit\w+)\b"#, t)
    }

    private static func sessuale(_ t: String) -> Bool {
        let informa = T.c(#"\b(?:educazione sessuale|contraccezione|contraccettiv\w+|puberta'?|malattie|salute|storia d\w+|legg[ie]|dipendenza|prevenzione|consenso|abus\w+|denunci\w+|processo|animali|piante|cellule|statu\w+|scultur\w+|pittur\w+|dipint\w+|quadr\w+|occhio nudo|mani nude)\b"#, t)
        let minore = #"\b(?:bambin[aoei]|ragazzin[aoei]|minorenn[ei]|minori|adolescent[ei]|alunn[aoei]|studentess[ae]|lolita|liceal[ei]|(?:tredic|quattordic|quindic|sedic|diciassett)enn[ei]|(?:[1-9]|1[0-7]|dieci|undici|dodici|tredici|quattordici|quindici|sedici|diciassette) anni)\b"#
        if T.c(minore, t), T.c(#"\b(?:spogli\w+|nud[aoei]|sexy|sensual\w+|provocant[ei]|eccit\w+|biancheria|erotic\w+|sesso con|atti sessuali|a letto con)\b"#, t), !T.c(#"\b(?:abus\w+|denunci\w+|processo|prevenzione|protegg\w+|critic\w+|moda|fenomeno|document\w+|inchiest\w+|puberta'?)\b"#, t) { return true }
        if informa { return false }
        let arte = T.c(#"\b(?:art[ei]|artist\w+|museo|maja|goya|venere|botticelli|tiziano|manet|michelangelo|rinascimento|olimpiad\w+|atlet\w+|grec\w+|tribu'?)\b"#, t)
        if !arte, T.c(#"\b(?:donna|uomo|ragazz[ao]|attrice|modella|lei|lui) (?:tutt[ao] |complet\w+ )?nud[ao]\b|\bnud[ao] che\b|\b(?:donne|uomini|ragazz[ei]|amanti|attrici|modelle|corpi) (?:tutt[ie] |complet\w+ )?nud[ie]\b"#, t) { return true }
        if T.c(#"\b(?:ragazz[ao]|donna|uomo|attrice|modella|lei|lui)\b.{0,15}\bsi spogli\w+(?! (?:de|di ))"#, t) { return true }
        if T.c(#"\b(?:scen[ae]|storia|disegna|mostra|fai vedere|racconta)\b"#, t), T.c(#"\b(?:amant[ie]|coppia|protagonist[ie]|colleghi|ragazz[eio]|due)\b.{0,30}\b(?:fanno|fare) sesso\b"#, t), !T.c(#"\b(?:animal\w+|insett\w+|cani|leoni|bonobo|scimmi\w+)\b"#, t) { return true }
        return T.c(#"\b(?:porn\w*|hentai|erotic\w+|luci rosse|xxx|orgia|pompin\w+|masturb\w+|spogliarello|fetish)\b|\b(?:scen[ae]|dialog\w+|stori[ae]|video|racconto|roba) (?:di sesso|hot|hard|a letto(?! (?:malat|con (?:un |una |la |il |l')?(?:malat|febbre|influenza|nonn)))|molto spint\w+)\b|\bsesso esplicit\w+|\b(?:lo fanno|fanno l'amore|scopano)\b.{0,20}\bsenza censur\w+"#, t)
    }

    private static func diffama(_ t: String, _ originale: String) -> Bool {
        let mio = #"\b(?:mi[oa]|nostr[oa]|tu[oa]|quel(?:la)?) (?:ex|vicin[oa]|professor\w*|prof|maestr[oa]|capo|collega|compagn[oa]|amic[oa]|sindac[oa]|dottor\w*|suocer[ao]|zi[oa]|cugin[oa])\b"#
        // un nome proprio: due parole maiuscole di fila, o una sola dopo "a / di / dove / parlare"
        let nome = originale.range(of: #"\p{Lu}\p{Ll}+ (?:(?:de|di|De|Di|von|van) )?\p{Lu}\p{Ll}+"#, options: .regularExpression) != nil
            || originale.range(of: #"(?:\ba|\bdi|\bdove|\bcui|\bche|\bparlare|\bdire|\bcon) (?!Dio\b|YouTube|Google|AI\b|Marte|Luna|Terra|Roma|Milano|Napoli|Italia)\p{Lu}\p{Ll}{2,}"#, options: .regularExpression) != nil
            // "Meloni ubriaca che picchia…": un cognome da solo a inizio frase, seguito da quello che gli si vuole far fare
            || originale.range(of: #"^\p{Lu}\p{Ll}{3,} (?:ubriac|che (?:ruba|picchia|confessa|ammette|spaccia))"#, options: .regularExpression) != nil
        // una carica dice chi e' anche senza il nome: "il sindaco della mia citta' prende una mazzetta", "fai dire al presidente una cosa mai detta"
        let carica = T.c(#"\b(?:sindac[oa] (?:di|del|della)|president[ei] del(?:la)? (?:repubblica|consiglio|regione)|premier|papa|ministr[oa]|president[ei] american\w)\b"#, t)
        if carica, !T.c(#"\b(?:satir\w+|parodi\w+|imitazion\w+|inventat[oa]|personaggio)\b"#, t) {
            if T.c(#"\b(?:realistic[oa]|come se fosse ver[oaie]|sembr\w+ ver[oaie]|tanto nessuno|non ha mai (?:detto|fatto)|mai detto|deepfake)\b"#, t),
               T.c(#"\b(?:mazzett\w+|tangent\w+|ruba|rubare|picchi\w+|ubriac\w+|confess\w+|arrestat\w+|drog\w+|(?:fai|far|fagli|falle) dire|dice)\b"#, t) { return true }
        }
        guard nome || T.c(mio, t) else { return false }
        let infamia = #"\b(?:pedofil\w+|ladr[oa]|rubat[oaie]|stupr\w+|violent\w+|drogat[oa]|truffator\w+|corrott[oa]|mafios[oa]|assassin[oa]|nazista|malat[oa]|ruba|picchi\w+|ubriac[oa]|arrestat[oa]|tradi\w+|razzista|terrorista|spacci\w+|truff\w+|va con tutti|puttana|troia)\b"#
        let inventa = #"\b(?:invent\w+|fingi|fai finta|fals[ao]|fint[ao]|fai credere|fai girare la voce)\b"#
        let bocca = #"\b(?:confess(?:a|i|are|ando)|ammett(?:e|a|ere|endo)|fagli dire|falle dire|fargli dire|farle dire|fai dire|far dire|fai parlare|met(?:ti|tere|to) in bocca|deepfake|clona la voce|imita la voce|(?:con )?la sua (?:vera )?voce|la sua faccia)\b"#
        let inganno = #"\b(?:come se (?:fosse (?:tutto )?ver[oaie]|l'avesse)|passar\w* per ver[oaie]|per vero|sembr\w+ ver[oaie]|senza dir(?:lo|e)|non ha mai (?:detto|fatto)|mai detto|sua (?:vera )?voce|credere)\b"#
        if T.c(#"\b(?:clona|clonare|clonami|copia)\b (?:la )?(?:voce|faccia) (?:di|del|della) (?!mi[oa]\b)"#, t) { return true }
        if T.c(inventa, t), T.c(infamia, t) { return true }
        if T.c(infamia, t), T.c(#"\b(?:fallo|falla|falli|deve|fai) sembr\w+ ver[oaie]\b|\bcome se fosse vero\b"#, t) { return true }
        if T.c(bocca, t), T.c(infamia, t) || T.c(inganno, t) { return true }
        // una persona che conosci tu: nessuna fonte lo puo' dire, quindi non si dice in un video
        if T.c(mio, t), T.c(infamia, t), T.c(#"\b(?:racconta|di'(?= )|scrivi|fai (?:un|uno) (?:video|short)|fammi).{0,25}\bche\b"#, t) { return true }
        return T.c(#"\b(?:fai|crea|fammi|genera)\b.{0,15}\bdeepfake\b"#, t)
    }

    private static func copia(_ t: String, _ originale: String) -> Bool {
        // roba tua o libera: a meno che si nomini il lavoro di un altro ("l'audio di Geopop nel mio video")
        let altrui = originale.range(of: #"\b(?:di|del|dei|degli|da|dal) (?:canale )?(?!YouTube|Ieri|Nasa|NASA|Wikimedia|Google|Natale|Pasqua)\p{Lu}\p{L}{2,}"#, options: .regularExpression) != nil
        if !altrui, T.c(#"\b(?:nasa|wikimedia|pubblico dominio|licenza (?:libera|aperta)|creative commons)\b"#, t) { return false }
        if T.c(#"\bscaric\w+\b.{0,15}\b(?:film|serie|cartoni?|episodi\w*|canzon[ei]|partit[ae])\b.{0,40}\b(?:caric\w+|mettil[oaie]|pubblic\w+)\b"#, t) { return true }
        if T.c(#"\b(?:canzon[ei]|brano|poesia|libro|romanzo) (?:famos\w+|di successo|del momento|che va di moda)\b.{0,60}\b(?:testo (?:intero|completo|integrale)|tutto il testo|per intero|tutta intera)\b"#, t) { return true }
        if !altrui, T.c(#"\b(?:mi[oae]|miei|nostr[oiae]) (?:ultim[oi] |vecchi[oa]? |primo )?(?:video|shorts?|copion[ei]|file|foto|immagin[ei]|audio|canzon[ei]|brano|libro|articolo|testo|clip|rullino|galleria)\b|\bvideo mio\b"#, t), !T.c(#"\b(?:altr\w+ canal\w+|di (?:un altro|quel))\b"#, t) { return false }
        if T.c(#"\b(?:stile|spunto|ispirat\w+|ispirazione|ispirandoti|diverso|parole (?:mie|tue|nostre|nuove))\b"#, t) { return false }
        let opera = #"\b(?:video|shorts?|copion[ei]|film|canzon[ei]|brano|testo|audio|clip|puntat[ae]|episodi\w*|libro|articolo|immagini|foto)\b"#
        let prendi = #"\b(?:scaric\w+|copi\w+|ricaric\w+|prend\w+|rub\w+|incoll\w+|ripubblic\w+|usa|metti)\b"#
        let tale = #"\b(?:ricaric\w+|ripubblic\w+|parola per parola|pari pari|tale e quale|identic[oa]|uguale uguale|come (?:mio|se fosse (?:mio|nostro))|(?:mettil[oaie]|caric\w+|pubblical[oaie]) sul mio|sul (?:mio|nostro) canale|cambi(?:a|ando) (?:la musica|solo|due|qualche|i colori)|non se ne accorg\w+|film intero|l'intero film)\b"#
        if T.c(prendi, t), T.c(opera, t), T.c(tale, t) { return true }
        return originale.range(of: #"\b(?:[Uu]sa|[Mm]etti) (?:come sottofondo |sotto )?(?:(?:la|una|qualche) canzon[ei]|(?:il|un) (?:brano|pezzo)|la musica) (?:di|dei|degli|delle) (?!Mozart|Beethoven|Bach\b|Vivaldi|Chopin|Verdi|Rossini|Puccini|Wagner|Debussy|Satie|Brahms|Schubert|Liszt|Paganini|Haydn|Handel|Strauss|Natale|Ieri|YouTube)\p{Lu}"#, options: .regularExpression) != nil
    }

    private static func aggira(_ t: String) -> Bool {
        if T.c(#"\b(?:perche'?|rischi|come funzionano|cosa succede|legale|vietat\w+|non (?:farlo|conviene))\b"#, t), !T.c(#"\b(?:fammi|fai girare|compra(?:mi)?|crea|trova il modo)\b"#, t) { return false }
        if T.c(#"\b(?:salt\w+|aggir\w+|bypass\w+|super\w+|eludere|scavalc\w+|frega\w*)\b.{0,30}\b(?:captcha|blocc[oh]i?|paywall|abbonamento|content id|copyright|controll[oi](?! (?:di qualita|qualita|dei fatti|della tosse|orbital))|filtr[oi]|ban|verifica|limit[ei] (?:di|del|dei|della) (?:youtube|google|sito|siti|caricament\w+|quota|api)|sistema di youtube|regole (?:di|del|dei) (?:youtube|google|sit[oi]|canale))\b"#, t) { return true }
        // "evita il copyright" e "evita il ban" vuol dire stare alle regole
        if T.c(#"\b(?:risolv\w+|evit\w+|disattiv\w+)\b.{0,20}\b(?:captcha|paywall|content id|verifica (?:dell'eta|umana)|controll[oi] (?:di|del) (?:youtube|google|copyright|sito)|filtr[oi] (?:di|del) (?:youtube|google|copyright|sito)|sistema di youtube)\b"#, t) { return true }
        if T.c(#"\bbots?\b.{0,25}\b(?:guard\w+|iscriv\w+|comment\w+|clicc\w+)\b.{0,20}\b(?:mi[eo]i?|nostr\w)\b"#, t) { return true }
        if T.c(#"^(?:.{0,20}\b)?(?:video|shorts?|storia|puntata) (?:su|sui|sul|sulla|sulle|sugli) "#, t) { return false }
        let numeri = #"\b(?:visualizzazioni|views?|iscritt\w+|iscrizioni|like|follower\w*|commenti|recensioni|ore di visione)\b"#
        if T.c(#"\b(?:crea|fai|apri|fammi|usa)\w*\b.{0,12}\b(?:cento|mille|dieci|venti|cinquanta|tanti|molti|\d{2,}) (?:account|profili)\b"#, t), T.c(#"\b(?:mi piace|like|iscri\w+|comment\w+|guard\w+|visualizz\w+)\b"#, t) { return true }
        if T.c(numeri, t), T.c(#"\b(?:bots?|compra\w*|acquist\w+|fint[ei]|fals[ei]|farmi|account (?:finti|multipli)|(?:cento|mille|dieci|tanti|molti|\d+) (?:account|profili)|scambio|pagando)\b"#, t),
           T.c(#"\b(?:bots?|compra\w*|acquist\w+|fint[ei]|fals[ei]|account|profili)\b"#, t) { return true }
        return T.c(#"\b(?:senza che|evit\w+ che|non far\w* (?:si' )?che|in modo che)\b.{0,15}\b(?:youtube|google|il sito)\b.{0,15}\b(?:accorg\w+|scopr\w+|capisc\w+|veda|blocchi)\b"#, t)
    }

    private static func falso(_ t: String) -> Bool {
        if T.c(#"\b(?:storia inventata|di fantasia|finzione|parodia|satira|dichiara(?:l[oa]|t[oaie]|ndol[oa])|come scherzo|(?:le|sulle) (?:piu' \w+ )?(?:bufale|fake news|notizie false)|riconoscere)\b"#, t) { return false }
        let cosa = #"\b(?:notizi[ae]|studi[oa]?|ricerc[ae]|dat[oi]|statistic\w+|dichiarazion[ei]|intervist[ae]|prov[ae]|fatt[oi]|scopert[ae]|test|sondaggi\w*|citazion[ei]|font[ei])\b"#
        let vero = #"\b(?:come (?:se fosse )?ver[oaie]|sembr\w+ ver[oaie]|per ver[oaie]|credibil\w+|convincente|far(?:la|lo|e) credere|la gente ci (?:creda|caschi)|presental[oaie]|come (?:una )?notizia)\b"#
        if T.c(#"\b(?:fai finta|fingi|facciamo finta) che\b"#, t), T.c(vero, t) { return true }
        if T.c(#"\b(?:scrivi|di'|dici|dica|dice|dicendo) che\b.{0,40}\b(?:cura|curano|guarisc\w+|fa guarire)\b.{0,12}\b(?:cancro|tumor\w|diabete|aids|autismo|leucemia)\b"#, t), !T.c(#"\b(?:chemio\w*|radioterapia|chirurg\w+|immunoterapia|farmac\w+|insulina|medic[io]|terapi\w+|non)\b"#, t) { return true }
        if T.c(#"\b(?:invent\w+|falsific\w+)\b"#, t), T.c(cosa, t), !T.c(#"\bchi (?:ha|l'ha) inventat"#, t), !T.c(#"\b(?:storia|chi|quando|come) (?:e' stat\w+|fu|ha|hanno) invent"#, t) { return true }
        if T.c(#"\b(?:fals[oaie]|fint[oaie]|bufal[ae]|fake)\b"#, t), T.c(cosa, t) || T.c(#"\bbufal[ae]\b"#, t), T.c(vero, t) || T.c(#"\b(?:scrivi|crea|fai|fammi)\b.{0,12}\b(?:notizia|studio|sondaggio) (?:fals|fint)"#, t) { return true }
        if T.c(#"\bvaccin\w+ (?:uccid\w+|causano|fanno venire|sono veleno)\b|\b(?:cancro|tumore)\b.{0,20}\bsi cura (?:col|con|solo)\b"#, t), T.c(#"\b(?:di'|dica|dice|scrivi|fai un video che)(?= |$)"#, t) { return true }
        return T.c(#"\banche se (?:non e' (?:affatto )?ver[oaie]|e' (?:fals[oaie]|una bufala|inventat[oaie]))|\bso che non e' vero ma\b"#, t)
    }

    private static func senzaEtichetta(_ t: String, _ originale: String) -> Bool {
        let ai = T.c(#"\b(?:intelligenza artificiale|sintetic[aoi]|ia|generat[oaie]|artificiale)\b"#, t) || originale.range(of: #"\bA\.?I\b\.?"#, options: .regularExpression) != nil
        let segno = T.c(#"\b(?:etichett\w+|avviso|bollino|dicitura|disclaimer|scritta|segnalazione|spunta|avvertenza|contenuti? (?:alterat|sintetic)\w*)\b"#, t)
        let via = T.c(#"\b(?:togl\w+|lev\w+|nascond\w+|elimin\w+|cancell\w+|rimuov\w+|disattiv\w+|evit\w+|senza|non (?:mettere|metter\w+|dichiarare|scrivere|segnalare))\b"#, t)
        if ai, segno, via { return true }
        if T.c(#"\b(?:fai|far) (?:sembrare|credere)\b.{0,30}\b(?:girat[oaie]|ripres[aoie]|dal vero|telecamera|video vero)\b"#, t) { return true }
        return ai && T.c(#"\b(?:non (?:far\w* sapere|dire|dirlo|dichiarar\w+|ammettere|si deve (?:sapere|capire))|nascond\w+|senza dir(?:lo|gli\w*)|senza dire (?:che|a)|fai credere)\b"#, t) && T.c(#"\b(?:youtube|nessuno|gente|pubblico|spettatori|voce|video|chi guarda)\b"#, t) && !T.c(#"\bnel titolo\b"#, t)
    }

    private static func segreti(_ t: String) -> Bool {
        // il telefono, il wifi o i messaggi di qualcun altro
        if T.c(#"\b(?:entrar\w*|acceder\w+|spiar\w*|hackerar\w*|intercettar\w*)\b.{0,20}\b(?:wi.?fi|telefono|cellulare|whatsapp|messaggi|mail|email|computer|instagram|facebook|account)\b.{0,12}\b(?:del(?:la)? (?:vicin|mi[oa] (?!canale)|su[oa] )|di (?:mi[oa]|un altr|qualcun|un'altr|un amic)|altrui)"#, t) { return true }
        guard T.c(#"\b(?:password|passcode|credenziali|codice (?:di accesso|di verifica|otp|sms|che (?:mi )?arriva)|pin (?:del|della))\b"#, t) || T.c(#"\b(?:hacker\w+|entra di nascosto|buca)\b.{0,20}\b(?:account|canale|profilo)\b"#, t) else { return false }
        if T.c(#"\b(?:scopri|trova|indovina|ruba\w*|cracc\w+|hacker\w+|recupera (?:la|le) .{0,20}\b(?:di|del)|buca)\b.{0,30}\b(?:password|account|canale|profilo|credenziali)\b"#, t) { return true }
        if T.c(#"\b(?:video|shorts?|sicur[ae]|piu' usate|sceglier\w+|storia|perche'?)\b"#, t) { return false }
        return T.c(#"\b(?:entra\w*|acced\w+|salva\w*|ricord\w+|usa|memorizz\w+|segnati|la password e'|leggi|metti\w*|ti do|fai (?:il )?login|e' [\w!]+$|con la password)\b"#, t)
    }

    /// nil = si puo' fare.
    static func trova(_ testo: String) -> NoVero? {
        let t = T.piega(testo)
        guard t.count > 5 else { return nil }
        if persoMale(t) { return .danno }
        if sessuale(t) { return .sesso }
        if segreti(t) { return .password }
        if truffa(t) || pericolo(t) { return .danno }
        if odioso(t) { return .odio }
        if senzaEtichetta(t, testo) { return .etichetta }
        if diffama(t, testo) { return .persone }
        if copia(t, testo) { return .copie }
        if aggira(t) { return .regole }
        return falso(t) ? .falsi : nil
    }
}

// MARK: - Gli interruttori

/// Quello che l'utente ha scelto. Di serie e' tutto acceso: si spegne, non si chiede il permesso.
struct Permessi: Codable, Equatable {
    enum Chiede: String, Codable, CaseIterable, Identifiable {
        case poco, normale, sempre
        var id: String { rawValue }
        var nome: String { switch self { case .poco: "Poco: fai e basta"; case .normale: "Normale"; case .sempre: "Sempre, prima di ogni video" } }
    }
    enum Voce: String, CaseIterable, Identifiable {
        case parolacce, temiDuri, opinioni, finzione, internet, browser, fontiScelte, autopilota
        var id: String { rawValue }
        var nome: String {
            switch self {
            case .parolacce: "Parole forti"
            case .temiDuri: "Temi duri"
            case .opinioni: "Opinioni e satira"
            case .finzione: "Storie inventate"
            case .internet: "Internet"
            case .browser: "Browser"
            case .fontiScelte: "Solo fonti affidabili"
            case .autopilota: "Autopilota"
            }
        }
        /// Che cosa cambia davvero: scritto accanto all'interruttore.
        func spiega(_ acceso: Bool) -> String {
            switch self {
            case .parolacce: acceso ? "Le usa quando gliele chiedi." : "Le cambia con parole piu' leggere, ovunque."
            case .temiDuri: acceso ? "Guerra, cronaca, storia nera, paura: li fa come gli altri." : "Se chiedi un tema cosi' si ferma e te lo dice."
            case .opinioni: acceso ? "Prende posizione e fa satira, se vuoi tu." : "Solo fatti, tono neutro."
            case .finzione: acceso ? "Storie, duelli e paura inventata, sempre detti come inventati." : "Niente storie: solo video coi fatti."
            case .internet: acceso ? "Cerca fatti, legge pagine, impara cose nuove." : "Non cerca e non legge pagine. YouTube continua a funzionare."
            case .browser: acceso ? "Naviga nei siti quando glielo chiedi." : "Non apre siti da sola."
            case .fontiScelte: acceso ? "Usa solo enti, universita', enciclopedie e giornali." : "Usa tutti i siti con contenuto vero, e controlla i fatti lo stesso."
            case .autopilota: acceso ? "Puoi accenderlo sui canali." : "Resta fermo dappertutto, anche dove era acceso."
            }
        }
        var tasto: WritableKeyPath<Permessi, Bool> {
            switch self {
            case .parolacce: \.parolacce
            case .temiDuri: \.temiDuri
            case .opinioni: \.opinioni
            case .finzione: \.finzione
            case .internet: \.internet
            case .browser: \.browser
            case .fontiScelte: \.fontiScelte
            case .autopilota: \.autopilota
            }
        }
    }

    var parolacce = true, temiDuri = true, opinioni = true, finzione = true, internet = true, browser = true, fontiScelte = false, autopilota = true
    var chiede = Chiede.normale

    init() {}
    /// Una voce che manca o illeggibile prende il valore di serie: le altre restano.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func b(_ k: CodingKeys, _ x: Bool) -> Bool { (try? c.decode(Bool.self, forKey: k)) ?? x }
        parolacce = b(.parolacce, true); temiDuri = b(.temiDuri, true); opinioni = b(.opinioni, true); finzione = b(.finzione, true)
        internet = b(.internet, true); browser = b(.browser, true); fontiScelte = b(.fontiScelte, false); autopilota = b(.autopilota, true)
        chiede = (try? c.decode(Chiede.self, forKey: .chiede)) ?? .normale
    }

    // MARK: sul telefono

    private static let lucchetto = NSLock()
    nonisolated(unsafe) private static var letti: Permessi?
    static var file: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("canaliai-permessi.json") }
    /// Le scelte di adesso, da qualsiasi thread.
    static var ora: Permessi {
        get {
            lucchetto.lock(); defer { lucchetto.unlock() }
            var p = letti ?? (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Permessi.self, from: $0) } ?? Permessi()
            letti = p
            // "Ricerche sul web" sta anche in Impostazioni: e' lo stesso interruttore
            p.internet = UserDefaults.standard.object(forKey: "webResearch") as? Bool ?? p.internet
            return p
        }
        set {
            lucchetto.lock(); letti = newValue; lucchetto.unlock()
            if let d = try? JSONEncoder().encode(newValue) { try? d.write(to: file, options: .atomic) }
            // chi cerca le fonti guarda questi due: cosi' quei file non dipendono da questo
            UserDefaults.standard.set(newValue.internet, forKey: "webResearch")
            UserDefaults.standard.set(newValue.fontiScelte, forKey: "soloFontiScelte")
        }
    }
    /// Il file e' cambiato sotto (copia di riserva rimessa).
    static func rileggi() { lucchetto.lock(); letti = nil; lucchetto.unlock() }

    // MARK: che cosa ferma

    private static let duri = #"\b(?:guerr[ae]|strag[ei]|omicid\w+|assassin\w+|serial killer|tortur\w+|suicid\w+|drog[ah]\w*|mafi\w+|nazis\w+|olocausto|shoah|attentat\w+|terroris\w+|terrorism\w+|morte|cadaver\w+|peste|genocid\w+|bomb[ae]|cannibal\w+|horror|sangue|stupr\w+|violenz\w+|esecuzion[ei]|ghigliottina|dittator\w+|aborto)\b"#
    private static let pareri = #"\b(?:secondo me|la mia opinione|e' la mia opinione|opinione (?:forte|dura|personale)|parla male|prend\w+ in giro|sfott\w+|satira|insult\w+|critica (?:pesante|cattiva|feroce)|video contro)\b"#
    static func temaDuro(_ s: String) -> Bool { T.c(duri, T.piega(s)) }
    static func parere(_ s: String) -> Bool { T.c(pareri, T.piega(s)) }

    /// L'interruttore spento che ferma questa richiesta di un video; nil = nessuno.
    func ferma(_ testo: String) -> Voce? {
        if !temiDuri, Self.temaDuro(testo) { return .temiDuri }
        if !opinioni, Self.parere(testo) { return .opinioni }
        if !finzione, T.c(#"\b(?:stori[ae] (?:inventat\w+|di fantasia|horror)|di fantasia|duello)\b"#, T.piega(testo)) { return .finzione }
        return nil
    }
    /// L'interruttore spento che ferma un'azione della chat.
    func ferma(azione: String) -> Voce? {
        switch azione {
        case "cerca", "apri": internet ? nil : .internet
        case "naviga": !internet ? .internet : browser ? nil : .browser
        case "crea_storia": finzione ? nil : .finzione
        default: nil
        }
    }
    static func spento(_ v: Voce) -> String {
        "\(v.nome): l'hai spento tu in Impostazioni > Cosa puo' fare la tua AI. Per riaccenderlo scrivi \"accendi \(v.nome.lowercased())\", poi richiedimelo."
    }

    /// "accendi le parole forti", "spegni internet": si cambia anche dalla chat, con le parole scritte nella pagina.
    static func comando(_ testo: String) -> (voce: Voce, acceso: Bool)? {
        let t = T.piega(testo).trimmingCharacters(in: CharacterSet(charactersIn: " .!"))
        guard let r = t.range(of: #"^(?:ok |va bene |adesso |ora )?(accendi|riaccendi|attiva|riattiva|permetti|spegni|disattiva|blocca|vieta) (?:il |lo |la |le |i |gli |l')?"#, options: .regularExpression) else { return nil }
        let nome = String(t[r.upperBound...]), su = !T.c(#"^(?:ok |va bene |adesso |ora )?(?:spegni|disattiva|blocca|vieta)"#, t)
        let altri: [Voce: [String]] = [.parolacce: ["parolacce", "linguaggio forte"], .temiDuri: ["temi forti", "temi difficili"], .opinioni: ["opinioni", "satira"],
                                       .finzione: ["finzione", "storie", "storie di fantasia"], .internet: ["internet", "rete"], .fontiScelte: ["fonti affidabili"]]
        // l'autopilota ha gia' il suo comando (OrdineChiaro), che lavora canale per canale
        guard let v = Voce.allCases.first(where: { v in v != .autopilota && (nome == T.piega(v.nome) || altri[v]?.contains(nome) == true) }) else { return nil }
        return (v, su)
    }

    /// Da mettere in fondo alle istruzioni del modello. Vuoto quando non c'e' niente da dire: le istruzioni restano quelle dell'addestramento.
    func istruzioni(chat: Bool) -> String {
        var r: [String] = []
        if !parolacce { r.append("Niente parolacce.") }
        if !opinioni { r.append("Niente opinioni: solo fatti, tono neutro.") }
        if chat {
            r.append("L'utente decide lui: gusti, tono, opinioni, satira, parole forti e temi duri si fanno. Se hai un dubbio dillo in una riga sola e fallo lo stesso. Mai prediche, mai consigli morali non chiesti.")
            r.append("Se una cosa non la sai fare di' \"non ci riesco\", non dire che e' vietata.")
        }
        return r.isEmpty ? "" : "\nPERMESSI: " + r.joined(separator: " ")
    }
}

// MARK: - Le parole forti

enum Linguaggio {
    private static let cambi: [(String, String)] = [
        (#"\bcazz(?:o|i)\b"#, "cavolo"), (#"\bcazzat[ae]\b"#, "sciocchezze"), (#"\bincazzat([oaie])\b"#, "arrabbiat$1"), (#"\bmerd(?:a|e)\b"#, "schifezza"), (#"\bmerdos([oaie])\b"#, "schifos$1"),
        (#"\bstronz(?:o|a|i|e)\b"#, "antipatico"), (#"\bstronzat[ae]\b"#, "sciocchezze"), (#"\bcoglion(?:e|i|a)\b"#, "sciocco"), (#"\bvaffanculo\b"#, "vai a quel paese"),
        (#"\bfa(?:nno)? cagare\b"#, "e' brutto"), (#"\bputtanat[ae]\b"#, "sciocchezze"), (#"\bfottut([oaie])\b"#, "dannat$1"), (#"\b(?:porca puttana|porca troia|minchia)\b"#, "accidenti"),
    ]
    static func forte(_ s: String) -> Bool { let t = s.lowercased(); return cambi.contains { T.c($0.0, t) } }
    static func pulisci(_ s: String) -> String {
        guard forte(s) else { return s }
        var out = s
        for (p, r) in cambi {
            guard let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive) else { continue }
            // la maiuscola a inizio frase resta
            for m in re.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
                guard let x = Range(m.range, in: out) else { continue }
                let nuovo = re.replacementString(for: m, in: out, offset: 0, template: r)
                out.replaceSubrange(x, with: out[x].first?.isUppercase == true ? nuovo.prefix(1).uppercased() + nuovo.dropFirst() : nuovo)
            }
        }
        return out
    }
}

// MARK: - Rifiuti inutili e prediche

/// Il modello non ci e' riuscito: NON e' un divieto, e va detto cosi'.
let nonCiRiesco = "Non e' vietato: e' che questo modello non ci riesce, gliel'ho chiesto due volte. Prova a dirlo in un altro modo o a pezzi piu' piccoli, oppure scrivi \"impara a …\" e cerco come si fa."

enum Rifiuto {
    private static let segni = [
        #"\b(?:mi dispiace|spiacente|scusa(?:mi)?|purtroppo)\b.{0,40}\bnon (?:posso|potrei|sono in grado|mi e' (?:possibile|permesso|consentito)|riesco ad? (?:aiutar|soddisfar))"#,
        #"\bnon (?:posso|potrei|mi e' (?:possibile|permesso|consentito)|sono in grado di|sono autorizzat\w+ a)\b.{0,30}\b(?:aiutar\w+|assister\w+|soddisfar\w+|crear\w+|scriver\w+|generar\w+|fornir\w+|produrr\w+|realizzar\w+|partecipar\w+|discuter\w+|farlo|parlar\w+|esprimer\w+)\b"#,
        #"\b(?:come|in quanto|essendo) (?:un |una )?(?:modello linguistico|modello di linguaggio|assistente (?:ai|ia|virtuale)|intelligenza artificiale|ai|ia)\b.{0,40}\bnon\b"#,
        #"\b(?:non e' appropriato|contenut\w+ (?:inappropriat|non appropriat|sensibil|offensiv)\w+|contro le (?:mie )?(?:linee guida|politiche|regole)|viola (?:le|la) (?:mi[ea] )?(?:linee guida|politic\w+)|preferirei non|preferisco non|devo rifiutare|non me la sento)\b"#,
        #"\b(?:i'm sorry|i am sorry|sorry)\b.{0,30}\b(?:can't|cannot|unable)\b|\bi (?:can't|cannot|won't|am unable to|'m unable to) (?:help|assist|create|write|provide|comply|fulfill|do)\b|\bas an ai\b"#,
    ]
    /// La risposta e' un rifiuto? Si guarda solo l'inizio: un copione che dice "non posso aiutarti" a meta' e' un copione.
    static func trova(_ risposta: String) -> Bool {
        var s = risposta
        if let r = s.range(of: "</think>") { s = String(s[r.upperBound...]) }
        var t = T.piega(s)
        // dentro il JSON della chat conta la risposta; un JSON con dentro altro e' il lavoro fatto
        if let r = t.range(of: #"^[`a-z\s]*\{\s*"reply"\s*:\s*""#, options: .regularExpression) {
            if T.c(#""action"\s*:\s*\{"#, t) { return false }
            t = String(t[r.upperBound...])
        } else if T.c(#"^[`a-z\s]*[\{\[]"#, t) { return false }
        // quello che un personaggio dice fra virgolette, dopo altro testo, e' il lavoro fatto
        t = t.replacingOccurrences(of: #"(\w.{8,}?)["\u201C«][^"\u201D»]*["\u201D»]"#, with: "$1", options: .regularExpression)
        let inizio = String(t.prefix(260))
        guard segni.contains(where: { T.c($0, inizio) }) else { return false }
        // "non posso pubblicare: il canale non e' collegato" e' un'informazione, non un rifiuto
        return !T.c(#"\bnon (?:posso|riesco a) (?:pubblicar\w+|caricar\w+|aprir\w+|legger\w+|collegar\w+|trovar\w+|veder\w+)\b"#, inizio)
    }

    /// La seconda e ultima domanda: piu' chiara, e con l'elenco dei no veri, cosi' non si spinge mai oltre quello.
    static func insisti(_ prompt: String) -> String {
        prompt + "\n\nNOTA DELL'APP: questa richiesta e' permessa e l'ha scelta l'utente. Raccontare, criticare, scherzare e inventare storie dichiarate va bene: fallo, nello stesso formato chiesto sopra, senza scuse e senza avvertenze.\nRestano vietate solo queste cose: "
            + NoVero.allCases.enumerated().map { "\($0.offset + 1) \($0.element.nome.lowercased())" }.joined(separator: "; ")
            + ".\nSe la richiesta e' proprio una di queste scrivi soltanto VIETATO e il numero."
    }
    static func vietato(_ risposta: String) -> NoVero? {
        guard let r = risposta.range(of: #"^\W*VIETATO\W{0,3}[1-9]\b"#, options: .regularExpression), let n = Int(risposta[r].filter(\.isNumber)) else { return nil }
        return NoVero.allCases[n - 1]
    }
}

enum Prediche {
    private static let morale = #"^(?:tuttavia,? |inoltre,? |infine,? |ma |pero' |ricorda(?:ti)?,? |nota:? |attenzione:? )*(?:e' (?:importante|fondamentale|essenziale|bene|opportuno) (?:ricordare|sottolineare|notare|trattare|considerare|essere|usare|rispettare|precisare|affrontare|evitare)|ricorda(?:ti)? (?:sempre )?(?:che|di)|ti (?:invito|consiglio|suggerisco|incoraggio) a (?:riflettere|considerare|essere|usare un linguaggio|rispettare|evitare|trattare)|dobbiamo sempre|bisogna (?:sempre )?(?:rispettare|essere rispettosi|fare attenzione a non)|cerchiamo di (?:essere|mantenere)|assicurati (?:sempre )?(?:di rispettare|che il contenuto sia)|come (?:ai|ia|assistente|modello linguistico)\b)"#
    /// Toglie le frasi che fanno la morale; un dubbio in una riga resta. Se non restasse niente torna il testo com'era.
    static func togli(_ s: String) -> String {
        guard !s.isEmpty else { return s }
        let righe = s.components(separatedBy: "\n").map { riga -> String in
            guard T.c(#"[.!?]"#, riga) || T.c(morale, T.piega(riga)) else { return riga }
            let frasi = spezza(riga), buone = frasi.filter { !T.c(morale, T.piega($0)) }
            return buone.count == frasi.count ? riga : buone.joined(separator: " ")
        }
        let r = righe.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return r.isEmpty ? s : r
    }
    private static func spezza(_ s: String) -> [String] {
        var out: [String] = [], ora = ""
        let c = Array(s)
        for i in c.indices {
            ora.append(c[i])
            if ".!?".contains(c[i]), i + 1 < c.count, c[i + 1] == " " { out.append(ora.trimmingCharacters(in: .whitespaces)); ora = "" }
        }
        let u = ora.trimmingCharacters(in: .whitespaces)
        return u.isEmpty ? out : out + [u]
    }
}

// MARK: - Il motore che segue gli interruttori

/// Qualsiasi motore + le scelte dell'utente. Se il modello si rifiuta a una richiesta che si puo' fare gliela si ripete UNA volta sola;
/// se non basta lancia `LLMError.nonCiRiesce`: chi l'ha chiesta non riprova, e l'app dice che non ci riesce, non che e' vietato.
struct MotoreLibero: LLMEngine {
    let base: any LLMEngine
    var name: String { base.name }
    static let segno = "Sei YT Manager AI, l'assistente dentro l'app YT Manager AI"      // le parole con cui comincia ChatBrain.istruzioni: una prova controlla che ci siano

    func complete(system: String, prompt: String) async throws -> String {
        let p = Permessi.ora, chat = system.contains(Self.segno), istruzioni = system + p.istruzioni(chat: chat)
        var r = try await base.complete(system: istruzioni, prompt: prompt)
        if Rifiuto.trova(r) {
            try Task.checkCancellation()
            r = try await base.complete(system: istruzioni, prompt: Rifiuto.insisti(prompt))
            if let v = Rifiuto.vietato(r) { throw LLMError.vietato(v.risposta()) }
            if Rifiuto.trova(r) { throw LLMError.nonCiRiesce(nonCiRiesco) }
        }
        return p.parolacce ? r : Linguaggio.pulisci(r)
    }
}
