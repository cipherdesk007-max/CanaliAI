import Foundation

/// I modelli che scolpiscono: da un'immagine ritagliata a un oggetto 3D. Circa 3 GB, dal nostro progetto (Specchio.swift) o, se non risponde, da Hugging Face.
/// Le due reti sono intercambiabili (stessi nomi, stesse misure: contati sulle intestazioni): TripoSplat, 20 calcoli a oggetto, o Idol Turbo, 5.
/// Qui c'e' cosa serve e dove sta; cosa manca e chi scarica: ScaricoModello.swift. Revisione fissa e SHA-256 di ogni file.
/// Licenze (testi interi in Resources/Licenze-disegno): DINOv3 e' di Meta con la sua licenza, uso commerciale permesso; Idol Apache 2.0; TripoSplat MIT; il VAE di FLUX.2 klein Apache 2.0.
enum ScultoreModello: ModelloDaScaricare {
    enum Scelta: String, CaseIterable, Sendable { case idolTurbo, tripoSplat }
    enum Ruolo: CaseIterable, Sendable { case occhi, lente, rete, correzioni, forma }

    static let chiaveScelta = "sculturaRete"
    static var scelta: Scelta { UserDefaults.standard.string(forKey: chiaveScelta).flatMap(Scelta.init) ?? .tripoSplat }   // e' quello visto girare: motore, cuore e ape belli da ogni lato. Idol Turbo si prova prima di metterlo qui

    private static let idol = ("Comfy-Org/Idol", "e907d8dca6c465735eaf4ce9b3a3c2c6401d5705"), turbo = ("speridlabs/idol-turbo", "45cdd41f1f4d6d70496daa7d619f57ad79307a37"), tripo = ("VAST-AI/TripoSplat", "56a96e603204ec410c4da60c13ea4fa09a2169a9")
    private static func pezzo(_ r: (String, String), _ nome: String, _ byte: Int64, _ sha: String) -> Pezzo { Pezzo(nome: nome, repo: r.0, revisione: r.1, byte: byte, sha: sha) }

    /// Il VAE e' lo stesso file del Pittore, che ne usa l'altra meta': se c'e' gia' non si scarica.
    static let lente = Pezzo(nome: "vae/diffusion_pytorch_model.safetensors", repo: PittoreModello.repo, revisione: PittoreModello.revisione, byte: 168_120_878, sha: "ca70d2202afe6415bdbcb8793ba8cd99fd159cfe6192381504d6c4d3036e0f04")

    static func pezzo(_ r: Ruolo, _ s: Scelta = scelta) -> Pezzo? {
        switch (r, s) {
        case (.lente, _): lente
        case (.occhi, .idolTurbo): pezzo(idol, "clip_vision/dino_v3_vit_h_bf16.safetensors", 1_681_247_696, "a29ef35101a16966972a0d50732a6f3a608ff7cfffb2afa9bbe9007cb842cc53")
        case (.occhi, .tripoSplat): pezzo(tripo, "clip_vision/dino_v3_vit_h.safetensors", 1_681_247_696, "a29ef35101a16966972a0d50732a6f3a608ff7cfffb2afa9bbe9007cb842cc53")
        case (.rete, .idolTurbo): pezzo(idol, "diffusion_models/idol_fp16.safetensors", 741_106_994, "9abf6a99fc6bdad701901b12de8fe1b256f02cae4948f7489d25d86b11b52a93")
        case (.rete, .tripoSplat): pezzo(tripo, "diffusion_models/triposplat_fp16.safetensors", 741_106_994, "c870b97ac1d6bc9177608a5ec625e19ef9f3c5019aa68f64b0fb7803abcd6d20")
        case (.correzioni, .idolTurbo): pezzo(turbo, "idol_turbo_lora.safetensors", 117_484_528, "2e4b089211c5d79354f8b67d512f9b436248ac072cea171f56d393a248f7bf66")
        case (.correzioni, .tripoSplat): nil
        case (.forma, .idolTurbo): pezzo(idol, "vae/idol_decoder_fp16.safetensors", 576_148_442, "6a146a1e6b2653f74422f7ea835eb8715c547c7de8fc4545051f15c247ae54a9")
        case (.forma, .tripoSplat): pezzo(tripo, "vae/triposplat_vae_decoder_fp16.safetensors", 576_148_442, "ed0d0c3d43b599e326845d0ec70f3cf77be9a55e2d97627ac3b34d2830763cc8")
        }
    }
    /// Quello che deve stare nella nostra cartella: i piccoli prima, cosi' se manca la rete o lo spazio ce ne si accorge subito.
    static var pezzi: [Pezzo] { elenco(scelta, conLente: !lenteDelPittore) }
    static func elenco(_ s: Scelta, conLente: Bool) -> [Pezzo] { Ruolo.allCases.filter { conLente || $0 != .lente }.compactMap { pezzo($0, s) }.sorted { $0.byte < $1.byte } }
    private static var lenteDelPittore: Bool { misura(PittoreModello.cartella.appendingPathComponent(lente.nome)) == lente.byte }

    /// Accanto agli altri modelli: fuori da Documents e, quando si scarica, fuori dal backup di iCloud. La pulizia la conosce per nome.
    static let nomeCartella = "scultore-3d"
    static var cartella: URL { PittoreModello.cartella.deletingLastPathComponent().appendingPathComponent(nomeCartella, isDirectory: true) }

    /// Da dove si legge: chiamare solo se `installato`.
    static func file(_ r: Ruolo) -> URL { r == .lente && lenteDelPittore ? PittoreModello.cartella.appendingPathComponent(lente.nome) : pezzo(r).map { p in dove(p, in: cartella) ?? cartella.appendingPathComponent(p.nome) } ?? cartella }

    /// Tutti i pezzi delle due reti, ognuno col suo nome.
    static var tutti: [Pezzo] { Scelta.allCases.flatMap { elenco($0, conLente: true) }.reduce(into: []) { a, p in if !a.contains(where: { $0.nome == p.nome }) { a.append(p) } } }
    /// I nomi sotto cui puo' stare questo pezzo, il suo per primo: gli occhi sono lo stesso file per le due reti, con due nomi. Si usa quello che c'e', senza riscaricarlo ne' copiarlo.
    private static func nomi(_ p: Pezzo) -> [String] { [p.nome] + tutti.filter { $0.sha == p.sha && $0.nome != p.nome }.map(\.nome) }
    /// nil = non c'e'.
    static func dove(_ p: Pezzo, in c: URL) -> URL? { nomi(p).lazy.map { c.appendingPathComponent($0) }.first { misura($0) == p.byte } }
    /// Quello che resta della rete non scelta, anche a meta': fino a 1,4 GB (coi doppioni 3). La pulizia lo toglie. I percorsi partono da questa cartella.
    static func avanzi(in c: URL = cartella) -> [String] {
        let servono = Set(pezzi.flatMap { p in [(dove(p, in: c) ?? c.appendingPathComponent(p.nome)).path, provvisorio(p, in: c).path] })
        return tutti.filter { $0 != lente }.flatMap { p -> [(String, URL)] in
            let u = c.appendingPathComponent(p.nome), m = aMeta(p.nome, in: c)
            return [(p.nome, u), ((p.nome as NSString).deletingLastPathComponent + "/" + m.lastPathComponent, m)]
        }.filter { misura($0.1) >= 0 && !servono.contains($0.1.path) }.map { $0.0.hasPrefix("/") ? String($0.0.dropFirst()) : $0.0 }
    }
    /// Quanto occupano gli avanzi, e quanto tutta la cartella: e' quello che si libera eliminando.
    static func byteAvanzi(in c: URL) -> Int64 { avanzi(in: c).reduce(0) { $0 + max(0, misura(c.appendingPathComponent($1))) } }
    static func suDisco(in c: URL) -> Int64 { tutti.flatMap { [c.appendingPathComponent($0.nome), aMeta($0.nome, in: c)] }.reduce(0) { $0 + max(0, misura($1)) } }
    /// Dove si scrive finche' non e' controllato: "vae/.nome.parte".
    static func provvisorio(_ p: Pezzo, in c: URL) -> URL {
        // cominciato sotto l'altro nome: si continua quello
        nomi(p).lazy.map { aMeta($0, in: c) }.first { misura($0) > 0 } ?? aMeta(p.nome, in: c)
    }
}

#if canImport(UIKit)
@MainActor
enum ScaricoScultore { static let shared = ScaricoModello(ScultoreModello.self, nome: "Modello che scolpisce", chiave: "modelloScultura") }
#endif
