"""Scrive su stdout un database, una chat e un accesso con TUTTI i campi mai usati dall'app: ogni versione vecchia ne tiene i suoi.
Dati inventati."""
import json, sys
C = ["11111111-1111-4111-8111-11111111111%d" % i for i in range(3)]
P = ["22222222-2222-4222-8222-22222222222%d" % i for i in range(4)]
M = ["33333333-3333-4333-8333-33333333333%d" % i for i in range(4)]
neon = {"bg": "#04050a", "a": "#2de2ff", "b": "#ff2d95"}
rec = {"system": "Sei lo sceneggiatore. Rispondi in JSON.", "prompt": "Argomento: perche' il mare e' salato?\n\"virgolette\" e accenti: perché, città 👍"}


def canale(i, titolo, collegato, **k):
    return dict({"id": C[i], "youtubeChannelId": "UCfinto%d" % i if collegato else "", "title": titolo, "thumbnailURL": "", "accountEmail": "prova%d@esempio.it" % i if collegato else "",
                 "niche": "curiosita' sul mare", "tone": "chiaro", "language": "it-IT", "voiceIdentifier": "supertonic:F1" if i else "", "palette": neon, "format": "vertical",
                 "privacy": "private", "videosPerDay": 2, "music": True, "lessons": ["Frasi piu' corte all'inizio", "Niente domande nel titolo"], "autopilot": bool(i),
                 "mix": "both", "plan": ["Perche' il cielo e' blu", "Le maree"], "brief": "Parla ai ragazzi", "look": "nature", "lookLocked": True, "allowedLooks": ["nature", "cinematic"],
                 "brandPalette": False, "defaultMood": "calm"}, **k)


def scena(n, **k):
    return dict({"id": "44444444-4444-4444-8444-%012d" % n, "style": "reveal", "hero": "sphere", "narration": "Il mare e' salato per colpa dei fiumi.", "title": "Mare salato", "subtitle": "",
                 "duration": 4.5, "speech": 3.9, "chapter": 0, "wordTimes": [0, 0.3, 0.8], "object": "onda", "data": {"type": "counter", "value": 35, "unit": "g", "label": "sale per litro",
                 "prefix": "", "year": False, "items": [{"label": "sale", "value": 35}]}, "facts": [0]}, **k)


def video(i, c, stato, **k):
    return dict({"id": P[i], "channelId": C[c], "topic": "Perche' il mare e' salato", "youtubeTitle": "Il mare e' salato: ecco perche'", "description": "Fonti in fondo.", "tags": ["mare", "scienza"],
                 "shots": [scena(i * 10), scena(i * 10 + 1, style="orbs")], "palette": neon, "format": "vertical", "seed": 7 + i, "status": stato, "createdAt": 780000000.25 + i, "prompts": {"Sceneggiatore": rec},
                 "kind": "short", "chapters": ["Inizio"], "look": "nature", "lookVariant": 1, "mood": "calm", "hookType": "domanda", "brandPalette": False, "lookReasons": ["parla di mare"],
                 "audioSignature": "a1", "factsChecked": True}, **k)


db = {"channels": [canale(0, "Mare Prova", True), canale(1, "Spazio Prova", True), canale(2, "Bozza Prova", False)],
      "projects": [video(0, 0, "rendered", videoFile=P[0] + ".mp4", thumbnailFile=P[0] + ".jpg"),
                   video(1, 0, "uploaded", videoFile=P[1] + ".mp4", thumbnailFile=P[1] + ".jpg", youtubeVideoId="finto", views=1200, likes=40, publishAt=780100000),
                   video(2, 1, "draft"), video(3, 1, "failed", lastError="rete assente")]}
chat = [{"id": M[0], "fromUser": True, "text": "fammi un video sul mare", "date": 780000001.5},
        {"id": M[1], "fromUser": False, "text": "Fatto. E' nella scheda Video.", "projectId": P[0], "date": 780000002, "record": rec, "answer": "{\"reply\":\"ok\"}", "rating": 1},
        {"id": M[2], "fromUser": False, "text": "Guardo questa pagina", "link": "https://esempio.it/mare", "image": "Canali/Mare Prova/copertina.jpg", "date": 780000003},
        {"id": M[3], "fromUser": True, "text": "usa questa foto", "date": 780000004, "media": [{"id": M[3], "video": False, "anteprima": "Esempi/foto-mare.jpg", "fotogrammi": ["Esempi/foto-mare.jpg"]}]}]
tokens = {"accessToken": "finto-accesso", "refreshToken": "finto-rinnovo", "expiry": 780000000, "email": "prova@esempio.it"}
json.dump({"db": db, "chat": chat, "tokens": tokens}, sys.stdout)
