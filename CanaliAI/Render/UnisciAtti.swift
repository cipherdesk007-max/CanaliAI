import AVFoundation

/// Mette in fila gli atti in un video solo, senza ricomprimerli: i fotogrammi restano quelli usciti dalle due macchine.
enum UnisciAtti {
    struct Rovinato: LocalizedError { var n: Int; var errorDescription: String? { "l'atto \(n + 1) e' rovinato" } }
    struct Fallito: LocalizedError { var perche: String; var errorDescription: String? { "Il file del video non si e' scritto: \(perche)" } }

    /// Fotogrammi scritti nel file, contati senza decodificarli.
    static func conta(_ u: URL) async -> Int {
        let a = AVURLAsset(url: u)
        guard let t = try? await a.loadTracks(withMediaType: .video).first, let r = try? AVAssetReader(asset: a) else { return 0 }
        let o = AVAssetReaderTrackOutput(track: t, outputSettings: nil)
        guard r.canAdd(o) else { return 0 }
        r.add(o)
        guard r.startReading() else { return 0 }
        var n = 0
        while let b = o.copyNextSampleBuffer() { n += CMSampleBufferGetNumSamples(b) }
        return r.status == .completed ? n : 0
    }

    /// Gli `asset` restano vivi fino alla fine dell'esportazione: una traccia non tiene aperto il suo file, e senza file iOS risponde "-11800 (-12780)".
    static func unisci(_ pezzi: [(url: URL, quadri: Int)], in dest: URL) async throws {
        for (i, p) in pezzi.enumerated() where await conta(p.url) != p.quadri { throw Rovinato(n: i) }
        try? FileManager.default.removeItem(at: dest)
        if pezzi.count == 1 { return try FileManager.default.copyItem(at: pezzi[0].url, to: dest) }   // un atto solo: e' gia' il video
        let comp = AVMutableComposition(), asset = pezzi.map { AVURLAsset(url: $0.url) }
        guard let ct = comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else { throw Fallito(perche: "traccia video") }
        var qui = CMTime.zero
        for (i, p) in pezzi.enumerated() {
            guard let t = try await asset[i].loadTracks(withMediaType: .video).first else { throw Rovinato(n: i) }
            let d = CMTime(value: CMTimeValue(p.quadri), timescale: 30), inizio = try await t.load(.timeRange).start
            try ct.insertTimeRange(CMTimeRange(start: inizio, duration: d), of: t, at: qui)
            qui = qui + d
        }
        guard let e = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough) else { throw Fallito(perche: "unione degli atti") }
        try await e.export(to: dest, as: .mp4)
        withExtendedLifetime(asset) {}
        let tot = pezzi.reduce(0) { $0 + $1.quadri }, n = await conta(dest)
        guard n == tot else { throw Fallito(perche: "il video unito ha \(n) fotogrammi invece di \(tot)") }
    }
}
