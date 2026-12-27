"""Gli adattatori sul Mac: quello di adesso, quello di prima (per tornare indietro) e il passaggio dall'uno all'altro.

~/CanaliAI-PC/modelli/adattatori/
  attuale.json          {"nome": ..., "precedente": ... | null}   scritto in un colpo solo
  <nome>/               formato PEFT: da qui riparte il prossimo addestramento
  <nome>/imparati.json  impronte degli esempi già imparati
  <nome>/mlx/           lo stesso adattatore nel formato dell'iPhone (31 MB): questa cartella si copia nell'app
Di serie non ce n'è nessuno: il primo nasce vuoto e impara solo dagli esempi dell'utente ("origine": "utente" nella sua scheda).
"""
import functools, re, shutil, threading, time
from pathlib import Path

import converti_adattatore
from comune import ADATTATORI, BASE, ESAME, HOME, LAVORO, PACCHETTO, RISULTATI, leggi_json, log, scrivi_json

PUNTATORE = ADATTATORI / "attuale.json"
PEFT = ("adapter_config.json", "adapter_model.safetensors")
NOME = re.compile(r"^canaliai-\d{8}-\d{6}$")


_blocco = threading.RLock()     # telefono, lavori e finestra usano gli adattatori insieme


def uno_alla_volta(f):
    @functools.wraps(f)
    def g(*a, **k):
        with _blocco:
            return f(*a, **k)
    return g


def nuovo_nome(quando=None):
    return "canaliai-" + (quando or time.strftime("%Y%m%d-%H%M%S"))


def _completo(nome):
    d = ADATTATORI / str(nome)
    return bool(nome) and all((d / f).exists() for f in (*PEFT, "mlx/adapters.safetensors", "mlx/canaliai.json"))


def _copia(src, nome, meta, imparati, precedente):
    """Crea <nome>/ completo e solo alla fine lo fa diventare quello attuale."""
    tmp = ADATTATORI / f".{nome}"
    shutil.rmtree(tmp, ignore_errors=True)
    tmp.mkdir(parents=True)
    for f in PEFT:
        shutil.copy(Path(src) / f, tmp / f)
    scheda = converti_adattatore.converti(tmp, tmp / "mlx", nome, nome[len("canaliai-"):], base=BASE)
    scrivi_json(tmp / "mlx" / "canaliai.json", dict(scheda, **{k: v for k, v in meta.items() if v is not None}))
    scrivi_json(tmp / "imparati.json", sorted(imparati))
    shutil.rmtree(ADATTATORI / nome, ignore_errors=True)
    tmp.rename(ADATTATORI / nome)
    scrivi_json(PUNTATORE, {"nome": nome, "precedente": precedente})
    pulisci()
    return attuale()


def _mio(nome):
    """Imparato solo da esempi dell'utente? Quelli fatti fino alla 3.0 partivano da un modello addestrato su esempi non suoi."""
    return _completo(nome) and (leggi_json(ADATTATORI / nome / "mlx" / "canaliai.json", {}) or {}).get("origine") == "utente"


@uno_alla_volta
def attuale():
    """{"nome", "precedente", "cartella", "mlx", "info"}. nome None: ancora nessuno, l'iPhone usa il modello base."""
    p = leggi_json(PUNTATORE, {}) or {}
    nome = next((n for n in (p.get("nome"), p.get("precedente")) if n and _mio(n)), None)
    if not nome:
        return {"nome": None, "precedente": None, "info": {}, "cartella": None, "mlx": None}
    prec = p.get("precedente")
    return {"nome": nome, "precedente": prec if prec and prec != nome and _mio(prec) else None,
            "info": leggi_json(ADATTATORI / nome / "mlx" / "canaliai.json", {}), "cartella": ADATTATORI / nome, "mlx": ADATTATORI / nome / "mlx"}


def imparati(nome=None):
    nome = nome or attuale()["nome"]
    return set(leggi_json(ADATTATORI / nome / "imparati.json", [])) if nome else set()


def migliore(nome):
    """La loss più bassa raggiunta nella storia di questo adattatore, o None. È il termine di paragone per accettarne uno
    nuovo; confrontare solo con l'ultimo lascerebbe scendere la qualità un po' alla volta."""
    i = leggi_json(ADATTATORI / nome / "mlx" / "canaliai.json", {}) if nome else {}
    return min((x for x in (i.get("migliore"), i.get("valid_loss")) if x is not None), default=None)


@uno_alla_volta
def promuovi(src, nuove, esito, base_nome, zero=False):
    """L'adattatore appena addestrato diventa quello attuale; quello di adesso (base_nome, None = nessuno) resta per tornare indietro.
    zero: era ripartito da vuoto, quindi conosce solo questi esempi."""
    prima, noti, meglio = {}, set(), None
    if base_nome and not zero:
        prima, noti, meglio = leggi_json(ADATTATORI / base_nome / "mlx" / "canaliai.json", {}), imparati(base_nome), migliore(base_nome)
    dopo = esito.get("loss_dopo")
    meta = {"origine": "utente", "migliore": min((x for x in (meglio, dopo) if x is not None), default=None),
            "esempi": (prima.get("esempi") or 0) + len(nuove), "nuovi": len(nuove),
            "valid_loss": dopo, "data": time.strftime("%Y-%m-%d %H:%M"), "partenza": None if zero else base_nome}
    return _copia(src, nuovo_nome(), meta, noti | set(nuove), base_nome)


@uno_alla_volta
def torna_indietro():
    """Rimette quello di prima, con un nome nuovo: l'iPhone usa sempre il più recente.
    Gli esempi restano segnati come imparati, altrimenti il Mac li riaddestrerebbe subito."""
    a = attuale()
    if not a["precedente"]:
        return None
    vecchio = a["precedente"]
    info = leggi_json(ADATTATORI / vecchio / "mlx" / "canaliai.json", {})
    meta = {k: info.get(k) for k in ("esempi", "valid_loss")}
    # il migliore è quello della SUA storia: il modello appena tolto non piaceva, il suo voto non deve contare
    meta.update(origine="utente", migliore=migliore(vecchio), data=time.strftime("%Y-%m-%d %H:%M"), ripristino=vecchio)
    return _copia(ADATTATORI / vecchio, nuovo_nome(), meta, imparati(vecchio) | imparati(a["nome"]), a["nome"])


def pulisci():
    """Restano solo l'attuale e il precedente."""
    p = leggi_json(PUNTATORE, {})
    for d in ADATTATORI.iterdir():
        if d.is_dir() and d.name.lstrip(".").startswith("canaliai-") and d.name not in (p.get("nome"), p.get("precedente")):
            shutil.rmtree(d, ignore_errors=True)


def _peso(d):
    return sum(f.stat().st_size for f in d.rglob("*") if f.is_file()) if d.is_dir() else d.stat().st_size


@uno_alla_volta
def vecchi():
    """Quello che resta del modello di partenza della 3.0: gli adattatori ricavati da lui, un addestramento a metà che lo continua,
    l'esame e lo zip che lo riguardano. Non ci sono file dell'utente: i suoi esempi stanno in dati/."""
    miei = [d for d in ADATTATORI.iterdir() if d.is_dir() and NOME.match(d.name.lstrip("."))] if ADATTATORI.exists() else []
    via = [d for d in miei if (leggi_json(d / "mlx" / "canaliai.json") or {"origine": "utente"}).get("origine") != "utente"]   # senza scheda: una copia a metà
    lavoro = leggi_json(LAVORO / "lavoro.json")
    if lavoro and lavoro.get("origine") != "utente":
        via.append(LAVORO)
    if via:
        via += [f for f in (ESAME, RISULTATI / "storico.json", PACCHETTO) if f.exists()]
    return via


@uno_alla_volta
def togli_vecchi():
    """Toglie quello che elenca vecchi(). Ritorna i byte liberati."""
    byte = 0
    for d in vecchi():
        byte += _peso(d)
        shutil.rmtree(d, ignore_errors=True) if d.is_dir() else d.unlink()
    if PUNTATORE.exists() and not attuale()["nome"]:
        PUNTATORE.unlink()
    return byte


def pulisci_versione_vecchia():
    """Toglie i file da gigabyte della versione 1, ricavati dal modello di partenza di allora.
    Un modello addestrato dall'utente con la versione 1 non si tocca."""
    m = HOME / "modelli"
    vecchie = [m / "canaliai-nuovo", m / "canaliai-mlx-nuovo", HOME / "dati-nuovi"]
    meta = leggi_json(m / "canaliai" / "merged" / "canaliai.json")
    if not (m / "canaliai").exists() or (meta or {}).get("start") == "modello-iniziale":
        vecchie += [m / "canaliai", m / "canaliai-mlx"]
    liberati = 0
    for d in vecchie:
        if d.exists():
            liberati += sum(f.stat().st_size for f in d.rglob("*") if f.is_file())
            shutil.rmtree(d, ignore_errors=True)
    if liberati:
        log(f"tolti i modelli intermedi della versione vecchia: liberati {liberati / 1e9:.1f} GB")
