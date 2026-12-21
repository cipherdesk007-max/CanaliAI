#!/usr/bin/env python3
"""Converte un modello Hugging Face (cartella con *.safetensors) nel formato MLX 4-bit
che l'app CanaliAI carica sull'iPhone, SENZA bisogno di MLX: funziona su Mac Intel,
Linux e Windows, solo con numpy + safetensors.

Stesso formato di `mlx_lm.convert -q --q-bits 4 --q-group-size 64`:
pesi uint32 (8 valori da 4 bit), scales e biases per gruppo, quantizzazione "affine".

  python mlx_export.py ~/CanaliAI-PC/modelli/canaliai/merged ~/CanaliAI-PC/modelli/canaliai-mlx
"""
import argparse, json, shutil, struct, sys
from pathlib import Path

import numpy as np
from safetensors import safe_open

TOKENIZER_FILES = ["tokenizer.json", "tokenizer_config.json", "special_tokens_map.json", "vocab.json",
                   "merges.txt", "added_tokens.json", "chat_template.jinja", "generation_config.json"]


def to_bf16_bytes(a):
    """float32 -> bfloat16 (arrotondamento al piu' vicino, pari), come byte grezzi."""
    a = np.ascontiguousarray(a, dtype=np.float32)
    u = a.view(np.uint32)
    rounded = u + (np.uint32(0x7FFF) + ((u >> np.uint32(16)) & np.uint32(1)))
    out = (rounded >> np.uint32(16)).astype(np.uint16)
    nan = np.isnan(a)
    if nan.any():
        out[nan] = 0x7FC0
    return out.tobytes()


def quantize(w, group_size=64, bits=4):
    """Quantizzazione affine come MLX: w ~= scale * q + bias, q in [0, 2^bits - 1]."""
    w = np.asarray(w, dtype=np.float32)
    rows, cols = w.shape
    g = w.reshape(rows, cols // group_size, group_size)
    n_bins = (1 << bits) - 1
    w_max = g.max(axis=-1, keepdims=True)
    w_min = g.min(axis=-1, keepdims=True)
    mask = np.abs(w_min) > np.abs(w_max)
    scales = np.maximum((w_max - w_min) / n_bins, 1e-7)
    scales = np.where(mask, scales, -scales)
    edge = np.where(mask, w_min, w_max)
    q0 = np.round(edge / scales)
    safe_q0 = np.where(q0 == 0, 1, q0)
    scales = np.where(q0 != 0, edge / safe_q0, scales)
    biases = np.where(q0 == 0, 0, edge)
    q = np.clip(np.round((g - biases) / scales), 0, n_bins).astype(np.uint32)
    per = 32 // bits
    q = q.reshape(rows, cols // per, per)
    packed = np.zeros((rows, cols // per), dtype=np.uint32)
    for i in range(per):
        packed |= q[:, :, i] << np.uint32(bits * i)
    return packed, scales.reshape(rows, -1), biases.reshape(rows, -1)


def write_safetensors(path, tensors):
    """tensors: lista di (nome, dtype_str, shape, bytes)."""
    header, offset = {}, 0
    for name, dt, shape, data in tensors:
        header[name] = {"dtype": dt, "shape": list(shape), "data_offsets": [offset, offset + len(data)]}
        offset += len(data)
    header["__metadata__"] = {"format": "mlx"}
    h = json.dumps(header, separators=(",", ":")).encode()
    h += b" " * ((8 - len(h) % 8) % 8)
    with open(path, "wb") as f:
        f.write(struct.pack("<Q", len(h)))
        f.write(h)
        for _, _, _, data in tensors:
            f.write(data)


def should_quantize(name, shape, group_size):
    return (name.endswith(".weight") and len(shape) == 2 and shape[-1] % group_size == 0
            and "norm" not in name)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("dst")
    ap.add_argument("--group-size", type=int, default=64)
    ap.add_argument("--bits", type=int, default=4)
    a = ap.parse_args()
    src, dst = Path(a.src), Path(a.dst)
    files = sorted(src.glob("*.safetensors"))
    if not files:
        sys.exit(f"nessun .safetensors in {src}")
    config = json.loads((src / "config.json").read_text())
    tied = config.get("tie_word_embeddings", False)
    dst.mkdir(parents=True, exist_ok=True)

    out, total, params = [], 0, 0
    for fp in files:
        with safe_open(fp, "np") as f:
            for name in f.keys():
                if tied and name == "lm_head.weight":
                    continue
                w = f.get_tensor(name)
                if w.dtype not in (np.float32, np.float16):
                    w = w.astype(np.float32)
                params += w.size
                if should_quantize(name, w.shape, a.group_size):
                    q, s, b = quantize(w, a.group_size, a.bits)
                    base = name[: -len(".weight")]
                    out.append((name, "U32", q.shape, q.tobytes()))
                    out.append((base + ".scales", "BF16", s.shape, to_bf16_bytes(s)))
                    out.append((base + ".biases", "BF16", b.shape, to_bf16_bytes(b)))
                else:
                    out.append((name, "BF16", w.shape, to_bf16_bytes(w)))
                print(f"  {name} {tuple(w.shape)}", flush=True)
    out.sort(key=lambda t: t[0])
    write_safetensors(dst / "model.safetensors", out)
    total = sum(len(t[3]) for t in out)
    (dst / "model.safetensors.index.json").write_text(json.dumps(
        {"metadata": {"total_size": total, "total_parameters": params},
         "weight_map": {t[0]: "model.safetensors" for t in out}}, indent=2))

    q = {"group_size": a.group_size, "bits": a.bits, "mode": "affine"}
    config["quantization"] = q
    config["quantization_config"] = q
    config["torch_dtype"] = "bfloat16"
    (dst / "config.json").write_text(json.dumps(config, indent=2))
    for t in TOKENIZER_FILES:
        if (src / t).exists():
            shutil.copy(src / t, dst / t)
    extra = src / "canaliai.json"
    if extra.exists():
        shutil.copy(extra, dst / "canaliai.json")
    print(f"pronto: {dst} ({total / 2**30:.2f} GB)")


if __name__ == "__main__":
    main()
