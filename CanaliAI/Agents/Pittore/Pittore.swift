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

/// Una foto da guardare mentre si disegna: la cosa vera, com'e' fatta. Si vede solo la cosa: attorno, dove la sagoma e' scura, c'e' il fondo del disegno. Non finisce nel video.
struct PittoreFoto: Sendable {
    var immagine: Data
    /// Grigia, stesse proporzioni della foto: chiaro = la cosa. nil = la foto intera.
    var maschera: Data? = nil
    /// Quanto e' chiaro il fondo: lo stesso che si chiede al disegno (bianco, o grigio per le cose bianche).
    var fondo: UInt8 = 255
    /// Lato in punti. MISURATO: vedi PittoreRete.disegna.
    static let lato = 384
}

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

    /// Disegna le descrizioni (in inglese) a `lato` x `lato`: PNG nello stesso ordine. Il seme cresce di uno a ogni figura: stesso elenco e stesso seme, stessi disegni.
    /// `avanza(fatte, tutte)`: quante figure sono finite. Se il lavoro viene fermato lancia CancellationError alla fine del blocco che sta calcolando.
    /// `foto`: una per descrizione, nil = si disegna solo dalle parole. Una foto che non si legge, o per cui non basta la memoria, si salta: il disegno viene lo stesso.
    func disegna(_ descrizioni: [String], foto: [PittoreFoto?] = [], latoFoto: Int = PittoreFoto.lato, lato: Int, seme: UInt64, avanza: @Sendable (Int, Int) async -> Void) async throws -> [Data] {
        #if canImport(MLX)
        guard !descrizioni.isEmpty else { return [] }
        guard PittoreModello.installato else { throw LLMError.unavailable("Il modello di disegno non e' ancora sul telefono: si scarica una volta sola da Impostazioni > Intelligenza artificiale.") }
        let leggero = try SegnoChiusura.disegno.controlla()
        if leggero { AppStore.diary("Disegno: l'altra volta l'app si e' chiusa a meta', adesso uso meno memoria") }
        try await RitmoVivo.riposa()   // prima del turno: se intanto scrivi in chat, passi davanti
        try await RitmoVivo.pronto()
        try await MLXEngine.shared.cediSeNonFermato()
        var presa = PresaAI()
        await SchermoAcceso.tieni("disegno")
        do {
            let figure = try await lavora(descrizioni.map(Self.pulita), foto, latoFoto, max(256, min(1024, (lato + 16) / 32 * 32)), seme, leggero, avanza, &presa)
            await chiudi(&presa)
            SegnoChiusura.disegno.riuscito()
            return figure
        } catch {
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
        /// Con una foto da guardare: comprimerla, e quanto serve in piu' alla rete.
        static let impronta: Int64 = 900, reteConFoto: Int64 = 200
    }

    private func chiudi(_ presa: inout PresaAI) async {
        await SchermoAcceso.lascia("disegno")
        await presa.lascia()
    }

    private func lavora(_ frasi: [String], _ foto: [PittoreFoto?], _ latoFoto: Int, _ lato: Int, _ seme: UInt64, _ leggero: Bool, _ avanza: @Sendable (Int, Int) async -> Void, _ presa: inout PresaAI) async throws -> [Data] {
        let c = PittoreModello.cartella, tutte = frasi.count, caselle = lato / 16
        let fermo: () throws -> Void = { try Task.checkCancellation(); try PrimoPiano.controllaAspettando() }
        await avanza(0, tutte)

        // 1. le descrizioni
        let numeri = try await Self.inNumeri(frasi, c)
        try Self.controlla(Serve.testo)
        let letti = try await gpu { try PittoreTesto.leggi(numeri, c.appendingPathComponent("text_encoder-mlx-4bit/model.safetensors"), fermo: fermo) }
        Memory.clearCache()

        // le foto da guardare: la meta' che comprime si apre da sola, prima della rete, e si butta
        let guardate = foto.contains { $0 != nil } ? try await impronte(foto, latoFoto, c, fermo) : [:]
        let piu = guardate.isEmpty ? 0 : Serve.reteConFoto * Int64(latoFoto * latoFoto) / 147_456

        // 2. le figure, ancora compresse (32 KB l'una)
        let fileRete = c.appendingPathComponent("transformer-packed-mflux/diffusion_pytorch_model.safetensors")
        var rete: PittoreRete?, compresse: [MLXArray] = []
        for i in 0..<tutte {
            if RitmoVivo.impedimento != nil {   // troppo caldo o batteria a terra: si lascia il posto agli altri e si riprende dopo
                rete = nil
                await presa.lascia()
                try await RitmoVivo.pronto()
                try await presa.riprendi()
            }
            // se iOS toglie la scheda grafica a meta' si rifa' solo questa figura, coi pesi ricaricati
            let z = try await gpu { () -> MLXArray in
                do {
                    if rete == nil {
                        let grande = Int64(caselle * caselle) / 1024 * 300     // oltre i 512 punti serve piu' spazio per i conti
                        try Self.controlla(Serve.reteAStrati + piu + max(0, grande - 300))
                        let liberi = Livelli.liberiOra / MiB
                        rete = try PittoreRete(fileRete, testi: letti, caselle: caselle * caselle,
                                               interi: !leggero && (liberi <= 0 || liberi >= Serve.reteIntera + piu + max(0, grande - 300)), fermo: fermo)
                    }
                    return try rete!.disegna(i, alto: caselle, largo: caselle, seme: seme &+ UInt64(i), riferimenti: guardate[i].map { [$0] } ?? [], fermo: fermo)
                } catch { rete = nil; Memory.clearCache(); throw error }
            }
            compresse.append(z)
            if i + 1 < tutte { await avanza(i + 1, tutte) }
        }
        rete = nil
        Memory.clearCache()

        // 3. i colori
        try Self.controlla(Serve.lenteATasselli)
        let foto = try await gpu { () -> [Data] in
            let liberi = Livelli.liberiOra / MiB, intera = !leggero && (liberi <= 0 || liberi >= Serve.lenteIntera * Int64(lato * lato) / 262_144)
            let lente = try PittoreLente(c.appendingPathComponent("vae/diffusion_pytorch_model.safetensors"))
            return try compresse.map { try Self.png(lente.colori($0, tassello: intera ? nil : 32, fermo: fermo), lato) }
        }
        await avanza(tutte, tutte)
        return foto
    }

    /// Le foto compresse, per numero di figura. Qui non si ferma il lavoro per una foto: se la memoria non basta, o una non si legge, quella figura si disegna dalle parole.
    private func impronte(_ foto: [PittoreFoto?], _ latoFoto: Int, _ c: URL, _ fermo: () throws -> Void) async throws -> [Int: MLXArray] {
        let punti = foto.enumerated().compactMap { i, f in f.flatMap { Self.riquadro($0, latoFoto) }.map { (i, $0) } }
        guard !punti.isEmpty else { return [:] }
        defer { Memory.clearCache() }
        do {
            try Self.controlla(max(Serve.impronta, Serve.reteAStrati + Serve.reteConFoto))
            return try await gpu {
                let occhio = try PittoreLente.Impronta(c.appendingPathComponent("vae/diffusion_pytorch_model.safetensors"))
                return try Dictionary(uniqueKeysWithValues: punti.map { ($0.0, try occhio.comprimi($0.1, lato: latoFoto, fermo: fermo)) })
            }
        } catch {
            if error is CancellationError || error is PrimoPiano.Negata || PrimoPiano.colpa(error) || Task.isCancelled { throw error }
            AppStore.diary("Disegno: senza foto da guardare (\(error.localizedDescription))"); return [:]
        }
    }

    /// La foto in un quadrato sul fondo del disegno, intera e con un po' di margine: RGB, una riga dopo l'altra.
    static func riquadro(_ f: PittoreFoto, _ lato: Int) -> [UInt8]? {
        #if canImport(ImageIO)
        func apri(_ d: Data) -> CGImage? { CGImageSourceCreateWithData(d as CFData, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: lato * 2] as CFDictionary) } }
        guard let i = apri(f.immagine), let sRGB = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let k = 0.94 * Double(lato) / Double(max(i.width, i.height)), w = Double(i.width) * k, h = Double(i.height) * k
        let r = CGRect(x: (Double(lato) - w) / 2, y: (Double(lato) - h) / 2, width: w, height: h)
        func punti(_ i: CGImage, _ spazio: CGColorSpace, _ canali: Int, _ info: CGImageAlphaInfo, _ fondo: UInt8) -> [UInt8]? {
            var b = [UInt8](repeating: fondo, count: lato * lato * canali)
            let ok = b.withUnsafeMutableBytes { p -> Bool in
                guard let x = CGContext(data: p.baseAddress, width: lato, height: lato, bitsPerComponent: 8, bytesPerRow: lato * canali, space: spazio, bitmapInfo: info.rawValue) else { return false }
                x.interpolationQuality = .high
                x.draw(i, in: r); return true
            }
            return ok ? b : nil
        }
        guard let rgb = punti(i, sRGB, 4, .noneSkipLast, f.fondo) else { return nil }
        var m: [UInt8]?
        if let d = f.maschera { guard let s = apri(d), let g = punti(s, CGColorSpaceCreateDeviceGray(), 1, .none, 0) else { return nil }; m = g }
        var fuori = [UInt8](); fuori.reserveCapacity(lato * lato * 3)
        for n in 0..<(lato * lato) { let a = Int(m?[n] ?? 255); for q in 0..<3 { fuori.append(UInt8((Int(rgb[n * 4 + q]) * a + Int(f.fondo) * (255 - a) + 127) / 255)) } }
        return fuori
        #else
        return nil
        #endif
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

    private static func png(_ rgb: [UInt8], _ lato: Int) throws -> Data {
        #if canImport(ImageIO)
        let dati = NSMutableData()
        if rgb.count == lato * lato * 3, let colori = CGColorSpace(name: CGColorSpace.sRGB), let fonte = CGDataProvider(data: Data(rgb) as CFData),
           let img = CGImage(width: lato, height: lato, bitsPerComponent: 8, bitsPerPixel: 24, bytesPerRow: lato * 3, space: colori,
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
