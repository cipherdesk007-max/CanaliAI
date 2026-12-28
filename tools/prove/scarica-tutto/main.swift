import Foundation

// Un tasto solo per tutti i modelli: totale, spazio, tempi e cosa si dice se il video parte prima.
typealias T = ScaricaTutto
var no = 0, quante = 0
func prova(_ ok: Bool, _ cosa: String) { quante += 1; if !ok { no += 1; print("  NO  \(cosa)") } }

func v(_ c: T.Cosa, _ t: Int64, _ f: Int64 = 0, pronto: Bool = false, attivo: Bool = false, fermo: String? = nil) -> T.Voce { .init(cosa: c, totale: t, fatti: f, pronto: pronto, attivo: attivo, fermo: fermo) }
let G: Int64 = 1_000_000_000
let nuovo = [v(.testo, 3_061_000_000), v(.disegno, 3_880_000_000), v(.scultura, 2_999_000_000)]

prova(T.restano(nuovo) == 9_940_000_000 && T.fatti(nuovo) == 0 && !T.finito(nuovo), "totale")
prova(T.tasto(nuovo) == "Scarica tutto (9,9 GB)", T.tasto(nuovo))
prova(T.prossimo(nuovo) == .testo, "si comincia da chi scrive")

// spazio: si conta una volta sola il margine, e si dice quanto liberare, per eccesso
prova(T.daLiberare(nuovo, libero: 9_940_000_000 + T.margine) == nil, "ci sta giusto")
prova(T.daLiberare(nuovo, libero: 6 * G) == 9_940_000_000 + T.margine - 6 * G, "quanto liberare")
prova(T.daLiberare(nuovo, libero: nil) == nil, "se il telefono non lo dice si prova")
let poco = T.avviso(nuovo, libero: 6 * G)
prova(poco.contains("servono 10,5 GB liberi e ne hai 6,0 GB") && poco.contains("Libera almeno 4,5 GB"), poco)
prova(T.avviso(nuovo, libero: 40 * G).hasPrefix("L'AI che scrive i video (3,1 GB), l'AI che disegna gli oggetti (3,9 GB) e l'AI che li fa in 3D (3,0 GB). Una volta sola"), T.avviso(nuovo, libero: 40 * G))
prova(T.avviso(nuovo, libero: 40 * G).hasSuffix("40,0 GB, basta."), "spazio che basta")

// a meta': uno pronto, uno in corso
let meta = [v(.testo, 3 * G, 3 * G, pronto: true), v(.disegno, 4 * G, G, attivo: true), v(.scultura, 3 * G)]
prova(T.fatti(meta) == 4 * G && T.restano(meta) == 6 * G, "conti a meta'")
prova(T.prossimo(meta) == nil, "uno alla volta")
prova(T.adesso(meta) == "Scarico l'AI che disegna gli oggetti (2 di 3)", T.adesso(meta) ?? "nil")
prova(T.avanzamento(meta, alSecondo: 0) == "4,0 GB di 10,0 GB", "senza misura niente tempo")
prova(T.avanzamento(meta, alSecondo: 5_000_000).hasSuffix("circa 20 minuti"), T.avanzamento(meta, alSecondo: 5_000_000))
prova(T.tempo(6 * G, alSecondo: 500_000).hasSuffix("circa 3 ore"), T.tempo(6 * G, alSecondo: 500_000))
prova(T.tempo(G / 100, alSecondo: 5_000_000).hasSuffix("circa un minuto"), "un minuto")
var fermo = meta; fermo[1].attivo = false
prova(T.tasto(fermo) == "Riprendi (mancano 6,0 GB)", T.tasto(fermo))
prova(T.prossimo(fermo) == .disegno, "si riprende da quello a meta'")
prova(T.tasto([v(.riserva, 2 * G, G, attivo: true)] + nuovo).hasPrefix("Scarica tutto (10,9 GB"), "il primo pezzo e' partito da solo: il tasto e' per il resto")
// chi aveva gia' il testo dalla versione di prima: non e' una ripresa
prova(T.tasto([meta[0], v(.disegno, 4 * G), meta[2]]) == "Scarica tutto (7,0 GB)", "aggiornamento")
let tutti = meta.map { x -> T.Voce in var x = x; x.pronto = true; x.attivo = false; return x }
prova(T.finito(tutti) && T.prossimo(tutti) == nil && T.daLiberare(tutti, libero: 0) == nil, "finito")

// un video chiesto prima
prova(T.primaDelVideo(tutti, siPuo: true, scarica: false) == nil, "c'e' tutto: si fa e basta")
prova(T.primaDelVideo([], siPuo: true, scarica: false) == nil, "modello importato: si fa e basta")
let senza = T.primaDelVideo(nuovo, siPuo: false, scarica: false)
prova(senza?.siPuo == false && senza!.testo.contains("tasto in cima alla chat (9,9 GB"), senza?.testo ?? "nil")
let intanto = T.primaDelVideo(meta, siPuo: true, scarica: true)
prova(intanto?.siPuo == true && intanto!.testo.contains("Sta arrivando: 4,0 GB di 10,0 GB") && !intanto!.testo.contains("AI piccola"), intanto?.testo ?? "nil")
let solo3D = T.primaDelVideo([tutti[0], tutti[1], v(.scultura, 3 * G)], siPuo: true, scarica: false)
prova(solo3D!.testo.contains("piatti"), solo3D!.testo)
prova(T.primaDelVideo([v(.riserva, 2 * G)] + tutti, siPuo: true, scarica: false) == nil, "manca solo quello per le foto: il video si fa")

print(no == 0 ? "scarica tutto: \(quante) prove riuscite" : "FALLITE \(no) su \(quante)")
exit(no == 0 ? 0 : 1)
