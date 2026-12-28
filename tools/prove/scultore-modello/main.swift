// Prove dei modelli che scolpiscono: cosa si scarica, le due reti intercambiabili, il VAE in comune col Pittore, ripresa e spazio, licenze. Senza rete e senza pesi (file vuoti ma lunghi giusti).
//   swiftc -swift-version 5 CanaliAI/Store/{ScaricoModello,PittoreModello,ScultoreModello,StorageCleaner}.swift tools/prove/scultore-modello/main.swift -o /tmp/prova && /tmp/prova CanaliAI/Resources/Licenze-disegno
import Foundation

var errori = 0, fatte = 0
func prova(_ ok: Bool, _ cosa: String) { fatte += 1; if !ok { errori += 1; print("NO  \(cosa)") } }
typealias M = ScultoreModello
let fm = FileManager.default, c = fm.temporaryDirectory.appendingPathComponent("canaliai-scultore-" + UUID().uuidString)
func finto(_ u: URL, _ n: Int64) {
    try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
    fm.createFile(atPath: u.path, contents: nil)
    let h = try! FileHandle(forWritingTo: u); try! h.truncate(atOffset: UInt64(n)); try! h.close()
}
let esadecimali = Set("0123456789abcdef")
for s in M.Scelta.allCases {
    let p = M.elenco(s, conLente: true), corto = M.elenco(s, conLente: false)
    prova(p.allSatisfy { $0.revisione.count == 40 && $0.revisione.allSatisfy(esadecimali.contains) && $0.sha.count == 64 && $0.sha.allSatisfy(esadecimali.contains) && $0.byte > 0 }, "\(s): revisione, impronta e misura di ogni file")
    prova(Set(p.map(\.nome)).count == p.count && p.allSatisfy { !$0.nome.hasPrefix("/") && !$0.nome.contains("..") }, "\(s): nomi diversi, dentro la cartella")
    prova(p.count == (s == .idolTurbo ? 5 : 4) && corto.count == p.count - 1 && !corto.contains(M.lente), "\(s): \(p.count) file")
    prova(p.map(\.byte) == p.map(\.byte).sorted(), "\(s): i piccoli prima")
    let gb = Double(corto.reduce(0) { $0 + $1.byte }) / 1e9
    prova(gb > 2.9 && gb < 3.2, "\(s): \(gb) GB")
    prova(p.allSatisfy { M.indirizzo($0)?.absoluteString == "https://huggingface.co/\($0.repo)/resolve/\($0.revisione)/\($0.nome)" }, "\(s): indirizzi")
}
prova(Set(M.elenco(.idolTurbo, conLente: false).map(\.nome)).isDisjoint(with: M.elenco(.tripoSplat, conLente: false).map(\.nome)), "le due reti possono stare insieme")
prova(M.pezzo(.occhi, .idolTurbo)?.sha == M.pezzo(.occhi, .tripoSplat)?.sha && M.pezzo(.rete, .idolTurbo)?.byte == M.pezzo(.rete, .tripoSplat)?.byte, "stessi occhi, reti della stessa misura")
let v = PittoreModello.pezzi.first { $0.nome == M.lente.nome }
prova(v?.sha == M.lente.sha && v?.byte == M.lente.byte && M.lente.repo == PittoreModello.repo && M.lente.revisione == PittoreModello.revisione, "il VAE e' proprio quello del Pittore")
prova(M.cartella.deletingLastPathComponent() == PittoreModello.cartella.deletingLastPathComponent() && M.cartella != PittoreModello.cartella, "accanto agli altri modelli")
prova(M.scelta == .tripoSplat, "di partenza TripoSplat")
UserDefaults.standard.set("idolTurbo", forKey: M.chiaveScelta); prova(M.scelta == .idolTurbo && M.file(.rete).lastPathComponent == "idol_fp16.safetensors", "si cambia rete")
UserDefaults.standard.set("boh", forKey: M.chiaveScelta); prova(M.scelta == .tripoSplat, "scelta sconosciuta: quella di partenza"); UserDefaults.standard.removeObject(forKey: M.chiaveScelta)

// ripresa (qui il Pittore non c'e', quindi si scarica anche il VAE)
prova(!M.installato(in: c) && M.gia(in: c) == 0 && M.pezzi.contains(M.lente), "all'inizio non c'e' niente, e serve anche il VAE")
let g = M.pezzi.last!, parte = M.provvisorio(g, in: c)
prova(parte.lastPathComponent == ".dino_v3_vit_h.safetensors.parte" && Set(M.pezzi.map { M.provvisorio($0, in: c).path }).count == M.pezzi.count, "ogni file a meta' ha il suo posto")
finto(parte, 1000); prova(M.gia(in: c) == 1000 && !M.presente(g, in: c), "la meta' conta, ma non e' il file")
finto(parte, g.byte); prova(!M.presente(g, in: c), "intero ma non ancora controllato: non vale"); try! fm.removeItem(at: parte)
for p in M.pezzi { finto(c.appendingPathComponent(p.nome), p.byte) }
prova(M.installato(in: c) && M.gia(in: c) == M.byteTotali, "tutti i file: installato")
finto(c.appendingPathComponent(g.nome), g.byte - 1); prova(!M.installato(in: c), "un file corto: non e' installato")
// si cambia rete: gli occhi sono lo stesso file e si riusano, il resto dell'altra e' un avanzo
do {
    let casa = c.appendingPathComponent("cambio/scultore-3d"), p = UserDefaults.standard; defer { p.removeObject(forKey: M.chiaveScelta) }
    let S = "Library/Application Support/", occhi = "clip_vision/dino_v3_vit_h.safetensors", occhiIdol = "clip_vision/dino_v3_vit_h_bf16.safetensors", rete = "diffusion_models/triposplat_fp16.safetensors", forma = "vae/triposplat_vae_decoder_fp16.safetensors"
    for x in M.elenco(.tripoSplat, conLente: true) { finto(casa.appendingPathComponent(x.nome), x.byte) }
    prova(M.avanzi(in: casa).isEmpty && M.byteAvanzi(in: casa) == 0 && M.suDisco(in: casa) == M.gia(in: casa), "una rete sola: niente avanzi")
    p.set("idolTurbo", forKey: M.chiaveScelta)
    let o = M.pezzo(.occhi)!
    prova(M.presente(o, in: casa) && M.dove(o, in: casa)?.path == casa.appendingPathComponent(occhi).path, "cambiata la rete: gli occhi ci sono gia', sotto l'altro nome")
    prova(!M.installato(in: casa) && M.gia(in: casa) == o.byte + M.lente.byte && M.byteTotali - M.gia(in: casa) == 1_434_739_964, "mancano solo i pezzi dell'altra rete: \(M.byteTotali - M.gia(in: casa))")
    prova(Set(M.avanzi(in: casa)) == [rete, forma] && M.byteAvanzi(in: casa) == 1_317_255_436, "avanzi: \(M.avanzi(in: casa))")
    finto(M.provvisorio(M.pezzo(.rete)!, in: casa), 5000); prova(!M.avanzi(in: casa).contains { $0.hasSuffix(".parte") }, "lo scaricamento a meta' della rete scelta non e' un avanzo"); try! fm.removeItem(at: M.provvisorio(M.pezzo(.rete)!, in: casa))
    for x in M.elenco(.idolTurbo, conLente: false) where x != o { finto(casa.appendingPathComponent(x.nome), x.byte) }
    prova(M.installato(in: casa) && M.suDisco(in: casa) == M.gia(in: casa) + M.byteAvanzi(in: casa), "la rete nuova e' pronta senza una seconda copia degli occhi, e il conto dice tutto")
    // la pulizia vera, sui file veri
    let lib = c.appendingPathComponent("pulisci"), base = lib.appendingPathComponent("ModelloBase"); try! fm.createDirectory(at: base, withIntermediateDirectories: true); try! fm.moveItem(at: casa, to: base.appendingPathComponent(M.nomeCartella))
    let qui = base.appendingPathComponent(M.nomeCartella); finto(qui.appendingPathComponent("vae/.triposplat_vae_decoder_fp16.safetensors.parte"), 10)
    func pulisci() -> StorageCleaner.Esito {
        var s = StatoPulizia(); s.modelliApp = [M.nomeCartella: "3D"]; s.superflui = Dictionary(uniqueKeysWithValues: M.avanzi(in: qui).map { (S + "ModelloBase/\(M.nomeCartella)/" + $0, "Rete 3D che non usi") })
        var k = StorageCleaner(documenti: c.appendingPathComponent("doc"), supporto: lib, cache: c.appendingPathComponent("cache"), stato: s); k.adesso = Date().addingTimeInterval(3600)
        return k.togliAvanzi()
    }
    let e = pulisci()
    prova(e.byte == 1_317_255_446 && e.saltate.isEmpty && M.installato(in: qui) && M.avanzi(in: qui).isEmpty && M.suDisco(in: qui) == M.gia(in: qui), "la pulizia toglie l'altra rete e non tocca gli occhi: \(e)")
    prova(pulisci().tolte.isEmpty, "la seconda volta non c'e' piu' niente da togliere")
    // tutti e due i nomi: ne resta uno. A meta' sotto l'altro nome: si continua quello
    finto(qui.appendingPathComponent(occhiIdol), o.byte); prova(M.avanzi(in: qui) == [occhi] && M.dove(o, in: qui)?.lastPathComponent == "dino_v3_vit_h_bf16.safetensors", "due copie degli occhi: una e' un avanzo"); _ = pulisci()
    p.removeObject(forKey: M.chiaveScelta); prova(M.presente(M.pezzo(.occhi)!, in: qui) && !M.avanzi(in: qui).contains(occhiIdol), "tornati a TripoSplat: gli occhi si riusano ancora")
    try! fm.removeItem(at: qui.appendingPathComponent(occhiIdol)); finto(qui.appendingPathComponent("clip_vision/.dino_v3_vit_h_bf16.safetensors.parte"), 777)
    prova(M.misura(M.provvisorio(M.pezzo(.occhi)!, in: qui)) == 777 && M.gia(in: qui) == 777 + M.lente.byte && !M.avanzi(in: qui).contains { $0.contains("clip_vision") }, "occhi a meta' sotto l'altro nome: si riprende da li'")
}
// spazio
prova(M.serve(gia: 0) == M.byteTotali + M.margine && M.serve(gia: M.byteTotali) == M.margine, "spazio che serve")
prova(M.postoCheManca(gia: 0, libero: nil) == nil && M.postoCheManca(gia: 0, libero: M.serve(gia: 0)) == nil && M.postoCheManca(gia: 0, libero: M.serve(gia: 0) - 1) != nil, "si dice quando manca posto")
prova(M.avviso(gia: 0, libero: 9_000_000_000).contains("3,2 GB"), "avviso: \(M.avviso(gia: 0, libero: 9_000_000_000))")
// licenze: DINOv3 va data insieme ai pesi
for (f, t) in [("Licenza-DINOv3-Meta", "DINO Materials"), ("Licenza-TripoSplat-MIT", "Copyright (c) 2026 VAST"), ("Licenza-Idol-Apache-2.0", "Apache License")] {
    prova((try? String(contentsOfFile: CommandLine.arguments[1] + "/\(f).txt", encoding: .utf8))?.contains(t) == true, "licenza \(f)")
}
try? fm.removeItem(at: c)
print(errori == 0 ? "ok: \(fatte) prove" : "\(errori) errori su \(fatte)"); exit(errori == 0 ? 0 : 1)
