"""Al posto di fai_video.py: stessi file e stessi messaggi, ma il "video" sono byte a caso. finto.json: {"pausa", "rompi", "byte"}."""
import hashlib, json, os, signal, subprocess, sys, time
from pathlib import Path

d = Path(sys.argv[sys.argv.index("--lavoro") + 1])
c = json.loads((d.parents[2] / "finto.json").read_text())
n = len(json.loads((d / "lavoro.json").read_text())["video"]["spec"]["shots"])
if c.get("famiglia"):            # il caso peggiore: ignora SIGTERM lui, un suo figlio pure, e c'e' un "Chrome" col profilo del programma
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
    subprocess.Popen([sys.executable, "-c", "import signal, sys, time; signal.signal(15, signal.SIG_IGN); open(sys.argv[1], 'w').close(); time.sleep(600)", str(d / "testardo")], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    subprocess.Popen([sys.executable, "-c", "import time; time.sleep(600)", f"--user-data-dir={d.parents[2]}/studio/chrome/p-prova"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
with open(d.parents[2] / "fatti.txt", "a") as f:
    f.write(d.name + "\n")
for i in range(10):
    print("@" + json.dumps({"fase": "immagini", "progresso": i / 10, "mancano_s": 10 - i, "dettaglio": "disegno le scene"}), flush=True)
    (d / "anteprima.jpg").write_bytes(b"\xff\xd8foto%d" % i)
    time.sleep(c.get("pausa", 0.05))
    if c.get("rompi") and i == 5:
        print("la scheda grafica non risponde", flush=True)
        sys.exit(1)
f = d / ".finale"
f.mkdir(exist_ok=True)
(f / "video.mp4").write_bytes(os.urandom(c.get("byte", 3_000_000)))
(f / "miniatura.jpg").write_bytes(b"\xff\xd8mini")
file = [{"nome": p.name, "byte": p.stat().st_size, "sha256": hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted(f.iterdir())]
(f / "esito.json").write_text(json.dumps({"v": 1, "id": d.name, "tipo": "video", "file": file, "video": {
    "durate": [3.0] * n, "parlato": [2.5] * n, "parole": [None] * n, "firma": "prova", "lufs": -14, "secondi_lavoro": 5}}))
os.replace(f, d / "finale")
