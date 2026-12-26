import Foundation

extension VideoProject {
    /// Salva dalla scheda Video solo quello che si e' cambiato li' (`base` = com'era quando l'Editor l'ha letto): il resto puo' essere
    /// stato corretto intanto altrove (anteprima prima di pubblicare, rendering, autopilota) e non si riscrive con la copia vecchia.
    mutating func unisci(_ mio: VideoProject, base: VideoProject) {
        func se<T: Equatable>(_ k: WritableKeyPath<VideoProject, T>) { if mio[keyPath: k] != base[keyPath: k] { self[keyPath: k] = mio[keyPath: k] } }
        se(\.topic); se(\.youtubeTitle); se(\.description); se(\.tags); se(\.shots); se(\.palette); se(\.format); se(\.seed); se(\.publishAt)
        se(\.look); se(\.lookVariant); se(\.mood); se(\.brandPalette); se(\.lookReasons)
    }

    static let copioneCambiato = "Il copione o l'aspetto e' cambiato mentre facevo il video: il file e' quello di prima, va rifatto."

    /// Quello che finisce nel file del video, senza i tempi della voce (li mette il rendering).
    private var girato: [AnyHashable] {
        let s = shots.map { x -> Shot in var y = x; y.duration = 0; y.speech = 0; y.wordTimes = nil; return y }
        return [s, format, seed, look, lookVariant, mood, palette]
    }
    /// Fine del rendering di `fatto`, cominciato quando il video era `inizio`: si prende solo quello che il rendering produce,
    /// il resto puo' essere stato cambiato intanto. Se e' cambiato quello che si vede o si sente, il video e' da rifare e non e' pronto.
    mutating func finito(_ fatto: VideoProject, da inizio: VideoProject) {
        status = fatto.status; lastError = fatto.lastError
        guard fatto.status == .rendered else { return }
        videoFile = fatto.videoFile; thumbnailFile = fatto.thumbnailFile; audioSignature = fatto.audioSignature; cartella = fatto.cartella ?? cartella
        copertina = fatto.copertina
        if traduzioni == inizio.traduzioni { traduzioni = fatto.traduzioni }
        guard girato == inizio.girato else { status = .draft; lastError = Self.copioneCambiato; return }
        shots = fatto.shots
        if isLong { description = RuleBook.withChapters(self) }
    }
}
