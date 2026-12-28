"""Un finto YouTube per provare i caricamenti a pezzi (solo 127.0.0.1). /modo/<nome> sceglie come si comporta, /stato dice cosa e' arrivato."""
import json, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import socket; socket.getfqdn = lambda n='': n   # su Mac cercare il nome del computer puo' prendere mezzo minuto

M, S = {"modo": "bene", "fatto": False}, {}
ATTESO = bytes((i * 31) & 255 for i in range(256))


class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a): pass

    def di(self, codice, o=None, **h):
        c = json.dumps(o or {}).encode()
        self.send_response(codice)
        for k, v in dict(h, **{"Content-Length": len(c)}).items():
            self.send_header(k.replace("_", "-"), str(v))
        self.end_headers()
        self.wfile.write(c)

    def do_GET(self):
        if self.path.startswith("/modo/"):
            M.update(modo=self.path[6:], fatto=False)
            return self.di(200)
        buoni = sum(1 for s in S.values() if s["id"] and all(bytes(s["dati"][i:i + 256]) == ATTESO[:len(s["dati"][i:i + 256])] for i in range(0, len(s["dati"]), 256)))
        self.di(200, {"aperti": len(S), "finiti": sum(1 for s in S.values() if s["id"]), "buoni": buoni})

    def do_POST(self):
        self.rfile.read(int(self.headers["Content-Length"]))
        k = str(len(S) + 1)
        S[k] = {"tot": int(self.headers["X-Upload-Content-Length"]), "dati": bytearray(), "id": None}
        self.di(200, Location=f"http://127.0.0.1:{self.server.server_port}/s/{k}")

    def do_PUT(self):
        s, corpo, r = S[self.path[3:]], self.rfile.read(int(self.headers.get("Content-Length") or 0)), self.headers["Content-Range"]
        if M["modo"] == "scaduto" and not M["fatto"]:
            M["fatto"] = True
            return self.di(404)
        if s["id"]:
            return self.di(201, {"id": s["id"]})
        if not r.startswith("bytes */"):
            da = int(r[6:].split("-")[0])
            if da != len(s["dati"]):
                return self.di(400, {"error": "posizione sbagliata"})
            if M["modo"] == "quota" and da:
                return self.di(403, {"error": "quotaExceeded"})
            if M["modo"] == "cade" and da and not M["fatto"]:       # arriva solo una parte (multiplo di 256 KB), poi la rete cade
                M["fatto"] = True
                s["dati"] += corpo[:262_144 * 5]
                return self.close_connection_brusca()
            s["dati"] += corpo
            if len(s["dati"]) == s["tot"]:
                s["id"] = "video" + self.path[3:]
                if M["modo"] == "ultima":
                    return self.close_connection_brusca()
                return self.di(200, {"id": s["id"]})
        return self.di(308, **({"Range": f"bytes=0-{len(s['dati']) - 1}"} if s["dati"] else {}))

    def close_connection_brusca(self):
        self.close_connection = True
        self.connection.close()


ThreadingHTTPServer.handle_error = lambda *a: None      # il telefono che chiude il collegamento non e' un errore
s = ThreadingHTTPServer(("127.0.0.1", 0), H)
print(s.server_port, flush=True)
s.serve_forever()
