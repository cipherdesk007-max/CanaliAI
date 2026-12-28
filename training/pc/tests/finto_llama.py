#!/usr/bin/env python3
"""Un llama-server finto: ascolta sul file socket e risponde a pezzi, ripetendo la domanda."""
import http.server, json, os, socketserver, sys, time

if "--version" in sys.argv:
    sys.exit(0)
via = sys.argv[sys.argv.index("--host") + 1]
assert via.endswith(".sock") and "--port" not in sys.argv


class H(http.server.BaseHTTPRequestHandler):
    def address_string(self): return "unix"
    def log_message(self, *a): pass

    def do_GET(self):
        self.send_response(200); self.end_headers(); self.wfile.write(b"{}")

    def do_POST(self):
        o = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        assert o["chat_template_kwargs"] == {"enable_thinking": False}
        self.send_response(200); self.end_headers()
        f = o.get("response_format")                        # la rilettura di una scheda: JSON con lo schema chiesto
        pezzi = ["Risposta ", "a: ", o["messages"][1]["content"]]
        if f:
            dove = f["json_schema"]["schema"]["properties"]["problemi"]["items"]["properties"]["dove"]["enum"]
            time.sleep(float(os.environ.get("LEGGE", "0")))    # legge la domanda: intanto non arriva niente
            pezzi = [json.dumps({"problemi": [{"dove": dove[0], "tipo": "contraddizione", "problema": "dice due cose opposte", "correzione": "Una frase giusta."}]})]
        for p in pezzi:
            self.wfile.write(b"data: " + json.dumps({"choices": [{"delta": {"content": p}}]}).encode() + b"\n\n"); self.wfile.flush()
            time.sleep(float(os.environ.get("LENTO", "0.05")))
        self.wfile.write(b"data: " + json.dumps({"choices": [], "timings": {"predicted_per_second": 7.0}}).encode() + b"\n\ndata: [DONE]\n\n")


class S(socketserver.ThreadingUnixStreamServer):
    daemon_threads = True


S(via, H).serve_forever()
