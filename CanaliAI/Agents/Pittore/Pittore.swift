/*
 Derivato da flux-2-swift-mlx (https://github.com/VincentGourbin/flux-2-swift-mlx), riscritto e ridotto a quello che serve qui.

 MIT License

 Copyright (c) 2025 Vincent Gourbin

 Permission is hereby granted, free of charge, to any person obtaining a copy
 of this software and associated documentation files (the "Software"), to deal
 in the Software without restriction, including without limitation the rights
 to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 copies of the Software, and to permit persons to whom the Software is
 furnished to do so, subject to the following conditions:

 The above copyright notice and this permission notice shall be included in all
 copies or substantial portions of the Software.

 THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 SOFTWARE.
 */

import Foundation
#if canImport(ImageIO)
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
#endif
#if canImport(MLX)
import MLX
import Tokenizers
#endif

/// L'AI che disegna gli oggetti dei video (Bonsai Image 4B, sul telefono e senza rete). Una fase alla volta, cosi' in memoria non ci sono mai due
/// modelli: 1) si leggono tutte le descrizioni, uno strato alla volta; 2) si disegnano tutte le figure, ancora compresse; 3) si aprono in colori.
/// Il turno e' quello dell'AI: mentre disegna, chat e 3D aspettano.
actor Pittore {
    static let shared = Pittore()

    /// Compilato con l'AI, e il modello c'e' tutto.
    static var pronto: Bool {
        #if canImport(MLX)
        return PittoreModello.installato
        #else
        return false
        #endif
    }

    /// Disegna le descrizioni (in inglese) a `lato` x `alto` (nil = un quadrato): PNG nello stesso ordine. Il seme cresce di uno a ogni figura: stesso elenco e stesso seme, stessi disegni.
    /// `avanza(fatte, tutte)`: quante figure sono finite. Se il lavoro viene fermato lancia CancellationError alla fine del blocco che sta calcolando.
    /// `cosa`: come si chiama nella scritta ("figura 2 di 5"). `basta`: se dopo una lunga attesa il telefono e' ancora caldo se ne fanno solo tante, dalle prime, e lo dice lanciando FermatoDalCaldo con quelle fatte.
    func disegna(_ descrizioni: [String], lato: Int, alto: Int? = nil, seme: UInt64, cosa: String = "disegno", basta: Int = .max, avanza: @Sendable (Int, Int) async -> Void) async throws -> [Data] {
        #if canImport(MLX)
        guard !descrizioni.isEmpty else { return [] }
        guard PittoreModello.installato else { throw LLMError.unavailable("Il modello di disegno non e' ancora sul telefono: si scarica una volta sola da Impostazioni > Intelligenza artificiale.") }
        let leggero = try SegnoChiusura.disegno.controlla()
        if leggero { AppStore.diary("Disegno: l'altra volta l'app si e' chiusa a meta', adesso uso meno memoria") }
        try await RitmoVivo.riposa()   // prima del turno: se intanto scrivi in chat, passi davanti
        try await RitmoVivo.fresco("\(cosa) 1 di \(descrizioni.count)")
        try await MLXEngine.shared.cediSeNonFermato()
        var presa = PresaAI()
        await SchermoAcceso.tieni("disegno")
        do {
            func misura(_ n: Int) -> Int { max(256, min(1024, (n + 16) / 32 * 32)) }
            let foto = try await lavora(descrizioni.map(Self.pulita), misura(lato), misura(alto ?? lato), seme, leggero, cosa, max(1, basta), avanza, &presa)
            await chiudi(&presa)
            SegnoChiusura.disegno.riuscito()
            if foto.count < descrizioni.count { throw FermatoDalCaldo(foto: foto) }
            return foto
        } catch let c as FermatoDalCaldo { throw c } catch {
            await chiudi(&presa)
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            throw Self.spiega(error)
        }
        #else
        throw LLMError.unavailable("Questa versione dell'app e' senza AI: per disegnare serve la versione completa.")
        #endif
    }

    /// Solo lettere, cifre e segni comuni: le descrizioni sono in inglese, e un "<|...|>" scritto per sbaglio diventerebbe un comando.
    static func pulita(_ s: String) -> String {
        let t = s.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).replacingOccurrences(of: "\u{2019}", with: "'")
        let u = String(String.UnicodeScalarView(t.unicodeScalars.map { (32...126).contains($0.value) && $0 != "<" && $0 != ">" ? $0 : " " }))
        return String(u.split(separator: " ").joined(separator: " ").prefix(1500))
    }

    #if canImport(MLX)
    /// MB liberi che servono a ogni fase, per una figura da 512. Misurati su un M1 virtuale con Metal e i pesi veri (picco del processo: testo 290, rete intera 1440, a strati 440,
    /// lente intera 1130, a tasselli 460), piu' un margine: sul telefono non ancora. La lente intera appena si puo': a tasselli i colori escono un po' piu' carichi e non si guadagna tempo.
    enum Serve {
        static let testo: Int64 = 600, reteIntera: Int64 = 1800, reteAStrati: Int64 = 1000, lenteIntera: Int64 = 1500, lenteATasselli: Int64 = 950
    }

    private func chiudi(_ presa: inout PresaAI) async {
        await SchermoAcceso.lascia("disegno")
        await presa.lascia()
    }

    private func lavora(_ frasi: [String], _ largo: Int, _ alto: Int, _ seme: UInt64, _ leggero: Bool, _ cosa: String, _ basta: Int, _ avanza: @Sendable (Int, Int) async -> Void, _ presa: inout PresaAI) async throws -> [Data] {
        let c = PittoreModello.cartella, tutte = frasi.count, colonne = largo / 16, righe = alto / 16, caselle = colonne * righe
        let fermo: () throws -> Void = { try Task.checkCancellation(); try PrimoPiano.controllaAspettando() }
        await avanza(0, tutte)

        // 1. le descrizioni
        let numeri = try await Self.inNumeri(frasi, c)
        try Self.controlla(Serve.testo)
        let letti = try await gpu { try PittoreTesto.leggi(numeri, c.appendingPathComponent("text_encoder-mlx-4bit/model.safetensors"), fermo: fermo) }
        Memory.clearCache()

        // 2. le figure, ancora compresse (32 KB l'una)
        let fileRete = c.appendingPathComponent("transformer-packed-mflux/diffusion_pytorch_model.safetensors")
        var rete: PittoreRete?, compresse: [MLXArray] = [], durata = 0.0
        for i in 0..<tutte {
            try await presa.respira(dopo: durata, dove: "\(cosa) \(i + 1) di \(tutte)") { rete = nil }
            // ancora caldo dopo una lunga attesa: solo le prime, che sono quelle che contano di piu'. Il resto lo dice chi ha chiesto i disegni
            if i >= basta, RitmoVivo.soloIlMeglio { break }
            let partenza = Date()
            // se iOS toglie la scheda grafica a meta' si rifa' solo questa figura, coi pesi ricaricati
            let z = try await gpu { () -> MLXArray in
                do {
                    if rete == nil {
                        let grande = Int64(caselle) * 300 / 1024     // oltre i 512 punti serve piu' spazio per i conti
                        try Self.controlla(Serve.reteAStrati + max(0, grande - 300))
                        let liberi = Livelli.liberiOra / MiB
                        rete = try PittoreRete(fileRete, testi: letti, caselle: caselle,
                                               interi: !leggero && (liberi <= 0 || liberi >= Serve.reteIntera + max(0, grande - 300)), fermo: fermo)
                    }
                    return try rete!.disegna(i, alto: righe, largo: colonne, seme: seme &+ UInt64(i), fermo: fermo)
                } catch { rete = nil; Memory.clearCache(); throw error }
            }
            compresse.append(z)
            durata = Date().timeIntervalSince(partenza)
            if i + 1 < tutte { await avanza(i + 1, tutte) }
        }
        rete = nil
        Memory.clearCache()

        // 3. i colori
        try await presa.respira(dopo: durata, dove: "i colori") {}
        try Self.controlla(Serve.lenteATasselli)
        let foto = try await gpu { () -> [Data] in
            let liberi = Livelli.liberiOra / MiB, intera = !leggero && (liberi <= 0 || liberi >= Serve.lenteIntera * Int64(largo * alto) / 262_144)
            let lente = try PittoreLente(c.appendingPathComponent("vae/diffusion_pytorch_model.safetensors"))
            return try compresse.map { try Self.png(lente.colori($0, tassello: intera ? nil : 32, fermo: fermo), largo, alto) }
        }
        await avanza(foto.count, tutte)
        return foto
    }

    /// Le parole in numeri, col vocabolario che sta accanto al modello.
    private static func inNumeri(_ frasi: [String], _ c: URL) async throws -> [[Int]] {
        let t = try await AutoTokenizer.from(modelFolder: c.appendingPathComponent("tokenizer", isDirectory: true))
        return try frasi.map { f in
            guard !f.isEmpty else { throw PittoreErrore.testo }
            return t.encode(text: PittoreTesto.modulo(f), addSpecialTokens: false)
        }
    }

    /// Ci si ferma prima che iOS chiuda l'app.
    private static func controlla(_ mb: Int64) throws { try MLXEngine.controllaMemoria(Double(mb) / 1024) }

    /// Un pezzo sulla scheda grafica, col segno solo mentre calcola (SegnoChiusura.swift).
    private func gpu<T>(_ lavoro: () throws -> T) async throws -> T { try await LavoroGPU.rifai(.modello) { try SegnoChiusura.disegno.mentre(lavoro) } }

    private static func png(_ rgb: [UInt8], _ largo: Int, _ alto: Int) throws -> Data {
        #if canImport(ImageIO)
        let dati = NSMutableData()
        if rgb.count == largo * alto * 3, let colori = CGColorSpace(name: CGColorSpace.sRGB), let fonte = CGDataProvider(data: Data(rgb) as CFData),
           let img = CGImage(width: largo, height: alto, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: largo * 3, space: colori,
                             bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: fonte, decode: nil, shouldInterpolate: false, intent: .defaultIntent),
           let file = CGImageDestinationCreateWithData(dati as CFMutableData, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(file, img, nil)
            if CGImageDestinationFinalize(file) { return dati as Data }
        }
        #endif
        throw LLMError.badResponse("il disegno non si e' potuto salvare")
    }

    private static func spiega(_ e: Error) -> Error {
        if e is LLMError || e is PittoreErrore || e is PrimoPiano.Negata || PrimoPiano.colpa(e) { return e }
        AppStore.diary("Disegno: errore \(e)")
        return LLMError.unavailable("L'AI che disegna si e' fermata per un errore (\(String(e.localizedDescription.prefix(160)))). Riprova; se succede ancora, chiudi e riapri l'app.")
    }
    #endif
}
