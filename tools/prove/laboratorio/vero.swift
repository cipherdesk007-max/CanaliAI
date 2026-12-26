import Foundation

/// Otto compiti veri col modello vero (llama-server). Il giudizio e' nostro: un risultato atteso che il modello non vede.
func vero(_ server: String, _ banco: Banco, _ fuori: String?) async {
    struct C { var nome: String, scopo: String, dati: String, atteso: String?, scritte: [String] = [] }
    let compiti = [
        C(nome: "guadagno", scopo: "il guadagno totale: somma di (prezzo meno costo) per i pezzi venduti", dati: "{\"articoli\":[{\"nome\":\"penna\",\"prezzo\":3,\"costo\":1,\"pezzi\":10},{\"nome\":\"quaderno\",\"prezzo\":5.5,\"costo\":2,\"pezzi\":4}]}", atteso: "34"),
        C(nome: "classifica", scopo: "i nomi dei 2 video con piu' visualizzazioni, dal piu' visto", dati: "{\"video\":[{\"titolo\":\"Mare\",\"visite\":\"1.200\"},{\"titolo\":\"Luna\",\"visite\":\"15.300\"},{\"titolo\":\"Oro\",\"visite\":\"980\"},{\"titolo\":\"Vento\",\"visite\":\"4.050\"}]}", atteso: "[\"Luna\",\"Vento\"]"),
        C(nome: "tabella", scopo: "leggi la tabella CSV e dai la media dei voti di ogni materia, con un decimale, come oggetto materia: media", dati: "{\"csv\":\"materia;voto\\nStoria;7\\nArte;9\\nStoria;8\\nArte;6\"}", atteso: "{\"Storia\":7.5,\"Arte\":7.5}"),
        C(nome: "hashtag", scopo: "dal titolo fai una lista di hashtag minuscoli, uno per parola con piu' di 3 lettere", dati: "{\"titolo\":\"Perche il Mare diventa Blu ogni Sera\"}", atteso: "[\"#perche\",\"#mare\",\"#diventa\",\"#ogni\",\"#sera\"]"),
        C(nome: "srt", scopo: "sposta in avanti di 2 secondi tutti i sottotitoli e ridai il file SRT", dati: "{\"srt\":\"1\\n00:00:01,000 --> 00:00:02,500\\nCiao\\n\\n2\\n00:00:03,000 --> 00:00:04,000\\nmondo\\n\"}", atteso: "\"1\\n00:00:03,000 --> 00:00:04,500\\nCiao\\n\\n2\\n00:00:05,000 --> 00:00:06,000\\nmondo\\n\""),
        C(nome: "durata", scopo: "la durata totale dei video scritta come minuti:secondi", dati: "{\"secondi\":[45,62,38,120]}", atteso: "\"4:25\""),
        C(nome: "grafico", scopo: "grafico a barre che cresce, con il titolo in alto e i nomi sotto", dati: "{\"titolo\":\"Iscritti al mese\",\"nomi\":[\"Ott\",\"Nov\",\"Dic\"],\"valori\":[120,340,560]}", atteso: nil, scritte: ["Iscritti al mese", "Ott", "Dic"]),
        C(nome: "orbita", scopo: "un pianeta blu gira intorno al sole giallo al centro, con il titolo in alto e qualche stella", dati: "{\"titolo\":\"Un anno\"}", atteso: nil, scritte: ["Un anno"]),
    ]
    var buoni = 0
    for c in compiti {
        let i = Date()
        let lab = Laboratorio(scrivi: { s, p, tetto in
            struct R: Decodable { struct S: Decodable { struct M: Decodable { var content: String }; var message: M }; var choices: [S] }
            let corpo: [String: Any] = ["messages": [["role": "system", "content": s], ["role": "user", "content": p]], "max_tokens": tetto, "temperature": 0.3, "seed": 1, "cache_prompt": true, "chat_template_kwargs": ["enable_thinking": false]]
            return try JSONDecoder().decode(R.self, from: await manda(server + "/v1/chat/completions", JSONSerialization.data(withJSONObject: corpo), 900)).choices[0].message.content
        }, banco: banco)
        let e = await lab.crea(c.scopo, dati: Dato(json: c.dati)!, tipo: c.atteso == nil ? .disegno : .dati, scritte: c.scritte)
        var esito = "", codice = ""
        switch e {
        case .fatto(let p, let r):
            let giusto = c.atteso.map { Dato(json: $0)!.torna(r.dato) } ?? !r.immagini.isEmpty
            if giusto { buoni += 1 }
            esito = (giusto ? "OK" : "SBAGLIATO ma creduto buono: \(r.testo.prefix(160))") + " (correzioni \(p.correzioni))"; codice = p.codice
            if let fuori { for (k, x) in r.immagini.enumerated() { try? Data(base64Encoded: String(x.dropFirst(23)))?.write(to: URL(fileURLWithPath: "\(fuori)/\(c.nome)-\(k).jpg")) } }
        case .dubbio(let p, let r, let dom): esito = "DUBBIO, chiede (uscirebbe \(r.testo.prefix(80))): \(dom.suffix(160))"; codice = p.codice
        case .nonRiuscito(let m): esito = "NO: \(m)"
        }
        print("\(c.nome): \(esito) \(Int(Date().timeIntervalSince(i))) s")
        if let fuori { try? codice.write(toFile: "\(fuori)/\(c.nome).js", atomically: true, encoding: .utf8) }
    }
    print("MODELLO VERO: \(buoni) su \(compiti.count)")
}
