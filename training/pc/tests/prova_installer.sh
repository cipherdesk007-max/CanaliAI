#!/bin/bash
# Prova CanaliAI-PC.command con un Mac finto (uname, launchctl, conda, pip… sono finti). Si lancia col bash 3.2 dei Mac:
#   docker run --rm -v "$PWD/training:/t:ro" bash:3.2 bash /t/pc/tests/prova_installer.sh /t/pc
# L'argomento e' la cartella del programma: training/pc, oppure quella uscita dallo zip (tools/consegna_mac.sh).
set -u
SRC="$1"; W="$(mktemp -d)"; export HOME="$W/casa di prova"; B="$W/bin"; export DIARIO="$W/diario" PROCESSI="$W/processi"
mkdir -p "$HOME/Desktop" "$HOME/Library/LaunchAgents" "$B" "$HOME/CanaliAI-PC/env/bin" "$HOME/CanaliAI-PC/dati" "$W/scaricati"
touch "$HOME/Library/LaunchAgents/com.canaliai.usb.plist"      # il servizio della versione di prima
BASHVERO="$(command -v bash)"; cp -R "$SRC" "$W/scaricati/YT Manager AI"; : > "$DIARIO"; : > "$PROCESSI"
echo "mio" > "$HOME/CanaliAI-PC/dati/canaliai-training.jsonl"
mkdir -p "$HOME/CanaliAI-PC/programma/data" "$HOME/CanaliAI-PC/programma/modello-iniziale" "$HOME/CanaliAI-PC/programma/pc/campione"      # la 3.0
touch "$HOME/CanaliAI-PC/programma/data/seed-train.jsonl" "$HOME/CanaliAI-PC/programma/modello-iniziale/info.json"
finto() { printf '#!%s\n%s\n' "$BASHVERO" "$2" > "$1"; chmod +x "$1"; }
finto "$B/uname" '[ "$1" = -m ] && echo x86_64 || echo Darwin'
finto "$B/sw_vers" 'echo 13.7.8'
finto "$B/launchctl" 'echo "launchctl $*" >> "$DIARIO"; exit 0'
finto "$B/open" 'echo "open $*" >> "$DIARIO"'
finto "$B/shasum" 'cksum'
finto "$B/curl" 'echo "CanaliAI PC"'
finto "$B/rsync" 'while [ "${1#-}" != "$1" ]; do [ "$1" = --exclude ] && shift; shift; done; rm -rf "$2"; mkdir -p "$2"; cp -R "$1." "$2"'
finto "$B/ps" 'while read -r P C; do kill -0 "$P" 2>/dev/null && echo "  $P $C"; done < "$PROCESSI"'
finto "$HOME/CanaliAI-PC/env/bin/python" 'echo "python $*" >> "$DIARIO"; exit 0'
export PATH="$B:$PATH"
PY="$HOME/CanaliAI-PC/env/bin/python"
errori=0; prova() { if eval "$2"; then echo "ok   $1"; else echo "NO   $1"; errori=1; fi; }

sleep 300 & V1=$!; sleep 300 & V2=$!; sleep 300 & ALTRO=$!
bash -c 'trap "" TERM; while :; do sleep 1; done' & DURO=$!      # bloccato: ignora TERM
{ echo "$V1 $PY -u $HOME/CanaliAI-PC/programma/pc/usb_sync.py auto"; echo "$V2 $PY canaliai_pc.py --gui"
  echo "$DURO $PY -u train_torch.py --lavoro x"; echo "$ALTRO /usr/bin/python3 /altro/train_torch.py"; } > "$PROCESSI"

echo "== prima volta"; "$BASHVERO" "$W/scaricati/YT Manager AI/CanaliAI-PC.command" < /dev/null > "$W/out1" 2>&1; R=$?; sleep 1
[ "$R" = 0 ] || cat "$W/out1"
prova "finisce bene" '[ '$R' = 0 ]'
prova "dice prima che la versione 4 riparte da zero" '[ "$(grep -n "ATTENZIONE: la versione 4 riparte da zero" "$W/out1" | cut -d: -f1)" -lt "$(grep -n "Avvio il programma" "$W/out1" | cut -d: -f1)" ]'
prova "l app ha il numero del programma" 'grep -q "<string>$(sed -n "s/^VERSIONE = \"\(.*\)\"/\1/p" "$SRC/comune.py")</string>" "$HOME/Applications/CanaliAI PC.app/Contents/Info.plist"'
prova "vecchi processi fermati" '! kill -0 $V1 2>/dev/null && ! kill -0 $V2 2>/dev/null && ! kill -0 $DURO 2>/dev/null'
prova "gli altri programmi non si toccano" 'kill -0 $ALTRO 2>/dev/null'
prova "programma copiato" '[ -f "$HOME/CanaliAI-PC/programma/pc/motore.py" ] && [ -f "$HOME/CanaliAI-PC/programma/pc/studio/innesto.py" ]'
prova "niente esempi ne modello di partenza" '[ "$(ls "$HOME/CanaliAI-PC/programma")" = pc ] && [ -z "$(find "$HOME/CanaliAI-PC/programma" -name "*.jsonl" -o -name "*.safetensors" -o -name campione)" ]'
prova "niente servizio sempre acceso" '[ ! -e "$HOME/Library/LaunchAgents/com.canaliai.usb.plist" ] && grep -q "bootout" "$DIARIO" && ! grep -q "bootstrap" "$DIARIO"'
prova "librerie installate coi vincoli" 'grep -q "pip install.*vincoli-mac-intel" "$DIARIO"'
prova "app creata e aperta" '[ -x "$HOME/Applications/CanaliAI PC.app/Contents/MacOS/CanaliAI-PC" ] && grep -q "^open" "$DIARIO"'
prova "script dell app valido" '"$BASHVERO" -n "$HOME/Applications/CanaliAI PC.app/Contents/MacOS/CanaliAI-PC"'
echo "== seconda volta"; : > "$DIARIO"; "$BASHVERO" "$W/scaricati/YT Manager AI/CanaliAI-PC.command" < /dev/null > "$W/out2" 2>&1; R=$?
prova "finisce bene" '[ '$R' = 0 ]'
prova "non reinstalla niente" '! grep -q "pip install" "$DIARIO"'
prova "app riaperta, nessun servizio" 'grep -q "^open" "$DIARIO" && ! grep -q bootstrap "$DIARIO"'
prova "dati intatti" '[ "$(cat "$HOME/CanaliAI-PC/dati/canaliai-training.jsonl")" = mio ]'
echo "== dalla copia installata"; "$BASHVERO" "$HOME/CanaliAI-PC/programma/pc/CanaliAI-PC.command" < /dev/null > "$W/out3" 2>&1; R=$?
prova "finisce bene" '[ '$R' = 0 ] && [ -f "$HOME/CanaliAI-PC/programma/pc/motore.py" ]'
echo "== ripartenza lunga: risponde dopo due minuti"; mkdir "$W/svelto"; finto "$W/svelto/sleep" 'exit 0'
finto "$W/svelto/curl" 'echo x >> "$HOME/volte"; [ "$(wc -l < "$HOME/volte")" -gt 70 ] && echo "CanaliAI PC"'
echo '{"numero": 1, "fatta": false}' > "$HOME/CanaliAI-PC/ripartenza.json"
PATH="$W/svelto:$PATH" "$BASHVERO" "$W/scaricati/YT Manager AI/CanaliAI-PC.command" < /dev/null > "$W/out5" 2>&1; R=$?
prova "aspetta e finisce bene" '[ '$R' = 0 ] && [ "$(grep -c "Sto togliendo" "$W/out5")" = 1 ]'
rm -f "$HOME/volte"; echo '{"numero": 1, "fatta": true}' > "$HOME/CanaliAI-PC/ripartenza.json"
echo "" | PATH="$W/svelto:$PATH" "$BASHVERO" "$W/scaricati/YT Manager AI/CanaliAI-PC.command" > "$W/out6" 2>&1; R=$?
prova "gia' ripartito: si ferma dopo un minuto e lo dice" '[ '$R' = 1 ] && [ "$(wc -l < "$HOME/volte")" = 30 ] && grep -q "non si è acceso" "$W/out6"'
prova "gia' ripartito: non lo ridice" '! grep -q "riparte da zero" "$W/out6"'
echo "== zip a meta"; cp -R "$W/scaricati/YT Manager AI" "$W/scaricati/rotto"; rm -rf "$W/scaricati/rotto/studio/innesto.py"
echo "" | "$BASHVERO" "$W/scaricati/rotto/CanaliAI-PC.command" > "$W/out4" 2>&1; R=$?
prova "lo dice e non rompe quello installato" '[ '$R' = 1 ] && grep -q "scompatta di nuovo" "$W/out4" && [ -f "$HOME/CanaliAI-PC/programma/pc/studio/innesto.py" ]'
echo "== macOS troppo vecchio"; mkdir "$W/vecchio"; finto "$W/vecchio/sw_vers" 'echo 12.7.6'; : > "$DIARIO"
echo "" | PATH="$W/vecchio:$PATH" "$BASHVERO" "$W/scaricati/YT Manager AI/CanaliAI-PC.command" > "$W/out7" 2>&1; R=$?
prova "lo dice subito e non scarica niente" '[ '$R' = 1 ] && grep -q "serve macOS 13.3" "$W/out7" && ! grep -q "pip install" "$DIARIO" && [ -f "$HOME/CanaliAI-PC/programma/pc/motore.py" ]'
for V in 13.0 13.1 13.2 13.2.1; do finto "$W/vecchio/sw_vers" "echo $V"; : > "$DIARIO"
  echo "" | PATH="$W/vecchio:$PATH" "$BASHVERO" "$W/scaricati/YT Manager AI/CanaliAI-PC.command" > "$W/out8" 2>&1; R=$?
  prova "macOS $V: lo dice subito" '[ '$R' = 1 ] && grep -q "serve macOS 13.3" "$W/out8" && ! grep -q "pip install" "$DIARIO"'; done
for V in 13.3 13.7.8 14 15.2 26.1; do finto "$W/vecchio/sw_vers" "echo $V"
  PATH="$W/vecchio:$PATH" "$BASHVERO" "$W/scaricati/YT Manager AI/CanaliAI-PC.command" < /dev/null > "$W/out9" 2>&1; R=$?
  prova "macOS $V: va bene" '[ '$R' = 0 ]'; done
echo "== disinstalla"; echo "" | "$BASHVERO" "$W/scaricati/YT Manager AI/Togli-CanaliAI-PC.command" > "$W/out10" 2>&1
prova "dice che resta anche Python" 'grep -q "Python del programma" "$W/out10" && [ -d "$HOME/CanaliAI-PC/env" ]'
prova "tolto ma dati salvi" '[ ! -e "$HOME/CanaliAI-PC/programma" ] && [ ! -e "$HOME/Library/LaunchAgents/com.canaliai.usb.plist" ] && [ -f "$HOME/CanaliAI-PC/dati/canaliai-training.jsonl" ]'
kill "$ALTRO"; rm -rf "$W"; exit $errori
