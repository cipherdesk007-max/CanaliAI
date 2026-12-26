import Foundation
// Pezzi dell'app che qui non servono davvero.
struct ChatMedia { var id = UUID(); var video: Bool; var anteprima: String; var fotogrammi: [String] }
enum MediaFiles { static func url(_ p: String) -> URL { URL(fileURLWithPath: p) } }
enum AppStore { static func diary(_ s: String) {} }
enum Conversazione { static let generale = UUID() }
enum ContestoChat { @TaskLocal static var conversazione: UUID? }
