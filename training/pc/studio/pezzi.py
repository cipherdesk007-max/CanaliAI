"""I pezzi da scaricare una volta sola: voce neurale, modelli di testo, llama.cpp e, se sul Mac manca, Chrome.

Ogni file ha dimensione e sha256 fissati qui; si riprende da dove era rimasto, si controlla
lo spazio prima di cominciare e il file compare al suo posto solo quando e' intero e giusto.
"""
import hashlib, json, os, platform, shutil, stat, sys, tarfile, threading, time, urllib.error, urllib.request, zipfile

import figli
from comune import HOME, leggi_json, log, scrivi_json

CARTELLA = HOME / "studio" / "pezzi"
HF = "https://huggingface.co/{}/resolve/{}/{}"
_ST = ("Supertone/supertonic-3", "3cadd1ee6394adea1bd021217a0e650ede09a323")
# L'ultima versione di llama.cpp col file per i Mac Intel (quelle dopo hanno solo Apple). Per cambiarla: numero, byte e sha256 dei due file.
LLAMA_TAG = "b13171"
LLAMA = {"x86_64": ("x64", 12864698, "bae9cd399cb4d676a85c736edbc7c0ef4e186a5be615efd0b8d17bdaaff04b86"),
         "arm64": ("arm64", 17281988, "2aabc6be47f7287c30c734c6af2118a765b8e1db17bde84af3a34c134561d84b")}
# I modelli copiati nel nostro progetto (tools/specchio_modelli.py): si prova prima li'. Vale solo un file con la stessa misura e la stessa
# impronta scritte qui sotto: quello che nell'elenco non c'e' si prende da Hugging Face, a revisione fissa. A dicembre 2026 l'elenco ha i
# modelli dell'iPhone (formato MLX, che un Mac Intel non sa usare): voce e modelli GGUF del Mac non ci sono ancora e fanno la strada di riserva.
NOSTRI = "https://github.com/cipherdesk007-max/CanaliAI/releases/download/modelli-1/"
LLAMA_MACOS = (13, 3)         # sotto non si apre
MARGINE = 5e9                 # byte da lasciare sempre liberi sul Mac


def _hf(repo, nome, byte, sha, locale=None):
    return {"url": HF.format(*repo, nome), "nome": locale or nome, "byte": byte, "sha": sha}


CATALOGO = {
    "voce": {"titolo": "Voci naturali (Supertonic 3)", "file": [
        _hf(_ST, "onnx/duration_predictor.onnx", 3700147, "c3eb91414d5ff8a7a239b7fe9e34e7e2bf8a8140d8375ffb14718b1c639325db"),
        _hf(_ST, "onnx/text_encoder.onnx", 36416150, "c7befd5ea8c3119769e8a6c1486c4edc6a3bc8365c67621c881bbb774b9902ff"),
        _hf(_ST, "onnx/tts.json", 8253, "42078d3aef1cd43ab43021f3c54f47d2d75ceb4e75f627f118890128b06a0d09"),
        _hf(_ST, "onnx/unicode_indexer.json", 277676, "9bf7346e43883a81f8645c81224f786d43c5b57f3641f6e7671a7d6c493cb24f"),
        _hf(_ST, "onnx/vector_estimator.onnx", 256534781, "883ac868ea0275ef0e991524dc64f16b3c0376efd7c320af6b53f5b780d7c61c"),
        _hf(_ST, "onnx/vocoder.onnx", 101424195, "085de76dd8e8d5836d6ca66826601f615939218f90e519f70ee8a36ed2a4c4ba"),
        *(_hf(_ST, f"voice_styles/{n}.json", b, s) for n, b, s in (
            ("F1", 292046, "bbdec6ee00231c2c742ad05483df5334cab3b52fda3ba38e6a07059c4563dbc2"),
            ("F2", 292423, "7c722c6a72707b1a77f035d67f0d1351ba187738e06f7683e8c72b1df3477fc6"),
            ("F3", 290794, "12f6ef2573baa2defa1128069cb59f203e3ab67c92af77b42df8a0e3a2f7c6ab"),
            ("F4", 291808, "c2fa764c1225a76dfc3e2c73e8aa4f70d9ee48793860eb34c295fff01c2e032b"),
            ("F5", 291479, "45966e73316415626cf41a7d1c6f3b4c70dbc1ba2bee5c1978ef0ce33244fc8d"),
            ("M1", 291748, "e35604687f5d23694b8e91593a93eec0e4eca6c0b02bb8ed69139ab2ea6b0a5b"),
            ("M2", 292055, "b76cbf62bac707c710cf0ae5aba5e31eea1a6339a9734bfae33ab98499534a50"),
            ("M3", 290198, "ea1ac35ccb91b0d7ecad533a2fbd0eec10c91513d8951e3b25fbba99954e159b"),
            ("M4", 291522, "ca8eefad4fcd989c9379032ff3e50738adc547eeb5e221b82593a6d7b3bac303"),
            ("M5", 291469, "dd22b92740314321f8ae11c5e87f8dd60d060f15dd3a632b5adf77f471f77af2"),
        ))]},
    "testo4b": {"titolo": "Testi: Qwen3.5 4B", "file": [
        _hf(("unsloth/Qwen3.5-4B-GGUF", "e87f176479d0855a907a41277aca2f8ee7a09523"), "Qwen3.5-4B-Q4_K_M.gguf", 2740937888,
            "00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4", "modello.gguf")]},
    "testo9b": {"titolo": "Testi: Qwen3.5 9B", "file": [
        _hf(("unsloth/Qwen3.5-9B-GGUF", "3885219b6810b007914f3a7950a8d1b469d598a5"), "Qwen3.5-9B-Q4_K_M.gguf", 5680522464,
            "03b74727a860a56338e042c4420bb3f04b2fec5734175f4cb9fa853daf52b7e8", "modello.gguf")]},
    "llama": {"titolo": "Programma per i testi (llama.cpp)", "file": []},
    "chrome": {"titolo": "Chrome per i disegni", "file": []},
}


class Annullato(Exception):
    pass


def dove(nome):
    return CARTELLA / nome


def pronto(nome):
    d = dove(nome)
    if nome == "llama":
        return bool(llama())
    if nome == "chrome":
        from . import browser
        return browser.trova() is not None
    return all((d / f["nome"]).is_file() and (d / f["nome"]).stat().st_size == f["byte"] for f in CATALOGO[nome]["file"])


def identico(nome):
    """Tutti i file ci sono e sono, byte per byte, quelli del catalogo (non solo della stessa misura)."""
    d = dove(nome)
    return nome in CATALOGO and pronto(nome) and all(f.get("sha") in (None, _sha(d / f["nome"])) for f in CATALOGO[nome]["file"])


def llama_giusto():
    """Il programma dei testi scaricato e' la versione di oggi? L'archivio porta il numero nel nome della sua cartella."""
    return any(p.is_dir() and LLAMA_TAG in p.name for p in dove("llama").iterdir()) and any(os.access(p, os.X_OK) for p in dove("llama").rglob("llama-server"))


def llama():
    """Il programma llama-server scaricato, o None. CANALIAI_LLAMA lo sostituisce nelle prove."""
    if os.environ.get("CANALIAI_LLAMA"):
        return os.environ["CANALIAI_LLAMA"]
    return next((str(p) for p in sorted(dove("llama").rglob("llama-server")) if os.access(p, os.X_OK)), None)


def _apri(url, da=0):
    r = urllib.request.Request(url, headers={"User-Agent": "CanaliAI-PC", **({"Range": f"bytes={da}-"} if da else {})})
    return urllib.request.urlopen(r, timeout=60)


def _sha(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        while x := f.read(1 << 22):
            h.update(x)
    return h.hexdigest()


def scarica_file(url, dest, byte, sha, su_byte, annulla):
    """Un file, con ripresa e tre tentativi. `sha` None solo per Chrome, che poi si controlla con la firma di Google."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    parte = dest.with_name("." + dest.name + ".parte")
    for giro in range(4):
        da = parte.stat().st_size if parte.exists() else 0
        if byte and da > byte:
            parte.unlink()
            da = 0
        try:
            if not byte or da < byte:
                with _apri(url, da) as r, open(parte, "ab" if da and r.status == 206 else "wb") as f:
                    fatti = f.tell()
                    while x := r.read(1 << 20):
                        f.write(x)
                        fatti += len(x)
                        su_byte(fatti)
                        if annulla():
                            raise Annullato()
            if byte and parte.stat().st_size != byte:
                raise OSError("scaricamento interrotto")
            if sha and _sha(parte) != sha:
                parte.unlink()
                raise OSError("file arrivato rovinato")
            os.replace(parte, dest)
            return
        except urllib.error.HTTPError as e:
            if e.code == 416:
                parte.unlink(missing_ok=True)
            elif e.code in (401, 403, 404):
                raise OSError(f"il file non c'e' piu' (errore {e.code})") from e
            errore = e
        except OSError as e:
            errore = e
        for _ in range(2 + 6 * giro):
            if annulla():
                raise Annullato()
            time.sleep(1)
    raise OSError(f"non riesco a scaricare: {errore}")


def nostri():
    """{(byte, sha): pezzi} dell'elenco del nostro progetto; {} se non c'e', non si legge o non torna."""
    base = os.environ.get("CANALIAI_NOSTRI", NOSTRI)
    try:
        with _apri(base + "modelli.json") as r:
            o = json.loads(r.read(4_000_000))
        out = {}
        for m in o.values():
            for f in m["file"]:
                p = f["pezzi"]
                # solo dalla nostra release, e solo se i pezzi fanno il file intero
                if p and all(x["url"].startswith(base) and ".." not in x["url"] and int(x["byte"]) > 0 for x in p) and sum(int(x["byte"]) for x in p) == f["byte"]:
                    out[(f["byte"], f["sha"])] = p
        return out
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as e:
        log(f"elenco dei modelli del nostro progetto non disponibile ({e}): uso la riserva")
        return {}


def scarica_a_pezzi(pezzi, dest, byte, sha, su_byte, annulla):
    """Un file grande diviso in piu' pezzi: si riuniscono in fila nello stesso file provvisorio di scarica_file, quindi si riprende da dove
    era e, se la nostra release smette di rispondere, la riserva continua da li' senza riscaricare."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    parte = dest.with_name("." + dest.name + ".parte")
    if parte.exists() and parte.stat().st_size > byte:
        parte.unlink()
    inizio = 0
    for p in pezzi:
        fine, errore = inizio + p["byte"], None
        for giro in range(3):
            da = parte.stat().st_size if parte.exists() else 0
            if da >= fine:
                break
            try:
                with _apri(p["url"], da - inizio) as r, open(parte, "r+b" if parte.exists() else "wb") as f:
                    f.seek(da if r.status == 206 else inizio)
                    f.truncate()
                    while x := r.read(1 << 20):
                        if f.tell() + len(x) > fine:
                            raise OSError("pezzo piu' lungo del previsto")
                        f.write(x)
                        su_byte(f.tell())
                        if annulla():
                            raise Annullato()
                if parte.stat().st_size < fine:
                    raise OSError("scaricamento interrotto")
                h = hashlib.sha256()
                with open(parte, "rb") as f:
                    f.seek(inizio)
                    while x := f.read(1 << 22):
                        h.update(x)
                if h.hexdigest() != p["sha"]:
                    os.truncate(parte, inizio)
                    raise OSError("pezzo arrivato rovinato")
                break
            except OSError as e:
                errore = e
                if getattr(e, "code", None) in (401, 403, 404):
                    raise
                time.sleep(1 + 2 * giro)
        else:
            raise OSError(f"{errore}")
        inizio = fine
    if _sha(parte) != sha:
        parte.unlink()
        raise OSError("file arrivato rovinato")
    os.replace(parte, dest)


def _asset_llama():
    """Il file per questo Mac: versione, misura e impronta sono fissate qui, cosi' non serve chiedere l'elenco a GitHub."""
    v = tuple(int(x) for x in (platform.mac_ver()[0] or "99").split(".")[:2])
    if v < LLAMA_MACOS[:len(v)]:
        raise OSError(f"per i testi serve macOS {LLAMA_MACOS[0]}.{LLAMA_MACOS[1]} o piu' nuovo, qui c'e' {platform.mac_ver()[0]}: aggiorna il Mac da Impostazioni di Sistema > Generali")
    chip, byte, sha = LLAMA.get(platform.machine(), LLAMA["x86_64"])
    nome = f"llama-{LLAMA_TAG}-bin-macos-{chip}.tar.gz"
    return f"{os.environ.get('CANALIAI_GITHUB', 'https://github.com')}/ggml-org/llama.cpp/releases/download/{LLAMA_TAG}/{nome}", nome, byte, sha


def _estrai(archivio, dest):
    """Estrae senza mai scrivere fuori da `dest`."""
    tmp = dest.with_name("." + dest.name + ".nuovo")
    shutil.rmtree(tmp, ignore_errors=True)
    tmp.mkdir(parents=True)
    if archivio.name.endswith(".zip"):
        if sys.platform == "darwin":       # conserva permessi, collegamenti e firma delle app
            figli.corri(["/usr/bin/ditto", "-x", "-k", archivio, tmp]).check_returncode()
        else:
            with zipfile.ZipFile(archivio) as z:
                z.extractall(tmp)
                for i in z.infolist():
                    if i.external_attr >> 16 & stat.S_IXUSR:
                        os.chmod(tmp / i.filename, 0o755)
    else:
        with tarfile.open(archivio) as t:
            t.extractall(tmp, filter="data")
    shutil.rmtree(dest, ignore_errors=True)
    os.replace(tmp, dest)


def _chrome(su_byte, annulla):
    with _apri("https://googlechromelabs.github.io/chrome-for-testing/last-known-good-versions-with-downloads.json") as r:
        s = json.load(r)["channels"]["Stable"]
    url = next(x["url"] for x in s["downloads"]["chrome"] if x["platform"] == "mac-x64")
    if not url.startswith("https://storage.googleapis.com/chrome-for-testing-public/"):
        raise OSError("indirizzo di Chrome inatteso")
    z = dove("chrome").with_name("chrome.zip")
    scarica_file(url, z, None, None, su_byte, annulla)
    _estrai(z, dove("chrome"))
    z.unlink()
    app = next(dove("chrome").rglob("*.app"))
    if figli.corri(["/usr/bin/codesign", "--verify", "--deep", app]).returncode:
        shutil.rmtree(dove("chrome"))
        raise OSError("Chrome scaricato male: installa Google Chrome dal suo sito")


class Scarichi:
    """Un file alla volta, in un filo suo. `stato` e' quello che mostra la finestra."""

    def __init__(self, finito=lambda: None):
        self.coda, self.stato, self.finito, self._stop, self._b, self._filo, self.da = [], {}, finito, False, threading.Lock(), None, {}

    def chiedi(self, nomi):
        with self._b:
            self._stop = False
            for n in nomi:
                if n in CATALOGO and n not in self.coda and not pronto(n):
                    self.coda.append(n)
                    self.stato[n] = {"fase": "in coda"}
            self._scrivi()
            if self.coda and not (self._filo and self._filo.is_alive()):
                self._filo = threading.Thread(target=self._lavora, daemon=True)
                self._filo.start()

    def ferma(self):
        with self._b:
            self._stop = True
            for n in self.coda:
                self.stato[n] = {"fase": "fermato"}
            (CARTELLA / "coda.json").unlink(missing_ok=True)

    def chiudi(self):
        """Il programma si chiude: ci si ferma, ma la coda resta scritta e riaprendo si continua dal punto giusto."""
        self._stop = True

    def riprendi(self):
        if n := leggi_json(CARTELLA / "coda.json"):
            self.chiedi([x for x in n if isinstance(x, str)] if isinstance(n, list) else [])

    def _scrivi(self):
        if self.coda:
            scrivi_json(CARTELLA / "coda.json", self.coda)
        else:
            (CARTELLA / "coda.json").unlink(missing_ok=True)

    def attivo(self):
        return bool(self.coda)

    def _lavora(self):
        while True:
            with self._b:
                if not self.coda or self._stop:
                    self.coda.clear()
                    break
                n = self.coda[0]
            try:
                self._uno(n)
                self.stato.pop(n, None)
                log(f"scaricato: {CATALOGO[n]['titolo']}" + (f" da {self.da[n]}" if n in self.da else ""))
            except Annullato:
                self.stato[n] = {"fase": "fermato"}
            except Exception as e:  # noqa: BLE001 - lo mostra la finestra, si riprova col pulsante
                self.stato[n] = {"fase": "errore", "errore": str(e)[:200] or type(e).__name__}
                log(f"scaricamento non riuscito ({n}): {e}")
            with self._b:
                if self.coda and self.coda[0] == n:
                    self.coda.pop(0)
                    if not self._stop:
                        self._scrivi()
        self.finito()

    def _uno(self, n):
        ferma = lambda: self._stop  # noqa: E731
        file = CATALOGO[n]["file"]
        if n == "llama":
            url, nome, byte, sha = _asset_llama()
            file = [{"url": url, "nome": nome, "byte": byte, "sha": sha}]
        manca = [f for f in file if not ((dove(n) / f["nome"]).is_file() and (dove(n) / f["nome"]).stat().st_size == f["byte"])]
        totale = sum(f["byte"] for f in file) or 4e8
        CARTELLA.mkdir(parents=True, exist_ok=True)
        gia = sum(p.stat().st_size for p in dove(n).rglob(".*.parte")) if dove(n).exists() else 0
        libero = shutil.disk_usage(CARTELLA).free
        serve = sum(f["byte"] for f in manca) - gia + MARGINE if file else 2e9 + MARGINE
        if libero < serve:
            raise OSError(f"spazio insufficiente sul Mac: servono {serve / 1e9:.0f} GB liberi, ce ne sono {libero / 1e9:.1f}")
        prima = totale - sum(f["byte"] for f in manca) if file else 0
        t0, b0 = time.time(), None

        def su_byte(fatti):
            nonlocal b0
            ora = prima + fatti
            b0 = ora if b0 is None else b0
            v = (ora - b0) / max(0.5, time.time() - t0)
            self.stato[n] = {"fase": "scarico", "progresso": round(min(1, ora / totale), 4), "fatti_mb": int(ora / 1e6), "totale_mb": int(totale / 1e6),
                             "mancano_s": int((totale - ora) / v) if v > 1e4 else None}
        if n == "chrome":
            return _chrome(su_byte, ferma)
        copie = nostri() if n != "llama" and manca else {}
        riserva = 0
        for f in manca:
            p = copie.get((f["byte"], f["sha"]))
            if p:
                try:
                    scarica_a_pezzi(p, dove(n) / f["nome"], f["byte"], f["sha"], su_byte, ferma)
                    prima += f["byte"]
                    continue
                except OSError as e:
                    log(f"{f['nome']}: dal nostro progetto non arriva ({e}), uso la riserva")
            riserva += 1
            scarica_file(f["url"], dove(n) / f["nome"], f["byte"], f["sha"], su_byte, ferma)
            prima += f["byte"]
        self.da[n] = "GitHub (llama.cpp)" if n == "llama" else "nostro progetto GitHub" if not riserva else "Hugging Face, stessa impronta"
        if n == "llama":
            a = dove(n) / file[0]["nome"]
            fuori = a.with_name(a.name)
            tmp = CARTELLA / a.name
            os.replace(fuori, tmp)
            _estrai(tmp, dove(n))
            tmp.unlink()
            exe = llama()
            if not exe or figli.corri([exe, "--version"], 60).returncode:
                shutil.rmtree(dove(n), ignore_errors=True)
                raise OSError("il programma per i testi non parte su questo Mac")


def ffmpeg():
    """ffmpeg gia' pronto dentro il pacchetto imageio-ffmpeg (nessuna installazione a parte)."""
    if os.environ.get("CANALIAI_FFMPEG"):
        return os.environ["CANALIAI_FFMPEG"]
    import imageio_ffmpeg
    return imageio_ffmpeg.get_ffmpeg_exe()
