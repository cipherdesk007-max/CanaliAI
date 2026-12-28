// Prove dei modelli che scolpiscono: cosa si scarica, le due reti intercambiabili, il VAE in comune col Pittore, ripresa e spazio, licenze. Senza rete e senza pesi (file vuoti ma lunghi giusti).
//   swiftc -swift-version 5 CanaliAI/Store/{PittoreModello,ScultoreModello,StorageCleaner}.swift tools/prove/scultore-modello/main.swift -o /tmp/prova && /tmp/prova CanaliAI/Resources/Licenze-disegno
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
prova(M.scelta == .idolTurbo, "di partenza Idol Turbo")
UserDefaults.standard.set("tripoSplat", forKey: M.chiaveScelta); prova(M.scelta == .tripoSplat && M.file(.rete).lastPathComponent == "triposplat_fp16.safetensors", "si cambia rete")
UserDefaults.standard.set("boh", forKey: M.chiaveScelta); prova(M.scelta == .idolTurbo, "scelta sconosciuta: quella di partenza"); UserDefaults.standard.removeObject(forKey: M.chiaveScelta)

// ripresa (qui il Pittore non c'e', quindi si scarica anche il VAE)
prova(!M.installato(in: c) && M.gia(in: c) == 0 && M.pezzi.contains(M.lente), "all'inizio non c'e' niente, e serve anche il VAE")
let g = M.pezzi.last!, parte = M.provvisorio(g, in: c)
prova(parte.lastPathComponent == ".dino_v3_vit_h_bf16.safetensors.parte" && Set(M.pezzi.map { M.provvisorio($0, in: c).path }).count == M.pezzi.count, "ogni file a meta' ha il suo posto")
finto(parte, 1000); prova(M.gia(in: c) == 1000 && !M.presente(g, in: c), "la meta' conta, ma non e' il file")
finto(parte, g.byte); prova(!M.presente(g, in: c), "intero ma non ancora controllato: non vale"); try! fm.removeItem(at: parte)
for p in M.pezzi { finto(c.appendingPathComponent(p.nome), p.byte) }
prova(M.installato(in: c) && M.gia(in: c) == M.byteTotali, "tutti i file: installato")
finto(c.appendingPathComponent(g.nome), g.byte - 1); prova(!M.installato(in: c), "un file corto: non e' installato")
// spazio
prova(M.serve(gia: 0) == M.byteTotali + M.margine && M.serve(gia: M.byteTotali) == M.margine, "spazio che serve")
prova(M.postoCheManca(gia: 0, libero: nil) == nil && M.postoCheManca(gia: 0, libero: M.serve(gia: 0)) == nil && M.postoCheManca(gia: 0, libero: M.serve(gia: 0) - 1) != nil, "si dice quando manca posto")
prova(M.avviso(gia: 0, libero: 9_000_000_000).contains("3,3 GB"), "avviso: \(M.avviso(gia: 0, libero: 9_000_000_000))")
// licenze: DINOv3 va data insieme ai pesi
for (f, t) in [("Licenza-DINOv3-Meta", "DINO Materials"), ("Licenza-TripoSplat-MIT", "Copyright (c) 2026 VAST"), ("Licenza-Idol-Apache-2.0", "Apache License")] {
    prova((try? String(contentsOfFile: CommandLine.arguments[1] + "/\(f).txt", encoding: .utf8))?.contains(t) == true, "licenza \(f)")
}
try? fm.removeItem(at: c)
print(errori == 0 ? "ok: \(fatte) prove" : "\(errori) errori su \(fatte)"); exit(errori == 0 ? 0 : 1)
