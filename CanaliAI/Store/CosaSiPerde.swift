import Foundation

/// Le parole della domanda prima di cancellare: che cosa va via, coi numeri.
extension AppStore {
    /// "3 video, di cui 1 non ancora pubblicato...": quello che va via togliendo un canale.
    func cosaSiPerde(canale c: Channel) -> String {
        let v = projects.filter { $0.channelId == c.id }, fuori = v.filter { $0.youtubeVideoId == nil }.count
        return "Si perdono " + (v.isEmpty ? "" : (v.count == 1 ? "1 video" : "\(v.count) video") + " con copione e scheda" + (fuori > 0 ? " (\(fuori) non ancora su YouTube)" : "") + ", ")
            + "il piano, le istruzioni e " + (c.isConnected ? "l'accesso a Google di questo canale." : "le impostazioni di questo canale.") + " Il canale e i video su YouTube restano. Non si puo' annullare."
    }
    func cosaSiPerde(video p: VideoProject) -> String {
        "\"\(p.youtubeTitle.isEmpty ? p.topic : p.youtubeTitle)\": vanno via copione, scheda" + (p.videoFile == nil ? "." : " e il file del video.") + (p.youtubeVideoId == nil ? "" : " Su YouTube resta.") + " Non si puo' annullare."
    }
}
