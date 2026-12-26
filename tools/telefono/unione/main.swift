// Unione degli atti con il vero UnisciAtti.swift dentro il simulatore: il modo di prima e quello nuovo, atti del telefono e uno come quelli del Mac.
import AVFoundation
import CoreVideo

func atto(_ u: URL, _ n: Int, _ seme: Int) async throws {
    try? FileManager.default.removeItem(at: u)
    let w = try AVAssetWriter(outputURL: u, fileType: .mp4)
    let i = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 1080, AVVideoHeightKey: 1920,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 12_000_000, AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                                          AVVideoExpectedSourceFrameRateKey: 30, AVVideoAllowFrameReorderingKey: false] as [String: Any]])
    let a = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: i, sourcePixelBufferAttributes: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 1080, kCVPixelBufferHeightKey as String: 1920])
    w.add(i); guard w.startWriting() else { throw w.error! }
    w.startSession(atSourceTime: .zero)
    for f in 0..<n {
        while !i.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 3_000_000) }
        var b: CVPixelBuffer?; CVPixelBufferPoolCreatePixelBuffer(nil, a.pixelBufferPool!, &b)
        CVPixelBufferLockBaseAddress(b!, [])
        memset(CVPixelBufferGetBaseAddress(b!)!, Int32((f * 7 + seme) % 255), CVPixelBufferGetBytesPerRow(b!) * 1920)
        CVPixelBufferUnlockBaseAddress(b!, [])
        guard a.append(b!, withPresentationTime: CMTime(value: CMTimeValue(f), timescale: 30)) else { throw w.error! }
    }
    i.markAsFinished(); await w.finishWriting()
    if w.status != .completed { throw w.error! }
}
/// Il modo di prima: il file si chiude appena presa la traccia.
func comePrima(_ p: [(url: URL, quadri: Int)], in dest: URL) async throws {
    try? FileManager.default.removeItem(at: dest)
    let c = AVMutableComposition(), ct = c.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!
    var qui = CMTime.zero
    for x in p {
        let t = try await AVURLAsset(url: x.url).loadTracks(withMediaType: .video).first!
        let d = CMTime(value: CMTimeValue(x.quadri), timescale: 30), s = try await t.load(.timeRange).start
        try ct.insertTimeRange(CMTimeRange(start: s, duration: d), of: t, at: qui); qui = qui + d
    }
    try await AVAssetExportSession(asset: c, presetName: AVAssetExportPresetPassthrough)!.export(to: dest, as: .mp4)
}
/// Ogni fotogramma si deve anche poter guardare, non solo contare.
func decodifica(_ u: URL) async throws -> Int {
    let a = AVURLAsset(url: u), t = try await a.loadTracks(withMediaType: .video).first!, r = try AVAssetReader(asset: a)
    let o = AVAssetReaderTrackOutput(track: t, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
    r.add(o); r.startReading(); var n = 0
    while let b = o.copyNextSampleBuffer() { if CMSampleBufferGetImageBuffer(b) != nil { n += 1 } }
    return r.status == .completed ? n : -1
}
var male = 0
func prova(_ nome: String, conta: Bool = true, _ f: () async throws -> String) async {
    do { print("OK   \(nome): \(try await f())") } catch { print("\(conta ? "NO  " : "nota") \(nome): \(error as NSError)"); if conta { male += 1 } }
}
let d = FileManager.default.temporaryDirectory.appendingPathComponent("unione"); try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
let mac = URL(fileURLWithPath: CommandLine.arguments[1]), a = d.appendingPathComponent("a.mp4"), b = d.appendingPathComponent("b.mp4"), out = d.appendingPathComponent("out.mp4")
try await atto(a, 60, 0); try await atto(b, 45, 90)
let casi: [(String, [(url: URL, quadri: Int)])] = [("un atto", [(a, 60)]), ("due del telefono", [(a, 60), (b, 45)]), ("telefono e Mac", [(a, 60), (mac, 30), (b, 45)]), ("Mac e telefono", [(mac, 30), (a, 60)])]
for (nome, p) in casi {
    await prova("prima, \(nome)", conta: false) { try await comePrima(p, in: out); return "\(await UnisciAtti.conta(out)) fotogrammi" }
    for g in 1...3 {
        await prova("nuovo \(g), \(nome)") {
            try await UnisciAtti.unisci(p, in: out)
            let n = try await decodifica(out), tot = p.reduce(0) { $0 + $1.quadri }
            guard n == tot else { throw UnisciAtti.Fallito(perche: "si guardano \(n) fotogrammi su \(tot)") }
            return "\(n) fotogrammi"
        }
    }
}
print(male == 0 ? "UNIONE: TUTTO OK" : "UNIONE: \(male) prove fallite"); exit(male == 0 ? 0 : 1)
