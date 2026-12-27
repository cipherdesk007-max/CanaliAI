#!/usr/bin/env python3
"""Sull'iPhone simulato: l'app nuova aperta sopra i dati di una versione vecchia (tools/prove/aggiornamento/semina.py).

  aggiornamento.py <telefono> <CanaliAI.app> <cartella uscita> [versione]
Installa l'app, mette i dati vecchi PRIMA del primo avvio, la apre, aspetta il messaggio "App aggiornata" (la pulizia parte dopo 20 secondi)
(PUBBLICATI=tieni: l'interruttore che toglie i video gia' su YouTube e' spento; la pulizia di questa versione li toglie lo stesso)
e controlla: avanzi e chat vecchie spariti, canali e video rimasti, copia di riserva fatta, app ancora aperta. Scrive i passi in esiti.tsv e alla fine toglie l'app:
le prove dopo cominciano pulite. Esce con 1 se qualcosa non va."""
import glob, hashlib, json, os, subprocess, sys, time

QUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(QUI, "..", "prove", "aggiornamento"))
from semina import BUNDLE, semina  # noqa: E402

D, S = "Documents/", "Library/Application Support/"
# l'app li riscrive aprendosi: si guarda che ci siano (e canali e video uno per uno), non i byte
RISCRITTI = (D + "canaliai", D + "Canali/", "Library/Preferences/")


def simctl(*a, prova=False):
    r = subprocess.run(["xcrun", "simctl", *a], capture_output=True, text=True)
    if r.returncode and not prova:
        raise RuntimeError("simctl %s: %s" % (a[0], (r.stderr or r.stdout).strip()[:300]))
    return r.stdout.strip()


def foto(casa):
    f = {}
    for r, _, fs in os.walk(casa):
        for n in fs:
            u = os.path.join(r, n)
            if not os.path.islink(u) and n != ".com.apple.mobile_container_manager.metadata.plist":
                f[os.path.relpath(u, casa)] = hashlib.sha256(open(u, "rb").read()).hexdigest()
    return f


def leggi(casa, p):
    try:
        with open(os.path.join(casa, p), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def controlla(casa, prima, db, chat, atteso):
    """Quello che non va, in parole. Vuoto = tutto bene."""
    male, ora = [], foto(casa)
    restano = [p for p in atteso["avanzi"] if p in ora]
    if restano: male.append("cose vecchie rimaste: " + ", ".join(restano[:5]))
    # la voce scaricata prima resta: nel simulatore quella dentro l'app non si puo' provare, quindi non si toglie
    dati = [p for p in prima if p not in atteso["avanzi"] and p not in atteso["doppioni"] and p not in atteso["consumati"]
            and p != D + "Esempi/foto-mare.jpg"]   # la cita solo la chat vecchia, che con l'aggiornamento se ne va: puo' andarsene anche lei
    # quello che l'app deve consumare aprendosi: proprio questi file, nessun altro, e lasciando traccia
    fermi = [p for p in atteso["consumati"] if p in ora]
    if fermi: male.append("non consumati aprendosi: " + ", ".join(fermi[:5]))
    try: diario = open(os.path.join(casa, D + "canaliai-log.txt"), encoding="utf-8", errors="replace").read()
    except OSError: diario = ""
    if S + "ai-al-lavoro.json" in atteso["consumati"] and "si era chiusa mentre il 9B" not in diario: male.append("il segno dell'AI al lavoro e' sparito senza essere letto")
    persi = [p for p in dati if p not in ora]
    if persi: male.append("dati persi: " + ", ".join(persi[:5]))
    cambiati = [p for p in dati if p in ora and ora[p] != prima[p] and not p.startswith(RISCRITTI)]
    if cambiati: male.append("dati cambiati: " + ", ".join(cambiati[:5]))
    nuovo = leggi(casa, D + "canaliai.json") or {}
    for k, nome in (("channels", "canali"), ("projects", "video")):
        mancano = {x["id"].upper() for x in db[k]} - {x["id"].upper() for x in nuovo.get(k, [])}
        if mancano: male.append("%s mancanti: %d" % (nome, len(mancano)))
    for p in db["projects"]:
        n = next((x for x in nuovo.get("projects", []) if x["id"].upper() == p["id"].upper()), {})
        via = D + "Videos/" + (p.get("videoFile") or "") in atteso["consumati"]
        if n and (n.get("youtubeVideoId") != p.get("youtubeVideoId") or n.get("status") != p["status"]): male.append("video cambiato: " + p["id"])
        if n and p.get("videoFile") and (n.get("videoFile") is None) != via: male.append("il file del video e l'elenco non vanno d'accordo: " + p["id"])
    testi = [m.get("text") for m in leggi(casa, D + "canaliai-chat.json") or []]
    vecchi = [m for m in chat if m.get("text") in testi]
    if vecchi: male.append("messaggi vecchi rimasti: %d" % len(vecchi))
    # il messaggio "App aggiornata" e, se c'e' un video finito e mai pubblicato, la domanda su quello
    if not 1 <= len(testi) <= 2: male.append("in chat devono restare uno o due messaggi, ce ne sono %d: %s" % (len(testi), " | ".join(str(x)[:60] for x in testi)))
    copie = [os.path.basename(x) for x in glob.glob(os.path.join(casa, S, "Riserva", "*", "canaliai-c*")) if "-chat" in x or "-conversazioni" in x]
    if copie: male.append("chat vecchie nella copia di riserva: " + ", ".join(copie))
    if not glob.glob(os.path.join(casa, S, "Riserva", "*", "canaliai.json")): male.append("manca la copia di riserva")
    return male


def main(tel, app, uscita, versione=None):
    male = False

    def riga(nome, fa):
        nonlocal male
        t = time.time()
        try: esito, testo = "OK", fa()
        except Exception as e: esito, testo, male = "NO", str(e), True
        r = "\t".join([esito, nome, " ".join(testo.split())[:400], str(int(time.time() - t))])
        print("ESITO " + r, flush=True)
        with open(os.path.join(uscita, "esiti.tsv"), "a", encoding="utf-8") as f: f.write(r + "\n")
        return esito == "OK"

    os.makedirs(os.path.join(uscita, "schermate"), exist_ok=True)
    simctl("uninstall", tel, BUNDLE, prova=True)
    stato = {}

    def messaggio():
        casa = stato["casa"]
        return next((m["text"] for m in leggi(casa, D + "canaliai-chat.json") or [] if not m.get("fromUser") and "App aggiornata" in m.get("text", "")), None)

    def viva(): return ("UIKitApplication:" + BUNDLE) in simctl("spawn", tel, "launchctl", "list")

    def apri():
        simctl("install", tel, app)
        casa = stato["casa"] = simctl("get_app_container", tel, BUNDLE, "data")
        stato["atteso"] = semina(casa, versione, togliPubblicati=os.environ.get("PUBBLICATI") != "tieni")
        stato["prima"], stato["db"], stato["chat"] = foto(casa), leggi(casa, D + "canaliai.json"), leggi(casa, D + "canaliai-chat.json") or []
        # le impostazioni appena scritte si leggono dal file, non da quelle che iOS tiene in memoria
        simctl("spawn", tel, "killall", "cfprefsd", prova=True)
        simctl("launch", tel, BUNDLE, "-AppleLanguages", "(it)", "-AppleLocale", "it_IT")
        fine = time.time() + float(os.environ.get("ATTESA", 120))
        while not messaggio():
            if time.time() > fine:
                simctl("io", tel, "screenshot", os.path.join(uscita, "schermate", "errore-aggiornamento.png"), prova=True)
                raise RuntimeError("l'app non dice \"App aggiornata\"" + ("" if viva() else ": si e' chiusa"))
            time.sleep(1)
        simctl("io", tel, "screenshot", os.path.join(uscita, "schermate", "00-aggiornamento.png"), prova=True)
        if not viva(): raise RuntimeError("l'app si e' chiusa da sola")
        return "dati della versione %s: %s" % (stato["atteso"]["versione"], messaggio())

    def dati():
        if "prima" not in stato: raise RuntimeError("i dati vecchi non sono stati messi")
        m = controlla(stato["casa"], stato["prima"], stato["db"], stato["chat"], stato["atteso"])
        if any(x in (messaggio() or "") for x in ("Non ho cancellato niente", "Il resto non l'ho toccato")): m.append("l'app si e' fermata: " + messaggio())
        if m: raise RuntimeError("; ".join(m))
        return "%d canali e %d video al loro posto, %d messaggi e %d cose vecchie tolti" % (len(stato["db"]["channels"]), len(stato["db"]["projects"]), len(stato["chat"]), len(stato["atteso"]["avanzi"]))

    riga("Aggiornamento con i dati vecchi", apri)
    riga("Dati dopo l'aggiornamento", dati)
    if male and "casa" in stato:
        for n in ("canaliai-log.txt", "canaliai-chat.json"):
            try: open(os.path.join(uscita, "aggiornamento-" + n), "wb").write(open(os.path.join(stato["casa"], D, n), "rb").read())
            except OSError: pass
    simctl("terminate", tel, BUNDLE, prova=True)
    simctl("uninstall", tel, BUNDLE, prova=True)
    return 1 if male else 0


if __name__ == "__main__":
    if len(sys.argv) not in (4, 5): sys.exit(__doc__)
    sys.exit(main(*sys.argv[1:]))
