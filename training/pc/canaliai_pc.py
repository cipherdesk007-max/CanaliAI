#!/usr/bin/env python3
"""CanaliAI PC: il "cervello" sul computer per l'app CanaliAI sull'iPhone.

- Si annuncia sulla rete Wi-Fi con Bonjour (_canaliai._tcp): l'app lo trova da sola.
- Fa da server AI compatibile OpenAI (/v1/chat/completions) con il modello
  addestrato (o il modello base), oppure inoltra a un altro server (--backend).
- Riceve dall'app i dati di training e avvia l'addestramento LoRA (train_torch.py);
  a fine training passa da solo al modello nuovo.
- Ogni richiesta (tranne /info) richiede il codice di abbinamento mostrato all'avvio.

Avvio:  python canaliai_pc.py            (oppure doppio clic su CanaliAI-PC.command)
"""
import argparse, json, os, secrets, shutil, socket, subprocess, sys, threading, time, uuid
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
if __name__ == "__main__":
    import _python_giusto
    _python_giusto.assicura()


def _mps_ok(torch):
    """La GPU "MPS" funziona solo sui Mac con chip Apple (memoria unificata). Sui Mac Intel con scheda AMD
    PyTorch la segnala disponibile ma poi si ferma ("MPS backend is only supported on devices with unified
    memory"): li' si usa la CPU."""
    import platform
    return (platform.machine() == "arm64" and getattr(torch.backends, "mps", None) is not None
            and torch.backends.mps.is_available())
from urllib import request as urlreq

if __name__ == "__main__":  # un solo modulo anche per gui.py (che fa "import canaliai_pc"): stesso lucchetto, stesso stato
    sys.modules["canaliai_pc"] = sys.modules[__name__]

VERSION = "1.0"
HERE = Path(__file__).resolve().parent
HOME = Path(os.environ.get("CANALIAI_HOME", Path.home() / "CanaliAI-PC"))
DATA = HOME / "dati"
MODELS = HOME / "modelli"
TRAINED = MODELS / "canaliai" / "merged"
PHONE = MODELS / "canaliai-mlx"          # versione MLX 4-bit che l'iPhone scarica e usa offline


def phone_model_name(base):
    return "canaliai-" + base.split("/")[-1].lower()


def phone_files():
    if not (PHONE / "config.json").exists():
        return []
    return [{"name": f.name, "size": f.stat().st_size} for f in sorted(PHONE.iterdir()) if f.is_file()]


def export_for_phone():
    """merged (Hugging Face) -> MLX 4-bit per l'iPhone, con mlx_export.py (niente MLX richiesto)."""
    log("converto il modello per l'iPhone (MLX 4-bit)…")
    tmp = PHONE.with_name("canaliai-mlx-nuovo")
    shutil.rmtree(tmp, ignore_errors=True)
    r = subprocess.run([sys.executable, str(HERE / "mlx_export.py"), str(TRAINED), str(tmp)],
                       stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
    if r.returncode != 0 or not (tmp / "config.json").exists():
        log("conversione per l'iPhone fallita")
        return False
    (tmp / "canaliai-versione.txt").write_text(time.strftime("%Y%m%d-%H%M%S") + "\n")
    shutil.rmtree(PHONE, ignore_errors=True)
    tmp.rename(PHONE)
    log(f"modello per l'iPhone pronto: {sum(f['size'] for f in phone_files()) / 2**30:.2f} GB")
    return True
MAX_BODY = 64 * 1024 * 1024


def log(*a):
    print(time.strftime("[%H:%M:%S]"), *a, flush=True)


def lan_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("10.255.255.255", 1))  # nessun pacchetto inviato: serve solo a scegliere l'interfaccia
        return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"
    finally:
        s.close()


def pairing_code():
    HOME.mkdir(parents=True, exist_ok=True)
    f = HOME / "codice.txt"
    if f.exists() and f.read_text().strip().isdigit():
        return f.read_text().strip()
    code = f"{secrets.randbelow(10**6):06d}"
    f.write_text(code)
    return code


# ---------------------------------------------------------------- modello locale

class LocalModel:
    """Modello Hugging Face caricato con transformers (CPU/MPS/CUDA). Una richiesta alla volta."""

    def __init__(self, path_or_id):
        self.path = str(path_or_id)
        self.lock = threading.Lock()
        self.model = self.tok = None
        self.device = "cpu"

    def name(self):
        return "canaliai" if Path(self.path) == TRAINED else self.path

    def load(self):
        if self.model is not None:
            return
        import torch
        from transformers import AutoModelForCausalLM, AutoTokenizer
        if torch.cuda.is_available():
            self.device, dtype = "cuda", torch.float16
        elif _mps_ok(torch):
            self.device, dtype = "mps", torch.float16
        else:
            self.device, dtype = "cpu", torch.bfloat16
            torch.set_num_threads(max(1, os.cpu_count() or 1))
        log(f"carico il modello {self.path} su {self.device}… (la prima volta lo scarica)")
        self.tok = AutoTokenizer.from_pretrained(self.path)
        self.model = AutoModelForCausalLM.from_pretrained(self.path, dtype=dtype).to(self.device).eval()
        log("modello pronto")

    def unload(self):
        with self.lock:
            self.model = self.tok = None
            import gc
            gc.collect()
            try:
                import torch
                if torch.cuda.is_available():
                    torch.cuda.empty_cache()
                if _mps_ok(torch):
                    torch.mps.empty_cache()
            except Exception:  # noqa: BLE001
                pass

    def chat(self, messages, temperature=0.7, max_tokens=1200):
        import torch
        with self.lock:
            self.load()
            try:
                text = self.tok.apply_chat_template(messages, tokenize=False, add_generation_prompt=True, enable_thinking=False)
            except TypeError:
                text = self.tok.apply_chat_template(messages, tokenize=False, add_generation_prompt=True)
            enc = self.tok(text, return_tensors="pt", add_special_tokens=False)
            ids = {"input_ids": enc["input_ids"].to(self.device), "attention_mask": enc["attention_mask"].to(self.device)}
            t0 = time.time()
            with torch.no_grad():
                out = self.model.generate(
                    **ids, max_new_tokens=int(max_tokens), do_sample=temperature > 0,
                    temperature=max(0.05, float(temperature)), top_p=0.9,
                    pad_token_id=self.tok.pad_token_id or self.tok.eos_token_id)
            new = out[0][ids["input_ids"].shape[1]:]
            log(f"risposta: {len(new)} token in {time.time() - t0:.0f}s")
            return self.tok.decode(new, skip_special_tokens=True), int(ids["input_ids"].shape[1]), int(len(new))


# ---------------------------------------------------------------- training

class Trainer:
    def __init__(self, base):
        self.base = base
        self.proc = None
        self.state = "idle"
        self.lines = []
        self.started = None

    def status(self):
        return {"state": self.state, "base": self.base, "log": self.lines[-40:],
                "started": self.started, "trained": TRAINED.exists(),
                "examples": count_examples(), "mlx_ready": bool(phone_files()),
                "model_name": phone_model_name(self.trained_base())}

    def trained_base(self):
        try:
            return json.loads((TRAINED / "canaliai.json").read_text()).get("base", self.base)
        except Exception:  # noqa: BLE001
            return self.base

    def start(self, server, base=None, epochs=None, full=False):
        """Veloce per i Mac senza GPU NVIDIA:
        - prima volta: 1 passata sugli esempi (circa 30 min con 1.7B su Mac Intel);
        - volte successive: parte dal modello gia' addestrato e impara SOLO gli esempi nuovi (pochi minuti)."""
        if self.state in ("running", "converting"):
            return False
        self.base = base or self.base
        if TRAINED.exists() and not full and not base and not new_lines():
            self.state, self.lines = "done", ["nessun esempio nuovo: il modello e' gia' aggiornato"]
            return True
        self.lines, self.state, self.started = [], "running", time.strftime("%Y-%m-%d %H:%M")
        server.model.unload()  # libera la RAM per l'addestramento

        def on_line(line):
            self.lines.append(line)
            self.lines = self.lines[-400:]

        def on_state(st):
            self.state = st

        def run():
            res = train_once(self.base, epochs, full or bool(base), on_line, on_state)
            if res == "nuovo":
                server.model = LocalModel(TRAINED)
                self.state = "done"
                log("training finito: sull'iPhone tocca 'Scarica il modello addestrato sul telefono'")
                threading.Thread(target=after_training, daemon=True).start()
            elif res == "niente":
                self.state = "done"
                self.lines.append("nessun esempio nuovo: il modello e' gia' aggiornato")
            else:
                self.state = "error"
                self.lines.append(res)
                server.model = LocalModel(server.model.path)
                log("training fallito:", res)
        threading.Thread(target=run, daemon=True).start()
        return True


LOCK = HOME / "addestramento.lock"


_LOCK = {"fd": None, "depth": 0, "thread": None}
_LOCK_GUARD = threading.Lock()
BUSY = "un altro addestramento e' gia' in corso su questo Mac"


def _lock():
    """Un solo lavoro pesante alla volta sul Mac (training, conversione, esame), tra processi E tra thread.
    flock del sistema: atomico, e se il processo muore (anche ucciso) il lucchetto si libera da solo.
    Rientrante solo nello stesso thread. Mentre e' preso, un battito ogni 20 s tiene fresco lo stato condiviso."""
    import fcntl
    me = threading.get_ident()
    with _LOCK_GUARD:
        if _LOCK["fd"] is not None:
            if _LOCK["thread"] != me:
                return False
            _LOCK["depth"] += 1
            return True
        HOME.mkdir(parents=True, exist_ok=True)
        fd = os.open(LOCK, os.O_RDWR | os.O_CREAT, 0o644)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            os.close(fd)
            return False
        os.ftruncate(fd, 0)
        os.write(fd, str(os.getpid()).encode())
        _LOCK.update(fd=fd, depth=1, thread=me)
    threading.Thread(target=_heartbeat, args=(fd,), daemon=True).start()
    return True


def _unlock():
    import fcntl
    with _LOCK_GUARD:
        if _LOCK["fd"] is None or _LOCK["thread"] != threading.get_ident():
            return
        _LOCK["depth"] -= 1
        if _LOCK["depth"] > 0:
            return
        fd = _LOCK["fd"]
        _LOCK.update(fd=None, depth=0, thread=None)
        try:
            os.ftruncate(fd, 0)  # niente pid vecchio nel file (lo leggevano le versioni precedenti)
            fcntl.flock(fd, fcntl.LOCK_UN)
        finally:
            os.close(fd)


def _heartbeat(fd):
    while _LOCK["fd"] == fd:
        time.sleep(20)
        if _LOCK["fd"] == fd:
            try:
                write_status()
            except OSError:
                pass


def lock_held():
    """Qualcuno (anche questo processo) sta addestrando adesso."""
    return _LOCK["fd"] is not None or lock_owner() is not None


def lock_owner():
    """pid di un ALTRO processo che tiene il lucchetto adesso, o None."""
    import fcntl
    if _LOCK["fd"] is not None or not LOCK.exists():
        return None
    try:
        fd = os.open(LOCK, os.O_RDWR)
    except OSError:
        return None
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        fcntl.flock(fd, fcntl.LOCK_UN)
        return None  # libero
    except OSError:
        try:
            return int(os.pread(fd, 32, 0).decode().strip() or -1)
        except ValueError:
            return -1
    finally:
        os.close(fd)


# ---- avanzamento condiviso: chiunque addestri (finestra, servizio USB, Wi-Fi) scrive qui, e tutti lo mostrano
LIVE = HOME / "risultati" / "training-in-corso.txt"
STATUS = HOME / "stato-training.json"


_STATUS_GUARD = threading.Lock()


def write_status(**st):
    with _STATUS_GUARD:
        try:
            _write_status(st)
        except OSError:
            pass


def _write_status(st):
    try:
        old = json.loads(STATUS.read_text()) if STATUS.exists() else {}
    except ValueError:
        old = {}
    if st.get("fase") not in (None, old.get("fase")) or (st.get("dettaglio") and st.get("dettaglio") != old.get("dettaglio")
                                                      and not str(st.get("dettaglio")).startswith("passo ")):
        try:  # cambi di fase nel registro dal vivo: chi guarda vede anche download, conversione ed esame
            with open(LIVE, "a", encoding="utf-8") as fh:
                fh.write(time.strftime("[%H:%M:%S] ") + "» " + str(st.get("dettaglio") or st.get("fase")) + "\n")
        except OSError:
            pass
    old.update(st, aggiornato=time.strftime("%Y-%m-%dT%H:%M:%S"), pid=os.getpid())
    tmp = STATUS.with_name(f".stato-{os.getpid()}-{threading.get_ident()}.tmp")
    tmp.write_text(json.dumps(old, ensure_ascii=False))
    tmp.replace(STATUS)


def read_status():
    try:
        return json.loads(STATUS.read_text())
    except (OSError, ValueError):
        return {}


def follow_other(prefix="   ", on_status=None, poll=2.0):
    """Mostra dal vivo il training fatto da un altro processo (es. il servizio USB) finche' non finisce."""
    pos = 0
    last = None
    try:
        pos = LIVE.stat().st_size
        for line in LIVE.read_text(encoding="utf-8", errors="replace").splitlines()[-15:]:
            print(prefix + line, flush=True)  # le ultime righe, per capire a che punto e'
    except OSError:
        pass
    while True:
        try:
            with open(LIVE, encoding="utf-8") as fh:
                fh.seek(pos)
                for line in fh:
                    print(prefix + line.rstrip(), flush=True)
                pos = fh.tell()
        except OSError:
            pass
        st = read_status()
        if on_status and st != last:
            on_status(st)
            last = st
        if lock_owner() is None:
            return st
        time.sleep(poll)


def _progress_line(line, st):
    import re
    m = re.search(r"passo (\d+)/(\d+) · loss ([\d.]+) · mancano ~(\d+) min", line)
    if m:
        k, n = int(m.group(1)), int(m.group(2))
        st.update(fase="addestro", progresso=round(k / n, 3), dettaglio=f"passo {k}/{n} · loss {m.group(3)} · mancano ~{m.group(4)} min")
        return True
    if "loss valid" in line or "esempi:" in line or "training incrementale" in line or "modello pronto" in line:
        st["dettaglio"] = line.split("] ", 1)[-1][:160]
        return True
    return False


def train_once(base, epochs=None, full=False, on_line=None, on_state=None, who="finestra"):
    """Come _train_once, ma con l'avanzamento scritto per tutti (finestra del Mac, servizio USB, app)."""
    if not _lock():
        return BUSY
    try:
        return _train_logged(base, epochs, full, on_line, on_state, who)
    finally:
        _unlock()


def _train_logged(base, epochs, full, on_line, on_state, who):
    LIVE.parent.mkdir(parents=True, exist_ok=True)
    LIVE.write_text("")
    st = {"fase": "addestro", "dettaglio": "preparo il training (carico il modello: qualche minuto)…", "progresso": 0.0, "chi": who}
    write_status(**st)
    last = [0.0]

    def line_cb(line):
        try:
            with open(LIVE, "a", encoding="utf-8") as fh:
                fh.write(line + "\n")
        except OSError:
            pass
        if _progress_line(line, st) and time.time() - last[0] > 5:
            write_status(**st)
            last[0] = time.time()
        if on_line:
            on_line(line)

    def state_cb(state):
        if state == "converting":
            st.update(fase="converto", dettaglio="preparo il modello per l'iPhone (MLX 4-bit)", progresso=1.0)
            write_status(**st)
        if on_state:
            on_state(state)

    try:
        res = _train_once(base, epochs, full, line_cb, state_cb)
    except Exception as e:  # noqa: BLE001 - lo stato non deve restare "addestro" per sempre
        res = f"training fallito: {e}"
    if res == "nuovo":
        write_status(fase="pronto", dettaglio="modello nuovo pronto: ricollega l'iPhone per riceverlo", progresso=1.0)
    elif res == "niente":
        write_status(fase="fatto", dettaglio="niente di nuovo da imparare", progresso=1.0)
    else:
        write_status(fase="errore", dettaglio=res)
    return res


def _train_once(base, epochs=None, full=False, on_line=None, on_state=None):
    """Addestra e prepara il modello per l'iPhone. Ritorna "nuovo", "niente" o un messaggio d'errore.
    - nessun modello addestrato (o full): da `base` su tutti gli esempi, 1 passata;
    - altrimenti: dal modello gia' addestrato, SOLO sugli esempi mai visti, 2 passate."""
    if not _lock():
        return BUSY
    try:
        pending = all_hashes()
        data_dir, start_from, old_base = DATA, base, None
        if TRAINED.exists() and not full:
            new = new_lines()
            if not new:
                return "niente"
            try:
                old_base = json.loads((TRAINED / "canaliai.json").read_text()).get("base")
            except Exception:  # noqa: BLE001
                old_base = None
            data_dir = HOME / "dati-nuovi"
            shutil.rmtree(data_dir, ignore_errors=True)
            data_dir.mkdir(parents=True)
            # ripasso: insieme ai nuovi, una parte degli esempi gia' imparati (anche gli iniziali, formato perfetto),
            # cosi' il modello non dimentica cio' che sapeva fare; valid fisso per confrontare le loss tra un giro e l'altro
            import random
            fresh = set(new)
            old = [l for f in sorted(DATA.glob("*.jsonl")) if "valid" not in f.name
                   for l in open(f, encoding="utf-8") if l.strip() and l.strip() not in fresh]
            replay = random.Random(len(new)).sample(old, min(len(old), max(8, 2 * len(new)), 60))
            (data_dir / "canaliai-train.jsonl").write_text("\n".join(new + replay) + "\n", encoding="utf-8")
            for f in DATA.glob("*valid*.jsonl"):
                shutil.copy(f, data_dir / f.name)
            start_from = str(TRAINED)
            epochs = epochs or 1
            log(f"training incrementale: {len(new)} esempi nuovi + {len(replay)} di ripasso sul modello gia' addestrato")
        elif count_examples() == 0:
            return "nessun esempio da imparare"
        tmp = TRAINED.parent.with_name("canaliai-nuovo")
        shutil.rmtree(tmp, ignore_errors=True)
        cmd = [sys.executable, "-u", str(HERE / "train_torch.py"), "--model", start_from,
               "--data", str(data_dir), "--out", str(tmp),
               "--epochs", str(epochs or (2 if start_from != base else 1))]
        log("training avviato:", " ".join(cmd))
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
        try:
            for line in proc.stdout:
                line = line.rstrip()
                if on_line:
                    try:
                        on_line(line)
                    except Exception:  # noqa: BLE001 - mai fermare il training per un problema di visualizzazione
                        pass
                print("   train>", line, flush=True)
        finally:
            if proc.poll() is None and sys.exc_info()[0] is not None:
                proc.kill()
        if proc.wait() != 0 or not (tmp / "merged" / "config.json").exists():
            return "training fallito: guarda il log sopra"
        if old_base:  # incrementale: mantieni il nome del modello base originale
            try:
                meta = json.loads((tmp / "merged" / "canaliai.json").read_text())
                meta["base"] = old_base
                (tmp / "merged" / "canaliai.json").write_text(json.dumps(meta))
            except Exception:  # noqa: BLE001
                pass
        shutil.rmtree(TRAINED.parent, ignore_errors=True)
        tmp.rename(TRAINED.parent)
        (TRAINED.parent / "imparati.json").write_text(json.dumps(sorted(pending)))
        add_adapter(TRAINED.parent / "adapter", fresh=(start_from == base), base=old_base or base)
        if on_state:
            on_state("converting")
        if not export_for_phone():
            return "conversione per l'iPhone fallita"
        return "nuovo"
    finally:
        _unlock()


START = HERE.parent / "modello-iniziale"   # addestramento gia' fatto da Claude (adattatore LoRA, pochi MB)


def bootstrap(base):
    """Prima volta: modello base + addestramento iniziale gia' fatto -> si parte da un modello migliore.
    Ritorna True se ha creato il modello addestrato."""
    adapter = START / "adapter"
    if TRAINED.exists():
        return False
    if not (adapter / "adapter_config.json").exists():
        log(f"modello di partenza non trovato in {adapter}: si addestra dal modello base")
        return False
    try:
        want = json.loads((adapter / "adapter_config.json").read_text()).get("base_model_name_or_path", "")
    except Exception:  # noqa: BLE001
        want = ""
    if want and want.split("/")[-1].lower() != base.split("/")[-1].lower():
        log(f"addestramento iniziale fatto per {want}, il base e' {base}: lo salto")
        return False
    if not _lock():
        return False
    try:
        LIVE.parent.mkdir(parents=True, exist_ok=True)
        LIVE.write_text("preparo il modello di partenza (la prima volta scarica ~4.5 GB)…\n")
        write_status(fase="preparo", dettaglio="preparo il modello di partenza (la prima volta scarica ~4.5 GB)", progresso=0.0)
        log(f"preparo il modello di partenza: {base} + addestramento iniziale (la prima volta scarica ~4.5 GB)…")
        import torch
        from peft import PeftModel
        from transformers import AutoModelForCausalLM, AutoTokenizer
        tok = AutoTokenizer.from_pretrained(base)
        model = AutoModelForCausalLM.from_pretrained(base, dtype=torch.bfloat16)
        # torch_device="cpu": peft sceglierebbe da solo "mps", che sui Mac Intel con scheda AMD si ferma
        model = PeftModel.from_pretrained(model, str(adapter), torch_device="cpu").merge_and_unload()
        tmp = TRAINED.parent.with_name("canaliai-nuovo")
        shutil.rmtree(tmp, ignore_errors=True)
        model.save_pretrained(tmp / "merged", safe_serialization=True)
        tok.save_pretrained(tmp / "merged")
        info = {}
        try:
            info = json.loads((START / "info.json").read_text())
        except Exception:  # noqa: BLE001
            pass
        (tmp / "merged" / "canaliai.json").write_text(json.dumps(
            {"base": base, "examples": info.get("examples"), "valid_loss": info.get("valid_loss"),
             "date": info.get("date", time.strftime("%Y-%m-%d %H:%M")), "start": "modello-iniziale"}))
        # gli esempi gia' imparati dall'addestramento iniziale non si rifanno
        known = info.get("learned", [])
        (tmp / "imparati.json").write_text(json.dumps(sorted(set(known))))
        del model
        shutil.rmtree(TRAINED.parent, ignore_errors=True)
        tmp.rename(TRAINED.parent)
        add_adapter(adapter, fresh=True, base=base)
        log("modello di partenza pronto")
        write_status(fase="converto", dettaglio="preparo il modello per l'iPhone (MLX 4-bit, qualche minuto)", progresso=1.0)
        export_for_phone()
        write_status(fase="pronto", dettaglio="modello di partenza pronto", progresso=1.0)
    except Exception as e:  # noqa: BLE001
        import traceback
        tb = traceback.format_exc()
        log(f"modello di partenza non riuscito ({e}): si addestra dal modello base\n{tb}")
        try:
            with open(LIVE, "a", encoding="utf-8") as fh:
                fh.write(f"modello di partenza non riuscito: {e}\n{tb}\n")
            (HOME / "risultati" / "errore-modello-partenza.txt").write_text(tb, encoding="utf-8")
        except OSError:
            pass
        return False
    finally:
        _unlock()
    return True


def after_training(exam=3):
    """Dopo ogni training: esame del modello (stessi argomenti ogni volta) e file risultato sulla Scrivania.
    Col lucchetto: se un altro processo sta gia' facendo esame o training, non ne parte un secondo."""
    if not _lock():
        log("esame gia' in corso da un altro processo: lo salto")
        return False
    try:
        if exam and TRAINED.exists():
            write_status(fase="esame", dettaglio=f"esame del modello: {exam} video di prova (qualche minuto)", progresso=1.0)
            log(f"esame del modello ({exam} video, stessi argomenti ogni volta)…")
            p = subprocess.Popen([sys.executable, "-u", str(HERE / "palestra.py"), "esame", "-n", str(exam), "--modello", str(TRAINED)],
                                 stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1,
                                 env=dict(os.environ, CANALIAI_LUCCHETTO_MIO="1"))
            for line in p.stdout:
                print(line, end="", flush=True)
                try:
                    with open(LIVE, "a", encoding="utf-8") as fh:
                        fh.write(line)
                except OSError:
                    pass
            p.wait()
        subprocess.run([sys.executable, str(HERE / "report.py")])
        score = ""
        try:
            score = json.loads((HOME / "risultati" / "esame.json").read_text()).get("score", "")
        except (OSError, ValueError):
            pass
        try:
            make_package()
        except Exception as e:  # noqa: BLE001
            log(f"pacchetto per Claude non creato ({e})")
        write_status(fase="fatto", dettaglio=(f"finito: esame {score} video perfetti. " if score else "finito. ")
                     + "Sulla Scrivania c'e' CanaliAI-per-Claude.zip: mandalo a Claude",
                     progresso=1.0, esame=score or None)
        return True
    finally:
        _unlock()


def _lines():
    out = []
    for f in sorted(DATA.glob("*.jsonl")):
        with open(f, encoding="utf-8") as fh:
            out += [l.strip() for l in fh if l.strip()]
    return out


def _h(line):
    import hashlib
    return hashlib.sha1(line.encode()).hexdigest()


def all_hashes():
    return {_h(l) for l in _lines()}


def new_lines():
    try:
        known = set(json.loads((TRAINED.parent / "imparati.json").read_text()))
    except Exception:  # noqa: BLE001
        known = set()
        # primo modello addestrato con la versione precedente: aveva visto gli esempi iniziali
        known |= {_h(l) for f in DATA.glob("seed-*.jsonl") for l in open(f, encoding="utf-8") if l.strip()}
    return [l for l in _lines() if _h(l) not in known]


def count_examples():
    n = 0
    for f in DATA.glob("*.jsonl"):
        with open(f, encoding="utf-8") as fh:
            n += sum(1 for l in fh if l.strip())
    return n


# ---------------------------------------------------------------- HTTP

class Server(ThreadingHTTPServer):
    daemon_threads = True


def make_handler(app):
    class H(BaseHTTPRequestHandler):
        server_version = "CanaliAI-PC/" + VERSION

        def log_message(self, fmt, *args):
            pass

        def send_json(self, code, obj):
            body = json.dumps(obj, ensure_ascii=False).encode()
            self.send_response(code)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def authorized(self):
            auth = self.headers.get("Authorization", "")
            key = self.headers.get("X-CanaliAI-Key", "")
            got = auth[7:].strip() if auth.lower().startswith("bearer ") else key.strip()
            if secrets.compare_digest(got, app.code):
                return True
            self.send_json(401, {"error": {"message": "codice di abbinamento errato"}})
            return False

        def body(self):
            n = int(self.headers.get("Content-Length") or 0)
            if n > MAX_BODY:
                raise ValueError("richiesta troppo grande")
            return self.rfile.read(n) if n else b""

        def do_GET(self):
            path = self.path.split("?")[0].rstrip("/")
            if path.startswith("/gui"):
                import gui
                return gui.handle(self, app, "GET", path)
            if path in ("", "/info"):
                return self.send_json(200, {"app": "canaliai-pc", "version": VERSION, "name": socket.gethostname(),
                                            "model": app.model_name(), "training": app.trainer.state})
            if not self.authorized():
                return
            if path == "/v1/models":
                return self.send_json(200, {"object": "list", "data": [{"id": app.model_name(), "object": "model"}]})
            if path == "/train/status":
                return self.send_json(200, app.trainer.status())
            if path == "/model/files":
                return self.send_json(200, {"name": phone_model_name(app.trainer.trained_base()), "files": phone_files()})
            if path.startswith("/model/file/"):
                return self.send_model_file(path[len("/model/file/"):])
            self.send_json(404, {"error": {"message": "non trovato"}})

        def send_model_file(self, name):
            allowed = {f["name"] for f in phone_files()}
            if name not in allowed:
                return self.send_json(404, {"error": {"message": "file non trovato"}})
            f = PHONE / name
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(f.stat().st_size))
            self.end_headers()
            with open(f, "rb") as fh:
                shutil.copyfileobj(fh, self.wfile, 4 * 1024 * 1024)
            log(f"inviato all'iPhone: {name}")

        def do_POST(self):
            path = self.path.split("?")[0].rstrip("/")
            if path.startswith("/gui"):
                import gui
                return gui.handle(self, app, "POST", path)
            if not self.authorized():
                return
            try:
                raw = self.body()
                if path == "/v1/chat/completions":
                    return self.chat(json.loads(raw or b"{}"))
                if path == "/train/data":
                    return self.receive_data(raw)
                if path == "/train/start":
                    opts = json.loads(raw or b"{}")
                    if app.trainer.state == "running" or lock_held():
                        return self.send_json(409, {"error": {"message": "training gia' in corso"}})
                    if count_examples() == 0:
                        return self.send_json(400, {"error": {"message": "nessun dato: invia prima i dati dall'app"}})
                    app.trainer.start(app, opts.get("base"), opts.get("epochs"), bool(opts.get("full")))
                    return self.send_json(200, app.trainer.status())
                self.send_json(404, {"error": {"message": "non trovato"}})
            except Exception as e:  # noqa: BLE001 - l'app deve sempre ricevere JSON
                log("errore:", e)
                self.send_json(500, {"error": {"message": str(e)}})

        def receive_data(self, raw):
            good = []
            for line in raw.decode("utf-8").splitlines():
                line = line.strip()
                if not line:
                    continue
                obj = json.loads(line)
                msgs = obj.get("messages")
                if isinstance(msgs, list) and msgs and msgs[-1].get("role") == "assistant":
                    good.append(json.dumps({"messages": msgs}, ensure_ascii=False))
            DATA.mkdir(parents=True, exist_ok=True)
            # l'app manda sempre tutto lo storico: sostituisce il file precedente
            (DATA / "canaliai-training.jsonl").write_text("\n".join(good) + "\n", encoding="utf-8")
            log(f"ricevuti {len(good)} esempi dall'app (totale {count_examples()})")
            self.send_json(200, {"received": len(good), "examples": count_examples()})

        def chat(self, req):
            if app.trainer.state == "running" and not app.backend:
                return self.send_json(503, {"error": {"message": "il PC sta addestrando il modello, riprova dopo"}})
            if app.backend:
                return self.proxy(req)
            content, p, c = app.model.chat(req.get("messages", []), req.get("temperature", 0.7), req.get("max_tokens", 1200))
            self.send_json(200, {
                "id": "chatcmpl-" + uuid.uuid4().hex[:12], "object": "chat.completion", "created": int(time.time()),
                "model": app.model_name(),
                "choices": [{"index": 0, "finish_reason": "stop", "message": {"role": "assistant", "content": content}}],
                "usage": {"prompt_tokens": p, "completion_tokens": c, "total_tokens": p + c}})

        def proxy(self, req):
            if app.backend_model:
                req["model"] = app.backend_model
            r = urlreq.Request(app.backend.rstrip("/") + "/chat/completions", data=json.dumps(req).encode(),
                               headers={"Content-Type": "application/json"})
            with urlreq.urlopen(r, timeout=900) as resp:
                data = resp.read()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

    return H


class App:
    def __init__(self, a):
        self.code = pairing_code()
        self.backend = a.backend
        self.backend_model = a.backend_model
        self.model = LocalModel(TRAINED if TRAINED.exists() and not a.base_only else a.base)
        self.trainer = Trainer(a.base)

    def model_name(self):
        return self.backend_model or ("proxy" if self.backend else self.model.name())


def seed_data():
    DATA.mkdir(parents=True, exist_ok=True)
    for f in (HERE.parent / "data").glob("seed-*.jsonl"):
        dst = DATA / f.name
        if not dst.exists():
            shutil.copy(f, dst)


def advertise(port, ip):
    try:
        from zeroconf import ServiceInfo, Zeroconf
    except ImportError:
        log("zeroconf non installato: l'app non mi trovera' da sola (inserisci l'indirizzo a mano)")
        return None
    host = socket.gethostname().split(".")[0] or "PC"
    info = ServiceInfo("_canaliai._tcp.local.", f"{host}._canaliai._tcp.local.",
                       addresses=[socket.inet_aton(ip)], port=port,
                       properties={"ip": ip, "port": str(port), "v": VERSION, "path": "/v1"},
                       server=f"{host}.local.")
    zc = Zeroconf()
    zc.register_service(info, allow_name_change=True)
    return zc, info


def auto_train(a):
    """--auto: modello di partenza, training degli esempi nuovi, esame e risultato (o segue il servizio USB)."""
    for _ in range(3):
        if lock_owner() is not None:
            log("il servizio del cavo USB sta gia' lavorando: ti mostro qui l'avanzamento dal vivo")
            follow_other()
            log("il servizio USB ha finito")
        made = bootstrap(a.base)
        res = None
        if not TRAINED.exists() or new_lines():
            n = len(new_lines()) if TRAINED.exists() else count_examples()
            log(f"{n} esempi da imparare: addestro adesso (puoi lasciare il Mac da solo; finito, scrivo il risultato)")
            res = train_once(a.base)
            if res == BUSY:
                continue  # l'ha preso il servizio USB un attimo prima: lo seguo e ricontrollo
            if res not in ("nuovo", "niente"):
                log(res)
                subprocess.run([sys.executable, str(HERE / "report.py"), "--errore", res])
            else:
                after_training(a.esame)
        elif made or not (HOME / "risultati" / "esame.json").exists():
            after_training(a.esame)
        else:
            log("modello gia' aggiornato: niente da addestrare")
            subprocess.run([sys.executable, str(HERE / "report.py")])
        break


# ---- la catena degli adattatori LoRA: base + 01 + 02 + ... = il modello addestrato.
#      Sono piccoli (~30 MB l'uno): li si manda a Claude, che li unisce al base e mette il modello dentro l'app.
ADAPTERS = MODELS / "adattatori"


def _chain():
    try:
        return json.loads((ADAPTERS / "catena.json").read_text())
    except (OSError, ValueError):
        return {"base": None, "ordine": []}


def add_adapter(src, fresh, base):
    try:
        ch = {"base": base, "ordine": []} if fresh else _chain()
        if fresh:
            shutil.rmtree(ADAPTERS, ignore_errors=True)
        ADAPTERS.mkdir(parents=True, exist_ok=True)
        name = f"{len(ch['ordine']) + 1:02d}"
        shutil.copytree(src, ADAPTERS / name, dirs_exist_ok=True)
        ch["base"] = ch.get("base") or base
        ch["ordine"].append({"nome": name, "data": time.strftime("%Y-%m-%d %H:%M"), "esempi": count_examples()})
        (ADAPTERS / "catena.json").write_text(json.dumps(ch, indent=1))
    except Exception as e:  # noqa: BLE001
        log(f"adattatore non salvato nella catena ({e})")


def make_package():
    """~/Desktop/CanaliAI-per-Claude.zip: adattatori LoRA in ordine + risultato + esame. Pochi MB: si manda in chat."""
    import zipfile
    ch = _chain()
    items = [(ADAPTERS / o["nome"], o["nome"]) for o in ch.get("ordine", []) if (ADAPTERS / o["nome"]).exists()]
    if not items and (TRAINED.parent / "adapter" / "adapter_config.json").exists():
        # addestrato con la versione di prima (senza catena): vale il suo adattatore, se e' partito dal modello base
        try:
            meta = json.loads((TRAINED / "canaliai.json").read_text())
        except (OSError, ValueError):
            meta = {}
        if meta.get("start") != "modello-iniziale":
            items = [(TRAINED.parent / "adapter", "01")]
            ch = {"base": meta.get("base") or "Qwen/Qwen3.5-2B", "ordine": [{"nome": "01", "data": meta.get("date")}]}
    if not items:
        return None, "nessun modello addestrato da mandare (addestra prima)"
    desk = Path.home() / "Desktop"
    out = (desk if desk.exists() else HOME) / "CanaliAI-per-Claude.zip"
    try:
        out.unlink(missing_ok=True)
        z = zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED)
    except OSError:
        out = HOME / "CanaliAI-per-Claude.zip"
        z = zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED)
    with z:
        z.writestr("catena.json", json.dumps(ch, indent=1))
        for d, name in items:
            for f in sorted(d.iterdir()):
                if f.is_file():
                    z.write(f, f"adattatori/{name}/{f.name}")
        for f, arc in ((TRAINED / "canaliai.json", "modello.json"), (HOME / "risultati" / "esame.json", "esame.json"),
                       (HOME / "risultati" / "ultimo-risultato.txt", "risultato.txt"),
                       (TRAINED.parent / "imparati.json", "imparati.json")):
            if f.exists():
                z.write(f, arc)
    mb = out.stat().st_size / 2**20
    log(f"pacchetto per Claude pronto: {out} ({mb:.0f} MB)")
    return out, f"{out} ({mb:.0f} MB)"


def export_locked():
    """Conversione per l'iPhone col lucchetto (mai due insieme, mai mentre si addestra)."""
    if not _lock():
        return False
    try:
        write_status(fase="converto", dettaglio="preparo il modello per l'iPhone (MLX 4-bit, qualche minuto)", progresso=1.0)
        ok = export_for_phone()
        write_status(fase="pronto" if ok else "errore",
                     dettaglio="modello per l'iPhone pronto" if ok else "conversione per l'iPhone non riuscita")
        return ok
    finally:
        _unlock()


def _already_running(port):
    try:
        with urlreq.urlopen(f"http://127.0.0.1:{port}/info", timeout=2) as r:
            return json.loads(r.read()).get("app") == "canaliai-pc"
    except Exception:  # noqa: BLE001
        return False


def main():
    ap = argparse.ArgumentParser(description="CanaliAI PC")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--base", default=os.environ.get("BASE", "Qwen/Qwen3.5-2B"),
                    help="modello base Hugging Face (uno solo: Qwen/Qwen3.5-2B, lo stesso che gira sull iPhone)")
    ap.add_argument("--base-only", action="store_true", help="ignora il modello addestrato")
    ap.add_argument("--backend", default="", help="inoltra le risposte a un altro server, es. http://localhost:8080/v1 (llama.cpp)")
    ap.add_argument("--backend-model", default="")
    ap.add_argument("--preload", action="store_true", help="carica subito il modello invece che alla prima richiesta")
    ap.add_argument("--gui", action="store_true", help="apre la finestra dell'app CanaliAI PC (al posto del Terminale)")
    ap.add_argument("--auto", action="store_true",
                    help="all'avvio: modello di partenza, training se ci sono esempi nuovi, esame e file risultato")
    ap.add_argument("--esame", type=int, default=int(os.environ.get("CANALIAI_ESAME", "3")), help="video d'esame dopo il training (0 = niente)")
    a = ap.parse_args()

    seed_data()
    if a.gui and _already_running(a.port):  # e' gia' acceso: apro solo la finestra
        import gui
        gui.open_window(f"http://127.0.0.1:{a.port}/gui", keep_alive=False)
        return
    if a.auto and not a.backend and not a.gui:
        auto_train(a)
    app = App(a)
    app.port = a.port
    if TRAINED.exists() and not phone_files():  # training finito con la versione precedente
        threading.Thread(target=export_locked, daemon=True).start()
    ip = lan_ip()
    srv = Server(("0.0.0.0", a.port), make_handler(app))
    zc = advertise(a.port, ip)
    print("\n" + "=" * 56)
    print("  CanaliAI PC e' acceso")
    print(f"  Indirizzo:  http://{ip}:{a.port}/v1")
    print(f"  CODICE DI ABBINAMENTO:  {app.code}")
    print(f"  Modello:    {app.model_name()}")
    print(f"  Cartella:   {HOME}")
    print("  Sull'iPhone: Impostazioni > PC collegato > scegli questo PC")
    print("  Il PC addestra soltanto: l'AI gira sull'iPhone.")
    print("  Lascia questa finestra aperta. Ctrl+C per spegnere.")
    print("=" * 56 + "\n", flush=True)
    if a.preload and not a.backend:
        threading.Thread(target=app.model.load, daemon=True).start()
    if not a.backend:  # se intanto addestra il servizio USB (iPhone collegato col cavo), lo vedi in questa finestra
        def watch():
            while True:
                if lock_owner() is not None:
                    log("iPhone col cavo: il servizio USB ha iniziato ad addestrare. Avanzamento:")
                    st = follow_other(prefix="   [cavo] ")
                    log(f"training col cavo finito: {st.get('dettaglio', '')}")
                time.sleep(5)
        threading.Thread(target=watch, daemon=True).start()
    if a.gui:  # finestra nel thread principale (lo vuole macOS); server e training dietro
        import gui
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        if a.auto and not a.backend:
            def bg():
                auto_train(a)
                if TRAINED.exists():
                    app.model = LocalModel(TRAINED)
            threading.Thread(target=bg, daemon=True).start()
        gui.start_phone_watch()
        gui.open_window(f"http://127.0.0.1:{a.port}/gui")
        if zc:
            zc[0].unregister_service(zc[1])
        return
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        if zc:
            zc[0].unregister_service(zc[1])
            zc[0].close()
        log("spento")


if __name__ == "__main__":
    main()
