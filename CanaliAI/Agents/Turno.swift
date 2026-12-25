import Foundation

/// La fila per usare il chip: un lavoro alla volta (AI oppure 3D), in ordine di arrivo. Chi aspetta e viene fermato esce
/// subito dalla fila: prima restava li' fino alla fine del video, e la chat sembrava bloccata.
/// L'idea (chi aspetta ha uno stato, protetto da un lucchetto, e si sveglia una volta sola) viene da groue/Semaphore (MIT).
final class Turno: @unchecked Sendable {
    private final class Attesa: @unchecked Sendable {   // tutto sotto il lucchetto
        enum Stato { case nuova, inFila(CheckedContinuation<Bool, Never>), annullata, finita }
        var stato = Stato.nuova
    }
    private let lucchetto = NSLock()
    private var preso = false
    private var fila: [Attesa] = []

    var occupato: Bool { lucchetto.withLock { preso } }
    var inFila: Int { lucchetto.withLock { fila.count } }

    /// Aspetta il turno. Se il lavoro viene fermato mentre aspetta, lancia CancellationError e il turno non e' suo.
    func entra() async throws {
        try Task.checkCancellation()
        let a = Attesa()
        let mio = await withTaskCancellationHandler {
            await withCheckedContinuation { metti(a, $0) }
        } onCancel: { annulla(a) }
        guard mio else { throw CancellationError() }
    }

    /// Aspetta il turno anche se il lavoro e' stato fermato: per chi deve comunque chiamare `esci()`.
    func entraSempre() async {
        _ = await withCheckedContinuation { metti(Attesa(), $0) }
    }

    /// Il turno passa direttamente al prossimo. false = non c'era nessuno, adesso e' libero.
    @discardableResult func esci() -> Bool {
        let c = lucchetto.withLock { () -> CheckedContinuation<Bool, Never>? in
            guard !fila.isEmpty else { preso = false; return nil }
            let a = fila.removeFirst()
            defer { a.stato = .finita }
            if case .inFila(let c) = a.stato { return c }
            return nil
        }
        c?.resume(returning: true)
        return c != nil
    }

    private func metti(_ a: Attesa, _ c: CheckedContinuation<Bool, Never>) {
        // nil = resta in fila
        let subito = lucchetto.withLock { () -> Bool? in
            if case .annullata = a.stato { return false }
            if !preso { preso = true; a.stato = .finita; return true }
            a.stato = .inFila(c)
            fila.append(a)
            return nil
        }
        if let subito { c.resume(returning: subito) }
    }

    private func annulla(_ a: Attesa) {
        let c = lucchetto.withLock { () -> CheckedContinuation<Bool, Never>? in
            switch a.stato {
            case .nuova: a.stato = .annullata; return nil
            case .inFila(let c):
                a.stato = .annullata
                fila.removeAll { $0 === a }
                return c
            case .annullata, .finita: return nil
            }
        }
        c?.resume(returning: false)
    }
}
