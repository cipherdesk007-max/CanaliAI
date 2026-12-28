"""Sources/rif: i file veri dell'app, piu' quello che nell'app sta attorno (Finti.swift). Del Giro si prende solo la struttura Scontorno."""
import glob, os, re, shutil
A = "../../CanaliAI/"; D = "Sources/rif/"; os.makedirs(D, exist_ok=True)
for f in ["Agents/Pittore/*", *["Agents/Immagini/" + x for x in ("Archivi", "Attribuzioni", "Giudizio", "ReteImmagini", "Soggetti")], "Store/PittoreModello", "Store/ScaricoModello", "Store/PrimoPiano", "Store/PermessoGPU", "Models/ImmagineVera", "Render/OcchioVision", "Agents/Giro/RitaglioPulito"]:
    for x in glob.glob(A + f + ".swift"): shutil.copy(x, D)
t = open(A + "Agents/Giro/FotoCreata.swift").read(); v = open(A + "Agents/Immagini/ImmaginiVere.swift").read(); i = v.index("protocol OcchioImmagini")
open(D + "Scontorno.swift", "w").write(t[:t.index("/// Strada B")] + v[i:v.index("\n}\n", i) + 3])
t = open(A + "Agents/Giro/FiguraGenerata.swift").read()   # le frasi per chi disegna, pari pari
def pezzo(da, a): i = t.index(da); return t[i:t.index(a, i)]
open(D + "Testo.swift", "w").write("import Foundation\nenum FiguraGenerata {\n" + pezzo("    /// Una cosa sola, descritta.", "    /// Un pezzo che la figura") + pezzo("    static let stile =", "    /// Persone, marchi") + "}\n")
for f in ["Finti.swift", "FotoRiferimento.swift", "principale.swift"]: shutil.copy(f, D + ("main.swift" if f == "principale.swift" else f))
