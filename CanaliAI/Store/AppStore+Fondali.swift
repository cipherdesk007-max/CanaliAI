import Foundation

/// I posti dietro alle figure (Agents/Giro/Fondali.swift), coi pezzi del telefono: disegnatore, Vision, distanze, modello che guarda.
extension AppStore {
    /// Un modello alla volta: quello di testo si libera prima di disegnare, il Pittore e il Profondimetro prendono il turno loro, l'occhio si apre una volta per tutti e si libera da solo.
    private func fondali() -> Fondali {
        @Sendable func dillo(_ t: String) async { await MainActor.run { [weak self] in self?.log("Scenografo", t) } }
        // senza disegnatore i posti si scelgono lo stesso: li fa il motore
        var F = Fondali(disegna: nil, guarda: { d in
            await LavoroGPU.intero(.modello) { await Task.detached(priority: .userInitiated) { autoreleasepool { OcchioVision.fondale(d) } }.value }
        }, distanze: { await Profondimetro.intere($0) }, quanti: { Fondali.quanti(ancoraCaldo: RitmoVivo.soloIlMeglio) }, log: dillo)
        F.saltato = { dove, perche in RitmoVivo.saltato(perche.dice); await MainActor.run { SchedeGiro.shared.saltati.append(.init(cosa: dove, genere: .posto, perche: perche)) } }
        guard Pittore.pronto else { return F }
        F.disegna = { testi, seme in
            await MLXEngine.shared.unload()
            return try await Pittore.shared.disegna(testi, lato: Posto.largo, alto: Posto.alto, seme: seme, cosa: "sfondo", basta: Fondali.quanti(ancoraCaldo: true)) { fatti, tutti in if fatti > 0 { await dillo("posto \(fatti) di \(tutti)") } }
        }
        guard Livelli.dirImmagini != nil else { return F }      // restano i controlli di Vision
        let occhi = fotoCreata()
        F.occhio = { jpeg, domanda in
            final class Dette: @unchecked Sendable { var r: [Int: String] = [:] }      // una risposta alla volta
            let dette = Dette()
            do {
                if let f = try await occhi.guardaInsieme(jpeg.map { .init(jpeg: [$0], domanda: domanda, tetto: 16) }, ogni: { n, _, r in dette.r[n] = r; return nil }) { await dillo("non ho finito di guardare i posti: \(f)") }
            } catch { await dillo("non ho potuto guardare i posti: \(error.localizedDescription)") }
            return jpeg.indices.map { dette.r[$0] }
        }
        return F
    }

    /// Le frasi e le figure ci sono: si sceglie dove succede ogni atto e si disegna il fondale. Non ferma mai il video.
    func mettiPosti(_ l: inout Giro.Lavoro, cartella: CartellaGiro, team: AgentTeam) async {
        guard l.scena != nil, l.posti?.disegnati != true, let g = giro(team, creati: l.creati, esclusi: l.esclusi ?? []) else { return }
        let inizio = Date()
        func fatti(_ l: Giro.Lavoro) -> Int { l.posti?.voci.values.filter { $0.immagine != nil }.count ?? 0 }
        let prima = fatti(l)
        defer { let ora = fatti(l); RitmoVivo.posti(da: inizio, disegnati: ora); if ora > prima { RitmoVivo.disegnato(ora - prima) } }
        do {
            l = try await g.conPosti(l, fondali()) { try cartella.salva($0) }
        } catch {
            if !(error is CancellationError) { log("Scenografo", "posti non scelti: \(error.localizedDescription). Li fa il motore") }
            if let x = cartella.lavoro, x.posti != nil { l.posti = x.posti; l.scena = l.scena?.con(x.posti) }      // quello gia' scelto resta
        }
        await MLXEngine.shared.unload()
    }
}
