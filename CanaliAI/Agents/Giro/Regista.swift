import Foundation

/// Il regista: l'AI guarda ogni figura prima di consegnare e quelle venute male si rifanno da sole.
/// Lei dice che cosa non va, il codice sceglie la figura nuova, e la nuova resta solo se riguardandola il difetto non c'e' piu'.
extension Giro {
    /// Figure rifatte al massimo per video: ogni prova costa disegno e sguardo.
    static let rifatteMassime = 3

    static func registaPrompt(_ argomento: String) -> String {
        """
        E' un'immagine di un video che spiega: \(argomento)
        Rispondi in 2 righe:
        VEDO: che cosa si vede e quante volte
        DIFETTO: nessuno, oppure che cosa e' sbagliato (figura doppia, oggetti che non c'entrano, vuoto)
        """
    }
    /// Solo i difetti grossi, quelli che si vedono a colpo d'occhio: i gusti dell'AI su colori, scritte e sfondo non bocciano niente.
    static func difettoVisto(_ raw: String) -> String? {
        guard let r = raw.range(of: #"DIFETTO\s*:"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let t = raw[r.upperBound...].split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? "", f = ScriptParser.fold(t)
        guard !f.hasPrefix("nessun"), !f.hasPrefix("non ci sono"), !f.hasPrefix("non c'e' nessun") else { return nil }
        let grossi = [#"\bdoppi[ao]?\b"#, #"\bduplicat"#, #"\bsovrappost"#, #"\bdue \w+ (invece|al posto)"#, #"\bvuot[ao]\b"#, #"non mostra (nulla|niente)"#, #"\bnon c'?entra"#, #"\ba caso\b"#, #"\b(cubi|cubetti|blocchi|blocchetti)\b"#]
        guard grossi.contains(where: { f.range(of: $0, options: .regularExpression) != nil }) else { return nil }
        return String(t.prefix(140))
    }

    /// Quelle da riguardare: schemi e oggetti inventati per questo video. Le figure pronte sono gia' provate e su quelle l'AI trova difetti che non ci sono.
    static func daRiguardare(_ s: Scena) -> [String] {
        s.immagini.filter { m in s.soggetti[String(m.parte.prefix { $0 != "." })].map { $0.costruttore.hasPrefix("creato_") && $0.costruttore != SoggettoCreato.chiaveDisegno } ?? false }.map(\.id)
    }

    /// Un'altra figura per la frase di questa: prima il soggetto vero del video visto da vicino, poi un altro piano della stessa. Mai una gia' provata.
    func altraFigura(_ l: Lavoro, _ id: String, giro: Int) -> Lavoro? {
        guard let s0 = l.scena, let k = s0.frasi.firstIndex(where: { f in f.immagini.contains { $0.id == id } }), let i = s0.frasi[k].immagini.firstIndex(where: { $0.id == id }) else { return nil }
        let ora = s0.frasi[k].immagini[i], comp = Compilatore(catalogo, controllo: controllo, comeScritto: l.tuo == true)
        var prove: [Scena.Immagine] = []
        if SchemaVideo.suo(ora.parte) {
            let vere = s0.frasi.enumerated().sorted { abs($0.offset - k) < abs($1.offset - k) }.flatMap { $0.element.immagini }.filter { v in !SchemaVideo.suo(v.parte) && s0.soggetti[String(v.parte.prefix { $0 != "." })]?.costruttore != SoggettoCreato.chiaveDisegno }
            var viste = Set<String>()
            for v in vere where viste.insert(v.parte).inserted {
                var m = v
                m.evento = "avvicina"; m.argomenti = [:]; m.etichette = []; m.misura = nil; m.insieme = []; m.volta = 1; m.parola = ora.parola; m.taglio = ora.taglio
                prove.append(m)
            }
        } else {
            for p in ["intero", "medio", "sezione", "macro"] where p != ora.vista.piano && comp.piani(s0, id).contains(p) { var m = ora; m.vista.piano = p; prove.append(m) }
        }
        var buone: [Lavoro] = []
        for m in prove where buone.count <= giro {
            var s = s0
            for a in s.atti.indices { for j in s.atti[a].frasi.indices where s.atti[a].frasi[j].id == s0.frasi[k].id { s.atti[a].frasi[j].immagini[i] = m } }
            s.rinumera()
            if case .success(let y) = comp.verificata(s), y != s0 { var x = l; x.scena = y; buone.append(x) }
        }
        return giro < buone.count ? buone[giro] : nil
    }
}
