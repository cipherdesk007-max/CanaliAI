// AdapterStore vero, con l'adattatore vecchio in tutti gli stati in cui un aggiornamento lo puo' trovare.
import Foundation

struct AppStore { static func diary(_ s: String) {} }
enum Livelli {
    static func nostro(_ t: ModelTier) -> Bool { false }
    static func pesi(per a: Adapter) -> URL? { nil }
    static var attuale: ModelTier { .q2b }
    static func scaricato(_ t: ModelTier) -> Bool { false }
    static func pesi(_ t: ModelTier) -> URL { AdapterStore.dir }
}

var errori = 0
func prova(_ ok: Bool, _ cosa: String) { if !ok { errori += 1 }; print(ok ? "ok" : "NO", cosa) }
let fm = FileManager.default, u = UserDefaults.standard
precondition(AdapterStore.dir.path.contains("prova-adattatori"), "solo in una casa finta: \(AdapterStore.dir.path)")

/// Un file di pesi con un'intestazione valida; `serie`: misura e segno di quello che stava dentro l'app.
func pesi(serie: Bool = false) -> Data {
    let testa = Data(#"{"x.lora_a":{"dtype":"U8","shape":[2,2],"data_offsets":[0,4]}}"#.utf8)
    var d = withUnsafeBytes(of: UInt64(testa.count).littleEndian) { Data($0) } + testa + Data([1, 2, 3, 4])
    if serie { d.append(Data(count: AdattatoreVecchio.misura - d.count)); d.replaceSubrange(16_000_000..<16_000_016, with: AdattatoreVecchio.segno) }
    return d
}
@discardableResult func metti(_ nome: String, _ scheda: String?, serie: Bool = false, config: Bool = true, pesati: Bool = true, in base: URL = AdapterStore.dir) -> URL {
    let d = base.appendingPathComponent(nome, isDirectory: true)
    try! fm.createDirectory(at: d, withIntermediateDirectories: true)
    if config { try! Data("{}".utf8).write(to: d.appendingPathComponent(AdapterStore.configFile)) }
    if pesati { try! pesi(serie: serie).write(to: d.appendingPathComponent(AdapterStore.pesiFile)) }
    if let scheda { try! Data(scheda.utf8).write(to: d.appendingPathComponent("canaliai.json")) }
    return d
}
let base = #""base":"mlx-community/Qwen3.5-2B-4bit""#

// assente
prova(AdapterStore.tutti().isEmpty && AdapterStore.daUsare() == nil && !AdapterStore.ceNeUnoVecchio, "cartella che non c'e': modello base")
AdapterStore.controlloAvvio()

// acceso, in prova, col suo errore ancora scritto
metti("canaliai-20261224-101010", "{\"id\":\"1111222233334444\",\"iniziale\":false,\(base)}")
u.set("1111222233334444|20261224-101010", forKey: "adattatoreBuono"); u.set("1111222233334444|20261224-101010", forKey: "adattatoreInProva")
u.set(["1111222233334444|20261224-101010": 1], forKey: "adattatoreCadute"); u.set("Il modello addestrato non funziona", forKey: "adattatoreErrore")
prova(AdapterStore.tutti().isEmpty && AdapterStore.daUsare(per: .q2b) == nil && AdapterStore.byte(per: .q2b) == 0 && AdapterStore.ceNeUnoVecchio, "acceso: non si usa piu'")
AdapterStore.controlloAvvio()
prova(AdapterStore.errore == nil && AdapterStore.esclusi.isEmpty && u.string(forKey: "adattatoreInProva") == nil, "il suo avviso di guasto sparisce")

// a meta'
metti(".canaliai-20261225-101010-usb", nil, config: false)
metti("canaliai-20261225-111111", "{\"id\":\"ffc7e9fb23ac55f2\"}", pesati: false)
metti("canaliai-20261225-121212", nil, pesati: false)
prova(AdapterStore.tutti().isEmpty && AdapterStore.daUsare() == nil, "copie a meta': modello base")
metti("canaliai-20261225-131313", nil, serie: true)
metti("canaliai-20261225-141414", "{\"id\":", serie: true)
prova(AdapterStore.tutti().isEmpty, "pesi di serie senza scheda o con la scheda rotta: riconosciuti lo stesso")
let sciolti = metti("sciolti", nil, serie: true, in: fm.temporaryDirectory.appendingPathComponent(UUID().uuidString))
do { _ = try AdapterStore.importa(cartella: sciolti, nome: "mio"); prova(false, "importati a mano: rifiutati") } catch { prova("\(error.localizedDescription)".contains("esempi non tuoi"), "importati a mano: rifiutati") }

// quelli dell'utente
metti("canaliai-20261226-090000", "{\"id\":\"5555666677778888\",\"origine\":\"utente\",\"esempi\":25,\(base)}")
metti("a-mano", nil)
prova(Set(AdapterStore.tutti().map(\.nome)) == ["canaliai-20261226-090000", "a-mano"], "quelli dell'utente ci sono: \(AdapterStore.tutti().map(\.nome))")
prova(AdapterStore.daUsare()?.nome == "canaliai-20261226-090000" || AdapterStore.daUsare()?.nome == "a-mano", "e si usano")
AdapterStore.escludi(AdapterStore.tutti().first { $0.nome == "canaliai-20261226-090000" }!, motivo: "misure sbagliate")
AdapterStore.controlloAvvio()
prova(AdapterStore.errore != nil && AdapterStore.daUsare()?.nome == "a-mano", "un guasto vero resta scritto")

print(errori == 0 ? "Prove degli adattatori: tutte passate" : "Prove degli adattatori: \(errori) sbagliate")
exit(errori == 0 ? 0 : 1)
