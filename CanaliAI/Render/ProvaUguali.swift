import Foundation

/// La prova dei 10 fotogrammi: telefono e Mac disegnano gli stessi punti di un video di prova, e si confrontano dopo la codifica.
/// Solo Foundation (prove in tools/prove/insieme). Le soglie sono IPOTESI del PROGETTO 3.8, da confermare col telefono e col Mac veri.
enum ProvaUguali {
    static let id = "prova", fotogrammi = 10
    /// Differenza media su 255, e parte dei riquadri che possono essere diversi davvero (una scritta spostata, un oggetto che manca).
    static let media = 2.0, riquadro = 20.0, riquadriDiversi = 0.01
    /// Oltre questa differenza e' proprio un'altra immagine (IPOTESI: in uno Short vero due immagini diverse stanno a 65-75, due macchine sotto 2).
    static let altraImmagine = 12.0

    struct Esito: Codable, Equatable {
        var ok: Bool
        var media: Double          // il fotogramma peggiore
        var riquadri: Double       // il fotogramma peggiore, da 0 a 1
        var perche: String?
        var quando = Date()
    }

    /// Due immagini BGRA grandi uguali: differenza media e parte dei riquadri di 30x30 con una differenza forte.
    static func differenza(_ a: UnsafePointer<UInt8>, _ b: UnsafePointer<UInt8>, larga w: Int, alta h: Int, rigaA: Int, rigaB: Int) -> (media: Double, riquadri: Double) {
        let lato = 30, nx = max(1, w / lato), ny = max(1, h / lato)
        var tot = 0, forti = 0
        for by in 0..<ny {
            for bx in 0..<nx {
                var s = 0
                for y in stride(from: by * lato, to: min(h, by * lato + lato), by: 2) {
                    let pa = a + y * rigaA, pb = b + y * rigaB
                    for x in stride(from: bx * lato, to: min(w, bx * lato + lato), by: 2) {
                        let i = x * 4
                        s += abs(Int(pa[i]) - Int(pb[i])) + abs(Int(pa[i + 1]) - Int(pb[i + 1])) + abs(Int(pa[i + 2]) - Int(pb[i + 2]))
                    }
                }
                tot += s
                let n = ((min(h, by * lato + lato) - by * lato + 1) / 2) * ((min(w, bx * lato + lato) - bx * lato + 1) / 2) * 3
                if Double(s) / Double(max(1, n)) > riquadro { forti += 1 }
            }
        }
        let punti = nx * ny * (lato / 2) * (lato / 2) * 3
        return (Double(tot) / Double(max(1, punti)), Double(forti) / Double(nx * ny))
    }
    /// Un atto del Mac, da un fotogramma solo. Il telefono lo ridisegna e non lo comprime, il Mac lo ha compresso: la grana conta un po' di piu'.
    /// `solo`: il video e' tutto del Mac (la prova dei 10 fotogrammi non e' passata), quindi non deve attaccarsi a niente: si scarta solo un'altra immagine.
    static func giudicaAtto(_ d: (media: Double, riquadri: Double)?, solo: Bool = false) -> Esito {
        guard let d else { return Esito(ok: false, media: 255, riquadri: 1, perche: "il fotogramma del Mac non si legge") }
        let ok = solo ? d.media < altraImmagine : d.media < media && d.riquadri <= riquadriDiversi
        return Esito(ok: ok, media: d.media, riquadri: d.riquadri, perche: ok ? nil : "l'atto e' diverso")
    }
    static func giudica(_ d: [(media: Double, riquadri: Double)]) -> Esito {
        guard d.count == fotogrammi else { return Esito(ok: false, media: 255, riquadri: 1, perche: "i pezzi delle due macchine non si uniscono bene") }
        let m = d.map(\.media).max() ?? 255, r = d.map(\.riquadri).max() ?? 1
        let ok = m < media && r <= riquadriDiversi
        return Esito(ok: ok, media: m, riquadri: r, perche: ok ? nil : String(format: "le immagini sono diverse (%.1f su 255, %.1f%% dei riquadri)", m, r * 100))
    }

    /// Il video di prova: una scena per ogni modo di inquadrare, con titoli, numeri e accenti.
    static func progetto() -> VideoProject {
        var p = VideoProject(channelId: UUID(), topic: "il mare e le montagne")
        p.seed = 7
        p.youtubeTitle = "Prova delle immagini"
        p.setLook(.cinematic, variant: 0)
        let testi = [("Perché è salato?", "Il mare è salato, ma i fiumi no."), ("", "Una montagna alta 4.810 metri cresce piano."), ("Più veloce", "Un treno corre a 300 chilometri all'ora."),
                     ("", "La città di notte si accende così."), ("Metà e metà", "Il 50 per cento dell'aria è qui sotto.")]
        let stili = Array(ShotStyle.allCases)
        p.shots = testi.enumerated().map { i, t in
            var s = Shot()
            s.style = stili[i % stili.count]; s.title = t.0; s.narration = t.1; s.duration = 2; s.speech = 1.6
            return s
        }
        return p
    }
    static func atti() -> [AttoVideo] {
        [AttoVideo(n: 0, da: 15, a: 300, passo: 30, solo: .telefono), AttoVideo(n: 1, da: 15, a: 300, passo: 30, solo: .mac)]
    }
}
