import Foundation

/// Il file canaliai.json (AppStore.DB) con un canale e un progetto. Servono tutti i campi non facoltativi di Models.swift:
/// se ne aggiungi uno nell'app, aggiungilo anche qui (lo controlla tools/telefono/copione.sh, anche senza Mac).
enum Copione {
    static func db(id: String, titolo: String, look: String, frasi: [(String, String)]) -> [String: Any] {
        let canale = "00000000-0000-4000-8000-0000000000CA"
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
