#!/bin/bash
# Spegne e toglie CanaliAI PC dal Mac. I tuoi dati restano, a meno che tu scriva TUTTO.
HOME_DIR="$HOME/CanaliAI-PC"; SERVIZIO="com.canaliai.usb"; PLIST="$HOME/Library/LaunchAgents/$SERVIZIO.plist"
launchctl bootout "gui/$(id -u)/$SERVIZIO" 2>/dev/null || launchctl unload "$PLIST" 2>/dev/null
rm -f "$PLIST"
rm -rf "$HOME/Applications/CanaliAI PC.app" "$HOME_DIR/programma"
[ -L "$HOME/Desktop/CanaliAI PC.app" ] && rm -f "$HOME/Desktop/CanaliAI PC.app"
echo "YT Manager AI per Mac è spento e tolto. In $HOME_DIR restano i tuoi esempi, le regole e i modelli."
echo "Per cancellare per sempre anche quelli scrivi TUTTO, altrimenti premi Invio."
read -r -p "> " R
[ "$R" = TUTTO ] && [ -d "$HOME_DIR" ] && rm -rf "$HOME_DIR" && echo "Cancellato tutto."
echo "Finito: puoi chiudere questa finestra."
