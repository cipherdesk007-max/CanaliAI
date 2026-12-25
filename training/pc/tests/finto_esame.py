"""Al posto di esame.py nelle prove. $CANALIAI_HOME/finto.json: {"pausa_esame": secondi}."""
import json, os, sys, time
from pathlib import Path

home = Path(os.environ["CANALIAI_HOME"])
print("esame finto partito", flush=True)
with open(home / "esami.txt", "a") as f:
    f.write("x")
time.sleep(json.loads((home / "finto.json").read_text()).get("pausa_esame", 0))
(home / "risultati/esame.json").write_text(json.dumps({"data": "oggi", "voto": "3/3", "video": []}))
