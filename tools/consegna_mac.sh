#!/bin/bash
# Lo zip del programma per il Mac, fatto da un commit (di serie HEAD): solo i file che servono, coi permessi giusti.
#   bash tools/consegna_mac.sh [cartella dove metterlo] [commit]
# Dentro c'e' una cartella sola, "YT Manager AI per Mac": pc/ senza prove, campioni, documenti per chi sviluppa, esempi e adattatori.
# La scena 3D non c'e' apposta: la manda l'iPhone col cavo, sempre uguale a quella della sua app (studio/atti.py, studio/studio.py).
# Poi lo scompatta in una cartella nuova e ci prova l'installazione su un Mac finto (training/pc/tests/prova_installer.sh).
set -euo pipefail
cd "$(dirname "$0")/.."; RADICE="$PWD"
DOVE="${1:-$PWD}"; mkdir -p "$DOVE"; DOVE="$(cd "$DOVE" && pwd)"
C="$(git rev-parse --short "${2:-HEAD}")"
CASA="YT Manager AI per Mac"; ZIP="$DOVE/YT-Manager-AI-Mac-$C.zip"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
no() { rm -f "$ZIP"; echo "consegna_mac: $1 (zip tolto: non va consegnato)" >&2; exit 1; }
[ -z "$(git status --porcelain -- training/pc)" ] || echo "Attenzione: in training/pc ci sono modifiche non salvate in un commit: nello zip non ci sono."

mkdir -p "$T/da" "$T/zip/$CASA"
git archive "$C" training/pc | tar -x -C "$T/da"
cp -Rp "$T/da/training/pc/." "$T/zip/$CASA/"
cd "$T/zip/$CASA"
rm -rf tests campione SVILUPPO.md studio/PROTOCOLLO.md studio/AGGANCI.md
mv README.md LEGGIMI.txt
echo "$C" > versione.txt
find . -name __pycache__ -prune -exec rm -rf {} +
chmod 755 ./*.command
cd ..
rm -f "$ZIP"
# un ordine fisso; zip tiene i permessi, e il Finder li rimette
find "$CASA" -type f | LC_ALL=C sort | zip -qX "$ZIP" -@

# ---- controlli sullo zip vero, in una cartella nuova
mkdir "$T/nuova"; unzip -q "$ZIP" -d "$T/nuova"; P="$T/nuova/$CASA"
[ "$(ls "$T/nuova")" = "$CASA" ] || no "nello zip c'e' piu' di una cartella"
for F in CanaliAI-PC.command Togli-CanaliAI-PC.command; do [ -x "$P/$F" ] || no "$F non si puo' aprire: ha perso il permesso"; done
for F in LEGGIMI.txt motore.py figli.py ripartenza.py telefono.py gui.html finestra.py train_torch.py esame.py requirements.txt vincoli-mac-intel.txt \
         studio/innesto.py studio/revisore.py studio/vita.py studio/studio.py studio/atti.py studio/fai_atti.py studio/fai_video.py studio/pagina.js studio/audio.js studio/finestra.js studio/requisiti.txt; do
  [ -s "$P/$F" ] || no "manca $F"
done
MALE="$(find "$P" \( -name '*.jsonl' -o -name '*.safetensors' -o -name '*seed*' -o -name '*.pyc' -o -name __pycache__ -o -name tests -o -name campione -o -name data \
        -o -name 'modello-iniziale' -o -name colab -o -name distill \) -print)"
[ -z "$MALE" ] || no "nello zip c'e' roba che non ci deve stare: $MALE"
python3 - "$P" "$RADICE" <<'PY' || no "un file Python non torna"
import ast, subprocess, sys
from pathlib import Path
p = Path(sys.argv[1])
# si leggono tutti, e ogni modulo del programma che importano c'e' davvero
nostri = {f.stem for f in p.glob("*.py")} | {f.stem for f in (p / "studio").glob("*.py")}
# (le librerie finte delle prove, in sottocartelle di tests/, hanno il nome di quelle vere: non contano)
nel_ramo = {Path(f).stem for f in subprocess.run(["git", "-C", sys.argv[2], "ls-files", "training/pc"], capture_output=True, text=True, check=True).stdout.split("\n")
            if f.endswith(".py") and not f.startswith("training/pc/tests/") or f.count("/") == 3 and f.endswith(".py")}
for f in [*p.glob("*.py"), *(p / "studio").glob("*.py")]:
    for n in ast.walk(ast.parse(f.read_text(encoding="utf-8"), str(f))):
        for m in ([a.name for a in n.names] if isinstance(n, ast.Import) else [n.module or ""] if isinstance(n, ast.ImportFrom) else []):
            m = m.split(".")[0]
            if m in nel_ramo and m not in nostri:
                sys.exit(f"{f.name} usa {m}, che non e' nello zip")
PY
bash "$T/da/training/pc/tests/prova_installer.sh" "$P" || no "l'installazione di prova non e' riuscita"
echo "Pronto: $ZIP ($(du -h "$ZIP" | cut -f1), $(find "$P" -type f | wc -l | tr -d ' ') file)"
