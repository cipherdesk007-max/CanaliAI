import Foundation

/// Il modello che disegna gli oggetti dei video: Bonsai Image 4B ternario di Prism ML (Apache 2.0), 3,9 GB dal nostro progetto
/// (Specchio.swift) o, se non risponde, da Hugging Face.
/// Qui c'e' cosa serve; dove sta, cosa manca e chi scarica: ScaricoModello.swift.
/// Revisione fissa e SHA-256 di ogni file, anche dei piccoli. Le sottocartelle sono le stesse del progetto originale.
enum PittoreModello: ModelloDaScaricare {
    static let repo = "prism-ml/bonsai-image-ternary-4B-mlx-2bit"
    static let revisione = "2c24c81b934a658ba5590cf39088ba929985b4a8"

    /// I file piccoli prima: se manca la rete o lo spazio ce ne si accorge subito. Fuori README, disegni e i vocabolari vecchi (vocab, merges):
    /// c'e' gia' tutto in tokenizer.json.
    static let pezzi: [Pezzo] = [
        Pezzo(nome: "LICENSE", byte: 10_174, sha: "69849221bfb90053de2134ef5e6d540287b4b98062326492f1f96f5da685524b"),
        Pezzo(nome: "NOTICE.md", byte: 623, sha: "bbefa4a26b836efc040c1a0f155a425d1d833eae1b2534ffc414b1eada3cd922"),
        Pezzo(nome: "model_index.json", byte: 81, sha: "ecb4735e37691a8733f62957fd6c548f841af40624905bb24fa639756153c8a1"),
        Pezzo(nome: "scheduler/scheduler_config.json", byte: 486, sha: "067afb012cef64553a763447d1efd93daeffcc0123ca7e25b09f8de20b90762e"),
        Pezzo(nome: "transformer-packed-mflux/config.json", byte: 619, sha: "14c6d8314d28cc027ce636d52dfb98cecc11b65c1455bd51b394a971f4b7b49e"),
        Pezzo(nome: "transformer-packed-mflux/quantization_config.json", byte: 5_054, sha: "6a792a07051e534b177aefaac5222796ec13bbdd1a597a2b08695b4c6c75fec7"),
        Pezzo(nome: "vae/config.json", byte: 821, sha: "0d6dfb69ae95a5e2ac9836284bbb63d8b38ce67b25ba2dff380752b2a10ab948"),
        Pezzo(nome: "text_encoder-mlx-4bit/config.json", byte: 937, sha: "b5efdcf3b0035a3638e7228dad4d85f5c4a23f156eb7cdb0b44c8366a5d34d9b"),
        Pezzo(nome: "text_encoder-mlx-4bit/model.safetensors.index.json", byte: 63_924, sha: "f7825defe5865d179c3b593173d37056be5f202dcb7153985cf74e75ecf1628b"),
        Pezzo(nome: "text_encoder-mlx-4bit/added_tokens.json", byte: 707, sha: "c0284b582e14987fbd3d5a2cb2bd139084371ed9acbae488829a1c900833c680"),
        Pezzo(nome: "text_encoder-mlx-4bit/special_tokens_map.json", byte: 613, sha: "76862e765266b85aa9459767e33cbaf13970f327a0e88d1c65846c2ddd3a1ecd"),
        Pezzo(nome: "text_encoder-mlx-4bit/tokenizer_config.json", byte: 9_706, sha: "253153d0738ceb4c668d2eff957714dd2bea0b56de772a9fdccd96cbf517e6a0"),
        Pezzo(nome: "text_encoder-mlx-4bit/tokenizer.json", byte: 11_422_654, sha: "aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4"),
        Pezzo(nome: "tokenizer/added_tokens.json", byte: 707, sha: "c0284b582e14987fbd3d5a2cb2bd139084371ed9acbae488829a1c900833c680"),
        Pezzo(nome: "tokenizer/special_tokens_map.json", byte: 613, sha: "76862e765266b85aa9459767e33cbaf13970f327a0e88d1c65846c2ddd3a1ecd"),
        Pezzo(nome: "tokenizer/tokenizer_config.json", byte: 5_404, sha: "443bfa629eb16387a12edbf92a76f6a6f10b2af3b53d87ba1550adfcf45f7fa0"),
        Pezzo(nome: "tokenizer/chat_template.jinja", byte: 4_168, sha: "a55ee1b1660128b7098723e0abcd92caa0788061051c62d51cbe87d9cf1974d8"),
        Pezzo(nome: "tokenizer/tokenizer.json", byte: 11_422_654, sha: "aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4"),
        Pezzo(nome: "vae/diffusion_pytorch_model.safetensors", byte: 168_120_878, sha: "ca70d2202afe6415bdbcb8793ba8cd99fd159cfe6192381504d6c4d3036e0f04"),
        Pezzo(nome: "transformer-packed-mflux/diffusion_pytorch_model.safetensors", byte: 1_425_271_472, sha: "b21737bdf02690b7d662907781c4dc8b8bf22a2c98b823b1ca3336f48371a84f"),
        Pezzo(nome: "text_encoder-mlx-4bit/model.safetensors", byte: 2_263_022_529, sha: "e240c0bdc0ebb0681bf0da0f98d9719fd6ebe269a3633f81542c13e81345651d"),
    ]

    /// Accanto agli altri modelli: fuori da Documents e, quando si scarica, fuori dal backup di iCloud. La pulizia la conosce per nome.
    static let nomeCartella = "bonsai-image-ternary-4B-mlx-2bit"
    static var cartella: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ModelloBase", isDirectory: true).appendingPathComponent(nomeCartella, isDirectory: true)
    }

    /// Un file identico gia' controllato (il vocabolario c'e' due volte): si copia invece di riscaricarlo.
    static func gemello(_ p: Pezzo, in c: URL) -> URL? {
        pezzi.first { $0.nome != p.nome && $0.sha == p.sha && presente($0, in: c) }.map { c.appendingPathComponent($0.nome) }
    }
}

#if canImport(UIKit)
@MainActor
enum ScaricoPittore { static let shared = ScaricoModello(PittoreModello.self, nome: "Modello di disegno", chiave: "modelloDisegno") }
#endif
