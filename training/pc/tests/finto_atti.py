"""Al posto di fai_atti.py: stessi file e stessi messaggi, l'atto e' una scritta. finto.json: {"pausa" (per atto), "rompi_atti": [n]}."""
import hashlib, json, os, sys, time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from studio.fai_atti import nome, prossimo, quadri

d = Path(sys.argv[sys.argv.index("--lavoro") + 1])
casa = d.parents[2]
lav = json.loads((d / "lavoro.json").read_text())
if not (d / "correzioni.json").exists():
    (d / "correzioni.json").write_text('{"0": {"exposure": 0.9}}')
ozio = time.time()
while True:
    c = json.loads((casa / "finto.json").read_text())
    a, aspetta = prossimo(d, lav)
    if a is None:
        if not aspetta or time.time() - ozio > 2:
            break
        time.sleep(0.1)
        continue
    n, p = a["n"], c.get("pausa", 0.05)
    with open(casa / "atti.txt", "a") as f:
        f.write(f"{lav['id']}/{n}\n")
    for k in range(10):
        print("@" + json.dumps({"atto": n, "progresso": k / 10, "manca": p * (10 - k), "dettaglio": "disegno le scene"}), flush=True)
        time.sleep(p)
    if n in c.get("rompi_atti", []):
        print("la scheda grafica non risponde", flush=True)
        sys.exit(1)
    t = d / "fatti" / f".{nome(n)}"
    t.mkdir(parents=True, exist_ok=True)
    x = f"mac {lav['id']} {n}".encode()
    (t / "atto.mp4").write_bytes(x)
    (t / "esito.json").write_text(json.dumps({"v": 1, "id": lav["id"], "n": n, "quadri": len(quadri(a)), "byte": len(x), "sha256": hashlib.sha256(x).hexdigest(), "secondi": p * 10}))
    os.replace(t, d / "fatti" / nome(n))
    print("@" + json.dumps({"finito": n}), flush=True)
    ozio = time.time()
