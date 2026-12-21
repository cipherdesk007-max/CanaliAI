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


_DT = {"F32": np.float32, "F16": np.float16, "BF16": "bf16", "I64": np.int64, "I32": np.int32, "U8": np.uint8,
       "F64": np.float64, "BOOL": np.bool_, "U32": np.uint32, "U16": np.uint16, "I8": np.int8, "I16": np.int16}


def read_safetensors(path):
    """Legge un .safetensors senza torch e senza safetensors: anche bfloat16 (diventa float32)."""
    with open(path, "rb") as f:
        n = struct.unpack("<Q", f.read(8))[0]
        header = json.loads(f.read(n))
        base = 8 + n
        for name, info in header.items():
            if name == "__metadata__":
                continue
            a, b = info["data_offsets"]
            f.seek(base + a)
            raw = f.read(b - a)
            dt = _DT.get(info["dtype"])
            if dt is None:
                raise ValueError(f"tipo {info['dtype']} non gestito ({name})")
            if dt == "bf16":
                arr = (np.frombuffer(raw, dtype=np.uint16).astype(np.uint32) << np.uint32(16)).view(np.float32)
            else:
                arr = np.frombuffer(raw, dtype=dt)
            yield name, arr.reshape(info["shape"])


def header_shapes(path):
    with open(path, "rb") as f:
        n = struct.unpack("<Q", f.read(8))[0]
        return [(k, v["shape"]) for k, v in json.loads(f.read(n)).items() if k != "__metadata__"]


# ---------------------------------------------------------------- Qwen3.5 (come mlx_lm/models/qwen3_5.py)
QWEN35 = ("qwen3_5", "qwen3_5_text")
NORM_SHIFT = (".input_layernorm.weight", ".post_attention_layernorm.weight", "model.norm.weight",
              ".q_norm.weight", ".k_norm.weight")


def qwen35_name(name):
    """Nomi Hugging Face -> nomi MLX ("language_model.model.*", senza visione e senza MTP)."""
    if name.startswith(("model.visual", "visual", "vision_tower", "mtp.", "model.mtp")):
        return None
    if name.startswith("model.language_model."):
        return "language_model.model." + name[len("model.language_model."):]
    if name.startswith("language_model."):
        return name
    if name.startswith("model."):
        return "language_model.model." + name[len("model."):]
    if name.startswith("lm_head."):
        return "language_model." + name
    return None


def qwen35_config(config, q):
    text = dict(config.get("text_config") or config)
    text["model_type"] = "qwen3_5_text"
    for k in ("architectures", "quantization", "quantization_config", "text_config", "vision_config", "auto_map"):
        text.pop(k, None)
    out = {"architectures": ["Qwen3_5ForConditionalGeneration"], "model_type": "qwen3_5",
           "tie_word_embeddings": text.get("tie_word_embeddings", config.get("tie_word_embeddings", False)),
           "text_config": text, "quantization": q, "quantization_config": q}
    for k in ("image_token_id", "video_token_id", "vision_start_token_id", "vision_end_token_id", "vision_config"):
        if k in config:
            out[k] = config[k]
    return out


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
    q35 = config.get("model_type") in QWEN35
    tied = config.get("tie_word_embeddings", (config.get("text_config") or {}).get("tie_word_embeddings", False))
    dst.mkdir(parents=True, exist_ok=True)

    shift = q35 and any("conv1d.weight" in n and shape[-1] != 1 for fp in files for n, shape in header_shapes(fp))
    tensors = (t for fp in files for t in read_safetensors(fp))  # uno alla volta: poca RAM anche con modelli grandi
    out, total, params = [], 0, 0
    for name, w in tensors:
        if q35:
            name = qwen35_name(name)
            if name is None:
                continue
        if tied and name.endswith("lm_head.weight"):
            continue
        if w.dtype not in (np.float32, np.float16):
            w = w.astype(np.float32)
        if q35:  # stesse correzioni di mlx_lm: conv1d (C,1,K) -> (C,K,1), norme Qwen3.5 salvate come (peso - 1)
            if "conv1d.weight" in name and w.shape[-1] != 1:
                w = np.moveaxis(w, 2, 1)
            if shift and w.ndim == 1 and name.endswith(NORM_SHIFT):
                w = w.astype(np.float32) + 1.0
        params += w.size
        if should_quantize(name, w.shape, a.group_size):
            q, s, b = quantize(w, a.group_size, a.bits)
            base = name[: -len(".weight")]
            out.append((name, "U32", q.shape, q.tobytes()))
            out.append((base + ".scales", "BF16", s.shape, to_bf16_bytes(s)))
            out.append((base + ".biases", "BF16", b.shape, to_bf16_bytes(b)))
        elif q35 and name.endswith("A_log"):  # come mlx_lm: A_log resta in float32
            out.append((name, "F32", w.shape, np.ascontiguousarray(w, dtype=np.float32).tobytes()))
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
    if q35:
        config = qwen35_config(config, q)
    else:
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
