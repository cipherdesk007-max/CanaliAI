// Prove della logica di CanaliAI/Agents/ModelTier.swift. Sul Mac:
//   swiftc CanaliAI/Agents/ModelTier.swift tools/prove/main.swift -o /tmp/prove && /tmp/prove
import Foundation

var errori = 0
func prova(_ ok: Bool, _ cosa: String) { if !ok { errori += 1; print("NO  \(cosa)") } }
let GB: Int64 = 1_073_741_824

// memoria: numeri ricavati da config.json e dall'intestazione dei pesi
prova(ModelTier.q4b.kvPerToken == 32_768 && ModelTier.q2b.kvPerToken == 12_288, "contesto per token")
prova(ModelTier.q4b.statoFisso == 51_511_296 && ModelTier.q2b.statoFisso == 19_537_920, "stato ricorrente")
let auto = Regime.adesso(.automatico, .normale, risparmio: false)
let b4 = BudgetMemoria.calcola(.q4b, regime: auto, adattatore: 60 * MiB)
let b2 = BudgetMemoria.calcola(.q2b, regime: auto, adattatore: 30 * MiB)
print(String(format: "4B: minimo %.2f GB, comodo %.2f GB   2B: minimo %.2f GB, comodo %.2f GB",
             Double(b4.minimo) / Double(GB), Double(b4.comodo) / Double(GB), Double(b2.minimo) / Double(GB), Double(b2.comodo) / Double(GB)))
prova(b4.minimo < b4.comodo && b2.comodo < b4.minimo, "ordine dei conti")
prova(b2.minimo < Int64(1.7 * Double(GB)), "il 2B non diventa piu' esigente di prima")

// scelta
func scegli(_ liberi: Double, disco: Set<ModelTier> = [.q2b, .q4b], mano: ModelTier? = nil, regime: Regime = auto,
            blocco: String? = nil, caricato: ModelTier? = nil) -> ModelTier? {
    SceltaModello.decidi(.init(liberi: Int64(liberi * Double(GB)), sulTelefono: disco, aMano: mano, regime: regime,
                               bloccato: blocco, caricato: caricato))?.livello
}
prova(scegli(5) == .q4b, "molta memoria: 4B")
prova(scegli(2.8) == .q2b, "poca memoria: 2B")
prova(scegli(1) == nil, "pochissima memoria: nessuno")
prova(scegli(0) == .q2b, "memoria sconosciuta: 2B, mai il 4B")
prova(scegli(0, mano: .q4b) == .q2b, "memoria sconosciuta anche a mano: 2B")
prova(scegli(5, disco: [.q2b]) == .q2b, "4B non scaricato")
prova(scegli(5, disco: []) == nil, "niente sul telefono")
prova(scegli(5, disco: [.q4b]) == .q4b, "solo 4B")
prova(scegli(5, mano: .q2b) == .q2b, "2B a mano")
prova(scegli(1, mano: .q4b) == nil && scegli(2.5, mano: .q4b) == .q2b, "4B a mano ma non entra")
prova(scegli(5, mano: .q4b, blocco: "x") == .q2b, "dopo una chiusura vince la sicurezza")
prova(scegli(5, disco: [.q4b], blocco: "x") == nil, "bloccato e senza 2B: non si riprova il 4B")
let medio = Double(b4.minimo + b4.comodo) / 2 / Double(GB)
prova(scegli(medio) == .q2b && scegli(medio, mano: .q4b) == .q4b && scegli(medio, caricato: .q4b) == .q4b, "fascia di mezzo")
let caldo = Regime.adesso(.automatico, .caldo, risparmio: false)
prova(scegli(5, regime: caldo) == .q2b && scegli(5, regime: caldo, caricato: .q4b) == .q4b, "caldo: 2B, ma senza ricaricare")
prova(scegli(5, mano: .q4b, regime: caldo) == .q4b, "caldo ma 4B scelto a mano")
prova(scegli(5, regime: .adesso(.automatico, .normale, risparmio: true)) == .q2b, "risparmio energetico")
prova(scegli(5, regime: .adesso(.fresco, .normale, risparmio: false)) == .q2b, "fresco")
prova(scegli(5, regime: .adesso(.massima, .caldo, risparmio: true)) == .q4b, "massima")
prova(Regime.adesso(.massima, .caldo, risparmio: true).pausa == 0 && Regime.adesso(.massima, .critico, risparmio: false).pausa > 0, "pause")

let limite = Double(b4.minimo) / Double(GB)
prova(scegli(limite - 0.15, mano: .q4b, caricato: .q4b) == .q4b, "4B caricato vicino alla soglia: non si ricarica")
prova(scegli(1.3, disco: [.q2b], caricato: .q2b) == .q2b && scegli(1.3, disco: [.q2b]) == nil, "2B gia' caricato: si continua")

// chiusure improvvise
func segno(_ t: ModelTier, sfondo: Bool) -> SegnoLavoro { SegnoLavoro(livello: t, fase: "scriveva", quando: Date(), sfondo: sfondo) }
prova(StatoCadute().dopoAvvio(nil) == StatoCadute(), "nessun segno")
prova(StatoCadute().dopoAvvio(segno(.q4b, sfondo: false)).bloccato != nil, "chiusa col 4B")
prova(StatoCadute().dopoAvvio(segno(.q2b, sfondo: false)).bloccato == nil, "chiusa col 2B")
let una = StatoCadute().dopoAvvio(segno(.q4b, sfondo: true))
prova(una.bloccato == nil && una.dopoAvvio(segno(.q4b, sfondo: true)).bloccato != nil, "nello sfondo ne servono due")

// adattatori
prova(BaseAdattatore.livello(base: nil, revisione: nil) == .q2b, "vecchio senza base")
prova(BaseAdattatore.livello(base: "Qwen/Qwen3.5-4B", revisione: nil) == .q4b, "id originale")
prova(BaseAdattatore.livello(base: ModelTier.q2b.repo, revisione: ModelTier.q2b.revisione) == .q2b, "id e revisione")
prova(BaseAdattatore.livello(base: ModelTier.q4b.repo, revisione: "altra") == nil, "revisione diversa")
prova(BaseAdattatore.livello(base: "Qwen/Qwen3-4B", revisione: nil) == nil, "altro modello")

// istruzioni gia' lette
let ist = Array(0..<200)
prova(PianoPrefissi.confini(ist + [900, 901], fineIstruzioni: 200, recenti: [], gia: 0) == [200], "prima volta")
prova(PianoPrefissi.confini(ist + [900, 901], fineIstruzioni: 200, recenti: [ist + [900, 7]], gia: 200) == [], "gia' letto")
prova(PianoPrefissi.confini(ist + [900, 901], fineIstruzioni: 200, recenti: [Array(0..<120) + [5]], gia: 0) == [120, 200], "stato cambiato")
prova(PianoPrefissi.confini(ist, fineIstruzioni: nil, recenti: [ist], gia: 0) == [], "mai tutto il testo: resta almeno un token")
prova(PianoPrefissi.confini([1, 2, 3], fineIstruzioni: 2, recenti: [], gia: 0) == [], "troppo corto")

// fine della risposta
func leggi(_ pezzi: [String]) -> (String, Bool) {
    var f = FineJSON(), s = ""
    for p in pezzi { s += f.aggiungi(p); if f.finito { break } }
    return (s, f.finito)
}
prova(leggi(["{\"a\": \"}\\\"\"", ", \"b\": [1]}\n\nEcco"]) == ("{\"a\": \"}\\\"\", \"b\": [1]}", true), "si ferma alla fine")
prova(leggi(["``", "`json\n{\"a\":1}", "\n```"]) == ("```json\n{\"a\":1}", true), "blocco di codice")
prova(leggi(["Ciao {nome}", " come va"]) == ("Ciao {nome} come va", false), "testo normale")
prova(leggi(["{\"a\": [1,", "2"]) == ("{\"a\": [1,2", false), "non finito")
prova(leggi(["[1]", " dice di si'"]) == ("[1] dice di si'", false), "fonte all'inizio")

print(errori == 0 ? "Prove della logica: tutte passate" : "Prove della logica: \(errori) sbagliate")
exit(errori == 0 ? 0 : 1)
