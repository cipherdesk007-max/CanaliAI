"""Finge la release del nostro progetto (/nostri/, con lo spostamento a un altro indirizzo come fa GitHub) e Hugging Face (/hf/). Scrive la porta."""
import hashlib, json, random, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import socket; socket.getfqdn = lambda n='': n   # su Mac cercare il nome del computer puo' prendere mezzo minuto
random.seed(7); DATI = random.randbytes(900_000)
TAGLI = [DATI[:400_000], DATI[400_000:800_000], DATI[800_000:]]
sha = lambda b: hashlib.sha256(b).hexdigest()
stato = {"guasto": "niente", "chieste": [], "usato": 0}

class S(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def testo(self, t, c=200):
        b = t.encode(); self.send_response(c); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        q = self.path[1:]
        if q.startswith("guasto/"): stato.update(guasto=q[7:], chieste=[], usato=0); return self.testo("")
        if q == "conto": return self.testo("\n".join(stato["chieste"]))
        base = f"http://127.0.0.1:{self.server.server_port}/"
        if q == "nostri/modelli.json":
            return self.testo(json.dumps({"x": {"base": "b", "licenza": "l", "byte": len(DATI), "file": [{"nome": "f", "byte": len(DATI), "sha": sha(DATI), "pezzi": [
                {"url": base + f"nostri/f.{i:02d}", "byte": len(t), "sha": sha(t)} for i, t in enumerate(TAGLI)]}]}}))
        if q.startswith("nostri/f."):      # GitHub rimanda sempre a un altro server
            self.send_response(302); self.send_header("Location", base + "cdn/" + q); self.send_header("Content-Length", "0"); self.end_headers(); return
        q = q.removeprefix("cdn/")
        if q == "hf/f": d = DATI
        elif q.startswith("nostri/f."): d = TAGLI[int(q[-2:])]
        else: return self.testo("no", 404)
        r = self.headers.get("Range"); da = int(r[6:].split("-")[0]) if r else 0
        stato["chieste"].append(f"{q} {da}")
        g, _, dove = stato["guasto"].partition(":"); g = g if not dove or dove == q else ""
        if g in ("404", "500"): return self.testo("no", int(g))
        if g == "muto": time.sleep(8); return
        if g == "rotto": d = d[:-3] + b"xyz"
        if g == "lungo": d += b"di troppo"
        if g == "senza-ripresa": r = None; da = 0
        pezzo = d[da:]
        self.send_response(206 if r else 200)
        if r: self.send_header("Content-Range", f"bytes {da}-{len(d) - 1}/{len(d)}")
        self.send_header("Content-Length", str(len(pezzo))); self.end_headers()
        if g == "cade" and not stato["usato"]: stato["usato"] = 1; self.wfile.write(pezzo[:150_000]); self.wfile.flush(); time.sleep(0.2); self.connection.close(); return
        try:
            for i in range(0, len(pezzo), 20_000):
                self.wfile.write(pezzo[i:i + 20_000])
                if g == "lento": self.wfile.flush(); time.sleep(0.1)
        except OSError: pass

s = ThreadingHTTPServer(("127.0.0.1", 0), S); print(s.server_port, flush=True); s.serve_forever()
