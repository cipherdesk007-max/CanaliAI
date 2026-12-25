"""Il risultato non deve far credere che i fatti siano stati controllati, e legge anche gli esami vecchi."""
import json, os, sys, tempfile, unittest
from pathlib import Path

os.environ["CANALIAI_HOME"] = tempfile.mkdtemp()
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import report


class Esame(unittest.TestCase):
    def test_parole_oneste(self):
        v = {"argomento": "Marte", "ok": True, "secondi": 3, "problemi": [], "copione": "Marte e' vicino al Sole", "regia": ""}
        report.ESAME.parent.mkdir(parents=True, exist_ok=True)
        report.ESAME.write_text(json.dumps({"data": "oggi", "voto": "1/2", "modello": "m", "video": [v, dict(v, ok=False, problemi=["x"])]}))
        t = "\n".join(report.esame())
        self.assertNotIn("perfett", t.lower())
        self.assertIn("formato a posto", t)
        self.assertIn("i fatti non sono controllati", t)
        self.assertIn("da migliorare", t)


if __name__ == "__main__":
    unittest.main()
