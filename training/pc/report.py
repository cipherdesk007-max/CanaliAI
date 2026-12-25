#!/usr/bin/env python3
"""Scrive ~/Desktop/CanaliAI-risultato.txt: tutto quello che serve a Claude per migliorare il modello e gli script.

Dentro: computer e versioni, cosa e' successo (installazione, training, conversione), loss, esame del modello
con le risposte vere, errori piu' frequenti, dati di training, storico dei voti. Niente password o codici.
Una copia resta in ~/CanaliAI-PC/risultati/.

  python report.py                 # risultato dell'ultimo giro
  python report.py --errore "..."  # risultato di un giro andato male
"""
import argparse, json, os, platform, re, subprocess, sys, time
from pathlib import Path

HOME = Path(os.environ.get("CANALIAI_HOME", Path.home() / "CanaliAI-PC"))
RES = HOME / "risultati"
TRAINED = HOME / "modelli" / "canaliai" / "merged"
PHONE = HOME / "modelli" / "canaliai-mlx"
DATA = HOME / "dati"
HISTORY = RES / "storico.json"


def sh(cmd):
    try:
        return subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=20).stdout.strip()
    except Exception:  # noqa: BLE001
        return ""


def system_info():
    out = [f"Sistema: {platform.system()} {platform.mac_ver()[0] or platform.release()} · {platform.machine()}"]
    cpu = sh("sysctl -n machdep.cpu.brand_string") or platform.processor()
    mem = sh("sysctl -n hw.memsize")
    out.append(f"CPU: {cpu} · core: {os.cpu_count()}" + (f" · RAM: {int(mem) // 2**30} GB" if mem.isdigit() else ""))
    gpu = sh("system_profiler SPDisplaysDataType 2>/dev/null | grep -E 'Chipset Model|VRAM' | head -4")
    if gpu:
        out.append("GPU: " + " · ".join(l.strip() for l in gpu.splitlines()))
    disk = sh(f"df -h '{Path.home()}' | tail -1")
    if disk:
        out.append("Disco: " + " ".join(disk.split()[1:5]))
    out.append(f"Python: {sys.version.split()[0]}")
    for mod in ("torch", "transformers", "peft", "accelerate", "safetensors", "zeroconf", "pymobiledevice3"):
        try:
            m = __import__(mod)
            ver = getattr(m, "__version__", None)
            if not ver:
                from importlib.metadata import version
                ver = version(mod)
            out.append(f"  {mod} {ver}")
        except Exception as e:  # noqa: BLE001
            out.append(f"  {mod}: NON installato ({type(e).__name__})")
    try:
        import torch
        out.append(f"  torch: mps={getattr(torch.backends, 'mps', None) and torch.backends.mps.is_available()} "
                   f"cuda={torch.cuda.is_available()} thread={torch.get_num_threads()}"
                   + (" (MPS non usata: Mac Intel, si addestra sulla CPU)" if platform.machine() != "arm64" else ""))
    except Exception:  # noqa: BLE001
        pass
    return out


def model_info():
    out = []
    try:
        meta = json.loads((TRAINED / "canaliai.json").read_text())
        out.append(f"Modello addestrato: base {meta.get('base')} · esempi {meta.get('examples')} · "
                   f"loss valid {meta.get('valid_loss')} · {meta.get('date')}" + (f" · partito da {meta['start']}" if meta.get("start") else ""))
    except Exception:  # noqa: BLE001
        out.append("Modello addestrato: nessuno (si usa il modello base)")
    files = list(PHONE.glob("*")) if PHONE.exists() else []
    if (PHONE / "config.json").exists():
        size = sum(f.stat().st_size for f in files if f.is_file()) / 2**30
        ver = (PHONE / "canaliai-versione.txt").read_text().strip() if (PHONE / "canaliai-versione.txt").exists() else "?"
        out.append(f"Modello per l'iPhone (MLX 4-bit): pronto, {size:.2f} GB, versione {ver}")
    else:
        out.append("Modello per l'iPhone: non ancora pronto")
    return out


KINDS = [("sceneggiatore", "copioni"), ("regista", "regie"), ("stratega", "idee"), ("critico", "critiche"),
         ("che spiegano le cose bene", "scalette"), ("divulgativi. Scrivi", "capitoli"), ("assistente dell'app", "chat"),
         ("crescita di canali", "brand"), ("analista", "analisi")]


def kind(line):
    try:
        msgs = json.loads(line)["messages"]
        system = next((m["content"] for m in msgs if m.get("role") == "system"), "")
    except Exception:  # noqa: BLE001
        return "?"
    return next((name for key, name in KINDS if key in system), "altro")


def data_info():
    out, total = [], 0
    for f in sorted(DATA.glob("*.jsonl")):
        n = sum(1 for l in open(f, encoding="utf-8") if l.strip())
        total += n
        kinds = {}
        for l in open(f, encoding="utf-8"):
            k = kind(l)
            kinds[k] = kinds.get(k, 0) + 1
        top = ", ".join(f"{k} {v}" for k, v in sorted(kinds.items(), key=lambda x: -x[1])[:9])
        out.append(f"  {f.name}: {n} esempi ({top})")
    try:
        known = len(json.loads((TRAINED.parent / "imparati.json").read_text()))
        out.append(f"  gia' imparati dal modello: {known}")
    except Exception:  # noqa: BLE001
        pass
    return [f"Esempi di training: {total}"] + out


def _tail(path, n):
    try:
        return ["  " + l for l in Path(path).read_text(encoding="utf-8", errors="replace").splitlines()[-n:]] or ["  (vuoto)"]
    except OSError:
        return ["  (nessuno)"]


def log_digest(path, n=220):
    """Le righe utili del registro: niente barre di avanzamento ripetute, si' errori e passi del training."""
    if not path or not Path(path).exists():
        return ["(registro non trovato)"]
    keep = []
    for line in Path(path).read_text(encoding="utf-8", errors="replace").splitlines():
        line = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", line).split("\r")[-1].rstrip()
        if not line or re.search(r"\d+%\|", line) and "100%" not in line:
            continue
        keep.append(line[:400])
    # tieni tutti gli errori + la coda del registro
    errs = [l for l in keep if re.search(r"(?i)error|errore|traceback|fallit|exception|killed|memory", l)]
    tail = keep[-n:]
    return (["-- errori e avvisi --"] + errs[-40:] + ["", "-- ultime righe --"] if errs else []) + tail


def training_curve(path):
    if not path or not Path(path).exists():
        return []
    pts = re.findall(r"passo (\d+)/(\d+) · loss ([\d.]+)", Path(path).read_text(encoding="utf-8", errors="replace"))
    out = [l for l in re.findall(r".*(?:loss valid|passi di ottimizzazione|esempi: ).*", Path(path).read_text(encoding="utf-8", errors="replace"))]
    if pts:
        step = max(1, len(pts) // 12)
        out.append("loss per passo: " + " ".join(f"{s}:{l}" for s, _, l in pts[::step]) + f" … {pts[-1][0]}:{pts[-1][2]}")
    return [o.strip()[:300] for o in out[-14:]]


def exam_info():
    f = RES / "esame.json"
    if not f.exists():
        return ["Esame: non fatto in questo giro"], None
    r = json.loads(f.read_text(encoding="utf-8"))
    out = [f"Esame ({r.get('date')}, modello {r.get('model')}): {r.get('score')} video perfetti"]
    reasons = {}
    for v in r["videos"]:
        errs = (v.get("writer_errors") or []) + (v.get("director_errors") or [])
        for e in errs:
            k = re.sub(r"\d+", "N", e)
            reasons[k] = reasons.get(k, 0) + 1
        ok = v["writer_ok"] and v.get("director_ok")
        out.append(f"\n### {v['topic']} — {'PERFETTO' if ok else 'da migliorare'} ({v.get('secs')}s)")
        if errs:
            out.append("errori: " + "; ".join(errs[:6]))
        out.append("copione (risposta del modello):\n" + v.get("writer", "")[:1800])
        if v.get("director"):
            out.append("regia (risposta del modello):\n" + v["director"][:1200])
    if reasons:
        out.insert(1, "Errori piu' frequenti: " + "; ".join(f"{n}x {k}" for k, n in sorted(reasons.items(), key=lambda x: -x[1])[:8]))
    return out, r.get("score")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--errore", default="")
    ap.add_argument("--log", default=os.environ.get("CANALIAI_LOG", ""))
    a = ap.parse_args()
    RES.mkdir(parents=True, exist_ok=True)
    if not a.log:  # il registro piu' recente: Terminale, app CanaliAI PC o servizio del cavo USB
        logs = sorted([*RES.glob("registro-*.txt"), RES / "app-canaliai-pc.txt", RES / "usb-automatico.txt"],
                      key=lambda f: f.stat().st_mtime if f.exists() else 0)
        logs = [f for f in logs if f.exists()]
        a.log = str(logs[-1]) if logs else ""
    exam, score = exam_info()
    hist = json.loads(HISTORY.read_text()) if HISTORY.exists() else []
    if score and not a.errore:
        hist.append({"date": time.strftime("%Y-%m-%d %H:%M"), "score": score, "model": model_info()[0][:160]})
        HISTORY.write_text(json.dumps(hist[-30:], ensure_ascii=False, indent=1))

    parts = [
        "CanaliAI — RISULTATO DEL PC",
        "Manda questo file a Claude in chat: lo legge e migliora modello, esempi e script.",
        f"Data: {time.strftime('%Y-%m-%d %H:%M')}",
        "",
        "ESITO: " + (f"PROBLEMA — {a.errore}" if a.errore else "giro completato"),
        "",
        "== COMPUTER ==", *system_info(), "",
        "== MODELLO ==", *model_info(), "",
        "== DATI ==", *data_info(), "",
        "== TRAINING ==", *(training_curve(a.log) or ["nessun training in questo giro"]), "",
        "== STORICO ESAMI ==", *([f"  {h['date']}: {h['score']}" for h in hist[-10:]] or ["  (primo giro)"]), "",
        "== ESAME ==", *exam, "",
        "== ULTIMO TRAINING (registro dal vivo) ==", *_tail(RES / "training-in-corso.txt", 80), "",
        "== MODELLO DI PARTENZA (errore) ==", *_tail(RES / "errore-modello-partenza.txt", 60), "",
        "== REGISTRO ==", *log_digest(a.log),
    ]
    text = "\n".join(parts)
    # niente segreti: il codice di abbinamento e i token non escono dal Mac
    try:
        code = (HOME / "codice.txt").read_text().strip()
        if code:
            text = text.replace(code, "******")
    except OSError:
        pass
    text = re.sub(r"(?i)(bearer|token|client[_ ]?id)[\"':= ]+[A-Za-z0-9._\-]{12,}", r"\1 ******", text)
    desk = Path.home() / "Desktop"
    target = desk if desk.exists() else HOME
    try:
        (target / "CanaliAI-risultato.txt").write_text(text, encoding="utf-8")
    except OSError:  # il servizio USB automatico non puo' scrivere sulla Scrivania (permessi di macOS)
        target = HOME
        (target / "CanaliAI-risultato.txt").write_text(text, encoding="utf-8")
    (RES / time.strftime("risultato-%Y%m%d-%H%M.txt")).write_text(text, encoding="utf-8")
    (RES / "ultimo-risultato.txt").write_text(text, encoding="utf-8")  # sempre qui: lo mostra l'app CanaliAI PC
    print(f"Risultato scritto in {target / 'CanaliAI-risultato.txt'} — mandalo a Claude.")


if __name__ == "__main__":
    main()
