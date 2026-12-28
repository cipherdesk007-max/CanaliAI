"""Ricopia dall'app i file veri: python3 aggiorna.py <cartella che contiene CanaliAI>. Dal file di Vision si prende solo lo scontorno (il resto vuole mezza app)."""
import shutil, sys
Q, S = sys.argv[1] + "/CanaliAI/", "Sources/scultura/"
for f in ["Agents/Scultore3D/" + n for n in ("Scultore3D", "ScultoreFoto", "ScultoreMacchie", "ScultoreOcchi", "ScultorePezzi", "ScultoreRete")] + ["Agents/Pittore/SegnoChiusura", "Store/ScultoreModello", "Store/PittoreModello", "Store/PermessoGPU", "Store/PrimoPiano", "Agents/Giro/RitaglioPulito"]:
    shutil.copy(Q + f + ".swift", S)
def tra(file, da, a):
    t = open(Q + file).read(); assert t.count(da) == 1, (file, da); t = t[t.index(da):]
    if a: assert a in t, (file, a); t = t[:t.index(a)]
    return t
vista = tra("Render/OcchioVision.swift", "    // MARK: - Vision\n", None)
assert vista.rstrip().endswith("#endif"); vista = vista.rstrip()[:-6]
open(S + "Scontorno.swift", "w").write("// Fatto da aggiorna.py: pezzi veri di OcchioVision, FotoCreata e Giudizio.\nimport AVFoundation\nimport CoreGraphics\nimport CoreVideo\nimport Foundation\nimport ImageIO\nimport UniformTypeIdentifiers\nimport Vision\n\n"
    + tra("Agents/Immagini/Giudizio.swift", "struct Osservazione: Equatable {", "/// Decisioni sulle foto") + tra("Agents/Giro/FotoCreata.swift", "struct Scontorno: Sendable {", "/// Strada B") + "struct OcchioVision {\n" + vista)
