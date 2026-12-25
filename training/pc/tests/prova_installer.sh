#!/bin/bash
# Prova CanaliAI-PC.command con un Mac finto (uname, launchctl, conda, pip… sono finti). Si lancia col bash 3.2 dei Mac:
#   docker run --rm -v "$PWD/training:/t:ro" bash:3.2 bash /t/pc/tests/prova_installer.sh /t
set -u
SRC="$1"; W="$(mktemp -d)"; export HOME="$W/casa di prova"; B="$W/bin"; export DIARIO="$W/diario" PROCESSI="$W/processi"
mkdir -p "$HOME/Desktop" "$B" "$HOME/CanaliAI-PC/env/bin" "$HOME/CanaliAI-PC/dati" "$W/scaricati"
BASHVERO="$(command -v bash)"; cp -R "$SRC" "$W/scaricati/training"; : > "$DIARIO"; : > "$PROCESSI"
echo "mio" > "$HOME/CanaliAI-PC/dati/canaliai-training.jsonl"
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

echo "== prima volta"; "$BASHVERO" "$W/scaricati/training/pc/CanaliAI-PC.command" < /dev/null > "$W/out1" 2>&1; R=$?; sleep 1
[ "$R" = 0 ] || cat "$W/out1"
prova "finisce bene" '[ '$R' = 0 ]'
prova "vecchi processi fermati" '! kill -0 $V1 2>/dev/null && ! kill -0 $V2 2>/dev/null && ! kill -0 $DURO 2>/dev/null'
prova "gli altri programmi non si toccano" 'kill -0 $ALTRO 2>/dev/null'
prova "programma copiato" '[ -f "$HOME/CanaliAI-PC/programma/pc/motore.py" ] && [ -f "$HOME/CanaliAI-PC/programma/modello-iniziale/info.json" ]'
prova "servizio giusto" 'grep -q "motore.py" "$HOME/Library/LaunchAgents/com.canaliai.usb.plist" && grep -q "bootstrap" "$DIARIO"'
prova "librerie installate coi vincoli" 'grep -q "pip install.*vincoli-mac-intel" "$DIARIO"'
prova "app creata e aperta" '[ -x "$HOME/Applications/CanaliAI PC.app/Contents/MacOS/CanaliAI-PC" ] && grep -q "^open" "$DIARIO"'
prova "script dell app valido" '"$BASHVERO" -n "$HOME/Applications/CanaliAI PC.app/Contents/MacOS/CanaliAI-PC"'
echo "== seconda volta"; : > "$DIARIO"; "$BASHVERO" "$W/scaricati/training/pc/CanaliAI-PC.command" < /dev/null > "$W/out2" 2>&1; R=$?
prova "finisce bene" '[ '$R' = 0 ]'
prova "non reinstalla niente" '! grep -q "pip install" "$DIARIO"'
prova "servizio riavviato" 'grep -q bootout "$DIARIO" && grep -q bootstrap "$DIARIO"'
prova "dati intatti" '[ "$(cat "$HOME/CanaliAI-PC/dati/canaliai-training.jsonl")" = mio ]'
echo "== dalla copia installata"; "$BASHVERO" "$HOME/CanaliAI-PC/programma/pc/CanaliAI-PC.command" < /dev/null > "$W/out3" 2>&1; R=$?
prova "finisce bene" '[ '$R' = 0 ] && [ -f "$HOME/CanaliAI-PC/programma/pc/motore.py" ]'
echo "== disinstalla"; echo "" | "$BASHVERO" "$W/scaricati/training/pc/Togli-CanaliAI-PC.command" > /dev/null 2>&1
prova "tolto ma dati salvi" '[ ! -e "$HOME/CanaliAI-PC/programma" ] && [ ! -e "$HOME/Library/LaunchAgents/com.canaliai.usb.plist" ] && [ -f "$HOME/CanaliAI-PC/dati/canaliai-training.jsonl" ]'
kill "$ALTRO"; rm -rf "$W"; exit $errori
