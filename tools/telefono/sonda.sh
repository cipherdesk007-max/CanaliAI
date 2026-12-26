#!/bin/bash
# Mentre la prova gira: ogni pochi secondi guarda che cosa fa il filo principale dell'app (sample, sul Mac di GitHub) e tiene una copia del diario,
# che alla fine della prova sparisce con l'app. Uso: sonda.sh avvia TELEFONO BUNDLE uscita | sonda.sh racconta uscita
case $1 in
avvia)
  mkdir -p "$4/sonda"; n=0
  while [ ! -f "$4/sonda/basta" ] && [ $n -lt 400 ]; do
    p=$(pgrep -x CanaliAI | tail -1)
    if [ -n "$p" ]; then
      n=$((n + 1)); f=$4/sonda/$(date +%H%M%S)
      sample "$p" 1 5 -mayDie -file "$f.txt" > /dev/null 2>&1
      # solo il filo principale: e' quello che risponde alle dita
      awk '/com.apple.main-thread/{s=1} s&&/^    [0-9]+ Thread_/&&!/main-thread/{exit} s' "$f.txt" > "$f.filo" 2>/dev/null; rm -f "$f.txt"
    fi
    A=$(xcrun simctl get_app_container "$2" "$3" data 2>/dev/null)
    [ -n "$A" ] && cp "$A"/Documents/canaliai{-log.txt,.json,-chat.json} "$4/" 2>/dev/null
    sleep 6
  done;;
racconta)
  touch "$2/sonda/basta"
  for f in "$2"/sonda/*.filo; do
    # fermo ad aspettare le dita = libero; se no, i nomi dell'app nella pila
    tot=$(head -1 "$f" | awk '{print $1}'); libero=$(grep -m1 -E "mach_msg2_trap|mach_msg_trap" "$f" | grep -oE "[0-9]+ mach" | cut -d' ' -f1)
    echo "$(basename "$f" .filo) campioni ${tot:-0}, in attesa ${libero:-0} | $(grep -oE "[0-9]+ [^ ].*\(in CanaliAI\)[^/]*" "$f" | sed -E 's/ \(in CanaliAI\).*//' | tail -4 | tr '\n' '>' | cut -c1-420)"
  done | tail -45
  # la pila intera del momento piu' occupato
  g=$(for f in "$2"/sonda/*.filo; do echo "$(grep -c "in CanaliAI" "$f") $f"; done | sort -rn | head -1 | cut -d' ' -f2)
  [ -n "$g" ] && { echo "-- $g"; cut -c1-230 "$g" | grep -vE "UITrait|_UITrait|load address" | cut -c1-260 | sed -E "s/^[ +!:|]+/ /" | awk '!v[$0]++' | head -400; };;
esac
