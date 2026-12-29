"""Sources/posti: i file veri dell'app, piu' quello che nell'app sta attorno (Finti.swift). Delle figure si prendono, pari pari, lo stile e il giudizio della sagoma."""
import glob, os, shutil
A = "../../CanaliAI/"; D = "Sources/posti/"; os.makedirs(D, exist_ok=True)
for f in ["Agents/Pittore/*", *["Agents/Immagini/" + x for x in ("Archivi", "Attribuzioni", "Giudizio", "ReteImmagini", "Soggetti")], "Store/*", "Models/ImmagineVera", "Render/OcchioVision", "Agents/Giro/RitaglioPulito"]:
    for x in glob.glob(A + f + ".swift"): shutil.copy(x, D)
t = open(A + "Agents/Giro/FotoCreata.swift").read(); v = open(A + "Agents/Immagini/ImmaginiVere.swift").read(); i = v.index("protocol OcchioImmagini")
open(D + "Scontorno.swift", "w").write(t[:t.index("/// Strada B")] + v[i:v.index("\n}\n", i) + 3])
t = open(A + "Agents/Giro/FiguraGenerata.swift").read()
def pezzo(da, a): i = t.index(da); return t[i:t.index(a, i)]
open(D + "Testo.swift", "w").write("import Foundation\nenum FiguraGenerata {\n" + pezzo("    static let lato =", "    // MARK: che cosa") + pezzo("    static let stile =", "    /// `grigio`")
    + pezzo("    enum Difetto:", "    /// La descrizione per il secondo") + "}\n")
for f in ["Finti.swift", "Fondale.swift", "principale.swift"]: shutil.copy(f, D + ("main.swift" if f == "principale.swift" else f))
