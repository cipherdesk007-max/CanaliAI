"""La ripartenza da zero: succede UNA volta sola, al primo avvio di questa versione. La stessa cosa la fa l'app sull'iPhone.

Si tolgono lavori, video, atti, scene copiate, esempi e modelli imparati, registri vecchi, modelli di testo e voci che non sono piu' quelli giusti.
Restano: accoppiamento con l'iPhone (studio/mac.json; quello di Apple sta nel sistema e non si tocca), impostazioni, regole scritte da te,
velocita' misurata di questo Mac, Python e librerie, e i modelli con l'impronta giusta: non si riscaricano gigabyte per niente.

Regole: si tocca solo quello che e' elencato qui, dentro ~/CanaliAI-PC; un collegamento simbolico non si segue mai; se un file da tenere
non si legge non si cancella niente e lo si dice. Se il Mac si spegne a meta' si finisce la volta dopo; quando e' fatta non si rifa' piu'.
"""
import json, os, shutil, stat, time

from comune import HOME, leggi_json, log, scrivi_json

NUMERO = 1                                     # si aumenta solo se un giorno servira' un'altra ripartenza
SEGNO = "ripartenza.json"
# file che devono restare: se uno c'e' ma e' rovinato ci si ferma
DA_TENERE = ("memo.json", "regole.json", "studio/mac.json", "studio/preferenze.json", "studio/testo.json", "studio/misura.json", "studio/cavo.json")
VIA = ("dati", "dati-nuovi", "modelli", "lavoro", "coda.json", "ultimo-errore.json", "registro-iphone.txt", "CanaliAI-per-Claude.zip",
       "studio/lavori", "studio/atti", "studio/scene", "studio/s", "studio/misura-blender.json", "miniforge.sh", "programma/data", "programma/modello-iniziale",
       "venv", "stato-training.json", "richieste-fatte.json", "richiesta-addestrata.json", "addestramento.lock", "invio-iphone.lock")      # questi: versioni 1 e 2
# i registri che launchd, installazione e finestra hanno aperti proprio adesso restano: contengono solo messaggi tecnici
REGISTRI_VIVI = ("servizio-errori.txt", "installazione.txt", "finestra.txt")
MEMO_TENUTI = ("pausa", "app", "iphone", "richieste")      # `richieste`: se no una richiesta vecchia dell'app si rifarebbe
AVVISO = ("Sono ripartito da zero, una volta sola: ho tolto lavori, video, esempi e modelli vecchi. Restano il collegamento con l'iPhone, "
          "le impostazioni e le regole scritte da te.")


class Fermo(Exception):
    """Qualcosa non torna: non si cancella niente."""


def _vero(rel):
    """Il percorso dentro HOME, o None se non c'e'. Alza Fermo se per arrivarci si passerebbe da un collegamento simbolico."""
    p = HOME
    for pezzo in rel.split("/"):
        p = p / pezzo
        try:
            if stat.S_ISLNK(os.lstat(p).st_mode):
                raise Fermo(f"{rel} e' un collegamento a un'altra cartella")
        except FileNotFoundError:
            return None
    return p


def _peso(p):
    if not p.is_dir():
        return p.lstat().st_size
    return sum(os.lstat(os.path.join(d, f)).st_size for d, _, ff in os.walk(p) for f in ff)      # os.walk non segue i collegamenti


def _togli(rel, rimasti):
    """Byte liberati. Quello che non si riesce a togliere finisce in `rimasti` e non ferma il resto."""
    try:
        p = _vero(rel)
        if p is None:
            return 0
        n = _peso(p)
        shutil.rmtree(p) if p.is_dir() else p.unlink()     # rmtree toglie i collegamenti che trova dentro, senza seguirli
        return n
    except (Fermo, OSError) as e:
        rimasti.append(rel)
        log(f"ripartenza: {rel} resta dov'e' ({e})")
        return 0


def _controlla():
    """I file da tenere si leggono tutti? Se uno e' rovinato si alza Fermo prima di toccare qualunque cosa."""
    if os.path.islink(HOME):
        raise Fermo("la cartella del programma e' un collegamento a un'altra")
    letti = {}
    for rel in DA_TENERE:
        p = _vero(rel)
        if p is None:
            continue
        try:
            letti[rel] = json.loads(p.read_text(encoding="utf-8"))
        except (OSError, ValueError) as e:
            raise Fermo(f"non riesco a leggere {rel}") from e
        if not isinstance(letti[rel], dict):
            raise Fermo(f"{rel} non e' come me lo aspetto")
    return letti


def _pezzi(rimasti):
    """Voci e modelli di testo: resta solo quello che serve ancora ed e' identico, byte per byte, a quello di oggi."""
    from studio import pezzi
    from studio.testo import Testi
    base = _vero("studio/pezzi")
    if base is None:
        return 0
    scelto, byte = Testi().scelto(), 0
    for d in sorted(base.iterdir()):
        rel = f"studio/pezzi/{d.name}"
        if d.name in ("llama", "chrome") and d.is_dir() and not d.is_symlink():      # il programma dei testi e Chrome: pronti = restano
            if d.name == "chrome" or pezzi.llama_giusto():
                continue
        elif d.name in ("voce", scelto) and not d.is_symlink() and pezzi.identico(d.name):
            continue
        byte += _togli(rel, rimasti)
    return byte


def riparti():
    """True se ha appena finito la ripartenza, False se era gia' fatta o non si puo' fare adesso."""
    global ferma
    f = HOME / SEGNO
    try:
        s = json.loads(f.read_text(encoding="utf-8"))
        s = s if isinstance(s, dict) else {}
    except FileNotFoundError:
        s = {}
    except (OSError, ValueError):
        # il segno c'e' ma non si legge: meglio non rifarla che cancellare lavoro nuovo
        log("ripartenza: il segno non si legge, non cancello niente")
        return False
    if s.get("numero", 0) >= NUMERO and s.get("fatta"):
        m = leggi_json(HOME / "memo.json")
        if isinstance(m, dict) and m.get("avviso") == AVVISO and time.time() - s.get("quando", 0) > 3 * 86400:      # letto: non resta li' per sempre
            scrivi_json(HOME / "memo.json", {k: v for k, v in m.items() if k != "avviso"})
        return False
    try:
        letti = _controlla()
    except Fermo as e:
        log(f"ripartenza rimandata, non ho cancellato niente: {e}")
        ferma = f"Non ho cancellato le cose vecchie: {e}. Riapri CanaliAI-PC.command per riprovare."
        return False
    nuovo = not letti and not any((HOME / x).exists() for x in ("dati", "modelli", "studio"))      # prima installazione: niente da togliere
    rimasti, byte = [], 0
    segno = {"numero": NUMERO, "fatta": False, "iniziata": time.time()}
    try:
        scrivi_json(f, segno)
    except OSError:       # Mac pieno: prima si fa posto con lavori e scene, che se ne vanno comunque
        byte += sum(_togli(rel, rimasti) for rel in ("studio/lavori", "studio/atti", "studio/scene"))
        try:
            scrivi_json(f, segno)
        except OSError as e:
            log(f"ripartenza rimandata: {e}")
            ferma = "Sul Mac non c'e' posto nemmeno per cominciare la pulizia: svuota il Cestino e riapri CanaliAI-PC.command."
            return False
    byte += sum(_togli(rel, rimasti) for rel in VIA)
    try:
        if (r := _vero("risultati")) is not None:
            byte += sum(_togli(f"risultati/{x.name}", rimasti) for x in sorted(r.iterdir()) if x.name not in REGISTRI_VIVI)
        byte += _pezzi(rimasti)
    except (Fermo, OSError) as e:
        rimasti.append("registri o modelli")
        log(f"ripartenza: {e}")
    # quello che si tiene, senza i ricordi vecchi
    if not nuovo:
        m = {k: v for k, v in letti.get("memo.json", {}).items() if k in MEMO_TENUTI}
        scrivi_json(HOME / "memo.json", dict(m, avviso=AVVISO))
    if letti.get("regole.json", {}).get("file_spenti"):       # parlavano di file che non ci sono piu'
        scrivi_json(HOME / "regole.json", dict(letti["regole.json"], file_spenti=[]))
    scrivi_json(f, {"numero": NUMERO, "fatta": True, "quando": time.time(), "liberati_mb": round(byte / 1e6), "rimasti": rimasti, "scarica": True})
    if not nuovo:
        log(f"{AVVISO} Liberati {byte / 1e9:.1f} GB." + (f" Non ho potuto togliere: {', '.join(rimasti)}." if rimasti else ""))
        fuori = os.path.join(os.environ.get("HF_HOME", os.path.expanduser("~/.cache/huggingface")), "hub")
        if os.path.isdir(fuori) and any(x.startswith("models--Qwen--") for x in os.listdir(fuori)):
            log(f"ripartenza: in {fuori} c'e' ancora il modello usato per l'addestramento. E' una cartella comune ad altri programmi: non la tocco.")
    return True


ferma = None        # perche' la ripartenza non si e' potuta fare: lo mostra la finestra


# ---- dopo la ripartenza si scarica da soli quello che manca, una volta: poi decide la finestra

def da_scaricare():
    try:
        return json.loads((HOME / SEGNO).read_text(encoding="utf-8")).get("scarica") is True
    except (OSError, ValueError, AttributeError):
        return False


def scaricato():
    if da_scaricare():
        scrivi_json(HOME / SEGNO, dict(json.loads((HOME / SEGNO).read_text(encoding="utf-8")), scarica=False))
