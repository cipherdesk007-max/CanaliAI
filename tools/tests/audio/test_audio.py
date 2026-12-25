"""Misura i file creati da run.sh con strumenti indipendenti dal codice Swift: ffmpeg (EBU R128) e numpy."""
import glob, json, os, re, subprocess, sys
import numpy as np

d = sys.argv[1]
bad = 0
def check(ok, msg):
    global bad
    bad += not ok
    print("ok     " if ok else "FALLITO", msg)

def ebur(p):
    t = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", p, "-af", "ebur128=peak=true", "-f", "null", "-"], capture_output=True, text=True).stderr
    t = t[t.rindex("Summary"):]
    return float(re.search(r"I:\s+(-?[\d.]+)", t)[1]), float(re.search(r"Peak:\s+(-?[\d.]+)", t)[1])

def rd(p):
    return np.frombuffer(open(p, "rb").read()[44:], np.float32).reshape(-1, 2)

SCALES = {"M": [0, 2, 4, 5, 7, 9, 11], "lyd": [0, 2, 4, 6, 7, 9, 11], "mix": [0, 2, 4, 5, 7, 9, 10], "dor": [0, 2, 3, 5, 7, 9, 10], "phr": [0, 1, 3, 5, 7, 8, 10], "m": [0, 2, 3, 5, 7, 8, 10]}

for p in sorted(glob.glob(d + "/*.json")):
    b = p[:-5]; name = os.path.basename(b); j = json.load(open(p))
    l, tp = ebur(b + ".wav")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", b + ".wav", "-c:a", "aac", "-b:a", "256k", b + ".m4a"], check=True)
    la, ta = ebur(b + ".m4a")
    check(abs(l + 14) <= .5 and tp <= -1 and abs(la + 14) <= .5 and ta <= -1, f"{name}: WAV {l} LUFS {tp} dBTP, AAC {la} LUFS {ta} dBTP")
    x = rd(b + ".wav"); total = sum(j["durations"])
    check(len(x) == round(total * 48000), f"  durata {total:.2f} s, {len(x)} campioni")
    starts = np.cumsum([0] + j["durations"][:-1])
    beat = j["beats"][1]
    off = [min((s / (beat / 2)) % 1, 1 - (s / (beat / 2)) % 1) for s in starts]
    check(sum(o < 1e-3 for o in off) >= .7 * len(off), f"  {sum(o < 1e-3 for o in off)}/{len(off)} tagli sul battito o a meta'")
    ons = starts + .12
    perc = [c for c in j["cues"][1:] if c["kind"] in ("pop", "blip", "tick", "hit")]
    check(all(not (0 <= o - c["t"] < .15) for c in perc for o in ons), "  nessun colpo nei 150 ms prima della voce")
    check(all(a == sorted(a) and a[0] >= .1 and a[-1] < dur for a, dur in zip(j["words"], j["durations"])), "  tempi delle parole in ordine e dentro la scena")
    m = b + ".musica.wav"
    if not os.path.exists(m): continue
    y = rd(m); mono = y.mean(1)
    # intonazione: energia delle note (100-2000 Hz) dentro la scala
    n = 16384; H = np.hanning(n); S = sum(np.abs(np.fft.rfft(mono[i:i + n] * H)) ** 2 for i in range(0, len(mono) - n, n // 2)); f = np.fft.rfftfreq(n, 1 / 48000)
    sig = next(json.loads(z) for z in open(d + "/report.jsonl") if json.loads(z)["file"] == name)["signature"] if os.path.exists(d + "/report.jsonl") else None
    if sig:
        k = re.match(r"(\d+)(\w+)", sig.split(":")[2]); root, sc = int(k[1]), SCALES[k[2]]
        sel = (f > 200) & (f < 1500); pc = np.round(69 + 12 * np.log2(f[sel] / 440)).astype(int) % 12
        inn = np.isin((pc - root) % 12, sc); e = S[sel]
        check(e[inn].sum() / e.sum() > .85, f"  {100 * e[inn].sum() / e.sum():.0f}% dell'energia nella scala giusta ({sig})")
    dd = np.abs(np.diff(y, 2, axis=0)).max(1); fr = 480; w = dd[:len(dd) // fr * fr].reshape(-1, fr)
    # un clic e' un campione fuori scala rispetto ai 10 ms che lo contengono; i colpi di batteria (sui sedicesimi,
    # anche spostati dallo swing) sono impulsi voluti e si escludono: 50 ms da ogni attacco
    k = w.max(1) / (np.median(w, 1) + 1e-4)
    pos = np.arange(len(k)) * fr + w.argmax(1); six = beat * 12000; swing = {"pastel": .22, "luxury": .14}.get(name.split("-")[0], 0)
    ph = (pos / six) % 2; since = np.minimum(np.where(ph >= 0, ph, 9), np.where(ph >= 1 + swing, ph - 1 - swing, 9)) * six / 48
    before = np.minimum(2 - ph, np.abs(1 + swing - ph)) * six / 48
    free = (since > 50) & (before > 2)
    check(k[free].max() < 60, f"  nessun clic isolato (fattore massimo {k[free].max():.0f}, su {100 * free.mean():.0f}% del tempo)")
    lo = 20 * np.log10(np.sqrt((x[:14400] ** 2).mean()) + 1e-9)
    check(lo > -30, f"  subito presente: {lo:.1f} dBFS nei primi 0,3 s")
print("TUTTO OK" if not bad else f"{bad} controlli falliti")
sys.exit(bad > 0)
