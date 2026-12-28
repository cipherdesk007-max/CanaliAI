/*
 Derivato da TripoSplat (https://github.com/VAST-AI-Research/TripoSplat), riscritto in Swift per MLX. Vale anche per Idol di Speri Labs, che ne usa la stessa rete.

 MIT License - Copyright (c) 2026 VAST
 Il testo intero, con le licenze dei modelli, e' in Resources/Licenze-disegno/Licenza-TripoSplat-MIT.txt.
 */

import Foundation
#if canImport(MLX)
import MLX
#endif

/// L'AI che da un'immagine ritagliata fa un oggetto 3D vero, visto da ogni lato (Idol Turbo di Speri Labs, o TripoSplat di VAST): sul telefono e senza rete.
/// Una fase alla volta per tutte le figure, cosi' in memoria non ci sono mai due modelli: 1) DINOv3 le guarda; 2) il VAE ne prende i colori;
/// 3) la rete immagina la forma intera; 4) il decodificatore la apre in macchie. Turno, calore, memoria e primo piano come il Pittore.
actor Scultore3D {
    static let shared = Scultore3D()
    /// Quante macchie ha un oggetto: di piu' la scena non ne disegna (cs-macchie.js), di meno la rete non e' abituata.
    static let macchie = 65_536, minimo = 32_768

    /// Compilato con l'AI, e i modelli ci sono tutti.
    static var pronto: Bool {
        #if canImport(MLX) && canImport(ImageIO)
        return ScultoreModello.installato
        #else
        return false
        #endif
    }

    /// Scolpisce le figure: `immagine` e `maschera` come escono da Scontorno (la maschera bianca dove c'e' l'oggetto). Una statua per figura, nello stesso ordine;
    /// nil dove nell'immagine non c'era niente. Stesse figure e stesso seme, stesse statue. `avanza(fatti, tutti)`: a che passo e'.
    /// Se il lavoro viene fermato lancia CancellationError alla fine del pezzo che sta calcolando.
    func scolpisci(_ figure: [(immagine: Data, maschera: Data)], seme: UInt64, macchie: Int = macchie, avanza: @Sendable (Int, Int) async -> Void) async throws -> [Statua?] {
        #if canImport(MLX) && canImport(ImageIO)
        guard Self.pronto else { throw LLMError.unavailable("Il modello che scolpisce in 3D non e' ancora sul telefono: si scarica una volta sola da Impostazioni > Intelligenza artificiale.") }
        let pronte = try figure.map { f -> [Float]? in
            try Task.checkCancellation()
            do { return try ScultoreFoto.prepara(immagine: f.immagine, maschera: f.maschera) } catch is ScultoreFermo { return nil }
        }
        return try await scolpisci(pronte, .suo, seme, macchie, avanza)
        #else
        throw LLMError.unavailable("Questa versione dell'app e' senza AI: per scolpire serve la versione completa.")
        #endif
    }

    #if canImport(MLX)
    /// MB liberi che servono a ogni fase. Misurati sul processore di un PC: lente 1312 a 16 bit (su un quarto del lato, in scala); a 32 bit e grandezza vera un blocco della rete 929, forma 1489 (qui a 16 bit, e senza la tabella dell'attenzione);
    /// gli occhi sono calcolati dai pesi. Piu' un margine. Mai misurati sulla scheda grafica del telefono: si aggiustano qui.
    enum Serve {
        static let occhi: Int64 = 500, lente: Int64 = 1600, reteIntera: Int64 = 1700, reteAStrati: Int64 = 900, forma: Int64 = 600
    }

    /// Dove sono i file, e con che ricetta si usano. Cosi' le prove possono usare reti piccole.
    struct Attrezzi {
        var occhi, lente, rete, forma: URL, correzioni: URL?
        var misureOcchi = ScultoreOcchi.Misure(), misureRete = ScultoreRete.Misure(), misureForma = ScultoreForma.Misure(), lato = ScultoreFoto.lato
        /// Quanti passi (TripoSplat: con 4 le ali e le zampe sottili si sfanno, con 10 no), e quanto si esagera la differenza fra "con l'immagine" e "senza".
        var passi: Int, guida: Float

        static var suo: Attrezzi {
            typealias M = ScultoreModello
            let turbo = M.scelta == .idolTurbo
            return Attrezzi(occhi: M.file(.occhi), lente: M.file(.lente), rete: M.file(.rete), forma: M.file(.forma), correzioni: turbo ? M.file(.correzioni) : nil, passi: turbo ? 5 : 10, guida: turbo ? 1 : 3)
        }
        /// I passi di fila che usano gli stessi pesi: Idol Turbo cambia correzioni quando il rumore scende sotto la meta'.
        var tratti: [(serie: ScultoreRitocco.Serie?, passi: [Int])] {
            guard correzioni != nil else { return [(nil, Array(0..<passi))] }
            let r = ScultoreRete.rumori(passi)
            return [(.lenta, (0..<passi).filter { r[$0] >= 0.5 }), (.svelta, (0..<passi).filter { r[$0] < 0.5 })].filter { !$0.passi.isEmpty }
        }
    }

    /// Il turno dell'AI finche' e' nostro. Nelle attese lunghe si lascia: quel tempo non conta come fatica del chip, e chi lavora intanto ritrova la sua memoria da parte.
    private struct Presa {
        private(set) var mia = true
        private var inizio = Date(), limite = Memory.cacheLimit
        init() { Memory.cacheLimit = 64 << 20 }
        mutating func lascia() async {
            guard mia else { return }
            mia = false
            Memory.clearCache()
            Memory.cacheLimit = limite
            RitmoVivo.lavorato(da: inizio)
            await MLXEngine.shared.fine3D()
        }
        mutating func riprendi() async throws {
            try await MLXEngine.shared.cediSeNonFermato()
            self = Presa()
        }
    }

    /// Le immagini gia' preparate (ScultoreFoto.prepara); nil = saltata.
    func scolpisci(_ pronte: [[Float]?], _ a: Attrezzi, _ seme: UInt64, _ macchie: Int, _ avanza: @Sendable (Int, Int) async -> Void) async throws -> [Statua?] {
        let quali = pronte.indices.filter { pronte[$0] != nil }
        guard !quali.isEmpty else { return pronte.map { _ in nil } }
        let leggero = try Self.dopoChiusura()
        try await RitmoVivo.riposa()   // prima del turno: se intanto scrivi in chat, passi davanti
        try await RitmoVivo.pronto()
        try await MLXEngine.shared.cediSeNonFermato()
        var presa = Presa()
        await SchermoAcceso.tieni("scultura")
        do {
            let s = try await lavora(quali.map { MLXArray(pronte[$0]!, [a.lato, a.lato, 3]) }, a, seme, max(32, min(Self.macchie, macchie / 32 * 32)), leggero, avanza, &presa)
            await chiudi(&presa)
            var tutte = [Statua?](repeating: nil, count: pronte.count)
            for (i, q) in quali.enumerated() { tutte[q] = s[i] }
            Self.chiusure = 0
            return tutte
        } catch {
            await chiudi(&presa)
            if error is CancellationError || Task.isCancelled { throw CancellationError() }
            throw Self.spiega(error)
        }
    }

    private func chiudi(_ presa: inout Presa) async {
        await SchermoAcceso.lascia("scultura")
        await presa.lascia()
    }

    private func lavora(_ immagini: [MLXArray], _ a: Attrezzi, _ seme: UInt64, _ macchie: Int, _ leggero: Bool, _ avanza: @Sendable (Int, Int) async -> Void, _ presa: inout Presa) async throws -> [Statua] {
        let quante = immagini.count, tutti = quante * (a.passi + 1) + 2
        var fatti = 0
        let fermo: () throws -> Void = { try Task.checkCancellation(); try PrimoPiano.controllaAspettando() }
        /// Troppo caldo o batteria a terra: si lascia il posto agli altri e si riprende dopo, dal punto dove si era.
        func respira(_ presa: inout Presa, _ svuota: () -> Void) async throws {
            guard RitmoVivo.impedimento != nil else { return }
            svuota()
            await presa.lascia()
            try await RitmoVivo.pronto()
            try await presa.riprendi()
        }
        await avanza(0, tutti)
        try await respira(&presa) {}   // il turno puo' essere arrivato dopo minuti: intanto il telefono si e' scaldato

        // 1. che cosa c'e' (10 MB a figura)
        try Self.controlla(Serve.occhi)
        let viste = try await gpu { try ScultoreOcchi.guarda(immagini, a.occhi, a.misureOcchi, fermo: fermo) }
        Memory.clearCache()
        fatti += 1
        await avanza(fatti, tutti)

        // 2. i colori e i particolari (2 MB a figura)
        var colori: [MLXArray] = []
        for i in 0..<quante {
            try await respira(&presa) {}
            try Self.controlla(Serve.lente)
            colori.append(try await gpu {
                let r = MLXRandom.normal([a.lato / 8, a.lato / 8, 32], key: MLXRandom.key((seme &+ UInt64(i)) ^ 0x5CA1))
                return try ScultoreLente(a.lente).comprimi(immagini[i], rumore: r, fermo: fermo)
            })
            Memory.clearCache()
            fatti += 1
            await avanza(fatti, tutti)
        }

        // 3. la forma, ancora compressa (0,5 MB a figura). Un tratto alla volta per tutte: i pesi si leggono una volta sola a tratto
        let livelli = ScultoreRete.rumori(a.passi), caselle = viste[0].dim(0)
        var stati = [ScultoreRete.Stato?](repeating: nil, count: quante)
        for t in a.tratti {
            var rete: ScultoreRete?, vuoto: MLXArray?, letta: (Int, MLXArray)?
            func svuota() { (rete, vuoto, letta) = (nil, nil, nil); Memory.clearCache() }
            for i in 0..<quante {
                for p in t.passi {
                    try await respira(&presa, svuota)
                    // se iOS toglie la scheda grafica a meta' si rifa' solo questo passo, coi pesi ricaricati
                    stati[i] = try await gpu { () -> ScultoreRete.Stato in
                        do {
                            if rete == nil {
                                try Self.controlla(Serve.reteAStrati)
                                let liberi = Livelli.liberiOra / MiB
                                rete = try ScultoreRete(a.rete, correzioni: t.serie.map { (a.correzioni!, $0) }, a.misureRete, interi: !leggero && (liberi <= 0 || liberi >= Serve.reteIntera))
                            }
                            if letta?.0 != i { letta = nil; letta = (i, try rete!.leggi(viste[i], colori[i], caselle: caselle, fermo: fermo)) }
                            if a.guida > 1, vuoto == nil { vuoto = try rete!.leggi(nil, nil, caselle: caselle, fermo: fermo) }
                            // il rumore di partenza nasce qui: se la scheda grafica sparisce, MLX da' per calcolato anche quello che non ha scritto
                            return try rete!.passo(stati[i] ?? ScultoreRete.rumore(seme &+ UInt64(i), a.misureRete), da: livelli[p], a: livelli[p + 1], letta!.1, vuoto: vuoto, guida: a.guida, fermo: fermo)
                        } catch { svuota(); throw error }
                    }
                    fatti += 1
                    await avanza(fatti, tutti)
                }
            }
            svuota()
        }

        // 4. le macchie
        try await respira(&presa) {}
        try Self.controlla(Serve.forma)
        var statue = try await gpu { try ScultoreForma.apri(stati.map { $0!.punti }, a.forma, quante: macchie, seme: seme, a.misureForma, fermo: fermo) }
        for i in statue.indices { (statue[i].giro, statue[i].altezza) = ScultoreMacchie.vista(stati[i]!.camera.asArray(Float.self)) }   // gia' calcolati: niente scheda grafica, da dietro l'app cadrebbe
        await avanza(tutti, tutti)
        return statue
    }

    /// Ci si ferma prima che iOS chiuda l'app.
    private static func controlla(_ mb: Int64) throws { try MLXEngine.controllaMemoria(Double(mb) / 1024) }

    /// Un pezzo sulla scheda grafica. Il segno c'e' solo mentre calcola: se iOS chiude l'app che aspetta (di dietro, o al caldo) la memoria non c'entra.
    private func gpu<T>(_ lavoro: () throws -> T) async throws -> T {
        try await LavoroGPU.rifai(.modello) { Self.guaio = true; defer { Self.guaio = false }; return try lavoro() }
    }

    /// L'app si e' chiusa mentre scolpiva: forse era la memoria. Una volta: true, si va leggeri finche' non riesce. Due di fila: per un giorno niente, se no si chiuderebbe a ogni video.
    private static func dopoChiusura() throws -> Bool {
        let ora = Date().timeIntervalSince1970, d = UserDefaults.standard
        if guaio { guaio = false; chiusure += 1; d.set(ora, forKey: "sculturaChiusaIl") }
        if chiusure >= 2, abs(ora - d.double(forKey: "sculturaChiusaIl")) < 86_400 { throw LLMError.unavailable("L'app si e' chiusa \(chiusure) volte di fila mentre scolpivo in 3D: per oggi lascio stare, domani ci riprovo.") }
        if chiusure > 0 { AppStore.diary("Scultura 3D: l'altra volta l'app si e' chiusa a meta', adesso uso meno memoria") }
        return chiusure > 0
    }
    private static var chiusure: Int {
        get { UserDefaults.standard.integer(forKey: "sculturaChiusure") }
        set { UserDefaults.standard.set(newValue, forKey: "sculturaChiusure") }
    }
    /// Resta scritto se l'app muore mentre scolpisce.
    private static var guaio: Bool {
        get { UserDefaults.standard.bool(forKey: "sculturaAperta") }
        set { UserDefaults.standard.set(newValue, forKey: "sculturaAperta") }
    }

    private static func spiega(_ e: Error) -> Error {
        if e is LLMError || e is ScultoreErrore || e is PrimoPiano.Negata || PrimoPiano.colpa(e) { return e }
        AppStore.diary("Scultura 3D: errore \(e)")
        return LLMError.unavailable("L'AI che scolpisce in 3D si e' fermata per un errore (\(String(e.localizedDescription.prefix(160)))). Riprova; se succede ancora, chiudi e riapri l'app.")
    }
    #endif
}
