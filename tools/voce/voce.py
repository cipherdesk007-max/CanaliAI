"""Copia in Python della logica di CanaliAI/Voice/ (frasi, scelta delle prese, tempi delle parole, finitura)
con lo stesso modello ONNX: serve a controllarla e a tarare i numeri su Linux. Le costanti devono restare uguali a quelle Swift."""
import json, math, re, unicodedata
from pathlib import Path
import numpy as np
import normalizzatore as N

SR = 44100

# ---------- frasi
class Clause:
    def __init__(s): s.text, s.words, s.end, s.pause, s.pace, s.breath = "", [], "", 0.0, 1.0, False   # words: (indice parola, sillabe)
    def __repr__(s): return f"[{'~' if s.breath else ''}{s.text!r} x{s.pace:.2f} +{s.pause:.2f}]"

VOWELS = "aeiouàèéìíòóùúy"
def syllables(w):
    """Sillabe circa = gruppi di vocali; due vocali vicine valgono poco piu' di una, le consonanti allungano."""
    g = c = 0.0; inside = False
    for ch in w.lower():
        if ch in VOWELS: g += 0.25 if inside else 1; inside = True
        else:
            inside = False
            if ch.isalpha(): c += 1
    return 0.35 + g + 0.28 * c
def nuclei(w):
    n, inside = 0, False
    for ch in w.lower():
        v = ch in VOWELS
        if v and not inside: n += 1
        inside = v
    return n

CONJ = {"che","perché","ma","però","quando","se","mentre","quindi","così","come","dove","anche","oppure","poi","finché","e","o"}
STRONG = ".!?…"
def phrase(toks, seed=0):
    words = [(i, t.spoken) for i, t in enumerate(toks) if t.spoken and not t.spoken.startswith("<")]
    tags = {i for i, t in enumerate(toks) if t.spoken == "<breath>"}
    # 1. taglio alla punteggiatura; alla virgola solo se restano pezzi abbastanza lunghi
    raw, cur = [], []
    def left_until(k):   # parole da k alla prossima punteggiatura
        n = 0
        for _, w in words[k:]:
            n += len(w.split())
            if w[-1] in N.END: break
        return n
    count = 0
    for k, (i, w) in enumerate(words):
        cur.append((i, w)); count += len(w.split())
        last = w[-1]
        nxt = words[k + 1][1].lower().strip(N.END) if k + 1 < len(words) else ""
        cut = last in STRONG or (last in ";:" and count >= 2) or (last == "," and count >= 4 and left_until(k + 1) >= 3)
        # frase lunga senza punteggiatura: si respira prima di una congiunzione
        if not cut and count >= 11 and nxt in CONJ and left_until(k + 1) >= 4: cut = True
        if not cut and count >= 18 and left_until(k + 1) >= 4: cut = True
        if cut: raw.append(cur); cur, count = [], 0
    if cur: raw.append(cur)
    # 2. pezzi troppo corti ("Allora.", "Tutto qui.") uniti al vicino: il modello li legge meglio in compagnia
    merged = []
    for c in raw:
        n = sum(nuclei(w) for _, w in c)
        if merged and (n < 5 or sum(nuclei(w) for _, w in merged[-1]) < 5) and sum(len(w) + 1 for _, w in merged[-1] + c) < 110: merged[-1] = merged[-1] + c
        else: merged.append(c)
    out = []
    since = 99   # sillabe dall'ultimo respiro
    for k, c in enumerate(merged):
        x = Clause()
        x.words = [(i, sum(syllables(p) for p in w.split())) for i, w in c]
        x.text = " ".join(w for _, w in c)
        x.end = x.text[-1] if x.text[-1] in N.END else ""
        last = k == len(merged) - 1
        syl = sum(nuclei(w) for _, w in c)
        j = jitter(seed, k)
        # pause: virgola breve, due punti sospesi, fine frase piena
        base = {",": .15, "": .10, ";": .24, ":": .26, ".": .34, "!": .36, "?": .40, "…": .42}[x.end]
        x.pause = 0.0 if last else base * (1 + .18 * j)
        # ritmo: la domanda e la chiusura piu' distese, gli incisi e i passaggi lunghi piu' svelti
        p = 1.0
        if x.end in "!" and x.end: p -= .04
        elif x.end in "?…" and x.end: p -= .03
        elif x.end in ",:" and x.end: p += .02
        if syl >= 18: p += .04
        if last and len(merged) > 1: p -= .05
        x.pace = p + .02 * jitter(seed + 7, k)
        # respiro: dopo una frase finita, prima di un pezzo lungo, non troppo spesso
        prev = out[-1].end if out else ""
        x.breath = bool(prev) and prev in STRONG and syl >= 9 and since >= 22
        if any(i - 1 in tags for i, _ in c[:1]): x.breath = True
        since = syl if x.breath or not out else since + syl
        out.append(x)
    return out

def jitter(seed, k):
    """-1...1, sempre uguale per lo stesso testo."""
    v = (seed * 2654435761 + k * 40503 + 12345) & 0xFFFFFFFF
    v ^= v >> 13; v = (v * 1274126177) & 0xFFFFFFFF; v ^= v >> 16
    return v / 0xFFFFFFFF * 2 - 1
def text_seed(t):
    h = 2166136261
    for b in t.encode(): h = ((h ^ b) * 16777619) & 0xFFFFFFFF
    return h

# ---------- modello
class Model:
    def __init__(s, root, threads=4):
        import onnxruntime as ort
        root = Path(root); o = ort.SessionOptions(); o.intra_op_num_threads = threads
        f = lambda n: ort.InferenceSession(str(root / "onnx" / n), o, providers=["CPUExecutionProvider"])
        s.dp, s.te, s.ve, s.vo = f("duration_predictor.onnx"), f("text_encoder.onnx"), f("vector_estimator.onnx"), f("vocoder.onnx")
        s.index = json.loads((root / "onnx/unicode_indexer.json").read_text()); s.root = root
        s.style("F2")
    def style(s, name):
        d = json.loads((s.root / f"voice_styles/{name}.json").read_text())
        g = lambda k: np.array(d[k]["data"], np.float32).reshape(d[k]["dims"])
        s.ttl, s.sdp = g("style_ttl"), g("style_dp")
    def ids(s, text, lang="it"):
        t = unicodedata.normalize("NFKD", text)
        for a, b in (("–", "-"), ("—", "-"), ("…", "..."), ("_", " "), ("/", " ")): t = t.replace(a, b)
        t = re.sub(r"\s+", " ", t).strip()
        if t and t[-1] not in ".!?;:,'\")": t += "."
        t = f"<{lang}>{t}</{lang}>"
        v = [s.index[ord(c)] if ord(c) < len(s.index) else -1 for c in t]
        return np.array([[x for x in v if x >= 0]], np.int64)
    def seconds(s, text):
        i = s.ids(text); m = np.ones((1, 1, i.shape[1]), np.float32)
        return float(s.dp.run(None, {"text_ids": i, "style_dp": s.sdp, "text_mask": m})[0].reshape(-1)[0])
    def takes(s, text, speed, steps, seeds):
        """Tutte le prese in un colpo solo (batch): stesso testo, rumore iniziale diverso."""
        i = s.ids(text); m = np.ones((1, 1, i.shape[1]), np.float32)
        d = float(s.dp.run(None, {"text_ids": i, "style_dp": s.sdp, "text_mask": m})[0].reshape(-1)[0]) / speed
        emb = s.te.run(None, {"text_ids": i, "style_ttl": s.ttl, "text_mask": m})[0]
        n = int(d * SR); L = (n + 3071) // 3072; out = []
        for sd in seeds:
            x = np.random.default_rng(sd).standard_normal((1, 144, L)).astype(np.float32); lm = np.ones((1, 1, L), np.float32)
            for k in range(steps):
                x = s.ve.run(None, {"noisy_latent": x, "text_emb": emb, "style_ttl": s.ttl, "latent_mask": lm, "text_mask": m,
                                    "current_step": np.array([k], np.float32), "total_step": np.array([steps], np.float32)})[0]
            out.append(s.vo.run(None, {"latent": x})[0].reshape(-1)[:n])
        return out

# ---------- segnale
def rms_windows(x, w=441):
    n = len(x) // w
    return np.sqrt((x[:n * w].reshape(n, w).astype(np.float64) ** 2).mean(1)) if n else np.zeros(0)

def trim(x, breath=False):
    """Toglie il silenzio ai lati (soglia relativa al picco), lascia un filo di aria e sfuma i bordi."""
    e = rms_windows(x)
    if not len(e) or e.max() < 1e-4: return x[:0]
    on = np.nonzero(e > e.max() * (0.004 if breath else 0.010))[0]
    a, b = max(0, on[0] * 441 - 441 * 3), min(len(x), (on[-1] + 1) * 441 + 441 * 6)
    y = x[a:b].copy(); f = min(353, len(y) // 2)
    r = np.arange(f) / f; y[:f] *= r; y[-f:] *= r[::-1]
    return y

def pitch_track(x):
    """Altezza (Hz) ogni 20 ms per autocorrelazione su segnale ridotto a 11 kHz; 0 = non vocale."""
    y = x[:len(x) // 4 * 4].reshape(-1, 4).mean(1); r = SR / 4
    w, h, lo, hi = 440, 220, int(r / 420), int(r / 110); out = []
    top = np.sqrt((y ** 2).mean()) if len(y) else 0
    for i in range(0, len(y) - w - hi, h):
        a = y[i:i + w]; ea = (a * a).sum()
        if math.sqrt(ea / w) < top * .35: out.append(0.0); continue
        c = np.array([(a * y[i + l:i + l + w]).sum() / math.sqrt(ea * (y[i + l:i + l + w] ** 2).sum() + 1e-9) for l in range(lo, hi)])
        m = c.max()
        if m < .55: out.append(0.0); continue
        k = next(j for j in range(len(c)) if c[j] >= m * .93 and (j == 0 or c[j] >= c[j - 1]) and (j == len(c) - 1 or c[j] >= c[j + 1]))
        out.append(r / (lo + k))
    return np.array(out)

def spread(f):
    v = f[f > 0]
    if len(v) < 8: return 0.0
    st = 12 * np.log2(v / np.median(v)); st = np.sort(st); st = st[int(len(st) * .05):max(1, int(len(st) * .95))]
    return float(st.std())

def bumps(e):
    """Picchi di energia = nuclei di sillaba, per accorgersi di parole saltate o ripetute."""
    if len(e) < 5: return 0
    k = np.convolve(e, np.ones(5) / 5, "same"); top = k.max(); n, low, up = 0, k[0], False; hi = 0
    for v in k:
        if up:
            hi = max(hi, v)
            if v < hi * .72: n += hi > top * .12; up = False; low = v
        else:
            low = min(low, v)
            if v > low * 1.4 + top * .01: up = True; hi = v
    return n + (1 if up and hi > top * .12 else 0)

def measure(x, syl):
    y = trim(x)
    if len(y) < SR // 8: return None
    e = rms_windows(y); top = np.sort(e)[int(len(e) * .95)]
    on = e > top * .03; gap = run = 0
    for v in on:
        run = 0 if v else run + 1; gap = max(gap, run)
    peak = float(np.abs(y).max())
    return dict(st=spread(pitch_track(y)), gap=gap / 100, rate=syl / (len(y) / SR), bumps=bumps(e) / max(1, syl), clip=float((np.abs(y) > .99).mean()),
                tail=float(rms_windows(x)[-2:].mean() / top), rms=float(np.sqrt((y ** 2).mean())), peak=peak, sec=len(y) / SR)

def score(m, group, inner=False):
    """Piu' alto = meglio. Premia l'intonazione mossa, punisce buchi, tagli, distorsioni e durate fuori dal gruppo."""
    s = .25 * min(m["st"], 4.5)
    s -= 2.0 * max(0, m["gap"] - (.45 if inner else .22))
    s -= 40 * m["clip"]
    s -= 1.5 * max(0, m["tail"] - .08)
    s -= 1.2 * abs(m["bumps"] - group["bumps"])
    s -= 2.0 * abs(m["sec"] / group["sec"] - 1)
    if m["st"] > 6: s -= .3 * (m["st"] - 6)
    return s

def choose(takes, syl, inner):
    ms = [measure(t, syl) for t in takes]
    ok = [m for m in ms if m]
    if not ok: return 0, ms, []
    g = {k: float(np.median([m[k] for m in ok])) for k in ("bumps", "sec")}
    sc = [score(m, g, inner) if m else -99 for m in ms]
    return int(np.argmax(sc)), ms, sc

# ---------- tempi delle parole
def word_times(y, weights, commas, breath=False, refine=True):
    """Inizio (s) di ogni parola di un pezzo gia' ripulito. weights = sillabe; commas[i] = la parola i finisce con punteggiatura."""
    n = len(weights); e = rms_windows(y)
    if n == 0: return []
    if not len(e): return [0.0] * n
    top = np.sort(e)[int(len(e) * .95)]
    loud = np.nonzero(e > top * (.10 if breath else .03))[0]
    if not len(loud): return [0.0] * n
    first, last = max(0, loud[0] - (2 if breath else 0)), loud[-1] + 1
    on = e > top * .03; on[:first] = False; on[last:] = False
    gaps, s0 = [], -1
    for i in range(first, last):
        if not on[i]:
            if s0 < 0: s0 = i
        else:
            if s0 >= 0 and i - s0 >= 8: gaps.append((s0, i))
            s0 = -1
    def spread_over(w0, w1, a, b):
        act = [i for i in range(a, max(a + 1, b)) if i < len(on) and on[i]] or [a]
        tot = sum(weights[w0:w1]); acc = 0.0; out = []
        for w in range(w0, w1):
            out.append(act[min(len(act) - 1, int(acc / tot * len(act)))]); acc += weights[w]
        return out
    guess = spread_over(0, n, first, last)
    # pause vere agganciate alla punteggiatura interna
    out, w0, a, used = [], 0, first, 0
    for i in range(1, n):
        if not commas[i - 1]: continue
        best, bd = -1, 60
        for g in range(used, len(gaps)):
            d = abs(gaps[g][1] - guess[i])
            if d < bd: best, bd = g, d
        if best >= 0:
            out += spread_over(w0, i, a, gaps[best][0]); w0, a, used = i, gaps[best][1], best + 1
    out += spread_over(w0, n, a, last)
    if refine:
        # tra due parole l'energia di solito scende: si sposta l'inizio sul minimo vicino (al massimo 60 ms)
        k = np.convolve(e, [.25, .5, .25], "same")
        for i in range(1, n):
            if out[i] in [g[1] for g in gaps]: continue
            r = range(max(out[i - 1] + 4, out[i] - 6), min(len(k), out[i] + 7))
            if len(r): out[i] = min(r, key=lambda j: k[j] / top + abs(j - out[i]) * .025)
    for i in range(1, n): out[i] = max(out[i], out[i - 1])
    return [o / 100 for o in out]

# ---------- finitura
def biquad(x, b0, b1, b2, a1, a2):
    from scipy.signal import lfilter
    return lfilter([b0, b1, b2], [1, a1, a2], x)
def highpass(x, f=75):
    w = 2 * math.pi * f / SR; c, al = math.cos(w), math.sin(w) / (2 * .7071); a0 = 1 + al
    return biquad(x, (1 + c) / 2 / a0, -(1 + c) / a0, (1 + c) / 2 / a0, -2 * c / a0, (1 - al) / a0)
def presence(x, f=3400, db=1.5, q=.8):
    A = 10 ** (db / 40); w = 2 * math.pi * f / SR; c, al = math.cos(w), math.sin(w) / (2 * q); a0 = 1 + al / A
    return biquad(x, (1 + al * A) / a0, -2 * c / a0, (1 - al * A) / a0, -2 * c / a0, (1 - al / A) / a0)
def level(x):
    """RMS delle sole parti parlate."""
    e = rms_windows(x)
    if not len(e): return 0.0
    v = e[e > e.max() * .08]
    return float(np.sqrt((v ** 2).mean())) if len(v) else 0.0
def master(x, target=.11, ceiling=.89):
    """Passa-alto, un filo di presenza, compressione dolce 2:1, volume costante, picchi sotto -1 dB."""
    x = presence(highpass(x)); l = level(x)
    if l < 1e-5: return x
    x = x * (target / l); th = target * 1.1; env = 0.0; out = np.empty_like(x)
    ga, gr = math.exp(-1 / (SR * .006)), math.exp(-1 / (SR * .12))
    for i, v in enumerate(np.abs(x)):
        env = v + (ga if v > env else gr) * (env - v)
        out[i] = x[i] * ((th / env) ** .5 if env > th else 1)
    l = level(out); out *= target / l
    # limitatore: guadagno istantaneo con rilascio lento, senza spigoli
    g = 1.0; rel = math.exp(-1 / (SR * .08)); look = 88; p = np.abs(out); y = np.empty_like(out)
    from collections import deque
    q = deque()
    need = np.minimum(1, ceiling / np.maximum(p, 1e-9)); n = len(out)
    for i in range(n + look):
        if i < n:
            while q and need[q[-1]] >= need[i]: q.pop()
            q.append(i)
        j = i - look
        if j < 0: continue
        while q and q[0] < j: q.popleft()
        t = need[q[0]] if q else 1.0
        g = t if j == 0 else (g + (t - g) * .06 if t < g else t + (g - t) * rel)
        y[j] = max(-ceiling, min(ceiling, out[j] * g))
    return y

# ---------- battuta intera
def natural_wpm(model, text="Con un trucco semplice puoi risparmiare tempo ogni giorno, e quasi nessuno lo conosce davvero."):
    return len(text.split()) / (model.seconds(text) - .8) * 60   # circa 0,8 s sono silenzio ai lati
def speak(model, text, wpm=160, steps=10, n=3, finish=True):
    toks = N.normalize(text); sd = text_seed(text); cl = phrase(toks, sd)
    base = min(1.25, max(.9, wpm / WPM_AT_1)) if wpm else 1.08
    parts, marks, info, t = [], [], [], 0.0
    for k, c in enumerate(cl):
        txt = ("<breath> " if c.breath else "") + c.text
        tk = model.takes(txt, base * c.pace, steps, [(sd + 97 * k + j) & 0xFFFFFFFF for j in range(n)])
        syl = sum(nuclei(w) for w in c.text.split()); inner = any(ch in c.text[:-1] for ch in N.END)
        b, ms, sc = choose(tk, syl, inner); y = trim(tk[b], c.breath)
        l = level(y)
        if l > 0: y = y * min(2, max(.5, .06 / l)) if finish else y
        ws = [toks[i].spoken for i, _ in c.words]
        for (i, _), s in zip(c.words, word_times(y, [v for _, v in c.words], [w[-1] in N.END for w in ws], c.breath)): marks.append((toks[i].offset, t + s))
        gap = np.zeros(int(c.pause * SR), np.float32); parts += [y, gap]; t += (len(y) + len(gap)) / SR
        info.append((c, tk, b, ms, sc))
    x = np.concatenate(parts) if parts else np.zeros(0, np.float32)
    return (master(x) if finish and len(x) else x), marks, info
WPM_AT_1 = 139.0
