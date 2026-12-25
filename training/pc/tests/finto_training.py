"""Al posto di train_torch.py nelle prove: stesse cartelle, stesso protocollo "@{json}", nessun modello.
Si comanda con $CANALIAI_HOME/finto.json: {"pausa": secondi per esempio, "errore": testo, "loss_dopo": numero}."""
import json, os, shutil, sys, time
from pathlib import Path

d = Path(sys.argv[sys.argv.index("--lavoro") + 1])
c = json.loads((Path(os.environ["CANALIAI_HOME"]) / "finto.json").read_text())
job = json.loads((d / "lavoro.json").read_text())
n = len((d / "esempi.jsonl").read_text().splitlines())
p = d / "punto.json"
visti = json.loads(p.read_text()) if p.exists() else 0
print(f"parto da {visti} di {n}", flush=True)
if c.get("errore"):
    sys.exit(c["errore"])
while visti < n:
    time.sleep(c["pausa"])
    visti += 1
    q = d / "punto.tmp"          # come quello vero: un cambio di nome, mai un file a meta'
    q.write_text(str(visti))
    os.replace(q, p)
    print("@" + json.dumps({"fase": "addestro", "dettaglio": f"esempio {visti} di {n}", "passo": visti, "passi": n,
                            "progresso": visti / n, "loss": 0.7, "mancano_min": 1.0}), flush=True)
shutil.copytree(job["partenza"], d / "nuovo", dirs_exist_ok=True, ignore=shutil.ignore_patterns("mlx", "*.json.x", "imparati.json"))
f = d / "nuovo" / "adapter_model.safetensors"
b = bytearray(f.read_bytes())
b[-2] ^= 1          # un numero appena diverso: adattatore nuovo, impronta nuova
f.write_bytes(b)
(d / "esito.json").write_text(json.dumps({"esempi": n, "loss_prima": job["loss_prima"], "loss_dopo": c.get("loss_dopo", 0.6), "storia": [0.7]}))
