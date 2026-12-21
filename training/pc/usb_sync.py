#!/usr/bin/env python3
"""CanaliAI via cavo USB: il Mac legge e scrive nella cartella dell'app sull'iPhone.

  python usb_sync.py stato                 # trova iPhone e app
  python usb_sync.py dati                  # copia sul Mac i dati di training (dai tuoi video migliori)
  python usb_sync.py configura [--client-id ID]   # scrive le impostazioni pronte nell'app
  python usb_sync.py modello CARTELLA_MLX  # copia un modello MLX dentro l'app (Documents/Models)
  python usb_sync.py tutto                 # dati -> training -> conversione MLX -> modello + impostazioni nell'iPhone

Prima volta: collega l'iPhone col cavo, sbloccalo e tocca "Autorizza" su "Vuoi autorizzare questo computer?".
Funziona con l'app installata con Sideloadly/AltStore (anche con LiveContainer, cercando dentro i suoi dati).
"""
import argparse, asyncio, json, os, subprocess, sys, time
from pathlib import Path

HERE = Path(__file__).resolve().parent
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
        for p in mine:
            v = p.get("views")
            if (v if v is not None else median) < median:
                continue
            prompts = p.get("prompts") or {}
            shots = p.get("shots") or []
            if "Sceneggiatore" in prompts:
                ans = {"description": p.get("description", ""), "lines": [s.get("narration", "") for s in shots],
                       "tags": p.get("tags", []), "youtubeTitle": p.get("youtubeTitle", "")}
                lines.append(msg(prompts["Sceneggiatore"], ans))
            if "Regista" in prompts:
                ans = {"shots": [{"hero": s.get("hero"), "style": s.get("style"), "subtitle": s.get("subtitle", ""),
                                  "title": s.get("title", "")} for s in shots]}
                lines.append(msg(prompts["Regista"], ans))
    return lines


def msg(rec, answer):
    return compact({"messages": [{"role": "system", "content": rec.get("system", "")},
                                 {"role": "user", "content": rec.get("prompt", "")},
                                 {"role": "assistant", "content": compact(answer)}]})


# ---------------------------------------------------------------- iPhone via USB

class Phone:
    def __init__(self):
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


async def cmd_all(a):
    n = await cmd_data(a)
    log(f"addestro {a.base} con {n} esempi tuoi + gli esempi iniziali…")
    out = MODELS / "canaliai"
    r = subprocess.run([sys.executable, str(HERE / "train_torch.py"), "--model", a.base, "--data", str(DATA),
                        "--out", str(out), "--epochs", str(a.epochs)])
    if r.returncode != 0:
        sys.exit("training fallito")
    mlx = MODELS / "canaliai-mlx"
    r = subprocess.run([sys.executable, str(HERE / "mlx_export.py"), str(out / "merged"), str(mlx)])
    if r.returncode != 0:
        sys.exit("conversione MLX fallita")
    a.cartella, a.nome = str(mlx), "canaliai-" + a.base.split("/")[-1].lower()
    await cmd_model(a)


def main():
    ap = argparse.ArgumentParser(description="CanaliAI via USB")
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("stato", "registro", "dati", "configura", "modello", "tutto"):
        sp = sub.add_parser(name)
        sp.add_argument("--client-id", default="", help="Client ID Google (iOS) da mettere nell'app")
        sp.add_argument("--pc-url", default="", help="es. http://192.168.1.5:8765 (usa il PC come motore AI)")
        sp.add_argument("--pc-code", default="")
        sp.add_argument("--continuous", action="store_true", help="autopilota continuo")
        sp.add_argument("--every-hours", type=int, default=8)
        if name == "modello":
            sp.add_argument("cartella")
            sp.add_argument("--nome", default="")
        if name == "tutto":
            sp.add_argument("--base", default=os.environ.get("BASE", "Qwen/Qwen3-1.7B"))
            sp.add_argument("--epochs", type=float, default=1)
            sp.add_argument("--nome", default="")
    a = ap.parse_args()
    fn = {"stato": cmd_status, "registro": cmd_log, "dati": cmd_data, "configura": cmd_setup, "modello": cmd_model, "tutto": cmd_all}[a.cmd]
    asyncio.run(fn(a))


if __name__ == "__main__":
    main()
