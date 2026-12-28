"""Prova del disegnatore: il modello di testo dell'app descrive, FLUX.2 klein disegna, TripoSplat fa il 3D. Le immagini escono nel registro in base64."""
import base64, io, json, os, re, subprocess, sys, time, urllib.request
from PIL import Image
cosa, domanda, voce = sys.argv[1:4]; tre = sys.argv[4] == "si"
P = f'''Un video spiega: "{domanda}"
Serve la figura di una cosa sola: {cosa}.
Mentre si vede, la voce dice: "{voce}"
Scrivi quattro righe:
NOME: il nome inglese della cosa, da una a tre parole, col significato che ha in questo video
VISTA: FUORI, oppure DENTRO se per capire bisogna vederla tagliata a meta'
ASPETTO: in inglese, da 15 a 35 parole: forma, parti che si vedono, colori veri, materiali. Una cosa sola, niente altro attorno
PARTI: in italiano, da due a quattro parti che si vedono, separate da virgole'''
s = subprocess.Popen(["llama/llama-server", "-m", "testo.gguf", "--port", "8301", "-t", "4", "-c", "4096"], stdout=open("s.log", "w"), stderr=subprocess.STDOUT, env={**os.environ, "LD_LIBRARY_PATH": "llama"})
for _ in range(120):
    try: urllib.request.urlopen("http://127.0.0.1:8301/health", timeout=2); break
    except Exception:
        if s.poll() is not None: sys.exit("server fermo: " + open("s.log").read()[-1500:])
        time.sleep(1)
r = urllib.request.Request("http://127.0.0.1:8301/v1/chat/completions", json.dumps({"messages": [{"role": "system", "content": "Descrivi un oggetto a chi lo deve disegnare. Rispondi solo con le quattro righe chieste."}, {"role": "user", "content": P}], "temperature": 0.3, "seed": 7, "max_tokens": 220, "chat_template_kwargs": {"enable_thinking": False}}).encode(), {"Content-Type": "application/json"})
t = json.load(urllib.request.urlopen(r, timeout=600))["choices"][0]["message"]["content"]; s.terminate(); s.wait(); print("DESCRIZIONE", json.dumps(t, ensure_ascii=False), flush=True)
v = {k.upper(): x.strip(" *") for k, x in re.findall(r"(?mi)^\W*(nome|vista|aspetto)\W*:\s*(.+)$", t)}
def dice(x, n):
    b = io.BytesIO(); x.convert("RGB").save(b, "JPEG", quality=88); print("IMMAGINE", n, base64.b64encode(b.getvalue()).decode(), flush=True)
for n, fondo in (("bianco", "pure white"), ("grigio", "medium gray")):
    p = f"A single {v.get('NOME', cosa)}, the entire object centered and fully visible with margin on every side, slight three-quarter view. " + ("Cutaway view: the front half is cleanly sliced away to reveal the internal structure. " if v.get("VISTA", "").upper().startswith("DENTRO") else "") + v.get("ASPETTO", "").rstrip(".") + f". Polished 3D render, smooth detailed materials, rich natural colors, plain blank surfaces, soft even studio lighting, isolated on a plain {fondo} seamless background."
    q = time.time(); subprocess.run(["sd/sd-cli", "--diffusion-model", "flux.gguf", "--vae", "vae.safetensors", "--llm", "qwen.gguf", "-p", p, "--cfg-scale", "1", "--steps", "4", "-W", "512", "-H", "512", "--seed", "7", "--diffusion-fa", "-t", "4", "-o", n + ".png"], check=True, stdout=subprocess.DEVNULL, env={**os.environ, "LD_LIBRARY_PATH": "sd"})
    print("TEMPO", n, round(time.time() - q), flush=True); dice(Image.open(n + ".png"), n)
if tre:
    for f in ("flux.gguf", "qwen.gguf", "testo.gguf"): os.remove(f)
    subprocess.run([sys.executable, "tools/figure/tre.py", "grigio.png", "ogg", "10", "65536"], check=True)
    subprocess.run([sys.executable, "tools/figure/vista.py", "ogg.ply"], check=True)
    for i in range(6): dice(Image.open(f"vista{i}.png"), f"giro{i}")
