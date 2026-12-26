import SwiftUI

/// Lo strumento scritto dal laboratorio: cosa fa a parole, con che esempi e' stato provato, e il codice solo per chi lo vuole.
/// Va dentro una schermata che c'e' gia' (l'abilita'): si cancella da li'.
struct ProgramminoView: View {
    let id: UUID
    @State private var p: Programmino?
    @State private var letto = false

    var body: some View {
        Section("Lo strumento") {
            if let p {
                Text(p.spiegazione)
                ForEach(Array(p.esempi.prefix(3).enumerated()), id: \.offset) { _, e in
                    LabeledContent("Provato con", value: "\(e.dati.leggibile.prefix(80)) → \(e.atteso.leggibile.prefix(60))").font(.caption)
                }
                DisclosureGroup("Il codice") { Text(p.codice).font(.caption.monospaced()).textSelection(.enabled) }
            } else if letto { Text("Lo strumento non c'è più.").foregroundStyle(.secondary) } else { ProgressView() }
        }
        .task(id: id) { p = ArchivioProgrammini.dellApp.uno(id); letto = true }
    }
}
