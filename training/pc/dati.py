"""Esempi di addestramento e regole dell'utente.

Un esempio = una riga JSON {"messages": [system, user, assistant]} nei file ~/CanaliAI-PC/dati/*.jsonl:
  canaliai-training.jsonl   i tuoi: arrivano dall'iPhone col cavo
  seed-*.jsonl              quelli di partenza, gia' imparati (servono da ripasso e da controllo)
  altri *.jsonl             aggiunti a mano
~/CanaliAI-PC/regole.json: {"v":1, "regole":[{"testo","attiva"}], "file_spenti":["nome.jsonl"]}
"""
import hashlib, json, random, re, shutil, time

from comune import DATI, HERE, HOME, leggi_json, scrivi, scrivi_json

SEMI = HERE.parent / "data"
MIEI = "canaliai-training.jsonl"
REGOLE = HOME / "regole.json"
MASSIMO_PER_GIRO = 60
MAX_REGOLE, MAX_LUNGHEZZA = 15, 200
INTESTAZIONE = "REGOLE DELL'UTENTE (valgono piu' delle altre):"
IDEE = ["Niente luci al neon: colori naturali e realistici.", "Frasi ancora piu' corte: massimo 15 parole.",
        "Non iniziare mai con \"Lo sapevi che\".", "Dai del tu a chi guarda.", "Almeno un numero concreto in ogni video."]

TIPI = [("sceneggiatore", "copioni"), ("regista", "regie"), ("stratega", "idee"), ("critico", "critiche"),
        ("che spiegano le cose bene", "scalette"), ("divulgativi. Scrivi", "capitoli"), ("assistente dell'app", "chat"),
        ("crescita di canali", "marchio del canale"), ("analista", "analisi")]


def compatto(obj):
    return json.dumps(obj, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def impronta(msgs):
    """Uguale anche se cambia la formattazione della riga: un esempio gia' imparato non torna mai "nuovo"."""
    return hashlib.sha1(compatto([[m["role"], m["content"]] for m in msgs]).encode()).hexdigest()


def tipo(msgs):
    s = next((m["content"] for m in msgs if m["role"] == "system"), "")
    return next((nome for chiave, nome in TIPI if chiave in s), "altro")


def _valido(riga):
    try:
        msgs = json.loads(riga)["messages"]
        ok = len(msgs) >= 2 and msgs[-1]["role"] == "assistant" and all(
            isinstance(m["content"], str) and m["role"] in ("system", "user", "assistant") for m in msgs)
        return msgs if ok and msgs[-1]["content"].strip() else None
    except (ValueError, KeyError, TypeError):
        return None


_letti = {}


def leggi_file(path):
    """([(impronta, messaggi)], righe rotte), riletto solo se il file e' cambiato."""
    s = path.stat()
    chiave = (s.st_mtime_ns, s.st_size)
    if _letti.get(path, (None,))[0] != chiave:
        buoni, rotte = [], 0
        for riga in path.read_text(encoding="utf-8", errors="replace").splitlines():
            if riga.strip():
                m = _valido(riga)
                if m:
                    buoni.append((impronta(m), m))
                else:
                    rotte += 1
        _letti[path] = (chiave, buoni, rotte)
    return _letti[path][1:]


def di_controllo(nome):
    return "valid" in nome


def prepara_semi():
    """Gli esempi di partenza sono del programma: si aggiornano insieme a lui."""
    DATI.mkdir(parents=True, exist_ok=True)
    for f in SEMI.glob("seed-*.jsonl"):
        d = DATI / f.name
        if not d.exists() or d.read_bytes() != f.read_bytes():
            shutil.copy(f, d)


def impronte_iniziali(info):
    """Esempi gia' imparati dal modello iniziale (info.json li elenca con l'impronta della riga grezza)."""
    grezze = set(info.get("learned", []))
    out = set()
    for f in SEMI.glob("seed-*.jsonl"):
        for riga in f.read_text(encoding="utf-8").splitlines():
            if hashlib.sha1(riga.strip().encode()).hexdigest() in grezze:
                out.add(impronta(json.loads(riga)["messages"]))
    return out


# ---------------------------------------------------------------- regole e scelte dell'utente

def impostazioni():
    s = leggi_json(REGOLE, {})
    s = s if isinstance(s, dict) else {}
    return {"v": 1, "regole": [r for r in s.get("regole", []) if isinstance(r, dict) and r.get("testo")],
            "file_spenti": [str(x) for x in s.get("file_spenti", [])]}


def salva_regole(regole):
    """Controlla e salva. Ritorna un messaggio d'errore oppure None."""
    pulite = []
    for r in regole if isinstance(regole, list) else []:
        t = re.sub(r"\s+", " ", str((r or {}).get("testo", ""))).strip()
        if not t:
            continue
        if len(t) > MAX_LUNGHEZZA:
            return f"Regola troppo lunga ({len(t)} caratteri, massimo {MAX_LUNGHEZZA}): dividila in due."
        pulite.append({"testo": t, "attiva": bool(r.get("attiva", True))})
    if len(pulite) > MAX_REGOLE:
        return f"Troppe regole ({len(pulite)}, massimo {MAX_REGOLE}): il modello dell'iPhone e' piccolo e ne segue meglio poche."
    scrivi_json(REGOLE, dict(impostazioni(), regole=pulite))
    return None


def usa_file(nome, si):
    s = impostazioni()
    spenti = set(s["file_spenti"]) - {nome}
    s["file_spenti"] = sorted(spenti if si else spenti | {nome})
    scrivi_json(REGOLE, s)


def testo_regole():
    """Il blocco aggiunto in fondo alle istruzioni degli agenti, identico sul Mac e sull'iPhone ("" = nessuna)."""
    r = [x["testo"] for x in impostazioni()["regole"] if x.get("attiva", True)]
    return INTESTAZIONE + "\n" + "\n".join("- " + x for x in r) if r else ""


def file_regole_iphone():
    """Contenuto di Documents/canaliai-regole.json sull'iPhone."""
    r = [x["testo"] for x in impostazioni()["regole"] if x.get("attiva", True)]
    return {"v": 1, "testo": testo_regole(), "regole": r}


def con_regole(msgs):
    """Aggiunge le regole alle istruzioni di un esempio TUO. Se le aveva gia' (scritte dall'app) resta com'e'."""
    t = testo_regole()
    if not t or msgs[0]["role"] != "system" or "REGOLE DELL'UTENTE" in msgs[0]["content"]:
        return msgs
    return [{"role": "system", "content": msgs[0]["content"].rstrip() + "\n" + t}] + msgs[1:]


# ---------------------------------------------------------------- cosa imparare

def file_dati():
    return sorted(DATI.glob("*.jsonl")) if DATI.exists() else []


def attivi():
    spenti = set(impostazioni()["file_spenti"])
    return [f for f in file_dati() if not di_controllo(f.name) and f.name not in spenti]


def nuovi(imparati, massimo=None):
    """Esempi dei file accesi che il modello non ha ancora imparato, senza doppioni."""
    out, visti = [], set(imparati)
    for f in attivi():
        for h, m in leggi_file(f)[0]:
            if h not in visti:
                visti.add(h)
                out.append((h, m))
    return out[:massimo]


def ripasso(imparati, quanti, seme):
    """Alcuni esempi gia' imparati: insieme ai nuovi, cosi' il modello non dimentica."""
    vecchi = {h: m for f in attivi() for h, m in leggi_file(f)[0] if h in imparati}
    chiavi = sorted(vecchi)
    return [(h, vecchi[h]) for h in random.Random(seme).sample(chiavi, min(quanti, len(chiavi)))]


def controllo():
    """Esempi fissi per misurare il modello, sempre gli stessi e senza regole: le loss si confrontano nel tempo."""
    return [m for f in sorted(SEMI.glob("seed-*valid*.jsonl")) for _, m in leggi_file(f)[0]]


def componi(imparati):
    """Prepara un giro: (impronte nuove, esempi in ordine, quanti di ripasso)."""
    n = nuovi(imparati, MASSIMO_PER_GIRO)
    if not n:
        return [], [], 0
    seme = "".join(h for h, _ in n)
    r = ripasso(imparati, max(8, min(2 * len(n), 24)), seme)
    dado = random.Random(seme)

    def mio(m):
        return con_regole(m)
    # pochi esempi nuovi: due passate; il ripasso una volta sola, meta' per passata
    giri = [n + r[::2], n + r[1::2]] if len(n) <= 20 else [n + r]
    ordine = []
    nuove = {h for h, _ in n}
    for g in giri:
        g = list(g)
        dado.shuffle(g)
        ordine += [mio(m) if h in nuove else m for h, m in g]
    return [h for h, _ in n], ordine, len(r)


# ---------------------------------------------------------------- dall'iPhone

def esempi_da_app(db, chat):
    """Per le versioni dell'app che non preparano da sole canaliai-training.jsonl: stessa logica di
    AppStore.exportTrainingData (video di almeno 3 giorni, alla mediana delle visualizzazioni o sopra) + chat con 👍."""
    righe = []
    for ch in db.get("channels", []):
        miei = [p for p in db.get("projects", []) if p.get("channelId") == ch.get("id")
                and p.get("status") in ("uploaded", "rendered")]
        viste = sorted(p["views"] for p in miei if p.get("views") is not None)
        mediana = viste[len(viste) // 2] if viste else 0
        for p in miei:
            v = p.get("views")
            if v is None or v < mediana or _data(p.get("createdAt")) > time.time() - 3 * 86400:
                continue
            pr, sc = p.get("prompts") or {}, p.get("shots") or []
            comune = {"tags": p.get("tags", []), "youtubeTitle": p.get("youtubeTitle", "")}
            if "Sceneggiatore" in pr:
                righe.append(_es(pr["Sceneggiatore"], dict(comune, description=p.get("description", ""),
                                                           lines=[s.get("narration", "") for s in sc])))
            if "Regista" in pr:
                righe.append(_es(pr["Regista"], _regia(sc)))
            capitoli = p.get("chapters") or []
            if p.get("kind") == "long" and capitoli:
                if "Scaletta" in pr:
                    d = p.get("description", "").split("\n\nCapitoli:\n")[0]
                    d = d.replace("\n\nVideo creato con animazioni 3D generate e voce sintetica.", "")
                    righe.append(_es(pr["Scaletta"], dict(comune, chapters=capitoli, description=d)))
                for i in range(1, len(capitoli) + 1):
                    parte = [s for s in sc if s.get("chapter") == i - 1]
                    if parte and f"Capitolo {i}" in pr:
                        righe.append(_es(pr[f"Capitolo {i}"], {"lines": [s.get("narration", "") for s in parte]}))
                    if parte and f"Regia {i}" in pr:
                        righe.append(_es(pr[f"Regia {i}"], _regia(parte)))
    for m in chat if isinstance(chat, list) else []:
        if m.get("record") and m.get("answer") and m.get("rating") == 1:
            righe.append(_es(m["record"], m["answer"]))
    return "".join(r + "\n" for r in righe)


def _data(v):
    if isinstance(v, (int, float)):
        return v + 978307200   # Swift conta i secondi dal 2001
    try:
        from datetime import datetime
        return datetime.fromisoformat(str(v).replace("Z", "+00:00")).timestamp()
    except ValueError:
        return time.time()


def _regia(scene):
    return {"shots": [{"hero": s.get("hero"), "style": s.get("style"), "subtitle": s.get("subtitle", ""),
                       "title": s.get("title", "")} for s in scene]}


def _es(rec, risposta):
    return compatto({"messages": [{"role": "system", "content": rec.get("system", "")},
                                  {"role": "user", "content": rec.get("prompt", "")},
                                  {"role": "assistant", "content": risposta if isinstance(risposta, str) else compatto(risposta)}]})


def salva_miei(testo):
    """Esempi appena letti dall'iPhone. Un file vuoto non cancella quelli di prima. Ritorna quanti sono."""
    n = sum(1 for r in testo.splitlines() if _valido(r))
    f = DATI / MIEI
    if n and (not f.exists() or f.read_text(encoding="utf-8") != testo):
        scrivi(f, testo)
    return n


# ---------------------------------------------------------------- per la finestra

def descrizione(nome):
    if nome == MIEI:
        return "I tuoi: i video andati meglio e le risposte della chat a cui hai messo 👍. Arrivano dall'iPhone col cavo."
    if di_controllo(nome):
        return "Verifica: servono solo a misurare se il modello nuovo e' migliore. Non vengono mai imparati."
    if nome.startswith("seed-"):
        return "Esempi di partenza, gia' imparati dal modello iniziale. Tornano ogni tanto come ripasso, per non dimenticare."
    return "File aggiunto da te."


def elenco_file(imparati):
    spenti = set(impostazioni()["file_spenti"])
    out = []
    for f in file_dati():
        es, rotte = leggi_file(f)
        conta = {}
        for _, m in es:
            conta[tipo(m)] = conta.get(tipo(m), 0) + 1
        out.append({"nome": f.name, "descrizione": descrizione(f.name), "esempi": len(es), "rotte": rotte,
                    "nuovi": 0 if di_controllo(f.name) else sum(1 for h, _ in es if h not in imparati),
                    "tipi": sorted(conta.items(), key=lambda x: -x[1]), "controllo": di_controllo(f.name),
                    "usato": f.name not in spenti, "tuo": not f.name.startswith("seed-")})
    return sorted(out, key=lambda x: (x["nome"] != MIEI, not x["tuo"], x["controllo"], x["nome"]))


def mostra_esempi(nome, da, quanti, imparati):
    f = next((f for f in file_dati() if f.name == nome), None)   # solo nomi dell'elenco: niente percorsi
    if not f:
        return None
    es, _ = leggi_file(f)
    regole = testo_regole()
    return {"nome": nome, "totale": len(es), "da": da, "regole": regole if nome == MIEI else "", "esempi": [
        {"n": da + i + 1, "tipo": tipo(m), "imparato": h in imparati, "messaggi": m}
        for i, (h, m) in enumerate(es[da:da + quanti])]}
