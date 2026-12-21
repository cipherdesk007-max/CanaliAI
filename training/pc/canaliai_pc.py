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
from urllib import request as urlreq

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
        elif getattr(torch.backends, "mps", None) and torch.backends.mps.is_available():
            self.device, dtype = "mps", torch.float16
        else:
            self.device, dtype = "cpu", torch.float32
            torch.set_num_threads(max(1, os.cpu_count() or 1))
        log(f"carico il modello {self.path} su {self.device}… (la prima volta lo scarica)")
        self.tok = AutoTokenizer.from_pretrained(self.path)
        self.model = AutoModelForCausalLM.from_pretrained(self.path, torch_dtype=dtype).to(self.device).eval()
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
                if getattr(torch.backends, "mps", None) and torch.backends.mps.is_available():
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


def _lock():
    """Un solo addestramento alla volta sul Mac (server Wi-Fi e cavo USB usano le stesse cartelle)."""
    HOME.mkdir(parents=True, exist_ok=True)
    try:
        pid = int(LOCK.read_text().strip())
        os.kill(pid, 0)
        if pid != os.getpid():
            return False
    except (OSError, ValueError):
        pass
    LOCK.write_text(str(os.getpid()))
    return True


def _unlock():
    try:
        if LOCK.read_text().strip() == str(os.getpid()):
            LOCK.unlink()
    except OSError:
        pass


def train_once(base, epochs=None, full=False, on_line=None, on_state=None):
    """Addestra e prepara il modello per l'iPhone. Ritorna "nuovo", "niente" o un messaggio d'errore.
    - nessun modello addestrato (o full): da `base` su tutti gli esempi, 1 passata;
    - altrimenti: dal modello gia' addestrato, SOLO sugli esempi mai visti, 2 passate."""
    if not _lock():
        return "un altro addestramento e' gia' in corso su questo Mac"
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
            (data_dir / "canaliai-training.jsonl").write_text("\n".join(new) + "\n", encoding="utf-8")
            start_from = str(TRAINED)
            log(f"training incrementale: {len(new)} esempi nuovi sul modello gia' addestrato")
        elif count_examples() == 0:
            return "nessun esempio da imparare"
        tmp = TRAINED.parent.with_name("canaliai-nuovo")
        shutil.rmtree(tmp, ignore_errors=True)
        cmd = [sys.executable, "-u", str(HERE / "train_torch.py"), "--model", start_from,
               "--data", str(data_dir), "--out", str(tmp),
               "--epochs", str(epochs or (2 if start_from != base else 1))]
        log("training avviato:", " ".join(cmd))
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
        for line in proc.stdout:
            line = line.rstrip()
            if on_line:
                on_line(line)
            print("   train>", line, flush=True)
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
        if on_state:
            on_state("converting")
        if not export_for_phone():
            return "conversione per l'iPhone fallita"
        return "nuovo"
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
                    if app.trainer.state == "running":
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


def main():
    ap = argparse.ArgumentParser(description="CanaliAI PC")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--base", default=os.environ.get("BASE", "Qwen/Qwen3-1.7B"),
                    help="modello base Hugging Face (Mac Intel: Qwen/Qwen3-0.6B o Qwen/Qwen3-1.7B)")
    ap.add_argument("--base-only", action="store_true", help="ignora il modello addestrato")
    ap.add_argument("--backend", default="", help="inoltra le risposte a un altro server, es. http://localhost:8080/v1 (llama.cpp)")
    ap.add_argument("--backend-model", default="")
    ap.add_argument("--preload", action="store_true", help="carica subito il modello invece che alla prima richiesta")
    a = ap.parse_args()

    seed_data()
    app = App(a)
    if TRAINED.exists() and not phone_files():  # training finito con la versione precedente
        threading.Thread(target=export_for_phone, daemon=True).start()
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
