import Foundation
import MLX
// Quello che nell'app sta attorno al motore, ridotto al minimo. Qui si misura anche: il motore chiama controllaMemoria all'inizio di ogni fase.
enum LLMError: LocalizedError {
    case unavailable(String), badResponse(String)
    var errorDescription: String? { switch self { case .unavailable(let s), .badResponse(let s): s } }
}
let MiB: Int64 = 1_048_576
enum Livelli { nonisolated(unsafe) static var liberiOra: Int64 = 0 }     // 0 = non si sa: il motore va al meglio
@MainActor final class AppStore { nonisolated static func diary(_ s: String) { print("DIARIO", s) } }
enum RitmoVivo {
    static func riposa() async throws {}; static func pronto() async throws {}; static func lavorato(da: Date, modello: String? = nil) {}
    static var impedimento: String? { nil }
}
actor MLXEngine {
    static let shared = MLXEngine()
    static func controllaMemoria(_ gb: Double) throws { try Misura.controlla(gb) }
    func cediSeNonFermato() async throws { try Task.checkCancellation() }
    func fine3D() {}
}
/// Secondi e memoria di ogni fase. `processo` e' la memoria che conta iOS per chiudere un'app (phys_footprint), campionata ogni 20 ms.
enum Misura {
    nonisolated(unsafe) private static var nome: String?, da = Date(), alto: UInt64 = 0
    private static let l = NSLock()
    static func impronta() -> UInt64 {
        var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let ok = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        return ok == KERN_SUCCESS ? i.phys_footprint : 0
    }
    static func avvia() { Thread.detachNewThread { while true { let x = impronta(); l.withLock { alto = max(alto, x) }; Thread.sleep(forTimeInterval: 0.02) } } }
    nonisolated(unsafe) static var conFoto = false, manca: Double? = nil
    struct Poca: LocalizedError { var errorDescription: String? { "memoria finta: non basta" } }
    static func controlla(_ gb: Double) throws {
        let che = gb < 0.6 ? "testo" : gb < 0.94 ? "lente" : nome == "testo" && conFoto ? "impronta" : "rete"
        fase(che)
        if let manca, che == "impronta", gb > manca { throw Poca() }
    }
    static func fase(_ n: String?) {
        if let nome { print(String(format: "FASE %@ %.2f s, picco MLX %d MB, resta attiva %d MB, picco processo %d MB", nome, Date().timeIntervalSince(da), Memory.peakMemory >> 20, Memory.activeMemory >> 20, l.withLock { alto } >> 20)) }
        nome = n; da = Date(); Memory.peakMemory = 0; l.withLock { alto = 0 }
    }
}
