"""Confronta le strade che non hanno bisogno di un modello 3D: rilievo dell'app, rilievo con spessore misurato di fianco, quattro viste, sagoma tornita, forma scritta dal modello di testo."""
import base64, functools, http.server, io, json, os, re, subprocess, sys, threading, time, urllib.request
import numpy as np, onnxruntime as ort
from PIL import Image, ImageDraw
from scipy import ndimage as nd
from skimage.measure import marching_cubes
N, COSA, EN, ASP, FLUX = [os.environ.get(k, "") for k in ("N", "COSA", "EN", "ASP", "FLUX")]
VERO = N.startswith("v-"); QUI = os.path.dirname(os.path.abspath(__file__)); ANG = [-40, -30, -20, 0, 20, 30, 40, 90, 180]; E = {}
def dice(im, n, q=80):
    b = io.BytesIO(); im.convert("RGB").save(b, "JPEG", quality=q); s = base64.b64encode(b.getvalue()).decode()
    for i in range(0, len(s), 6000): print("IMG", n, i // 6000, s[i:i + 6000], flush=True)
def url(im):
    b = io.BytesIO(); im.save(b, "PNG"); return "data:image/png;base64," + base64.b64encode(b.getvalue()).decode()
def apri(u): return Image.open(io.BytesIO(base64.b64decode(u.split(",")[1]))).convert("RGB")
# ---- pagina
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(H, directory=QUI)); threading.Thread(target=srv.serve_forever, daemon=True).start()
from playwright.sync_api import sync_playwright
pw = sync_playwright().start(); br = pw.chromium.launch(channel="chrome", args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
def pagina():
    p = br.new_page(); p.on("pageerror", lambda e: print("ERRORE PAGINA", e)); p.on("console", lambda m: m.type == "error" and print("CONSOLE", m.text[:600])); p.goto(f"http://127.0.0.1:{srv.server_address[1]}/pagina.html"); p.wait_for_function("window.pronto", timeout=60000); p.set_default_timeout(300000); return p
pg = pagina(); foto = lambda g, el=0, modo=0, lato=320, p=None: apri((p or pg).evaluate("a=>foto(...a)", [g, el, modo, lato]))
# ---- occhi: profondita', ritaglio, riconoscimento
so = ort.SessionOptions(); so.intra_op_num_threads = 4; PR = ort.InferenceSession("prof.onnx", so); CV = ort.InferenceSession("cv.onnx", so); CT = ort.InferenceSession("ct.onnx", so)
from tokenizers import Tokenizer; TK = Tokenizer.from_file("tok.json")
NOMI = ["red coffee mug", "toy rocket", "wooden stool", "volcano", "honey bee", "refrigerator", "human heart", "car", "tree", "house", "dog", "cat", "bird", "fish", "mushroom", "bottle", "lamp", "chair", "table", "rock", "cloud", "shoe", "hat", "cake", "apple", "flower", "airplane", "ship", "book", "computer", "crumpled paper", "torn cloth", "abstract shape", "bone", "vase", "butterfly"]
def testo_clip(t):
    i = TK.encode(t).ids[:77]; r = {k.name: np.array([i], np.int64) if k.name == "input_ids" else np.ones((1, len(i)), np.int64) for k in CT.get_inputs()}; e = CT.run(["text_embeds"], r)[0][0] if any(o.name == "text_embeds" for o in CT.get_outputs()) else CT.run(None, r)[0][0]; return e / np.linalg.norm(e)
TE = np.stack([testo_clip(f"a 3d render of a {n}") for n in NOMI]) if any(o.name == "text_embeds" for o in CT.get_outputs()) else None
def clip(im):
    x = (np.asarray(im.resize((224, 224), 3), np.float32) / 255 - [.48145466, .4578275, .40821073]) / [.26862954, .26130258, .27577711]; o = [q.name for q in CV.get_outputs()]; e = CV.run(["image_embeds"] if "image_embeds" in o else None, {CV.get_inputs()[0].name: x.transpose(2, 0, 1)[None].astype(np.float32)})[0]; e = e.reshape(e.shape[0], -1)[0]; return e / np.linalg.norm(e)
if TE is None: print("CLIP senza testo:", [o.name for o in CV.get_outputs()], [o.name for o in CT.get_outputs()])
E0 = {}
def riconosce(im):
    if TE is None: return 0
    s = TE @ clip(im) * 100; p = np.exp(s - s.max()); return round(float(p[NOMI.index(EN)] / p.sum()), 2)
def profondita(im):
    S = 518; x = (np.asarray(im.resize((S, S), 3), np.float32) / 255 - [.485, .456, .406]) / [.229, .224, .225]; d = PR.run(None, {PR.get_inputs()[0].name: x.transpose(2, 0, 1)[None].astype(np.float32)})[0].squeeze(); return np.asarray(Image.fromarray(d.astype(np.float32)).resize(im.size, 3))
rs = None
def sagoma(im):
    global rs
    if VERO and im.info.get("vero"): a = np.asarray(im, int); a = np.abs(a - a[0, 0]).max(-1) > 6; return nd.binary_opening(a)
    from rembg import remove, new_session
    rs = rs or new_session("isnet-general-use"); m = np.asarray(remove(im, session=rs, only_mask=True).convert("L")) > 127; l, k = nd.label(m)
    if k > 1: c = nd.sum(m, l, range(1, k + 1)); m = np.isin(l, 1 + np.where(c > 0.03 * c.max())[0])
    return m
def riquadro(m): y, x = np.where(m); return [int(x.min()), int(y.min()), int(x.max()) + 1, int(y.max()) + 1]
def allarga(a, m): m = nd.binary_erosion(m, iterations=2); i = nd.distance_transform_edt(~m, return_distances=False, return_indices=True); return a[i[0], i[1]]
# ---- disegni
def disegna(n, p, rif=None, lato=512, lora=False):
    q = time.time(); c = ["sd/sd-cli", "--diffusion-model", "flux.gguf", "--vae", "vae.safetensors", "--llm", "qwen.gguf", "-p", p, "--cfg-scale", "1", "--steps", "4", "-W", str(lato), "-H", str(lato), "--seed", "7", "--diffusion-fa", "-t", "4", "-o", n + ".png"] + (["-r", rif] if rif else []) + (["--lora-model-dir", "lora"] if lora else [])
    r = subprocess.run(c, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env={**os.environ, "LD_LIBRARY_PATH": "sd"})
    if r.returncode or not os.path.exists(n + ".png"): print("NON DISEGNA", n, r.stdout[-1500:]); return None
    if lora: print("LORA", [l[:200] for l in r.stdout.split("\n") if "lora" in l.lower()][-4:])
    print("TEMPO", n, round(time.time() - q), flush=True); return Image.open(n + ".png").convert("RGB")
FONDO = "isolated on a plain medium gray seamless background"
if VERO: pg.evaluate("n=>vero(n)", N); A = foto(25, 12, lato=512); A.info["vero"] = 1; VV = {g: foto(g, 0, lato=512) for g in (0, 90, 180, 270)}; [v.info.update(vero=1) for v in VV.values()]
else: A = disegna("A", f"A single {EN}, the entire object centered and fully visible with margin on every side, slight three-quarter view. {ASP}. Polished 3D render, smooth detailed materials, rich natural colors, plain blank surfaces, soft even studio lighting, {FONDO}.")
A.save("A.png"); K = {}; FG = None
if FLUX == "si":
    D = {0: "directly from the front, camera at eye level, perfectly frontal straight-on view", 90: "from its right side, camera orbited 90 degrees, exact side profile view at eye level", 180: "from behind, camera orbited 180 degrees, the back of the object at eye level", 270: "from its left side, camera orbited 270 degrees, exact side profile view at eye level"}
    for g, t in D.items(): K[g] = disegna(f"K{g}", f"Show the exact same {EN} {t}. Same object, same shape, same proportions, same materials, same colors, same lighting, entire object visible and centered, {FONDO}.", "A.png")
    if N in ("v-tazza", "v-razzo", "vulcano", "ape", "frigo"): FG = disegna("foglio", "2x2 sprite sheet <lora:foglio:1.1>", "A.png", 768, True)
    K = {k: v for k, v in K.items() if v}
# ---- il modello di testo: di che famiglia e' la forma, e la forma scritta pezzo per pezzo
FAM, PROG = "tondo", []
if FLUX == "si":
    s = subprocess.Popen(["llama/llama-server", "-m", "testo.gguf", "--port", "8301", "-t", "4", "-c", "4096"], stdout=open("s.log", "w"), stderr=subprocess.STDOUT, env={**os.environ, "LD_LIBRARY_PATH": "llama"})
    for _ in range(180):
        try: urllib.request.urlopen("http://127.0.0.1:8301/health", timeout=2); break
        except Exception: time.sleep(1)
    def chiedi(p, n, t=0.2):
        r = urllib.request.Request("http://127.0.0.1:8301/v1/chat/completions", json.dumps({"messages": [{"role": "user", "content": p}], "temperature": t, "seed": 7, "max_tokens": n, "chat_template_kwargs": {"enable_thinking": False}}).encode(), {"Content-Type": "application/json"}); return json.load(urllib.request.urlopen(r, timeout=900))["choices"][0]["message"]["content"]
    f = chiedi(f"Guardi dall'alto questa cosa: {COSA}. Che forma ha il suo contorno visto da sopra?\n1. rotondo, uguale da tutti i lati (bottiglia, fungo, vaso)\n2. a scatola, con lati piatti (armadio, casa, libro in piedi)\n3. sottile, molto piu' largo che profondo (chiave, foglia, orologio da muro)\n4. un'altra forma (animali, macchine, organi)\nRispondi solo col numero.", 6); FAM = {"1": "tondo", "2": "squadrato", "3": "piatto"}.get(next((c for c in f if c in "1234"), "4"), "altro")
    t = chiedi(f"Costruisci un modello 3D di: {COSA} ({EN}).\nUsa da 4 a 14 pezzi. Una riga per pezzo, cosi':\nforma; x; y; z; larghezza; altezza; profondita; gira_x; gira_z\nforma e' una fra: palla, scatola, cilindro, cono, anello. x va a destra, y in alto, z verso chi guarda. L'oggetto intero sta fra -1 e 1 in altezza e poggia a y = -1. x y z sono il centro del pezzo. gira in gradi. Cilindro e cono stanno in piedi.\nEsempio, un lampione:\ncilindro; 0; -0.95; 0; 0.4; 0.1; 0.4; 0; 0\ncilindro; 0; -0.1; 0; 0.1; 1.7; 0.1; 0; 0\npalla; 0; 0.85; 0; 0.35; 0.3; 0.35; 0; 0\nScrivi solo le righe.", 600)
    for l in t.split("\n"):
        v = [x.strip() for x in l.strip(" -*`").split(";")]
        try: PROG.append((v[0].lower(), *[float(x) for x in v[1:9]])) if v[0].lower() in ("palla", "scatola", "cilindro", "cono", "anello") and len(v) >= 9 else None
        except ValueError: pass
    print("FAMIGLIA", FAM, "PEZZI", len(PROG), json.dumps(t, ensure_ascii=False)); s.terminate(); s.wait()
# ---- forme come cubetti: y su, x destra, z verso chi guarda
G = 150; R = 1.3; ax = np.linspace(-R, R, G); Yv, Xv, Zv = np.meshgrid(ax, ax, ax, indexing="ij")
def normale(im, m, alt=None):
    """La vista messa in misure comuni: quadrato largo 2.6, oggetto al centro; alt = altezza da dare."""
    b = riquadro(m); w, h = b[2] - b[0], b[3] - b[1]; k = (alt / h) if alt else 2 / max(w, h); l = 2.6 / k; cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2; q = (cx - l / 2, cy - l / 2, cx + l / 2, cy + l / 2); a = allarga(np.asarray(im), m); p = int(max(a.shape)); a = np.pad(a, ((p, p), (p, p), (0, 0)), "edge"); mm = np.pad(m, p); qq = tuple(int(round(z + p)) for z in q)
    d = profondita(im); d = np.pad(d, p, "edge"); z = lambda x, f=3: x.crop(qq).resize((512, 512), f)
    return dict(img=z(Image.fromarray(a)), m=np.asarray(z(Image.fromarray((mm * 255).astype("uint8")))) / 255., d=np.asarray(z(Image.fromarray(d.astype(np.float32)))), w=w * k, h=h * k)
def leggi(a, u, v): return nd.map_coordinates(a, [(0.5 - v / 2.6) * 511, (u / 2.6 + 0.5) * 511], order=1, mode="nearest")
def maglia(sol, viste):
    s = nd.gaussian_filter(sol.astype(np.float32), 1.3); s[[0, -1]] = 0; s[:, [0, -1]] = 0; s[:, :, [0, -1]] = 0; v, f, n, _ = marching_cubes(s, 0.5); v = v * 2 * R / (G - 1) - R; p = v[:, [1, 0, 2]]; q = n[:, [1, 0, 2]]; q = q / (np.linalg.norm(q, axis=1, keepdims=True) + 1e-9)
    if np.mean(np.sum(q * (p - p.mean(0)), 1)) < 0: q = -q
    b = lambda a, t: base64.b64encode(np.ascontiguousarray(a, t).tobytes()).decode(); pg.evaluate("o=>maglia(o)", dict(pos=b(p, "<f4"), nor=b(q, "<f4"), idx=b(f, "<u4"), viste=[dict(img=url(i), giro=g) for g, i in viste])); return len(f)
def iou(a, b): a, b = a > .5, b > .5; return round(float((a & b).sum() / max(1, (a | b).sum())), 2)
def quattro(V, prof):
    F = normale(V[0], sagoma(V[0])); h = F["h"]; S = {g: normale(V[g], sagoma(V[g]), h) for g in V if g}; S[0] = F; fl = lambda a: a[:, ::-1]
    co = {"fronte-retro": iou(F["m"], fl(S[180]["m"])) if 180 in S else None, "lati": iou(S[90]["m"], fl(S[270]["m"])) if 270 in S and 90 in S else None, "lati-dritti": iou(S[90]["m"], S[270]["m"]) if 270 in S and 90 in S else None, "larghezze": {g: round(S[g]["w"], 2) for g in S}}
    lato = S[90]["m"]; lato = np.maximum(lato, fl(S[270]["m"])) if 270 in S else lato; sol = (leggi(F["m"], Xv, Yv) > .5) & (leggi(lato, -Zv, Yv) > .5)
    if prof:
        zz = np.abs(Zv[sol]).max() if sol.any() else 1; xx = np.abs(Xv[sol]).max() if sol.any() else 1
        for g, v in S.items():
            a = np.radians(g); u = Xv * np.cos(a) - Zv * np.sin(a); t = Xv * np.sin(a) + Zv * np.cos(a); hi = zz if g % 180 == 0 else xx; d = v["d"]; k = v["m"] > .5; lo, su = np.percentile(d[k], [2, 99.5]); d = np.clip((d - lo) / (su - lo + 1e-6), 0, 1); d = nd.gaussian_filter(allarga(d, k), 2); sol &= t < leggi(d, u, Yv) * hi * 1.0 + 0.06
    return sol, S, co
def tornita(F, fam):
    sol = np.zeros((G, G, G), bool); p = {"tondo": 2, "squadrato": 7}.get(fam, 2.4); kz = {"tondo": 1, "squadrato": .9, "piatto": .22}.get(fam, .7); X, Z = np.meshgrid(ax, ax, indexing="ij"); rr = []
    for i, y in enumerate(ax):
        l, k = nd.label(leggi(F["m"], ax, np.full(G, y)) > .5)
        for j in range(1, k + 1):
            x = ax[l == j]; w = (x[-1] - x[0]) / 2 + 0.01; c = (x[0] + x[-1]) / 2; sol[i] |= np.abs((X - c) / w) ** p + np.abs(Z / (w * kz)) ** p < 1
    return sol
def corpo(F, fam):
    """Il corpo grosso gira come al tornio, manici e zampe restano sottili quanto sono larghi."""
    m = np.asarray(F["m"]) > .5; D = nd.distance_transform_edt(m); q = 0.3 * D.max(); e = D > q; c = nd.distance_transform_edt(~e) <= q if e.any() else m; c &= m
    l, k = nd.label(c); 
    if k > 1: z = nd.sum(c, l, range(1, k + 1)); c = l == 1 + int(np.argmax(z))
    sol = tornita(dict(m=c.astype(float)), fam); st = m & ~nd.binary_erosion(c, iterations=2); T = nd.distance_transform_edt(m & ~nd.binary_erosion(c, iterations=6)); g = np.where(st, T, 0) * 2.6 / 512; sol |= np.abs(Zv) < 1.1 * np.sqrt(np.maximum(0, leggi(g, Xv, Yv)) * max(.02, float(np.percentile(g[g > 0], 95)) if (g > 0).any() else .02))
    return sol
def chiusa(F, fam):
    """Davanti la profondita' vera, dietro la stessa sagoma gonfiata e specchiata: un solido chiuso, niente buchi."""
    m = F["m"] > .5; c = corpo(F, fam); zz = np.where(c, np.abs(Zv), 0).max(2); u, v = np.meshgrid(ax, ax); sm = leggi(F["m"], u, v) > .5; T = np.where(sm, np.maximum(zz, .03), 0); d = F["d"]; lo, su = np.percentile(d[m], [1, 99.5]); d = np.clip((d - lo) / (su - lo), 0, 1); d = leggi(nd.gaussian_filter(allarga(d, m), 1.5), u, v) * (0.55 * min(F["w"], F["h"]) + 0.08 * max(F["w"], F["h"]))
    w = nd.gaussian_filter(sm.astype(float), 7) + 1e-6; ce = nd.gaussian_filter(np.where(sm, d - T, 0), 7) / w; ce -= ce[sm].mean(); d = d - (d - T)[sm].mean(); D = nd.distance_transform_edt(sm); k = np.clip(D / 7, 0, 1); fr = np.where(sm, np.maximum(ce + T * .35, d * k + (ce + T) * (1 - k)), -9)
    return sm[:, :, None] & (Zv < fr[:, :, None]) & (Zv > (ce - T)[:, :, None])
def programma(P, F):
    sol = np.zeros((G, G, G), bool); q = []
    for f, x, y, z, w, h, d, rx, rz in P:
        a, b = np.radians(rx), np.radians(rz); X, Y, Z = Xv * 1. - x, Yv - y, Zv - z; X, Y = X * np.cos(b) + Y * np.sin(b), -X * np.sin(b) + Y * np.cos(b); Y, Z = Y * np.cos(a) + Z * np.sin(a), -Y * np.sin(a) + Z * np.cos(a); w, h, d = [max(.05, abs(v)) / 2 for v in (w, h, d)]
        if f == "palla": s = (X / w) ** 2 + (Y / h) ** 2 + (Z / d) ** 2 < 1
        elif f == "scatola": s = (abs(X) < w) & (abs(Y) < h) & (abs(Z) < d)
        elif f == "cilindro": s = ((X / w) ** 2 + (Z / d) ** 2 < 1) & (abs(Y) < h)
        elif f == "cono": s = ((X / w) ** 2 + (Z / d) ** 2 < np.clip((h - Y) / 2 / h, 0, 1) ** 2) & (abs(Y) < h)
        else: s = (np.hypot(X / w, Z / d) - .8) ** 2 + (Y / w) ** 2 < .04
        sol |= s
    return sol
# ---- giro di camera e misure
righe = []; RIF = {}
def giro(nome, off=0, el0=0):
    I = [foto(a) for a in ANG]; W = Image.new("RGB", (90 + 200 * len(ANG), 200), "#111"); ImageDraw.Draw(W).text((4, 90), nome, fill="#fff"); [W.paste(i.resize((200, 200), 3), (90 + 200 * k, 0)) for k, i in enumerate(I)]; righe.append(W); e = {}
    f0 = None
    for a, im in zip(ANG, I):
        d = np.asarray(foto(a, 0, 1)); s = d.max(-1) > 60; dentro = (d[..., 0] > 150) & s; tira = (d[..., 2] > 150) & s; bu = nd.binary_fill_holes(s) & ~s; e[a] = dict(interno=round(float(dentro.sum() / s.sum() * 100), 1), tirata=round(float(tira.sum() / s.sum() * 100), 1), buchi=round(float(bu.sum() / s.sum() * 100), 1), nome=riconosce(im))
        if VERO:
            if a not in RIF.get((off, el0), {}):
                p2 = pagina(); p2.evaluate("n=>vero(n)", N); RIF[(off, el0)] = {b: foto(b + off, el0, p=p2) for b in ANG}; p2.close()
            t = np.asarray(RIF[(off, el0)][a], int); tm = np.abs(t - t[0, 0]).max(-1) > 6
            def met(x, m): b = riquadro(m); L = 200; return np.asarray(Image.fromarray(x.astype("uint8")).crop(b).resize((L, L)))
            # stessa altezza e stesso centro: conta la forma, non dove sta
            def qu(x, m): b = riquadro(m); h = b[3] - b[1]; c = (b[0] + b[2]) / 2; q = (int(c - h), b[1], int(c + h), b[3]); return np.asarray(Image.fromarray(x.astype("uint8")).crop(q).resize((256, 128)), int)
            m1, m2 = qu(s * 255, s) > 127, qu(tm * 255, tm) > 127; e[a]["iou"] = iou(m1, m2); u = m1 & m2; e[a]["colore"] = round(float(np.abs(qu(np.asarray(im), s)[u] - qu(t, tm)[u]).mean()), 1)
    E[nome] = e; print("MISURE", nome, json.dumps(e), flush=True)
def prova(f):
    try: f()
    except Exception as x: import traceback; traceback.print_exc(file=sys.stdout)
mA = sagoma(A); B = riquadro(mA); d = profondita(A); lo, hi = np.percentile(d[mA], [1, 99.5]); dA = np.where(mA, np.clip((d - lo) / (hi - lo), 0, 1), 0); ril = dict(img=url(A), mask=url(Image.fromarray((mA * 255).astype("uint8"))), prof=url(Image.fromarray((dA * 255).astype("uint8"))), box=B)
def dritta(d, m, P):
    """La camera guarda un po' dall'alto: nella profondita' l'oggetto sta sdraiato all'indietro e girando pende. Si trova l'asse riga per riga (davanti meno il raggio) e lo si rimette in piedi. P = spessore in altezze."""
    b = riquadro(m); h = b[3] - b[1]; Y, X, W = [], [], []
    for y in range(b[1], b[3], 4):
        x = np.where(m[y])[0]
        if len(x) < 6: continue
        c = x[len(x) // 4: max(len(x) // 4 + 1, 3 * len(x) // 4)]; Y.append((b[3] - y) / h); X.append(np.median(d[y, c]) * P - 0.5 * min(P, (x[-1] - x[0]) / h) * .9); W.append(len(x))
    k = np.polyfit(Y, X, 1, w=np.sqrt(W))[0]; k = float(np.clip(k, -.45, .45)); yy = (b[3] - np.arange(m.shape[0]))[:, None] / h; e = d - k * yy / P; e = np.where(m, e, 0); lo, hi = np.percentile(e[m], [.5, 99.7]); return np.where(m, np.clip((e - lo) / (hi - lo), 0, 1), 0), k, float(hi - lo)
def r1():
    x = pg.evaluate("o=>rilievo(o)", ril); print("RILIEVO", x); giro("rilievo app", 25, 12); e, k, a = dritta(dA, mA, x["spesso"]); print("RILIEVO pendenza", round(k, 2), "ampiezza", round(a, 2)); ril["prof"] = url(Image.fromarray((e * 255).astype("uint8"))); pg.evaluate("o=>rilievo(o)", {**ril, "prof_k": x["spesso"] * min(1.15, max(.6, a))}); giro("rilievo dritto", 25, 12)
prova(r1)
def r4(V, nome):
    for p, t in ((False, "sagome"), (True, "sagome+prof")):
        sol, S, co = quattro(V, p); print("COERENZA", nome, json.dumps(co)); print("TRIANGOLI", maglia(sol, [(g, S[g]["img"]) for g in sorted(S)])); giro(f"{nome} {t}")
def r3(V, nome):
    F, S = [normale(V[g], sagoma(V[g])) for g in (0, 90)]; k = (S["w"] / S["h"]); print("SPESSORE", nome, round(k, 2), pg.evaluate("o=>rilievo(o)", {**ril, "prof_k": min(k, 1.4) * .75})); giro(f"rilievo {nome}", 25, 12)
if VERO: prova(lambda: r4(VV, "4 vere"))
if 0 in K and 90 in K: prova(lambda: r3(K, "spess.")); prova(lambda: r4(K, "4 klein"))
fronte = VV[0] if VERO else K.get(0, A)
def r0():
    m = sagoma(fronte); d = profondita(fronte); lo, hi = np.percentile(d[m], [1, 99.5]); d = np.where(m, np.clip((d - lo) / (hi - lo), 0, 1), 0); pg.evaluate("o=>rilievo(o)", dict(img=url(fronte), mask=url(Image.fromarray((m * 255).astype("uint8"))), prof=url(Image.fromarray((d * 255).astype("uint8"))), box=riquadro(m))); giro("rilievo ad altezza occhi")
prova(r0)
def r6():
    F = normale(A, mA); fam = FAM if FLUX == "si" else "tondo"; print("TRIANGOLI", maglia(chiusa(F, fam), [(0, F["img"])])); giro("chiusa " + fam, 25, 12); maglia(corpo(F, fam), [(0, F["img"])]); giro("corpo su A", 25, 12)
prova(r6)
def r5():
    F = normale(fronte, sagoma(fronte)); fam = FAM if FLUX == "si" else {"v-tazza": "tondo", "v-razzo": "tondo", "v-sgabello": "tondo"}.get(N, "altro"); maglia(tornita(F, fam), [(0, F["img"])]); giro("tornita " + fam); maglia(corpo(F, fam), [(0, F["img"])]); giro("corpo+sottili")
    if PROG:
        s = programma(PROG, F); yy, xx, _ = np.where(s); print("PROGRAMMA largo", round((xx.max() - xx.min()) * 2.6 / G, 2), "alto", round((yy.max() - yy.min()) * 2.6 / G, 2), "vero largo", round(F["w"], 2), "alto", round(F["h"], 2)); maglia(s, [(0, F["img"])]); giro("programma 4B")
prova(r5)
if VERO and K:
    p2 = pagina(); p2.evaluate("n=>vero(n)", N)
    for g, v in K.items():
        n = normale(v, sagoma(v), 2)["m"]; q = {}
        for a in range(0, 360, 10):
            i = foto(a, 0, lato=512, p=p2); i.info["vero"] = 1; ii = normale(i, sagoma(i), 2); q[a] = iou(n, ii["m"])
        print("GIRO VERO chiesto", g, "iou li'", q[g], "migliori", sorted(q.items(), key=lambda x: -x[1])[:4])
I = [A, Image.fromarray((dA * 255).astype("uint8")).convert("RGB")] + ([VV[g] for g in VV] if VERO else []) + [K[g] for g in K]; W = Image.new("RGB", (256 * len(I), 256)); [W.paste(i.resize((256, 256), 3), (256 * k, 0)) for k, i in enumerate(I)]; dice(W, "viste")
if FG: dice(FG.resize((640, 640), 3), "foglio")
W = Image.new("RGB", (righe[0].width, 200 * len(righe))); [W.paste(r, (0, 200 * k)) for k, r in enumerate(righe)]; dice(W, "giri", 82)
print("FINE"); br.close(); pw.stop()
