"""YouTube finto per le prove: applica le regole vere (documento "youtube v3" rev. 20261204), cioe' cancella quello che un update omette."""
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlparse, parse_qs
import socket; socket.getfqdn = lambda n='': n   # su Mac cercare il nome del computer puo' prendere mezzo minuto
canale = {"id": "UCmio", "snippet": {"title": "Animali", "description": "Vecchia"}, "contentDetails": {"relatedPlaylists": {"uploads": "UUmio"}},
          "brandingSettings": {"channel": {"title": "Animali", "description": "Vecchia", "keywords": "polpo", "country": "IT"}, "image": {}}}
video = {i: {"id": i, "snippet": {"title": "Il polpo", "description": "Tre cuori", "tags": ["polpo", "mare"], "categoryId": "15", "defaultAudioLanguage": "it"},
             "status": {"privacyStatus": "public"}, "localizations": {"it": {}, "en": {}}} for i in ("v1", "v2")}
liste = {"PL1": ("Mare", ["v2"])}
risposte = []
class S(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def manda(self, c, o):
        b = json.dumps(o).encode(); self.send_response(c); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def fai(self):
        u = urlparse(self.path); q = {k: v[0] for k, v in parse_qs(u.query).items()}; cosa = u.path.split("/")[-1]; m = self.command
        n = int(self.headers.get("Content-Length") or 0); c = json.loads(self.rfile.read(n)) if n else {}
        token = self.headers.get("Authorization", "").split(" ")[-1]
        if cosa in ("commentThreads", "comments") and token == "senza":
            return self.manda(403, {"error": {"errors": [{"reason": "insufficientPermissions"}]}})
        if m != "GET" and set(c) - {"id"} != set(q.get("part", "").split(",")): return self.manda(400, {"error": "part"})
        if cosa == "channels":
            if m == "GET": return self.manda(200, {"items": [canale]})
            n = c["brandingSettings"]["channel"]; canale["brandingSettings"]["channel"] = dict(n, defaultLanguage=n.get("defaultLanguage", "en")); return self.manda(200, canale)
        if cosa == "videos":
            if m == "GET" and q["part"] == "statistics": return self.manda(200, {"items": [{"id": i, "statistics": {"viewCount": str(1000 // (n + 1)), "likeCount": "1"}} for n, i in enumerate(q["id"].split(","))]})
            if m == "GET": return self.manda(200, {"items": [video[i] for i in q["id"].split(",") if i in video]})
            s = c["snippet"]
            if not s.get("title") or not s.get("categoryId"): return self.manda(400, {"error": "titolo o categoria"})
            video[c["id"]]["snippet"] = dict(s, defaultAudioLanguage=s.get("defaultAudioLanguage", "en-US")); return self.manda(200, video[c["id"]])
        if cosa == "playlists":
            if m == "GET": return self.manda(200, {"items": [{"id": k, "snippet": {"title": t}, "contentDetails": {"itemCount": len(v)}, "status": {"privacyStatus": "public"}} for k, (t, v) in liste.items()]})
            liste["PL2"] = (c["snippet"]["title"], []); return self.manda(200, {"id": "PL2"})
        if cosa == "playlistItems":
            if m == "GET": return self.manda(200, {"items": [{"contentDetails": {"videoId": v}} for v in (list(video) if q["playlistId"] == "UUmio" else liste[q["playlistId"]][1])]})
            liste[c["snippet"]["playlistId"]][1].append(c["snippet"]["resourceId"]["videoId"]); return self.manda(200, {})
        if cosa == "commentThreads":
            return self.manda(200, {"items": [{"snippet": {"videoId": "v1", "canReply": True, "topLevelComment": {"id": "c1", "snippet": {"textOriginal": "Bello", "authorDisplayName": "Ada"}}}, "replies": {"comments": risposte}}]})
        if cosa == "comments":
            risposte.append({"snippet": {"authorChannelId": {"value": "UCmio"}, "textOriginal": c["snippet"]["textOriginal"]}}); return self.manda(200, {})
        self.manda(404, {})
    do_GET = do_POST = do_PUT = fai
HTTPServer(("127.0.0.1", int(sys.argv[1])), S).serve_forever()
