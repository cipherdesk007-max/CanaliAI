// Guarda il video fatto dal telefono simulato, sul Mac di GitHub e fuori dall'app: swift tools/telefono/controlla.swift video.mp4 uscita
import AppKit
import AVFoundation

let dove = URL(fileURLWithPath: CommandLine.arguments[1]), uscita = URL(fileURLWithPath: CommandLine.arguments[2])
let davanti = CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : ""       // "spiegato" = lo Short del giro nuovo

func riga(_ ok: Bool, _ nome: String, _ testo: String) {
    let r = "\(ok ? "OK" : "NO")\t\(davanti.isEmpty ? "" : "Spiegato: ")\(nome)\t\(testo)\t0\n"
    print(r, terminator: "")
    let u = uscita.appendingPathComponent("esiti.tsv")
    if let h = try? FileHandle(forWritingTo: u) { h.seekToEndOfFile(); h.write(Data(r.utf8)); try? h.close() } else { try? Data(r.utf8).write(to: u) }
}

/// Volume medio in dB di tutto l'audio (0 = massimo).
func volume(_ asset: AVURLAsset, _ traccia: AVAssetTrack) throws -> Double {
    let lettore = try AVAssetReader(asset: asset)
    let out = AVAssetReaderTrackOutput(track: traccia, outputSettings: [
        AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
        AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
    ])
    lettore.add(out)
    guard lettore.startReading() else { return -200 }
    var somma = 0.0, n = 0
    while let b = out.copyNextSampleBuffer() {
        guard let blocco = CMSampleBufferGetDataBuffer(b) else { continue }
        let byte = CMBlockBufferGetDataLength(blocco)
        var dati = [Int16](repeating: 0, count: byte / 2)
        CMBlockBufferCopyDataBytes(blocco, atOffset: 0, dataLength: dati.count * 2, destination: &dati)
        for x in dati { let v = Double(x) / 32_768; somma += v * v }
        n += dati.count
    }
    return n == 0 ? -200 : 10 * log10(max(1e-20, somma / Double(n)))
}

/// Il fotogramma in piccolo e in grigio, per le misure.
func grigi(_ cg: CGImage) -> [Double] {
    let w = 54, h = 96
    var px = [UInt8](repeating: 0, count: w * h)
    px.withUnsafeMutableBytes { p in
        let c = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        c?.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    }
    return px.map(Double.init)
}

do {
    let asset = AVURLAsset(url: dove)
    let durata = try await asset.load(.duration).seconds
    riga(durata >= (davanti.isEmpty ? 3 : 15) && durata <= (davanti.isEmpty ? 30 : 55), "Durata", String(format: "%.1f secondi", durata))

    if let v = try await asset.loadTracks(withMediaType: .video).first {
        let misura = try await v.load(.naturalSize), fps = try await v.load(.nominalFrameRate)
        riga(misura.width == 1080 && misura.height == 1920 && abs(fps - 30) < 1, "Risoluzione",
             String(format: "%.0fx%.0f a %.0f fotogrammi al secondo", misura.width, misura.height, fps))
    } else { riga(false, "Risoluzione", "nessuna traccia video") }

    if let a = try await asset.loadTracks(withMediaType: .audio).first {
        let db = try volume(asset, a)
        riga(db > -40, "Audio", String(format: "volume medio %.0f dB (muto sarebbe sotto -60)", db))
    } else { riga(false, "Audio", "nessuna traccia audio") }

    let foto = AVAssetImageGenerator(asset: asset)
    foto.requestedTimeToleranceBefore = .zero
    foto.requestedTimeToleranceAfter = .zero
    var tutti: [[Double]] = []
    for i in 0..<6 {
        let t = CMTime(seconds: durata * (Double(i) + 0.5) / 6, preferredTimescale: 600)
        let cg = try await foto.image(at: t).image
        tutti.append(grigi(cg))
        try NSBitmapImageRep(cgImage: cg).representation(using: .jpeg, properties: [.compressionFactor: 0.8])?
            .write(to: uscita.appendingPathComponent("\(davanti)fotogramma-\(i + 1).jpg"))
    }
    // a piccoli passi: in una riga sola il compilatore non riesce a capire i tipi in tempo
    func media(_ v: [Double]) -> Double { v.isEmpty ? 0 : v.reduce(0.0, +) / Double(v.count) }
    func scarto(_ v: [Double]) -> Double {
        let m = media(v)
        let q: [Double] = v.map { (x: Double) -> Double in (x - m) * (x - m) }
        return media(q).squareRoot()
    }
    func distanza(_ a: [Double], _ b: [Double]) -> Double {
        var d = 0.0
        for i in 0..<min(a.count, b.count) { d += abs(a[i] - b[i]) }
        return d / Double(max(1, a.count))
    }
    let luce: [Double] = tutti.map(media)
    let contrasto: [Double] = tutti.map(scarto)
    var salto: [Double] = []
    for i in 1..<tutti.count { salto.append(distanza(tutti[i - 1], tutti[i])) }
    let numeri: ([Double]) -> String = { $0.map { String(format: "%.0f", $0) }.joined(separator: " ") }
    riga(luce.allSatisfy { $0 > 5 } && contrasto.allSatisfy { $0 > 4 }, "Fotogrammi non neri", "luce \(numeri(luce)), contrasto \(numeri(contrasto)) (su 255)")
    riga(salto.allSatisfy { $0 > 0.5 }, "Fotogrammi diversi", "differenza tra uno e l'altro: " + salto.map { String(format: "%.1f", $0) }.joined(separator: " "))
} catch { riga(false, "Lettura del video", "\(error)") }
