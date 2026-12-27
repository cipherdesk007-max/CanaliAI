import AVFoundation
import AVKit
import SwiftUI

/// Le figure ferme della scheda, lette dal disco. Poche per volta: una figura grande aperta pesa circa 2 MB, le miniature un ventesimo.
@MainActor enum FotoScheda {
    private static let grandi: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 4; return c }()
    private static let piccole: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 60; return c }()

    /// Il nome resta uguale quando la figura si rifa': conta anche la data del file.
    private static func chiave(_ u: URL) -> NSString {
        let d = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date
        return "\(u.path)|\(d?.timeIntervalSince1970 ?? 0)" as NSString
    }
    static func grande(_ u: URL) -> UIImage? {
        let k = chiave(u)
        if let i = grandi.object(forKey: k) { return i }
        guard let i = UIImage(contentsOfFile: u.path) else { return nil }
        let pronta = i.preparingForDisplay() ?? i
        grandi.setObject(pronta, forKey: k)
        return pronta
    }
    static func piccola(_ u: URL) -> UIImage? {
        let k = chiave(u)
        if let i = piccole.object(forKey: k) { return i }
        guard let i = UIImage(contentsOfFile: u.path) else { return nil }
        let p = i.preparingThumbnail(of: CGSize(width: 180, height: 320)) ?? i
        piccole.setObject(p, forKey: k)
        return p
    }
}

extension Animatico {
    /// Ogni figura entra sulla parola che dice la scena, come fa la pagina che disegna.
    init(_ s: Scena, _ t: TempiScena) {
        self.init(zip(s.frasi, t.frasi).map { f, q in
            let parole = q.parole.map { ControlloScena.norma($0.testo) }
            let figure = f.immagini.enumerated().map { i, m -> Entra in
                let cerca = ControlloScena.norma(i > 0 ? m.taglioParola ?? m.parola : m.parola), posti = parole.indices.filter { parole[$0] == cerca }
                return Entra(id: m.id, quando: posti.indices.contains(m.volta - 1) ? posti[m.volta - 1] : posti.first)
            }
            return (Frase(id: f.id, testo: f.testo, da: q.inizio, parole: q.parole.map { Parola(testo: $0.testo, da: $0.da) }), figure)
        }, durata: t.durata)
    }
}

/// Fa scorrere l'anteprima. Non apre la pagina 3D e non tocca il modello: solo figure gia' fatte e, se la vuoi, la voce.
@MainActor final class Proiettore: ObservableObject {
    @Published private(set) var film = Animatico()
    @Published private(set) var t = 0.0
    @Published private(set) var va = false
    @Published private(set) var conVoce = false
    private(set) var cartella: URL?
    private var voce: AVAudioPlayer?, corsa: Task<Void, Never>?
    private var detto = "", vocePer = ""      // la voce vale solo per le parole con cui e' stata fatta

    var figura: String? { film.quadro(a: t).map { film.quadri[$0].id } }

    /// Rilegge la scheda dal disco. La posizione resta: dopo una correzione si riguarda lo stesso punto.
    func carica(_ store: AppStore, _ id: UUID) {
        guard let c = store.cartellaGiro(id), let l = c.lavoro, let s = l.scena else { ferma(); film = .init(); return }
        cartella = c.url
        detto = (["\(l.passo ?? 1)"] + s.frasi.map(\.detto)).joined(separator: "\n")
        if conVoce, vocePer != detto { ferma(); voce = nil; conVoce = false }
        let stato = store.projects.first { $0.id == id }?.status
        var tempi = TempiScena.stima(s)
        if conVoce, let v = c.leggi(CartellaGiro.Voce.self, "voce.json"), v.frasi.count == s.frasi.count {
            tempi = .daVoce(s, frasi: v.frasi.map { ($0.inizio, $0.fine, $0.parole) }, durata: v.durata)
        } else if stato == .rendered || stato == .uploading || stato == .uploaded, let x = c.leggi(TempiScena.self, "tempi.json"), x.frasi.map(\.id) == s.frasi.map(\.id) {
            tempi = x       // il video finito: i tempi veri, per saltare al punto giusto
        }
        film = Animatico(s, tempi)
        t = min(t, film.durata)
    }
    func parti() {
        guard !film.quadri.isEmpty, !va else { return }
        if t >= film.durata - 0.1 { t = 0 }
        va = true
        voce?.currentTime = min(t, voce?.duration ?? 0)
        voce?.play()
        let inizio = Date(), da = t
        corsa = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 40_000_000)
                guard let self, !Task.isCancelled, self.va else { return }
                let ora: Double = if let v = self.voce { v.isPlaying ? v.currentTime : .infinity } else { da + Date().timeIntervalSince(inizio) }
                if ora >= self.film.durata {
                    // voce finita, o fermata da una telefonata: nel secondo caso si resta dove si era
                    if self.voce == nil || self.t > self.film.durata - 1.5 { self.t = self.film.durata }
                    self.ferma()
                    return
                }
                self.t = ora
            }
        }
    }
    func ferma() { va = false; corsa?.cancel(); corsa = nil; voce?.pause() }
    func vai(_ x: Double) { let andava = va; ferma(); t = min(max(0, x), film.durata); if andava { parti() } }
    func vai(figura id: String) { ferma(); if let x = film.istante(di: id) { t = x } }

    /// La voce e' quella vera del video: se c'e' gia' si riusa, se no si prepara adesso (`senti` lo sa).
    func cambiaVoce(_ store: AppStore, _ id: UUID) async {
        let andava = va
        ferma()
        if conVoce { voce = nil; conVoce = false; carica(store, id); if andava { parti() }; return }
        guard !store.working else { return }
        SchedeGiro.shared.suono = nil
        carica(store, id)
        let per = detto
        await store.senti(id)
        guard let s = SchedeGiro.shared.suono else { return }       // non riuscita: il perche' e' nell'avviso della scheda
        s.pause()
        guard !Task.isCancelled else { return }
        voce = s; vocePer = per; conVoce = true
        carica(store, id)
        if conVoce { parti() }
    }
}

/// Lo schermo dell'anteprima: figura, play e barra. `scritta` = la frase sotto (nell'Editor c'e' gia').
struct AnteprimaAnimata: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var film: Proiettore
    let projectId: UUID
    var altezza: CGFloat = 380
    var scritta = true

    var body: some View {
        VStack(spacing: 10) {
            schermo
            if scritta {
                let d = film.film.detto(a: film.t)
                (Text(d.prima) + Text(d.dopo).foregroundColor(.secondary)).font(.headline).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 66, alignment: .top)
            }
            comandi
        }
        .onDisappear { film.ferma() }
        .onChange(of: store.busy == nil) { if store.busy != nil { film.ferma() } }
    }

    private var schermo: some View {
        Button { if film.va { film.ferma() } else { film.parti() } } label: {
            ZStack {
                Color.black
                if let i = film.film.quadro(a: film.t) {
                    let entra = film.film.entrata(a: film.t)
                    if entra < 1, i > 0 { foto(film.film.quadri[i - 1].id, 1) }
                    foto(film.film.quadri[i].id, film.film.avanti(a: film.t)).opacity(entra)
                }
                if !film.va { Image(systemName: "play.circle.fill").font(.system(size: 54)).foregroundStyle(.white.opacity(0.9)).shadow(radius: 6) }
            }
            .frame(width: altezza * 9 / 16, height: altezza)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .disabled(film.film.quadri.isEmpty)
        .accessibilityLabel(film.va ? "Ferma l'anteprima" : "Guarda l'anteprima")
    }
    @ViewBuilder private func foto(_ id: String, _ avanti: Double) -> some View {
        if let u = film.cartella?.appendingPathComponent(id + ".jpg"), let i = FotoScheda.grande(u) {
            Image(uiImage: i).resizable().scaledToFill().scaleEffect(1 + 0.04 * avanti).frame(width: altezza * 9 / 16, height: altezza).clipped()
        } else {
            ZStack { Color.black; Text("Figura non ancora pronta").font(.caption).foregroundStyle(.secondary) }
        }
    }

    private var comandi: some View {
        HStack(spacing: 12) {
            Slider(value: Binding(get: { film.t }, set: { film.vai($0) }), in: 0...max(0.1, film.film.durata)) { tocca in if tocca { film.ferma() } }
                .accessibilityLabel("Punto del video")
            Text(Animatico.orologio(film.t) + " / " + Animatico.orologio(film.film.durata)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Button { Task { await film.cambiaVoce(store, projectId) } } label: {
                Label("Voce", systemImage: film.conVoce ? "speaker.wave.2.fill" : "speaker.slash").font(.footnote)
            }
            .buttonStyle(.bordered).disabled(store.working || film.film.quadri.isEmpty)
            .accessibilityLabel(film.conVoce ? "Spegni la voce" : "Senti la voce")
        }
    }
}

/// Aperta dalla chat: si guarda, poi "Fallo".
struct AnteprimaVideoView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var schede = SchedeGiro.shared
    @Environment(\.dismiss) private var chiudi
    let projectId: UUID
    /// nil = "Fallo" qui non serve.
    var fallo: (() -> Void)? = nil
    @StateObject private var film = Proiettore()

    var body: some View {
        NavigationStack {
            GeometryReader { g in
                VStack(spacing: 12) {
                    AnteprimaAnimata(film: film, projectId: projectId, altezza: max(200, min(g.size.height - 170, (g.size.width - 32) * 16 / 9)))
                    if let a = schede.lavoro[projectId] { HStack { ProgressView(); Text(a).font(.footnote) } }
                    else if film.film.quadri.isEmpty { Text("L'anteprima arriva appena le figure sono pronte.").font(.footnote).foregroundStyle(.secondary) }
                    else { Text("Figure ferme: nel video vero si muovono.").font(.caption).foregroundStyle(.secondary) }
                    if let a = schede.avviso[projectId] { Text(a).font(.caption).foregroundStyle(.orange).lineLimit(2) }
                }
                .padding(.horizontal, 16).padding(.top, 8)
            }
            .safeAreaInset(edge: .bottom) {
                if let fallo {
                    VStack(spacing: 8) {
                        if let p = store.projects.first(where: { $0.id == projectId }) { AvvisoCorto(project: p) }
                        Button { film.ferma(); chiudi(); fallo() } label: { Text("Fallo").bold().frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).controlSize(.large)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10).background(.bar)
                }
            }
            .navigationTitle("Anteprima").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { chiudi() } } }
            .task(id: schede.giro) { film.carica(store, projectId) }
        }
    }
}

/// Una riga sola, sempre vicino a "Fallo" e "Pubblica": che cosa guardare prima di metterlo su YouTube. Il resto sta in Avvisi e fonti.
struct AvvisoCorto: View {
    let project: VideoProject
    var body: some View {
        if let t = Self.testo(project) { Label(t, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.orange).lineLimit(1).minimumScaleFactor(0.75) }
    }
    static func testo(_ p: VideoProject) -> String? {
        guard p.youtubeVideoId == nil else { return nil }
        let m = Pubblicazione.motivi(p)
        // i fatti prima di tutto: e' quello che puo' far danno
        if m.contains(.fatti) { return "Fatti non controllati: leggilo prima di pubblicare" }
        guard let x = m.first, x != .inProva else { return nil }
        if x == .delicato { return "Tema delicato: leggilo prima di pubblicare" }
        return x.testo.prefix(1).uppercased() + x.testo.dropFirst()
    }
}

/// Il video gia' fatto. `vai`: il punto della scena toccata.
struct VideoFinito: View {
    let url: URL
    var altezza: CGFloat = 380
    var vai: Double? = nil
    @State private var player: AVPlayer?
    /// Stesso nome ma file rifatto: si riapre.
    private var versione: String {
        let d = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
        return url.path + "\(d?.timeIntervalSince1970 ?? 0)"
    }
    var body: some View {
        VideoPlayer(player: player).frame(height: altezza).clipShape(RoundedRectangle(cornerRadius: 14))
            .task(id: versione) { player = AVPlayer(url: url) }
            .onChange(of: vai) { if let vai { player?.seek(to: CMTime(seconds: vai, preferredTimescale: 600)) } }
            .onDisappear { player?.pause() }
    }
}
