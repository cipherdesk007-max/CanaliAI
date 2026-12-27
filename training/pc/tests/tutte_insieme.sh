#!/bin/bash
# Tutte le prove dello studio, 4 alla volta (ognuna ha il suo telefono e le sue cartelle). Uso: [INSIEME=2] tutte_insieme.sh [python]
cd "$(dirname "$0")/.." || exit 1
PY="${1:-python3}"; T="$(mktemp -d)"
"$PY" - > "$T/elenco" <<'P'
import sys, unittest
sys.path.insert(0, "tests")
def giro(s):
    for t in s:
        if isinstance(t, unittest.TestSuite): giro(t)
        else: print(t.id())
giro(unittest.defaultTestLoader.loadTestsFromNames(["tests.test_studio", "tests.test_insieme"]))
P
xargs -P ${INSIEME:-4} -I{} sh -c "\"$PY\" -W ignore -m unittest {} > \"$T/{}.txt\" 2>&1 && echo 'ok      {}' || { echo 'FALLITO {}'; tail -25 \"$T/{}.txt\"; }" < "$T/elenco" | tee "$T/tutto"
if grep -q FALLITO "$T/tutto"; then exit 1; fi
rm -rf "$T"
