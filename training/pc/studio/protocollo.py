"""Il formato dei lavori che passano dal cavo (vedi PROTOCOLLO.md; la meta' dell'app e' CanaliAI/Store/MacProtocollo.swift).

Tutto quello che arriva si controlla qui, prima di toccare il disco o Chrome: versione, nomi, misure, numeri. Quello che non e' previsto
viene scartato e `valida` ricostruisce il lavoro con i soli campi noti.
"""
import json, math, re

VERSIONE = 1
RADICE = "lavori-mac"
ID = re.compile(r"^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}\Z")
IMPRONTA = re.compile(r"^[0-9a-f]{64}\Z")
SCENA = {"index.html": 2_000_000, "scene.bundle.js": 20_000_000}     # file della scena e misura massima
MASSIMO = 4_000_000                                                  # byte di lavoro.json
STILI = {"reveal", "turntable", "flythrough", "city", "orbs"}
MOOD = {"energetic", "tense", "calm", "epic", "warm", "mysterious"}
LOOK = {"documentary", "cinematic", "blueprint", "nature", "luxury", "pastel", "synthwave", "neon"}
VOCI = ("F2F5", "F1", "F2", "F3", "F4", "F5", "M1", "M2", "M3", "M4", "M5")
COLORE = re.compile(r"^#[0-9a-fA-F]{6}\Z")


class NonValido(ValueError):
    pass


def serve(ok, cosa):
    if not ok:
        raise NonValido(cosa)


def testo(x, massimo, cosa, vuoto=True):
    serve(isinstance(x, str) and len(x) <= massimo and (vuoto or x.strip()), cosa)
    return x


def numero(x, a, b, cosa):
    serve(isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x) and a <= x <= b, cosa)
    return x


def forse(x, f):
    return None if x is None else f(x)


def _lista(x, n, cosa):
    serve(isinstance(x, list) and len(x) == n, cosa)
    return x


def _dati(d):
    """Numero, percentuale o grafico di una scena: solo i campi previsti."""
    serve(isinstance(d, dict) and d.get("type") in ("number", "percent", "bars", "line", "compare", "list"), "dati della scena")
    out = {"type": d["type"]}
    if d.get("value") is not None:
        out["value"] = numero(d["value"], -1e15, 1e15, "numero")
    for k in ("unit", "label", "prefix"):
        if d.get(k) is not None:
            out[k] = testo(d[k], 200, k)
    if isinstance(d.get("year"), bool):
        out["year"] = d["year"]
    if d.get("items") is not None:
        serve(isinstance(d["items"], list) and len(d["items"]) <= 8, "voci del grafico")
        out["items"] = [testo(x, 200, "voce") if isinstance(x, str) else {"label": testo(x["label"], 200, "voce"), "value": numero(x["value"], -1e15, 1e15, "numero")} for x in d["items"]]
    return out


CAMPIONI = {"zefira", "basalto", "lumen", "ottone", "marea", "felce", "cenere", "notturna"}


def _duello(d):
    """Scena d'azione: solo nomi conosciuti (gli stessi di CanaliAI/Models/Duello.swift)."""
    serve(isinstance(d, dict) and d.get("mode") in ("vs", "azione", "vittoria", "dialogo", "solo", "corsa", "volo") and d.get("a") in CAMPIONI and d.get("b") in CAMPIONI
          and d.get("arena") in ("tempio", "canyon", "tetto", "foresta"), "scena d'azione")
    out = {k: d[k] for k in ("mode", "a", "b", "arena")}
    out.update({k: numero(d.get(k), 0, 1, "energia") for k in ("hpA", "hpB")})
    if d.get("vince") in ("a", "b", "pari"):
        out["vince"] = d["vince"]
    for k in ("na", "nb"):
        if d.get(k) is not None:
            out[k] = testo(d[k], 40, "nome")
    colpi = d.get("beats") or []
    serve(isinstance(colpi, list) and len(colpi) <= 8, "colpi")
    out["beats"] = []
    for c in colpi:
        serve(isinstance(c, dict) and c.get("chi") in ("a", "b") and c.get("mossa") in ("pugno", "montante", "calcio", "giravolta", "picchiata", "energia")
              and c.get("esito") in ("colpo", "parata", "schiva", "ko"), "colpo sconosciuto")
        out["beats"].append({"chi": c["chi"], "mossa": c["mossa"], "esito": c["esito"], "danno": numero(c.get("danno"), 0, 1, "danno"), "forte": c.get("forte") is True})
    return out


def _spec(s):
    serve(isinstance(s, dict) and isinstance(s.get("shots"), list) and 1 <= len(s["shots"]) <= 60, "scene mancanti o troppe")
    p = s.get("palette") or {}
    out = {"seed": int(numero(s.get("seed"), -2**53, 2**53, "seme")), "palette": {k: p[k] for k in ("bg", "a", "b") if COLORE.match(str(p.get(k)))}, "shots": []}
    if s.get("look") in LOOK:
        out["look"] = s["look"]
    if s.get("mood") in MOOD:
        out["mood"] = s["mood"]
    if s.get("variant") is not None:
        out["variant"] = int(numero(s["variant"], 0, 1000, "variante"))
    if isinstance(s.get("brandPalette"), bool):
        out["brandPalette"] = s["brandPalette"]
    if s.get("topic"):
        out["topic"] = testo(s["topic"], 500, "argomento")
    for x in s["shots"]:
        serve(isinstance(x, dict) and x.get("style") in STILI, "stile di scena sconosciuto")
        y = {"style": x["style"], "hero": testo(x.get("hero", ""), 30, "forma")}
        for k, n in (("title", 200), ("subtitle", 200), ("caption", 2000)):
            y[k] = testo(x.get(k, ""), n, f"{k} troppo lungo")
        for k, a, b in (("exposure", 0, 10), ("bloom", 0, 10)):
            if x.get(k) is not None:
                y[k] = numero(x[k], a, b, k)
        for k in ("captionPlate", "titlePlate"):
            if isinstance(x.get(k), bool):
                y[k] = x[k]
        if x.get("object"):
            y["object"] = testo(x["object"], 40, "oggetto")
        if "data" in x:                                 # null = niente numero automatico
            y["data"] = forse(x["data"], _dati)
        if x.get("duel") is not None:
            y["duel"] = _duello(x["duel"])
        if x.get("titlePos") in ("top", "center", "low"):
            y["titlePos"] = x["titlePos"]
        out["shots"].append(y)
    return out


def _audio(a, n):
    serve(isinstance(a, dict), "audio mancante")
    serve(a.get("mood") in MOOD, "atmosfera sconosciuta")
    out = {"lingua": testo(a.get("lingua"), 20, "lingua", False), "musica": a.get("musica") is True, "seme": int(numero(a.get("seme"), -2**53, 2**53, "seme")),
           "look": a.get("look") if a.get("look") in LOOK else None, "mood": a["mood"], "evita": forse(a.get("evita"), lambda x: testo(x, 200, "firma")),
           "voce": a.get("voce") if a.get("voce") in VOCI else VOCI[0], "attacco": numero(a.get("attacco"), 0, 2, "attacco"), "minimo": numero(a.get("minimo"), 0.5, 20, "durata minima")}
    out["stili"] = [testo(x, 30, "stile") for x in _lista(a.get("stili"), n, "stili")]
    out["conTitolo"] = [x is True for x in _lista(a.get("conTitolo"), n, "titoli")]
    cap = a.get("capitoli") or []
    out["capitoli"] = [forse(x, lambda v: int(numero(v, 0, 100, "capitolo"))) for x in _lista(cap, n, "capitoli")] if cap else []
    if a.get("duelli") is not None:
        out["duelli"] = [forse(x, _duello) for x in _lista(a["duelli"], n, "scene d'azione")]
    out["battute"] = []
    for b in _lista(a.get("battute"), n, "battute"):
        serve(isinstance(b, dict) and isinstance(b.get("pezzi"), list) and len(b["pezzi"]) <= 60, "battuta")
        parole, pezzi = int(numero(b.get("parole"), 0, 400, "parole")), []
        for p in b["pezzi"]:
            serve(isinstance(p, dict) and isinstance(p.get("parole"), list) and 1 <= len(p["parole"]) <= 400, "pezzo di battuta")
            t = testo(p.get("testo"), 3000, "testo da leggere", False)
            q = [[int(numero(w[0], 0, max(0, parole - 1), "parola")), int(numero(w[1], 0, len(t) * 2, "posizione"))] for w in p["parole"] if isinstance(w, list) and len(w) == 2]
            serve(len(q) == len(p["parole"]) and all(x[0] < y[0] and x[1] < y[1] for x, y in zip(q, q[1:])), "parole fuori ordine")
            pezzi.append({"testo": t, "parole": q, "segno": forse(p.get("segno"), lambda x: testo(x, 8, "segno"))})
        out["battute"].append({"parole": parole, "ritmo": numero(b.get("ritmo"), 60, 320, "ritmo"), "pezzi": pezzi})
    serve(any(b["pezzi"] for b in out["battute"]), "nessun testo da leggere")
    return out


PUNTO = re.compile(r"^[A-Za-z0-9_.-]{1,20}\Z")         # identificativo di una frase o di una figura


def _revisione(r):
    """La scheda da rileggere: domanda, frasi e che cosa si vede in ogni figura (parole, non immagini)."""
    serve(isinstance(r, dict) and isinstance(r.get("frasi"), list) and 1 <= len(r["frasi"]) <= 40, "frasi mancanti o troppe")
    out, visti = {"domanda": testo(r.get("domanda"), 500, "domanda", False), "secondi": numero(r.get("secondi"), 10, 600, "tempo massimo"), "frasi": []}, set()

    def nome(x):
        serve(isinstance(x, str) and PUNTO.match(x) and x not in visti, "identificativo di frase o figura")
        visti.add(x)
        return x
    for f in r["frasi"]:
        figure = f.get("figure") or []
        serve(isinstance(figure, list) and len(figure) <= 8, "figure di una frase")
        out["frasi"].append({"id": nome(f.get("id")), "testo": testo(f.get("testo"), 600, "frase", False),
                             "figure": [{"id": nome(m.get("id")), "mostra": testo(m.get("mostra"), 200, "figura", False)} for m in figure]})
    return out


def valida(corpo, atteso):
    """bytes di lavoro.json -> lavoro con i soli campi previsti. Alza NonValido con un motivo leggibile."""
    try:
        return _valida(corpo, atteso)
    except (TypeError, AttributeError, KeyError, IndexError, OverflowError) as e:      # un campo del tipo sbagliato
        raise NonValido("lavoro scritto male") from e


def _valida(corpo, atteso):
    serve(len(corpo) <= MASSIMO, "lavoro troppo grande")
    try:
        o = json.loads(corpo)
    except (ValueError, RecursionError) as e:
        raise NonValido("lavoro non leggibile") from e
    serve(isinstance(o, dict), "lavoro non leggibile")
    serve(o.get("v") == VERSIONE, "app e programma del Mac hanno versioni diverse: aggiornali tutti e due")
    serve(ID.match(str(atteso)) and o.get("id") == atteso, "identificativo sbagliato")
    out = {"v": VERSIONE, "id": atteso, "tipo": o.get("tipo"), "creato": numero(o.get("creato"), 0, 1e11, "data")}
    if out["tipo"] == "testo":
        t = o.get("testo") or {}
        out["testo"] = {"system": testo(t.get("system"), 60_000, "istruzioni"), "prompt": testo(t.get("prompt"), 60_000, "domanda", False),
                        "massimo": int(numero(t.get("massimo"), 1, 4096, "lunghezza")), "temperatura": numero(t.get("temperatura"), 0, 2, "temperatura")}
    elif out["tipo"] == "revisione":
        out["revisione"] = _revisione(o.get("revisione"))
    elif out["tipo"] == "video":
        v = o.get("video") or {}
        serve(v.get("formato") in ("vertical", "horizontal"), "formato sconosciuto")
        serve(isinstance(v.get("scena"), str) and IMPRONTA.match(v["scena"]), "scena non indicata")
        spec = _spec(v.get("spec"))
        prog = v.get("progetto") or {}
        out["video"] = {"formato": v["formato"], "scena": v["scena"], "spec": spec, "audio": _audio(v.get("audio"), len(spec["shots"])),
                        "progetto": str(prog.get("id", ""))[:36], "titolo": str(prog.get("youtubeTitle") or prog.get("topic") or "Video")[:200]}
    else:
        raise NonValido("tipo di lavoro sconosciuto")
    return out
