import Foundation

// L'aggancio fra "Impara" e il laboratorio (Agents/Laboratorio.swift, Render/LaboratorioBanco.swift). Lo collega AppStore.init.
extension ImparaStore {
    static func collegaLaboratorio() { laboratorio = { LaboratorioImpara.con(Laboratorio.dellApp($0)) } }
}
extension LaboratorioImpara {
    static func con(_ l: Laboratorio, archivio: ArchivioProgrammini = .dellApp) -> LaboratorioImpara {
        .init(
            crea: { cosa, passo in
                switch await l.crea(cosa, tipo: Laboratorio.tipo(per: cosa), passo: passo) {
                case .fatto(let p, let r):
                    do { try archivio.salva(p) } catch { return .no("non riesco a salvarlo: \(error.localizedDescription)") }
                    return .fatto(p.id, spiegazione: p.spiegazione, risultato: p.tipo == .disegno ? "\(r.immagini.count) immagini disegnate" : String(r.testo.prefix(300)))
                case .dubbio(_, _, let domanda): return .dubbio(domanda)
                case .nonRiuscito(let perche): return .no(perche)
                }
            },
            usa: { id, dati in
                guard let p = archivio.uno(id) else { return .init(ok: false, testo: "il programmino non c'e' piu'") }
                let r = dati.isEmpty ? await l.usa(p, dati: p.esempi.first?.dati ?? .nullo) : await l.usa(p, scritti: dati)
                switch r {
                case .success(let r):
                    let foto = p.tipo == .disegno ? (try? await Laboratorio.perLaScena(r, p)) ?? [] : []
                    let testo = p.tipo == .disegno ? (r.immagini.count == 1 ? "Ecco il disegno." : "Ecco il disegno: \(r.immagini.count) momenti.") : r.testo
                    return .init(ok: true, testo: (r.daEsempio ? "Provato con l'esempio: " : "") + testo, immagini: foto)
                case .failure(let e): return .init(ok: false, testo: e.motivo, suaColpa: e.suaColpa)
                }
            },
            cancella: { try? archivio.cancella($0) })
    }
}
