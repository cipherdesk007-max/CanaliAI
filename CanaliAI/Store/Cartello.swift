import Foundation

/// La scritta `busy` dell'app per i lavori che possono girare insieme ad altri (caricamenti, copertine di un video arrivato dal Mac).
/// Regola: si scrive solo se il posto e' libero o la scritta e' gia' nostra, e si toglie solo la nostra. Cosi' nessuno rimette
/// il testo di un lavoro gia' finito e l'app non resta "occupata" per sempre.
@MainActor
final class Cartello {
    private let store: AppStore
    private var mio: String?
    /// `mio`: il testo che c'e' gia' e appartiene a chi chiama (il rendering, che alla fine lo toglie da solo).
    init(_ store: AppStore, mio: String? = nil) { self.store = store; self.mio = mio }

    /// La scritta che si vede adesso e' la nostra.
    var nostro: Bool { mio != nil && store.busy == mio }

    @discardableResult
    func scrivi(_ testo: String) -> Bool {
        guard store.busy == nil || nostro else { return false }
        store.busy = testo
        mio = testo
        return true
    }
    func togli() {
        if nostro { store.busy = nil }
        mio = nil
    }
}
