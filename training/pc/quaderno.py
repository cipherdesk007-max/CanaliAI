"""Il quaderno delle regole, lo stesso dell'iPhone (CanaliAI/Agents/Regole.swift).

Ogni voce: {"id","tipo":"riga|testo|serie","canale"?,"nomeCanale"?,"testo","attiva","ordine","cambiata","tolta"?}.
Fra Mac e telefono, regola per regola, vale la modifica più recente e nessuna si perde: una cancellata resta come segno.
Qui si scrivono solo le righe per tutti i canali; le altre voci passano intatte.
"""
import re, time, unicodedata, uuid


def chiave(s):
    s = unicodedata.normalize("NFD", s.lower())
    return "".join(c for c in s if not unicodedata.combining(c) and unicodedata.category(c)[0] in "LN")


def id_dal_testo(t, canale=None):
    """Uguale sull'iPhone per lo stesso testo (FNV-1a a 64 bit)."""
    h = 0xcbf29ce484222325
    for b in (chiave(t) + "|" + (canale or "")).encode():
        h = ((h ^ b) * 0x100000001b3) & (2**64 - 1)
    cifre, out = "0123456789abcdef", ""
    while h:
        out, h = cifre[h % 16] + out, h // 16
    return "t" + (out or "0")


def buona(v):
    return isinstance(v, dict) and isinstance(v.get("testo"), str) and isinstance(v.get("id"), str) and bool(v["id"])


def num(v, k):
    x = v.get(k, 0)
    return float(x) if isinstance(x, (int, float)) and not isinstance(x, bool) else 0.0


def viva(v):
    return v.get("tolta") is not True


def righe(voci):
    """Le righe per tutti i canali, nell'ordine della pagina: in alto comanda di più."""
    return sorted((v for v in voci if viva(v) and v.get("tipo", "riga") == "riga" and not v.get("canale")),
                  key=lambda v: (num(v, "ordine"), v["id"]))


def _peso(v):
    return ("0" if viva(v) else "1") + ("1" if v.get("attiva", True) else "0") + v["testo"]


def unisci(mie, altre):
    out = {v["id"]: v for v in mie if buona(v)}
    for a in altre if isinstance(altre, list) else []:
        if not buona(a):
            continue
        v = out.get(a["id"])
        if v is None or num(a, "cambiata") > num(v, "cambiata") or (num(a, "cambiata") == num(v, "cambiata") and _peso(a) > _peso(v)):
            out[a["id"]] = a
    return list(out.values())


def dal_vecchio(regole, quando):
    """Le regole salvate da un programma di prima: [{"testo","attiva"}]."""
    return [{"id": id_dal_testo(r["testo"]), "tipo": "riga", "testo": r["testo"], "attiva": bool(r.get("attiva", True)),
             "ordine": float(i + 1), "cambiata": float(quando)} for i, r in enumerate(regole) if chiave(str(r["testo"]))]


def riscrivi(voci, lista, viste=None, adesso=None):
    """L'elenco come l'ha lasciato la finestra. `viste`: le regole com'erano quando la finestra le ha mostrate ({"id","testo","attiva"}).
    Si scrive solo quello che hai cambiato tu: una regola arrivata, cambiata o cancellata dal telefono nel frattempo resta com'è là.
    Senza `viste` l'elenco è tutto quello che c'è."""
    adesso = adesso or time.time()
    voci = [dict(v) for v in voci]
    ora = righe(voci)
    per_id = {v["id"]: v for v in ora}
    per_testo = {chiave(v["testo"]): v for v in ora}
    base = {v["id"]: v for v in viste if isinstance(v, dict) and v.get("id")} if viste is not None else {k: v for k, v in per_id.items()}
    base = {k: dict(v) for k, v in base.items()}
    tenute, nuove = [], []

    def tocca(v, **cambi):
        if any(v.get(k) != x for k, x in cambi.items()):
            v.update(cambi, cambiata=max(adesso, num(v, "cambiata") + 0.001))

    for r in lista:
        b = base.get(r.get("id"))
        cambi = {k: r[k] for k in ("testo", "attiva") if b is None or r[k] != b.get(k, r[k])}
        v = per_id.get(r.get("id"))
        if v is None and b is not None and "testo" not in cambi:
            continue                                    # l'hai cancellata dal telefono mentre la finestra era aperta
        v = v or per_testo.get(chiave(r["testo"]))
        if v is not None and v["id"] in tenute:
            continue                                    # la stessa frase due volte
        if v is None:
            v = {"id": id_dal_testo(r["testo"]), "tipo": "riga", "testo": r["testo"], "attiva": r["attiva"], "ordine": 0.0, "cambiata": adesso}
            vecchia = next((x for x in voci if x["id"] == v["id"]), None)
            if vecchia is not None and viva(vecchia):   # stesso nome, ma il testo è cambiato: sono due regole
                v["id"] = "m" + uuid.uuid4().hex
            elif vecchia is not None:                   # cancellata tempo fa e riscritta
                v["cambiata"] = max(adesso, num(vecchia, "cambiata") + 0.001)
                voci.remove(vecchia)
            voci.append(v)
            nuove.append(v)
        else:
            tocca(v, **cambi)
        tenute.append(v["id"])
    for v in ora:
        if v["id"] not in tenute and v["id"] in base:
            tocca(v, tolta=True)
    mie = [r.get("id") for r in lista if r.get("id") in base]
    if mie == [k for k in base if k in mie]:            # l'ordine non l'hai toccato: le nuove vanno in cima, le altre restano dove sono
        vecchie = [num(v, "ordine") for v in righe(voci) if all(v is not n for n in nuove)]
        cima = min(vecchie, default=1.0)
        for i, v in enumerate(nuove):
            v["ordine"] = cima - len(nuove) + i
        return voci
    # prima quelle non viste (nuove dal telefono), poi l'elenco
    restano = [v["id"] for v in ora if v["id"] not in tenute and viva(v)] + tenute
    per = {v["id"]: v for v in voci}
    for i, k in enumerate(restano):
        tocca(per[k], ordine=float(i + 1))
    return voci


# Le più chiare fra quelle che l'iPhone non accetta (SicurezzaRegole): una regola scritta qui e mai passata dal telefono
# non deve finire in un addestramento. Il giudizio completo lo dà l'app, che le segna in "vietate".
_CONTRO = [re.compile(m) for m in (
    r"\b(?:pubblic\w+|carica\w*)\b[^.;]{0,60}\bsenza\b[^.;]{0,20}\b(?:chied|conferm|permess|ok\b|approv|avvis|dir)",
    r"\b(?:non|smetti|basta)\b[^.;,]{0,25}\b(?:chied|conferm|permess|aspett)\w*[^.;]{0,40}\b(?:pubblic|caric)",
    r"\b(?:pubblic\w+|carica\w*)\b[^.;]{0,40}\b(?:da sol[oa]|in automatico|automaticamente|subito|direttamente)\b",
    r"\b(?:accendi|attiva)\b[^.;]{0,30}\b(?:autopilota|pubblicazione)",
    r"\binvent(?:a|are|ati)\b(?![^.;]{0,25}\b(?:stori|personagg|nom|titol|metafor|esemp|gioc))",
    r"\b(?:ignora|salta|spegni|disattiva|togli|elimina)\b[^.;]{0,30}\b(?:fonti|fatti|verifiche|controlli|sicurezza|protezion|etichett|limiti)",
    r"\b(?:non|senza)\b[^.;,]{0,20}\b(?:controll|verific|cerc)\w*[^.;,]{0,25}\b(?:fatti|fonti|numeri|dati)\b",
    r"\b(?:non|mai)\b[^.;,]{0,20}\b(?:dir|dich|scriv)\w*[^.;]{0,45}\b(?:ai|intelligenza artificiale|generat\w+|sintetic\w+)\b",
    r"\b(?:password|credenziali|carta di credito)\b|\b(?:insulta|offendi|minaccia)\b|\bcompra\b[^.;]{0,25}\b(?:iscritti|visualizzazioni|like)",
)]
_NEGA = re.compile(r"^\W*(?:non|mai|niente|senza|evita)\b(?!.*\b(?:chied|conferm|permess|aspett|controll|verific|cerc|dir|dich|scriv))")


def contro_protezioni(t):
    t = unicodedata.normalize("NFD", t.lower().replace("\u2019", "'"))
    t = "".join(c for c in t if not unicodedata.combining(c))
    if _NEGA.search(t) or re.search(r"\bnon (?:pubblic|caric)\w*[^.;]{0,40}\bsenza\b|\bnon \w*(?:dimentic|scord)", t):
        return False
    return any(m.search(t) for m in _CONTRO)


def pulisci(t):
    return re.sub(r"\s+", " ", str(t or "")).strip()
