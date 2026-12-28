#!/usr/bin/env python3
"""YouTube finto per le prove: applica le regole della documentazione ufficiale (traduzioni sostituite, snippet svuotato, campi vietati)."""
import json, re, sys
from email.parser import BytesParser
from http.server import BaseHTTPRequestHandler, HTTPServer
import socket; socket.getfqdn = lambda n='': n   # su Mac cercare il nome del computer puo' prendere mezzo minuto
V = {"completo": {"snippet": {"title": "T", "description": "D", "tags": ["a"], "categoryId": "28", "defaultLanguage": "it", "thumbnails": {}}, "localizations": {"it": {"title": "T", "description": "D"}, "ja": {"title": "a mano", "description": "x"}}},
     "vecchio": {"snippet": {"title": "T", "description": "D", "tags": ["a"], "categoryId": "28", "channelId": "c"}}}
giri, tracce = 0, set()
class S(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, code, o):
        b = json.dumps(o).encode(); self.send_response(code); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def err(self, code, r): self.out(code, {"error": {"code": code, "errors": [{"reason": r}]}})
    def body(self): return self.rfile.read(int(self.headers.get("Content-Length") or 0))
    def do_GET(self):
        global giri
        i = re.search(r"id=(\w+)", self.path)[1]
        if "processingDetails" in self.path:
            giri += 1; return self.out(200, {"items": [{"processingDetails": {"processingStatus": "succeeded" if giri > 1 else "processing"}}]})
        self.out(200, {"items": [dict(V[i], id=i)] if i in V else []})
    def do_PUT(self):
        b = json.loads(self.body()); part = re.search(r"part=([\w,]+)", self.path)[1].split(","); v = V[b["id"]]
        if "snippet" in part:
            s = b["snippet"]
            if not s.get("title") or not s.get("categoryId"): return self.err(400, "invalidVideoMetadata")
            if set(s) - {"title", "description", "tags", "categoryId", "defaultLanguage", "defaultAudioLanguage"}: return self.err(400, "campoVietato")
            v["snippet"] = s
        if not v["snippet"].get("defaultLanguage"): return self.err(400, "defaultLanguageNotSetError")
        if any(len(x["title"]) > 100 or "<" in x["title"] for x in b["localizations"].values()): return self.err(400, "invalidVideoMetadata")
        v["localizations"] = b["localizations"]; self.out(200, v)
    def do_POST(self):
        b = self.body(); t = self.headers["Authorization"]
        if t == "Bearer senza": return self.err(403, "insufficientPermissions")
        if t == "Bearer finita": return self.err(403, "quotaExceeded")
        m = BytesParser().parsebytes(b"Content-Type: " + self.headers["Content-Type"].encode() + b"\r\n\r\n" + b).get_payload()
        s = json.loads(m[0].get_payload(decode=True)); srt = m[1].get_payload(decode=True).decode()
        if set(s) != {"snippet"} or set(s["snippet"]) != {"videoId", "language", "name"} or "-->" not in srt or len(m) != 2: return self.err(400, "invalidMetadata")
        k = tuple(sorted(s["snippet"].values()))
        if k in tracce: return self.err(409, "captionExists")
        tracce.add(k); self.out(200, {"id": "c", "ricevuto": srt})
h = HTTPServer(("127.0.0.1", 0), S); print(h.server_port, flush=True); h.serve_forever()
