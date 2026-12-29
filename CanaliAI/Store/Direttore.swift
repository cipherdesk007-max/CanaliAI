import Foundation

// Il direttore dei lavori: una coda sola di video, divisi in atti interi, e due macchine che li disegnano (telefono e Mac).
// Solo Foundation, col tempo passato da fuori: si prova con tools/prove/insieme. I file sul cavo stanno in LavoriInsieme.swift.
//
//   - chi e' libero prende il prossimo atto; il telefono parte dall'inizio del video, il Mac dalla fine (un solo cambio di macchina per video);
//   - con piu' video pronti: uno per macchina, e chi finisce aiuta l'altro solo se cosi' si finisce prima;
//   - il Mac puo' lavorare solo agli atti dell'ultima lista che gli ha scritto l'app: un atto cambia macchina quando il Mac ha letto la lista nuova;
//   - se il Mac tace 60 secondi il telefono si riprende gli atti non finiti; quelli finiti restano;
//   - i video lunghi si disegnano solo con telefono e Mac collegati;
//   - negli Short del giro nuovo (scena.json) un atto del Mac entra nel video solo dopo che il telefono ha ridisegnato un suo fotogramma e lo ha trovato uguale.

enum Macchina: String, Codable {
    case telefono, mac
    var altra: Macchina { self == .mac ? .telefono : .mac }
}

struct AttoVideo: Codable, Equatable {
    enum Stato: String, Codable {
        case libero, telefono, mac
        /// Tolto dalla lista del Mac: torna libero quando il Mac dice di averla letta.
        case tolto
        case fatto
    }
    var n: Int
    /// Fotogrammi [da, a), uno ogni `passo` (1 nei video, di piu' solo nella prova delle immagini uguali).
    var da: Int, a: Int
    var passo = 1
    /// Solo questa macchina (serve alla prova: tutte e due disegnano gli stessi fotogrammi).
    var solo: Macchina?
    var stato = Stato.libero
    var di: Macchina?
    /// La lista che l'ha dato (o tolto) al Mac, e quando.
    var rev = 0
    var quando: Date?
    /// Quante volte il Mac non ci e' riuscito.
    var noMac = 0
    /// Il fotogramma di prova di questo atto del Mac e' uguale a quello del telefono.
    var provato: Bool?
    var quadri: Int { max(0, (a - da + passo - 1) / passo) }

    init(n: Int, da: Int, a: Int, passo: Int = 1, solo: Macchina? = nil) { self.n = n; self.da = da; self.a = a; self.passo = passo; self.solo = solo }
}

struct VideoInCoda: Codable, Equatable, Identifiable {
    var id: String              // il progetto
    /// Identificativo dei file sul cavo: nuovo a ogni versione del video.
    var lavoro = UUID().uuidString
    /// Impronta di quello che si disegna: se cambia, gli atti gia' fatti non valgono piu'.
    var impronta: String
    var titolo: String
    var lungo = false
    /// Con immagini dell'utente: restano sul telefono, e le disegna lui.
    var soloTelefono = false
    /// Un video lungo aspetta il Mac solo se il Mac puo' aiutare: con le tue immagini lo disegna comunque tutto il telefono.
    var vuoleIlMac: Bool { lungo && !soloTelefono }
    var prova = false
    /// Short del giro nuovo: ogni atto del Mac si confronta col telefono prima di usarlo.
    var giro: Bool?
    /// Le correzioni del controllo immagini ci sono: tutte e due le macchine usano le stesse.
    var corretto = false
    /// Finche' la prova delle immagini non passa, un video lo disegna una macchina sola.
    var padrone: Macchina?
    var atti: [AttoVideo]
    var arrivato = Date()
    /// Fermato dall'utente: gli atti fatti restano, ma nessuno ci lavora finche' non lo richiede.
    var fermo = false

    var finito: Bool { atti.allSatisfy { $0.stato == .fatto } }
    /// Atti del Mac arrivati e non ancora confrontati.
    var daProvare: [AttoVideo] { giro == true ? atti.filter { $0.stato == .fatto && $0.di == .mac && $0.provato != true } : [] }
    var fatti: Int { atti.reduce(0) { $0 + ($1.stato == .fatto ? $1.quadri : 0) } }
    var quadri: Int { atti.reduce(0) { $0 + $1.quadri } }
    func tiene(_ m: Macchina) -> Bool { atti.contains { m == .telefono ? $0.stato == .telefono : $0.stato == .mac || $0.stato == .tolto } }
}

struct SceltaAtto: Codable, Equatable, Hashable { var id: String; var n: Int }

enum Atti {
    static let fps = 30.0
    /// Fotogrammi di ogni scena, contati come li conta il montaggio.
    static func quadri(_ durate: [Double]) -> [Int] { durate.map { Int(($0 * fps).rounded()) } }

    /// Il fotogramma da ridisegnare per confrontare le due macchine: a meta' dell'atto, lontano dai tagli. Conta dall'inizio dell'atto.
    static func diProva(_ a: AttoVideo) -> Int { a.quadri / 2 }

    /// Atti interi, sempre tagliati su un cambio di scena. `gruppi`: l'atto (o il capitolo) di ogni scena, se il copione lo dice.
    /// Senza, si mettono insieme scene vicine fino a `minimo` secondi; non si passa mai da un capitolo all'altro.
    static func dividi(durate: [Double], gruppi: [Int?] = [], atti: [Int?] = [], minimo: Double) -> [AttoVideo] {
        let q = quadri(durate)
        var out: [AttoVideo] = [], da = 0, fine = 0
        func chiudi() { if fine > da { out.append(AttoVideo(n: out.count, da: da, a: fine)); da = fine } }
        for i in q.indices {
            let g = i < gruppi.count ? gruppi[i] : nil, prima = i > 0 && i - 1 < gruppi.count ? gruppi[i - 1] : nil
            let a = i < atti.count ? atti[i] : nil, aPrima = i > 0 && i - 1 < atti.count ? atti[i - 1] : nil
            let nuovo = a != nil || aPrima != nil ? a != aPrima : Double(fine - da) >= minimo * fps
            if i > 0, g != prima || nuovo { chiudi() }
            fine += q[i]
        }
        // un avanzo troppo corto in fondo sta con l'atto prima, se e' lo stesso capitolo
        if atti.isEmpty, let u = out.last, Double(fine - da) < minimo * fps / 2, (gruppi.last ?? nil) == gruppo(gruppi, q, u.a - 1) { out[out.count - 1].a = fine } else { chiudi() }
        return out
    }
    private static func gruppo(_ g: [Int?], _ q: [Int], _ f: Int) -> Int? {
        var x = 0
        for i in q.indices { x += q[i]; if f < x { return i < g.count ? g[i] : nil } }
        return nil
    }
}

/// Quello che si vede in questo momento: lo legge LavoriInsieme dai file, o lo inventano le prove.
struct Momento {
    struct Corso: Equatable { var atto: SceltaAtto; var progresso: Double; var manca: Double? }
    struct Guasto: Equatable { var atto: SceltaAtto; var rev: Int; var perche: String }
    var ora: Date
    /// Secondi dall'ultimo segno di vita del Mac. infinity = mai visto.
    var silenzio = TimeInterval.infinity
    /// Il Mac dice di poter disegnare (e l'utente non ha scelto "solo l'iPhone").
    var macPuo = false
    /// L'ultima lista che il Mac ha letto.
    var letta = 0
    var corso: Corso?
    /// Finiti sul Mac e non ancora arrivati qui.
    var pronti: [SceltaAtto] = []
    var guasti: [Guasto] = []
    /// L'app e' davanti: se va dietro iOS la ferma, e il Mac deve avere gia' tutto l'elenco.
    var davanti = true
    /// Il telefono aspetta un atto da disegnare (libero, fresco e carico).
    var telefonoLibero = false
    /// Il telefono sta disegnando, o sta per farlo: prima passa lui dai video nuovi.
    var telefonoDisegna = false
    /// Esito della prova dei 10 fotogrammi. nil = mai fatta con queste due versioni.
    var uguali: Bool?
    /// Perche' il Mac collegato non puo' disegnare (o l'utente non lo vuole usare). nil = va bene, o non e' collegato.
    var motivo: String?

    var vivo: Bool { silenzio <= Direttore.muto && macPuo }
}

struct Direttore: Codable {
    static let muto: TimeInterval = 60
    /// Il Mac dice di lavorare ma l'avanzamento non cambia.
    static let bloccato: TimeInterval = 10 * 60
    /// Il Mac e' vivo ma non comincia quello che ha in mano (non legge gli elenchi, o fa altro).
    static let inerte: TimeInterval = 3 * 60
    /// Secondi oltre i quali un numero arrivato dal cavo e' sbagliato di sicuro.
    static let assurdo: Double = 1e6
    /// Dopo questi errori di fila il Mac riposa un po'.
    static let erroriMax = 3, riposo: TimeInterval = 10 * 60

    private(set) var coda: [VideoInCoda] = []
    /// Numero dell'ultima lista: cresce sempre, anche se l'app viene reinstallata.
    private(set) var rev = Int(Date().timeIntervalSince1970)
    /// Quello che il Mac puo' fare, in ordine.
    private(set) var lista: [SceltaAtto] = []
    /// Millesimi per fotogramma, misurati sugli atti veri.
    private(set) var msTelefono: Double?, msMac: Double?
    private var erroriDiFila = 0, macFermoFino: Date?
    private var ultimoPasso: String?, passoDa: Date?
    private var inizioTelefono: Date?
    /// L'elenco e' uguale ma va riletto: un atto non riuscito si ritenta.
    private var riscrivi = false

    // MARK: la coda

    /// Mette un video in coda. Se c'e' gia', uguale, restano gli atti fatti; se e' cambiato si ricomincia.
    /// Restituisce gli atti dei lavori da buttare (identificativi dei file).
    @discardableResult
    mutating func aggiungi(_ v: VideoInCoda) -> [String] {
        guard let i = coda.firstIndex(where: { $0.id == v.id }) else {
            if v.prova { coda.insert(v, at: 0) } else { coda.append(v) }
            return []
        }
        coda[i].fermo = false
        if coda[i].impronta == v.impronta {
            // stesso video, ma intanto il programma del Mac e' stato aggiornato (o e' tornato a una versione che non lo conosce)
            if coda[i].soloTelefono != v.soloTelefono {
                coda[i].soloTelefono = v.soloTelefono
                if v.soloTelefono {
                    if coda[i].padrone == .mac, !coda[i].finito { daCapo(i) }
                    for k in coda[i].atti.indices where [.mac, .tolto].contains(coda[i].atti[k].stato) { libera(i, k) }
                }
                riscrivi = true
            }
            return []
        }
        let via = coda[i].lavoro
        var n = v
        n.arrivato = coda[i].arrivato
        coda[i] = n
        lista.removeAll { $0.id == v.id }
        rev += 1
        return [via]
    }
    mutating func togli(_ id: String) -> String? {
        guard let i = coda.firstIndex(where: { $0.id == id }) else { return nil }
        if lista.contains(where: { $0.id == id }) { lista.removeAll { $0.id == id }; rev += 1 }
        return coda.remove(at: i).lavoro
    }
    mutating func ferma(_ id: String, ora: Date) {
        guard let i = coda.firstIndex(where: { $0.id == id }) else { return }
        coda[i].fermo = true
        for k in coda[i].atti.indices { if coda[i].atti[k].stato == .mac { togliAlMac(i, k, ora) } else if coda[i].atti[k].stato == .telefono { libera(i, k) } }
    }
    func video(_ id: String) -> VideoInCoda? { coda.first { $0.id == id } }
    mutating func corretto(_ id: String) { if let i = coda.firstIndex(where: { $0.id == id }) { coda[i].corretto = true } }

    /// Dopo una chiusura dell'app: l'atto che il telefono aveva in mano si rifa', quelli senza il loro file pure.
    mutating func riaperta(_ ce: (VideoInCoda, AttoVideo) -> Bool) {
        for i in coda.indices {
            for k in coda[i].atti.indices {
                let a = coda[i].atti[k]
                if a.stato == .telefono || a.stato == .fatto && !ce(coda[i], a) { libera(i, k) }
            }
        }
        inizioTelefono = nil
    }

    private mutating func libera(_ i: Int, _ k: Int) { coda[i].atti[k].stato = .libero; coda[i].atti[k].di = nil; coda[i].atti[k].quando = nil; coda[i].atti[k].provato = nil }
    private func dove(_ s: SceltaAtto) -> (Int, Int)? {
        guard let i = coda.firstIndex(where: { $0.id == s.id }), let k = coda[i].atti.firstIndex(where: { $0.n == s.n }) else { return nil }
        return (i, k)
    }

    // MARK: atti finiti o andati male

    /// Un atto e' pronto ed e' gia' controllato. false = non serve piu' (l'ha preso l'altra macchina): il file si butta.
    mutating func fatto(_ s: SceltaAtto, da m: Macchina, secondi: Double?, ora: Date, uguali: Bool? = nil) -> Bool {
        guard let (i, k) = dove(s) else { return false }
        let st = coda[i].atti[k].stato
        // l'atto del Mac vale anche se l'avevo appena rimesso libero: meglio che rifarlo
        guard m == .telefono ? st == .telefono : [.mac, .tolto, .libero].contains(st) else { return false }
        if m == .mac, st == .libero, !siUnisce(coda[i], uguali) { return false }
        coda[i].atti[k].stato = .fatto
        coda[i].atti[k].di = m
        coda[i].atti[k].provato = nil
        if let sec = secondi, sec > 0, sec < Self.assurdo, coda[i].atti[k].quadri > 20 {
            let ms = sec * 1000 / Double(coda[i].atti[k].quadri)
            if m == .telefono { msTelefono = msTelefono.map { $0 * 0.6 + ms * 0.4 } ?? ms } else { msMac = msMac.map { $0 * 0.6 + ms * 0.4 } ?? ms }
        }
        if m == .mac { erroriDiFila = 0 } else { inizioTelefono = nil }
        return true
    }
    /// Il file dell'atto e' rovinato, o il Mac non ci e' riuscito.
    mutating func guasto(_ s: SceltaAtto, da m: Macchina, ora: Date) {
        guard let (i, k) = dove(s) else { return }
        if m == .telefono { if coda[i].atti[k].stato == .telefono { libera(i, k) }; inizioTelefono = nil; return }
        guard coda[i].atti[k].stato != .telefono else { return }
        if coda[i].atti[k].stato == .fatto, coda[i].atti[k].di != .mac { return }
        libera(i, k)
        riscrivi = true
        nonRiuscito(i, k)
        erroriDiFila += 1
        if erroriDiFila >= Self.erroriMax { macFermoFino = ora.addingTimeInterval(Self.riposo); erroriDiFila = 0 }
    }

    /// Il telefono ha ridisegnato un fotogramma di un atto del Mac. Diverso: l'atto si rifa' sul telefono, e a questo video il Mac non lavora piu'
    /// (disegnerebbe diversi anche gli altri). Quelli gia' arrivati si confrontano uno per uno.
    mutating func confrontato(_ s: SceltaAtto, uguale: Bool, ora: Date) {
        guard let (i, k) = dove(s), coda[i].atti[k].stato == .fatto, coda[i].atti[k].di == .mac else { return }
        if uguale { coda[i].atti[k].provato = true; return }
        // una macchina sola per video, e quella era il Mac: il telefono lo rifa' tutto
        if coda[i].padrone == .mac { daCapo(i); coda[i].padrone = .telefono } else { libera(i, k) }
        for j in coda[i].atti.indices {
            if coda[i].atti[j].stato != .fatto { coda[i].atti[j].noMac = 2 }
            if coda[i].atti[j].stato == .mac { togliAlMac(i, j, ora) }
        }
        riscrivi = true
    }

    private mutating func nonRiuscito(_ i: Int, _ k: Int) {
        coda[i].atti[k].noMac += 1
        if coda[i].atti[k].noMac >= 2, coda[i].padrone == .mac { daCapo(i); coda[i].padrone = .telefono }
    }

    // MARK: un giro

    /// Guarda cosa e' successo e decide. Aggiorna `lista` (per il Mac) e restituisce l'atto per il telefono, se ne aspetta uno.
    mutating func giro(_ m: Momento) -> SceltaAtto? {
        let prima = lista
        accorda(m.uguali)
        let macOk = m.vivo && (macFermoFino.map { m.ora >= $0 } ?? true)
        if !m.vivo { macPerso() } else { ascolta(m) }
        let mio = m.telefonoLibero ? perTelefono(m) : nil
        if let mio, let (i, k) = dove(mio) {
            coda[i].atti[k].stato = .telefono
            coda[i].atti[k].quando = m.ora
            if !uniti(coda[i], m.uguali), coda[i].padrone == nil { coda[i].padrone = .telefono }
            inizioTelefono = m.ora
        }
        if macOk, macFermoFino.map({ m.ora >= $0 }) ?? true { perMac(m) }
        rifaiLista()
        if lista != prima || riscrivi { rev += 1; segnaRev(); riscrivi = false }
        return mio
    }

    /// Tutte e due le macchine possono lavorare a questo video? Si', se la prova delle immagini e' passata; se e' solo da rifare (iOS o Mac
    /// aggiornati, app riaperta senza cavo) un video gia' diviso si finisce com'era cominciato.
    private func uniti(_ v: VideoInCoda, _ uguali: Bool?) -> Bool {
        v.prova || uguali == true || uguali == nil && Set(v.atti.compactMap { $0.stato == .fatto ? $0.di : nil }).count == 2
    }
    /// L'esito della prova puo' cambiare a meta' video: passata, non serve piu' un padrone; non passata, il video resta a chi ne ha gia' fatto di piu'.
    /// Senza questo passo un video cominciato in due non lo potrebbe finire nessuno.
    private mutating func accorda(_ uguali: Bool?) {
        for i in coda.indices where !coda[i].prova && !coda[i].finito {
            if uguali == true {
                // gli atti di un video tutto del Mac sono passati con un confronto largo: per stare con quelli del telefono si riguardano
                if coda[i].padrone == .mac { for k in coda[i].atti.indices { coda[i].atti[k].provato = nil } }
                coda[i].padrone = nil
                continue
            }
            guard coda[i].padrone == nil, !coda[i].tiene(.telefono), !coda[i].tiene(.mac), coda[i].fatti > 0, !uniti(coda[i], uguali) else { continue }
            func di(_ m: Macchina) -> Int { coda[i].atti.reduce(0) { $0 + ($1.stato == .fatto && $1.di == m ? $1.quadri : 0) } }
            let chi: Macchina = di(.mac) > di(.telefono) ? .mac : .telefono
            for k in coda[i].atti.indices where coda[i].atti[k].stato == .fatto && coda[i].atti[k].di != chi { libera(i, k) }
            coda[i].padrone = chi
        }
    }

    /// Il numero della lista che ha dato o tolto l'atto: si sa solo dopo aver deciso.
    private mutating func segnaRev() {
        for i in coda.indices { for k in coda[i].atti.indices where [.mac, .tolto].contains(coda[i].atti[k].stato) && coda[i].atti[k].rev == 0 { coda[i].atti[k].rev = rev } }
    }
    private mutating func rifaiLista() {
        let dentro = Set(coda.flatMap { v in v.atti.filter { $0.stato == .mac }.map { SceltaAtto(id: v.id, n: $0.n) } })
        lista.removeAll { !dentro.contains($0) }
        for s in coda.flatMap({ v in v.atti.reversed().map { SceltaAtto(id: v.id, n: $0.n) } }) where dentro.contains(s) && !lista.contains(s) { lista.append(s) }
    }

    /// Cavo staccato, Mac spento o muto da un minuto: quello che non ha finito torna libero.
    private mutating func macPerso() {
        for i in coda.indices {
            for k in coda[i].atti.indices where [.mac, .tolto].contains(coda[i].atti[k].stato) { libera(i, k) }
            // una macchina sola per video: se era il Mac, uno Short ricomincia sul telefono; un video lungo aspetta il Mac
            // (se e' gia' tutto disegnato no: manca solo l'unione, che la fa il telefono)
            if coda[i].padrone == .mac, !coda[i].lungo, !coda[i].prova, !coda[i].finito { daCapo(i) }
        }
        ultimoPasso = nil
    }

    /// Una macchina sola per video, e quella del Mac non puo' piu': tutto al telefono, anche quello gia' fatto (le immagini non sono uguali).
    private mutating func daCapo(_ i: Int) {
        coda[i].padrone = nil
        for k in coda[i].atti.indices where coda[i].atti[k].stato == .fatto || coda[i].atti[k].stato == .mac { libera(i, k) }
        riscrivi = true
    }

    private mutating func ascolta(_ m: Momento) {
        for g in m.guasti { if let (i, k) = dove(g.atto), coda[i].atti[k].stato == .mac, g.rev >= coda[i].atti[k].rev { guasto(g.atto, da: .mac, ora: m.ora) } }
        // liste lette: gli atti tolti tornano liberi, tranne quelli che il Mac aveva appena finito
        for i in coda.indices {
            for k in coda[i].atti.indices where coda[i].atti[k].stato == .tolto {
                let a = coda[i].atti[k], s = SceltaAtto(id: coda[i].id, n: a.n)
                if a.rev > 0, m.letta >= a.rev { if m.pronti.contains(s) { ridai(i, k, m.ora) } else { libera(i, k) } }
                else if let q = a.quando, m.ora.timeIntervalSince(q) > Self.muto { libera(i, k) }      // vivo ma non risponde alle liste
            }
        }
        // dopo un cavo riattaccato: quello che il Mac ha finito o sta finendo, se nessuno l'ha preso, resta suo
        for s in m.pronti + [m.corso?.atto].compactMap({ $0 }) {
            if let (i, k) = dove(s), coda[i].atti[k].stato == .libero, !coda[i].fermo, coda[i].atti[k].noMac < 2, m.letta < rev || m.pronti.contains(s), siUnisce(coda[i], m.uguali) {
                ridai(i, k, m.ora)
                if !uniti(coda[i], m.uguali) { coda[i].padrone = .mac }
            }
        }
        // fermo sullo stesso punto da minuti
        let passo = m.corso.map { "\($0.atto.id)/\($0.atto.n)/\($0.progresso)" } ?? "niente/\(m.letta)"
        if passo != ultimoPasso { ultimoPasso = passo; passoDa = m.ora }
        if let c = m.corso, let d = passoDa, m.ora.timeIntervalSince(d) > Self.bloccato, let (i, k) = dove(c.atto), coda[i].atti[k].stato == .mac {
            togliAlMac(i, k, m.ora)
            nonRiuscito(i, k)
            passoDa = m.ora
        }
        if m.corso == nil, m.pronti.isEmpty, let d = passoDa, m.ora.timeIntervalSince(d) > Self.inerte { nonComincia(m) }
    }
    /// Vivo ma fermo: quello che ha in mano torna al telefono, e il Mac riposa un po' prima di riprovare.
    private mutating func nonComincia(_ m: Momento) {
        var c = false
        for i in coda.indices {
            var suo = false
            for k in coda[i].atti.indices where coda[i].atti[k].stato == .mac && coda[i].atti[k].quando.map({ m.ora.timeIntervalSince($0) > Self.inerte }) ?? true {
                togliAlMac(i, k, m.ora)
                if coda[i].prova { coda[i].atti[k].noMac = 2 }           // la prova si rinuncia e si riprova un altro giorno
                suo = true
            }
            if suo, coda[i].padrone == .mac, !coda[i].lungo || coda[i].fatti == 0 { daCapo(i); coda[i].padrone = .telefono }
            c = c || suo
        }
        if c { macFermoFino = m.ora.addingTimeInterval(Self.riposo) }
        passoDa = m.ora
    }
    private mutating func ridai(_ i: Int, _ k: Int, _ ora: Date) {
        coda[i].atti[k].stato = .mac
        coda[i].atti[k].rev = 0
        coda[i].atti[k].quando = ora
    }
    /// Un atto del Mac puo' stare con quelli gia' fatti dal telefono?
    private func siUnisce(_ v: VideoInCoda, _ uguali: Bool?) -> Bool {
        if uniti(v, uguali) { return v.corretto || !v.tiene(.telefono) }
        return v.padrone != .telefono && !v.tiene(.telefono) && !v.atti.contains { $0.stato == .fatto && $0.di == .telefono }
    }
    private mutating func togliAlMac(_ i: Int, _ k: Int, _ ora: Date) {
        coda[i].atti[k].stato = .tolto
        coda[i].atti[k].rev = 0
        coda[i].atti[k].quando = ora
    }

    // MARK: chi fa cosa

    private func puo(_ chi: Macchina, _ v: VideoInCoda, _ m: Momento) -> Bool {
        if v.fermo || chi == .mac && v.soloTelefono { return false }
        if v.vuoleIlMac || v.prova, !m.vivo { return false }
        if !v.corretto, v.tiene(chi.altra) { return false }                    // prima il controllo immagini, che lo fa chi ha cominciato
        if !uniti(v, m.uguali) {
            if let p = v.padrone { if p != chi { return false } }
            else if v.tiene(chi.altra) || v.atti.contains(where: { $0.stato == .fatto && $0.di == chi.altra }) { return false }
        }
        return v.atti.contains { libero($0, chi) }
    }
    private func libero(_ a: AttoVideo, _ chi: Macchina) -> Bool { a.stato == .libero && (a.solo == nil || a.solo == chi) && (chi == .telefono || a.noMac < 2) }

    private func secondi(_ q: Int, _ chi: Macchina) -> Double? { (chi == .telefono ? msTelefono : msMac).map { $0 * Double(q) / 1000 } }
    /// Quanto manca all'altra macchina per finire da sola quello che ha gia' in mano, piu' `inPiu` fotogrammi. nil = non si sa.
    private func resta(_ chi: Macchina, _ m: Momento, inPiu: Int) -> Double? {
        var q = inPiu, gia = 0.0
        for v in coda { for a in v.atti where chi == .telefono ? a.stato == .telefono : a.stato == .mac {
            if chi == .mac, let c = m.corso, c.atto == SceltaAtto(id: v.id, n: a.n) {
                if let s = c.manca { gia += s } else { q += Int(Double(a.quadri) * (1 - c.progresso)) }
            } else if chi == .telefono, let d = inizioTelefono, let t = secondi(a.quadri, .telefono) {
                gia += max(0, t - m.ora.timeIntervalSince(d))
            } else { q += a.quadri }
        } }
        return secondi(q, chi).map { $0 + gia }
    }
    /// Aiutare l'altra macchina serve solo se si finisce prima cosi'.
    private func conviene(_ chi: Macchina, _ a: AttoVideo, _ v: VideoInCoda, _ m: Momento, giaPresi: Int = 0) -> Bool {
        guard let mio = secondi(a.quadri + giaPresi, chi), let suo = resta(chi.altra, m, inPiu: v.atti.reduce(0) { $0 + (libero($1, chi.altra) ? $1.quadri : 0) }) else { return true }
        return mio <= suo
    }

    private mutating func perTelefono(_ m: Momento) -> SceltaAtto? {
        // con una macchina sola per video, l'unico video va alla piu' veloce
        func lascialo(_ v: VideoInCoda) -> Bool {
            guard m.uguali != true, !v.prova, !v.lungo || m.vivo, m.vivo, v.padrone == nil, !v.soloTelefono, coda.filter({ !$0.finito && !$0.prova }).count == 1,
                  let t = msTelefono, let c = msMac else { return false }
            return c < t * 0.8 && !coda.contains { $0.tiene(.mac) }
        }
        func scelta(_ v: VideoInCoda) -> SceltaAtto? { v.atti.first { libero($0, .telefono) }.map { SceltaAtto(id: v.id, n: $0.n) } }
        for v in coda where puo(.telefono, v, m) && !v.tiene(.mac) && !lascialo(v) { return scelta(v) }
        for v in coda where puo(.telefono, v, m) && v.tiene(.mac) {
            if let s = scelta(v), let a = v.atti.first(where: { $0.n == s.n }), v.prova || conviene(.telefono, a, v, m) { return s }
        }
        guard !coda.contains(where: { v in v.atti.contains { $0.stato == .tolto } }) else { return nil }        // sto gia' aspettando una risposta
        // niente di libero: un atto che il Mac non ha ancora cominciato, oppure quello che lo terrebbe occupato troppo a lungo
        for i in coda.indices where m.vivo && !coda[i].fermo && coda[i].corretto && (m.uguali == true) && !coda[i].prova {
            for k in coda[i].atti.indices where coda[i].atti[k].stato == .mac {
                let s = SceltaAtto(id: coda[i].id, n: coda[i].atti[k].n)
                if m.pronti.contains(s) { continue }
                guard let io = secondi(coda[i].atti[k].quadri, .telefono) else { continue }
                if m.corso?.atto == s {
                    if let r = m.corso?.manca, r > io * 1.5, r > 30 { togliAlMac(i, k, m.ora); return nil }
                } else if m.letta >= coda[i].atti[k].rev, let suo = resta(.mac, m, inPiu: 0), io < suo { togliAlMac(i, k, m.ora); return nil }
            }
        }
        return nil
    }

    private mutating func perMac(_ m: Momento) {
        func suoi() -> [SceltaAtto] { coda.flatMap { v in v.atti.filter { $0.stato == .mac }.map { SceltaAtto(id: v.id, n: $0.n) } } }
        // app davanti: uno in mano e uno pronto. App dietro: tutto l'elenco, perche' iOS ferma l'app e non puo' piu' dargliene.
        if m.davanti {
            var tenuti = suoi().filter { !m.pronti.contains($0) }
            if tenuti.count > 2 {
                let primo = m.corso.map(\.atto)
                tenuti.sort { a, b in (a == primo ? -1 : lista.firstIndex(of: a) ?? 999) < (b == primo ? -1 : lista.firstIndex(of: b) ?? 999) }
                for s in tenuti.dropFirst(2) { if let (i, k) = dove(s) { togliAlMac(i, k, m.ora) } }
            }
        }
        let massimo = m.davanti ? 2 : Int.max
        while suoi().filter({ !m.pronti.contains($0) }).count < massimo {
            guard let s = prossimoMac(m, gia: suoi()), let (i, k) = dove(s) else { return }
            ridai(i, k, m.ora)
            if !uniti(coda[i], m.uguali), coda[i].padrone == nil { coda[i].padrone = .mac }
        }
    }
    private func prossimoMac(_ m: Momento, gia: [SceltaAtto]) -> SceltaAtto? {
        func scelta(_ v: VideoInCoda) -> SceltaAtto? { v.atti.last { libero($0, .mac) }.map { SceltaAtto(id: v.id, n: $0.n) } }
        let suoi = coda.filter { $0.tiene(.mac) }
        // prima il video che ha gia' in mano, poi uno che non ha nessuno, poi aiuta il telefono
        for v in suoi where puo(.mac, v, m) && !v.tiene(.telefono) { return scelta(v) }
        for v in coda where puo(.mac, v, m) && !v.tiene(.telefono) {
            // il telefono sta arrivando su questo video nuovo: il controllo immagini lo fa lui
            if m.telefonoDisegna, m.davanti, !v.corretto, coda.first(where: { !$0.finito && !$0.tiene(.mac) && puo(.telefono, $0, m) })?.id == v.id { continue }
            return scelta(v)
        }
        let presi = gia.reduce(0) { n, s in n + (dove(s).map { coda[$0.0].atti[$0.1].quadri } ?? 0) }
        for v in coda where puo(.mac, v, m) && v.tiene(.telefono) {
            if let s = scelta(v), let a = v.atti.first(where: { $0.n == s.n }), v.prova || !m.telefonoDisegna || !m.davanti || conviene(.mac, a, v, m, giaPresi: presi) { return s }
        }
        return nil
    }

    // MARK: quanto manca

    /// Il Mac dice la sua velocita' prima di aver fatto un atto vero.
    mutating func misuraMac(_ ms: Double?) { if msMac == nil, let ms, ms > 0, ms < Self.assurdo { msMac = ms } }

    /// Secondi alla fine di questo video, davanti compresi. nil = non si sa ancora.
    func manca(_ id: String, _ m: Momento) -> Double? {
        guard let i = coda.firstIndex(where: { $0.id == id }) else { return nil }
        if coda[i].vuoleIlMac, !m.vivo { return nil }
        let q = coda[...i].filter { !$0.fermo && (!$0.vuoleIlMac || m.vivo) }.reduce(0) { $0 + $1.quadri - $1.fatti }
        if q == 0 { return 0 }
        let t = m.davanti ? msTelefono : nil, c = m.vivo ? msMac : nil
        guard t != nil || c != nil else { return nil }
        let insieme = m.uguali == true || coda[...i].count > 1
        let v = insieme ? (t.map { 1 / $0 } ?? 0) + (c.map { 1 / $0 } ?? 0) : max(t.map { 1 / $0 } ?? 0, c.map { 1 / $0 } ?? 0)
        return Double(q) / v / 1000
    }
}

extension Direttore {
    static let collega = "Collega il Mac per finirlo"

    /// Una riga per macchina e una per video, in italiano semplice.
    func chiFaCosa(_ m: Momento) -> (telefono: String, mac: String) {
        func atto(_ s: SceltaAtto) -> String {
            guard let v = video(s.id) else { return "un video" }
            if v.prova { return "prova delle immagini" }
            return v.atti.count > 1 ? "atto \(s.n + 1) di \(v.atti.count) di «\(v.titolo)»" : "«\(v.titolo)»"
        }
        let mio = coda.lazy.compactMap { v in v.atti.first { $0.stato == .telefono }.map { SceltaAtto(id: v.id, n: $0.n) } }.first
        let t = mio.map { "disegna " + atto($0) } ?? "libero"
        guard m.silenzio <= Self.muto else { return (t, lista.isEmpty ? "non collegato" : "non risponde da \(m.silenzio.isFinite ? "\(Int(m.silenzio)) secondi" : "un po'")") }
        if let c = m.corso {
            return (t, "disegna \(atto(c.atto)), \(Int(c.progresso * 100))%" + (c.manca.map { ", " + Self.tempo($0) } ?? ""))
        }
        if let s = m.pronti.first { return (t, "manda \(atto(s)) al telefono") }
        return (t, lista.first.map { "sta per disegnare " + atto($0) } ?? "libero")
    }
    static func tempo(_ s: Double) -> String { s < 90 ? "manca circa un minuto" : s < assurdo ? "mancano circa \(Int((s / 60).rounded(.up))) minuti" : "non si sa quanto manca" }

    /// La frase sotto ogni video della coda.
    func frase(_ v: VideoInCoda, _ m: Momento) -> String {
        if v.prova { return "Controllo che telefono e Mac disegnino uguale" }
        let fatti = v.atti.filter { $0.stato == .fatto }.count, parte = v.atti.count > 1 ? "atti fatti: \(fatti) di \(v.atti.count)" : "\(fatti == 0 ? "da fare" : "fatto")"
        if v.fermo { return "Fermato: \(parte). Tocca Riprendi per continuare" }
        if v.finito { return v.daProvare.isEmpty ? "Disegnato: manca solo l'unione" : "Disegnato: controllo che gli atti del Mac siano uguali a quelli del telefono" }
        if v.vuoleIlMac, !m.vivo { return (m.motivo ?? Self.collega) + ". Testo, fatti e voce sono pronti" + (fatti > 0 ? ", \(parte) gia' disegnati." : ".") }
        return parte + (manca(v.id, m).map { ", " + Self.tempo($0) } ?? "")
    }
}
