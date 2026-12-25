"""Addestra UN adattatore LoRA dal modello base (stessa logica di training/pc/train_torch.py: solo la risposta conta, prompt mascherato).
In piu': bf16 su CPU con AMX, logits solo sulle parole della risposta (meno memoria e tempo), salvataggi intermedi e scelta sui dati dev.
  python allena.py --model Qwen/Qwen3.5-2B --out adattatore --epochs 3"""
import argparse, json, math, random, resource, time
from pathlib import Path
import torch
from transformers import AutoModelForCausalLM, AutoTokenizer
from peft import LoraConfig, get_peft_model
a = argparse.ArgumentParser(); a.add_argument('--model', default='Qwen/Qwen3.5-2B'); a.add_argument('--out', default='adattatore'); a.add_argument('--epochs', type=float, default=3)
a.add_argument('--lr', type=float, default=1e-4); a.add_argument('--rank', type=int, default=16); a.add_argument('--accum', type=int, default=4); a.add_argument('--saves', type=int, default=6); a.add_argument('--probe', type=int, default=0)
a.add_argument('--dtype', default='bfloat16'); a.add_argument('--checkpoint', action='store_true', help='meno memoria, piu lento')
a = a.parse_args(); torch.manual_seed(0); random.seed(0); torch.set_num_threads(4)
log = lambda *x: print(time.strftime('[%H:%M:%S]'), *x, flush=True)
tok = AutoTokenizer.from_pretrained(a.model)
def encode(m):
    kw = dict(tokenize=False, enable_thinking=False); p = tok(tok.apply_chat_template(m[:-1], add_generation_prompt=True, **kw), add_special_tokens=False).input_ids
    f = tok(tok.apply_chat_template(m, **kw), add_special_tokens=False).input_ids; k = 0
    while k < min(len(p), len(f)) and p[k] == f[k]: k += 1
    return f, k
def load(n): return [(r['task'],) + encode(r['messages']) for r in map(json.loads, open(f'dati/{n}.jsonl', encoding='utf-8'))]
train, dev = load('train'), load('dev'); tl = sum(len(x[1]) for x in train)
log(f'{len(train)} train, {len(dev)} dev, {tl} token per passata, il piu lungo {max(len(x[1]) for x in train)}')
# Il nucleo 'gated delta' tiene in memoria molte copie float32: si ricalcola nel ritorno (poco lavoro), tutto il resto resta in memoria.
import transformers.models.qwen3_5.modeling_qwen3_5 as Q
from torch.utils.checkpoint import checkpoint
_delta = Q.torch_chunk_gated_delta_rule
Q.torch_chunk_gated_delta_rule = lambda *x, **k: checkpoint(lambda *y: _delta(*y, **k), *x, use_reentrant=False) if torch.is_grad_enabled() else _delta(*x, **k)
model = AutoModelForCausalLM.from_pretrained(a.model, dtype=getattr(torch, a.dtype)); model.config.use_cache = False
want = {'q_proj', 'k_proj', 'v_proj', 'o_proj', 'gate_proj', 'up_proj', 'down_proj', 'in_proj_qkv', 'in_proj_z', 'out_proj'}
have = {n.split('.')[-1] for n, m in model.named_modules() if isinstance(m, torch.nn.Linear)}
model = get_peft_model(model, LoraConfig(r=a.rank, lora_alpha=2 * a.rank, lora_dropout=0.05, task_type='CAUSAL_LM', target_modules=sorted(want & have)))
P = [p for p in model.parameters() if p.requires_grad]
for p in P: p.data = p.data.float()
from peft.helpers import disable_input_dtype_casting
auto = lambda: torch.autocast('cpu', dtype=torch.bfloat16, enabled=a.dtype == 'bfloat16')
(model.gradient_checkpointing_enable(gradient_checkpointing_kwargs=dict(use_reentrant=False)), model.enable_input_require_grads()) if a.checkpoint else None
def loss_of(f, k):
    ids = torch.tensor([f]); pos = torch.arange(k - 1, len(f) - 1)
    with auto(), disable_input_dtype_casting(model): lg = model(input_ids=ids, logits_to_keep=pos, use_cache=False).logits[0].float()
    return torch.nn.functional.cross_entropy(lg, ids[0, k:])
@torch.no_grad()
def evaluate():
    model.eval(); by = {}
    for t, f, k in dev: by.setdefault(t, []).append(loss_of(f, k).item())
    model.train(); v = [x for l in by.values() for x in l]
    return sum(v) / len(v), {t: round(sum(l) / len(l), 3) for t, l in by.items()}
total = math.ceil(len(train) * a.epochs); steps = total // a.accum; opt = torch.optim.AdamW(P, lr=a.lr, weight_decay=0.0)
sch = torch.optim.lr_scheduler.LambdaLR(opt, lambda s: min(1, (s + 1) / max(1, steps // 12)) * max(0.05, 0.5 * (1 + math.cos(math.pi * s / steps))))
if a.probe: train = train[:a.probe]
else: v, b = evaluate(); log(f'dev iniziale {v:.3f} {b}')
order = []; e = 0
while len(order) < total: o = list(range(len(train))); random.Random(e).shuffle(o); order += o; e += 1
order = order[:a.probe or total]; model.train(); t0 = time.time(); run = []; hist = []; marks = {round(steps * (i + 1) / a.saves) for i in range(a.saves)}; step = 0
for n, i in enumerate(order, 1):
    _, f, k = train[i]; l = loss_of(f, k); (l / a.accum).backward(); run.append(l.item())
    if a.probe: log(len(f), round(l.item(), 3), f'{time.time() - t0:.1f}s', f'picco {resource.getrusage(resource.RUSAGE_SELF).ru_maxrss / 2**20:.1f} GiB'); continue
    if n % a.accum: continue
    torch.nn.utils.clip_grad_norm_(P, 1.0); opt.step(); opt.zero_grad(set_to_none=True); sch.step(); step += 1
    if step % 10 == 0: log(f'passo {step}/{steps} loss {sum(run) / len(run):.3f} mancano ~{(time.time() - t0) / step * (steps - step) / 60:.0f} min'); run = []
    if step in marks:
        v, b = evaluate(); d = Path(a.out) / f'passo-{step}'; model.save_pretrained(d); hist.append(dict(passo=step, dev=v, per_lavoro=b)); json.dump(hist, open(Path(a.out) / 'storia.json', 'w'), indent=1); log(f'salvato {d} dev {v:.3f} {b}')
