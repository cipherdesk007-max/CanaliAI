import Foundation
import UIKit

/// Le parole di uno schema che non hanno un oggetto 3D: l'AI se lo procura da sola prima di fare le figure (Agents/Giro/Attrezzista.swift). Se non ci riesce resta il blocco con la scritta e il video va avanti.
extension AppStore {
    /// Una sola per tutti i canali.
    var libreriaOggetti: LibreriaOggetti { LibreriaOggetti(cartella: docs.appendingPathComponent("Oggetti creati", isDirectory: true)) }

    /// Quali modelli 3D liberi ci sono: 700 kB di testo, si legge una volta.
    static let archivio3D: Archivio3D? = SceneSchemeHandler.root.flatMap { try? String(contentsOf: $0.appendingPathComponent("archivio3d.txt"), encoding: .utf8) }.map(Archivio3D.init)

    func attrezzista(_ team: AgentTeam) -> Attrezzista? {
        guard let cat = Self.catalogoGiro, let p = cat.oggetti, let g = giro(team), team.engine != nil else { return nil }
        let apri = pagina, rete = ReteImmagini()
        @Sendable func dillo(_ t: String) async { await MainActor.run { [weak self] in self?.log("Attrezzista", t) } }
        return Attrezzista(parole: p, chiedi: g.chiedi, disegna: { O in
            // modello e 3D mai insieme in memoria
            await MLXEngine.shared.unload()
            return await Provino.disegna(O, catalogo: cat, pagina: apri, log: dillo)
        }, guarda: { jpeg, domanda, tetto in
            var f: [URL] = []
            defer { for u in f { try? FileManager.default.removeItem(at: u) } }
            for d in jpeg { let u = FileManager.default.temporaryDirectory.appendingPathComponent("oggetto-\(UUID().uuidString).jpg"); f.append(u); try d.write(to: u) }
            return try await MLXEngine.shared.look(images: f, prompt: domanda, maxTokens: tetto)
        }, archivio: Self.archivio3D, scarica: { u in await rete.prendi(u) }, credito: { v in
            // la scheda con autore e licenza sta in una cartella compressa di circa 4 MB
            guard let z = await rete.prendi(v.scheda) else { return nil }
            return await Task.detached(priority: .userInitiated) { autoreleasepool { Archivio3D.apri(z).flatMap { Archivio3D.credito(v, in: $0) } } }.value
        }, foto: { [weak self] cosa, no in
            guard let f = await self?.fotoCreata(scartate: no) else { return nil }
            return await f.crea(cosa, parti: []).flatMap { $0.foto }.flatMap(Self.piccola)
        }, libreria: libreriaOggetti, log: dillo)
    }

    /// Nello schema una foto e' un oggetto fra gli altri: bastano 640 punti, e la scena resta leggera.
    nonisolated static func piccola(_ f: SoggettoCreato.Foto) -> SoggettoCreato.Foto? {
        func riduci(_ u: String, _ q: CGFloat) -> String? {
            guard let v = u.firstIndex(of: ","), let d = Data(base64Encoded: String(u[u.index(after: v)...])), let i = UIImage(data: d), i.size.width > 0 else { return nil }
            let k = min(1, 640 / max(i.size.width, i.size.height)), s = CGSize(width: (i.size.width * k).rounded(), height: (i.size.height * k).rounded()), m = UIGraphicsImageRendererFormat()
            m.scale = 1; m.opaque = true
            let r = UIGraphicsImageRenderer(size: s, format: m).image { _ in i.draw(in: CGRect(origin: .zero, size: s)) }
            return r.jpegData(compressionQuality: q).map { "data:image/jpeg;base64," + $0.base64EncodedString() }
        }
        guard let a = riduci(f.immagine, 0.85), let b = riduci(f.maschera, 0.8) else { return nil }
        var x = f
        x.immagine = a; x.maschera = b; x.zone = nil
        return x
    }

    /// Prima delle figure: cerca gli oggetti che mancano, una volta sola per parola.
    func oggettiDelloSchema(_ id: UUID, _ c: CartellaGiro) async {
        guard var l = c.lavoro, l.scena != nil, !l.passiSchema.isEmpty, let a = attrezzista(team) else { return }
        let manca = a.mancanti(l.passiSchema, gia: Set((l.oggetti ?? [:]).keys).union(l.oggettiFatti.map(\.nome)))
        guard !manca.isEmpty else { return }
        SchedeGiro.shared.lavoro[id] = "Cerco gli oggetti che mancano: \(manca.prefix(3).joined(separator: ", "))"
        do {
            let e = try await a.trova(manca, domanda: l.domanda)
            if l.monta(e.oggetti, vie: e.vie) { try c.salva(l) } else { log("Attrezzista", "gli oggetti nuovi non passano il controllo: restano i blocchi con la scritta") }
        } catch { log("Attrezzista", "mi fermo qui: \(error.localizedDescription). Restano i blocchi con la scritta") }
        await MLXEngine.shared.unload()
    }

    /// "Rifallo" sulla scheda: un altro modello o un'altra foto per quella parola. Se non riesce resta quello di prima.
    func rifaiOggetto(_ id: UUID, _ nome: String) async {
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro, l.passiSchema.contains(where: { $0.nomi.contains(nome) }), let a = attrezzista(team) else { return }
        busy = "Rifaccio \(nome)"; SchedeGiro.shared.lavoro[id] = busy
        // bocciato: non torna piu', in nessun canale
        if let v = l.oggettiFatti.first(where: { $0.nome == nome }) { libreriaOggetti.boccia(v) }
        var avviso: String?
        do {
            let e = try await a.trova([nome], domanda: l.domanda, rifai: true)
            if e.oggetti.isEmpty { avviso = "Per \"\(nome)\" non trovo un'altra figura libera che si riconosca: resta com'era." } else if !l.monta(e.oggetti, vie: e.vie) { avviso = "La figura nuova di \"\(nome)\" non passa il controllo: resta com'era." }
        } catch { avviso = error is CancellationError ? nil : error.localizedDescription }
        await MLXEngine.shared.unload()
        busy = nil; SchedeGiro.shared.lavoro[id] = nil
        if avviso == nil { await nuovaScena(id, c, l) }
        if let avviso { SchedeGiro.shared.avviso[id] = avviso }
    }
    /// "Solo la scritta": l'oggetto si toglie e non torna.
    func togliOggetto(_ id: UUID, _ nome: String) async {
        guard busy == nil, let c = cartellaGiro(id), var l = c.lavoro else { return }
        if let v = l.oggettiFatti.first(where: { $0.nome == nome }) { libreriaOggetti.boccia(v) }
        guard l.monta([], vie: [nome: "blocco: l'hai tolto tu"], togli: [nome]) else { return }
        await nuovaScena(id, c, l)
    }
}
