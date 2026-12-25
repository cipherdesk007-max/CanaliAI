"""Motore di prova: carica un modello HF (con adattatore LoRA facoltativo), simula la quantizzazione MLX 4 bit (gruppi da 64, affine)
e genera a gruppi. Usato da eval e misure."""
import torch, time, os
from transformers import AutoModelForCausalLM, AutoTokenizer
torch.set_num_threads(4)

@torch.no_grad()
def fake4(model, bits=4, group=64):
    n=0
    for name, m in model.named_modules():
        if isinstance(m, (torch.nn.Linear, torch.nn.Embedding)):
            if isinstance(m, torch.nn.Linear) and m.weight is getattr(model.get_input_embeddings(),'weight',None): continue
            w = m.weight.data
            if w.shape[-1] % group: continue
            for rows in range(0, w.shape[0], 2048):
                x = w[rows:rows+2048].float(); s = x.shape
                x = x.reshape(s[0], -1, group)
                mn, mx = x.amin(-1, keepdim=True), x.amax(-1, keepdim=True)
                # come mx.quantize: scala con il segno del bordo piu' grande
                eps = 1e-7; nb = 2**bits - 1
                scale = torch.clamp((mx - mn) / nb, min=eps)
                side = mn.abs() > mx.abs()
                scale = torch.where(side, scale, -scale)
                edge = torch.where(side, mn, mx)
                q0 = torch.round(edge / scale)
                scale = torch.where(q0 != 0, edge / torch.where(q0 == 0, torch.ones_like(q0), q0), scale)
                bias = torch.where(q0 == 0, torch.zeros_like(edge), edge)
                q = torch.clamp(torch.round((x - bias) / scale), 0, nb)
                w[rows:rows+2048] = (q * scale + bias).reshape(s).to(w.dtype)
            n+=1
    import ctypes, gc; gc.collect(); ctypes.CDLL("libc.so.6").malloc_trim(0)  # restituisce la memoria di lavoro
    return n

def load(path, adapter=None, quant=True, bits=4, sopra=False):
    """sopra=True: adattatore applicato SOPRA i pesi gia' quantizzati (come fa l'app a runtime); False: fuso e poi quantizzato (come il Mac)."""
    tok = AutoTokenizer.from_pretrained(path); tok.padding_side = 'left'
    if tok.pad_token_id is None: tok.pad_token = tok.eos_token
    m = AutoModelForCausalLM.from_pretrained(path, dtype=torch.bfloat16)
    if adapter and sopra and quant: fake4(m, bits)
    if adapter:
        from peft import PeftModel
        m = PeftModel.from_pretrained(m, adapter)
        if not sopra: m = m.merge_and_unload()
    if quant and not (adapter and sopra): fake4(m, bits)
    m.eval(); return m, tok

def render(tok, system, prompt):
    return tok.apply_chat_template([dict(role='system',content=system),dict(role='user',content=prompt)], tokenize=False, add_generation_prompt=True, enable_thinking=False)

@torch.no_grad()
def generate(m, tok, items, bs=8, max_new=700, temperature=0.7, seed=0, log=True, top_p=1.0, top_k=0):
    """items: lista di (system, prompt). Ordina per lunghezza per ridurre il riempimento."""
    texts=[render(tok,s,p) for s,p in items]; order=sorted(range(len(texts)), key=lambda i: len(texts[i])); out=[None]*len(texts)
    for a in range(0,len(order),bs):
        idx=order[a:a+bs]; torch.manual_seed(seed+a); t=time.time()
        enc=tok([texts[i] for i in idx], return_tensors='pt', padding=True, add_special_tokens=False)
        kw=dict(do_sample=True,temperature=temperature,top_p=top_p,top_k=top_k) if temperature>0 else dict(do_sample=False)
        g=m.generate(**enc,max_new_tokens=max_new,pad_token_id=tok.pad_token_id,**kw)[:,enc.input_ids.shape[1]:]
        for i,row in zip(idx,g): out[i]=tok.decode(row,skip_special_tokens=True)
        if log: print(f'gruppo {a//bs+1}: {enc.input_ids.shape} -> {g.shape[1]} token in {time.time()-t:.0f}s', flush=True)
    return out
