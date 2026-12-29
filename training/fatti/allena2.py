"""Addestramento a sessioni: stesso metodo di allena.py (LoRA r16 sugli ultimi 16 strati, base a 4 bit simulati, conta solo la risposta), su GPU o CPU.
  python allena2.py --model CARTELLA --dati dati/v2 --out CARTELLA [--minuti 200]
Si ferma da solo quando finisce il tempo (esce con 3) e la volta dopo riparte dallo stesso passo: pesi, ottimizzatore, passo e ordine degli esempi stanno in ripresa.pt."""
import argparse, json, math, random, sys, time
from pathlib import Path
import torch
from transformers import AutoModelForCausalLM, AutoTokenizer
from peft import LoraConfig, get_peft_model
import gen
a = argparse.ArgumentParser(); a.add_argument('--model', required=True); a.add_argument('--dati', default='dati/v2'); a.add_argument('--out', required=True); a.add_argument('--epochs', type=float, default=2); a.add_argument('--lr', type=float, default=2e-4); a.add_argument('--rank', type=int, default=16)
a.add_argument('--accum', type=int, default=4); a.add_argument('--strati', type=int, default=16); a.add_argument('--saves', type=int, default=4); a.add_argument('--minuti', type=float, default=1e9); a.add_argument('--ogni', type=int, default=10); a.add_argument('--gia4bit', action='store_true', help='il modello e\' gia\' a 4 bit simulati'); a.add_argument('--passi', type=int, default=0, help='solo per prova')
a = a.parse_args(); torch.manual_seed(0); t0 = time.time(); out = Path(a.out); out.mkdir(parents=True, exist_ok=True); gpu = torch.cuda.is_available(); dev = 'cuda' if gpu else 'cpu'
log = lambda *x: print(time.strftime('[%H:%M:%S]'), *x, flush=True); tipo = torch.float16 if gpu and not torch.cuda.is_bf16_supported(including_emulation=False) else torch.bfloat16
tok = AutoTokenizer.from_pretrained(a.model)
def encode(m):
    kw = dict(tokenize=False, enable_thinking=False); p, f = (tok(tok.apply_chat_template(x, **kw, **y), add_special_tokens=False).input_ids for x, y in ((m[:-1], dict(add_generation_prompt=True)), (m, {}))); k = 0
    while k < min(len(p), len(f)) and p[k] == f[k]: k += 1
    return f, k
def load(n): return [(r['task'],) + encode(r['messages']) for r in map(json.loads, open(f'{a.dati}/{n}.jsonl', encoding='utf-8'))]
train, prova = load('train'), load('dev'); log(len(train), 'train', len(prova), 'dev', sum(len(x[1]) for x in train), 'token a giro, il piu\' lungo', max(len(x[1]) for x in train), dev, tipo)
model = AutoModelForCausalLM.from_pretrained(a.model, dtype=tipo, low_cpu_mem_usage=True)
if not a.gia4bit: log('strati a 4 bit simulati:', gen.fake4(model))
model.to(dev); model.config.use_cache = False
want = {'q_proj', 'k_proj', 'v_proj', 'o_proj', 'gate_proj', 'up_proj', 'down_proj', 'in_proj_qkv', 'in_proj_z', 'out_proj'}; have = {n.split('.')[-1] for n, m in model.named_modules() if isinstance(m, torch.nn.Linear)}; N = model.config.num_hidden_layers
model = get_peft_model(model, LoraConfig(r=a.rank, lora_alpha=2 * a.rank, task_type='CAUSAL_LM', target_modules=sorted(want & have), layers_to_transform=list(range(N - a.strati, N)), layers_pattern='layers'))
P = [p for p in model.parameters() if p.requires_grad]
for p in P: p.data = p.data.float()
model.gradient_checkpointing_enable(gradient_checkpointing_kwargs=dict(use_reentrant=False))
sca = torch.amp.GradScaler('cuda', enabled=gpu and tipo == torch.float16)
def loss_of(f, k):
    ids = torch.tensor([f], device=dev); pos = torch.arange(k - 1, len(f) - 1, device=dev)
    with torch.autocast(dev, dtype=tipo): lg = model(input_ids=ids, logits_to_keep=pos, use_cache=False).logits[0]
    return torch.nn.functional.cross_entropy(lg.float(), ids[0, k:])
@torch.no_grad()
def valuta():
    model.eval(); by = {}
    for t, f, k in prova: by.setdefault(t, []).append(loss_of(f, k).item())
    model.train(); v = [x for l in by.values() for x in l]; return sum(v) / len(v), {t: round(sum(l) / len(l), 3) for t, l in by.items()}
tot = math.ceil(len(train) * a.epochs); steps = a.passi or tot // a.accum; opt = torch.optim.AdamW(P, lr=a.lr, weight_decay=0.0)
sch = torch.optim.lr_scheduler.LambdaLR(opt, lambda s: min(1, (s + 1) / max(1, steps // 12)) * max(0.05, 0.5 * (1 + math.cos(math.pi * s / steps))))
order = []; e = 0
while len(order) < steps * a.accum: o = list(range(len(train))); random.Random(e).shuffle(o); order += o; e += 1
f = out / 'ripresa.pt'; step = 0; hist = []; firma = dict(train=len(train), steps=steps, accum=a.accum, lr=a.lr, token=sum(len(x[1]) for x in train))
if f.exists():
    r = torch.load(f, weights_only=True, map_location='cpu')
    if r['firma'] != firma: sys.exit('i dati o i numeri sono cambiati: usa una cartella nuova, non si mescola')
    for p, v in zip(P, r['pesi']): p.data.copy_(v)
    opt.load_state_dict(r['opt']); sch.load_state_dict(r['sch']); sca.load_state_dict(r['sca']) if r['sca'] else None; step, hist = r['step'], r['hist']; log('riparto dal passo', step)
else: v, b = valuta(); hist.append(dict(passo=0, dev=v, per_compito=b)); log(f'dev iniziale {v:.4f}', b)
def salva(): torch.save(dict(step=step, hist=hist, firma=firma, pesi=[p.data.cpu() for p in P], opt=opt.state_dict(), sch=sch.state_dict(), sca=sca.state_dict()), str(f) + '.t'); Path(str(f) + '.t').replace(f)
marks = {round(steps * (i + 1) / a.saves) for i in range(a.saves)}; model.train(); s0 = step; t1 = time.time(); run = []; saltati = 0
while step < steps:
    if (time.time() - t0) / 60 > a.minuti: salva(); log(f'tempo finito al passo {step}/{steps}: la prossima volta riparte da qui'); sys.exit(3)
    for i in order[step * a.accum:(step + 1) * a.accum]: l = loss_of(*train[i][1:]); run.append(l.item()); sca.scale(l / a.accum).backward()
    sca.unscale_(opt); g = torch.nn.utils.clip_grad_norm_(P, 1.0); saltati += not torch.isfinite(g); sca.step(opt); sca.update(); opt.zero_grad(set_to_none=True); sch.step(); step += 1
    if step - s0 == 1: log(f'primo passo in {time.time() - t1:.0f} s, stima {(time.time() - t1) * (steps - s0) / 60:.0f} min, memoria GPU {torch.cuda.max_memory_allocated() / 2**30 if gpu else 0:.1f} GiB')
    if step in marks: v, b = valuta(); d = out / f'passo-{step}'; model.save_pretrained(d); hist.append(dict(passo=step, dev=v, per_compito=b)); json.dump(hist, open(out / 'storia.json', 'w'), indent=1); salva(); log(f'salvato {d} dev {v:.4f}', b)
    if step % a.ogni == 0: salva(); log(f'passo {step}/{steps} perdita {sum(run) / len(run):.3f} mancano ~{(time.time() - t1) / (step - s0) * (steps - step) / 60:.0f} min, passi saltati {saltati}'); run = []
m = min(hist[1:], key=lambda x: x['dev']); json.dump(dict(scelto=m['passo'], dev=m['dev'], storia=hist), open(out / 'finito.json', 'w'), indent=1); log('FINITO, passo scelto sui dati dev:', m['passo'])
