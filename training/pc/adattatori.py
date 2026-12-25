"""Gli adattatori sul Mac: quello di adesso, quello di prima (per tornare indietro) e il passaggio dall'uno all'altro.

~/CanaliAI-PC/modelli/adattatori/
  attuale.json          {"nome": ..., "precedente": ... | null}   scritto in un colpo solo
  <nome>/               formato PEFT: da qui riparte il prossimo addestramento
  <nome>/imparati.json  impronte degli esempi già imparati
  <nome>/mlx/           lo stesso adattatore nel formato dell'iPhone (31 MB): questa cartella si copia nell'app
"""
import functools, json, re, shutil, threading, time
from pathlib import Path

import converti_adattatore
import dati
from comune import ADATTATORI, HERE, HOME, leggi_json, log, scrivi_json

INIZIALE = HERE.parent / "modello-iniziale"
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


def iniziale():
    """Dati del modello iniziale: è lo stesso che sta già dentro l'app (AdattatoreIncluso), quindi non si invia."""
    info = json.loads((INIZIALE / "info.json").read_text())
    versione = time.strftime("%Y%m%d-%H%M%S", time.strptime(info["date"], "%Y-%m-%d %H:%M"))
    return nuovo_nome(versione), {"iniziale": True, "esempi": info["examples"], "valid_loss": info["valid_loss"],
                                  "data": info["date"]}, info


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
    scheda = converti_adattatore.converti(tmp, tmp / "mlx", nome, nome[len("canaliai-"):])
    scrivi_json(tmp / "mlx" / "canaliai.json", dict(scheda, **{k: v for k, v in meta.items() if v is not None}))
    scrivi_json(tmp / "imparati.json", sorted(imparati))
    shutil.rmtree(ADATTATORI / nome, ignore_errors=True)
    tmp.rename(ADATTATORI / nome)
    scrivi_json(PUNTATORE, {"nome": nome, "precedente": precedente})
    pulisci()
    return attuale()


@uno_alla_volta
def attuale():
    """{"nome", "precedente", "cartella", "mlx", "info"}; la prima volta (o se manca) crea quello iniziale: pochi secondi."""
    p = leggi_json(PUNTATORE, {}) or {}
    nome = next((n for n in (p.get("nome"), p.get("precedente")) if _completo(n)), None)
    if nome:
        info = leggi_json(ADATTATORI / nome / "mlx" / "canaliai.json", {})
        prec = p.get("precedente")
        primo = iniziale()[0]
        if not (info.get("iniziale") and nome != primo):   # iniziale più nuovo arrivato con un aggiornamento: si usa quello
            return {"nome": nome, "precedente": prec if prec != nome and _completo(prec) else None, "info": info,
                    "cartella": ADATTATORI / nome, "mlx": ADATTATORI / nome / "mlx"}
    nome, meta, info = iniziale()
    log(f"preparo il modello iniziale ({nome})")
    return _copia(INIZIALE / "adapter", nome, meta, dati.impronte_iniziali(info), None)


def imparati(nome=None):
    return set(leggi_json(ADATTATORI / (nome or attuale()["nome"]) / "imparati.json", []))


def migliore(nome=None):
    """La loss più bassa raggiunta nella storia di questo adattatore (nome=None: quello iniziale). È il termine di
    paragone per accettarne uno nuovo; confrontare solo con l'ultimo lascerebbe scendere la qualità un po' alla volta."""
    primo = iniziale()[1]["valid_loss"]
    i = leggi_json(ADATTATORI / nome / "mlx" / "canaliai.json", {}) if nome else {}
    return min(x for x in (i.get("migliore"), i.get("valid_loss"), primo) if x is not None)


@uno_alla_volta
def promuovi(src, nuove, esito, base_nome, zero=False):
    """L'adattatore appena addestrato diventa quello attuale; quello di adesso resta per tornare indietro.
    zero: era ripartito dal modello iniziale, quindi conosce solo quegli esempi più i nuovi."""
    _, prima, info = iniziale()
    noti = dati.impronte_iniziali(info)
    if not zero:
        prima, noti = leggi_json(ADATTATORI / base_nome / "mlx" / "canaliai.json", {}), imparati(base_nome)
    dopo = esito.get("loss_dopo")
    meta = {"migliore": min(x for x in (migliore(None if zero else base_nome), dopo) if x is not None),
            "iniziale": False, "esempi": (prima.get("esempi") or 0) + len(nuove), "nuovi": len(nuove),
            "valid_loss": dopo, "data": time.strftime("%Y-%m-%d %H:%M"), "partenza": iniziale()[0] if zero else base_nome}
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
    meta.update(iniziale=False, migliore=migliore(vecchio), data=time.strftime("%Y-%m-%d %H:%M"), ripristino=vecchio)
    return _copia(ADATTATORI / vecchio, nuovo_nome(), meta, imparati(vecchio) | imparati(a["nome"]), a["nome"])


def pulisci():
    """Restano solo l'attuale e il precedente."""
    p = leggi_json(PUNTATORE, {})
    for d in ADATTATORI.iterdir():
        if d.is_dir() and d.name.lstrip(".").startswith("canaliai-") and d.name not in (p.get("nome"), p.get("precedente")):
            shutil.rmtree(d, ignore_errors=True)


def pulisci_versione_vecchia():
    """Toglie i file da gigabyte della versione 1: erano ricavati dal modello iniziale, che c'è ancora.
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
