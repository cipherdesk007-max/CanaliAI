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
let b9 = BudgetMemoria.calcola(.q9b, regime: auto, adattatore: 0)
print(String(format: "9B: minimo %.2f GB, comodo %.2f GB", Double(b9.minimo) / Double(GB), Double(b9.comodo) / Double(GB)))
prova(ModelTier.q9b.kvPerToken == 32_768 && ModelTier.q9b.statoFisso == ModelTier.q4b.statoFisso, "9B: stesso contesto del 4B")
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
prova(scegli(5, regime: caldo) == .q4b && scegli(5, regime: caldo, caricato: .q4b) == .q4b, "caldo: rallenta, non cambia modello")
prova(scegli(5, mano: .q4b, regime: caldo) == .q4b, "caldo ma 4B scelto a mano")
prova(scegli(5, regime: .adesso(.automatico, .normale, risparmio: true)) == .q4b, "risparmio energetico: stesso modello")
prova(scegli(5, regime: .adesso(.fresco, .normale, risparmio: false)) == .q4b, "fresco: stesso modello")
prova(!ModoPrestazioni.fresco.spiegazione.contains("leggero"), "il testo di Fresco non promette un altro modello")
prova(scegli(5, regime: .adesso(.massima, .caldo, risparmio: true)) == .q4b, "massima")
prova(Regime.adesso(.massima, .caldo, risparmio: true).pausa == 0 && Regime.adesso(.massima, .critico, risparmio: false).pausa > 0, "pause")

let limite = Double(b4.minimo) / Double(GB)
prova(scegli(limite - 0.15, mano: .q4b, caricato: .q4b) == .q4b, "4B caricato vicino alla soglia: non si ricarica")
prova(scegli(1.3, disco: [.q2b], caricato: .q2b) == .q2b && scegli(1.3, disco: [.q2b]) == nil, "2B gia' caricato: si continua")

// tre modelli
let tutti: Set<ModelTier> = [.q2b, .q4b, .q9b]
let stretto = Double(b9.comodo + BudgetMemoria.calcola(.q4b, regime: auto, adattatore: 0).comodo) / 2 / Double(GB)
prova(scegli(5, disco: tutti) == .q4b, "molta memoria: il 4B, provato coi video, prima del 9B")
prova(scegli(stretto, disco: tutti) == .q4b, "il 9B non ci sta: 4B")
prova(scegli(2.5, disco: tutti) == .q2b, "nessuno dei grandi: 2B")
prova(scegli(5, disco: tutti, mano: .q4b) == .q4b && scegli(5, disco: tutti, mano: .q9b) == .q9b, "a mano fra i grandi")
prova(scegli(3.0, disco: tutti, mano: .q9b) == .q2b, "9B a mano ma non ci sta: 2B, non il 4B")
prova(scegli(5, disco: tutti, caricato: .q9b) == .q9b, "quello in memoria non si cambia")
prova(scegli(5, disco: tutti, blocco: "x") == .q2b, "bloccati tutti i grandi")
prova(scegli(5, disco: [.q2b, .q9b], mano: .q4b) == .q9b, "scelto uno non scaricato: il migliore che c'e'")
prova(scegli(5, disco: [.q2b, .q9b], regime: caldo) == .q9b, "caldo: resta il 9B")

// chiusure improvvise
func segno(_ t: ModelTier, sfondo: Bool) -> SegnoLavoro { SegnoLavoro(livello: t, fase: "scriveva", quando: Date(), sfondo: sfondo) }
prova(StatoCadute().dopoAvvio(nil) == StatoCadute(), "nessun segno")
prova(StatoCadute().dopoAvvio(segno(.q4b, sfondo: false)).bloccato != nil, "chiusa col 4B")
prova(StatoCadute().dopoAvvio(segno(.q9b, sfondo: false)).bloccato != nil, "chiusa col 9B")
prova(StatoCadute().dopoAvvio(segno(.q2b, sfondo: false)).bloccato == nil, "chiusa col 2B")
let una = StatoCadute().dopoAvvio(segno(.q4b, sfondo: true))
prova(una.bloccato == nil && una.dopoAvvio(segno(.q4b, sfondo: true)).bloccato != nil, "nello sfondo ne servono due")

// adattatori
prova(BaseAdattatore.livello(base: nil, revisione: nil) == .q2b, "vecchio senza base")
prova(BaseAdattatore.livello(base: "Qwen/Qwen3.5-4B", revisione: nil) == .q4b, "id originale")
prova(BaseAdattatore.livello(base: ModelTier.q2b.repo, revisione: ModelTier.q2b.revisione) == .q2b, "id e revisione")
prova(BaseAdattatore.livello(base: ModelTier.q4b.repo, revisione: "altra") == nil, "revisione diversa")
prova(BaseAdattatore.livello(base: "Qwen/Qwen3-4B", revisione: nil) == nil, "altro modello")

prova(BaseAdattatore.livello(base: "Qwen/Qwen3.5-9B", revisione: nil) == nil && BaseAdattatore.livello(base: ModelTier.q9b.repo, revisione: nil) == nil, "il 9B non impara")

// istruzioni gia' lette
let ist = Array(0..<200)
prova(PianoPrefissi.confini(ist + [900, 901], fineIstruzioni: 200, recenti: [], gia: 0) == [200], "prima volta")
prova(PianoPrefissi.confini(ist + [900, 901], fineIstruzioni: 200, recenti: [ist + [900, 7]], gia: 200) == [], "gia' letto")
prova(PianoPrefissi.confini(ist + [900, 901], fineIstruzioni: 200, recenti: [Array(0..<120) + [5]], gia: 0) == [120, 200], "stato cambiato")
prova(PianoPrefissi.confini(ist, fineIstruzioni: nil, recenti: [ist], gia: 0) == [], "mai tutto il testo: resta almeno un token")
prova(PianoPrefissi.confini([1, 2, 3], fineIstruzioni: 2, recenti: [], gia: 0) == [], "troppo corto")
prova(PianoPrefissi.confini(ist + [900, 901], fineIstruzioni: 200, recenti: [Array(0..<120) + [5]], gia: 0, fissa: 150) == [150], "chat: una foto sola, dove finisce la parte sempre uguale")
prova(PianoPrefissi.confini(ist + [900, 901], fineIstruzioni: 200, recenti: [ist + [7]], gia: 150, fissa: 150) == [], "chat: la foto c'e' gia', non se ne fa un'altra")

// una domanda lunga: si fotografa anche lei, per quando torna uguale con qualcosa in fondo
let lungaDom = ist + Array(1000..<1500)
prova(PianoPrefissi.confini(lungaDom + [9, 9, 9], fineIstruzioni: 200, recenti: [], gia: 0, fineDomanda: 700) == [200, 700], "domanda lunga: anche la sua fine")
prova(PianoPrefissi.confini(lungaDom + Array(2000..<2300), fineIstruzioni: 200, recenti: [lungaDom], gia: 700, fineDomanda: 990) == [990], "rifatta coi difetti in fondo: le istruzioni non si rileggono")
prova(PianoPrefissi.confini(ist + Array(1000..<1100), fineIstruzioni: 200, recenti: [], gia: 0, fineDomanda: 290) == [200], "domanda corta: non vale la foto")
prova(PianoPrefissi.confini(lungaDom + [9], fineIstruzioni: 200, recenti: [], gia: 0, fissa: 150, fineDomanda: 700) == [150], "chat: resta una foto sola")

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

// quale modello dire al Mac: addestra solo se sa addestrare proprio quello
func abituale(_ disco: Set<ModelTier>, mano: ModelTier? = nil, nostro: ModelTier? = nil, bloccato: Bool = false) -> ModelTier { SceltaModello.abituale(sulTelefono: disco, aMano: mano, nostro: nostro, bloccato: bloccato) }
prova(abituale([.q2b, .q4b]) == .q4b, "al Mac: scrive il 4B")
prova(abituale([.q2b, .q4b, .q9b]) == .q4b && abituale([.q2b, .q9b]) == .q9b, "al Mac: dice il modello che usa davvero")
prova(abituale([.q2b, .q4b], mano: .q2b) == .q2b, "al Mac: scelto il 2B")
prova(abituale([.q2b, .q4b], bloccato: true) == .q2b && abituale([.q2b]) == .q2b, "al Mac: solo il 2B")
prova(abituale([.q2b, .q4b, .q9b], nostro: .q4b) == .q4b && abituale([.q2b, .q4b], nostro: .q4b, bloccato: true) == .q2b, "al Mac: il modello nostro")

// le versioni nuove della nostra AI, da GitHub
do {
    let sha = String(repeating: "a", count: 64)
    func pezzo(_ n: String, _ u: String? = nil, _ b: Int = 10, _ s: String? = nil) -> String { "{\"nome\":\"\(n)\",\"byte\":\(b),\"sha\":\"\(s ?? sha)\",\"url\":\"\(u ?? AINostra.release + "ai-1.1/" + n)\"}" }
    let base = ["config.json", "tokenizer.json", "tokenizer_config.json"].map { pezzo($0) }
    func scheda(_ v: String, _ p: [String]) -> AINostra.Scheda? { AINostra.leggi(Data("{\"versione\":\"\(v)\",\"pezzi\":[\(p.joined(separator: ","))]}".utf8)) }
    prova(scheda("1.1", base + [pezzo("model-1.safetensors")])?.cartella == "YTManagerAI-1.1", "scheda AI: buona")
    prova(scheda("1.0", []) != nil, "scheda AI: di serie, senza file")
    prova(scheda("../x", []) == nil && scheda("1.1", base) == nil, "scheda AI: versione strana o senza pesi")
    let w = pezzo("model.safetensors")
    prova(scheda("1.1", base + [w, pezzo("../fuori")]) == nil && scheda("1.1", base + [w, pezzo(".nascosto")]) == nil, "scheda AI: nome che esce dalla cartella")
    prova(scheda("1.1", base + [pezzo("m.safetensors", "https://altro.example/m")]) == nil && scheda("1.1", base + [pezzo("m.safetensors", AINostra.release + "../../../../altro/m")]) == nil, "scheda AI: file di altri")
    prova(scheda("1.1", base + [pezzo("m.safetensors", nil, 10, "abc")]) == nil && scheda("1.1", base + [pezzo("m.safetensors", nil, 5_000_000_000)]) == nil, "scheda AI: impronta o peso sbagliati")
    prova(scheda("1.1", base + [w, w]) == nil, "scheda AI: nome doppio")
    prova(AINostra.piuNuova("1.10", di: "1.9") && AINostra.piuNuova("2", di: "1.9.9") && !AINostra.piuNuova("1.0", di: "1") && !AINostra.piuNuova("0.9", di: "1.0"), "scheda AI: ordine delle versioni")
    let mia = AINostra.leggi(Data(#"{"versione":"1.0","note":"di serie","pezzi":[]}"#.utf8))
    prova(mia?.versione == AINostra.diSerie, "scheda AI: quella di serie")
    prova(AINostra.scheda.absoluteString == "https://raw.githubusercontent.com/cipherdesk007-max/YT-Manager---Ai-Model/main/ai.json" && AINostra.release.hasPrefix("https://github.com/cipherdesk007-max/YT-Manager---Ai-Model/"), "scheda AI: dal progetto dei modelli")
}

print(errori == 0 ? "Prove della logica: tutte passate" : "Prove della logica: \(errori) sbagliate")
exit(errori == 0 ? 0 : 1)
