"""YouTube finto per lo studio delle tendenze: search.list (solo id) e videos.list. Conta le chiamate."""
import json, sys, datetime
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import urlparse, parse_qs
import socket; socket.getfqdn = lambda n='': n   # su Mac cercare il nome del computer puo' prendere mezzo minuto
ora = datetime.datetime.now(datetime.timezone.utc)
def v(i, t, canale, viste, giorni, tag=(), d="", dur="PT40S", lingua="it"):
    return i, {"id": i, "snippet": {"title": t, "channelTitle": canale, "description": d, "tags": list(tag), "publishedAt": (ora - datetime.timedelta(days=giorni)).strftime("%Y-%m-%dT18:00:00Z"), "liveBroadcastContent": "none",
               **({"defaultAudioLanguage": lingua} if lingua else {})}, "statistics": {"viewCount": str(viste)}, "contentDetails": {"duration": dur}}
V = dict([
    v("a1", "Perche' il polpo ha tre cuori? #animali", "MondoZoo", 900000, 9, ["polpo", "animali marini"], "Curiosit\u00e0 #animali #polpo #mondozoo #natura"),
    v("a2", "Perche' i gatti fanno le fusa?", "Fusa TV", 800000, 8, ["gatti", "animali marini"], "#animali #gatti #natura"),
    v("a3", "Cosa succede se un gatto cade?", "Bestie", 300000, 10, ["gatti"], "Animali #animali #gatti"),
    v("a4", "Gli animali del mare profondo", "Abissi", 100000, 20, ["animali marini"], "#animali #mareprofondo"),
    v("a5", "Il mare profondo e i suoi animali", "Bestie", 90000, 20, ["mare profondo"], "#mareprofondo #animali #tiktok"),
    v("a6", "Perche' il leone dorme? Animali", "Savana", 500000, 6, [], "#animali #tiktok"),
    v("a7", "Animali &amp; velocita'", "Corsa", 1000, 25, [], "#mondozoo"),
    v("en", "Why animals sleep", "Zoo EN", 9000000, 5, [], "#animals", lingua="en"),
    v("no", "La partita di ieri", "Calcio", 9900000, 5, [], "#calcio"),
])
conto = {"search": 0, "videos": 0, "ultima": {}}
class S(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        u = urlparse(self.path); q = {k: x[0] for k, x in parse_qs(u.query).items()}; cosa = u.path.split("/")[-1]
        code, o = 200, {}
        if cosa == "conto": o = conto
        elif q.get("q", "").startswith("rotta"): conto["search"] += 1; code, o = 403, {"error": {"errors": [{"reason": "quotaExceeded"}]}}
        elif cosa == "search": conto["search"] += 1; conto["ultima"] = q; o = {"items": [{"id": {"videoId": i}} for i in V]}
        elif cosa == "videos": conto["videos"] += 1; o = {"items": [V[i] for i in q["id"].split(",") if i in V]}
        b = json.dumps(o).encode(); self.send_response(code); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
h = HTTPServer(("127.0.0.1", 0), S); print(h.server_port, flush=True); h.serve_forever()
