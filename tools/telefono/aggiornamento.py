#!/usr/bin/env python3
"""Sull'iPhone simulato: l'app nuova aperta sopra i dati di una versione vecchia (tools/prove/aggiornamento/semina.py).

  aggiornamento.py <telefono> <CanaliAI.app> <cartella uscita> [versione]
Installa l'app, mette i dati vecchi PRIMA del primo avvio, la apre, aspetta il messaggio "App aggiornata" (la ripartenza da zero lo scrive subito, prima che l'app legga i dati)
e controlla: video, chat, cose imparate e avanzi spariti, canali e accessi rimasti, ripartenza segnata, app ancora aperta. Scrive i passi in esiti.tsv e alla fine toglie l'app:
le prove dopo cominciano pulite. Esce con 1 se qualcosa non va."""
import glob, hashlib, json, os, subprocess, sys, time

QUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(QUI, "..", "prove", "aggiornamento"))
from semina import BUNDLE, semina  # noqa: E402

D, S, C = "Documents/", "Library/Application Support/", "Library/Caches/"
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
    """La ripartenza da zero (Store/Ripartenza.swift) vista da fuori. Quello che non va, in parole. Vuoto = tutto bene."""
    male, ora = [], foto(casa)
    # se ne vanno: ogni video e il suo materiale, chat, cose imparate, modelli importati, avanzi
    vecchie = (D + "Videos/", D + "Giri/", D + "Esempi/", D + "Canali/", D + "Models/", D + "Studio/", D + "canaliai-training", D + "canaliai-abilita", C + "huggingface/")
    restano = [p for p in prima if p in ora and (p.startswith(vecchie) and ora[p] == prima[p] or p in atteso["avanzi"] and not p.startswith((S + "ModelloBase/", S + "Voce/")))]
    if restano: male.append("cose vecchie rimaste: " + ", ".join(restano[:5]))
    # restano: accessi, modelli e voce che questa versione usa, addestramento in uso
    dati = [p for p in prima if p.startswith((S + "tokens/", "Library/Preferences/")) or p.startswith(S + "ModelloBase/") and p not in atteso["avanzi"] and not p.endswith("model.safetensors") and "config.json" not in p]
    persi = [p for p in dati if p not in ora]
    if persi: male.append("dati persi: " + ", ".join(persi[:5]))
    cambiati = [p for p in dati if p in ora and ora[p] != prima[p] and not p.startswith(RISCRITTI)]
    if cambiati: male.append("dati cambiati: " + ", ".join(cambiati[:5]))
    try: diario = open(os.path.join(casa, D + "canaliai-log.txt"), encoding="utf-8", errors="replace").read()
    except OSError: diario = ""
    if S + "ai-al-lavoro.json" in atteso["consumati"] and "si era chiusa mentre il 9B" not in diario: male.append("il segno dell'AI al lavoro e' sparito senza essere letto")
    nuovo = leggi(casa, D + "canaliai.json") or {}
    canali = {x["id"].upper(): x for x in nuovo.get("channels", [])}
    mancano = [c for c in db["channels"] if c["id"].upper() not in canali]
    if mancano: male.append("canali mancanti: %d" % len(mancano))
    for c in db["channels"]:
        n = canali.get(c["id"].upper())
        if n and any(n.get(k) != c.get(k) for k in ("title", "youtubeChannelId", "niche", "tone")): male.append("canale cambiato: " + c["title"])
        if n and n.get("lessons"): male.append("cose imparate rimaste: " + c["title"])
    if nuovo.get("projects"): male.append("video rimasti nell'elenco: %d" % len(nuovo["projects"]))
    testi = [m.get("text") for m in leggi(casa, D + "canaliai-chat.json") or []]
    vecchi = [m for m in chat if m.get("text") in testi]
    if vecchi: male.append("messaggi vecchi rimasti: %d" % len(vecchi))
    if len(testi) != 1: male.append("in chat deve restare un messaggio, ce ne sono %d: %s" % (len(testi), " | ".join(str(x)[:60] for x in testi)))
    copie = [os.path.basename(x) for x in glob.glob(os.path.join(casa, S, "Riserva", "*", "canaliai.json")) if json.load(open(x)).get("projects")]
    if copie: male.append("video vecchi nella copia di riserva")
    if (leggi(casa, S + "ripartenza.json") or {}).get("fase") != "fatta": male.append("la ripartenza non e' segnata come fatta")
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
        return "%d canali al loro posto, %d video, %d messaggi e %d avanzi tolti" % (len(stato["db"]["channels"]), len(stato["db"]["projects"]), len(stato["chat"]), len(stato["atteso"]["avanzi"]))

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
