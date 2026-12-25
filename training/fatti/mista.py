"""Salva un modello con pesi simulati a bit misti. python mista.py sorgente destinazione bit_resto bit_mlp   (stesso arrotondamento di gen.fake4, gruppi da 64)"""
import os, sys, torch
sys.path.insert(0, os.environ.get('GEN_DIR', '/home/user/work'))
from gen import load, fake4
src, dst, rest, mlp = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
m, t = load(src, None, False); emb = m.get_input_embeddings().weight; B = P = 0
for name, x in list(m.named_modules()):
    if not isinstance(x, (torch.nn.Linear, torch.nn.Embedding)): continue
    if isinstance(x, torch.nn.Linear) and x.weight is emb: continue
    if x.weight.shape[-1] % 64: continue
    b = mlp if '.mlp.' in name else rest
    class W(torch.nn.Module):
        def get_input_embeddings(self): return None
    w = W(); w.x = x; assert fake4(w, b) == 1
    P += x.weight.numel(); B += x.weight.numel() * (b + 0.5) / 8
print(f'{P/1e6:.0f} M parametri, {B/1e9:.2f} GB in MLX')
m.save_pretrained(dst, max_shard_size='1GB'); t.save_pretrained(dst)
