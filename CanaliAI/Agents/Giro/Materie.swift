import Foundation

/// Di che materiale e' fatta una cosa secondo il video: "slitte di legno", "la pietra calcarea". Chi disegna lo deve sapere, se no un blocco di calcare gli viene di cemento.
/// Solo quello che le frasi o le fonti dicono davvero; se non lo dicono non si inventa niente.
enum Materie {
    private static let nomi: [(String, String)] = [
        ("calcar(?:e|i)", "natural limestone"), ("granit[oi]", "natural granite"), ("marm[oi]", "polished marble"), ("arenari[ae]", "natural sandstone"), ("basalt[oi]", "dark basalt"), ("ardesi[ae]", "slate"), ("pietr[ae]|rocci[ae]", "natural stone"),
        ("legn[oi]", "wood"), ("bambu", "bamboo"), ("sugher[oi]", "cork"), ("pagli[ae]", "straw"), ("ram[ei]", "copper"), ("bronz[oi]", "bronze"), ("otton[ei]", "brass"), ("ferr[oi]", "iron"), ("ghisa", "cast iron"), ("acciai[oi]?", "steel"),
        ("allumini[oi]", "aluminium"), ("piomb[oi]", "lead metal"), ("or[oi]", "gold"), ("argent[oi]", "silver"), ("metall[oi]", "metal"), ("vetr[oi]", "glass"), ("plastic(?:a|he)", "plastic"), ("gomm[ae]", "rubber"), ("cuoi[oi]?|pell[ei]", "leather"),
        ("coton[ei]", "cotton fabric"), ("lan[ae]", "wool"), ("seta", "silk"), ("stoff[ae]|tessut[oi]", "fabric"), ("cart[ae]", "paper"), ("carton[ei]", "cardboard"), ("argill[ae]|cret[ae]", "clay"), ("terracott[ae]", "terracotta"), ("ceramic(?:a|he)", "ceramic"),
        ("porcellan[ae]", "porcelain"), ("cement[oi]|calcestruzz[oi]", "concrete"), ("matton[ei]", "brick"), ("terra|fang[oi]", "packed earth"), ("ghiacci[oi]?", "ice"), ("avori[oi]?", "ivory"), ("cer[ae]", "wax"), ("silici[oi]", "silicon"),
    ]
    /// "pietra calcarea", "roccia vulcanica", "blocco metallico": il materiale detto con un aggettivo.
    private static let aggettivi: [(String, String)] = [("calcare[aeio]", "natural limestone"), ("granitic\\w+", "natural granite"), ("vulcanic\\w+", "dark volcanic rock"), ("marmore\\w+", "polished marble"), ("metallic\\w+", "metal"), ("lignee|ligne[aoi]", "wood")]
    private static func quale(_ w: String, _ T: [(String, String)]) -> String? { T.first { w.range(of: "^(?:" + $0.0 + ")$", options: .regularExpression) != nil }?.1 }
    static func di(_ parola: String) -> String? { quale(ScriptParser.fold(parola), nomi) }

    /// `frasi`: quelle del video, valgono piu' delle fonti. nil = nessuno lo dice.
    static func trova(_ cosa: String, frasi: [String], fonti: [String] = []) -> String? {
        let c = ScriptParser.words(cosa).map { ScriptParser.fold($0) }
        guard let capo = ScriptParser.content(cosa).first.map({ ScriptParser.fold($0) }) else { return nil }
        // "blocchi di pietra", "tubo di rame": lo dice gia' il nome
        var m = zip(c, c.dropFirst()).first { ["di", "d", "in"].contains($0.0) }.flatMap { quale($0.1, nomi) }
        for t in frasi + fonti where m == nil { m = detta(capo, in: ScriptParser.words(t).map { ScriptParser.fold($0) }) }
        // la cosa e' lei stessa un materiale: "la pietra"
        let sua = quale(capo, nomi)
        guard var x = m ?? sua else { return nil }
        // "pietra" e basta: e' quella di cui parla il video, e di quale pietra lo dicono le altre frasi, se ne dicono una sola. "Martelli di pietra" in una fonte sono di un'altra pietra
        if x == "natural stone", sua != nil || frasi.contains(where: { detta(capo, in: ScriptParser.words($0).map { ScriptParser.fold($0) }) != nil }) || c.count > 1 {
            let tutte = Set((frasi + fonti).flatMap { t -> [String] in
                let w = ScriptParser.words(t).map { ScriptParser.fold($0) }
                return zip(w, w.dropFirst()).compactMap { quale($0.0, nomi) == "natural stone" ? quale($0.1, aggettivi) : nil }
            })
            if tutte.count == 1, let t = tutte.first { x = t }
        }
        return sua == x && x != "natural limestone" && m == nil && x != "natural stone" ? nil : x
    }
    /// "slitte di legno", "rampe di terra e mattoni", "l'aereo e' fatto di alluminio".
    private static func detta(_ capo: String, in w: [String]) -> String? {
        for i in w.indices where Catalogo.nomina(capo, w[i]) {
            var k = i + 1
            if k < w.count, let a = quale(w[k], aggettivi) { return a }
            // "sono fatte di"
            while k < w.count, k <= i + 3, w[k].range(of: "^(?:e|sono|era|erano|fatt[oaie]|costruit[oaie])$", options: .regularExpression) != nil { k += 1 }
            guard k + 1 < w.count, ["di", "d", "in"].contains(w[k]), let a = quale(w[k + 1], nomi) else { continue }
            if k + 3 < w.count, w[k + 2] == "e", let b = quale(w[k + 3], nomi), b != a { return a + " and " + b }
            return a
        }
        return nil
    }
}
