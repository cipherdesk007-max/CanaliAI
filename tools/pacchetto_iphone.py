#!/usr/bin/env python3
"""Divide un modello MLX (cartella) in parti .canaliai sotto i 380 MB, da mandare in chat e importare nell'app
(Agenti > Importa modello). Ogni parte contiene file interi: i pesi vengono ridivisi in piu' safetensors.

Formato di una parte: b"CANALIAI" + u64 LE lunghezza intestazione + intestazione JSON
  {"modello": nome, "parte": i, "parti": n, "file": [{"nome": ..., "byte": ...}, ...]}  + i byte dei file in ordine.

  python tools/pacchetto_iphone.py <cartella-modello> <cartella-uscita> [--max-mb 450]
"""
import argparse, json, struct
from pathlib import Path

MAGIC = b"CANALIAI"


def read_st(path):
    with open(path, "rb") as f:
        n = struct.unpack("<Q", f.read(8))[0]
        head = json.loads(f.read(n))
    meta = head.pop("__metadata__", None)
    return head, meta, 8 + n


def reshard(src_dir, tmp, max_bytes):
    """Riscrive i pesi in shard <= max_bytes (copiando i byte, senza ricalcolare nulla)."""
    tensors = []  # (nome, info, file, offset_base)
    meta = None
    for st in sorted(src_dir.glob("*.safetensors")):
        head, m, base = read_st(st)
        meta = meta or m
        for k, v in head.items():
            tensors.append((k, v, st, base))
    tensors.sort(key=lambda t: t[0])
    groups, cur, size = [], [], 0
    for t in tensors:
        b = t[1]["data_offsets"][1] - t[1]["data_offsets"][0]
        if cur and size + b > max_bytes:
            groups.append(cur); cur, size = [], 0
        cur.append(t); size += b
    if cur:
        groups.append(cur)
    names, weight_map = [], {}
    for i, g in enumerate(groups, 1):
        name = f"model-{i:05d}-of-{len(groups):05d}.safetensors"
        head, off = {}, 0
        for k, v, _, _ in g:
            b = v["data_offsets"][1] - v["data_offsets"][0]
            head[k] = {"dtype": v["dtype"], "shape": v["shape"], "data_offsets": [off, off + b]}
            off += b
            weight_map[k] = name
        if meta:
            head["__metadata__"] = meta
        hb = json.dumps(head, separators=(",", ":")).encode()
        hb += b" " * ((8 - len(hb) % 8) % 8)
        with open(tmp / name, "wb") as out:
            out.write(struct.pack("<Q", len(hb))); out.write(hb)
            for k, v, st, base in g:
                with open(st, "rb") as f:
                    f.seek(base + v["data_offsets"][0])
                    left = v["data_offsets"][1] - v["data_offsets"][0]
                    while left:
                        chunk = f.read(min(left, 1 << 24)); out.write(chunk); left -= len(chunk)
        names.append(name)
    idx = {"metadata": {"total_size": sum(t[1]["data_offsets"][1] - t[1]["data_offsets"][0] for t in tensors)},
           "weight_map": weight_map}
    (tmp / "model.safetensors.index.json").write_text(json.dumps(idx, indent=1))
    return names


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src"); ap.add_argument("out")
    ap.add_argument("--max-mb", type=int, default=380)
    a = ap.parse_args()
    src, out = Path(a.src), Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    tmp = out / ".shard"; tmp.mkdir(exist_ok=True)
    for f in tmp.iterdir():
        f.unlink()
    max_bytes = a.max_mb * 2**20 - 8 * 2**20  # margine per intestazioni e file piccoli
    shards = reshard(src, tmp, max_bytes)
    small = [f for f in sorted(src.iterdir()) if f.is_file() and not f.name.endswith(".safetensors")
             and f.name != "model.safetensors.index.json"] + [tmp / "model.safetensors.index.json"]
    parts = [small + [tmp / shards[0]]] + [[tmp / s] for s in shards[1:]]
    model = src.name
    for i, files in enumerate(parts, 1):
        head = {"modello": model, "parte": i, "parti": len(parts),
                "file": [{"nome": f.name, "byte": f.stat().st_size} for f in files]}
        hb = json.dumps(head, ensure_ascii=False).encode()
        p = out / f"CanaliAI-modello-parte{i}di{len(parts)}.canaliai"
        with open(p, "wb") as o:
            o.write(MAGIC); o.write(struct.pack("<Q", len(hb))); o.write(hb)
            for f in files:
                with open(f, "rb") as fi:
                    while chunk := fi.read(1 << 24):
                        o.write(chunk)
        print(f"{p.name}: {p.stat().st_size / 2**20:.0f} MB · {[f.name for f in files]}")
    for f in tmp.iterdir():
        f.unlink()
    tmp.rmdir()


if __name__ == "__main__":
    main()
