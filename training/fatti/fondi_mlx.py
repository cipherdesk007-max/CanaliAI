"""Versione FUSA a 4 bit per l'app: parte dal file ufficiale mlx-community/Qwen3.5-4B-MLX-4bit e rifa' solo i pezzi addestrati (peso pieno + LoRA, poi mx.quantize 64/4). Nomi, forme e config restano quelli che l'app gia' carica.
  python fondi_mlx.py BASE_MLX PESI_PIENI ADATTATORE USCITA      |   python fondi_mlx.py BASE_MLX PESI_PIENI - -   (prova: rifa' la base e controlla che venga identica)
Scrive anche IMPRONTE.txt (sha256). Il modello NON va in git."""
import glob, hashlib, json, os, shutil, sys
import mlx.core as mx
base, piena, ad, out = sys.argv[1:5]; mx.set_default_device(mx.cpu)
W = mx.load(base + '/model.safetensors'); F = {}
for f in glob.glob(piena + '/*.safetensors'): F.update({k: v for k, v in mx.load(f).items() if k.startswith('model.language_model.layers.')})
Q = lambda w: mx.quantize(w, group_size=64, bits=4)
if ad == '-':
    n = tot = 0; ug = []
    for k in [k for k in W if k.startswith('language_model.model.layers.') and k.endswith('.weight') and k[:-7] + '.scales' in W][::23]:
        a = Q(F['model.language_model.' + k[len('language_model.model.'):]])[0]; e = mx.mean((a == W[k]).astype(mx.float32)).item(); ug.append(e); print(k, round(e, 5))
    print('uguali in media', sum(ug) / len(ug)); sys.exit()
A = {}
for f in glob.glob(ad + '/*.safetensors'): A.update(mx.load(f))
c = json.load(open(ad + '/adapter_config.json')); s = c['lora_alpha'] / c['r']; done = []
for k in [k for k in A if k.endswith('lora_A.weight')]:
    p = k.split('.layers.')[1][:-len('.lora_A.weight')]; w = F[f'model.language_model.layers.{p}.weight'].astype(mx.float32); t = f'language_model.model.layers.{p}'
    q = Q((w + s * (A[k.replace('lora_A', 'lora_B')].astype(mx.float32) @ A[k].astype(mx.float32))).astype(mx.bfloat16))
    for n, x in zip(('weight', 'scales', 'biases'), q):
        o = W[f'{t}.{n}']; assert o.shape == x.shape and o.dtype == x.dtype, (t, n, o.shape, x.shape, o.dtype, x.dtype); W[f'{t}.{n}'] = x
    mx.eval([W[f'{t}.{n}'] for n in ('weight', 'scales', 'biases')]); done.append(p)
os.makedirs(out, exist_ok=True)
for f in os.listdir(base):
    if f not in ('model.safetensors', 'README.md') and os.path.isfile(f'{base}/{f}'): shutil.copy(f'{base}/{f}', out)
mx.save_safetensors(out + '/model.safetensors', W, metadata={'format': 'mlx'}); print('pezzi rifatti', len(done))
def imp(f):
    h = hashlib.sha256()
    with open(f, 'rb') as x:
        while b := x.read(1 << 24): h.update(b)
    return h.hexdigest()
open(out + '/IMPRONTE.txt', 'w').write(''.join(f'{imp(f"{out}/{f}")}  {f}\n' for f in sorted(os.listdir(out)) if f != 'IMPRONTE.txt')); print(open(out + '/IMPRONTE.txt').read())
