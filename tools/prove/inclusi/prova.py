"""Prove di tools/inclusi.py con un deposito finto su questo computer: scaricamenti interrotti, file rovinati, cache sporca.
Uso: prova.py <cartella temporanea>   (lascia li' un modello finto, che poi l'app rilegge: main.swift)"""
import hashlib, http.server, json, os, re, struct, sys, threading
import socket; socket.getfqdn = lambda n='': n   # su Mac cercare il nome del computer puo' prendere mezzo minuto
sys.dont_write_bytecode = True
QUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(QUI, "..", ".."))
os.environ.update(INCLUSI_ATTESA="0", INCLUSI_TENTATIVI="3", NO_PROXY="127.0.0.1", no_proxy="127.0.0.1")
import inclusi

T = os.path.abspath(sys.argv[1])
fatte = 0


def ok(c, cosa):
    global fatte
    fatte += 1
    if not c:
        sys.exit("NO  " + cosa)


def scrivi(p, d):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p, "wb") as f:
        f.write(d)


def fallisce(f, parola):
    try:
        f()
    except inclusi.Guaio as e:
        return parola in str(e)
    return False


file, chieste, guasti = {}, [], {}


class Finto(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        n = self.path.split("/resolve/")[-1].split("/", 1)[-1]
        chieste.append((self.path, self.headers.get("Range")))
        g = guasti.get(n, [])
        come = g.pop(0) if g else "bene"
        d = file.get(n)
        if d is None or come == "500" or "/rotto/" in self.path:
            self.send_response(500 if d else 404); self.send_header("Content-Length", "0"); self.end_headers(); return
        if come == "sbagliato":
            d = b"x" * len(d)
        da = int((self.headers.get("Range") or "bytes=0-").split("=")[1].split("-")[0])
        self.send_response(206 if da else 200)
        self.send_header("Content-Length", str(len(d) - da))
        if da:
            self.send_header("Content-Range", "bytes %d-%d/%d" % (da, len(d) - 1, len(d)))
        self.end_headers()
        if come == "tronco":
            self.wfile.write(d[da:da + (len(d) - da) // 2]); self.wfile.flush(); self.close_connection = True; self.connection.shutdown(2); return
        self.wfile.write(d[da:])

    def log_message(self, *a):
        pass


s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Finto)
threading.Thread(target=s.serve_forever, daemon=True).start()
inclusi.HF = "http://127.0.0.1:%d/" % s.server_port + "%s/resolve/%s/"

# il codice vero si legge tutto
rev, repo, voce = inclusi.leggi_voce()
ok(len(voce) == 15 and len(repo) == 1 and sum(b for _, b, _ in voce) > 390_000_000, "elenco della voce")
base = inclusi.leggi_modello("2B")
ok(len(base["file"]) == 10 and base["tipo"] == "base", "elenco del modello base")
ok(sorted(inclusi.livelli()) == ["2B", "4B", "9B"], "livelli")
ok(inclusi.leggi_voce()[0] in open(os.path.join(QUI, "../../../CanaliAI/Voice/VoiceModelStore.swift")).read(), "revisione")

# da qui in poi un progetto finto, con file piccoli
vera, inclusi.RADICE = inclusi.RADICE, os.path.join(T, "progetto")
inclusi.RISORSE, inclusi.CACHE = os.path.join(inclusi.RADICE, "CanaliAI/Resources"), os.path.join(T, "cache")
for n in ("Voice/VoiceModelStore.swift", "Store/BaseModel.swift", "Agents/ModelTier.swift"):
    scrivi(os.path.join(inclusi.RADICE, "CanaliAI", n), open(os.path.join(vera, "CanaliAI", n), "rb").read())
scrivi(os.path.join(inclusi.RISORSE, "Licenze-voce/Licenza-Supertonic3-modello-OpenRAIL-M.txt"), b"licenza")
p = os.path.join(inclusi.RADICE, "CanaliAI/Voice/VoiceModelStore.swift")
t = open(p).read()
for i, (n, b, h) in enumerate(voce):
    d = os.urandom(20_000 + i)
    file[n] = d
    t = t.replace(h, hashlib.sha256(d).hexdigest())
    t = re.sub(r'(path: "%s", bytes: )[\d_]+' % re.escape(n), r"\g<1>%d" % len(d), t)
scrivi(p, t.encode())

n0, n1, n2 = voce[0][0], voce[1][0], voce[2][0]
guasti.update({n0: ["500", "bene"], n1: ["tronco", "tronco", "bene"], n2: ["sbagliato", "bene"]})
inclusi.voce()
d = os.path.join(inclusi.RISORSE, "VoceInclusa")
ok(all(open(os.path.join(d, n), "rb").read() == file[n] for n, _, _ in voce) and os.path.isfile(d + "/LICENSE"), "voce completa")
ok(any(r and n1 in u for u, r in chieste), "riprende da dove si era fermato")
ok({u.split("/resolve")[0] for u, _ in chieste if n0 in u} == {"/" + r for r in repo}, "prova anche il secondo deposito")
q = len(chieste)
inclusi.voce()
ok(len(chieste) == q, "la seconda volta usa la cache")
c = os.path.join(inclusi.CACHE, inclusi.chiave(), n0)
os.remove(c); scrivi(c, b"z" * len(file[n0]))
inclusi.voce()
ok(len(chieste) == q + 1 and open(os.path.join(d, n0), "rb").read() == file[n0], "cache rovinata: riscarica solo quel file")
app = os.path.join(T, "App.app")
os.makedirs(app); os.symlink(d, app + "/VoceInclusa")
# la profondita': tre file, nella stessa cache; nell'app compilata Xcode lascia i pesi interi
r, v, nome, _ = inclusi.PROFONDITA
finta = [("Manifest.json", b"{}"), ("Data/com.apple.CoreML/model.mlmodel", b"m" * 50), ("Data/com.apple.CoreML/weights/weight.bin", os.urandom(4000))]
inclusi.PROFONDITA = (r, v, nome, [(n, len(b), hashlib.sha256(b).hexdigest()) for n, b in finta])
file.update({nome + ".mlpackage/" + n: b for n, b in finta})
ok(fallisce(lambda: inclusi.controlla(app), "profondita'"), "l'app senza il modello di profondita' si ferma")
scrivi(os.path.join(inclusi.RISORSE, "Licenze-disegno/Licenza-Depth-Anything-V2-Small-Apache-2.0.txt"), b"licenza")
inclusi.profondita()
z = os.path.join(inclusi.RISORSE, "ProfonditaInclusa", nome + ".mlpackage")
ok(all(open(os.path.join(z, n), "rb").read() == b for n, b in finta), "modello di profondita' completo")
ok(os.path.isdir(os.path.join(inclusi.CACHE, inclusi.chiave(), nome + ".mlpackage")), "la cache di GitHub tiene anche la profondita'")
scrivi(os.path.join(app, nome + ".mlmodelc/weights/weight.bin"), finta[2][1])
inclusi.controlla(app)
os.remove(os.path.join(d, n2)); scrivi(os.path.join(d, n2), b"y" * len(file[n2]))
ok(fallisce(lambda: inclusi.controlla(app), n2), "l'app compilata con un file rovinato si ferma")
os.remove(os.path.join(inclusi.CACHE, inclusi.chiave(), n1))
guasti[n1] = ["500"] * 99
prima = sorted(os.listdir(d))
ok(fallisce(inclusi.voce, "non si scarica"), "se un file non arriva si ferma")
ok(sorted(os.listdir(d)) == prima, "e non lascia una cartella a meta'")
guasti.clear()
x = t.replace('.init(path: "%s"' % n1, '.init(  path: "%s"' % n1)
scrivi(p, x.encode())
ok(fallisce(inclusi.leggi_voce, "non riesco a leggere"), "un elenco cambiato di forma non passa in silenzio")
scrivi(p, t.encode())

# modello nostro finto
testa = json.dumps({"language_model.a": {"dtype": "U8", "shape": [100], "data_offsets": [0, 100]}, "vision_tower.b": {"dtype": "U8", "shape": [40], "data_offsets": [100, 140]}}).encode()
m = {"model.safetensors": struct.pack("<Q", len(testa)) + testa + bytes(140), "config.json": b"{}", "tokenizer.json": b"{}", "tokenizer_config.json": b"{}", "preprocessor_config.json": b"{}", "LICENSE": b"l"}
file.update(m)
desc = {"nome": "YT prova", "livello": "2B", "repo": "noi/yt-prova", "revisione": "a" * 40, "licenza": "Apache 2.0",
        "file": [{"nome": n, "byte": len(b), "sha": hashlib.sha256(b).hexdigest()} for n, b in m.items()]}
j = os.path.join(inclusi.RADICE, "modello/incluso/prova.json")
scrivi(j, json.dumps(desc).encode())
inclusi.modello("prova")
man = json.load(open(os.path.join(inclusi.RISORSE, "ModelloIncluso/manifesto.json")))
ok((man["tipo"], man["pesiTesto"], man["immagini"], man["v"]) == ("specializzato", 100, True, 1), "manifesto")
for cambia, parola in (({"livello": "7B"}, "livello"), ({"repo": inclusi.livelli()["2B"][0]}, "repo"), ({"file": desc["file"][1:]}, "model.safetensors"), ({"licenza": ""}, "licenza"),
                       ({"file": desc["file"] + [{"nome": "../x", "byte": 1, "sha": "0"}]}, "nomi")):
    scrivi(j, json.dumps({**desc, **cambia}).encode())
    ok(fallisce(lambda: inclusi.leggi_modello("prova"), parola), "descrizione sbagliata: " + parola)
ok(fallisce(lambda: inclusi.leggi_modello("../x"), "non valido") and fallisce(lambda: inclusi.leggi_modello("boh"), "non conosco"), "nomi")
print("inclusi: %d prove riuscite" % fatte)
