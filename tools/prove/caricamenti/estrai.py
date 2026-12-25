"""Prende da AppStore le funzioni VERE dei caricamenti e le mette dentro finti.swift (l'app intera non si compila senza iPhone)."""
import re, sys
radice, qui, fuori = sys.argv[1:]
pezzi = []
for file, nomi in (("AppStore.swift", ["upload", "caricaDaSolo", "uploadPending", "update"]), ("AppStore+Extra.swift", ["modifica", "dopoIlVideo", "copertineSeMancano"])):
    righe = open(f"{radice}/CanaliAI/Store/{file}").read().split("\n")
    for n in nomi:
        i = next(k for k, r in enumerate(righe) if re.match(rf"    func {n}\(_? ?\w*", r))
        j = i if righe[i].rstrip().endswith("}") else next(k for k in range(i, len(righe)) if righe[k] == "    }")
        pezzi.append("\n".join(righe[i:j + 1]))
open(fuori, "w").write(open(f"{qui}/finti.swift").read().replace("    // QUI LE FUNZIONI VERE", "\n".join(pezzi)))
