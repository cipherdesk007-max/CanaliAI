import Foundation

/// Il file canaliai.json (Archivio) con un canale e un progetto. Servono tutti i campi non facoltativi di Models.swift:
/// se ne aggiungi uno nell'app, aggiungilo anche qui (lo controlla tools/telefono/copione.sh, anche senza Mac).
enum Copione {
    static let canale = "00000000-0000-4000-8000-0000000000CA"
    /// La chat ferma su "Vado avanti lo stesso?", com'e' dopo una domanda che le fonti non confermano: nel simulatore non c'e' un modello che ci arrivi da solo.
    static func chat(domanda: String, messaggio: String) -> [[String: Any]] {
        let azione: [String: Any] = ["name": "crea_short", "channel": "Canale di prova", "topic": domanda, "value": "avanti lo stesso"]
        return [["id": messaggio, "fromUser": false, "date": Date().timeIntervalSinceReferenceDate,
                 "text": "Mi sono fermato. Nelle fonti non trovo conferma di quello che la domanda da' per vero.\nVado avanti lo stesso?",
                 "tasti": ["tipo": "domanda", "voci": [["testo": "Vai avanti lo stesso", "frase": "si'"], ["testo": "Lascia stare", "frase": "no"]],
                           "cosa": ["crea": ["_0": azione, "detto": "fammi uno Short: " + domanda] as [String: Any]]] as [String: Any]]]
    }
    static func db(id: String, titolo: String, look: String, frasi: [(String, String)]) -> [String: Any] {
        let colori = ["bg": "#e9e4db", "a": "#d3213a", "b": "#1c4163"]
        let stili = ["reveal", "orbs", "turntable"], forme = ["sphere", "crystal", "torus"]
        return [
            "channels": [[
                "id": canale, "youtubeChannelId": "", "title": "Canale di prova", "thumbnailURL": "", "accountEmail": "",
                "niche": "animali", "tone": "chiaro", "language": "it-IT",
                // una voce di Apple: quella naturale vorrebbe scaricare 400 MB
                "voiceIdentifier": "com.apple.voice.compact.it-IT.Alice",
                "palette": colori, "format": "vertical", "privacy": "private", "videosPerDay": 1, "music": true,
                "lessons": [String](), "autopilot": false,
            ] as [String: Any]],
            "projects": [[
                "id": id, "channelId": canale, "topic": titolo, "youtubeTitle": titolo + " #Shorts", "description": "Prova automatica.",
                "tags": ["prova"], "palette": colori, "format": "vertical", "seed": 7, "status": "draft", "look": look, "lookVariant": 0,
                "createdAt": Date().timeIntervalSinceReferenceDate, "prompts": [String: String](),
                "shots": frasi.enumerated().map { i, f in
                    ["id": "00000000-0000-4000-8000-00000000000\(i)", "style": stili[i % 3], "hero": forme[i % 3], "narration": f.0,
                     "title": f.1, "subtitle": "", "duration": 3, "speech": 0] as [String: Any]
                },
            ] as [String: Any]],
        ]
    }
}
