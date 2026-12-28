import base64, io, os, sys
from PIL import Image
for c in sys.argv[1:]:
    for f in sorted(os.listdir(c)) if os.path.isdir(c) else []:
        if f.endswith(".png"):
            b = io.BytesIO(); Image.open(f"{c}/{f}").convert("RGB").save(b, "JPEG", quality=88); print("IMMAGINE", f"{c}_{f[:-4]}", base64.b64encode(b.getvalue()).decode(), flush=True)
