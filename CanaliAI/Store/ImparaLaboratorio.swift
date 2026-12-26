import Foundation

// L'aggancio fra "Impara" e il laboratorio (Agents/Laboratorio.swift, Render/LaboratorioBanco.swift). Quando i due rami sono uniti basta
// togliere "#if LABORATORIO" e "#endif", e chiamare `ImparaStore.collegaLaboratorio()` in AppStore.init.
#if LABORATORIO
extension ImparaStore {
    static func collegaLaboratorio() { laboratorio = { LaboratorioImpara.con(Laboratorio.dellApp($0)) } }
}
extension LaboratorioImpara {
    static func con(_ l: Laboratorio, archivio: ArchivioProgrammini = .dellApp) -> LaboratorioImpara {
        .init(
            crea: { cosa, passo in
                let disegno = cosa.range(of: #"\b(?:grafic|disegn|effett)"#, options: [.regularExpression, .caseInsensitive]) != nil
                switch await l.crea(cosa, tipo: disegno ? .disegno : .dati, passo: passo) {
                case .fatto(let p, let r):
                    do { try archivio.salva(p) } catch { return .no("non riesco a salvarlo: \(error.localizedDescription)") }
                    return .fatto(p.id, spiegazione: p.spiegazione, risultato: p.tipo == .disegno ? "\(r.immagini.count) immagini disegnate" : String(r.testo.prefix(300)))
                case .dubbio(_, _, let domanda): return .dubbio(domanda)
                case .nonRiuscito(let perche): return .no(perche)
                }
            },
            usa: { id, dati in
                guard let p = archivio.uno(id) else { return (false, "il programmino non c'e' piu'") }
                let d = dati.isEmpty ? p.esempi.first?.dati ?? .nullo : Dato(json: dati) ?? .testo(dati)
                switch await l.usa(p, dati: d) {
                case .success(let r): return (true, p.tipo == .disegno ? "\(r.immagini.count) immagini disegnate" : r.testo)
                case .failure(let e): return (false, e.motivo)
                }
            },
            cancella: { try? archivio.cancella($0) })
    }
}
#endif
