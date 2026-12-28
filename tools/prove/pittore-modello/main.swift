// Prove del modello di disegno: cosa si scarica, ripresa, spazio, e la pulizia che non lo tocca. Senza rete e senza pesi (i file grandi sono vuoti ma lunghi giusti).
//   swiftc -swift-version 5 CanaliAI/Agents/Pittore/SegnoChiusura.swift CanaliAI/Store/{ScaricoModello,PittoreModello,StorageCleaner}.swift tools/prove/pittore-modello/main.swift -o /tmp/prova && /tmp/prova CanaliAI/Store
import Foundation

var errori = 0, fatte = 0
func prova(_ ok: Bool, _ cosa: String) { fatte += 1; if !ok { errori += 1; print("NO  \(cosa)") } }
typealias M = PittoreModello
let fm = FileManager.default
let casa = fm.temporaryDirectory.appendingPathComponent("canaliai-pittore-" + UUID().uuidString)
let supporto = casa.appendingPathComponent("Library/Application Support"), c = supporto.appendingPathComponent("ModelloBase/" + M.nomeCartella)
/// File lungo n byte senza occupare disco.
func finto(_ u: URL, _ n: Int64) {
    try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
    fm.createFile(atPath: u.path, contents: nil)
    let h = try! FileHandle(forWritingTo: u); try! h.truncate(atOffset: UInt64(n)); try! h.close()
}
func pezzo(_ n: String) -> M.Pezzo { M.pezzi.first { $0.nome == n }! }

// l'elenco
let esadecimali = Set("0123456789abcdef")
prova(M.revisione.count == 40 && M.revisione.allSatisfy(esadecimali.contains), "revisione fissa, non un ramo")
prova(M.pezzi.allSatisfy { $0.sha.count == 64 && $0.sha.allSatisfy(esadecimali.contains) && $0.byte > 0 }, "ogni file ha impronta e misura")
prova(Set(M.pezzi.map(\.nome)).count == M.pezzi.count, "nessun file due volte")
prova(M.pezzi.allSatisfy { !$0.nome.hasPrefix("/") && !$0.nome.contains("..") }, "nessun nome esce dalla cartella")
prova(M.byteTotali == M.pezzi.reduce(0) { $0 + $1.byte } && M.byteTotali > 3_850_000_000 && M.byteTotali < 3_900_000_000, "il totale torna: \(M.byteTotali)")
let nomi = Set(M.pezzi.map(\.nome))
prova(nomi.isSuperset(of: ["LICENSE", "NOTICE.md", "transformer-packed-mflux/config.json", "transformer-packed-mflux/diffusion_pytorch_model.safetensors", "text_encoder-mlx-4bit/config.json", "text_encoder-mlx-4bit/model.safetensors",
                           "text_encoder-mlx-4bit/tokenizer.json", "text_encoder-mlx-4bit/tokenizer_config.json", "vae/config.json", "vae/diffusion_pytorch_model.safetensors", "scheduler/scheduler_config.json"]), "c'e' quello che serve per disegnare, licenza compresa")
prova(M.pezzi.last!.byte == M.pezzi.map(\.byte).max(), "il file piu' grande per ultimo")
prova(M.pezzi.allSatisfy { M.indirizzo($0)?.absoluteString == "https://huggingface.co/\(M.repo)/resolve/\(M.revisione)/\($0.nome)" }, "indirizzi")
prova(M.cartella.path.hasSuffix("ModelloBase/" + M.nomeCartella), "accanto agli altri modelli")

// ripresa
prova(!M.installato(in: c) && M.gia(in: c) == 0, "all'inizio non c'e' niente")
let vae = pezzo("vae/diffusion_pytorch_model.safetensors"), parte = M.provvisorio(vae, in: c)
prova(parte.path.hasSuffix(M.nomeCartella + "/vae/.diffusion_pytorch_model.safetensors.parte"), "il file a meta' sta nella sua sottocartella: \(parte.path)")
prova(Set(M.pezzi.map { M.provvisorio($0, in: c).path }).count == M.pezzi.count, "ogni file a meta' ha il suo posto")
finto(parte, 1000)
prova(M.gia(in: c) == 1000 && !M.presente(vae, in: c), "la meta' conta, ma non e' il file")
finto(parte, vae.byte + 5)
prova(M.gia(in: c) == vae.byte && !M.presente(vae, in: c), "troppo lungo: non conta piu' del file, e non vale")
finto(parte, vae.byte)
prova(!M.presente(vae, in: c), "intero ma non ancora controllato: non vale")
try! fm.removeItem(at: parte)

// il vocabolario c'e' due volte
let v1 = pezzo("text_encoder-mlx-4bit/tokenizer.json"), v2 = pezzo("tokenizer/tokenizer.json")
prova(M.gemello(v2, in: c) == nil, "senza l'altro non si copia")
finto(M.provvisorio(v1, in: c), v1.byte)
prova(M.gemello(v2, in: c) == nil, "da uno non ancora controllato non si copia")
finto(c.appendingPathComponent(v1.nome), v1.byte)
prova(M.gemello(v2, in: c)?.path == c.appendingPathComponent(v1.nome).path && M.gemello(vae, in: c) == nil, "si copia solo quello identico")

// tutto, e poi uno in meno
for p in M.pezzi { finto(c.appendingPathComponent(p.nome), p.byte) }
prova(M.installato(in: c) && M.gia(in: c) == M.byteTotali, "tutti i file: installato")
finto(c.appendingPathComponent(vae.nome), vae.byte - 1)
prova(!M.installato(in: c), "un file corto: non e' installato")
finto(c.appendingPathComponent(vae.nome), vae.byte)

// spazio
prova(M.serve(gia: 0) == M.byteTotali + M.margine && M.serve(gia: M.byteTotali + 9) == M.margine, "quanto serve")
prova(M.postoCheManca(gia: 0, libero: M.byteTotali) != nil && M.postoCheManca(gia: 0, libero: M.byteTotali + M.margine) == nil, "posto giusto giusto")
prova(M.postoCheManca(gia: 3_000_000_000, libero: 1_500_000_000) == nil, "riprendendo serve solo quello che manca")
prova(M.postoCheManca(gia: 0, libero: nil) == nil, "se il telefono non lo dice si prova")
prova(M.avviso(gia: 0, libero: 10_000_000_000) == "Da scaricare: 3,9 GB, una volta sola e col Wi-Fi. Servono 4,4 GB liberi, ne hai 10,0 GB.", "avviso: \(M.avviso(gia: 0, libero: 10_000_000_000))")

// la pulizia, anche quella grande, lo lascia stare: intero e a meta'
func pulitore(_ s: StatoPulizia) -> StorageCleaner { StorageCleaner(documenti: casa.appendingPathComponent("Documents"), supporto: supporto, cache: casa.appendingPathComponent("Library/Caches"), stato: s) }
let voce = "Library/Application Support/ModelloBase/" + M.nomeCartella
let fermo = M.provvisorio(pezzo("transformer-packed-mflux/diffusion_pytorch_model.safetensors"), in: c)
for meta in [false, true] {
    if meta { try! fm.removeItem(at: c.appendingPathComponent("transformer-packed-mflux/diffusion_pytorch_model.safetensors")); finto(fermo, 1000) }
    for grande in [StatoPulizia.Grande.no, .modelli, .tutto] {
        var s = StatoPulizia(databaseLetto: true, modelliApp: [M.nomeCartella: "Modello che disegna"])
        s.grande = grande; s.modelloBuono = true
        let p = pulitore(s)
        prova(p.inventario().first { $0.percorso == voce }?.classe == .necessario, "necessario (\(grande), a meta': \(meta))")
        prova(p.togliAvanzi().tolte.isEmpty && p.togli([voce], confermate: true).tolte.isEmpty, "non si toglie nemmeno confermando (\(grande), a meta': \(meta))")
    }
}
prova(fm.fileExists(atPath: fermo.path) && M.presente(vae, in: c), "i file sono ancora li'")
// chi lo registra davvero: senza questa riga la pulizia dell'aggiornamento lo toglierebbe
if CommandLine.arguments.count > 1 {
    prova((try? String(contentsOfFile: CommandLine.arguments[1] + "/Pulizia.swift", encoding: .utf8))?.contains("s.modelliApp[PittoreModello.nomeCartella]") == true, "Pulizia.swift conosce la cartella")
}

// l'app chiusa per la memoria (Pittore e Scultore3D)
do {
    let s = SegnoChiusura(aperto: "provaAperta", chiusure: "provaChiusure", quando: "provaChiusaIl", cosa: "provavo"), p = UserDefaults.standard, ora = Date()
    func via() { for k in [s.aperto, s.chiusure, s.quando] { p.removeObject(forKey: k) } }; via(); defer { via() }
    func leggero(_ dopo: TimeInterval = 0) -> String { do { return try s.controlla(ora: ora.addingTimeInterval(dopo)) ? "leggero" : "intero" } catch { return error.localizedDescription } }
    struct Tolta: Error {}
    prova(leggero() == "intero" && s.mentre { p.bool(forKey: s.aperto) } && !p.bool(forKey: s.aperto), "il segno c'e' solo mentre calcola")
    do { try s.mentre { throw Tolta() } } catch {}; prova(!p.bool(forKey: s.aperto) && leggero() == "intero", "app di dietro, scheda grafica tolta: mentre aspetta il segno non c'e', e una chiusura li' non conta")
    p.set(true, forKey: s.aperto); prova(leggero() == "leggero" && leggero() == "leggero", "una chiusura: leggeri finche' non riesce, e si conta una volta")
    p.set(true, forKey: s.aperto); prova(leggero().contains("2 volte") && leggero(3600).contains("provavo"), "due di fila: per oggi basta")
    prova(leggero(90_000) == "leggero", "il giorno dopo ci riprova, leggero"); p.set(true, forKey: s.aperto); prova(leggero(90_000).contains("3 volte") && leggero(180_000 + 1000) == "leggero", "un'altra chiusura: un altro giorno")
    s.riuscito(); prova(leggero(90_000) == "intero", "riuscito: si riparte da zero")
    prova(Set([SegnoChiusura.disegno, .scultura].flatMap { [$0.aperto, $0.chiusure, $0.quando] }).count == 6, "disegno e scultura contano ognuno per se'")
}
try? fm.removeItem(at: casa)
print(errori == 0 ? "modello di disegno: tutte e \(fatte) le prove riuscite" : "modello di disegno: \(errori) prove fallite su \(fatte)")
exit(errori == 0 ? 0 : 1)
