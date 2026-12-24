#!/usr/bin/env python3
"""CanaliAI via cavo USB: il Mac legge e scrive nella cartella dell'app sull'iPhone.

  python usb_sync.py stato                 # trova iPhone e app
  python usb_sync.py dati                  # copia sul Mac i dati di training (dai tuoi video migliori)
  python usb_sync.py configura [--client-id ID]   # scrive le impostazioni pronte nell'app
  python usb_sync.py modello CARTELLA_MLX  # copia un modello MLX dentro l'app (Documents/Models)
  python usb_sync.py tutto                 # dati -> training (solo esempi nuovi) -> MLX -> modello + impostazioni nell'iPhone
  python usb_sync.py auto                  # resta acceso: ogni volta che colleghi l'iPhone fa "tutto" da solo

Prima volta: collega l'iPhone col cavo, sbloccalo e tocca "Autorizza" su "Vuoi autorizzare questo computer?".
Funziona con l'app installata con Sideloadly/AltStore (anche con LiveContainer, cercando dentro i suoi dati).
"""
import argparse, asyncio, json, os, subprocess, sys, time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
if __name__ == "__main__":
    import _python_giusto
    _python_giusto.assicura()

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
HOME = Path(os.environ.get("CANALIAI_HOME", Path.home() / "CanaliAI-PC"))
DATA = HOME / "dati"
MODELS = HOME / "modelli"


def log(*a):
    print(time.strftime("[%H:%M:%S]"), *a, flush=True)


# ---------------------------------------------------------------- dati di training (stessa logica dell'app)

def compact(obj):
    return json.dumps(obj, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def training_lines(db):
    """Ricostruisce gli esempi come AppStore.exportTrainingData: versione finale dei video,
    solo quelli pronti/pubblicati e almeno alla mediana delle visualizzazioni del canale."""
    lines = []
    for ch in db.get("channels", []):
        mine = [p for p in db.get("projects", []) if p.get("channelId") == ch.get("id")
                and p.get("status") in ("uploaded", "rendered")]
        views = sorted(p["views"] for p in mine if p.get("views") is not None)
        median = views[len(views) // 2] if views else 0
        old = time.time() - 3 * 86400
        for p in mine:
            v = p.get("views")
            if v is None or v < median or _date(p.get("createdAt")) > old:
                continue
            prompts = p.get("prompts") or {}
            shots = p.get("shots") or []
            if "Sceneggiatore" in prompts:
                ans = {"description": p.get("description", ""), "lines": [s.get("narration", "") for s in shots],
                       "tags": p.get("tags", []), "youtubeTitle": p.get("youtubeTitle", "")}
                lines.append(msg(prompts["Sceneggiatore"], ans))
            if "Regista" in prompts:
                lines.append(msg(prompts["Regista"], direction(shots)))
            titles = p.get("chapters") or []
            if p.get("kind") == "long" and titles:
                if "Scaletta" in prompts:
                    desc = p.get("description", "").split("\n\nCapitoli:\n")[0]
                    desc = desc.replace("\n\nVideo creato con animazioni 3D generate e voce sintetica.", "")
                    lines.append(msg(prompts["Scaletta"], {"chapters": titles, "description": desc,
                                                           "tags": p.get("tags", []), "youtubeTitle": p.get("youtubeTitle", "")}))
                for i in range(len(titles)):
                    part = [s for s in shots if s.get("chapter") == i]
                    if not part:
                        continue
                    if f"Capitolo {i + 1}" in prompts:
                        lines.append(msg(prompts[f"Capitolo {i + 1}"], {"lines": [s.get("narration", "") for s in part]}))
                    if f"Regia {i + 1}" in prompts:
                        lines.append(msg(prompts[f"Regia {i + 1}"], direction(part)))
    return lines


def _date(v):
    """createdAt dell'app: secondi dal 2001 (JSONEncoder di default) o testo ISO."""
    if isinstance(v, (int, float)):
        return v + 978307200
    try:
        from datetime import datetime
        return datetime.fromisoformat(str(v).replace("Z", "+00:00")).timestamp()
    except ValueError:
        return time.time()


def chat_lines(messages):
    out = []
    for m in messages:
        rec, ans = m.get("record"), m.get("answer")
        if not rec or not ans or m.get("rating") == -1:
            continue
        if m.get("rating") != 1:  # come ChatStore.trainingExamples: solo le risposte approvate con 👍
            continue
        out.append(json.dumps({"messages": [{"role": "system", "content": rec.get("system", "")},
                                            {"role": "user", "content": rec.get("prompt", "")},
                                            {"role": "assistant", "content": ans}]}, ensure_ascii=False))
    return out


def direction(shots):
    return {"shots": [{"hero": s.get("hero"), "style": s.get("style"), "subtitle": s.get("subtitle", ""),
                       "title": s.get("title", "")} for s in shots]}


def msg(rec, answer):
    return compact({"messages": [{"role": "system", "content": rec.get("system", "")},
                                 {"role": "user", "content": rec.get("prompt", "")},
                                 {"role": "assistant", "content": compact(answer)}]})


# ---------------------------------------------------------------- iPhone via USB

class Phone:
    def __init__(self, quiet=False):
        self.quiet = quiet
        self.lockdown = None
        self.bundle = None
        self.root = None        # percorso della cartella Documents dell'app dentro il servizio AFC
        self.afc = None

    async def connect(self):
        try:
            from pymobiledevice3.lockdown import create_using_usbmux
            from pymobiledevice3.services.installation_proxy import InstallationProxyService
        except ImportError:
            sys.exit("Manca pymobiledevice3: avvia prima CanaliAI-PC.command (lo installa) o `pip install pymobiledevice3`.")
        try:
            self.lockdown = await create_using_usbmux()
        except Exception as e:  # noqa: BLE001
            sys.exit(f"iPhone non trovato via USB ({e}). Collega il cavo, sblocca il telefono e tocca 'Autorizza'.")
        name = self.lockdown.all_values.get("DeviceName", "iPhone")
        ver = self.lockdown.all_values.get("ProductVersion", "?")
        if not self.quiet:
            log(f"collegato: {name} (iOS {ver})")
        apps = await InstallationProxyService(lockdown=self.lockdown).get_apps(application_type="User")
        canali = [b for b, info in apps.items() if info.get("CFBundleExecutable") == "CanaliAI"
                  or "canaliai" in b.lower()]
        live = [b for b, info in apps.items() if "livecontainer" in (info.get("CFBundleExecutable", "") + b).lower()]
        for b in canali + live:
            if await self._open(b, b in live):
                return self
        sys.exit("App CanaliAI non trovata sull'iPhone (aprila almeno una volta dopo averla installata).")

    async def _open(self, bundle, inside_live):
        from pymobiledevice3.services.house_arrest import HouseArrestService
        for documents_only in (False, True):
            try:
                afc = await HouseArrestService.create(self.lockdown, bundle, documents_only=documents_only)
            except Exception:  # noqa: BLE001
                continue
            base = "/Documents" if not documents_only else "/"
            if inside_live:  # LiveContainer: i dati delle app ospiti stanno in Documents/Data/Application/<id>/Documents
                found = await self._find_live(afc, base)
                if not found:
                    await afc.close()
                    continue
                base = found
            self.afc, self.bundle, self.root = afc, bundle, base.rstrip("/") or "/"
            if not self.quiet:
                log(f"cartella dell'app: {bundle} {self.root}{' (LiveContainer)' if inside_live else ''}")
            return True
        return False

    async def _find_live(self, afc, base):
        apps_dir = base.rstrip("/") + "/Data/Application"
        try:
            ids = await afc.listdir(apps_dir)
        except Exception:  # noqa: BLE001
            return None
        for i in ids:
            cand = f"{apps_dir}/{i}/Documents"
            if await afc.exists(cand + "/canaliai.json"):
                return cand
        return None

    def path(self, rel):
        return (self.root.rstrip("/") + "/" + rel.lstrip("/")) if self.root != "/" else "/" + rel.lstrip("/")

    async def read(self, rel):
        return await self.afc.get_file_contents(self.path(rel))

    async def write(self, rel, data):
        parent = rel.rsplit("/", 1)[0] if "/" in rel else ""
        if parent:
            await self.afc.makedirs(self.path(parent))
        await self.afc.set_file_contents(self.path(rel), data)

    async def push_dir(self, local, rel):
        local = Path(local)
        await self.afc.makedirs(self.path(rel))
        for f in sorted(local.iterdir()):
            if f.is_file():
                size = f.stat().st_size
                log(f"  invio {f.name} ({size / 2**20:.0f} MB)")
                await self.afc.push(str(f), self.path(f"{rel}/{f.name}"))

    async def close(self):
        if self.afc:
            await self.afc.close()


# ---------------------------------------------------------------- comandi

async def cmd_status(_):
    p = await Phone().connect()
    try:
        db = json.loads(await p.read("canaliai.json"))
        log(f"canali: {len(db.get('channels', []))} · video: {len(db.get('projects', []))}")
    except Exception:  # noqa: BLE001
        log("l'app non ha ancora dati (canaliai.json)")
    try:
        log("modelli nell'app:", await p.afc.listdir(p.path("Models")))
    except Exception:  # noqa: BLE001
        log("nessun modello locale nell'app")
    await p.close()


async def cmd_log(_):
    p = await Phone().connect()
    try:
        text = (await p.read("canaliai-log.txt")).decode("utf-8", "replace")
        print("\n".join(text.splitlines()[-60:]))
        out = HOME / "registro-iphone.txt"
        HOME.mkdir(parents=True, exist_ok=True)
        out.write_text(text, encoding="utf-8")
        log(f"registro completo salvato in {out}")
    except Exception:  # noqa: BLE001
        log("nessun registro nell'app (canaliai-log.txt)")
    await p.close()


async def cmd_data(_):
    p = await Phone().connect()
    try:
        db = json.loads(await p.read("canaliai.json"))
    except Exception:  # noqa: BLE001
        await p.close()
        sys.exit("L'app non ha ancora video: creane qualcuno, poi riprova.")
    await p.close()
    lines = training_lines(db)
    DATA.mkdir(parents=True, exist_ok=True)
    (DATA / "canaliai-training.jsonl").write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")
    log(f"{len(lines)} esempi dall'iPhone -> {DATA / 'canaliai-training.jsonl'}")
    return len(lines)


def setup_json(a, model_id=None):
    s = {"version": 1, "engine": "mlx" if model_id else None, "mlxModel": model_id,
         "fullAuto": True, "autoUpload": True, "continuous": a.continuous, "everyHours": a.every_hours}
    if a.client_id:
        s["googleClientId"] = a.client_id
    if a.pc_url:
        s.update({"engine": "lan" if not model_id else "mlx", "lanURL": a.pc_url.rstrip("/") + "/v1",
                  "lanModel": "canaliai", "lanKey": a.pc_code or ""})
    return {k: v for k, v in s.items() if v is not None}


async def cmd_setup(a, model_id=None):
    p = await Phone().connect()
    s = setup_json(a, model_id)
    await p.write("canaliai-setup.json", json.dumps(s, indent=2, ensure_ascii=False).encode())
    await p.close()
    log("impostazioni scritte nell'app:", ", ".join(f"{k}={v}" for k, v in s.items() if k != "lanKey"))
    log("chiudi e riapri CanaliAI sull'iPhone: le applica da sola")


async def cmd_model(a):
    src = Path(a.cartella)
    if not (src / "config.json").exists():
        sys.exit(f"{src} non sembra un modello MLX (manca config.json)")
    name = a.nome or src.name
    p = await Phone().connect()
    log(f"copio il modello {name} nell'app (qualche minuto)…")
    await p.push_dir(src, f"Models/{name}")
    await p.close()
    await cmd_setup(a, f"local:{name}")


def phone_name():
    import canaliai_pc as pc
    try:
        base = json.loads((pc.TRAINED / "canaliai.json").read_text()).get("base")
    except Exception:  # noqa: BLE001
        base = None
    return pc.phone_model_name(base or os.environ.get("BASE", "Qwen/Qwen3.5-2B"))


def local_version():
    import canaliai_pc as pc
    try:
        return (pc.PHONE / "canaliai-versione.txt").read_text().strip()
    except OSError:
        return ""


async def push_model(p, name):
    """Copia il modello MLX nell'app in modo sicuro: prima in una cartella temporanea, config.json per ultimo,
    poi lo scambio. Se il cavo si stacca a meta', il modello vecchio resta intatto e funzionante."""
    import canaliai_pc as pc
    tmp = f"Models/.{name}-usb"
    try:
        await p.afc.rm(p.path(tmp), force=True)
    except Exception:  # noqa: BLE001
        pass
    await p.afc.makedirs(p.path(tmp))
    files = sorted((f for f in pc.PHONE.iterdir() if f.is_file()), key=lambda f: (f.name == "config.json", f.name))
    total = sum(f.stat().st_size for f in files)
    log(f"copio il modello {name} nell'iPhone ({total / 2**30:.2f} GB, qualche minuto)…")
    for f in files:
        log(f"  invio {f.name} ({f.stat().st_size / 2**20:.0f} MB)")
        await p.afc.push(str(f), p.path(f"{tmp}/{f.name}"))
    try:
        await p.afc.rm(p.path(f"Models/{name}"), force=True)
    except Exception:  # noqa: BLE001
        pass
    await p.afc.rename(p.path(tmp), p.path(f"Models/{name}"))
    log("modello copiato nell'iPhone")


async def phone_version(p, name):
    try:
        return (await p.read(f"Models/{name}/canaliai-versione.txt")).decode().strip()
    except Exception:  # noqa: BLE001
        return ""


# ---------------------------------------------------------------- dialogo con l'app (file nella cartella dell'app)
# L'app scrive canaliai-richiesta.json ("addestra"); il Mac risponde in canaliai-pc-stato.json e l'app lo mostra dal vivo.
DONE = HOME / "richieste-fatte.json"


async def read_request(p):
    try:
        r = json.loads(await p.read("canaliai-richiesta.json"))
    except Exception:  # noqa: BLE001
        return None
    done = set(json.loads(DONE.read_text())) if DONE.exists() else set()
    return None if r.get("id") in done else r


def mark_done(req):
    if not req:
        return
    done = json.loads(DONE.read_text()) if DONE.exists() else []
    DONE.write_text(json.dumps((done + [req.get("id")])[-50:]))
    LAST_REQ.unlink(missing_ok=True)


LAST_REQ = HOME / "richiesta-addestrata.json"   # richiesta gia' addestrata, il modello aspetta il cavo
FAIL = HOME / "ultimo-errore.json"


def trained_for(req):
    try:
        return bool(req) and json.loads(LAST_REQ.read_text()).get("id") == req.get("id")
    except (OSError, ValueError):
        return False


def data_key(pc):
    import hashlib
    return hashlib.sha1("\n".join(sorted(pc.new_lines())).encode()).hexdigest()


def failed_recently(pc):
    """Dopo un errore non si riprova ogni minuto: solo con dati nuovi, una richiesta dall'app o dopo 6 ore."""
    try:
        f = json.loads(FAIL.read_text())
        return f.get("dati") == data_key(pc) and time.time() - f.get("quando", 0) < 6 * 3600
    except (OSError, ValueError):
        return False


def push_lock():
    import fcntl
    fd = os.open(HOME / "invio-iphone.lock", os.O_RDWR | os.O_CREAT, 0o644)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return fd
    except OSError:
        os.close(fd)
        return None


async def tell(state, p=None):
    """Scrive lo stato nell'app. Col telefono staccato non fa niente (l'app mostrera' l'ultimo stato)."""
    state = dict(state, aggiornato=time.strftime("%Y-%m-%dT%H:%M:%S"))
    own = p is None
    try:
        if own:
            p = await Phone(quiet=True).connect()
        await p.write("canaliai-pc-stato.json", json.dumps(state, ensure_ascii=False).encode())
    except BaseException:  # noqa: BLE001 - anche SystemExit di Phone.connect: telefono non collegato
        pass
    finally:
        if own and p is not None:
            try:
                await p.close()
            except Exception:  # noqa: BLE001
                pass


async def mirror(req=None, until_done=True):
    """Copia nell'app (se il telefono e' collegato) lo stato del training del Mac, ogni 20 s.
    Funziona chiunque stia addestrando: questo servizio, la finestra CanaliAI PC o il Wi-Fi."""
    import canaliai_pc as pc
    last = None
    while True:
        st = pc.read_status()
        if st and st != last:
            await tell(dict({k: v for k, v in st.items() if k != "pid"}, id=(req or {}).get("id")))
            last = st
        if not until_done or pc.lock_owner() is None:
            return st
        await asyncio.sleep(20)


async def train_with_status(a, req, full):
    """Training LoRA in un thread; intanto l'app riceve passo, loss e tempo che manca."""
    import canaliai_pc as pc
    if not pc.lock_held():
        pc.write_status(fase="addestro", dettaglio="avvio il training (carico il modello: qualche minuto)…", progresso=0.0, chi="cavo USB")
    task = asyncio.create_task(asyncio.to_thread(pc.train_once, a.base, a.epochs, full, None, None, "cavo USB"))
    last = None
    while not task.done():
        st = pc.read_status()
        if st != last:
            await tell(dict({k: v for k, v in st.items() if k != "pid"}, id=(req or {}).get("id")))
            last = st
        await asyncio.wait({task}, timeout=20)
    return task.result()


async def sync_once(a, p, quiet=False):
    """Un giro completo col telefono collegato: dati -> (se ci sono esempi nuovi) training -> modello nell'iPhone."""
    import canaliai_pc as pc
    pc.seed_data()  # gli esempi iniziali (formato perfetto) restano sempre nel mix
    try:
        db = json.loads(await p.read("canaliai.json"))
    except Exception:  # noqa: BLE001
        db = {}
    lines = training_lines(db)
    try:  # la chat: risposte con 👍, o con un'azione e mai bocciate (come ChatStore.trainingExamples)
        lines += chat_lines(json.loads(await p.read("canaliai-chat.json")))
    except Exception:  # noqa: BLE001
        pass
    DATA.mkdir(parents=True, exist_ok=True)
    f = DATA / "canaliai-training.jsonl"
    old = f.read_text(encoding="utf-8") if f.exists() else ""
    text = "\n".join(lines) + ("\n" if lines else "")
    if lines and text != old:
        f.write_text(text, encoding="utf-8")
        log(f"{len(lines)} esempi dai tuoi video copiati sul Mac")
    try:  # il registro dell'app, utile se qualcosa va storto
        (HOME / "registro-iphone.txt").write_bytes(await p.read("canaliai-log.txt"))
    except Exception:  # noqa: BLE001
        pass
    req = await read_request(p)   # l'utente ha toccato "Addestra col cavo" nell'app?
    if req is None and LAST_REQ.exists():  # addestrato col cavo staccato: ora consegno e chiudo quella richiesta
        try:
            req = json.loads(LAST_REQ.read_text())
        except ValueError:
            req = None
    full = bool(req and req.get("completo")) and not trained_for(req)
    if req:
        log(f"richiesta dall'app: {req.get('azione', 'addestra')}{' (da zero)' if full else ''}")
    if req and not pc.lock_held():  # stato nuovo per questa richiesta (niente "fatto" rimasto dal giro prima)
        pc.write_status(fase="collegato", dettaglio=f"dati letti: {len(lines)} esempi dai tuoi video e dalla chat",
                        progresso=0.0, chi="cavo USB", esame=None)
    if req:
        await tell({"fase": "collegato", "dettaglio": f"dati letti: {len(lines)} esempi dai tuoi video e dalla chat", "id": req.get("id")}, p)
    await p.close()  # durante il training il telefono puo' anche essere staccato

    if pc.lock_owner() is not None:  # sta gia' addestrando la finestra CanaliAI PC: l'app vede quell'avanzamento
        log("il Mac sta gia' addestrando (finestra CanaliAI PC): mando l'avanzamento all'app")
        await mirror(req)
    if not req and not full and failed_recently(pc):
        if not quiet:
            log("l'ultimo training con questi dati e' fallito: riprovo con dati nuovi, una richiesta dall'app o tra 6 ore")
    elif full or not pc.TRAINED.exists() or (pc.new_lines() and not trained_for(req)):
        log("addestro il modello con LoRA (lascia il Mac acceso; il telefono puoi staccarlo e ricollegarlo dopo)…")
        boot = asyncio.create_task(asyncio.to_thread(pc.bootstrap, a.base))
        while not boot.done():
            await mirror(req, until_done=False)
            await asyncio.wait({boot}, timeout=20)
        res = await train_with_status(a, req, full) if (full or not pc.TRAINED.exists() or pc.new_lines()) else "niente"
        if res == pc.BUSY:  # l'ha preso la finestra un attimo prima: seguo quello, poi al prossimo giro ricontrollo
            await mirror(req)
            return False
        if res not in ("nuovo", "niente"):
            log(res)
            FAIL.write_text(json.dumps({"dati": data_key(pc), "quando": time.time(), "errore": res}))
            subprocess.run([sys.executable, str(pc.HERE / "report.py"), "--errore", res])
            await tell({"fase": "errore", "dettaglio": res, "id": (req or {}).get("id")})
            mark_done(req)
            return False
        if res == "nuovo":
            exam = asyncio.create_task(asyncio.to_thread(pc.after_training))
            while not exam.done():  # anche durante l'esame l'app riceve un aggiornamento ogni 20 s
                await mirror(req, until_done=False)
                await asyncio.wait({exam}, timeout=20)
            if req:  # training fatto: se il cavo manca ora, al prossimo collegamento solo il modello (niente da rifare)
                LAST_REQ.write_text(json.dumps(dict(req, completo=False)))
    elif not quiet or req:
        log("nessun esempio nuovo: il modello e' gia' aggiornato")
    if not (pc.PHONE / "config.json").exists() and pc.TRAINED.exists() and not failed_recently(pc):
        pc.export_locked()
    if not (pc.PHONE / "config.json").exists():
        if not req and failed_recently(pc):
            return False
        FAIL.write_text(json.dumps({"dati": data_key(pc), "quando": time.time(), "errore": "conversione"}))
        if req or pc.TRAINED.exists():
            await tell({"fase": "errore", "dettaglio": "conversione per l'iPhone non riuscita: guarda CanaliAI-risultato.txt", "id": (req or {}).get("id")})
            subprocess.run([sys.executable, str(pc.HERE / "report.py"), "--errore", "conversione per l'iPhone non riuscita"])
        mark_done(req)
        return False

    name = a.nome or phone_name()
    try:
        p = await Phone(quiet=True).connect()
    except SystemExit:  # telefono staccato durante il training: il modello va nell'iPhone appena lo ricolleghi
        log("modello pronto: ricollega l'iPhone per riceverlo")
        return True
    lk = push_lock()
    if lk is None:  # un altro processo sta gia' copiando il modello nell'iPhone
        await p.close()
        return True
    try:
        if await phone_version(p, name) != local_version():
            await push_model(p, name)
            # solo il modello (e cio' che hai scelto adesso): le altre impostazioni dell'app restano come le hai lasciate
            s = {"version": 1, "engine": "mlx", "mlxModel": f"local:{name}"}
            if a.client_id:
                s["googleClientId"] = a.client_id
            if a.continuous:
                s.update({"continuous": True, "everyHours": a.every_hours})
            await p.write("canaliai-setup.json", json.dumps(s, indent=2, ensure_ascii=False).encode())
            log("fatto: chiudi e riapri CanaliAI sull'iPhone, usa il modello nuovo da sola (offline)")
            await tell(dict(final_state(pc), fase="fatto", dettaglio="modello nuovo nell'iPhone: chiudi e riapri l'app", id=(req or {}).get("id")), p)
        else:
            if not quiet:
                log("sull'iPhone c'e' gia' l'ultimo modello")
            if req:
                await tell(dict(final_state(pc), fase="fatto", dettaglio="nessun esempio nuovo: il modello e' gia' l'ultimo", id=req.get("id")), p)
        mark_done(req)
        await p.close()
    finally:
        os.close(lk)
    return True


def final_state(pc):
    out = {"progresso": 1.0}
    try:
        meta = json.loads((pc.TRAINED / "canaliai.json").read_text())
        out["loss"] = meta.get("valid_loss")
        out["esempi"] = meta.get("examples")
    except Exception:  # noqa: BLE001
        pass
    try:
        out["esame"] = json.loads((HOME / "risultati" / "esame.json").read_text()).get("score")
    except Exception:  # noqa: BLE001
        pass
    return out


async def cmd_all(a):
    p = await Phone().connect()
    await sync_once(a, p)


async def cmd_auto(a):
    """Resta acceso: ogni volta che colleghi l'iPhone col cavo prende i dati nuovi, addestra solo quelli
    e rimette il modello aggiornato nell'app. Ctrl+C per fermare."""
    log("modalita' automatica: collega l'iPhone col cavo quando vuoi (Ctrl+C per fermare)")
    seen = False
    while True:
        try:
            p = await Phone(quiet=seen).connect()
        except SystemExit as e:  # telefono non collegato / non autorizzato: riprova
            if seen:
                log("iPhone scollegato: aspetto che lo ricolleghi…")
                seen = False
            elif not getattr(cmd_auto, "said", False):
                log(str(e))
                cmd_auto.said = True
            await asyncio.sleep(10)
            continue
        if not seen:
            log("iPhone collegato: controllo dati e modello…")
        try:
            try:
                (HOME / "iphone.json").write_text(json.dumps({"nome": p.lockdown.display_name or "", "collegato": time.time()}))
            except Exception:  # noqa: BLE001
                pass
            await sync_once(a, p, quiet=seen)
        except (Exception, SystemExit) as e:  # noqa: BLE001 - cavo staccato a meta' ecc.: si riprova al prossimo giro
            log(f"interrotto ({e}): riprovo tra poco")
        seen = True
        await asyncio.sleep(a.ogni)


def main():
    ap = argparse.ArgumentParser(description="CanaliAI via USB")
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("stato", "registro", "dati", "configura", "modello", "tutto", "auto"):
        sp = sub.add_parser(name)
        sp.add_argument("--client-id", default="", help="Client ID Google (iOS) da mettere nell'app")
        sp.add_argument("--pc-url", default="", help="es. http://192.168.1.5:8765 (usa il PC come motore AI)")
        sp.add_argument("--pc-code", default="")
        sp.add_argument("--continuous", action="store_true", help="autopilota continuo")
        sp.add_argument("--every-hours", type=int, default=8)
        if name == "modello":
            sp.add_argument("cartella")
            sp.add_argument("--nome", default="")
        if name in ("tutto", "auto"):
            sp.add_argument("--base", default=os.environ.get("BASE", "Qwen/Qwen3.5-2B"))
            sp.add_argument("--epochs", type=float, default=None, help="di solito automatico: 1 la prima volta, 2 dopo")
            sp.add_argument("--nome", default="")
            sp.add_argument("--ogni", type=int, default=60, help="(auto) secondi tra un controllo e l'altro")
    a = ap.parse_args()
    fn = {"stato": cmd_status, "registro": cmd_log, "dati": cmd_data, "configura": cmd_setup, "modello": cmd_model, "tutto": cmd_all, "auto": cmd_auto}[a.cmd]
    asyncio.run(fn(a))


if __name__ == "__main__":
    main()
