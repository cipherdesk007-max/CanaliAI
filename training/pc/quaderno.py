"""Il quaderno delle regole, lo stesso dell'iPhone (CanaliAI/Agents/Regole.swift).

Ogni voce: {"id","tipo":"riga|testo|serie","canale"?,"nomeCanale"?,"testo","attiva","ordine","cambiata","tolta"?}.
Fra Mac e telefono, regola per regola, vale la modifica più recente e nessuna si perde: una cancellata resta come segno.
Qui si scrivono solo le righe per tutti i canali; le altre voci passano intatte.
"""
import re, time, unicodedata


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
    """L'elenco come l'ha lasciato la finestra. `viste`: gli id che la finestra mostrava. Una regola arrivata dal telefono
    nel frattempo non c'era, quindi non si cancella; senza `viste` l'elenco è tutto quello che c'è."""
    adesso = adesso or time.time()
    voci = [dict(v) for v in voci]
    ora = righe(voci)
    per_id = {v["id"]: v for v in ora}
    per_testo = {chiave(v["testo"]): v for v in ora}
    tenute = []

    def tocca(v, **cambi):
        if any(v.get(k) != x for k, x in cambi.items()):
            v.update(cambi, cambiata=max(adesso, num(v, "cambiata") + 0.001))

    for r in lista:
        v = per_id.get(r.get("id")) or per_testo.get(chiave(r["testo"]))
        if v is not None and v["id"] in tenute:
            continue                                    # la stessa frase due volte
        if v is None:
            v = {"id": id_dal_testo(r["testo"]), "tipo": "riga", "testo": r["testo"], "attiva": r["attiva"], "ordine": 0.0, "cambiata": adesso}
            vecchia = next((x for x in voci if x["id"] == v["id"]), None)
            if vecchia is not None:                     # cancellata tempo fa e riscritta
                v["cambiata"] = max(adesso, num(vecchia, "cambiata") + 0.001)
                voci.remove(vecchia)
            voci.append(v)
        else:
            tocca(v, testo=r["testo"], attiva=r["attiva"])
        tenute.append(v["id"])
    mostrate = set(per_id) if viste is None else set(viste)
    for v in ora:
        if v["id"] not in tenute and v["id"] in mostrate:
            tocca(v, tolta=True)
    # l'ordine si tocca solo se è cambiato: prima quelle non viste (nuove dal telefono), poi l'elenco
    restano = [v["id"] for v in ora if v["id"] not in tenute and viva(v)] + tenute
    if [v["id"] for v in righe(voci)] != restano:
        per = {v["id"]: v for v in voci}
        for i, k in enumerate(restano):
            tocca(per[k], ordine=float(i + 1))
    return voci


def pulisci(t):
    return re.sub(r"\s+", " ", str(t or "")).strip()
