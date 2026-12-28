import Foundation

/// I limiti della pagina 3D: quello che Swift lascia passare la pagina lo deve accettare. Schemi veri, scena vera del contratto.
func proveLimiti(_ base: Scena, _ cat: Catalogo, _ k: ControlloScena) throws {
    let comp = Compilatore(cat, controllo: k)
    func passa(_ s: Scena) -> Bool { if case .success(let x) = comp.verificata(s) { return (try? k.controlla(file: x.json()).contains(where: \.blocca)) == false }; return false }
    ok("limiti: la scena di partenza passa", passa(base))
    for t in ["La Luna", "Vulcani", "Eco"] { var s = base; s.domanda = t; s.risposta = "Ecco."; ok("limiti: argomento corto \(t)", passa(s)) }
    var tanti = base
    while tanti.soggetti.count < 5 { tanti.soggetti["x\(tanti.soggetti.count)"] = tanti.soggetti.values.first! }
    ok("limiti: cinque soggetti fermati qui", !passa(tanti) && k.controlla(tanti).contains { $0.codice == "troppi_soggetti" && $0.blocca })
    let lungo = "https://esempio.it/pagina?" + String(repeating: "a", count: 400), l2 = "https://esempio.it/" + String(repeating: "b", count: 400)
    ok("limiti: indirizzo lungo", SchedaFatto.corto(lungo) == "https://esempio.it/pagina" && SchedaFatto.corto(l2) == "https://esempio.it" && SchedaFatto.corto("https://a.it/x?y=1") == "https://a.it/x?y=1")
    for n in [3, 6, 12, 18, 19, 24, 27] {
        let a = Giro.atti((0..<n).map { $0 % 3 != 1 })
        ok("limiti: \(n) frasi divise in atti", a.reduce(0, +) == n && ControlloScena.atti.contains(a.count) && a.allSatisfy { (1...3).contains($0) }, "\(a)")
    }
    // 20 frasi da undici parole: circa 80 secondi, prima rifiutate con "uno Short arriva a 100"
    let testo = (0..<20).map { "La nave numero \(["uno", "due", "tre", "sei"][$0 % 4]) entra piano nel porto e porta il pesce fresco." }.joined(separator: " "), m = TestoTuo.misura(testo)
    ok("limiti: testo tuo di venti frasi", CopioneMio.avviso(m) == nil, "\(m)")
    let troppe = CopioneMio.avviso(.init(secondi: 90, lungo: true, frasi: 30, posti: ControlloScena.frasi)) ?? ""
    ok("limiti: il motivo detto e' quello vero", troppe.contains("30 frasi") && !troppe.contains("arriva a 100"))
    for f in ["CanaliAI/Resources/Scene/contratto", "tools/prove/giro/contratto"] {
        let t = try String(contentsOfFile: f + "/tempi.schema.json", encoding: .utf8), s = try String(contentsOfFile: f + "/scena.schema.json", encoding: .utf8)
        ok("limiti: stessi numeri in \(f)", t.contains("\"maxItems\": \(ControlloScena.frasi)") && s.contains("\"maxProperties\": \(ControlloScena.soggetti)"))
    }
}
