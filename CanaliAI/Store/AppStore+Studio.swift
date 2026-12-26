import UIKit

/// L'app vera attorno a Studio.swift e Visti.swift: la cartella di ogni video e i fotogrammi guardati.
extension AppStore {
    /// Testo, fatti, scene e dove sono i file grandi (che restano al loro posto, una copia sola).
    func nelloStudio(_ p: VideoProject) {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        let haVideo = videoURL(p).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        Studio.vivo.scrivi(.init(id: p.id, titolo: p.youtubeTitle, testo: p.shots.map(\.narration),
                                 fatti: (p.fonti ?? []).map { ($0.titolo, $0.sito, $0.url, $0.licenza) }, scene: try? e.encode(p.shots),
                                 video: haVideo ? p.videoFile.map { "Videos/\($0)" } : nil, copertina: p.thumbnailFile.map { "Videos/\($0)" },
                                 immagini: p.shots.flatMap { $0.media ?? [] }, voce: haVideo ? "dentro al video finito" : ""))
    }
    func studioInizia(_ p: VideoProject) {
        Studio.vivo.togliFotogrammi(p.id)
        Studio.vivo.prepara(p.id, titolo: p.youtubeTitle)
        nelloStudio(p)
    }

    /// Un fotogramma ogni tanto, piccolo: l'immagine esiste gia' (serve al video), qui si riduce e si scrive.
    func tieni(_ img: UIImage, _ t: Double, _ foto: inout FotogrammiDelVideo, _ p: VideoProject, _ scheda: UUID) {
        guard let n = foto.vuole(t), let c = Studio.vivo.cartella(p.id), img.size.width > 0 else { return }
        let k = 220 / img.size.width
        guard let d = (img.preparingThumbnail(of: CGSize(width: 220, height: img.size.height * k)) ?? img).jpegData(compressionQuality: 0.6),
              (try? d.write(to: c.appendingPathComponent("fotogrammi/" + n), options: .atomic)) != nil else { return }
        foto.tieni(n, t: t)
        ChatStore.shared.vede(scheda, conPercorso(foto.visti, p.id))
    }
    func mostraFotogrammi(_ foto: inout FotogrammiDelVideo, _ note: [String], _ p: VideoProject, _ scheda: UUID) {
        let (v, via) = foto.conclude(note)
        if let c = Studio.vivo.cartella(p.id) { for n in via { try? FileManager.default.removeItem(at: c.appendingPathComponent("fotogrammi/" + n)) } }
        ChatStore.shared.vede(scheda, conPercorso(v, p.id))
        if !v.isEmpty { log("Controllo immagini", FotogrammiDelVideo.riassunto(v)) }
    }
    private func conPercorso(_ v: [FotogrammaVisto], _ id: UUID) -> [FotogrammaVisto] {
        v.compactMap { f in Studio.vivo.percorso(id, fotogramma: f.file).map { var g = f; g.file = $0; return g } }
    }
}
