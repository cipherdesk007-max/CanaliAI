import Foundation

/// Come vuoi le figure, detto da una regola del canale. Si applica alla scena finita: cambiano solo piano, scritte e tinta, mai il fatto mostrato, e una scena che non passa i controlli resta com'era.
struct FigureVolute: Equatable, Sendable {
    var intere = false, spaccato = false, senzaSchemi = false, senzaScritte = false
    /// Tinte volute (la migliore per prima) e da non usare.
    var tinte: [String] = [], tinteNo: [String] = []
    var niente: Bool { self == FigureVolute() }

    static func parlaDelDentro(_ frase: String) -> Bool { ScriptParser.fold(frase).range(of: #"\b(?:dentro|all'interno|intern[oaie]|nel cuore)\b"#, options: .regularExpression) != nil }
    /// Che cosa si vede davvero, per dirlo nella scheda.
    struct Conto: Equatable { var vicine = 0, tagliate = 0, dentro = 0, spaccati = 0, schemi = 0, scritte = 0 }
    func conta(_ s: Scena) -> Conto {
        var c = Conto()
        for f in s.frasi {
            let d = Self.parlaDelDentro(f.testo) && f.immagini.contains { !SchemaVideo.suo($0.parte) }
            if d { c.dentro += 1; if f.immagini.contains(where: { $0.vista.piano == "sezione" }) { c.spaccati += 1 } }
            for m in f.immagini {
                if SchemaVideo.suo(m.parte) { c.schemi += 1; continue }
                if m.vista.piano == "macro" { c.vicine += 1 }
                if m.vista.piano == "sezione", !(spaccato && d) { c.tagliate += 1 }
                c.scritte += m.etichette.count + (m.misura == nil ? 0 : 1)
            }
        }
        return c
    }
}

extension Compilatore {
    func volute(_ s0: Scena, _ v: FigureVolute) -> Scena {
        guard !v.niente else { return s0 }
        var s = s0
        func prova(_ id: String, _ f: (inout Scena.Immagine) -> Void) -> Bool { if case .success(let n) = cambia(s, id, f) { s = n; return true }; return false }
        for f in s0.frasi { for m in f.immagini where !SchemaVideo.suo(m.parte) {
            if v.senzaScritte, !m.etichette.isEmpty || m.misura != nil { _ = prova(m.id) { $0.etichette = []; $0.misura = nil } }
            let ci = piani(s, m.id)
            if v.spaccato, FigureVolute.parlaDelDentro(f.testo) {
                if m.vista.piano != "sezione", ci.contains("sezione") { _ = prova(m.id) { $0.vista.piano = "sezione"; $0.vista.lato = "fianco" } }
                continue
            }
            // un evento che si vede solo da vicino o in sezione tiene il suo piano: intera non farebbe capire la frase
            if v.intere, ["macro", "sezione"].contains(m.vista.piano), Self.pianoPer(m.evento) != m.vista.piano {
                for p in ["intero", "medio"] where ci.contains(p) { if prova(m.id, { $0.vista.piano = p }) { break } }
            }
        } }
        // il colore di una foto ricoperta o scaldata e' un fatto: quello non si tocca
        let fatto = s.immagini.contains { ["ricopre", "scalda"].contains($0.evento) } && s.soggetti.values.contains { catalogo.creati?[$0.costruttore]?.ritagliata == true }
        let pronte = catalogo.tinte.filter { $0.value.stato == "pronto" && !v.tinteNo.contains($0.key) }.map(\.key).sorted()
        if !fatto, v.tinteNo.contains(s.aspetto.tinta) || !v.tinte.isEmpty && !v.tinte.contains(s.aspetto.tinta), let t = v.tinte.first(where: pronte.contains) ?? (v.tinteNo.contains(s.aspetto.tinta) ? pronte.first : nil) {
            var x = s; x.aspetto.tinta = t
            if case .success(let n) = verificata(x) { s = n }
        }
        return s
    }
}
