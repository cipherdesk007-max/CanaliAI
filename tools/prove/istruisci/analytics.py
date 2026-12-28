"""Finto YouTube Analytics (solo 127.0.0.1), con la forma delle risposte del documento ufficiale. Risponde 400 se la richiesta non ha quello che il documento pretende."""
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse
import socket; socket.getfqdn = lambda n='': n   # su Mac cercare il nome del computer puo' prendere mezzo minuto


class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass

    def di(self, c, o):
        b = json.dumps(o).encode()
        self.send_response(c); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)

    def do_GET(self):
        u = urlparse(self.path); q = {k: v[0] for k, v in parse_qs(u.query).items()}
        if u.path != "/v2/reports": return self.di(200, {"items": []})
        def t(nomi, righe): self.di(200, {"kind": "youtubeAnalytics#resultTable", "columnHeaders": [{"name": n} for n in nomi], "rows": righe})
        if q.get("ids") != "channel==MINE" or "startDate" not in q or "endDate" not in q: return self.di(400, {})
        d = q.get("dimensions")
        if d == "video":
            if q.get("sort") != "-views" or int(q.get("maxResults", 999)) > 200: return self.di(400, {})
            return t(["video", "views", "averageViewPercentage", "averageViewDuration", "subscribersGained"], [[v, 1200, 62.4, 21, 5] for v in q["filters"].split("==")[1].split(",")])
        if d == "elapsedVideoTimeRatio":
            return t([d, "audienceWatchRatio"], [[i / 100, 1.0 if i < 50 else 0.6] for i in range(1, 101)])
        if d == "insightTrafficSourceDetail" and "YT_SEARCH" in q.get("filters", ""):
            return t([d, "views"], [["perche il polpo ha tre cuori", 90], ["ricetta polpo e patate", 40]])
        self.di(400, {})


s = ThreadingHTTPServer(("127.0.0.1", 0), H); print(s.server_port, flush=True); s.serve_forever()
