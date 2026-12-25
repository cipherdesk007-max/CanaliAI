import Foundation
// Solo per le prove della chat: tools/prove/link usa quelli veri.
/// I lavori su YouTube hanno le loro prove (tools/prove/link): qui non si mettono in mezzo.
@MainActor final class LavoriStore { static let shared = LavoriStore(); static let azione = "lavoro_yt"
    nonisolated static func soloInfo(_ t: String) -> Bool { false }; func inAttesa(_ c: UUID) -> UUID? { nil }; func annullaDallaChat(_ c: UUID) {}
    func collega(_ c: ChatStore, _ s: AppStore) {}; func prendi(_ t: String, store: AppStore) async -> Bool { false }; func esegui(valore: String, store: AppStore) async {}
    var daFile: [String] = []; func proponiDaFile(_ m: [ChatMedia], detto: String, descrizione: String, _ store: AppStore) { daFile.append(detto) } }
extension AppStore {
    var team: AgentTeam { AgentTeam(engine: engine) { [weak self] a, m in await MainActor.run { self?.log(a, m) } } }
}
