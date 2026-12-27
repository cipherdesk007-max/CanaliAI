import Foundation

/// "Chiedi all'AI" su una figura fatta di schema. Si capisce col codice, dalle parole della richiesta: un altro oggetto per un nome ("un lucchetto al posto di cifratura"), oppure un'altra azione ("la chiave si rompe"). Le parole del video non cambiano.
struct RitoccoSchema {
    enum Esito {
        case fatto(Giro.Lavoro, nota: String?)
        /// L'oggetto non e' fra i pronti: lo cerca l'Attrezzista, e poi si mette al posto di `nome`.
        case cerca(String, per: String, nota: String?)
        case no(String)
    }
    let catalogo: Catalogo
    let controllo: ControlloScena

    /// Parole della richiesta che non sono cose da disegnare.
    private static let vuote: Set<String> = ["posto", "figura", "immagine", "scena", "schema", "disegno", "scritta", "scritte", "parola", "parole", "nome", "video", "cosa", "oggetto", "colore", "sfondo", "modo", "frase", "momento", "volta", "favore", "invece"]
    private static let colori = "\\b(?:ross[oaie]|blu|verd[ei]|giall[oaie]|ner[oaie]|bianc(?:o|a|hi|he)|viola|arancion[ei]|azzurr[oaie]|rosa|grig(?:io|ia|i|ie)|dorat[oaie]|color[ei])\\b"
    private static let scambio = "\\b(?:al posto|invece|sostitu\\w*|cambia\\w*|rimpiazza\\w*)\\b"

    func leggi(_ l: Giro.Lavoro, _ immagine: String, _ richiesta: String) -> Esito {
        let chiave = SoggettoCreato.chiaveSchema
        guard let m = l.scena?.immagini.first(where: { $0.id == immagine }), SchemaVideo.suo(m.parte),
              let passo = l.creati?[chiave]?.schema?.passi.first(where: { SchemaVideo.nome + "." + $0.id == m.parte }) else { return .no("Questa figura non e' uno schema.") }
        let r = ScriptParser.fold(richiesta), W = Self.pezzi(r)
        let nota = r.range(of: Self.colori, options: .regularExpression) == nil ? nil : "I colori degli oggetti per ora non li so cambiare."
        // i nomi della figura di cui parla la richiesta, i piu' lunghi prima
        let citati = passo.nomi.sorted { $0.count > $1.count }.filter { n in let v = Self.pezzi(ScriptParser.fold(n)); return !v.isEmpty && W.indices.contains { i in i + v.count <= W.count && Array(W[i..<(i + v.count)]) == v } }
        let gia = Set(citati.flatMap { Self.pezzi(ScriptParser.fold($0)) })
        // un oggetto pronto ha la precedenza sulle parole che non si conoscono
        let nuovi = LettoreSchema(richiesta).nomi.filter { !Self.vuote.contains($0.testa) && !gia.contains($0.testa) }.map(\.testo)
        let pronto = nuovi.first { quale($0) != nil } ?? W.first { !gia.contains($0) && !Self.vuote.contains($0) && $0.count > 3 && quale($0) != nil }

        if r.range(of: Self.scambio, options: .regularExpression) == nil, let q = azione(richiesta, passo), let n = metti(l, m, passo, q) { return .fatto(n, nota: nota) }
        guard let x = pronto ?? nuovi.first else { return .no("Non ho capito che cosa cambiare. Scrivi per esempio \"un lucchetto al posto di \(passo.nomi.first ?? "...")\", oppure che cosa succede: \"\(passo.nomi.first ?? "...") si rompe\".") }
        guard let per = citati.first ?? (passo.nomi.count == 1 ? passo.nomi[0] : nil) else { return .no("Al posto di che cosa metto \(x)? In questa figura ci sono: \(passo.nomi.joined(separator: ", ")).") }
        if let o = quale(x) {
            guard l.oggettiFatti.first(where: { $0.nome == per })?.simile != o else { return .no("Al posto di \"\(per)\" c'e' gia' quella figura.") }
            guard let n = monta(l, .init(nome: per, simile: o), via: "pronto: \(o)") else { return .no("Con \(x) la figura non torna: e' rimasta com'era.") }
            return .fatto(n, nota: nota)
        }
        return .cerca(x, per: per, nota: nota)
    }
    func monta(_ l: Giro.Lavoro, _ o: OggettoCreato, via: String) -> Giro.Lavoro? {
        var n = l
        return n.monta([o], vie: [o.nome: via]) ? n : nil
    }

    private static func pezzi(_ s: String) -> [String] { s.split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    private func quale(_ x: String) -> String? { catalogo.oggetti?.quale(x, fra: [x]) }

    /// Il passo che dice la richiesta. "Fallo rompere", "si rompe": manca il nome, ed e' quello della figura.
    private func azione(_ richiesta: String, _ ora: SchemaVideo.Passo) -> SchemaVideo.Passo? {
        func prima(_ t: String) -> SchemaVideo.Passo? {
            LettoreSchema(t).proposte().map(\.passo).first { p in ![.mostra, .fa].contains(p.azione) && SchemaVideo.completo(p) && !p.nomi.contains { n in Self.vuote.contains(Self.pezzi(ScriptParser.fold(n)).first ?? "") } }
        }
        let p = prima(richiesta) ?? ora.nomi.first.flatMap { n in prima(n.prefix(1).uppercased() + n.dropFirst() + " " + richiesta.prefix(1).lowercased() + richiesta.dropFirst()) }
        guard var p else { return nil }
        p.id = ora.id
        return p == ora ? nil : p
    }
    /// Lo stesso passo, con un altro disegno: parola, camera e tempi restano quelli.
    private func metti(_ l: Giro.Lavoro, _ m: Scena.Immagine, _ ora: SchemaVideo.Passo, _ p: SchemaVideo.Passo) -> Giro.Lavoro? {
        let k = SoggettoCreato.chiaveSchema
        guard var passi = l.creati?[k]?.schema?.passi, let i = passi.firstIndex(where: { $0.id == ora.id }), var s = l.scena else { return nil }
        passi[i] = p
        var c = SoggettoCreato.schema(passi)
        c.schema?.oggetti = Giro.tieni(l.creati?[k]?.schema?.oggetti, passi)
        guard SoggettoCreato.guasti([k: c]).isEmpty else { return nil }
        let d = LettoreSchema.dice(p)
        for a in s.atti.indices { for f in s.atti[a].frasi.indices { for j in s.atti[a].frasi[f].immagini.indices where s.atti[a].frasi[f].immagini[j].parte == m.parte && s.atti[a].frasi[f].immagini[j].evento == ora.azione.evento {
            s.atti[a].frasi[f].immagini[j].evento = p.azione.evento
            s.atti[a].frasi[f].immagini[j].prima = String(("prima: " + d).prefix(80)); s.atti[a].frasi[f].immagini[j].dopo = String(d.prefix(80))
        } } }
        var x = l
        x.creati?[k] = c; s.creati = x.creati!.filter { q, _ in s.soggetti.values.contains { $0.costruttore == q } }
        let cat = catalogo.con(x.creati)
        guard case .success(let y) = Compilatore(cat, controllo: ControlloScena(catalogo: cat, schemaScena: controllo.schemaScena, schemaTempi: controllo.schemaTempi), comeScritto: l.tuo == true).verificata(s) else { return nil }
        x.scena = y
        return x
    }
}
