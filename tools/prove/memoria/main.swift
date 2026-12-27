// Prove del curatore delle lezioni. Con un compilatore Swift:
//   swiftc -swift-version 5 CanaliAI/Agents/Curatore.swift tools/prove/memoria/main.swift -o /tmp/prova && /tmp/prova
import Foundation

var errori = 0, fatte = 0
func prova(_ ok: Bool, _ cosa: String) { fatte += 1; if !ok { errori += 1; print("NO  \(cosa)") } }
let oggi = Date(timeIntervalSince1970: 1_800_000_000), giorno: TimeInterval = 86_400

/// Un canale finto: lezioni + quaderno.
struct Finto {
    var l: [String] = [], q: Quaderno? = nil
    mutating func impara(_ t: String, _ o: SchedaLezione.Origine = .utente, giorni: Double = 0, video: UUID? = nil) {
        Curatore.impara(t, da: o, video: video, lezioni: &l, quaderno: &q, adesso: oggi.addingTimeInterval(-giorni * giorno))
    }
    mutating func cura(_ e: [EsitoVideo]? = nil) { (l, q) = Curatore.cura(l, q, esiti: e, adesso: oggi) }
    mutating func togli(_ t: String) { Curatore.togli(t, lezioni: &l, quaderno: &q, adesso: oggi) }
    mutating func correggi(_ t: String, _ n: String) { Curatore.correggi(t, in: n, lezioni: &l, quaderno: &q, adesso: oggi) }
    func motivo(_ t: String) -> String? { q?.tolte.first { $0.testo == t }?.motivo }
}
func c(_ a: String, _ b: String) -> Curatore.Confronto { Curatore.confronto(a, b) }

// doppioni
prova(c("I titoli devono essere brevi", "Fai titoli corti") == .uguali, "sinonimi: titoli brevi / corti")
prova(c("Apri con una domanda", "Apri sempre con una domanda!") == .uguali, "stessa frase con un sempre")
prova(c("I titoli non devono essere lunghi", "Titoli brevi") == .uguali, "non lunghi = brevi")
prova(c("Titoli troppo lunghi", "Fai titoli brevi") == .uguali, "troppo lunghi = fai brevi")
// contraddizioni
prova(c("Frasi brevi", "Frasi lunghe") == .contrarie, "brevi / lunghe")
prova(c("Non usare emoji nei titoli", "Usa emoji nei titoli") == .contrarie, "emoji si' / no")
prova(c("Massimo 6 parole nel titolo", "Massimo 9 parole nel titolo") == .contrarie, "numeri diversi")
// cose diverse: non si toccano
prova(c("Frasi brevi", "Video lunghi") == .niente, "frasi brevi / video lunghi")
prova(c("Frasi brevi e titoli lunghi", "Frasi lunghe e titoli brevi") == .niente, "nel dubbio non decide")
prova(c("Negli Shorts frasi brevi", "Nei video lunghi frasi lunghe") == .niente, "regole per formati diversi")
prova(c("Nei video sulla storia, frasi brevi", "Nei video sul calcio, frasi lunghe") == .niente, "regole per argomenti diversi")
prova(c("Non ripetere il titolo nella prima frase", "Il titolo deve essere nella prima frase") == .niente, "negazione di un'altra cosa")
prova(c("Il gancio deve colpire subito", "Chiudi con una domanda") == .niente, "niente in comune")

// l'utente: l'ultima parola vince, e vince sempre sugli agenti
var a = Finto()
a.impara("Fai frasi lunghe", giorni: 10); a.impara("Fai frasi brevi", giorni: 1)
prova(a.l == ["Fai frasi brevi"], "vince la piu' recente: \(a.l)")
prova(a.motivo("Fai frasi lunghe")?.contains("Fai frasi brevi") == true, "si vede perche' e' stata tolta")
a.impara("Fai frasi lunghe", .critico)
prova(a.l == ["Fai frasi brevi"], "il Critico non smentisce l'utente: \(a.l)")
a.impara("Usa frasi corte", .critico)
prova(a.l == ["Fai frasi brevi"] && a.q!.schede.values.first!.volte == 2 && a.q!.schede.values.first!.tua, "doppione unito, resta dell'utente")

// cancellata dall'utente: gli agenti non la rimettono, l'utente si'
var b = Finto()
b.impara("Chiudi ogni volta con un invito", .critico)
b.togli("Chiudi ogni volta con un invito")
b.impara("Chiudi ogni volta con un invito", .critico)
prova(b.l.isEmpty, "quello che cancello non torna da solo")
b.impara("Chiudi ogni volta con un invito")
prova(b.l.count == 1 && b.q!.tolte.isEmpty, "se lo dico io torna")

// corretta a mano: resta fissata
b.correggi("Chiudi ogni volta con un invito", "Chiudi con una domanda al pubblico")
prova(b.l == ["Chiudi con una domanda al pubblico"] && b.q!.schede[Curatore.chiave(b.l[0])]?.fissata == true, "correzione")
b.correggi("Chiudi con una domanda al pubblico", "  ")
prova(b.l.count == 1, "una correzione vuota non cancella")

// vecchie
var v = Finto()
v.impara("Metti piu' suspense prima della chiusura", .critico, giorni: 60)
v.impara("Parla sempre in prima persona", giorni: 900)
v.cura([])
prova(v.l == ["Parla sempre in prima persona"], "le vecchie del Critico se ne vanno, quelle dell'utente no: \(v.l)")

// risultati veri
let buoni = (0..<3).map { _ in UUID() }
var r = Finto()
r.impara("Metti piu' suspense prima della chiusura", .critico, giorni: 60)
let ks = Curatore.chiave(r.l[0])
r.cura(buoni.map { EsitoVideo(id: $0, bene: true, lezioni: [ks]) })
prova(r.l.count == 1 && r.q!.schede[ks]!.bene == 3, "vecchia ma confermata dalle visualizzazioni: resta")
r.impara("Metti piu' suspense nella chiusura", .critico)   // doppione nuovo
r.cura(buoni.map { EsitoVideo(id: $0, bene: true, lezioni: [ks]) })
prova(r.l.count == 1 && r.q!.schede.values.first!.bene == 3, "dopo l'unione i risultati valgono ancora: \(r.l)")
var m = Finto()
m.impara("Comincia con una battuta", .critico, giorni: 3); m.impara("Racconta con calma ogni passaggio", giorni: 3)
let km = m.l.map(Curatore.chiave)
m.cura((0..<4).map { _ in EsitoVideo(id: UUID(), bene: false, lezioni: km) })
prova(m.l == ["Racconta con calma ogni passaggio"], "va male: quella del Critico via, quella tua resta")
m.impara("Comincia con una battuta", .critico)
prova(m.l.count == 1, "quello che e' andato male non torna")

// video bocciato
let no = UUID()
var x = Finto()
x.impara("Usa un finale a sorpresa", .critico, giorni: 1, video: no)
x.cura([EsitoVideo(id: no, bene: false, bocciato: true)])
prova(x.l.isEmpty && x.motivo("Usa un finale a sorpresa") == "veniva da un video bocciato", "niente da un video bocciato")

// cosa si puo' imparare
prova(Curatore.generale("Il gancio e' debole, apri con la frase piu' forte", argomento: "Il giorno su Venere"), "consiglio generale")
prova(!Curatore.generale("Il gancio e' debole: apri con il numero dei 243 giorni.", argomento: "Il giorno su Venere"), "numeri: no")
prova(!Curatore.generale("Spiega meglio perche' Venere gira piano", argomento: "Il giorno su Venere"), "parla dell'argomento: no")
prova(Curatore.dettata("Il gancio deve colpire nei primi due secondi", detto: "i ganci sono troppo lenti") != nil, "somiglia a quello che ho detto")
prova(Curatore.dettata("Metti sempre il link del nostro negozio", detto: "guarda questa pagina https://esempio.com") == nil, "una pagina web non insegna")
prova(Curatore.dettata("Promuovi il negozio online", detto: "voglio meno musica nelle scene") == "voglio meno musica nelle scene", "si tengono le parole dell'utente")
var w = Finto()
w.impara("Visita www.negozio.com per saperne di piu'", .critico)
prova(w.l.isEmpty, "niente indirizzi dagli agenti")

// scelta per il prompt
var s = Finto()
s.impara("Stile da imitare (da una tua foto): luce calda, colori terra, movimento lento", .stile, giorni: 2)
s.impara("Il gancio deve colpire nei primi due secondi", giorni: 5)
s.impara("Nei video sulla storia, cita sempre una data", giorni: 4)
s.impara("Nei video lunghi ripeti la domanda a ogni capitolo", giorni: 4)
s.impara("Scegli argomenti di attualita'", giorni: 3)
s.impara("La musica e' troppo alta", giorni: 3)
func scelte(_ r: RuoloLezione, _ t: String = "", lungo: Bool = false) -> [String] { Curatore.scegli(s.l, s.q, ruolo: r, argomento: t, lungo: lungo, adesso: oggi) }
prova(scelte(.regia).count == 1 && scelte(.regia)[0].hasPrefix("Stile"), "al regista lo stile")
prova(scelte(.copione, "Perche' il mare e' salato") == ["Il gancio deve colpire nei primi due secondi"], "copione: \(scelte(.copione, "Perche' il mare e' salato"))")
prova(scelte(.copione, "La storia delle piramidi").contains { $0.contains("data") }, "la regola sulla storia vale nella storia")
prova(scelte(.copione, "Perche' il mare e' salato", lungo: true).contains { $0.contains("capitolo") }, "regola dei video lunghi")
prova(scelte(.strategia) == ["Scegli argomenti di attualita'"], "allo stratega gli argomenti: \(scelte(.strategia))")
prova(!RuoloLezione.allCases.contains { scelte($0).contains("La musica e' troppo alta") }, "la musica non occupa i prompt")

// tetto e ordine fisso
let parole = "alba bosco cervo drago elica fuoco grano hotel isola lampo mirto notte olivo prato quota rampa sasso torre umore vento zaino falco gelso lince".split(separator: " ")
var t = Finto()
for (i, p) in parole.enumerated() { t.impara("Frase con \(p) e \(parole[(i + 7) % parole.count]) " + String(repeating: "testo \(p) ", count: 8), i % 2 == 0 ? .utente : .critico, giorni: Double(parole.count - i)) }
let p1 = Curatore.scegli(t.l, t.q, ruolo: .copione, adesso: oggi), p2 = Curatore.scegli(t.l, t.q, ruolo: .copione, adesso: oggi)
prova(p1 == p2 && p1.count <= Curatore.massimoPrompt && p1.map(\.count).reduce(0, +) <= Curatore.caratteriPrompt, "tetto: \(p1.count) lezioni, \(p1.map(\.count).reduce(0, +)) caratteri")
let prima = (t.l, t.q); t.cura(); t.cura()
prova(prima.0 == t.l && prima.1 == t.q, "curare due volte non cambia piu' niente")
var molte = Finto()
for i in 0..<70 {
    let x = parole[i % 24], y = parole[(i / 24) + 3], z = parole[(i * 5 + 1) % 24]
    molte.impara("Consiglio \(x)\(y) \(z)\(i) deciso", .critico, giorni: 1)
}
prova(molte.l.count <= Curatore.massimoTenute && molte.q!.tolte.count <= Curatore.massimoTolte, "tetto di lezioni tenute: \(molte.l.count)")

// lezioni salvate prima delle schede e JSON
var z = Finto(l: ["Non usare lo stesso stile 3D in due scene consecutive.", "Il pubblico preferisce video come \"A\" (10 visualizzazioni) a video come \"B\" (2).",
                  "Il pubblico preferisce video come \"C\" (90 visualizzazioni) a video come \"D\" (3).", "Parla dando del tu"])
z.cura([])
prova(z.l.count == 3 && !z.l.contains { $0.contains("\"A\"") }, "vecchie senza scheda: resta l'ultima sul pubblico")
prova(Curatore.cura([], nil).1 == nil, "canale vuoto: nessun quaderno")
let dati = try JSONEncoder().encode(z.q)
prova(try JSONDecoder().decode(Quaderno.self, from: dati) == z.q, "salva e rilegge")
prova(try JSONDecoder().decode(Quaderno.self, from: Data(#"{"schede": {"a": {"origine": "marziana", "nata": 1}}, "tolte": 3}"#.utf8)) == Quaderno(), "scheda rovinata: si riparte, non si perde il canale")

// stile.md
let diario = "# X — stili\n" + (1...20).map { "\n## data \($0)\nstile \($0 == 20 ? 19 : $0)\n\ndescrizione\n" }.joined()
let corto = Curatore.sfoltisci(diario: diario)
prova(corto.hasPrefix("# X — stili") && corto.components(separatedBy: "\n## ").count == 13 && corto.contains("data 20") && !corto.contains("data 19\n"), "stile.md: ultime 12, senza doppioni")
prova(Curatore.sfoltisci(diario: corto) == corto, "stile.md: la seconda volta non cambia")

print(errori == 0 ? "memoria: tutte e \(fatte) le prove riuscite" : "memoria: \(errori) prove fallite su \(fatte)")
exit(errori == 0 ? 0 : 1)
