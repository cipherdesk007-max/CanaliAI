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

    // "X di ferro" vuol dire "fatto di ferro" solo se X e' una cosa che qualcuno ha fabbricato. Una fabbrica la carta la produce, una miniera l'oro lo contiene, un campo il cotone lo fa crescere, un atomo e' di quel tipo.
    /// Posti e aziende, natura che cresce, mattoni della materia, quantita', mestieri: di questi il "di" non dice di che cosa sono fatti. Lo dice solo "fatto di".
    private static let nonFatte = #"^(?:fabbric(?:a|he)|stabiliment[oi]|industri[ae]|aziend[ae]|impres[ae]|ditt[ae]|officin[ae]|laborator[io]+|impiant[oi]|raffineri[ae]|acciaieri[ae]|fonderi[ae]|\w{3,}ific[io]+|cartier[ae]|negoz[io]+|mercat[oi]|magazzin[oi]|deposit[oi]|centr[oi]|minier[ae]|cav[ae]|giaciment[oi]|filon[ei]|ven[ae]|pozz[oi]|camp[oi]|piantagion[ei]|coltivazion[ei]|bosc(?:o|hi)|forest[ae]|alber[oi]|piant[ae]|pin[oi]|fior[ei]|semi?|foglia|foglie|radic[ei]|animal[ei]|pecor[ae]|bac(?:o|hi)|atom[oi]|molecol[ae]|ion[ei]?|nucle[oi]|elettron[ei]|proton[ei]|neutron[ei]|particell[ae]|cristall[oi]|mineral[ei]|isotop[oi]|element[oi]|leg(?:a|he)|ossid[oi]|sal[ei]|fibr[ae]|cellul[ae]|protein[ae]|et[ae]|epoc(?:a|he)|colore|odor[ei]|sapor[ei]|prezz[oi]|cost[oi]|valor[ei]|produzion[ei]|lavorazion[ei]|ricicl[oi]|uso|commerci[o]?|cors[ae]|ricerc(?:a|he)|tonnellat[ae]|quintal[ei]|chil[oi]|gramm[oi]|kg|metr[oi]|litr[oi]|quantita|polver[ei]|cercator[ei]|produttor[ei]|venditor[ei]|commerciant[ei]|mercant[ei]|minator[ei]|artigian[oi]|tip[oi]|part[ei]|pezz[oi])$"#
    /// "Un sacco di cemento", "una tazza di ghiaccio": dentro ce n'e', ma il sacco e' di un'altra cosa.
    private static let recipienti = #"^(?:sacc(?:o|hi)|sacchett[oi]|sacch[ei]|secch[io]+|barattol[oi]|vas[oi]|tazz[ae]|bicchier[ei]|bottigli[ae]|scatol[ae]|cass[ae]|cest[oiae]|cestin[oi]|carriol[ae]|camion|vagon[ei]|carr[oi]|cisterna|cisterne|serbato[io]+|betonier[ae]|forn[oi]|pentol[ae]|ciotol[ae]|cucchiai[oi]?)$"#
    private static let sfuse: Set = ["concrete", "packed earth", "ice", "straw", "silicon", "cotton fabric", "wool"], preziose: Set = ["clay", "wax", "gold", "silver", "lead metal"]
    /// Una tazza d'argento e' d'argento, un sacco d'argento no.
    private static let stoviglie = #"^(?:vas[oi]|tazz[ae]|bicchier[ei]|bottigli[ae]|pentol[ae]|ciotol[ae]|cucchiai[oi]?)$"#
    /// "Le prime navi", "le navi moderne", "le navi di oggi": si parla di alcune, o di un altro tempo, non della cosa e basta.
    private static let alcune = #"^(?:prim[ei]|antic(?:o|a|hi|he)|vecchi[eoa]?|modern[oaie]|nuov[oaie]|attual[ei]|primitiv[oaie]|alcun[ei]|cert[ei]|poch[ei]|qualche|divers[ei])$"#
    private static let passato = #"^(?:\w{3,}[aei]v(?:a|ano)|era|erano|fu|furono|ebbero|\w{3,}(?:arono|irono|erono)|secolo|secoli)$"#

    /// `frasi`: quelle del video, valgono piu' delle fonti. nil = nessuno lo dice, o non sono d'accordo.
    static func trova(_ cosa: String, frasi: [String], fonti: [String] = []) -> String? {
        func parole(_ t: String) -> [String] { ScriptParser.words(t).map { ScriptParser.fold($0) } }
        let c = parole(cosa)
        guard let capo = ScriptParser.content(cosa).first.map({ ScriptParser.fold($0) }) else { return nil }
        // "blocchi di pietra", "tubo di rame": lo dice gia' il nome
        var m = zip(c, c.dropFirst()).first { ["di", "d", "in"].contains($0.0) }.flatMap { quale($0.1, nomi) }.flatMap { fabbricata(capo, $0) ? $0 : nil }
        func periodi(_ T: [String]) -> [[String]] { T.flatMap { $0.replacingOccurrences(of: #"[.;!?]\s+"#, with: "\n", options: .regularExpression).split(separator: "\n").map { parole(String($0)) } } }
        let F = periodi(frasi), nominata = F.filter { w in w.contains { Catalogo.nomina(capo, $0) } }.count
        // se due frasi dicono due materiali diversi nessuna delle due vale per la figura, che e' una per tutto il video
        func unico(_ L: [String]) -> String? { let s = Set(L); return s.count == 1 ? s.first : nil }
        if m == nil {
            let d = F.compactMap { w in detta(capo, in: w).flatMap { !$0.alcune || nominata == 1 ? $0.materia : nil } }
            m = unico(d)
            if d.isEmpty {
                let tutte = Set(F.flatMap { $0 }.filter { ScriptParser.content($0).first != nil && !Catalogo.nomina(capo, $0) })
                let g = periodi(fonti).compactMap { w -> String? in
                    guard let x = detta(capo, in: w), !x.alcune else { return nil }
                    // una fonte che racconta il passato vale se racconta la stessa cosa del video: gli stessi operai, la stessa pietra. "Le navi di legno solcavano" non dice niente delle navi di oggi
                    if w.contains(where: { $0.range(of: passato, options: .regularExpression) != nil }), Set(w).intersection(tutte).count < 2 { return nil }
                    return x.materia
                }
                m = unico(g)
            }
        }
        // la cosa e' lei stessa un materiale: "la pietra"
        let sua = quale(capo, nomi)
        guard var x = m ?? sua else { return nil }
        // "pietra" e basta: e' quella di cui parla il video, e di quale pietra lo dicono le altre frasi, se ne dicono una sola. "Martelli di pietra" in una fonte sono di un'altra pietra
        if x == "natural stone", sua != nil || F.contains(where: { detta(capo, in: $0) != nil }) || c.count > 1 {
            let tutte = Set((frasi + fonti).flatMap { t -> [String] in
                let w = parole(t)
                return zip(w, w.dropFirst()).compactMap { quale($0.0, nomi) == "natural stone" ? quale($0.1, aggettivi) : nil }
            })
            if tutte.count == 1, let t = tutte.first { x = t }
        }
        return sua == x && x != "natural limestone" && m == nil && x != "natural stone" ? nil : x
    }
    private static func e(_ w: String, _ re: String) -> Bool { w.range(of: re, options: .regularExpression) != nil }
    private static func fabbricata(_ capo: String, _ m: String) -> Bool { !e(capo, nonFatte) && !(e(capo, recipienti) && (sfuse.contains(m) || preziose.contains(m) && !e(capo, stoviglie))) }
    /// "slitte di legno", "rampe di terra e mattoni", "l'aereo e' fatto di alluminio". `alcune`: la frase non parla di tutte.
    private static func detta(_ capo: String, in w: [String]) -> (materia: String, alcune: Bool)? {
        for i in w.indices where Catalogo.nomina(capo, w[i]) {
            var k = i + 1, fatta = false
            // una negazione dice di che cosa non e'
            if k < w.count, w[k] == "non" { continue }
            let parte = i > 0 && e(w[i - 1], alcune) || k < w.count && e(w[k], alcune)
            if k < w.count, let a = quale(w[k], aggettivi) { if fabbricata(capo, a) { return (a, parte) }; continue }
            // "sono fatte di"
            while k < w.count, k <= i + 3, e(w[k], "^(?:e|sono|era|erano|fatt[oaie]|costruit[oaie])$") { fatta = fatta || e(w[k], "^(?:fatt|costruit)"); k += 1 }
            guard k + 1 < w.count, ["di", "d", "in"].contains(w[k]), let a = quale(w[k + 1], nomi), fatta || fabbricata(capo, a) else { continue }
            if k + 3 < w.count, w[k + 2] == "e", let b = quale(w[k + 3], nomi), b != a { return (a + " and " + b, parte) }
            return (a, parte)
        }
        return nil
    }
}
