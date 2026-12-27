import Foundation

/// Solo nella prova sul telefono simulato: ogni secondo il filo principale scrive l'ora. Se smette, l'app e' bloccata e la prova lo vede.
@MainActor
enum Battito {
    #if PROVA_TELEFONO
    private static var orologio: Timer?
    static func parti() {
        guard orologio == nil else { return }
        let u = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("battito.txt")
        let t = Timer(timeInterval: 1, repeats: true) { _ in try? "\(Date().timeIntervalSince1970)".write(to: u, atomically: true, encoding: .utf8) }
        RunLoop.main.add(t, forMode: .common)
        orologio = t
    }
    #else
    static func parti() {}
    #endif
}
