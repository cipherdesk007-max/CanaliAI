import Combine
import Foundation
import SwiftUI

/// Il quaderno delle regole dell'agente, sul disco. Quello vero e' Documents/canaliai-regole-mie.json; con il Mac si scambia
/// Documents/canaliai-regole.json (training/pc/dati.py): {"v": 2, "testo": "...", "regole": ["..."], "vietate": ["..."], "voci": [...]}.
/// "testo" e "regole" sono le generali accese, come li leggono i programmi del Mac piu' vecchi; "voci" e' tutto, e si unisce
/// nei due versi: per ogni regola vale la modifica piu' recente e nessuna si perde.
///
/// `RuledEngine` mette le regole in ogni domanda al modello: gli agenti non devono fare niente.
@MainActor
final class RulesStore: ObservableObject {
    static let shared = RulesStore()
    @Published private(set) var libro = LibroRegole()

    nonisolated static let mio = "canaliai-regole-mie.json", colMac = "canaliai-regole.json"
    nonisolated static var cartella: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    private struct FileMac: Codable {
        var v = 2
        var testo: String? = nil, regole: [String]? = nil
        /// Accese ma contro le protezioni: il Mac non le deve insegnare al modello.
        var vietate: [String]? = nil
        var voci: [VoceFile]? = nil
    }
    /// In lettura una voce che non si capisce si salta.
    private struct VoceFile: Codable {
        var r: Regola?
        init(_ r: Regola) { self.r = r }
        init(from d: Decoder) throws { r = try? Regola(from: d) }
        func encode(to e: Encoder) throws { try r?.encode(to: e) }
    }
    /// Il file del Mac com'era l'ultima volta: se e' uguale non c'e' niente da unire.
    private var visto: Data?
    /// I canali collegati, per ritrovare le regole di uno collegato di nuovo.
    var canali: () -> [(id: String, nome: String)] = { [] }

    private init() { avvia() }

    /// Legge dal disco e collega le regole a chi scrive i video. Si puo' richiamare (copia di riserva rimessa a posto).
    func avvia() {
        let f = Self.cartella.appendingPathComponent(Self.mio)
        if let d = try? Data(contentsOf: f) {
            if let l = try? JSONDecoder().decode(LibroRegole.self, from: d) { libro = l } else { Aggiornamento.rovinato(Self.mio) }
        }
        visto = nil
        RegoleVive.collega()
        RegoleVive.fonte = { Self.copia.vive($0) }
        Self.copia.metti(libro)
        unisciColMac()
        // istruzioni e correzioni del canale: stesso libro, stesse protezioni
        Regolino.libro = .init(scrivi: { t, c in
            if let v = SicurezzaRegole.vieta(t) { return .no(v) }
            return MainActor.assumeIsolated {
                let k = c.id.uuidString, s = RulesStore.shared
                if s.libro.righe(k).contains(where: { $0.attiva && LibroRegole.chiave($0.testo) == LibroRegole.chiave(t) }) { return .cera }
                return s.cambia { $0.aggiungi(t, canale: k, nome: c.title) } == nil ? .cera : .nuova
            }
        }, togli: { t, c in
            MainActor.assumeIsolated {
                let s = RulesStore.shared
                let via = s.libro.righe(c.id.uuidString).filter { LibroRegole.chiave($0.testo) == LibroRegole.chiave(t) }.map(\.id)
                if !via.isEmpty { s.cambia { $0.togli(via) } }
            }
        })
    }
    /// La copia rimessa dopo un guaio non cancella le regole scritte nel frattempo: si uniscono.
    func riprendiDallaCopia() {
        let ora = libro
        avvia()
        cambia { $0.unisci(ora.voci); if $0.passi.isEmpty { $0.passi = ora.passi } }
    }

    /// Ogni cambio passa di qui.
    @discardableResult
    func cambia<T>(_ f: (inout LibroRegole) -> T) -> T {
        unisciColMac()
        var l = libro
        let r = f(&l)
        if l != libro { libro = l; salva() }
        return r
    }
    /// "Solo stavolta": vale per il prossimo video chiesto in chat, in memoria e basta. La toglie ChatStore quando quel video e' finito.
    var stavolta: String? { didSet { if stavolta != oldValue { Self.copia.metti(vivo) } } }
    private var vivo: LibroRegole {
        guard let stavolta, SicurezzaRegole.vieta(stavolta) == nil else { return libro }
        var l = libro; l.aggiungi(stavolta, origine: Regola.programmatore); return l
    }
    /// La regola di una risposta incollata, scelta dalla persona con "Tienila". Le protezioni si guardano anche qui.
    @discardableResult func tieni(delProgrammatore t: String) -> Bool {
        guard SicurezzaRegole.vieta(t) == nil else { return false }
        return cambia { $0.aggiungi(t, origine: Regola.programmatore) } != nil
    }
    /// Anche quelle tolte: il testo puo' essere rimasto in una vecchia domanda.
    var testiDelProgrammatore: [String] { libro.voci.filter(\.delProgrammatore).map(\.testo) + [stavolta].compactMap { $0 } }

    private func salva() {
        Self.copia.metti(vivo)
        if let d = try? JSONEncoder().encode(libro) { try? d.write(to: Self.cartella.appendingPathComponent(Self.mio), options: .atomic) }
        scriviPerIlMac()
    }

    /// Il Mac puo' aver cambiato il file col cavo: si guarda prima di ogni lavoro e quando si apre la pagina.
    func unisciColMac() {
        let f = Self.cartella.appendingPathComponent(Self.colMac)
        var l = libro
        if let d = try? Data(contentsOf: f) {
            if d != visto, let x = try? JSONDecoder().decode(FileMac.self, from: d) {
                if let v = x.voci { l.unisci(v.compactMap(\.r)) } else { l.unisciVecchio(x.regole ?? []) }
            }
            visto = d
        }
        let c = canali()
        if !c.isEmpty { l.adotta(c) }
        if l != libro { libro = l; salva() } else if visto == nil, !l.voci.isEmpty { scriviPerIlMac() }
    }
    private func scriviPerIlMac() {
        // le regole del programmatore restano qui: il Mac aggiunge le regole che riceve agli esempi di addestramento
        let accese = libro.righe(nil).filter { $0.attiva && !$0.delProgrammatore }.map(\.testo), generali = accese.filter { RegolaLetta.leggi($0).vietata == nil }
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let d = try? e.encode(FileMac(testo: RegoleVive.blocco(generali), regole: generali, vietate: accese.filter { !generali.contains($0) }, voci: libro.voci.filter { !$0.delProgrammatore }.map(VoceFile.init))), d != visto else { return }
        try? d.write(to: Self.cartella.appendingPathComponent(Self.colMac), options: .atomic)
        visto = d
    }

    // MARK: da qualunque filo

    /// Quello che leggono gli agenti mentre scrivono, senza passare dal filo principale.
    nonisolated static let copia = Copia()
    final class Copia: @unchecked Sendable {
        private let l = NSLock()
        private var libro = LibroRegole()
        private var pronte: [String: RegoleVive] = [:]
        func metti(_ n: LibroRegole) { l.lock(); libro = n; pronte = [:]; l.unlock() }
        func vive(_ c: UUID?) -> RegoleVive {
            let k = c?.uuidString ?? ""
            l.lock()
            if let p = pronte[k] { l.unlock(); return p }
            let b = libro
            l.unlock()
            let v = RegoleVive(b, canale: c?.uuidString)
            l.lock(); if b == libro { pronte[k] = v }; l.unlock()
            return v
        }
    }
    /// Il canale su cui si lavora adesso: quello del video, se no quello della conversazione.
    nonisolated static var vive: RegoleVive { RegoleVive.di(RegoleVive.ora ?? ContestoChat.conversazione) }

    /// Per chi non passa dal motore: istruzioni con le regole.
    nonisolated static func aggiungi(a istruzioni: String) -> String { vive.dette(istruzioni, "").0 }
}
