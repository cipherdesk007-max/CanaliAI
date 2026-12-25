import Foundation

extension VideoProject {
    /// Salva dall'Editor solo quello che si e' cambiato li' (`base` = com'era quando l'Editor l'ha letto): il resto puo' essere
    /// stato corretto intanto altrove (anteprima prima di pubblicare, rendering, autopilota) e non si riscrive con la copia vecchia.
    mutating func unisci(_ mio: VideoProject, base: VideoProject) {
        func se<T: Equatable>(_ k: WritableKeyPath<VideoProject, T>) { if mio[keyPath: k] != base[keyPath: k] { self[keyPath: k] = mio[keyPath: k] } }
        se(\.topic); se(\.youtubeTitle); se(\.description); se(\.tags); se(\.shots); se(\.palette); se(\.format); se(\.seed); se(\.publishAt)
        se(\.look); se(\.lookVariant); se(\.mood); se(\.brandPalette); se(\.lookReasons)
    }
}
