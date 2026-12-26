import Foundation
// bash tools/prove/caricamenti/prova.sh   (SWC = il comando swiftc)
var male = 0, fatte = 0
func prova(_ n: String, _ ok: Bool) { print(ok ? "ok  " : "NO  ", n); fatte += 1; if !ok { male += 1 } }
func ms(_ n: UInt64) async { try? await Task.sleep(nanoseconds: n * 1_000_000) }

@MainActor func via() async {
    let s = AppStore(); var c = Channel(title: "Canale"); c.youtubeChannelId = "UC1"; c.audioDoppiato = true; s.channels = [c]
    func v(_ t: String) -> VideoProject {
        var p = VideoProject(channelId: c.id, topic: t); p.youtubeTitle = t; p.status = .rendered; p.videoFile = "\(t).mp4"; p.factsChecked = true
        var h = Shot(style: .reveal, narration: "Testo vero di \(t) con parole diverse"); h.duration = 3; p.shots = [h]; return p
    }
    func da(_ id: UUID) -> VideoProject { s.projects.first { $0.id == id }! }
    typealias Y = YouTubeAPI

    // l'autopilota carica l'elenco; intanto si pubblica a mano il secondo, si cambia il terzo e si cancella il quarto
    let a = v("Alfa vulcani"), b = v("Beta oceani"), g = v("Gamma deserti"), d = v("Delta foreste"); s.projects = [a, b, g, d]
    let auto = Task { await s.uploadPending(channel: c) }
    await ms(100)
    s.modifica(g.id) { $0.youtubeTitle = "Gamma ghiacciai" }
    s.projects.removeAll { $0.id == d.id }
    await s.upload(b)
    await auto.value
    prova("ogni video una volta sola, con l'ultimo titolo: \(Y.caricati)", Y.caricati.sorted() == ["Alfa vulcani", "Beta oceani", "Gamma ghiacciai"])
    prova("tutti segnati online, quello cancellato non torna", s.projects.count == 3 && s.projects.allSatisfy { $0.status == .uploaded && $0.youtubeVideoId != nil } && s.inCaricamento.isEmpty)

    // due tocchi insieme, e uno su un video gia' online
    let e = v("Epsilon"); s.projects.append(e); Y.caricati = []
    async let uno: Void = s.upload(e); async let due: Void = s.upload(e); _ = await (uno, due)
    await s.upload(e)
    prova("due tocchi e un terzo dopo: un caricamento, e lo dice", Y.caricati == ["Epsilon"] && s.errorMessage?.contains("gia' su YouTube") == true)

    // modifiche nella scheda Video durante il caricamento
    let z = v("Zeta"); s.projects.append(z); s.preparaSec = 0.2; Y.caricati = []
    let t = Task { await s.upload(z) }
    await ms(80); s.modifica(z.id) { $0.youtubeTitle = "Zeta nuova" }
    await ms(250); s.modifica(z.id) { $0.voto = 1 }
    await t.value
    prova("titolo cambiato durante la preparazione: va online quello nuovo", Y.caricati == ["Zeta nuova"] && da(z.id).youtubeTitle == "Zeta nuova" && da(z.id).voto == 1 && da(z.id).status == .uploaded)
    // testo cambiato mentre si prepara, e per quello nuovo serve l'ok: non parte e resta pronto; l'orario passato si sposta e resta scritto
    var h = v("Eta"); h.publishAt = Date().addingTimeInterval(-3600); s.projects.append(h); Y.caricati = []
    let t2 = Task { await s.upload(h) }
    await ms(80); s.modifica(h.id) { $0.youtubeTitle = "Eta cambiata" }; s.ferma = true; await t2.value
    prova("cambiato e da confermare: niente caricamento", Y.caricati.isEmpty && da(h.id).status == .rendered && da(h.id).publishAt! > Date() && s.busy == nil && s.inCaricamento.isEmpty)
    s.ferma = false; await s.upload(da(h.id)); prova("poi si carica con l'orario nuovo", Y.caricati == ["Eta cambiata"] && da(h.id).publishAt! > Date())
    s.preparaSec = 0

    // rete caduta: torna pronto e si puo' riprovare
    let r = v("Rho"); s.projects.append(r); Y.rotto = true; Y.caricati = []; await s.upload(r)
    let caduto = da(r.id).status == .rendered && da(r.id).lastError != nil && s.busy == nil
    Y.rotto = false; await s.upload(r)
    prova("non riuscito: torna pronto e il secondo tentativo va", caduto && Y.caricati == ["Rho"])

    // copertine di un video del Mac mentre un caricamento finisce
    let m = v("Dal Mac"), k = v("Kappa"); s.projects += [m, k]; Y.secondi = 0.3; s.copertineSec = 0.8
    let su = Task { await s.upload(k) }; await ms(50)
    let mac = Task { await s.copertineSeMancano(m.id) }
    await ms(100); prova("la scritta resta quella del caricamento", s.busy == "Caricamento su Canale")
    await su.value; await mac.value
    prova("finito tutto l'app e' libera", s.busy == nil)

    // il contrario: le copertine cominciano per prime, poi parte e finisce dopo un lavoro che possiede la scritta
    let n = v("Dal Mac 2"); s.projects.append(n); s.copertineSec = 0.2
    let mac2 = Task { await s.copertineSeMancano(n.id) }; await ms(50)
    prova("copertine da sole: si vedono", s.busy == "Preparo le copertine")
    s.busy = "Rendering X"; await mac2.value
    prova("non toglie la scritta di un altro", s.busy == "Rendering X"); s.busy = nil

    // nel rendering la scritta cambia ma resta del rendering
    s.busy = "Rendering Y"; var y = v("Ypsilon"); let ren = Task { await s.dopoIlVideo(&y, channel: c, nelRendering: true) }
    await ms(50); let durante = s.busy; await ren.value
    prova("nel rendering: copertine e audio si leggono, la toglie chi rende", durante == "Preparo le copertine" && s.busy == "Audio in inglese")
}
await via()
print(male == 0 ? "caricamenti: tutte e \(fatte) le prove riuscite" : "\(male) prove fallite")
exit(male == 0 ? 0 : 1)
