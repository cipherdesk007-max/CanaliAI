"""Un adattatore PEFT con i nomi e le misure di quelli veri per Qwen3.5 2B (300 pesi, 30 MB) e numeri a caso: per le prove senza PyTorch."""
import json, random, struct
from pathlib import Path

SOLO_ATTENZIONE = (3, 7, 11, 15, 19, 23)     # gli altri strati sono ricorrenti
MISURE = {"mlp.gate_proj": (2048, 6144), "mlp.up_proj": (2048, 6144), "mlp.down_proj": (6144, 2048)}
RICORRENTI = {"linear_attn.in_proj_qkv": (2048, 6144), "linear_attn.in_proj_z": (2048, 2048), "linear_attn.out_proj": (2048, 2048)}
ATTENZIONE = {"self_attn.q_proj": (2048, 4096), "self_attn.k_proj": (2048, 512), "self_attn.v_proj": (2048, 512), "self_attn.o_proj": (2048, 2048)}


def crea(cartella, base="Qwen/Qwen3.5-2B", seme=0, r=16):
    d = Path(cartella)
    d.mkdir(parents=True, exist_ok=True)
    caso, testa, corpo, off = random.Random(seme), {}, [], 0
    # numeri bfloat16 piccoli e validi: segno a caso, esponente fra 0x3A00 e 0x3BFF
    blocco = b"".join(struct.pack("<H", caso.choice((0, 0x8000)) | caso.randrange(0x3A00, 0x3C00)) for _ in range(50021))
    for n in range(24):
        for modulo, (dentro, fuori) in {**(ATTENZIONE if n in SOLO_ATTENZIONE else RICORRENTI), **MISURE}.items():
            for x, forma in (("A", [r, dentro]), ("B", [fuori, r])):
                lungo, da = 2 * forma[0] * forma[1], 2 * caso.randrange(1000)
                testa[f"base_model.model.model.layers.{n}.{modulo}.lora_{x}.weight"] = {"dtype": "BF16", "shape": forma, "data_offsets": [off, off + lungo]}
                corpo.append((blocco * (lungo // len(blocco) + 2))[da:da + lungo])
                off += lungo
    h = json.dumps(testa).encode()
    h += b" " * (-len(h) % 8)
    (d / "adapter_model.safetensors").write_bytes(struct.pack("<Q", len(h)) + h + b"".join(corpo))
    (d / "adapter_config.json").write_text(json.dumps({"peft_type": "LORA", "base_model_name_or_path": base, "r": r, "lora_alpha": 2 * r, "bias": "none"}))
    return d
