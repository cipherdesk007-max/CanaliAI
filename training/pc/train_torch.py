#!/usr/bin/env python3
"""Addestramento LoRA sulla CPU del Mac (PyTorch + PEFT). Lo lancia motore.py: non serve avviarlo a mano.

La prima volta (o da zero) crea un adattatore vuoto sul modello base; poi continua SEMPRE lo stesso e impara gli esempi
della cartella di lavoro, che sono solo dell'utente. Non unisce niente al modello base: il risultato è un adattatore nuovo di pochi MB.

Cartella di lavoro (--lavoro):
  lavoro.json      {"partenza": cartella PEFT | null = adattatore vuoto, "lr": 1e-4, "gruppo": 4, "loss_prima": 0.66 | null, "chiave": "..."}
  esempi.jsonl     esempi da imparare, già in ordine e con le regole dell'utente
  controllo.jsonl  esempi solo per misurare (mai imparati)
  punto.pt         punto di ripresa, scritto dal programma: se il lavoro si interrompe riparte da qui
  nuovo/           adattatore finito (formato PEFT)
  esito.json       loss prima e dopo, tempi, memoria

Uscita: righe leggibili, più righe "@{json}" con l'avanzamento per motore.py.
"""
import argparse, json, math, os, resource, sys, threading, time
import warnings
from pathlib import Path

# con altre app aperte i core che aspettano gli altri non devono girare a vuoto: rallenterebbe tutto
os.environ.setdefault("KMP_BLOCKTIME", "0")
os.environ.setdefault("OMP_WAIT_POLICY", "PASSIVE")
warnings.filterwarnings("ignore", category=FutureWarning)
sys.path.insert(0, str(Path(__file__).resolve().parent))
if __name__ == "__main__":
    import _python_giusto
    _python_giusto.assicura()

import torch

MAX_TOKEN = 1536
GRUPPO = 4          # esempi per ogni aggiornamento dei pesi
SALVA_OGNI = 180    # secondi minimi tra due punti di ripresa
# adattatore nuovo: attenzione, parte ricorrente e parte densa di ogni strato
FORMA = dict(r=16, lora_alpha=32, lora_dropout=0.05, bias="none", task_type="CAUSAL_LM",
             target_modules=["q_proj", "k_proj", "v_proj", "o_proj", "in_proj_qkv", "in_proj_z", "out_proj", "gate_proj", "up_proj", "down_proj"])
FILE_BASE = ["*.json", "*.safetensors", "*.jinja", "merges.txt"]


def log(*a):
    print(time.strftime("[%H:%M:%S]"), *a, flush=True)


def avanza(**k):
    print("@" + json.dumps(k, ensure_ascii=False), flush=True)


def sorveglia_genitore():
    """Se il servizio muore, questo processo non deve restare orfano a mangiare RAM e CPU."""
    padre = os.getppid()

    def giro():
        while os.getppid() == padre:
            time.sleep(3)
        os._exit(75)
    threading.Thread(target=giro, daemon=True).start()


def picco_gb():
    r = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    return r / 2**30 if sys.platform == "darwin" else r / 2**20


def core_fisici():
    import psutil
    scelti = os.environ.get("CANALIAI_CORE", "")
    return int(scelti) if scelti.isdigit() and int(scelti) else psutil.cpu_count(logical=False) or os.cpu_count() or 1


def bf16_vero():
    """bfloat16 solo dove la CPU lo fa davvero in hardware. Sui Mac Intel (AVX2) è emulato e va 4 volte più
    piano di float32: era il motivo dell'addestramento che non partiva mai."""
    if sys.platform == "darwin" or "AVX512" not in torch.backends.cpu.get_cpu_capability():
        return False
    return bool(torch.cpu._is_avx512_bf16_supported() or torch.cpu._is_amx_tile_supported())


class _Prodotto(torch.autograd.Function):
    """x @ W.T con W tenuta in bfloat16 e convertita in float32 un blocco alla volta, solo mentre serve.
    Stessi numeri di float32, ma i pesi occupano metà della RAM: così 16 GB bastano anche con altre app aperte."""
    BLOCCO = 2**24   # numeri convertiti per volta (64 MB)

    @staticmethod
    def forward(ctx, x, w):
        ctx.w = w
        righe = max(1, _Prodotto.BLOCCO // w.shape[1])
        if righe >= w.shape[0]:
            return x @ w.float().T
        y = x.new_empty(*x.shape[:-1], w.shape[0])
        for i in range(0, w.shape[0], righe):
            y[..., i:i + righe] = x @ w[i:i + righe].float().T
        return y

    @staticmethod
    def backward(ctx, g):
        w = ctx.w
        righe = max(1, _Prodotto.BLOCCO // w.shape[1])
        out = 0
        for i in range(0, w.shape[0], righe):
            out = out + g[..., i:i + righe] @ w[i:i + righe].float()
        return out, None


class LineareLeggero(torch.nn.Linear):
    def forward(self, x):
        y = _Prodotto.apply(x.float(), self.weight)
        return y if self.bias is None else y + self.bias.float()


class EmbeddingLeggero(torch.nn.Embedding):
    def forward(self, ids):
        return super().forward(ids).float()


def alleggerisci(model):
    """Modello base in bfloat16 su disco e in RAM, calcoli in float32."""
    for m in list(model.modules()):
        if type(m) is torch.nn.Linear:
            m.__class__ = LineareLeggero
        elif type(m) is torch.nn.Embedding:
            m.__class__ = EmbeddingLeggero
        else:   # norme, convoluzioni, stati: pochi numeri, float32 normale
            for n, p in m.named_parameters(recurse=False):
                if p.is_floating_point():
                    p.data = p.data.float()
    return model


def cartella_base(base):
    """Cartella locale del modello base; la prima volta lo scarica (~4.5 GB) e riprende se si interrompe."""
    if Path(base).is_dir():
        return base
    os.environ.setdefault("HF_HUB_DISABLE_PROGRESS_BARS", "1")
    from huggingface_hub import constants, snapshot_download
    try:
        d = snapshot_download(base, allow_patterns=FILE_BASE, local_files_only=True)
        if (Path(d) / "config.json").exists() and list(Path(d).glob("*.safetensors")):
            return d
    except Exception:  # noqa: BLE001 - non c'è ancora
        pass
    log(f"scarico il modello base {base} (~4.5 GB, una volta sola)")
    deposito = Path(constants.HF_HUB_CACHE) / ("models--" + base.replace("/", "--")) / "blobs"
    fine = threading.Event()

    def guarda():
        while not fine.wait(5):
            gb = sum(f.stat().st_size for f in deposito.glob("*") if f.exists()) / 1e9 if deposito.exists() else 0
            avanza(fase="preparo", dettaglio=f"scarico il modello base: {gb:.1f} di 4.6 GB (una volta sola)",
                   progresso=min(0.99, gb / 4.6))
    threading.Thread(target=guarda, daemon=True).start()
    try:
        return snapshot_download(base, allow_patterns=FILE_BASE)
    except Exception as e:  # noqa: BLE001
        sys.exit(f"Non riesco a scaricare il modello base: controlla internet e riprova ({type(e).__name__}).")
    finally:
        fine.set()


def carica(base, adattatore, addestrabile, modo="auto"):
    """(tokenizer, modello base + adattatore) sulla CPU. adattatore None: uno nuovo, vuoto. Lo usa anche esame.py.
    modo: auto | bfloat16 (solo CPU che lo fanno in hardware) | leggero (pesi bf16, calcoli f32) | float32."""
    from peft import LoraConfig, PeftModel, get_peft_model
    from transformers import AutoModelForCausalLM, AutoTokenizer
    from transformers.utils import logging as avvisi
    avvisi.set_verbosity_error()
    avvisi.disable_progress_bar()
    torch.set_num_threads(core_fisici())
    if modo == "auto":
        modo = "bfloat16" if bf16_vero() else "leggero"
    d = cartella_base(base)
    tok = AutoTokenizer.from_pretrained(d)
    m = AutoModelForCausalLM.from_pretrained(d, dtype=torch.float32 if modo == "float32" else torch.bfloat16)
    if modo == "leggero":
        alleggerisci(m)
    if adattatore is None:
        m = get_peft_model(m, LoraConfig(**FORMA))
        m.peft_config["default"].base_model_name_or_path = base     # peft ci metterebbe la cartella di questo Mac
        return tok, m
    # torch_device="cpu": peft sceglierebbe da solo "mps", che sui Mac Intel si blocca
    m = PeftModel.from_pretrained(m, str(adattatore), is_trainable=addestrabile, torch_device="cpu")
    return tok, m


def leggi(p):
    if not Path(p).exists():
        return []
    with open(p, encoding="utf-8") as f:
        return [json.loads(l)["messages"] for l in f if l.strip()]


def codifica(tok, msgs, max_token=MAX_TOKEN):
    """(token, etichette): si impara solo la risposta. Se è troppo lungo si taglia l'inizio, mai la risposta."""
    prompt = tok.apply_chat_template(msgs[:-1], tokenize=False, add_generation_prompt=True, enable_thinking=False)
    tutto = tok.apply_chat_template(msgs, tokenize=False, enable_thinking=False)
    p = tok(prompt, add_special_tokens=False)["input_ids"]
    t = tok(tutto, add_special_tokens=False)["input_ids"]
    k = 0
    while k < min(len(p), len(t)) and p[k] == t[k]:
        k += 1
    if k == len(t):
        return None
    et = [-100] * k + t[k:]
    if len(t) > max_token:
        via = len(t) - max_token
        if via >= k:
            return None
        t, et = t[via:], et[via:]
    return t, et


def perdita(model, es):
    """Loss media sulla risposta. I punteggi si calcolano solo dove servono: 248 mila parole per ogni token costano."""
    ids = torch.tensor([es[0]])
    et = torch.tensor(es[1])
    dove = (et[1:] != -100).nonzero().flatten()
    logits = model(input_ids=ids, logits_to_keep=dove, use_cache=False).logits[0]
    return torch.nn.functional.cross_entropy(logits.float(), et[1:][dove])


@torch.no_grad()
def misura(model, esempi, titolo):
    model.eval()
    tot = 0.0
    for i, e in enumerate(esempi, 1):
        avanza(fase="addestro", dettaglio=f"{titolo}: {i} di {len(esempi)}")
        tot += perdita(model, e).item()
    model.train()
    return tot / len(esempi)


def salva(path, dati):
    tmp = path.with_name(path.name + ".tmp")
    torch.save(dati, tmp)
    os.replace(tmp, path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lavoro", required=True)
    ap.add_argument("--base", default="Qwen/Qwen3.5-2B")
    ap.add_argument("--modo", default="auto", choices=["auto", "leggero", "float32", "bfloat16"])
    ap.add_argument("--salva-ogni", type=float, default=SALVA_OGNI, help="secondi minimi tra due punti di ripresa")
    a = ap.parse_args()
    sorveglia_genitore()
    try:
        os.nice(5)  # il Mac resta usabile mentre impara
    except OSError:
        pass
    dir_ = Path(a.lavoro)
    job = json.loads((dir_ / "lavoro.json").read_text())
    torch.manual_seed(0)
    modo = a.modo if a.modo != "auto" else "bfloat16" if bf16_vero() else "leggero"
    inizio = time.monotonic()
    avanza(fase="preparo", dettaglio="carico il modello in memoria (un paio di minuti)")
    tok, model = carica(a.base, job.get("partenza"), True, modo)
    esempi = [e for e in (codifica(tok, m) for m in leggi(dir_ / "esempi.jsonl")) if e]
    controllo = [e for e in (codifica(tok, m) for m in leggi(dir_ / "controllo.jsonl")) if e]
    if not esempi:
        sys.exit("Nessun esempio utilizzabile.")
    model.config.use_cache = False
    model.gradient_checkpointing_enable({"use_reentrant": False})   # senza, 16 GB non bastano
    model.enable_input_require_grads()
    param = [p for p in model.parameters() if p.requires_grad]
    lunghezze = [len(e[0]) for e in esempi]
    log(f"CPU {torch.backends.cpu.get_cpu_capability()} · {torch.get_num_threads()} core · {modo} · "
        f"{sum(p.numel() for p in param) / 1e6:.1f} M parametri · {len(esempi)} esempi "
        f"({min(lunghezze)}-{max(lunghezze)} token) · {len(controllo)} di controllo")

    ogni = job.get("gruppo", GRUPPO)
    passi = math.ceil(len(esempi) / ogni)
    opt = torch.optim.AdamW(param, lr=job.get("lr", 1e-4), weight_decay=0.0)
    sched = torch.optim.lr_scheduler.LambdaLR(
        opt, lambda s: min(1.0, (s + 1) / max(3, passi // 10)) * max(0.05, 1 - s / passi))   # partenza dolce
    visti, passo, prima, speso, letti, storia = 0, 0, job.get("loss_prima"), 0.0, 0, []
    punto = dir_ / "punto.pt"
    if punto.exists():
        try:
            c = torch.load(punto, map_location="cpu", weights_only=True)
            if c["chiave"] != job["chiave"] or c["totale"] != len(esempi):
                raise ValueError("altro lavoro")
            for p, v in zip(param, c["pesi"], strict=True):
                p.data.copy_(v)
            opt.load_state_dict(c["opt"])
            sched.load_state_dict(c["sched"])
            torch.set_rng_state(c["rng"])
            visti, passo, prima, speso, letti, storia = (c[k] for k in ("visti", "passo", "prima", "speso", "letti", "storia"))
            log(f"riprendo da dove ero rimasto: {visti} esempi su {len(esempi)} già fatti")
        except Exception as e:  # noqa: BLE001 - punto rovinato: si riparte dall'inizio, mai fermarsi per questo
            log(f"punto di ripresa non valido ({e}): riparto dall'inizio")
    if prima is None and controllo:
        prima = misura(model, controllo, "misuro il modello di adesso")
        log(f"loss del modello di adesso: {prima:.3f}")

    model.train()
    ultimo = time.monotonic()
    resto_controllo = 0.4 * sum(len(e[0]) for e in controllo)   # solo andata: ~0.4 del costo di un esempio
    perdite = []
    avanza(fase="addestro", dettaglio="riprendo da dove ero rimasto…" if visti else "imparo il primo esempio…", passo=visti, passi=len(esempi))
    while visti < len(esempi):
        t0 = time.monotonic()   # non conta le ore in cui il Mac dorme (coperchio chiuso): time.time() sì
        e = esempi[visti]
        l = perdita(model, e)
        if not torch.isfinite(l):
            sys.exit("I numeri dell'addestramento non sono validi (loss infinita): mi fermo, il modello di prima resta.")
        gruppo = min(ogni, len(esempi) - visti // ogni * ogni)
        (l / gruppo).backward()
        perdite.append(l.item())
        visti += 1
        letti += len(e[0])
        if visti % ogni == 0 or visti == len(esempi):
            torch.nn.utils.clip_grad_norm_(param, 1.0)
            opt.step()
            opt.zero_grad(set_to_none=True)
            sched.step()
            passo += 1
        dt = time.monotonic() - t0
        speso += dt
        storia.append(round(perdite[-1], 4))
        manca = (sum(lunghezze[visti:]) + resto_controllo) * speso / letti / 60
        media = sum(storia[-8:]) / len(storia[-8:])
        log(f"esempio {visti}/{len(esempi)} · {len(e[0])} token · {dt:.0f} s · loss {perdite[-1]:.3f} · mancano ~{max(1, round(manca))} min")
        avanza(fase="addestro", passo=visti, passi=len(esempi), progresso=round(visti / len(esempi), 3), loss=round(media, 3),
               mancano_min=round(manca, 1), dettaglio=f"esempio {visti} di {len(esempi)}, mancano circa {max(1, round(manca))} minuti")
        if passo and visti % ogni == 0 and visti < len(esempi) and time.monotonic() - ultimo >= a.salva_ogni:
            salva(punto, {"chiave": job["chiave"], "totale": len(esempi), "visti": visti, "passo": passo, "prima": prima,
                          "speso": speso, "letti": letti, "storia": storia, "pesi": [p.data for p in param],
                          "opt": opt.state_dict(), "sched": sched.state_dict(), "rng": torch.get_rng_state()})
            ultimo = time.monotonic()
            log(f"punto di ripresa salvato a {visti}/{len(esempi)}")

    dopo = misura(model, controllo, "controllo il modello nuovo") if controllo else None
    model.save_pretrained(dir_ / "nuovo")
    esito = {"esempi": len(esempi), "loss_prima": prima, "loss_dopo": dopo, "storia": storia, "passi": passo,
             "secondi_per_esempio": round(speso / len(esempi), 1), "secondi": round(time.monotonic() - inizio),
             "picco_gb": round(picco_gb(), 1), "modo": modo, "core": torch.get_num_threads()}
    tmp = dir_ / "esito.tmp"
    tmp.write_text(json.dumps(esito))
    os.replace(tmp, dir_ / "esito.json")
    log(f"finito: loss di controllo {prima if prima is None else round(prima, 3)} -> {dopo if dopo is None else round(dopo, 3)} · "
        f"{esito['secondi_per_esempio']} s per esempio · picco di memoria {esito['picco_gb']} GB")


if __name__ == "__main__":
    main()
