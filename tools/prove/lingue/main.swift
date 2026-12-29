// Prove senza telefono: testi delle copertine, traduzioni controllate, sottotitoli, tempi del doppiaggio. ./run.sh
import Foundation

var errori = 0, prove = 0
func check(_ ok: Bool, _ che: String, riga: Int = #line) { prove += 1; if !ok { errori += 1; print("KO riga \(riga): \(che)") } }

let righe = ["Il polpo ha tre cuori e nove cervelli.", "Il suo sangue è blu perché contiene rame.", "Vive in media 2 anni e pesa fino a 1.250 grammi.", "Non è velenoso per l'uomo.", "Iscriviti al canale per altri segreti del mare."]
let titolo = "Il polpo ha nove cervelli #Shorts"

// ---- copertina: la promessa deve stare nel copione
func ok(_ s: String) -> Bool { TestoCopertina.problema(s, righe: righe, titolo: titolo) == nil }
check(ok("NOVE CERVELLI"), "vero"); check(ok("Sangue blu"), "vero 2"); check(ok("Tre cuori?"), "domanda"); check(ok("1.250 grammi"), "numero")
check(!ok("10 CERVELLI"), "numero falso"); check(!ok("Polpo assassino"), "parola inventata"); check(!ok("Velenoso per l'uomo"), "negazione persa"); check(ok("Non è velenoso"), "negazione tenuta")
check(!ok("Sangue di nove cervelli rame"), "frasi mischiate/lungo"); check(!ok("Cuori di rame"), "due frasi diverse"); check(!ok("INCREDIBILE POLPO"), "esca"); check(!ok("Mai tre cuori"), "assoluto inventato")
check(!ok("Iscriviti al canale"), "invito"); check(!ok(""), "vuoto"); check(!ok("Polpo unico"), "unico non detto"); check(!ok("Vive 3 anni"), "3 anni")
check(TestoCopertina.pronto("Sangue blu", righe: righe, titolo: titolo)?.scena == 1, "scena della frase")
let ris = TestoCopertina.riserva(righe: righe, titolo: titolo, argomento: "polpo")
print("riserva:", ris.map { "\($0.parole) [\($0.scena)]" }); check(ris.count == 3, "tre riserve"); check(ris.allSatisfy { ok($0.parole) }, "riserve vere")
check(!TestoCopertina.riserva(righe: [], titolo: "", argomento: "Mario").isEmpty, "riserva mai vuota")
let giochi = TestoCopertina.riserva(righe: ["Super Mario 64 nasconde 120 stelle.", "Il castello di Peach ha 15 mondi segreti.", "Nel 1996 vendette 11 milioni di copie."], titolo: "Super Mario 64 nasconde 120 stelle", argomento: "Mario").map(\.parole)
print("riserva giochi:", giochi); check(giochi.contains("120 stelle") && !giochi.contains { $0.hasPrefix("64") || $0.hasPrefix("1996") }, "nomi e anni: \(giochi)")
check(TestoCopertina.leggi("1. NOVE CERVELLI\n2) Sangue blu\nciao\n- Tre cuori.") == ["NOVE CERVELLI", "Sangue blu", "Tre cuori"], "righe lette")

do {   // "PROVING VECCHIE": parole che italiane non sono
    let r = ["La cifratura da sola non basta a proteggere la connessione.", "Il provider usa ancora versioni vecchie del protocollo.", "Con il phishing il ladro ti chiede la password.", "Il ransomware blocca i file e il ransomware chiede soldi."], t = "Perché la cifratura non basta"
    func va(_ s: String) -> Bool { TestoCopertina.problema(s, righe: r, titolo: t) == nil }
    check(!va("PROVING VECCHIE") && TestoCopertina.straniera("PROVING VECCHIE", righe: r, titolo: t) == "proving", "parola inglese inventata")
    check(va("VERSIONI VECCHIE") && va("PROVIDER, VERSIONI VECCHIE") && va("Phishing e password") && va("Versione vecchia"), "parole del video, prestiti e altre forme")
    check(TestoCopertina.straniera("Proving vecchie", righe: r + ["Proving vecchie versioni e' un rischio."], titolo: t) == "proving", "inglese scritto nel copione una volta sola")
    check(TestoCopertina.straniera("Proving it", righe: ["This is the way that you are proving it to the world."], titolo: "How to prove it") == nil, "in inglese non si tocca")
}

// ---- numeri, nomi, lingua
let it = Traduttore.lingua("it-IT")!, en = Traduttore.lingua("en")!, es = Traduttore.lingua("es")!, ja = Traduttore.lingua("ja")!, ar = Traduttore.lingua("ar")!
check(Traduttore.numeri("1.250, 1,250 e 1 250; 3,5 e 3.5; 10:30") == ["1250", "1250", "1250", "3.5", "3.5", "10:30"], "\(Traduttore.numeri("1.250, 1,250 e 1 250; 3,5 e 3.5; 10:30"))")
check(Traduttore.numeri("12.345.678 e ٢٥") == ["12345678", "25"], "\(Traduttore.numeri("12.345.678 e ٢٥"))")
func g(_ a: String, _ b: String, _ l: Traduttore.Lingua = en) -> [String] { Traduttore.problemi(a, b, da: it, a: l) }
check(g(righe[2], "It lives for 2 years on average and weighs up to 1,250 grams.").isEmpty, "\(g(righe[2], "It lives for 2 years on average and weighs up to 1,250 grams."))")
check(!g(righe[2], "It lives for 2 years on average and weighs up to 1,520 grams.").isEmpty, "numero cambiato")
check(g("Il polpo ha tre cuori.", "The octopus has 3 hearts.").isEmpty, "\(g("Il polpo ha tre cuori.", "The octopus has 3 hearts."))"); check(!g("Il polpo ha tre cuori.", "The octopus has 5 hearts.").isEmpty, "5 cuori")
check(g("Nel 1985 Shigeru Miyamoto creò Super Mario in Giappone.", "In 1985 Shigeru Miyamoto created Super Mario in Japan.").isEmpty, "\(g("Nel 1985 Shigeru Miyamoto creò Super Mario in Giappone.", "In 1985 Shigeru Miyamoto created Super Mario in Japan."))")
check(!g("Nel 1985 Shigeru Miyamoto creò Super Mario.", "In 1985 a Japanese designer created Super Luigi.").isEmpty, "nome perso")
check(g("La sonda è arrivata su Venere e poi sulla Terra.", "The probe reached Venus and then Earth.").isEmpty, "\(g("La sonda è arrivata su Venere e poi sulla Terra.", "The probe reached Venus and then Earth."))")
check(!g(righe[1], righe[1]).isEmpty, "non tradotta"); check(!g(righe[1], "Su sangre es azul porque contiene cobre y es de color muy raro.").isEmpty, "lingua sbagliata")
check(!g(righe[1], "Blue.").isEmpty, "troppo corta"); check(!g("Guarda #spazio qui dentro", "Look inside here").isEmpty, "hashtag perso")
check(g("Il polpo ha 3 cuori.", "タコには心臓が3つあります。", ja).isEmpty, "\(g("Il polpo ha 3 cuori.", "タコには心臓が3つあります。", ja))")
check(Traduttore.riconosci("タコには心臓があります") == "ja" && Traduttore.riconosci("الأخطبوط لديه ثلاثة قلوب") == "ar" && Traduttore.riconosci("Осьминог имеет три сердца") == "ru", "alfabeti")
for (l, t) in ["it": "Il polpo ha tre cuori e il suo sangue è blu perché contiene rame", "en": "The octopus has three hearts and its blood is blue because it contains copper", "es": "El pulpo tiene tres corazones y su sangre es azul porque contiene cobre", "fr": "Le poulpe a trois cœurs et son sang est bleu car il contient du cuivre", "de": "Der Oktopus hat drei Herzen und sein Blut ist blau weil es Kupfer enthält", "pt": "O polvo tem três corações e o seu sangue é azul porque contém cobre", "nl": "De octopus heeft drie harten en het bloed is blauw omdat er koper in zit", "pl": "Ośmiornica ma trzy serca i jest niebieska, bo w jej krwi nie ma żelaza", "ro": "Caracatița are trei inimi și sângele este albastru pentru că nu are fier", "tr": "Ahtapotun üç kalbi var ve bu kan mavi çünkü çok bakır içerir", "id": "Gurita memiliki tiga jantung dan darahnya biru karena ini tidak mengandung besi"] { check(Traduttore.riconosci(t) == l, "lingua \(l): \(Traduttore.riconosci(t) ?? "nil")") }

// ---- un video intero con un modello finto che sbaglia
var p = VideoProject(channelId: UUID(), topic: "polpo"); p.youtubeTitle = titolo
p.description = "Il polpo è un animale sorprendente.\n\nScopri i suoi segreti con noi! #polpo #mare"
p.shots = righe.map { var s = Shot(); s.narration = $0; s.duration = 4; s.speech = 3; return s }
let giusto: [String: String] = ["Il polpo ha nove cervelli": "The octopus has nine brains", "Il polpo è un animale sorprendente.": "The octopus is a surprising animal.", "Scopri i suoi segreti con noi!": "Discover its secrets with us!",
    righe[0]: "The octopus has three hearts and nine brains.", righe[1]: "Its blood is blue because it contains copper.", righe[2]: "It lives 2 years on average and weighs up to 1,250 grams.", righe[3]: "It is not poisonous to humans.", righe[4]: "Subscribe to the channel for more secrets of the sea."]
func finto(_ prompt: String, sbaglia: (Int, String) -> String?) -> String {
    prompt.split(separator: "\n").compactMap { r -> String? in
        guard let q = r.range(of: #"^\d+\| "#, options: .regularExpression), let n = Int(r[q].dropLast(2)) else { return nil }
        let f = String(r[q.upperBound...]); return "\(n)| " + (sbaglia(n, f) ?? giusto[f] ?? "???")
    }.joined(separator: "\n")
}
var c = Channel(title: "Glitch"); c.lingueExtra = ["en", "it", "en", "xx"]
check(Traduttore.richieste(c).map(\.id) == ["en"], "lingue richieste")
let sem = DispatchSemaphore(value: 0)
Task {
    var giri = 0
    let t = try await Traduttore.traduci(p, da: it, a: en) { _, q in giri += 1; let primo = giri == 1; return finto(q) { n, f in primo && f == righe[2] ? "It weighs 9,999 grams" : nil } }
    check(t.problemi.isEmpty, "\(t.problemi)"); check(giri == 2, "si richiede solo la riga sbagliata: \(giri)"); check(t.titolo == "The octopus has nine brains #Shorts", t.titolo)
    check(t.descrizione == "The octopus is a surprising animal.\n\nDiscover its secrets with us! #polpo #mare", t.descrizione); check(t.righe.count == 5, "righe")
    var q = p; q.traduzioni = [t]; check(Traduttore.buone(q, c).count == 1 && Traduttore.mancanti(q, c).isEmpty, "buona"); q.shots[0].narration += " Davvero."; check(Traduttore.buone(q, c).isEmpty && Traduttore.mancanti(q, c).count == 1, "testo cambiato = da rifare")
    let u = try await Traduttore.traduci(p, da: it, a: en) { _, q in finto(q) { _, f in f == righe[1] ? righe[1] : nil } }
    check(u.problemi.contains { $0.contains("frase 2") }, "una frase non tradotta blocca: \(u.problemi)"); q = p; q.traduzioni = [u]; check(Traduttore.buone(q, c).isEmpty, "non caricabile"); check(Traduttore.mancanti(q, c).isEmpty, "non riprova all'infinito")
    let v = try await Traduttore.traduci(p, da: it, a: es) { _, q in finto(q) { _, _ in nil } }; check(!v.problemi.isEmpty, "inglese al posto dello spagnolo")
    let z = try await Traduttore.traduci(p, da: it, a: en) { _, _ in "Certo! Ecco la traduzione." }; check(!z.problemi.isEmpty && z.righe.count == 5, "risposta inutile")
    // video lungo: capitoli tradotti con gli stessi minuti
    var l = p; l.kind = .long; l.chapters = ["Il corpo", "Il sangue", "La vita"]; l.shots = (0..<6).map { var s = Shot(); s.narration = righe[$0 % 4]; s.duration = 8; s.chapter = $0 / 2; return s }
    var tl = Traduzione(lingua: "en", impronta: ""); tl.descrizione = "About the octopus."; tl.capitoli = ["The body", "The blood", "Life"]
    let d = Traduttore.descrizione(tl, l); check(d.contains("Chapters:\n0:00 The body\n0:16 The blood\n0:32 Life"), d); check(d.contains(VoiceDisclosure.english), "nota AI")

    // ---- sottotitoli
    var s0 = p.shots; s0[0].wordTimes = [0.2, 0.4, 0.9, 1.2, 1.8, 2.0, 2.3, 2.6]
    s0[1].narration = "Questa frase e' molto piu' lunga delle altre, quindi va divisa in piu' pezzi: ogni pezzo ha al massimo due righe e segue la voce senza correre mai troppo avanti."; s0[1].duration = 12; s0[1].speech = 11
    for (tr, li) in [(nil, "it"), (["The octopus has three hearts and nine brains.", "This sentence is much longer than the others, so it is split into several pieces: each one has two lines at most and follows the voice.", "It lives 2 years.", "Not poisonous.", ""], "en"), (["タコには三つの心臓と九つの脳があります。", "この文は他の文よりずっと長いので、いくつかの部分に分けられます。それぞれの部分は最大二行で、声に合わせて進みます。", "二年生きます。", "毒はありません。", ""], "ja")] as [([String]?, String)] {
        let z = Sottotitoli.pezzi(s0, tradotte: tr, lingua: li), testo = Sottotitoli.srt(z); if li == "en" { print(testo) }
        check(z.allSatisfy { $0.fine > $0.inizio }, "\(li): durata"); check(zip(z, z.dropFirst()).allSatisfy { $0.fine <= $1.inizio + 0.001 }, "\(li): sovrapposti"); check(z.allSatisfy { $0.testo.split(separator: "\n").count <= 2 && $0.testo.split(separator: "\n").allSatisfy { $0.count <= (li == "ja" ? 18 : 42) } }, "\(li): righe \(z.map(\.testo))")
        check(z.last!.fine <= s0.reduce(0) { $0 + $1.duration }, "\(li): oltre la fine")
        let tutto = (tr ?? s0.map(\.narration)).joined().filter { !$0.isWhitespace }; check(z.map(\.testo).joined().filter { !$0.isWhitespace } == tutto, "\(li): parole perse")
    }
    check(Sottotitoli.pezzi(s0, lingua: "it")[0].inizio == 0.2, "parte con la prima parola"); check(Sottotitoli.ora(3725.0456) == "01:02:05,046", Sottotitoli.ora(3725.0456))

    // ---- file vecchi: i campi nuovi mancano e si leggono lo stesso
    let vecchio = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","channelId":"6F9619FF-8B86-D011-B42D-00C04FC964FF","topic":"x"}"#
    var o = try JSONSerialization.jsonObject(with: JSONEncoder().encode(VideoProject(channelId: UUID(), topic: "x"))) as! [String: Any]; for k in ["copertina", "traduzioni", "cartella", "daFinire", "tentativi"] { o[k] = nil }
    check((try? JSONDecoder().decode(VideoProject.self, from: JSONSerialization.data(withJSONObject: o))) != nil, "progetto vecchio"); _ = vecchio
    // ---- i nomi propri che la voce sbaglia: giusti nel testo detto (telefono e Mac), intatti nei sottotitoli e nelle altre lingue
    let nomi = "La piramide di Cheope, l'opera d'Euclide e di ERATOSTENE.", detto = "La piramide di Kéope, l'opera d'Euclìde e di Eratòstene.", dette = SpeechText.tokens(nomi, language: "it-IT")
    check(dette.map(\.spoken).joined(separator: " ") == detto, "nomi detti: \(dette.map(\.spoken))"); check(dette.map(\.caption).joined(separator: " ") == nomi, "nomi nei sottotitoli")
    check(ItalianTextNormalizer.tokens(nomi).map(\.spoken).joined(separator: " ") == detto && ItalianTextNormalizer.tokens(detto).map(\.spoken).joined(separator: " ") == detto, "nomi: il normalizzatore, anche passandoci due volte")
    check(SpeechText.tokens("Cheope Euclide", language: "es-ES").map(\.spoken) == ["Cheope", "Euclide"] && SpeechText.tokens("Chèope Pitagora", language: "it-IT").map(\.spoken) == ["Chèope", "Pitagora"], "nomi: altre lingue, accenti gia' scritti e nomi che vanno bene restano")
    try await proveDoppiaggio()
    print("lingue: \(prove) prove, errori: \(errori)"); exit(errori == 0 ? 0 : 1)
}
sem.wait()
