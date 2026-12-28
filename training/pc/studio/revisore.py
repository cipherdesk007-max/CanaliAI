"""Il revisore: la seconda AI, sul Mac. Legge la scheda di un video (frasi e che cosa si vede in ogni figura) e segnala solo i problemi grossi,
con una correzione proposta. Non cambia niente: decide l'app. Le figure arrivano descritte a parole: guardarle davvero su un processore del
2017 terrebbe fermo il Mac per minuti.
"""
import json, re

MASSIMI = 2                    # problemi per scheda: con la forza di questo Mac di piu' non si finiscono in tempo
VOLTE = 2.0                    # quanto dura una rilettura rispetto alla domanda di prova di testo.py: circa il doppio fra lettura e scrittura
TIPI = {"contraddizione": "due frasi, o frase e figura, dicono cose opposte", "figura": "la figura fa vedere un'altra cosa",
        "senza_senso": "la frase non si capisce o e' a meta'", "fuori_tema": "la frase non risponde alla domanda"}
ISTRUZIONI = ("Sei il revisore di brevi video che spiegano una cosa. Leggi la scheda e segnala solo errori gravi che chi guarda noterebbe subito. "
              "Non segnalare gusti, stile, punteggiatura, dettagli mancanti o cose di cui non sei sicuro. Quasi sempre la scheda va bene: allora problemi e' una lista vuota.\n"
              "Tipi: " + "; ".join(f"{k} = {v}" for k, v in TIPI.items()) + ".\n"
              f"Al massimo {MASSIMI} problemi, i piu' gravi. dove = il codice della frase o della figura. problema = una riga. "
              "correzione = la frase riscritta, lunga come prima e senza numeri o fatti nuovi; per una figura, che cosa si dovrebbe vedere.")


def _schema(r):
    dove = [x for f in r["frasi"] for x in (f["id"], *(m["id"] for m in f["figure"]))]
    riga = {"dove": {"type": "string", "enum": dove}, "tipo": {"type": "string", "enum": list(TIPI)}, "problema": {"type": "string", "maxLength": 140}, "correzione": {"type": "string", "maxLength": 200}}
    return {"type": "object", "properties": {"problemi": {"type": "array", "maxItems": MASSIMI, "items": {"type": "object", "properties": riga, "required": list(riga), "additionalProperties": False}}},
            "required": ["problemi"], "additionalProperties": False}


def domanda(r):
    """La scheda come domanda per Testi.chiedi."""
    righe = [f"DOMANDA DEL VIDEO: {r['domanda']}"]
    for f in r["frasi"]:
        righe.append(f"{f['id']}: {f['testo']}")
        righe += [f"   {m['id']} si vede: {m['mostra']}" for m in f["figure"]]
    return {"system": ISTRUZIONI, "prompt": "\n".join(righe), "massimo": 280, "temperatura": 0.0, "schema": _schema(r)}


def _numeri(s):
    return set(re.findall(r"\d+(?:[.,]\d+)*", s))


def problemi(risposta, r):
    """La risposta ripulita. Alza ValueError se non e' leggibile: l'app va avanti da sola."""
    o = json.loads(risposta)
    voci = o["problemi"] if isinstance(o, dict) and isinstance(o.get("problemi"), list) else None
    if voci is None:
        raise ValueError("risposta del revisore senza problemi")
    frasi = {f["id"]: f["testo"] for f in r["frasi"]}
    figure = {m["id"]: m["mostra"] for f in r["frasi"] for m in f["figure"]}
    noti, out, visti = _numeri(r["domanda"] + " " + " ".join(frasi.values())), [], set()
    for v in voci:
        if not isinstance(v, dict) or v.get("tipo") not in TIPI or v.get("dove") not in frasi | figure or v["dove"] in visti:
            continue
        perche, meglio = (" ".join(str(v.get(k) or "").split())[:200] for k in ("problema", "correzione"))
        prima = frasi.get(v["dove"], figure.get(v["dove"]))
        if not perche:
            continue
        if v["dove"] in frasi and (_numeri(meglio) - noti or len(meglio) > 1.6 * len(prima) + 20):      # un modello piccolo inventa volentieri un numero
            meglio = ""
        if meglio.casefold() == prima.casefold():                     # propone quello che c'e' gia': non era un problema
            continue
        visti.add(v["dove"])
        out.append({"dove": v["dove"], "tipo": v["tipo"], "problema": perche} | ({"correzione": meglio} if meglio else {}))
    return out[:MASSIMI]
