#!/bin/bash
# LA PROVA INTERA: dalla frase scritta in chat al file MP4, coi passi veri dell'app uno dopo l'altro. SWC = il comando swiftc.
#   prova.sh [CASO...]            tutti i casi di registrate/ (o solo quelli), a pochi fotogrammi
#   LUNGA=1 prova.sh CASO         tutti i 30 fotogrammi al secondo (molti minuti)
#   SCENA=cartella prova.sh       un'altra copia della pagina 3D (CanaliAI/Resources/Scene)
#   RIALLINEA=1 prova.sh          istruzioni cambiate apposta: le risposte registrate prendono la chiave nuova, in ordine. Poi si rileggono
#   APP=cartella                  la chat gia' compilata (tools/prove/chat/app.sh);  TIENI=cartella   programmi e video restano li'
#   BOZZA=programma              le risposte che mancano le da' un programma ({chi, istruzioni, chiesto} in entrata) e restano registrate: per scrivere un caso nuovo
#   BELLO=1 prova.sh              rossa anche se il foglio (foglio.py: un fotogramma a meta' di ogni frase) ha frasi brutte;  FOGLIO=1   fa il foglio anche se la scheda ha difetti
# Finti: le risposte del modello e le pagine web (registrate), chi disegna le figure e chi le ritaglia (figure/ sono disegni veri fatti prima dal nostro modello, le altre sono di prova), la voce, il telefono attaccato al Mac. Il resto e' il codice dell'app, della pagina 3D e del Mac.
set -e
cd "$(dirname "$0")/../../.."; I=tools/prove/intero
export CHROME=${CHROME:-/opt/pw-browsers/chromium-1243/real/chrome-linux64/chrome} PLAYWRIGHT=${PLAYWRIGHT:-/opt/node-tools/node_modules/playwright} SCENA=$(cd "${SCENA:-CanaliAI/Resources/Scene}" && pwd)
export CANALIAI_FFMPEG=${CANALIAI_FFMPEG:-$(command -v ffmpeg || true)} FFPROBE=${FFPROBE:-$(command -v ffprobe || true)} NODO=$(command -v node || true)
manca=(); [ -x "$NODO" ] || manca+=(node); [ -d "$PLAYWRIGHT" ] || manca+=(Playwright); [ -x "$CHROME" ] || manca+=(Chromium)
[ -x "$CANALIAI_FFMPEG" ] || manca+=(ffmpeg); [ -x "$FFPROBE" ] || manca+=(ffprobe); python3 -c 'import numpy, PIL' 2>/dev/null || manca+=("numpy e PIL per python3")
[ "$(uname)" = Darwin ] || command -v xvfb-run > /dev/null || manca+=(xvfb-run)
if [ ${#manca[@]} -gt 0 ]; then printf -v m ', %s' "${manca[@]}"; echo "PROVA INTERA: SALTATA, non fatta: manca ${m:2}"; exit 0; fi
O=${TIENI:-$(mktemp -d)}; mkdir -p "$O"; [ -n "$TIENI" ] || trap 'rm -rf "$O"' EXIT
O=$(cd "$O" && pwd)
# niente rete vera: chi la cercasse sbatte qui
export HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost
[ "$LUNGA" != 1 ] || export ATTESA_MAC=${ATTESA_MAC:-7200}
export INTERO=$PWD/$I SCENA_APP=$SCENA; mkdir -p "$O/bin"
# se l'app non si compila si dice perche': andando avanti si leggerebbe solo "no such module App". Il percorso e' intero: compila.sh lavora in un'altra cartella
mkdir -p "${APP:=$O/app}"; APP=$(cd "$APP" && pwd)
bash tools/prove/chat/app.sh "$APP" > "$O/app.txt" 2>&1 || { grep -E 'error:' -A3 "$O/app.txt" || tail -5 "$O/app.txt"; echo "NO    PROVA INTERA: l'app non si compila"; exit 1; }
bash $I/compila.sh "$O/bin" "$APP" > "$O/compila.txt" 2>&1 || { grep -E 'error:' -A3 "$O/compila.txt"; echo "NO    PROVA INTERA: non si compila"; exit 1; }
# il Chrome del Mac: su Linux gli stessi comandi, ma disegna Mesa (senza scheda grafica e' molto piu' svelto) dentro uno schermo finto
export CHROME_MAC=$CHROME; schermo=()
if [ "$(uname)" != Darwin ]; then
  printf '#!/bin/bash\na=(); for x in "$@"; do case "$x" in --headless=new) ;; --use-angle=*) a+=(--use-gl=angle --use-angle=gl --disable-gpu-sandbox);; --force_high_performance_gpu) ;; *) a+=("$x");; esac; done\nexport LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe\nexec "%s" "${a[@]}"\n' "$CHROME" > "$O/bin/chrome-mac"
  chmod +x "$O/bin/chrome-mac"; CHROME_MAC=$O/bin/chrome-mac; schermo=(xvfb-run -a -s "-screen 0 1200x2100x24")
fi
[ $# -gt 0 ] || set -- $(ls $I/registrate)
# ogni caso ha la sua casa vuota: la chat ricorda quello che le e' stato detto. Un caso per volta sulla macchina piccola, insieme su quella con almeno quattro processori
uno() { export HOME=$O/$1/casa CFFIXED_USER_HOME=$O/$1/casa; mkdir -p "$HOME/Documents"; "${schermo[@]}" python3 -u $I/prova.py "$1" "$O/bin" "$O/$1"; }
male=0; in_corso=()
for c in "$@"; do
  rm -rf "$O/$c"; mkdir -p "$O/$c"
  if [ $# -gt 1 ] && [ "$(getconf _NPROCESSORS_ONLN)" -ge 4 ]; then uno "$c" > "$O/$c.txt" 2>&1 & in_corso+=($!); else echo "== $c"; uno "$c" || male=1; fi
done
k=0; for p in "${in_corso[@]}"; do wait $p || male=1; k=$((k + 1)); echo "== ${!k}"; cat "$O/${!k}.txt"; done
# i confini fra Swift e la pagina, sul caso piu' lungo appena fatto. E la prova della prova: con la pagina che si ferma a 50 secondi (il difetto del primo Short vero) quel video non deve passare
if [ $male = 0 ] && [ -f "$O/sottomarino/tempi.json" ]; then
  echo "== limiti"; "${schermo[@]}" "$O/bin/percorso" --limiti "$O/sottomarino" || male=1
  rm -rf "$O/scena50"; cp -rs "$SCENA" "$O/scena50"; rm "$O/scena50/scene.bundle.js"; sed 's/\(\.durata<20||[a-z.]*durata>\)100/\150/' "$SCENA/scene.bundle.js" > "$O/scena50/scene.bundle.js"
  if cmp -s "$SCENA/scene.bundle.js" "$O/scena50/scene.bundle.js"; then echo "NO    il limite di durata della pagina non e' piu' dove lo cerca questa prova"; male=1
  elif SCENA=$O/scena50 "${schermo[@]}" "$O/bin/percorso" --limiti "$O/sottomarino" > "$O/limite50.txt"; then echo "NO    rimesso il limite di 50 secondi la prova passa lo stesso"; male=1
  elif grep -q "^NO .*il video di 7.*durata" "$O/limite50.txt"; then echo "ok    rimesso il limite di 50 secondi in una copia della pagina, il video lungo viene rifiutato"; else echo "NO    limite di 50 secondi rimesso, ma il rifiuto e' un altro:"; cat "$O/limite50.txt"; male=1; fi
fi
[ $male = 0 ] && echo "PROVA INTERA: RIUSCITA ($*)" || { echo "NO    PROVA INTERA: FALLITA"; exit 1; }
