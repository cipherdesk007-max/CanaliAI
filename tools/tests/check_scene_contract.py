"""L'app e la scena devono usare gli stessi nomi: oggetti dell'editor, aspetti, atmosfere, stili, campi dello spec."""
import re, pathlib, sys
R = pathlib.Path(__file__).resolve().parents[2] / "CanaliAI"
rd = lambda p: (R / p).read_text(encoding="utf8")
js = rd("Resources/Scene/lib/objects.js"); js = js[js.index("export const OBJECTS"):]
main, models, sfx = rd("Resources/Scene/lib/main.js"), rd("Models/Models.swift"), rd("Render/SFXEngine.swift")
bad = []
def same(what, a, b):
    if set(a) != set(b): bad.append(f"{what}: diversi {sorted(set(a) ^ set(b))}")
def cases(enum, s=models): return re.findall(r"\w+", re.search(rf"enum {enum}\b[^{{]*{{\s*case ([\w, ]+)", s).group(1))
same("oggetti", re.findall(r"^  (\w+): \['", js, re.M), re.findall(r'SceneObject\(id: "(\w+)"', rd("Views/LookPickers.swift")))
same("atmosfere", cases("VideoMood"), re.findall(r"(\w+):", re.search(r"MOOD_ENERGY = {(.*?)}", main).group(1)))
same("stili", cases("ShotStyle"), [m for m in re.findall(r"^  (\w+)(?:: \(group|\(group)", main, re.M)])
same("aspetti", cases("VideoLook"), re.findall(r"^  (\w+): {$", rd("Resources/Scene/lib/looks.js"), re.M) or re.findall(r"^  (\w+): {", rd("Resources/Scene/lib/looks.js"), re.M))
kinds = set(re.findall(r"\w+", " ".join(re.findall(r"^\s*case ([a-z, ]+)$", sfx, re.M))))
for k in re.findall(r"(\w+):", re.search(r"PUNCH = {(.*?)}", main).group(1)):
    if k not in kinds: bad.append(f"suono sconosciuto in PUNCH: {k}")
shot = models[models.index("struct SpecShot"):models.index("init(project: VideoProject)")]
for f in ["object", "data", "wordTimes", "exposure", "bloom", "captionPlate", "titlePlate", "titlePos", "speechStart", "speechDur"]:
    if f"var {f}:" not in shot: bad.append(f"SpecShot senza {f}")
    if f"s.{f}" not in main + rd("Resources/Scene/lib/frameqa.js"): bad.append(f"la scena non legge {f}")
if "frameBudgetMs = " not in models or "spec.frameBudgetMs" not in main: bad.append("frameBudgetMs non collegato")
qa, qajs = rd("Render/FrameQA.swift"), rd("Resources/Scene/lib/frameqa.js")
for f in set(re.findall(r"\bf\.(\w+) = ", qajs)):
    if f"var {f}:" not in qa: bad.append(f"correzione sconosciuta all'app: {f}")
print("\n".join(bad) or "contratto app/scena: ok"); sys.exit(bool(bad))
