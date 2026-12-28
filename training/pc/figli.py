#!/usr/bin/env python3
"""I processi avviati dal programma. Chiuso il programma, in qualunque modo, si fermano tutti: Chrome dei disegni, ffmpeg, llama-server, caffeinate...

Tre reti, una dietro l'altra:
  1. chiusura normale: chiudi() li ferma, prima con gentilezza e dopo pochi secondi per forza;
  2. il programma muore di colpo (kill -9): se ne accorge il guardiano, un processo minuscolo che aspetta solo quello, e li ferma lui;
  3. muore anche il guardiano: ci pensa pulisci() alla prossima accensione.
Chi e' nostro sta scritto in figli.json: numero, ora d'avvio e comando. Un processo che non torna con tutti e tre non si tocca: il Chrome e
l'ffmpeg della persona non sono in quell'elenco, e un numero riusato dal sistema ha un'altra ora d'avvio.
"""
import fcntl, os, shutil, signal, subprocess, sys, threading, time

from comune import HOME, leggi_json, log, scrivi_json

ELENCO = HOME / "figli.json"
CHROME = HOME / "studio" / "chrome"      # i profili dei Chrome che disegnano: solo nostri
GENTILE = 4                              # secondi per chiudersi bene, poi per forza
_vivi, _blocco, _chiuso = [], threading.RLock(), False


class Chiuso(OSError):
    """Il programma si sta chiudendo: non si avvia piu' niente."""


def avvia(cmd, **k):
    """Come Popen, in un gruppo suo: cosi' fermandolo si fermano anche i processi che avvia lui."""
    cmd = [str(x) for x in cmd]
    with _blocco:
        if _chiuso:
            raise Chiuso("il programma si sta chiudendo")
        p = subprocess.Popen(cmd, start_new_session=True, **k)
        _vivi.append((p, {"pid": p.pid, "nato": _nato(p.pid), "comando": cmd[1:]}))
        _scrivi()
    return p


def corri(cmd, attesa=None, **k):
    """Come subprocess.run con l'uscita raccolta, ma il processo e' nell'elenco."""
    p = avvia(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, **k)
    try:
        out, err = p.communicate(timeout=attesa)
    except subprocess.TimeoutExpired:
        ferma(p, 0)
        raise
    return subprocess.CompletedProcess(cmd, p.returncode, out, err)


def _scrivi():
    _vivi[:] = [x for x in _vivi if x[0].poll() is None or _gruppo(x[0].pid)]
    scrivi_json(ELENCO, [d for _, d in _vivi])


def _nato(pid):
    import psutil
    try:
        return psutil.Process(pid).create_time()
    except psutil.Error:
        return time.time()


def _gruppo(pid):
    """I processi vivi del gruppo `pid` (gli zombie non contano)."""
    import psutil
    out = []
    for q in psutil.pids():
        try:
            if os.getpgid(q) == pid and psutil.Process(q).status() != psutil.STATUS_ZOMBIE:
                out.append(q)
        except (OSError, psutil.Error):
            pass
    return out


def segnale(pid, s=signal.SIGTERM):
    """A tutto il gruppo di un figlio."""
    try:
        os.killpg(pid, s)
    except (ProcessLookupError, PermissionError):
        pass


def _spegni(pid, attesa):
    """Prima si chiede, poi si spegne per forza. Si va avanti solo quando il gruppo e' vuoto."""
    if attesa and _gruppo(pid):
        segnale(pid)
        fine = time.time() + attesa
        while time.time() < fine and _gruppo(pid):
            time.sleep(0.1)
    for _ in range(20):
        if not _gruppo(pid):
            return
        segnale(pid, signal.SIGKILL)
        time.sleep(0.1)


def ferma(p, attesa=GENTILE):
    """Un figlio solo, con tutto il suo gruppo."""
    if p.poll() is None or _gruppo(p.pid):
        _spegni(p.pid, attesa)
    try:
        p.wait(2)
    except subprocess.TimeoutExpired:
        pass


def _insieme(pids, attesa):
    t = [threading.Thread(target=_spegni, args=(p, attesa)) for p in pids]
    for x in t:
        x.start()
    for x in t:
        x.join(attesa + 5)


def chiudi(attesa=GENTILE):
    """Il programma sta uscendo: tutti fermi, e da qui in poi non parte piu' niente."""
    global _chiuso
    with _blocco:
        _chiuso = True
        tutti = [p.pid for p, _ in _vivi]
    _insieme(tutti, attesa)
    with _blocco:
        _scrivi()
    shutil.rmtree(CHROME, ignore_errors=True)


# ---------------------------------------------------------------- chi e' rimasto acceso da un'altra volta

def _nostro(d):
    """Il numero scritto nell'elenco e' ancora quel processo? Se il capo e' gia' morto vale il gruppo: il sistema non riusa il numero finche' il gruppo e' vivo."""
    import psutil
    try:
        pid, nato, comando = int(d["pid"]), float(d["nato"]), [str(x) for x in d["comando"]]
        if pid <= 1 or pid == os.getpid():
            return False
        try:
            p = psutil.Process(pid)
            if p.status() != psutil.STATUS_ZOMBIE:
                return abs(p.create_time() - nato) < 2 and os.getpgid(pid) == pid and p.cmdline()[-len(comando):] == comando if comando else False
        except psutil.NoSuchProcess:
            pass
        return any(psutil.Process(q).create_time() >= nato - 2 and os.getsid(q) == pid for q in _gruppo(pid))
    except (KeyError, TypeError, ValueError, OSError, psutil.Error):
        return False


def _per_nome():
    """Quelli riconoscibili senza elenco: il Chrome col profilo nella nostra cartella e il llama-server col nostro modello."""
    import psutil
    out = []
    for p in psutil.process_iter():
        try:
            c = p.cmdline()
            chrome = any(x.startswith(f"--user-data-dir={CHROME}{os.sep}") for x in c) and not any(x.startswith("--type=") for x in c)
            llama = c and any("llama-server" in x for x in c[:3]) and "-m" in c and c[c.index("-m") + 1].startswith(f"{HOME}{os.sep}")
            if (chrome or llama) and p.pid != os.getpid():
                out.append(p.pid)
        except (OSError, IndexError, psutil.Error):
            pass
    return out


def pulisci(attesa=GENTILE):
    """Ferma quello che un'accensione di prima ha lasciato indietro. Da chiamare quando si e' sicuri di essere soli (motore.lock). Ritorna quanti."""
    capi = [int(d["pid"]) for d in leggi_json(ELENCO, []) or [] if isinstance(d, dict) and _nostro(d)]
    _insieme(capi, attesa)
    soli = _per_nome()       # rimasti fuori dall'elenco: non c'e' piu' nessuno a cui dirlo con gentilezza
    for q in soli:
        try:
            os.kill(q, signal.SIGKILL)
        except OSError:
            pass
    ELENCO.unlink(missing_ok=True)
    shutil.rmtree(CHROME, ignore_errors=True)
    return len(capi) + len(soli)


def unico(attesa=0):
    """Un solo programma alla volta su questo Mac: il lucchetto (da tenere), o None se ce l'ha un altro."""
    HOME.mkdir(parents=True, exist_ok=True)
    f, fine = open(HOME / "motore.lock", "a+"), time.time() + attesa
    while True:
        try:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return f
        except OSError:
            if time.time() >= fine:
                f.close()
                return None
            time.sleep(0.2)


# ---------------------------------------------------------------- il guardiano

_tubo = None


def guardia():
    """Accende il guardiano: tiene in mano un tubo che si chiude da solo quando questo processo muore, comunque muoia."""
    global _tubo
    try:
        _tubo = subprocess.Popen([sys.executable, "-u", os.path.abspath(__file__), "--guardiano", str(HOME)], stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                 start_new_session=True, cwd="/", env=dict(os.environ, CANALIAI_HOME=str(HOME), CANALIAI_PYTHON_OK="1"))
    except OSError as e:
        log(f"guardiano non partito: {e}")


def guardiano():
    for s in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT):     # esce solo quando ha finito il suo lavoro
        signal.signal(s, signal.SIG_IGN)
    while sys.stdin.buffer.read(4096):
        pass
    # il programma se ne e' andato senza fermare i figli? Se intanto e' gia' ripartito ci pensa lui
    if leggi_json(ELENCO) and (f := unico()):
        pulisci()
        f.close()
    sys.exit(0)


# ---------------------------------------------------------------- chi ha aperto il programma

def segui_chi_mi_ha_aperto(spegni):
    """Il programma vive quanto la sua finestra (finestra.py tiene aperto il nostro ingresso) o, avviato a mano, quanto chi l'ha avviato."""
    finestra, padre = os.environ.get("CANALIAI_FINESTRA") == "1", os.getppid()

    def guarda():
        if finestra:
            try:
                while os.read(0, 4096):
                    pass
            except OSError:
                pass
        else:
            while os.getppid() == padre:
                time.sleep(0.5)
        log("chi mi aveva aperto non c'e' piu': mi fermo")
        spegni()
    threading.Thread(target=guarda, daemon=True).start()


if __name__ == "__main__" and "--guardiano" in sys.argv:
    guardiano()
