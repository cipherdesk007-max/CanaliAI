#!/bin/bash
# Si ferma se l'IPA supera 2.000.000.000 byte (GitHub non accetta file da 2 GiB in su).  Uso: peso_ipa.sh file.ipa [limite]
set -e
N=$(wc -c < "$1" | tr -d ' ')
L=${2:-2000000000}
if [ "$N" -gt "$L" ]; then
  echo "ERRORE: l'IPA pesa $N byte, $((N - L)) piu' del limite di $L: serve un modello piu' piccolo."
  exit 1
fi
echo "L'IPA pesa $N byte: sotto il limite di $((L - N))."
