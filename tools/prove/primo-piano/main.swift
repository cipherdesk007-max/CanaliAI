import Foundation
// swiftc CanaliAI/Store/{PrimoPiano,PermessoGPU}.swift tools/prove/primo-piano/main.swift -o /tmp/pp && /tmp/pp
struct Finto: LocalizedError { var errorDescription: String? }
var male = 0
func prova(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "NO  ", n); if !ok { male += 1 } }
let vero = "MLX Error: [METAL] Command buffer execution failed: Insufficient Permission (to submit GPU work from background) (00000006:kIOGPUCommandBufferCallbackErrorBackgroundExecutionNotPermitted)"
prova("riconosce l'errore vero", PrimoPiano.colpa(Finto(errorDescription: vero)))
prova("riconosce l'app dietro", PrimoPiano.colpa(PrimoPiano.AppDietro()))
prova("la memoria finita e' un'altra cosa", !PrimoPiano.colpa(Finto(errorDescription: "[METAL] Command buffer execution failed: Insufficient Memory (00000008:kIOGPUCommandBufferCallbackErrorOutOfMemory)")))
let prima = PrimoPiano.uscite
PrimoPiano.segna(davanti: false); PrimoPiano.segna(davanti: false)
prova("un'uscita sola", PrimoPiano.uscite == prima + 1)
prova("dietro si ferma", (try? PrimoPiano.controlla()) == nil)
Task { try? await Task.sleep(nanoseconds: 500_000_000); PrimoPiano.segna(davanti: true) }
let t = Date()
try await PrimoPiano.aspetta()
prova("aspetta il ritorno", Date().timeIntervalSince(t) > 0.4 && PrimoPiano.davanti)
PrimoPiano.segna(davanti: false)
let f = Task { try await PrimoPiano.aspetta() }
f.cancel()
prova("si puo' fermare mentre aspetta", await f.result.map { false }.flatMapError { .success($0 is CancellationError) as Result<Bool, Never> }.get())
await SchermoAcceso.tieni("a"); await SchermoAcceso.tieni("a"); await SchermoAcceso.imposta("app", true); await SchermoAcceso.imposta("app", true); await SchermoAcceso.lascia("a")
prova("chi finisce prima non spegne lo schermo", await SchermoAcceso.acceso)
await SchermoAcceso.lascia("a"); await SchermoAcceso.imposta("app", false); await SchermoAcceso.lascia("a")
prova("alla fine si puo' spegnere", await !SchermoAcceso.acceso)
exit(male == 0 ? 0 : 1)
