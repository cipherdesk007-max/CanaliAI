"""Il programma di Prism ML sulle stesse frasi e con gli stessi semi."""
import json, os, sys, time
sys.path.insert(0, "image-studio")
import mlx.core as mx
from backend.pipeline import FluxPipeline, PipelineConfig
C = os.path.expanduser("~/Library/Application Support/ModelloBase/bonsai-image-ternary-4B-mlx-2bit")
out, a_scalini, seme = sys.argv[1], sys.argv[2] == "scalini", int(sys.argv[3]); ids = [v["id"] for v in json.load(open("descrizioni.json"))]; frasi = json.load(open("frasi.json"))
quali = [int(x) for x in sys.argv[4].split(",")] if len(sys.argv) > 4 else range(len(ids))
os.makedirs(out, exist_ok=True); print("UFFICIALE mlx", mx.__version__, mx.default_device(), out, flush=True)
p = FluxPipeline(PipelineConfig(baked_model_path=C, bucketed_seq_len=a_scalini, tiled_mode="off"))
presi = {}; vero = type(p._model.vae).decode_packed_latents
print("LENTE UFFICIALE", type(p._model.vae).__module__, type(p._model.vae).__name__, flush=True)
def guarda(self, z, *a, **k): presi["z"] = z.astype(mx.float32); mx.eval(presi["z"]); return vero(self, z, *a, **k)
type(p._model.vae).decode_packed_latents = guarda
for i in quali:
    t = time.time(); d = p.generate_png(prompt=frasi[i], seed=seme + i); open(f"{out}/{ids[i]}.png", "wb").write(d)
    mx.save_safetensors(f"{out}-{ids[i]}.safetensors", {ids[i]: presi["z"]})
    print(f"UFFICIALE {out} {ids[i]} {time.time() - t:.1f} s, picco MLX {p.last_peak_memory_mb:.0f} MB", flush=True)
