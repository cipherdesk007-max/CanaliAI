"""Il modello di disegno a pezzi dal nostro progetto, riunito e controllato. Con "klein": la rete originale a 4 bit, coi nomi del motore."""
import hashlib, json, os, struct, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
C = os.path.expanduser("~/Library/Application Support/ModelloBase/bonsai-image-ternary-4B-mlx-2bit/")
def prendi(u, dove): subprocess.run(["curl", "-sSL", "--fail", "--retry", "5", "--retry-all-errors", "-o", dove, u], check=True)
def sha(f):
    h = hashlib.sha256()
    with open(f, "rb") as x:
        while b := x.read(1 << 22): h.update(b)
    return h.hexdigest()
if sys.argv[1:] == ["klein"]:
    R = "https://huggingface.co/mflux-community/flux2-klein-4b-mflux-q4/resolve/794cd159538149ad9830848508c31f0ea7088e58/transformer/"
    pesi, da = {}, 0
    os.makedirs(C + "transformer-klein", exist_ok=True)
    for n in "01": prendi(R + n + ".safetensors", f"k{n}")
    ordine = []
    for n in "01":
        f = open("k" + n, "rb"); lungo = struct.unpack("<Q", f.read(8))[0]; h = json.loads(f.read(lungo)); h.pop("__metadata__", None)
        for k, v in sorted(h.items(), key=lambda x: x[1]["data_offsets"][0]):
            a, b = v["data_offsets"]; nome = k.replace("time_guidance_embed.", "time_guidance_embed.timestep_embedder.")
            if nome.startswith("transformer_blocks."): nome = nome.replace(".attn.to_out.", ".attn.to_out.0.")
            pesi[nome] = {"dtype": v["dtype"], "shape": v["shape"], "data_offsets": [da, da + b - a]}; da += b - a; ordine.append((n, 8 + lungo + a, b - a))
    t = json.dumps(pesi).encode(); t += b" " * (-len(t) % 8)
    with open(C + "transformer-klein/diffusion_pytorch_model.safetensors", "wb") as o:
        o.write(struct.pack("<Q", len(t)) + t)
        for n, a, l in ordine:
            with open("k" + n, "rb") as f: f.seek(a); o.write(f.read(l))
    for n in "01": os.remove("k" + n)
    print("KLEIN", len(pesi), "pesi", os.path.getsize(C + "transformer-klein/diffusion_pytorch_model.safetensors")); sys.exit()
t0 = time.time(); prendi("https://github.com/cipherdesk007-max/CanaliAI/releases/download/modelli-1/modelli.json", "modelli.json")
def uno(f):
    dove = C + f["nome"]; os.makedirs(os.path.dirname(dove), exist_ok=True)
    with open(dove, "wb") as o:
        for i, p in enumerate(f["pezzi"]):
            q = f"{dove}.{i}"; prendi(p["url"], q); assert os.path.getsize(q) == p["byte"] and sha(q) == p["sha"], ("pezzo", f["nome"], i)
            with open(q, "rb") as x:
                while b := x.read(1 << 22): o.write(b)
            os.remove(q)
    assert os.path.getsize(dove) == f["byte"] and sha(dove) == f["sha"], ("intero", f["nome"])
    return f"{f['nome']} {len(f['pezzi'])} pezzi"
d = json.load(open("modelli.json"))["disegno"]
with ThreadPoolExecutor(4) as e:
    for r in e.map(uno, d["file"]): print("PRESO", r, flush=True)
# quello che nella release non c'e' (model_index.json e la cartella tokenizer) come fa l'app: una copia gia' presa con la stessa impronta, se no l'originale
import re, shutil
righe = re.findall(r'Pezzo\(nome: "([^"]+)", byte: ([\d_]+), sha: "(\w+)"', open("../../CanaliAI/Store/PittoreModello.swift").read()); per_sha = {f["sha"]: f["nome"] for f in d["file"]}
for nome, byte, s in righe:
    if os.path.exists(C + nome): continue
    os.makedirs(os.path.dirname(C + nome) or C, exist_ok=True)
    if s in per_sha: shutil.copy(C + per_sha[s], C + nome); print("MANCAVA", nome, "copiato da", per_sha[s])
    else: prendi("https://huggingface.co/prism-ml/bonsai-image-ternary-4B-mlx-2bit/resolve/2c24c81b934a658ba5590cf39088ba929985b4a8/" + nome, C + nome); print("MANCAVA", nome, "preso da Hugging Face")
    assert os.path.getsize(C + nome) == int(byte.replace("_", "")) and sha(C + nome) == s, nome
print("MODELLO", d["byte"], "byte, impronte giuste,", round(time.time() - t0), "s")
