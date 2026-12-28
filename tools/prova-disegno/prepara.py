"""Le due varianti del motore, fatte dal codice vero con poche sostituzioni dichiarate."""
import shutil
def variante(nome, cambi):
    d = f"Sources/{nome}"; shutil.rmtree(d, ignore_errors=True); shutil.copytree("Sources/bonsai", d)
    for file, vecchio, nuovo in cambi:
        t = open(f"{d}/{file}").read(); assert vecchio in t, (file, vecchio); open(f"{d}/{file}", "w").write(t.replace(vecchio, nuovo))
variante("bonsai512", [("PittoreRete.swift", "static let misure = [32, 64, 128, 256, 512]", "static let misure = [512]")])
variante("klein", [
    ("PittoreRete.swift", "gruppo: 128, bit: 2", "gruppo: 64, bit: 4"),
    ("PittoreRete.swift", """        peso = try p.prendi(nome + ".weight", [esce, entra])
        self.bias = bias""", """        if p.avanzi.contains(nome + ".scales") {
            peso = try p.prendi(nome + ".weight", [esce, entra / 8]); scale = try p.prendi(nome + ".scales", [esce, entra / 64]); zeri = try p.prendi(nome + ".biases", [esce, entra / 64])
            (self.bias, gruppo, bit) = (nil, 64, 4); return
        }
        peso = try p.prendi(nome + ".weight", [esce, entra])
        self.bias = bias"""),
    ("Pittore.swift", "transformer-packed-mflux/diffusion_pytorch_model.safetensors", "transformer-klein/diffusion_pytorch_model.safetensors")])
