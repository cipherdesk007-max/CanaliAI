#!/usr/bin/env python3
"""Addestramento LoRA con PyTorch + PEFT (funziona su Mac Intel, Linux, Windows, Colab).

Legge i file in formato chat (una riga = {"messages": [...]}) prodotti dall'app
("Esporta dati di training") o da training/data/seed-*.jsonl, impara SOLO le
risposte degli agenti (il prompt viene mascherato, come --mask-prompt di mlx-lm),
poi unisce l'adattatore al modello e salva una cartella Hugging Face completa.

Esempio:
  python train_torch.py --model Qwen/Qwen3.5-2B --data ../data --out ./modelli/canaliai
"""
import argparse, json, math, os, random, sys, time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
if __name__ == "__main__":
    import _python_giusto
    _python_giusto.assicura()


def _mps_ok(torch):
    """La GPU "MPS" funziona solo sui Mac con chip Apple (memoria unificata). Sui Mac Intel con scheda AMD
    PyTorch la segnala disponibile ma poi si ferma ("MPS backend is only supported on devices with unified
    memory"): li' si usa la CPU."""
    import platform
    return (platform.machine() == "arm64" and getattr(torch.backends, "mps", None) is not None
            and torch.backends.mps.is_available())

import torch
from transformers import AutoModelForCausalLM, AutoTokenizer
from peft import LoraConfig, get_peft_model


def log(*a):
    print(time.strftime("[%H:%M:%S]"), *a, flush=True)


def load_jsonl(paths):
    rows = []
    for p in paths:
        with open(p, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                obj = json.loads(line)
                msgs = obj.get("messages")
                if msgs and msgs[-1].get("role") == "assistant":
                    rows.append(msgs)
    return rows


def collect(data):
    """data puo' essere una cartella (prende *train*.jsonl / *valid*.jsonl) o un file."""
    p = Path(data)
    if p.is_file():
        rows = load_jsonl([p])
        random.Random(0).shuffle(rows)
        n = max(1, len(rows) // 10) if len(rows) >= 10 else 0
        return rows[n:], rows[:n]
    train = sorted(set(p.glob("*train*.jsonl")))  # include seed-train.jsonl e canaliai-training.jsonl, una volta
    valid = sorted(p.glob("*valid*.jsonl"))
    if not train:
        sys.exit(f"Nessun file *train*.jsonl in {p}")
    return load_jsonl(train), load_jsonl(valid)


def render(tok, msgs, **kw):
    try:  # Qwen3: niente ragionamento, risposta JSON diretta (come /no_think nell'app)
        return tok.apply_chat_template(msgs, tokenize=False, enable_thinking=False, **kw)
    except TypeError:
        return tok.apply_chat_template(msgs, tokenize=False, **kw)


def encode(tok, msgs, max_len):
    prompt = render(tok, msgs[:-1], add_generation_prompt=True)
    full = render(tok, msgs)
    p_ids = tok(prompt, add_special_tokens=False)["input_ids"]
    f_ids = tok(full, add_special_tokens=False)["input_ids"]
    # quanta parte iniziale e' identica al prompt -> mascherata (-100)
    k = 0
    while k < min(len(p_ids), len(f_ids)) and p_ids[k] == f_ids[k]:
        k += 1
    labels = [-100] * k + f_ids[k:]
    if len(f_ids) > max_len:  # taglia il prompt da sinistra, mai la risposta
        cut = len(f_ids) - max_len
        if cut >= k:
            return None
        f_ids, labels = f_ids[cut:], labels[cut:]
    if all(l == -100 for l in labels):
        return None
    return f_ids, labels


def targets(model):
    """Livelli lineari da adattare: attenzione + MLP (Qwen3), e anche l'attenzione lineare di Qwen3.5."""
    want = {"q_proj", "k_proj", "v_proj", "o_proj", "gate_proj", "up_proj", "down_proj",
            "in_proj_qkv", "in_proj_z", "out_proj"}
    have = {n.split(".")[-1] for n, m in model.named_modules() if isinstance(m, torch.nn.Linear)}
    return sorted(want & have)


def pick_device(want):
    if want != "auto":
        return want
    if torch.cuda.is_available():
        return "cuda"
    if _mps_ok(torch):
        return "mps"
    return "cpu"


def batches(items, bs, shuffle, seed):
    idx = list(range(len(items)))
    if shuffle:
        random.Random(seed).shuffle(idx)
    for i in range(0, len(idx), bs):
        yield [items[j] for j in idx[i:i + bs]]


def collate(batch, pad_id, device):
    L = max(len(x[0]) for x in batch)
    ids = torch.full((len(batch), L), pad_id, dtype=torch.long)
    lab = torch.full((len(batch), L), -100, dtype=torch.long)
    att = torch.zeros((len(batch), L), dtype=torch.long)
    for i, (a, b) in enumerate(batch):
        ids[i, :len(a)] = torch.tensor(a)
        lab[i, :len(b)] = torch.tensor(b)
        att[i, :len(a)] = 1
    return ids.to(device), att.to(device), lab.to(device)


@torch.no_grad()
def evaluate(model, items, pad_id, device, amp):
    if not items:
        return float("nan")
    model.eval()
    tot, n = 0.0, 0
    for b in batches(items, 1, False, 0):
        ids, att, lab = collate(b, pad_id, device)
        with amp():
            out = model(input_ids=ids, attention_mask=att, labels=lab)
        tot += out.loss.item()
        n += 1
    model.train()
    return tot / max(1, n)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", default=os.environ.get("BASE", "Qwen/Qwen3.5-2B"))
    ap.add_argument("--data", default=str(Path(__file__).resolve().parent.parent / "data"))
    ap.add_argument("--out", default="./modelli/canaliai")
    ap.add_argument("--epochs", type=float, default=3)
    ap.add_argument("--lr", type=float, default=1e-4)
    ap.add_argument("--rank", type=int, default=16)
    ap.add_argument("--max-len", type=int, default=1536)
    ap.add_argument("--grad-accum", type=int, default=4)
    ap.add_argument("--device", default="auto", help="auto | cuda | mps | cpu")
    ap.add_argument("--dtype", default="auto", help="auto | float16 | bfloat16 | float32")
    ap.add_argument("--no-merge", action="store_true", help="salva solo l'adattatore LoRA")
    ap.add_argument("--upload-repo", default="", help="utente/nome su Hugging Face (opzionale)")
    a = ap.parse_args()

    torch.manual_seed(0)
    device = pick_device(a.device)
    # cuda: fp16 (T4 di Colab) o bf16 (A100); cpu/mps: fp32, piu' lento ma stabile
    if device == "cuda":
        dtype = torch.bfloat16 if torch.cuda.is_bf16_supported() else torch.float16
    elif device == "mps":
        dtype = torch.float16  # le GPU dei Mac (anche AMD sugli Intel) hanno poca memoria: meta' spazio
    else:
        # bfloat16 anche su CPU: meta' RAM (Qwen3.5 2B: ~7 GB invece di >15) e piu' veloce; gli adattatori LoRA restano fp32
        dtype = torch.bfloat16
    if a.dtype != "auto":
        dtype = getattr(torch, a.dtype)
    if device == "cpu":
        torch.set_num_threads(max(1, os.cpu_count() or 1))
    log(f"modello {a.model} · dispositivo {device} · {dtype}")

    tok = AutoTokenizer.from_pretrained(a.model)
    if tok.pad_token_id is None:
        tok.pad_token = tok.eos_token
    train_rows, valid_rows = collect(a.data)
    train = [e for e in (encode(tok, m, a.max_len) for m in train_rows) if e]
    valid = [e for e in (encode(tok, m, a.max_len) for m in valid_rows) if e]
    log(f"esempi: {len(train)} train · {len(valid)} valid (scartati {len(train_rows) + len(valid_rows) - len(train) - len(valid)})")
    if not train:
        sys.exit("Nessun esempio utilizzabile.")

    try:  # transformers 5: "dtype"; versioni vecchie: "torch_dtype"
        model = AutoModelForCausalLM.from_pretrained(a.model, dtype=dtype)
    except TypeError:
        model = AutoModelForCausalLM.from_pretrained(a.model, torch_dtype=dtype)
    model.to(device)
    model.config.use_cache = False
    if hasattr(model, "gradient_checkpointing_enable"):
        model.gradient_checkpointing_enable()
        model.enable_input_require_grads()
    cfg = LoraConfig(r=a.rank, lora_alpha=a.rank * 2, lora_dropout=0.05, task_type="CAUSAL_LM",
                     target_modules=targets(model))
    model = get_peft_model(model, cfg)
    for p in model.parameters():  # adattatori in fp32 anche con modello fp16
        if p.requires_grad:
            p.data = p.data.float()
    model.print_trainable_parameters()

    use_amp = device == "cuda" and dtype != torch.float32
    amp = (lambda: torch.autocast("cuda", dtype=dtype)) if use_amp else (lambda: torch.autocast("cpu", enabled=False))
    scaler = torch.cuda.amp.GradScaler() if use_amp and dtype == torch.float16 else None

    params = [p for p in model.parameters() if p.requires_grad]
    opt = torch.optim.AdamW(params, lr=a.lr, weight_decay=0.0)
    steps = max(1, math.ceil(len(train) * a.epochs / a.grad_accum))
    sched = torch.optim.lr_scheduler.LambdaLR(
        opt, lambda s: min(1.0, (s + 1) / max(1, steps // 10)) * max(0.05, 1 - s / steps))

    log(f"passi di ottimizzazione: {steps} · loss valid iniziale {evaluate(model, valid, tok.pad_token_id, device, amp):.3f}")
    model.train()
    step, seen, best = 0, 0, float("inf")
    total_items = math.ceil(len(train) * a.epochs)
    t0 = time.time()
    epoch = 0
    while seen < total_items:
        run_loss, k = 0.0, 0
        for b in batches(train, 1, True, epoch):
            if seen >= total_items:
                break
            ids, att, lab = collate(b, tok.pad_token_id, device)
            with amp():
                loss = model(input_ids=ids, attention_mask=att, labels=lab).loss / a.grad_accum
            (scaler.scale(loss) if scaler else loss).backward()
            run_loss += loss.item() * a.grad_accum
            k += 1
            seen += 1
            if seen % a.grad_accum == 0 or seen == total_items:
                if scaler:
                    scaler.unscale_(opt)
                torch.nn.utils.clip_grad_norm_(params, 1.0)
                (scaler.step(opt) if scaler else opt.step())
                if scaler:
                    scaler.update()
                opt.zero_grad(set_to_none=True)
                sched.step()
                step += 1
                eta = (time.time() - t0) / step * (steps - step)
                log(f"passo {step}/{steps} · loss {run_loss / k:.3f} · mancano ~{eta / 60:.0f} min")
                run_loss, k = 0.0, 0
        epoch += 1
        v = evaluate(model, valid, tok.pad_token_id, device, amp)
        log(f"fine epoca {epoch} · loss valid {v:.3f}")
        best = min(best, v)

    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    model.save_pretrained(out / "adapter")
    if a.no_merge:
        log(f"adattatore salvato in {out / 'adapter'}")
        return
    log("unisco l'adattatore al modello…")
    merged = model.merge_and_unload()
    merged.config.use_cache = True
    # bfloat16 = meta' spazio su disco (2B: ~4 GB invece di 8); mlx_export.py e il server lo leggono
    merged = merged.to(torch.float16 if device == "cuda" else torch.bfloat16)
    merged.save_pretrained(out / "merged", safe_serialization=True)
    tok.save_pretrained(out / "merged")
    (out / "merged" / "canaliai.json").write_text(json.dumps(
        {"base": a.model, "examples": len(train), "valid_loss": best if best != float("inf") else None, "date": time.strftime("%Y-%m-%d %H:%M")}))
    log(f"modello pronto: {out / 'merged'}")
    if a.upload_repo:
        from huggingface_hub import HfApi
        HfApi().create_repo(a.upload_repo, exist_ok=True)
        HfApi().upload_folder(folder_path=str(out / "merged"), repo_id=a.upload_repo)
        log(f"caricato su https://huggingface.co/{a.upload_repo}")


if __name__ == "__main__":
    try:
        main()
    except RuntimeError as e:
        # memoria della GPU finita (es. Mac Intel con AMD): riparte da solo sulla CPU, piu' lento ma sicuro
        msg = str(e).lower()
        if ("out of memory" in msg or "mps" in msg) and not os.environ.get("CANALIAI_CPU_RETRY"):
            log("la scheda video non va bene per il training (memoria o MPS): riparto sulla CPU")
            os.environ["CANALIAI_CPU_RETRY"] = "1"
            os.execv(sys.executable, [sys.executable] + sys.argv + ["--device", "cpu", "--dtype", "bfloat16"])
        raise
