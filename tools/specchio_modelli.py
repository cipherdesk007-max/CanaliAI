"""Copia nella release "modelli-1" del progetto i modelli aperti che app e programma Mac usano, cosi' app e Mac li scaricano da qui.
Revisioni fisse e impronte controllate; i file sopra 1,9 GB vanno a pezzi (GitHub ne accetta fino a 2). Scrive modelli.json, l'elenco che legge l'app.
I modelli NON sono nostri: licenze aperte (scritte per ognuno), crediti e licenze vanno insieme ai file. Uso (in GitHub Actions): python3 tools/specchio_modelli.py cartella"""
import hashlib, json, os, shutil, subprocess, sys, urllib.request

TAG, TAGLIO = "modelli-1", 1_900_000_000
MODELLI = {
    "testo": dict(repo="mlx-community/Qwen3.5-4B-MLX-4bit", rev="32f3e8ecf65426fc3306969496342d504bfa13f3", licenza="Apache 2.0", base="Qwen3.5 4B di Qwen, convertito in MLX da mlx-community", solo=None),
    "piccolo": dict(repo="mlx-community/Qwen3.5-2B-4bit", rev="674aaa7240b91e8012fcad5d791b7dfe5ba90207", licenza="Apache 2.0", base="Qwen3.5 2B di Qwen, convertito in MLX da mlx-community", solo=None),
    "disegno": dict(repo="prism-ml/bonsai-image-ternary-4B-mlx-2bit", rev="2c24c81b934a658ba5590cf39088ba929985b4a8", licenza="Apache 2.0",
                    base="Bonsai Image 4B di Prism ML, da FLUX.2 klein 4B di Black Forest Labs; testo di Qwen3 4B",
                    solo=("LICENSE", "NOTICE.md", "manifest.json", "model_index.json", "tokenizer/", "scheduler/", "text_encoder-mlx-4bit/", "transformer-packed-mflux/", "vae/")),
    # i modelli che scolpiscono (CanaliAI/Store/ScultoreModello.swift). DINOv3 vuole la sua licenza insieme ai pesi: la si carica sotto
    "scultura": dict(repo="Comfy-Org/Idol", rev="e907d8dca6c465735eaf4ce9b3a3c2c6401d5705", licenza="Idol: Apache 2.0; dino_v3_vit_h_bf16: DINOv3 License di Meta (LICENZA-DINOv3-Meta.txt)", base="Idol di Speri Labs, da TripoSplat di VAST (MIT); DINOv3 ViT-H/16+ di Meta",
                     solo=("clip_vision/dino_v3_vit_h_bf16.safetensors", "diffusion_models/idol_fp16.safetensors", "vae/idol_decoder_fp16.safetensors")),
    "scultura-turbo": dict(repo="speridlabs/idol-turbo", rev="45cdd41f1f4d6d70496daa7d619f57ad79307a37", licenza="Apache 2.0", base="Idol Turbo di Speri Labs", solo=("LICENSE", "idol_turbo_lora.safetensors")),
    # la rete scelta di serie (ScultoreModello.scelta): DINOv3 e' lo stesso file di sopra, stessa impronta
    "scultura-triposplat": dict(repo="VAST-AI/TripoSplat", rev="56a96e603204ec410c4da60c13ea4fa09a2169a9", licenza="MIT (LICENZA-TripoSplat-MIT.txt)", base="TripoSplat di VAST",
                                solo=("diffusion_models/triposplat_fp16.safetensors", "vae/triposplat_vae_decoder_fp16.safetensors")),
    # quelli del programma per il Mac (training/pc/studio/pezzi.py): stesse revisioni
    "mac-testo4b": dict(repo="unsloth/Qwen3.5-4B-GGUF", rev="e87f176479d0855a907a41277aca2f8ee7a09523", licenza="Apache 2.0", base="Qwen3.5 4B di Qwen, convertito in GGUF da Unsloth", solo=("Qwen3.5-4B-Q4_K_M.gguf",)),
    "mac-testo9b": dict(repo="unsloth/Qwen3.5-9B-GGUF", rev="3885219b6810b007914f3a7950a8d1b469d598a5", licenza="Apache 2.0", base="Qwen3.5 9B di Qwen, convertito in GGUF da Unsloth", solo=("Qwen3.5-9B-Q4_K_M.gguf",)),
    "voce": dict(repo="Supertone/supertonic-3", rev="3cadd1ee6394adea1bd021217a0e650ede09a323", licenza="OpenRAIL-M (limiti d'uso nel file LICENSE, valgono per chiunque la usi)", base="Supertonic 3 di Supertone", solo=("LICENSE", "onnx/", "voice_styles/")),
}

def api(u):
    with urllib.request.urlopen(u, timeout=60) as r: return json.load(r)

def main(d):
    os.makedirs(d, exist_ok=True); elenco = {}
    repo = os.environ["GITHUB_REPOSITORY"]
    gh = lambda *a, **k: subprocess.run(["gh", *a], check=True, text=True, **k)
    if subprocess.run(["gh", "release", "view", TAG], capture_output=True).returncode:
        gh("release", "create", TAG, "--prerelease", "--title", "Modelli AI dell'app", "--notes", "Copie dei modelli aperti usati dall'app e dal programma Mac. Autori e licenze in modelli.json e nei file LICENSE.")
    gia = {a["name"]: a["size"] for a in json.loads(gh("release", "view", TAG, "--json", "assets", capture_output=True).stdout)["assets"]}
    for nome, m in MODELLI.items():
        file = []
        for x in api(f"https://huggingface.co/api/models/{m['repo']}/revision/{m['rev']}?blobs=true")["siblings"]:
            f = x["rfilename"]
            if f.startswith((".git", "README", "assets/")) or (m["solo"] and not f.startswith(m["solo"])): continue
            p = os.path.join(d, "intero"); h = hashlib.sha256()
            with urllib.request.urlopen(f"https://huggingface.co/{m['repo']}/resolve/{m['rev']}/{f}", timeout=120) as r, open(p, "wb") as o:
                while b := r.read(1 << 22): h.update(b); o.write(b)
            byte, sha = os.path.getsize(p), h.hexdigest()
            atteso = (x.get("lfs") or {}).get("sha256")
            if byte != x["size"] or (atteso and atteso != sha): sys.exit(f"{f}: il file scaricato non corrisponde")
            pezzi = []
            with open(p, "rb") as i:
                n = 0
                while n == 0 or i.tell() < byte:
                    a = f"{nome}-{f.replace('/', '__')}" + (f".{n:02d}" if byte > TAGLIO else ""); q = os.path.join(d, a); k = hashlib.sha256(); resta = TAGLIO
                    with open(q, "wb") as o:
                        while resta and (b := i.read(min(1 << 22, resta))): k.update(b); o.write(b); resta -= len(b)
                    g = os.path.getsize(q)
                    if gia.get(a) != g: gh("release", "upload", TAG, q, "--clobber")
                    pezzi.append(dict(url=f"https://github.com/{repo}/releases/download/{TAG}/{a}", byte=g, sha=k.hexdigest())); os.remove(q); n += 1
            os.remove(p); file.append(dict(nome=f, byte=byte, sha=sha, pezzi=pezzi)); print(nome, f, byte, len(pezzi), flush=True)
        elenco[nome] = dict(base=m["base"], licenza=m["licenza"], origine=f"https://huggingface.co/{m['repo']}/tree/{m['rev']}", byte=sum(f["byte"] for f in file), file=file)
    # Apache 2.0 chiede di dare anche il testo della licenza
    lic = os.path.join(d, "LICENZA-Apache-2.0.txt"); urllib.request.urlretrieve("https://www.apache.org/licenses/LICENSE-2.0.txt", lic); gh("release", "upload", TAG, lic, "--clobber")
    for n in ("DINOv3-Meta", "TripoSplat-MIT"):
        p = os.path.join(d, f"LICENZA-{n}.txt"); shutil.copy(os.path.join(os.path.dirname(__file__), f"../CanaliAI/Resources/Licenze-disegno/Licenza-{n}.txt"), p); gh("release", "upload", TAG, p, "--clobber")
    j = os.path.join(d, "modelli.json"); open(j, "w").write(json.dumps(elenco, indent=1, ensure_ascii=False) + "\n")
    gh("release", "upload", TAG, j, "--clobber")
    gh("release", "edit", TAG, "--notes", "Copie dei modelli aperti usati dall'app e dal programma Mac. Non sono nostri: autori, origine e licenza di ognuno in modelli.json e nei file LICENSE.")
    # si ricontrolla quello che e' davvero pubblicato
    su = {a["name"]: a["size"] for a in json.loads(gh("release", "view", TAG, "--json", "assets", capture_output=True).stdout)["assets"]}
    for m in elenco.values():
        for f in m["file"]:
            for p in f["pezzi"]:
                if su.get(p["url"].rsplit("/", 1)[1]) != p["byte"]: sys.exit("manca nella release: " + p["url"])
    print("ELENCO"); print(open(j).read())

if __name__ == "__main__": main(sys.argv[1])
