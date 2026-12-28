"""Le figure di disegni.json: nome -> [[etichetta, frase inglese, seme]]. Escono nel registro in base64."""
import base64, io, json, os, subprocess, sys, time
from PIL import Image
for n, p, seme in json.load(open("tools/figure/disegni.json"))[sys.argv[1]]:
    print("FRASE", n, p, flush=True); q = time.time()
    subprocess.run(["sd/sd-cli", "--diffusion-model", "flux.gguf", "--vae", "vae.safetensors", "--llm", "qwen.gguf", "-p", p, "--cfg-scale", "1", "--steps", "4", "-W", "512", "-H", "512", "--seed", str(seme), "--diffusion-fa", "-t", "4", "-o", "x.png"], check=True, stdout=subprocess.DEVNULL, env={**os.environ, "LD_LIBRARY_PATH": "sd"})
    b = io.BytesIO(); Image.open("x.png").convert("RGB").save(b, "JPEG", quality=88)
    print("TEMPO", n, round(time.time() - q), flush=True); print("IMMAGINE", n, base64.b64encode(b.getvalue()).decode(), flush=True)
