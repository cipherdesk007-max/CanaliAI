#!/usr/bin/env python3
"""aggiornamento.py con un simulatore finto: deve dire bene quando l'app fa il suo, male quando perde canali o accessi, lascia cose vecchie, tace o si chiude."""
import json, os, stat, subprocess, sys, tempfile

QUI = os.path.dirname(os.path.abspath(__file__))
FINTO = r'''#!/usr/bin/env python3
import json, os, shutil, sys
a, casa, come = sys.argv[2:], os.environ["CASA"], os.environ["COME"]
D = casa + "/Documents/"
if a[0] == "uninstall": shutil.rmtree(casa, ignore_errors=True)
if a[0] == "install": os.makedirs(D)
if a[0] == "get_app_container": print(casa)
if a[0] == "spawn" and "launchctl" in a and come != "chiusa": print("1 0 UIKitApplication:com.canaliai.app.ci[1]")
if a[0] == "launch":
    S = casa + "/Library/Application Support/"
    j = json.load(open(D + "canaliai.json")); nuovo = {"channels": j["channels"], "projects": j["projects"] if come == "video" else []}
    for c in nuovo["channels"]:
        if come != "lezioni": c["lessons"] = []
    if come == "canale": nuovo["channels"].pop()
    c = json.load(open(D + "canaliai-chat.json")) if come == "chat" else []
    for n in os.listdir(D):
        if n in ("lavori-mac", "Adattatori") or n == "Videos" and come == "mp4": continue
        if come == "avanzi" and n == "Models": continue
        p = D + n; shutil.rmtree(p) if os.path.isdir(p) else os.remove(p)
    for n in ("canaliai-20261222-090000", ".importo", ".vecchio-usb"): shutil.rmtree(D + "Adattatori/" + n, ignore_errors=True)
    for n in os.listdir(D + "lavori-mac"):
        if n.startswith(".tolto"): shutil.rmtree(D + "lavori-mac/" + n)
    shutil.rmtree(casa + "/Library/Caches/huggingface")
    json.dump(nuovo, open(D + "canaliai.json", "w"))
    r = S + "Riserva/x/"; os.makedirs(r); json.dump(j if come == "riserva" else nuovo, open(r + "canaliai.json", "w"))
    if come != "segno": open(D + "canaliai-log.txt", "a").write("AI: l'app si era chiusa mentre il 9B scriveva\n")
    if come == "accesso": shutil.rmtree(S + "tokens")
    json.dump({"fase": "cancello" if come == "meta" else "fatta"}, open(S + "ripartenza.json", "w"))
    c.append({"fromUser": False, "text": "Ciao!" if come == "muta" else "App aggiornata e ripartita da zero. " + ("Il resto non l'ho toccato: prova." if come == "ferma" else "Ho tenuto 3 canali.")})
    if come == "due": c.append({"fromUser": False, "text": "App aggiornata."})
    json.dump(c, open(D + "canaliai-chat.json", "w"))
'''
male = 0
with tempfile.TemporaryDirectory() as t:
    x = os.path.join(t, "xcrun")
    open(x, "w").write(FINTO); os.chmod(x, os.stat(x).st_mode | stat.S_IXUSR)
    for come, codice, parola in (("bene", 0, "al loro posto"), ("avanzi", 1, "cose vecchie rimaste"), ("accesso", 1, "dati persi"), ("video", 1, "video rimasti nell'elenco: 4"),
                                 ("canale", 1, "canali mancanti: 1"), ("lezioni", 1, "cose imparate rimaste"), ("mp4", 1, "cose vecchie rimaste"), ("chat", 1, "messaggi vecchi rimasti: 4"), ("due", 1, "ce ne sono 2"),
                                 ("riserva", 1, "nella copia di riserva"), ("segno", 1, "senza essere letto"), ("meta", 1, "non e' segnata"),
                                 ("ferma", 1, "si e' fermata"), ("muta", 1, "non dice"), ("chiusa", 1, "si e' chiusa")):
        u = os.path.join(t, come); os.makedirs(u)
        e = dict(os.environ, PATH=t + ":" + os.environ["PATH"], CASA=os.path.join(t, "casa"), COME=come, ATTESA="1")
        r = subprocess.run([sys.executable, os.path.join(QUI, "aggiornamento.py"), "tel", "app", u], env=e, capture_output=True, text=True)
        righe = open(os.path.join(u, "esiti.tsv")).read()
        ok = r.returncode == codice and parola in righe and righe.count("\n") == 2
        male += not ok
        if not ok: print("NO", come, r.returncode, righe, r.stderr[-800:])
print("aggiornamento sul telefono: " + ("a posto" if not male else "%d errori" % male))
sys.exit(1 if male else 0)
