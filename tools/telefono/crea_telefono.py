#!/usr/bin/env python3
"""Crea un iPhone 15 Pro Max simulato, o il piu' simile che c'e', con l'iOS adatto a questo Xcode. Scrive TELEFONO=<id>.
Uso: crea_telefono.py <versione dell'SDK> <file dove descriverlo>"""
import json, subprocess, sys

SIMILI = ["iPhone 15 Pro Max", "iPhone 16 Pro Max", "iPhone 17 Pro Max", "iPhone 16 Plus", "iPhone 17 Pro", "iPhone 17"]   # tutti a 3x, come serve al video

def numeri(v): return tuple(int(x) for x in v.split(".") if x.isdigit())

def scegli(runtimes, tipi, sdk):
    ios = [r for r in runtimes if r.get("isAvailable") and r["identifier"].split(".")[-1].startswith("iOS-") and numeri(r["version"]) >= (18,)]
    if not ios: raise SystemExit("nessun iOS simulato installato")
    # lo stesso iOS dell'SDK, altrimenti il piu' nuovo che non lo supera, altrimenti il piu' nuovo
    s = numeri(sdk)
    ios.sort(key=lambda r: (numeri(r["version"])[:2] == s[:2], numeri(r["version"])[:2] <= s[:2], numeri(r["version"])))
    r = ios[-1]
    adatti = {t["identifier"] for t in r.get("supportedDeviceTypes") or tipi}
    for nome in SIMILI:
        for t in tipi:
            if t["name"] == nome and t["identifier"] in adatti: return r, t
    raise SystemExit("nessun iPhone grande tra i telefoni simulati")

if __name__ == "__main__":
    def lista(cosa): return json.loads(subprocess.check_output(["xcrun", "simctl", "list", "-j", cosa]))[cosa]
    r, t = scegli(lista("runtimes"), lista("devicetypes"), sys.argv[1])
    udid = subprocess.check_output(["xcrun", "simctl", "create", "Prova CanaliAI", t["identifier"], r["identifier"]], text=True).strip()
    open(sys.argv[2], "w", encoding="utf-8").write(f"Telefono simulato: {t['name']}, iOS {r['version']}\n")
    print("TELEFONO=" + udid)
