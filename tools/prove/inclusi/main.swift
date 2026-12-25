// L'app legge il manifesto scritto da tools/inclusi.py e rifiuta quello che non torna. Uso: prova <cartella ModelloIncluso>
import Foundation

/// Al posto di quello vero, che vuole l'app intera.
enum Livelli { static func scaricato(_ t: ModelTier) -> Bool { false } }

var errori = 0
func ok(_ c: Bool, _ cosa: String) { if !c { errori += 1; print("NO  \(cosa)") } }
let d = URL(fileURLWithPath: CommandLine.arguments[1])
guard let m = ModelloIncluso.leggi(d) else { print("NO  manifesto illeggibile"); exit(1) }
ok(m.nome == "YT prova" && m.livello == .q2b && m.tipo == .specializzato && m.immagini && m.pesiTesto == 100, "campi")
ok(m.suo(base: "Noi/yt-prova", revisione: m.revisione) && m.suo(base: "noi/yt-prova", revisione: nil), "addestramento suo")
ok(!m.suo(base: "noi/yt-prova", revisione: "altra") && !m.suo(base: ModelTier.q2b.repo, revisione: ModelTier.q2b.revisione) && !m.suo(base: nil, revisione: nil), "addestramento di altri")
func con(_ f: (inout ModelloIncluso) -> Void) -> String? { var x = m; f(&x); return x.guaio(in: d) }
ok(con { _ in } == nil, "buono")
ok(con { $0.v = 2 } != nil, "versione")
ok(con { $0.file.removeAll { $0.nome == "config.json" } } != nil, "manca un file")
ok(con { $0.file[0].byte += 1 } != nil, "misura")
ok(con { $0.file[0].nome = "../x" } != nil, "nome")
ok(con { $0.tipo = .base } != nil, "base con pesi di altri")
ok(con { $0.repo = ModelTier.q2b.repo } != nil, "nostro col nome della base")
ok(con { $0.tipo = .base; $0.repo = ModelTier.q2b.repo; $0.revisione = ModelTier.q2b.revisione } == nil, "base vera")
ok(ModelloIncluso.presente == nil && ModelloIncluso.attivo == nil && !ModelloIncluso.base(.q2b), "senza modello nel pacchetto")
Inclusi.segna("x", rovinato: true); ok(Inclusi.rovinato("x"), "segna"); Inclusi.segna("x", rovinato: false); ok(!Inclusi.rovinato("x"), "toglie")
// il modello nostro scrive lui, anche con uno piu' grande scaricato; una scelta a mano vince
let gb: Int64 = 1_000_000_000
func decidi(_ mano: ModelTier?, nostro: ModelTier?) -> ModelTier? {
    SceltaModello.decidi(.init(liberi: 6 * gb, sulTelefono: [.q2b, .q9b], aMano: mano, regime: .adesso(.automatico, .normale, risparmio: false), nostro: nostro))?.livello
}
ok(decidi(nil, nostro: .q2b) == .q2b, "nostro in automatico")
ok(decidi(nil, nostro: nil) == .q9b, "senza nostro: il piu' grande")
ok(decidi(.q9b, nostro: .q2b) == .q9b, "a mano")
print(errori == 0 ? "ModelloIncluso: tutto bene" : "ModelloIncluso: \(errori) errori")
exit(errori == 0 ? 0 : 1)
