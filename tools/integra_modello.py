#!/usr/bin/env python3
"""Lato Claude / build su GitHub: prende CanaliAI-per-Claude.zip (adattatori LoRA dal Mac), li unisce al modello base in ordine,
converte in MLX 4-bit per l'iPhone e prepara modello-app.zip (cartella "canaliai-<data>/") da pubblicare nella
release "modello": la build dell'IPA lo mette dentro l'app (CanaliAI.app/ModelloIncluso).

  python tools/integra_modello.py CanaliAI-per-Claude.zip --out /percorso/lavoro
"""
import argparse, json, shutil, subprocess, sys, time, zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
PC = HERE.parent / "training" / "pc"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pacchetto")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    out = Path(a.out); shutil.rmtree(out, ignore_errors=True); out.mkdir(parents=True)
    src = Path(a.pacchetto)
    if src.is_file():  # lo zip dal Mac; oppure la cartella modello/ del repository (usata dalla build su GitHub)
        src = out / "pacchetto"
        with zipfile.ZipFile(a.pacchetto) as z:
            for n in z.namelist():  # niente percorsi strani nello zip
                if n.startswith("/") or ".." in Path(n).parts:
                    sys.exit(f"percorso non valido nello zip: {n}")
            z.extractall(src)
    ch = json.loads((src / "catena.json").read_text())
    base = ch.get("base") or "Qwen/Qwen3.5-2B"
    order = [o["nome"] for o in ch.get("ordine", [])]
    if not order:
        sys.exit("nessun adattatore nel pacchetto")
    print(f"base {base} · adattatori {order}", flush=True)

    import torch
    from peft import PeftModel
    from transformers import AutoModelForCausalLM, AutoTokenizer
    model = AutoModelForCausalLM.from_pretrained(base, dtype=torch.bfloat16)
    for name in order:
        d = src / "adattatori" / name
        model = PeftModel.from_pretrained(model, str(d), torch_device="cpu").merge_and_unload()
        print(f"unito {name}", flush=True)
    merged = out / "merged"
    model.save_pretrained(merged, safe_serialization=True)
    AutoTokenizer.from_pretrained(base).save_pretrained(merged)
    del model

    meta = {}
    if (src / "modello.json").exists():
        meta = json.loads((src / "modello.json").read_text())
    stamp = (ch["ordine"][-1].get("data") or meta.get("date") or time.strftime("%Y-%m-%d %H:%M"))
    name = "canaliai-" + stamp.replace(" ", "-").replace(":", "")
    app = out / "app" / name
    subprocess.run([sys.executable, str(PC / "mlx_export.py"), str(merged), str(app)], check=True)
    (app / "canaliai-versione.txt").write_text(stamp + "\n")
    (app / "canaliai.json").write_text(json.dumps(dict(meta, base=base, adattatori=order, data=stamp), ensure_ascii=False))
    shutil.rmtree(merged)
    zp = out / "modello-app.zip"
    with zipfile.ZipFile(zp, "w", zipfile.ZIP_STORED) as z:
        for f in sorted(app.rglob("*")):
            if f.is_file():
                z.write(f, f"{name}/{f.relative_to(app)}")
    print(f"pronto: {zp} ({zp.stat().st_size / 2**20:.0f} MB) · cartella {name}")
    (out / "nome.txt").write_text(name)


if __name__ == "__main__":
    main()
