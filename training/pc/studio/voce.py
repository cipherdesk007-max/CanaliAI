"""La voce neurale Supertonic 3 (di serie 70% F2 + 30% F5) con onnxruntime, sulla CPU. Niente rete: i file li scarica scarica.py.

Il testo arriva gia' "da leggere" (numeri in lettere, sigle sciolte): lo prepara l'app, uguale per telefono e Mac.
Modello: Supertone/supertonic-3, licenza OpenRAIL-M. Il procedimento segue il pacchetto Python "supertonic" (MIT, Supertone Inc.).
"""
import json, re, unicodedata, zlib
from pathlib import Path

import numpy as np

from studio import scelta

LINGUE = set("en ko ja ar bg cs da de el es et fi fr hi hr hu id it lt lv nl pl pt ro ru sk sl sv tr uk vi".split())
PASSI, PRESE = 12, 5          # come l'iPhone (SupertonicEngine.Settings)
RITOCCHI = (0, .03, -.03, .015, -.015)
MISCELE = {"F2F5": (("F2", .7), ("F5", .3))}
PIANO, VELOCE = 0.85, 1.30    # oltre questi limiti la voce si rovina
PROVA = ("Ogni giorno milioni di persone guardano lo stesso cielo, ma quasi nessuno si accorge di quello che succede "
         "davvero lassù, sopra le nuvole.")
SIMBOLI = str.maketrans({"–": "-", "‑": "-", "—": "-", "“": '"', "”": '"', "‘": "'", "’": "'", "´": "'", "`": "'",
                         **{c: " " for c in "¯_[]|/#→←"}, **{c: None for c in "♥☆♡©\\"}})


def pulisci(testo, lingua):
    t = unicodedata.normalize("NFKD", testo).translate(SIMBOLI)
    t = re.sub(r"\s+", " ", re.sub(r" ([,.!?;:'])", r"\1", t)).strip()
    if not re.search(r"[.!?;:,'\")\]}…»]$", t):
        t += "."
    return f"<{lingua}>{t}</{lingua}>"


class Voce:
    def __init__(self, cartella, nome="F2F5", processori=4):
        import onnxruntime as ort
        cartella = Path(cartella)
        o = ort.SessionOptions()
        o.intra_op_num_threads, o.inter_op_num_threads, o.log_severity_level = processori, 1, 3
        apri = lambda f: ort.InferenceSession(str(cartella / "onnx" / f), o, providers=["CPUExecutionProvider"])  # noqa: E731
        self.durata, self.testo, self.passo, self.vocoder = map(apri, ("duration_predictor.onnx", "text_encoder.onnx",
                                                                        "vector_estimator.onnx", "vocoder.onnx"))
        cfg = json.loads((cartella / "onnx/tts.json").read_text(encoding="utf-8"))
        self.rate, self.pezzo = cfg["ae"]["sample_rate"], cfg["ae"]["base_chunk_size"] * cfg["ttl"]["chunk_compress_factor"]
        self.canali = cfg["ttl"]["latent_dim"] * cfg["ttl"]["chunk_compress_factor"]
        self.indice = json.loads((cartella / "onnx/unicode_indexer.json").read_text())
        parti = [(json.loads((cartella / "voice_styles" / f"{n}.json").read_text()), w) for n, w in MISCELE.get(nome, ((nome, 1),))]
        self.stile, self.stile_dur = (sum(np.array(s[k]["data"], np.float32).reshape(s[k]["dims"]) * np.float32(w) for s, w in parti) for k in ("style_ttl", "style_dp"))
        self._naturale = {}

    def _ids(self, testo, lingua):
        n = [self.indice[ord(c)] if ord(c) < len(self.indice) else -1 for c in pulisci(testo, lingua)]
        ids = np.array([[i for i in n if i >= 0]], np.int64)
        return ids, np.ones((1, 1, ids.shape[1]), np.float32)

    def _secondi(self, ids, maschera):
        return float(self.durata.run(None, {"text_ids": ids, "style_dp": self.stile_dur, "text_mask": maschera})[0].reshape(-1)[0])

    def velocita(self, ritmo, lingua):
        """Da parole al minuto (quelle volute dal regista) alla velocita' della voce, misurando una volta quanto corre da sola."""
        if lingua not in self._naturale:
            self._naturale[lingua] = len(PROVA.split()) / self._secondi(*self._ids(PROVA, lingua)) * 60
        return min(VELOCE, max(PIANO, ritmo / self._naturale[lingua]))

    def parla(self, testo, lingua="it-IT", ritmo=160.0, seme=7):
        """Audio mono float32 a self.rate Hz: la migliore di alcune prese. Stesso testo e stesso seme = stesso audio."""
        prese = [self.presa(testo, lingua, ritmo * (1 + r), seme + k) for k, r in enumerate(RITOCCHI[:PRESE])]
        k = scelta.choose(prese, max(1, sum(scelta.nuclei(p) for p in testo.split())), any(c in ",;:.!?…" for c in testo[:-1]))[0]
        l = scelta.level(prese[k])
        return (prese[k] * min(2, max(.5, .06 / l))).astype(np.float32) if l > 0 else prese[k]

    def presa(self, testo, lingua, ritmo, seme):
        lingua = lingua[:2].lower() if lingua[:2].lower() in LINGUE else "en"
        ids, maschera = self._ids(testo, lingua)
        secondi = max(0.3, self._secondi(ids, maschera) / self.velocita(ritmo, lingua))
        emb = self.testo.run(None, {"text_ids": ids, "style_ttl": self.stile, "text_mask": maschera})[0]
        n = -(-int(secondi * self.rate) // self.pezzo)
        x = np.random.default_rng(seme * 1000003 + zlib.crc32(testo.encode())).standard_normal((1, self.canali, n)).astype(np.float32)
        piena, passi = np.ones((1, 1, n), np.float32), np.array([PASSI], np.float32)
        for k in range(PASSI):
            x = self.passo.run(None, {"noisy_latent": x, "text_emb": emb, "style_ttl": self.stile, "text_mask": maschera, "latent_mask": piena,
                                      "current_step": np.array([k], np.float32), "total_step": passi})[0]
        return self.vocoder.run(None, {"latent": x})[0].reshape(-1)[: int(secondi * self.rate)].astype(np.float32)
