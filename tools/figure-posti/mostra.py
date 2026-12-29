"""Le immagini nel registro (base64): i disegni in JPEG, ritagli e sagome com'escono."""
import base64, io, os, sys
from PIL import Image
for c in sys.argv[1:]:
    for f in sorted(os.listdir(c)):
        n = open(f"{c}/{f}", "rb").read()
        if f.endswith(".png"): b = io.BytesIO(); Image.open(f"{c}/{f}").convert("RGB").save(b, "JPEG", quality=92); n = b.getvalue(); f = f[:-4] + ".jpg"
        print("IMMAGINE", f"{c}/{f}", base64.b64encode(n).decode(), flush=True)
