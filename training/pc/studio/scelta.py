"""Scelta della presa migliore: gli stessi conti di CanaliAI/Voice/VoicePerformance.swift. Le usa la voce del Mac e le prova tools/voce/."""
import math
import numpy as np

SR = 44100
VOWELS = "aeiouàèéìíòóùúy"

def nuclei(w):
    n, inside = 0, False
    for ch in w.lower():
        v = ch in VOWELS
        if v and not inside: n += 1
        inside = v
    return n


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

def level(x):
    """RMS delle sole parti parlate."""
    e = rms_windows(x)
    if not len(e): return 0.0
    v = e[e > e.max() * .08]
    return float(np.sqrt((v ** 2).mean())) if len(v) else 0.0
