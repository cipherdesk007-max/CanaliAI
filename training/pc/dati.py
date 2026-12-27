"""Esempi di addestramento e regole dell'utente.

Un esempio = una riga JSON {"messages": [system, user, assistant]} nei file ~/CanaliAI-PC/dati/*.jsonl:
  canaliai-training.jsonl   i tuoi: arrivano dall'iPhone col cavo
  controllo-valid.jsonl     alcuni dei tuoi, messi da parte al primo addestramento: servono solo a misurare, non si imparano mai
  altri *.jsonl             aggiunti a mano
Il programma non porta esempi suoi: si impara solo da questi.
~/CanaliAI-PC/regole.json: {"v":2, "voci":[...] (quaderno.py), "regole":[{"id","testo","attiva"}], "vietate":[...], "file_spenti":["nome.jsonl"]}
"""
import hashlib, json, random, threading, time

import quaderno
from comune import DATI, HOME, leggi_json, scrivi, scrivi_json

MIEI = "canaliai-training.jsonl"
CONTROLLO = "controllo-valid.jsonl"
SEMI_VECCHI = ("seed-train.jsonl", "seed-valid.jsonl", "seed-claude-train.jsonl", "seed-claude-valid.jsonl")   # li copiava il programma fino alla 3.0
REGOLE = HOME / "regole.json"
MASSIMO_PER_GIRO = 60
MINIMO = 30                 # esempi per cominciare: con meno il modello li imparerebbe a memoria. Scelta prudente, non misurata
MAX_REGOLE, MAX_LUNGHEZZA = 40, 600         # la lunghezza come sull'iPhone
_quaderno = threading.Lock()
INTESTAZIONE = "REGOLE DELL'UTENTE (valgono più delle altre):"
IDEE = ["Niente luci al neon: colori naturali e realistici.", "Frasi ancora più corte: massimo 15 parole.",
        "Non iniziare mai con \"Lo sapevi che\".", "Dai del tu a chi guarda.", "Almeno un numero concreto in ogni video."]

TIPI = [("sceneggiatore", "copioni"), ("regista", "regie"), ("stratega", "idee"), ("critico", "critiche"),
        ("che spiegano le cose bene", "scalette"), ("divulgativi. Scrivi", "capitoli"), ("assistente dell'app", "chat"), ("sei l'AI dell'app", "chat"),
        ("crescita di canali", "marchio del canale"), ("analista", "analisi")]


def compatto(obj):
    return json.dumps(obj, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def impronta(msgs):
    """Uguale anche se cambia la formattazione della riga: un esempio già imparato non torna mai "nuovo"."""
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
    """([(impronta, messaggi)], righe rotte), riletto solo se il file è cambiato."""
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


def togli_semi():
    """Gli esempi di partenza che il programma copiava qui fino alla 3.0: non erano dell'utente. Ritorna quanti file ha tolto."""
    DATI.mkdir(parents=True, exist_ok=True)
    via = [DATI / n for n in SEMI_VECCHI if (DATI / n).exists()]
    for f in via:
        f.unlink()
    with _quaderno:
        spenti = impostazioni()["file_spenti"]
        if set(spenti) & set(SEMI_VECCHI):
            _salva(file_spenti=[n for n in spenti if n not in SEMI_VECCHI])
    return len(via)


# ---------------------------------------------------------------- regole e scelte dell'utente

def _voci(s):
    """Tutto il quaderno. Un file di prima ha solo "regole": diventano voci con l'ora del file."""
    if isinstance(s.get("voci"), list):
        return [v for v in s["voci"] if quaderno.buona(v)]
    vecchie = [r for r in s.get("regole", []) if isinstance(r, dict) and r.get("testo")]
    return quaderno.dal_vecchio(vecchie, REGOLE.stat().st_mtime if REGOLE.exists() else 0)


def _vietate(voci, dal_telefono):
    """Quelle segnate dall'iPhone, più le chiare che non sono ancora passate di là."""
    accese = {quaderno.chiave(v["testo"]): v["testo"] for v in quaderno.righe(voci) if v.get("attiva", True)}
    dette = [str(x) for x in dal_telefono if quaderno.chiave(str(x)) in accese] if isinstance(dal_telefono, list) else []
    return dette + [t for k, t in accese.items() if quaderno.contro_protezioni(t) and k not in {quaderno.chiave(x) for x in dette}]


def impostazioni():
    s = leggi_json(REGOLE, {})
    s = s if isinstance(s, dict) else {}
    voci = _voci(s)
    return {"v": 2, "regole": [{"id": v["id"], "testo": v["testo"], "attiva": bool(v.get("attiva", True))} for v in quaderno.righe(voci)],
            "voci": voci, "vietate": _vietate(voci, s.get("vietate")), "file_spenti": [str(x) for x in s.get("file_spenti", [])]}


def _salva(**cambi):
    s = dict(impostazioni(), **cambi)
    s["regole"] = [{"id": v["id"], "testo": v["testo"], "attiva": bool(v.get("attiva", True))} for v in quaderno.righe(s["voci"])]
    scrivi_json(REGOLE, s)


def salva_regole(regole, viste=None):
    """Controlla e salva quello che ha scritto la finestra. Ritorna un messaggio d'errore oppure None."""
    pulite = []
    for r in regole if isinstance(regole, list) else []:
        r = r if isinstance(r, dict) else {}
        t = quaderno.pulisci(r.get("testo", ""))
        if not quaderno.chiave(t):
            continue
        if len(t) > MAX_LUNGHEZZA:
            return f"Regola troppo lunga ({len(t)} caratteri, massimo {MAX_LUNGHEZZA}): dividila in due."
        pulite.append({"id": r.get("id"), "testo": t, "attiva": bool(r.get("attiva", True))})
    with _quaderno:
        prima = len(impostazioni()["regole"])
        # quelle arrivate dal telefono non si rifiutano: il limite vale solo se qui ne aggiungi altre
        if len(pulite) > MAX_REGOLE and len(pulite) > prima:
            return f"Troppe regole ({len(pulite)}, massimo {MAX_REGOLE}): il modello dell'iPhone è piccolo e ne segue meglio poche."
        _salva(voci=quaderno.riscrivi(impostazioni()["voci"], pulite, viste if isinstance(viste, list) else None))
    return None


def unisci_iphone(testo):
    """Prende le novità dal file delle regole dell'iPhone. Un file illeggibile o di un'app vecchia non cambia niente."""
    try:
        d = json.loads(testo)
    except (TypeError, ValueError):
        return False
    if not isinstance(d, dict) or not isinstance(d.get("voci"), list):
        return False
    with _quaderno:
        s = impostazioni()
        voci = quaderno.unisci(s["voci"], d["voci"])
        vietate = _vietate(voci, d["vietate"] if isinstance(d.get("vietate"), list) else s["vietate"])
        if voci == s["voci"] and vietate == s["vietate"]:
            return False
        _salva(voci=voci, vietate=vietate)
        return True


def usa_file(nome, si):
    with _quaderno:
        spenti = set(impostazioni()["file_spenti"]) - {nome}
        _salva(file_spenti=sorted(spenti if si else spenti | {nome}))


def _accese(s):
    # quelle contro le protezioni le riconosce l'app e le segna: restano scritte ma non si imparano
    return [x["testo"] for x in s["regole"] if x["attiva"] and quaderno.chiave(x["testo"]) not in {quaderno.chiave(v) for v in s["vietate"]}]


def testo_regole(s=None):
    """Il blocco aggiunto in fondo alle istruzioni degli agenti, identico sul Mac e sull'iPhone ("" = nessuna)."""
    r = _accese(s or impostazioni())
    return INTESTAZIONE + "\n" + "\n".join("- " + x for x in r) if r else ""


def file_regole_iphone():
    """Contenuto di Documents/canaliai-regole.json sull'iPhone: "testo" e "regole" per l'app di prima, "voci" è tutto il quaderno."""
    s = impostazioni()
    return {"v": 2, "testo": testo_regole(s), "regole": _accese(s), "vietate": s["vietate"], "voci": s["voci"]}


def per_l_iphone(la):
    """Cosa scrivere sull'iPhone, o None se ha già le stesse regole. `la`: il file che c'è adesso (bytes) o None."""
    nostro = file_regole_iphone()
    try:
        d = json.loads(la) if la else {}
    except ValueError:
        d = {}
    d = d if isinstance(d, dict) else {}
    per_id = lambda l: sorted((v for v in l if quaderno.buona(v)), key=lambda v: v["id"]) if isinstance(l, list) else []
    if per_id(d.get("voci")) == per_id(nostro["voci"]):
        return None
    return nostro


def con_regole(msgs):
    """Aggiunge le regole alle istruzioni di un esempio TUO. Se le aveva già (scritte dall'app) resta com'e'."""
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
    """Esempi dei file accesi che il modello non ha ancora imparato, senza doppioni e senza quelli di controllo."""
    out, visti = [], set(imparati) | {h for h, _ in _controllo()}
    for f in attivi():
        for h, m in leggi_file(f)[0]:
            if h not in visti:
                visti.add(h)
                out.append((h, m))
    return out[:massimo]


def ripasso(imparati, quanti, seme):
    """Alcuni esempi già imparati: insieme ai nuovi, così il modello non dimentica."""
    vecchi = {h: m for f in attivi() for h, m in leggi_file(f)[0] if h in imparati}
    chiavi = sorted(vecchi)
    return [(h, vecchi[h]) for h in random.Random(seme).sample(chiavi, min(quanti, len(chiavi)))]


def _controllo():
    f = DATI / CONTROLLO
    return leggi_file(f)[0] if f.exists() else []


def controllo():
    """Esempi fissi per misurare il modello, sempre gli stessi e senza regole: le loss si confrontano nel tempo."""
    return [m for _, m in _controllo()]


def tutti():
    """Quanti esempi tuoi ci sono in tutto, compresi quelli di controllo."""
    return len(nuovi(())) + len(_controllo())


def mancano():
    """Quanti esempi servono ancora per il primo addestramento."""
    return max(0, MINIMO - tutti())


def metti_da_parte():
    """Al primo addestramento: uno su sei dei tuoi esempi, da 5 a 10, resta fuori per sempre e serve a misurare."""
    if _controllo():
        return
    es = sorted(nuovi(()), key=lambda x: x[0])
    if len(es) < 10:      # "da zero" con quasi tutti i file spenti: meglio impararli che misurarli
        return
    scelti = random.Random("controllo").sample(es, min(10, max(5, len(es) // 6)))
    scrivi(DATI / CONTROLLO, "".join(compatto({"messages": m}) + "\n" for _, m in scelti))


def componi(imparati, vuoto=False):
    """Prepara un giro: (impronte nuove, esempi in ordine, quanti di ripasso). vuoto: si parte da un adattatore nuovo."""
    n = nuovi(imparati, MASSIMO_PER_GIRO)
    if not n:
        return [], [], 0
    seme = "".join(h for h, _ in n)
    r = ripasso(imparati, max(8, min(2 * len(n), 24)), seme)
    dado = random.Random(seme)

    def mio(m):
        return con_regole(m)
    # pochi esempi nuovi, o adattatore che non sa ancora niente: due passate; il ripasso una volta sola, metà per passata
    giri = [n + r[::2], n + r[1::2]] if vuoto or len(n) <= 20 else [n + r]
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
    return {"shots": [{"style": s.get("style"), "subtitle": s.get("subtitle", ""),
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
    if nome == CONTROLLO:
        return "Messi da parte dai tuoi esempi: servono solo a misurare se il modello nuovo è migliore. Non vengono mai imparati."
    if di_controllo(nome):
        return "Verifica: servono solo a misurare se il modello nuovo è migliore. Non vengono mai imparati."
    return "File aggiunto da te."


def elenco_file(imparati):
    spenti, fermi = set(impostazioni()["file_spenti"]), {h for h, _ in _controllo()}
    out = []
    for f in file_dati():
        es, rotte = leggi_file(f)
        conta = {}
        for _, m in es:
            conta[tipo(m)] = conta.get(tipo(m), 0) + 1
        out.append({"nome": f.name, "descrizione": descrizione(f.name), "esempi": len(es), "rotte": rotte,
                    "nuovi": 0 if di_controllo(f.name) else sum(1 for h, _ in es if h not in imparati and h not in fermi),
                    "tipi": sorted(conta.items(), key=lambda x: -x[1]), "controllo": di_controllo(f.name),
                    "usato": f.name not in spenti})
    return sorted(out, key=lambda x: (x["nome"] != MIEI, x["controllo"], x["nome"]))


def mostra_esempi(nome, da, quanti, imparati):
    f = next((f for f in file_dati() if f.name == nome), None)   # solo nomi dell'elenco: niente percorsi
    if not f:
        return None
    es, _ = leggi_file(f)
    regole = testo_regole()
    return {"nome": nome, "totale": len(es), "da": da, "regole": regole if nome == MIEI else "", "esempi": [
        {"n": da + i + 1, "tipo": tipo(m), "imparato": h in imparati, "messaggi": m}
        for i, (h, m) in enumerate(es[da:da + quanti])]}
