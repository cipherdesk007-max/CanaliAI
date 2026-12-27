#!/usr/bin/env python3
"""aggiornamento.py con un simulatore finto: deve dire bene quando l'app fa il suo, male quando perde dati, lascia avanzi, tace o si chiude."""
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
    sys.path.insert(0, os.environ["SEMINA"]); import semina, tempfile
    with tempfile.TemporaryDirectory() as t: x = semina.semina(t, togliPubblicati=os.environ.get("PUBBLICATI") != "tieni")
    if come != "avanzi":
        for p in x["avanzi"]: os.remove(casa + "/" + p)
    j = json.load(open(D + "canaliai.json"))
    if come != "pigra":
        for p in x["consumati"]:
            os.remove(casa + "/" + p)
            for v in j["projects"]:
                if come != "elenco" and v.get("videoFile") and p.endswith(v["videoFile"]): del v["videoFile"]
        if come != "segno": open(D + "canaliai-log.txt", "a").write("AI: l'app si era chiusa mentre il 9B scriveva\n")
    if come == "mp4":
        for v in j["projects"]:
            if v.get("videoFile") and v["status"] == "rendered": os.remove(D + "Videos/" + v.pop("videoFile"))
    json.dump(j, open(D + "canaliai.json", "w"))
    r = casa + "/Library/Application Support/Riserva/x/"; os.makedirs(r); shutil.copy(D + "canaliai.json", r)
    if come == "accesso": shutil.rmtree(casa + "/Library/Application Support/tokens")
    if come == "video":
        j = json.load(open(D + "canaliai.json")); j["projects"].pop(); json.dump(j, open(D + "canaliai.json", "w"))
    c = json.load(open(D + "canaliai-chat.json")) if come == "chat" else []
    if come == "riserva": shutil.copy(D + "canaliai-chat.json", r)
    c.append({"fromUser": False, "text": "Ciao!" if come == "muta" else "App aggiornata e pulita. " + ("Il resto non l'ho toccato: prova." if come == "ferma" else "Restano 3 canali.")})
    json.dump(c, open(D + "canaliai-chat.json", "w"))
'''
male = 0
with tempfile.TemporaryDirectory() as t:
    x = os.path.join(t, "xcrun")
    open(x, "w").write(FINTO); os.chmod(x, os.stat(x).st_mode | stat.S_IXUSR)
    for come, codice, parola in (("bene", 0, "al loro posto"), ("avanzi", 1, "cose vecchie rimaste"), ("accesso", 1, "dati persi"), ("video", 1, "video mancanti: 1"),
                                 ("mp4", 1, "dati persi"), ("tieni", 0, "al loro posto"), ("chat", 1, "messaggi vecchi rimasti: 4"), ("riserva", 1, "nella copia di riserva"), ("pigra", 1, "non consumati"), ("segno", 1, "senza essere letto"), ("elenco", 1, "non vanno d'accordo"),
                                 ("ferma", 1, "si e' fermata"), ("muta", 1, "non dice"), ("chiusa", 1, "si e' chiusa")):
        u = os.path.join(t, come); os.makedirs(u)
        e = dict(os.environ, PATH=t + ":" + os.environ["PATH"], CASA=os.path.join(t, "casa"), COME=come, ATTESA="1", PUBBLICATI="tieni" if come == "tieni" else "", SEMINA=os.path.join(QUI, "../prove/aggiornamento"))
        r = subprocess.run([sys.executable, os.path.join(QUI, "aggiornamento.py"), "tel", "app", u], env=e, capture_output=True, text=True)
        righe = open(os.path.join(u, "esiti.tsv")).read()
        ok = r.returncode == codice and parola in righe and righe.count("\n") == 2
        male += not ok
        if not ok: print("NO", come, r.returncode, righe, r.stderr[-800:])
print("aggiornamento sul telefono: " + ("a posto" if not male else "%d errori" % male))
sys.exit(1 if male else 0)
