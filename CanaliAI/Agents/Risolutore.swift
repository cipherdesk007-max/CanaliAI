import Foundation

// RISOLVE PRIMA DI CHIEDERE. Un passo e' fallito: il codice elenca le strade vere che restano, il modello ne sceglie una, il codice la prova e guarda il risultato.
// Al massimo tre prove, mai due volte la stessa. Quella che riesce si ricorda e la volta dopo passa per prima.
// Prove in tools/prove/sapere; la misura sul modello vero e' in tools/prove/sapere/misura.swift.

struct Intoppo: Equatable, Sendable {
    enum Tipo: String, Codable, Sendable { case fonte, sito, immagine, programmino, strumento }
    var tipo: Tipo
    /// Quello che si stava cercando di fare.
    var cosa: String
    /// Perche' non e' andata, in parole semplici.
    var perche: String
    var riga: String { "Problema: \(perche)" }
}

/// Una strada riuscita, da riprendere la prossima volta.
struct Soluzione: Codable, Hashable, Identifiable {
    var id = UUID()
    var tipo: Intoppo.Tipo
    var cosa: String
    var strada: Strada.Genere
    /// Le parole o lo strumento che hanno funzionato.
    var con: String
    var riuscite = 1, fallite = 0
    var quando = Date()
    var testo: String { "\(strada.nome): \(con)" }

    /// Stesso tipo di problema e quasi le stesse parole. Due volte male = non si riprova.
    func vale(_ i: Intoppo) -> Bool {
        guard tipo == i.tipo, fallite < 2 else { return false }
        let a = Set(ScriptParser.content(cosa)), b = Set(ScriptParser.content(i.cosa))
        guard !a.isEmpty, !b.isEmpty else { return false }
        let c = a.filter { x in b.contains { ScriptParser.sameWord(x, $0) } }.count
        return c * 3 >= max(a.count, b.count) * 2
    }
}

struct Strada: Equatable, Sendable {
    enum Genere: String, Codable, Sendable { case parole, inglese, fonte, strumento, github
        var nome: String { switch self { case .parole: "altre parole"; case .inglese: "parole inglesi"; case .fonte: "un'altra fonte"; case .strumento: "un altro strumento"; case .github: "GitHub" } }
        /// Come si spiega al modello che sceglie.
        var spiega: String { switch self { case .parole: "cercare la stessa cosa con altre parole"; case .inglese: "cercare la stessa cosa in inglese"; case .fonte: "cercare su un sito diverso"; case .strumento: "usare un sito gratuito fatto per questo"; case .github: "cercare fra i progetti pubblici di informatica, dati e icone" } }
        /// Ha bisogno di parole nuove, che scrive il modello.
        var vuoleParole: Bool { self == .parole || self == .inglese || self == .github }
    }
    var genere: Genere
    var con: String
    var chiave: String { "\(genere.rawValue)|\(ScriptParser.fold(con))" }
    var detto: String { "\(genere.nome): \(con)" }
}

struct Risolutore<T> {
    enum Fine { case risolto(T, Soluzione, provate: [Strada]), no(provate: [Strada]), fermato }
    var chiedi: (String, String, Int) async throws -> String
    /// Prova la strada e restituisce il risultato solo se e' davvero buono: il controllo lo fa chi conosce il problema.
    var prova: (Strada) async -> T?
    var dico: (String) async -> Void = { _ in }
    static var tentativi: Int { 3 }

    /// `strade`: quelle che hanno senso per questo problema, dalla piu' probabile. `con`: per quelle che non vogliono parole nuove, che cosa usare.
    func risolvi(_ i: Intoppo, strade: [Strada.Genere], con: [Strada.Genere: [String]] = [:], note: [Soluzione] = []) async -> Fine {
        await dico(i.riga)
        var provate: [Strada] = [], gia: Set<String> = [Strada(genere: .parole, con: i.cosa).chiave]
        func tenta(_ s: Strada) async -> T? {
            gia.insert(s.chiave); provate.append(s)
            await dico("Provo con \(s.detto)")
            return await prova(s)
        }
        // 1. quello che ha gia' funzionato
        for n in note.filter({ $0.vale(i) && (strade.contains($0.strada)) }).sorted(by: { $0.riuscite - $0.fallite > $1.riuscite - $1.fallite }).prefix(1) {
            if let x = await tenta(.init(genere: n.strada, con: n.con)) { var m = n; m.riuscite += 1; m.fallite = 0; m.quando = Date(); return .risolto(x, m, provate: provate) }
            if Task.isCancelled { return .fermato }
        }
        // 2. le altre, scelte dal modello; se non risponde come si deve vale l'ordine del codice
        var restano = strade, parole: [Strada.Genere: [String]] = con
        while provate.count < Self.tentativi, !restano.isEmpty {
            if Task.isCancelled { return .fermato }
            let g = await scegli(i, restano, provate)
            if g.vuoleParole, parole[g] == nil { parole[g] = await altreParole(i, g) }
            guard let c = (parole[g] ?? []).first(where: { !gia.contains(Strada(genere: g, con: $0).chiave) }) else { restano.removeAll { $0 == g }; continue }
            if let x = await tenta(.init(genere: g, con: c)) { return .risolto(x, .init(tipo: i.tipo, cosa: i.cosa, strada: g, con: c), provate: provate) }
            // lo stesso genere si riprova solo se non resta altro
            if restano.count > 1 { restano.removeAll { $0 == g } }
        }
        return Task.isCancelled ? .fermato : .no(provate: provate)
    }

    private func scegli(_ i: Intoppo, _ s: [Strada.Genere], _ provate: [Strada]) async -> Strada.Genere {
        guard s.count > 1 else { return s[0] }
        let r = try? await chiedi("Scegli come risolvere un problema. Rispondi solo con un numero.",
            "Volevo: \(i.cosa.prefix(140))\nNon riuscito: \(i.perche.prefix(140))\(provate.isEmpty ? "" : "\nGia' provato: \(provate.map(\.detto).joined(separator: "; "))")\n\nCosa provo adesso?\n\(s.enumerated().map { "\($0.offset + 1). \($0.element.spiega)" }.joined(separator: "\n"))\nNumero:", 6)
        let n = r.flatMap { ScriptParser.stripNoise($0).split { !$0.isNumber }.first }.flatMap { Int($0) } ?? 1
        return s.indices.contains(n - 1) ? s[n - 1] : s[0]
    }
    /// Tre modi di dire la stessa cosa, controllati: corti, diversi dalla domanda, senza frasi.
    func altreParole(_ i: Intoppo, _ g: Strada.Genere) async -> [String] {
        let inglese = g != .parole
        let r = (try? await chiedi(inglese ? "Traduci in inglese quello che si cerca. Rispondi solo con le righe richieste." : "Trovi le parole giuste per cercare una cosa. Rispondi solo con le righe richieste.",
            "Cerco: \(i.cosa.prefix(140))\n\n" + (g == .github ? "Scrivi 3 ricerche in inglese per trovare un progetto di programmazione che riguarda questo. Da una a tre parole l'una, prima la piu' semplice. Esempio: per \"icone di animali\" scrivi \"animal icons\"."
                : inglese ? "Scrivi 3 ricerche in inglese sulla stessa cosa, da una a quattro parole l'una: prima il nome esatto."
                : "Con queste parole non si trova. Scrivi 3 ricerche in italiano sulla stessa cosa, da una a quattro parole l'una: prima il nome vero o scientifico, poi una parola piu' comune, poi la cosa piu' generale."), 60)) ?? ""
        return Self.pulisci(r, da: i.cosa)
    }
    static func pulisci(_ r: String, da cosa: String) -> [String] {
        var out: [String] = []
        for x in ScriptParser.stripNoise(r).split(whereSeparator: { $0.isNewline || ";".contains($0) }) {
            let t = x.replacingOccurrences(of: #"^\s*(?:\d+\s*[.):]|[-•*])\s*|\([^)]*\)"#, with: "", options: .regularExpression).components(separatedBy: ":").last!.trimmingCharacters(in: CharacterSet(charactersIn: " \"'.*«»“”"))
            let n = ScriptParser.spoken(t).count
            guard t.rangeOfCharacter(from: CharacterSet(charactersIn: "{}[]<>|=\\")) == nil, (1...5).contains(n), t.count >= 3, t.count <= 60, ScriptParser.fold(t) != ScriptParser.fold(cosa), NoVero.trova(t) == nil, !Fiducia.eOrdine(t), !out.contains(where: { ScriptParser.fold($0) == ScriptParser.fold(t) }) else { continue }
            out.append(t)
        }
        return Array(out.prefix(3))
    }
}

extension Risolutore {
    /// "Ho provato con altre parole (…) e con GitHub (…)": da dire quando si deve chiedere alla persona.
    static func detto(_ p: [Strada]) -> String { p.isEmpty ? "" : "Ho gia' provato: " + p.map(\.detto).joined(separator: "; ") + "." }
}
