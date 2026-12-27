#!/usr/bin/env python3
"""Adattatore LoRA: dal formato PEFT (quello dell'addestramento) al formato MLX che legge l'app.

E' l'unico convertitore del progetto: lo usa il programma del Mac (cartella da mettere in Documents/Adattatori/<nome>/ sull'iPhone).
Solo libreria standard; numpy serve soltanto se l'adattatore e' in float32 (lo riduce a bfloat16, meta' peso).

  python3 training/pc/converti_adattatore.py cartella-peft cartella-mlx --nome 01 --versione "2026-12-25 00:44"

Entra (PEFT):  adapter_config.json (r, lora_alpha) + adapter_model.safetensors
  base_model.model.model.layers.N.<modulo>.lora_A.weight  [r, in]
  base_model.model.model.layers.N.<modulo>.lora_B.weight  [out, r]
Esce (MLX, mlx-swift-lm 3.33.0, LoRAContainer.from(directory:)):
  adapter_config.json       fine_tune_type, num_layers, lora_parameters {rank, scale = alpha / r, dropout, keys}
  adapters.safetensors      language_model.model.layers.N.<modulo>.lora_a [in, r]  /  .lora_b [r, out]
  canaliai.json             id (impronta dei pesi), nome, versione, esempi, valid_loss, base
  canaliai-versione.txt     yyyyMMdd-HHmmss
Il prefisso "language_model." e' quello delle classi Qwen35 (con la vista) e Qwen35Model (solo testo) quando
config.json dice model_type "qwen3_5", cioe' mlx-community/Qwen3.5-2B-4bit. La stessa entrata produce sempre
gli stessi byte, quindi lo stesso id: il Mac puo' sapere se l'iPhone ha gia' quell'adattatore.
"""
import argparse, hashlib, json, os, re, shutil, struct, sys, time
from array import array
from pathlib import Path

CONFIG, PESI, SCHEDA, VERSIONE = "adapter_config.json", "adapters.safetensors", "canaliai.json", "canaliai-versione.txt"
# modelli base dell'app (CanaliAI/Agents/ModelTier.swift): l'app usa un adattatore solo col modello per cui e' fatto
BASI = {"qwen3.5-2b": ("mlx-community/Qwen3.5-2B-4bit", "674aaa7240b91e8012fcad5d791b7dfe5ba90207"),
        "qwen3.5-4b": ("mlx-community/Qwen3.5-4B-MLX-4bit", "32f3e8ecf65426fc3306969496342d504bfa13f3")}
PREFISSO = "language_model.model.layers."
CHIAVE = re.compile(r"^(?:base_model\.model\.)?(?:model\.)?(?:language_model\.)?(?:model\.)?layers\.(\d+)\.(.+)\.lora_([AB])(?:\.default)?\.weight$")


class Errore(Exception):
    pass


def base_app(nome):
    """(repo, revisione) del modello dell'app che corrisponde a questo modello base, o None: per gli altri un adattatore non servirebbe."""
    n = str(nome or "").lower()
    return next((v for k, v in BASI.items() if k in n or v[0].lower() == n), None)


def leggi_safetensors(path):
    """{nome: (dtype, forma, byte)}; controlla che il file non sia tagliato."""
    data = Path(path).read_bytes()
    if len(data) < 8:
        raise Errore(f"{path}: file vuoto")
    n = struct.unpack("<Q", data[:8])[0]
    if n <= 0 or 8 + n > len(data):
        raise Errore(f"{path}: file rovinato o incompleto")
    head = json.loads(data[8:8 + n])
    head.pop("__metadata__", None)
    base, out = 8 + n, {}
    for k, v in head.items():
        a, b = v["data_offsets"]
        if base + b > len(data):
            raise Errore(f"{path}: file incompleto ({k})")
        out[k] = (v["dtype"], v["shape"], data[base + a:base + b])
    return out


def in_bf16(dtype, raw):
    if dtype == "BF16":
        return raw
    if dtype == "F32":
        try:
            import numpy as np
        except ImportError:
            raise Errore("questo adattatore e' in float32: per convertirlo serve numpy (pip install numpy)")
        u = np.frombuffer(raw, dtype="<u4").astype(np.uint64)
        u = u + 0x7FFF + ((u >> 16) & 1)  # al valore piu' vicino, a pari distanza quello pari
        return (u >> 16).astype("<u2").tobytes()
    raise Errore(f"tipo di pesi non previsto: {dtype}")


def finiti(raw):
    a = array("H"); a.frombytes(raw)
    if sys.byteorder == "big":
        a.byteswap()
    return not any((x & 0x7F80) == 0x7F80 for x in a)


def trasponi(raw, righe, colonne):
    """[righe, colonne] -> [colonne, righe], elementi da 2 byte."""
    s = array("H"); s.frombytes(raw)
    d = array("H", bytes(len(raw)))
    for r in range(righe):
        d[r::righe] = s[r * colonne:(r + 1) * colonne]
    return d.tobytes()


def versione_file(s):
    """Le date del progetto hanno piu' formati: qui ne esce uno solo, yyyyMMdd-HHmmss."""
    s = (s or "").strip()
    for f in ("%Y%m%d-%H%M%S", "%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%dT%H:%M:%S"):
        try:
            return time.strftime("%Y%m%d-%H%M%S", time.strptime(s, f))
        except ValueError:
            pass
    if s:
        raise Errore(f"data non valida: {s}")
    return time.strftime("%Y%m%d-%H%M%S")


def converti(src, dst, nome=None, versione=None, info=None, base=None):
    """Converte la cartella PEFT `src` nella cartella MLX `dst` (scritta a fianco e poi rinominata). Restituisce la scheda.
    base: il modello su cui e' stato addestrato, se la configurazione non lo dice bene (per esempio una cartella)."""
    src, dst = Path(src), Path(dst)
    cfg = json.loads((src / CONFIG).read_text(encoding="utf-8"))
    if str(cfg.get("peft_type", "LORA")).upper() != "LORA" or cfg.get("use_dora"):
        raise Errore("solo adattatori LoRA semplici")
    if cfg.get("use_rslora") or cfg.get("rank_pattern") or cfg.get("alpha_pattern") or cfg.get("modules_to_save") \
            or cfg.get("bias", "none") != "none" or cfg.get("fan_in_fan_out"):
        raise Errore("opzioni LoRA non previste nell'app (rslora, rank_pattern, alpha_pattern, modules_to_save, bias)")
    nota = base_app(base or cfg.get("base_model_name_or_path"))
    if not nota:
        raise Errore(f"e' fatto per un modello che l'app non usa: {base or cfg.get('base_model_name_or_path')}")
    base, revisione = nota
    r, alpha = int(cfg["r"]), float(cfg["lora_alpha"])

    pesi, moduli, strati, coppie = {}, set(), set(), {}
    for k, (dtype, forma, raw) in leggi_safetensors(src / "adapter_model.safetensors").items():
        m = CHIAVE.match(k)
        if not m:
            raise Errore(f"peso non riconosciuto: {k}")
        n, modulo, ab = int(m.group(1)), m.group(2), m.group(3)
        if len(forma) != 2 or forma[0 if ab == "A" else 1] != r:
            raise Errore(f"{k}: forma {forma} con r = {r}")
        raw = in_bf16(dtype, raw)
        if not finiti(raw):
            raise Errore(f"{k}: contiene valori non validi (NaN o infinito): addestramento da buttare")
        nuovo = f"{PREFISSO}{n}.{modulo}.lora_{ab.lower()}"
        pesi[nuovo] = ([forma[1], forma[0]], trasponi(raw, forma[0], forma[1]))
        moduli.add(modulo); strati.add(n); coppie.setdefault((n, modulo), set()).add(ab)
    if not pesi:
        raise Errore("nessun peso LoRA nell'adattatore")
    if any(v != {"A", "B"} for v in coppie.values()):
        raise Errore("mancano dei pesi (lora_A senza lora_B o viceversa)")

    head, off = {}, 0
    for k in sorted(pesi):
        forma, raw = pesi[k]
        head[k] = {"dtype": "BF16", "shape": forma, "data_offsets": [off, off + len(raw)]}
        off += len(raw)
    hb = json.dumps(dict({"__metadata__": {"format": "mlx"}}, **head), separators=(",", ":")).encode()
    hb += b" " * (-len(hb) % 8)
    corpo = b"".join([struct.pack("<Q", len(hb)), hb] + [pesi[k][1] for k in sorted(pesi)])

    v = versione_file(versione)
    scheda = {"id": hashlib.sha256(corpo).hexdigest()[:16], "nome": nome or src.name, "versione": v,
              "tipo": "adattatore", "base": base, "base_revisione": revisione, "byte": len(corpo)}
    for a, b in (("esempi", "esempi"), ("examples", "esempi"), ("valid_loss", "valid_loss")):
        if info and info.get(a) is not None:
            scheda[b] = info[a]

    tmp = dst.with_name("." + dst.name + "-nuovo")
    shutil.rmtree(tmp, ignore_errors=True)
    tmp.mkdir(parents=True)
    (tmp / PESI).write_bytes(corpo)
    (tmp / CONFIG).write_text(json.dumps({
        "fine_tune_type": "lora", "num_layers": max(strati) + 1,
        "lora_parameters": {"rank": r, "scale": alpha / r, "dropout": 0.0, "keys": sorted(moduli)}}, indent=1), encoding="utf-8")
    (tmp / VERSIONE).write_text(v + "\n", encoding="utf-8")
    (tmp / SCHEDA).write_text(json.dumps(scheda, ensure_ascii=False, indent=1), encoding="utf-8")
    controlla(tmp)
    shutil.rmtree(dst, ignore_errors=True)
    os.replace(tmp, dst)
    return scheda


def controlla(cartella):
    """Controlla una cartella MLX gia' convertita: gli stessi controlli che fa l'app prima di usarla."""
    d = Path(cartella)
    c = json.loads((d / CONFIG).read_text(encoding="utf-8"))
    p = c["lora_parameters"]
    r, keys = int(p["rank"]), set(p["keys"])
    if c.get("fine_tune_type") != "lora" or float(p["scale"]) <= 0:
        raise Errore("adapter_config.json non valido")
    pesi = leggi_safetensors(d / PESI)
    for k, (dtype, forma, raw) in pesi.items():
        m = re.match(re.escape(PREFISSO) + r"(\d+)\.(.+)\.lora_([ab])$", k)
        if not m or int(m.group(1)) >= c["num_layers"] or m.group(2) not in keys:
            raise Errore(f"peso non previsto: {k}")
        if forma[1 if m.group(3) == "a" else 0] != r or len(raw) != 2 * forma[0] * forma[1]:
            raise Errore(f"{k}: forma sbagliata {forma}")
    return len(pesi)


def main():
    ap = argparse.ArgumentParser(description="Converte un adattatore LoRA da PEFT a MLX per l'app CanaliAI")
    ap.add_argument("src"); ap.add_argument("dst")
    ap.add_argument("--nome"); ap.add_argument("--versione")
    ap.add_argument("--base", help="modello su cui e' stato addestrato, se la configurazione non lo dice")
    ap.add_argument("--info", help="file JSON con examples e valid_loss ")
    a = ap.parse_args()
    try:
        s = converti(a.src, a.dst, a.nome, a.versione,
                     json.loads(Path(a.info).read_text(encoding="utf-8")) if a.info else None, a.base)
    except (Errore, OSError, ValueError, KeyError) as e:
        sys.exit(f"adattatore non convertito: {e}")
    print(f"adattatore pronto in {a.dst}: {s['nome']} · id {s['id']} · versione {s['versione']} · {s['byte'] / 2**20:.0f} MB")


if __name__ == "__main__":
    main()
