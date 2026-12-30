#!/bin/bash
# Spegne e toglie CanaliAI PC dal Mac. I tuoi dati restano, a meno che tu scriva TUTTO.
HOME_DIR="$HOME/CanaliAI-PC"; SERVIZIO="com.canaliai.usb"; PLIST="$HOME/Library/LaunchAgents/$SERVIZIO.plist"
launchctl bootout "gui/$(id -u)/$SERVIZIO" 2>/dev/null || launchctl unload "$PLIST" 2>/dev/null
rm -f "$PLIST"
# se la finestra è aperta si chiude da qui: il programma si spegne con lei. Solo quello nella nostra cartella.
nostri() {
  for P in $(pgrep -U "$(id -u)" -f "finestra.py|motore.py" 2>/dev/null); do
    case "$(ps -p "$P" -o command= 2>/dev/null)" in "$HOME_DIR/env/bin/python"*) echo "$P" ;; esac
  done
}
for P in $(nostri); do kill "$P" 2>/dev/null; done
for N in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do [ -z "$(nostri)" ] && break; sleep 1; done
rm -rf "$HOME/Applications/CanaliAI PC.app" "$HOME_DIR/programma"
[ -L "$HOME/Desktop/CanaliAI PC.app" ] && rm -f "$HOME/Desktop/CanaliAI PC.app"
echo "YT Manager AI per Mac è spento e tolto. In $HOME_DIR restano i tuoi esempi, le regole, i modelli e il Python del programma (la parte più pesante)."
echo "Per cancellare per sempre anche questi scrivi TUTTO, altrimenti premi Invio."
read -r -p "> " R
[ "$R" = TUTTO ] && [ -d "$HOME_DIR" ] && rm -rf "$HOME_DIR" && echo "Cancellato tutto."
echo "Finito: puoi chiudere questa finestra."
