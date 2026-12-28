#!/usr/bin/env python3
"""Fa un video, in un processo a parte: voce -> musica ed effetti -> immagini -> MP4. Lo lancia studio.py.

  python fai_video.py --lavoro CARTELLA     lavoro.json gia' controllato; risultato in CARTELLA/finale/
  python fai_video.py --misura SCENA USCITA  prova di velocita' su questo Mac: sceglie la strada piu' veloce che da' colori giusti

Ogni passo finito resta su disco: dopo un crash o uno spegnimento si riparte dall'ultimo pezzo da 5 secondi.
Uscita: righe leggibili piu' righe "@{json}" con l'avanzamento, come train_torch.py.
"""
import argparse, base64, hashlib, json, os, re, shutil, signal, subprocess, sys, threading, time
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path.insert(0, str(QUI.parent))
import numpy as np

from studio import pezzi
from studio.browser import Browser, ErroreBrowser

FPS, PEZZO = 30, 150
CAMPIONI = int(os.environ.get("CANALIAI_CAMPIONI", "8"))        # 8 campioni per fotogramma: la qualita' piena della scena
STRADE = [{"nome": "Chrome + codificatore del Mac", "via": "codec", "accelera": "prefer-hardware"},
          {"nome": "Chrome + ffmpeg VideoToolbox", "via": "grezzo", "enc": ["-c:v", "h264_videotoolbox", "-b:v", "12M", "-profile:v", "high", "-allow_sw", "0"]},
          {"nome": "Chrome + codificatore software", "via": "codec", "accelera": "no-preference"},
          {"nome": "Chrome + ffmpeg x264", "via": "grezzo", "enc": ["-c:v", "libx264", "-preset", "veryfast", "-crf", "17", "-maxrate", "20M", "-bufsize", "20M"]}]


def dico(**k):
    print("@" + json.dumps({a: b for a, b in k.items() if b is not None}, ensure_ascii=False), flush=True)


def scrivi(p, dati):
    p = Path(p)
    p.parent.mkdir(parents=True, exist_ok=True)
    tmp = p.with_name("." + p.name + ".tmp")
    tmp.write_bytes(dati if isinstance(dati, bytes) else json.dumps(dati, ensure_ascii=False).encode())
    os.replace(tmp, p)


def leggi(p):
    try:
        return json.loads(Path(p).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def ff(*args, **k):
    r = subprocess.run([pezzi.ffmpeg(), "-hide_banner", "-nostdin", "-y", *map(str, args)], capture_output=True, **k)
    if r.returncode:
        raise RuntimeError("ffmpeg: " + r.stderr.decode("utf-8", "replace").strip().split("\n")[-1][:200])
    return r


# ---------------------------------------------------------------- voce e audio

def fai_voce(audio, d, cartella_voce=None, avanza=lambda f: None):
    """Un file .f32 per pezzo di battuta. Quelli gia' fatti restano. Restituisce la frequenza."""
    voci, info = d / "voci", d / "voci" / "info.json"
    voci.mkdir(parents=True, exist_ok=True)
    tutti = [(i, k, b, p) for i, b in enumerate(audio["battute"]) for k, p in enumerate(b["pezzi"])]
    manca = [x for x in tutti if not (voci / f"{x[0]}-{x[1]}.f32").exists()]
    if manca or not info.exists():
        from studio.voce import Voce
        v = Voce(cartella_voce or os.environ.get("CANALIAI_VOCE") or pezzi.dove("voce"), audio.get("voce") or "F2F5")
        for n, (i, k, b, p) in enumerate(manca):
            scrivi(voci / f"{i}-{k}.f32", v.parla(p["testo"], audio["lingua"], b["ritmo"], audio["seme"]).tobytes())
            avanza((len(tutti) - len(manca) + n + 1) / len(tutti))
        scrivi(info, {"rate": v.rate})
    return leggi(info)["rate"]


AUDIO_HTML = b"<!doctype html><script src=audio.js></script>"
AUDIO_JS = """(async () => { const q = await (await fetch('audio.json')).json(), v = [];
  for (let i = 0; i < q.battute.length; i++) { v.push([]); for (let k = 0; k < q.battute[i].pezzi.length; k++) v[i].push(new Float32Array(await (await fetch(`voci/${i}-${k}.f32`)).arrayBuffer())); }
  const b64 = (u) => { let s = ''; for (let i = 0; i < u.length; i += 32768) s += String.fromCharCode.apply(null, u.subarray(i, i + 32768)); return btoa(s); };
  const r = CanaliAudio.costruisci(q, v, %d, (l, d) => { const x = new Float32Array(l.length * 2); for (let i = 0; i < l.length; i++) { x[2 * i] = l[i]; x[2 * i + 1] = d[i]; } __canaliai(JSON.stringify({ tipo: 'dati', b: b64(new Uint8Array(x.buffer)) })); });
  return JSON.stringify(r); })()"""


def fai_audio(b, audio, d, rate):
    """audio.f32 (master stereo 48 kHz) e audio.json (durate, parole, battiti, effetti, volumi)."""
    if (d / "audio.json").exists() and (d / "audio.f32").exists():
        return leggi(d / "audio.json")
    file = {"audio.html": AUDIO_HTML, "audio.js": QUI / "audio.js", "audio.json": json.dumps(audio, ensure_ascii=False).encode()}
    file.update({f"voci/{p.name}": p for p in (d / "voci").glob("*.f32")})
    p = b.pagina(100, 100, file=file)
    p.vai("audio.html")
    _aspetta(p, "typeof CanaliAudio === 'object'", 60)
    with open(d / ".audio.f32", "wb") as f:
        p.ricevi = lambda _, m: f.write(base64.b64decode(m["b"]))
        r = json.loads(p.esegui(AUDIO_JS % rate, attesa=900))
    p.chiudi()
    n = sum(round(x * FPS) for x in r["durate"])
    if (d / ".audio.f32").stat().st_size != n * 1600 * 8:
        raise RuntimeError("l'audio e' venuto della lunghezza sbagliata")
    os.replace(d / ".audio.f32", d / "audio.f32")
    scrivi(d / "audio.json", r)
    return r


def _aspetta(p, cosa, secondi):
    fine = time.monotonic() + secondi
    while (resta := fine - time.monotonic()) > 0:
        if p.esegui(cosa, attesa=max(1, resta)):       # una pagina occupata non risponde: vale il tempo detto qui, non i 60 s di esegui
            return
        time.sleep(0.05)
    err = p.errori[:2] or [p.esegui("(window.__errors || []).slice(0, 3).join(' · ')") or "nessun messaggio"]
    raise ErroreBrowser("la scena 3D non si e' caricata: " + " · ".join(err)[:300])


# ---------------------------------------------------------------- immagini

def specifica(video, r):
    """Lo spec dell'app con dentro le durate vere, come fa AppStore.render."""
    s = json.loads(json.dumps(video["spec"]))
    for x, dur, parl, par in zip(s["shots"], r["durate"], r["parlato"], r["parole"]):
        x.update(duration=dur, speechDur=parl, speechStart=video["audio"]["attacco"])
        x["wordTimes"] = par if par is not None else None
        if par is None:
            x.pop("wordTimes")
    s["beats"], s["cues"], s["samples"] = r["battiti"], [{"t": c["t"], "kind": c["kind"]} for c in r["effetti"]], CAMPIONI
    return s


def apri_scena(b, scena, spec, r, formato):
    """La pagina della scena, con gli stessi dati iniettati da SceneRenderer.makeWebView."""
    w, h = (360, 640) if formato == "vertical" else (640, 360)
    tre = lambda v: [round(float(x), 3) for x in v]  # noqa: E731
    js = lambda o: json.dumps(o, ensure_ascii=True)  # noqa: E731  - ascii: niente separatori di riga che rompono JavaScript
    rms, low = tre(r["rms"]), tre(r["basso"])
    prima = (f"window.__spec = {js(spec)}; (function(){{ var r = {js(rms)}; window.__audio = {{ rate: 60, rms: r, low: {js(low) if low else 'r'}, mid: r, high: r }}; }})();"
             "window.__errors = []; addEventListener('error', (e) => __errors.push(String(e.message)), true); addEventListener('unhandledrejection', (e) => __errors.push(String(e.reason)));")
    p = b.pagina(w, h, 3, {x.relative_to(scena).as_posix(): x for x in Path(scena).rglob("*") if x.is_file()}, prima)
    p.vai()
    _aspetta(p, "window.__ready === true", 90)
    # come FrameQA nell'app: la pagina controlla i fotogrammi e ripara da sola testi fuori posto e immagini bruciate
    q = json.loads(p.esegui("(async () => { if (!window.__qa) return 'null'; const q = await __qa.preflight({ hz: 2 }); return JSON.stringify({ ok: q.ok, riparate: Object.keys(q.fixes || {}).length }); })()", attesa=600))
    if q:
        print(f"controllo immagini: {'tutto a posto' if q['ok'] else 'restano difetti'}, scene corrette {q['riparate']}", flush=True)
    p.esegui((QUI / "pagina.js").read_text(encoding="utf-8"))
    return p


def disegna(p, da, a, strada, dest, su_passo=lambda i: None, impronte=None, silenzio=60):
    """I fotogrammi [da, a) in un pezzo H.264. Restituisce i millisecondi per fotogramma."""
    W, H = p.esegui("[document.querySelector('canvas').width, document.querySelector('canvas').height]")
    tmp = dest.with_name("." + dest.name)
    if strada["via"] == "codec":
        f, proc = open(tmp, "wb"), None
        metti = f.write
    else:
        proc = subprocess.Popen([pezzi.ffmpeg(), "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "nv12", "-s", f"{W}x{H}", "-r", str(FPS), "-color_range", "tv", "-colorspace", "bt709",
                                 "-i", "-", *strada["enc"], "-bf", "0", "-g", "60", "-pix_fmt", "yuv420p" if "libx264" in strada["enc"] else "nv12", "-f", "h264", str(tmp)], stdin=subprocess.PIPE, stderr=subprocess.PIPE)
        f, scritti = proc.stdin, [0]

        def metti(x):
            f.write(x)
            scritti[0] += 1
            p.b.spedisci("Runtime.evaluate", p.s, expression=f"window.__scritti = {scritti[0]}")
    errore = []

    def ricevi(tipo, m):
        p.vivo = time.monotonic()
        if tipo == "dati" and not errore:
            try:
                metti(base64.b64decode(m["b"]))
            except (OSError, ValueError) as e:
                errore.append(e)
        elif tipo == "passo":
            su_passo(m["i"])
        elif tipo == "impronta" and impronte is not None:
            impronte[m["i"]] = m["h"]
    p.ricevi = ricevi
    try:
        ms = p.esegui(f"window.__accelera = {json.dumps(strada.get('accelera'))}; window.__impronte = {json.dumps(impronte is not None)}; window.__scritti = 0; __mac.pezzo({da}, {a}, {json.dumps(strada['via'])})", silenzio=silenzio)
    finally:
        p.ricevi = None
        try:
            f.close()
        except OSError as e:
            errore.append(e)
        if proc and proc.wait(60):
            errore.append(RuntimeError(proc.stderr.read().decode("utf-8", "replace").strip()[-200:]))
    if errore or not tmp.stat().st_size:
        tmp.unlink(missing_ok=True)
        raise ErroreBrowser(f"codifica non riuscita: {errore[0] if errore else 'nessun dato'}")
    os.replace(tmp, dest)
    return ms


def rendi(video, r, d, scena, strada, avanza, apri=Browser):
    """Tutti i pezzi del video, con miniatura. Se Chrome cade si riapre e si continua dal pezzo mancante."""
    totale = sum(round(x * FPS) for x in r["durate"])
    seg = d / "pezzi"
    seg.mkdir(exist_ok=True)
    lista = [(k, min(k + PEZZO, totale), seg / f"{k:06d}.h264") for k in range(0, totale, PEZZO)]
    spec = specifica(video, r)
    mini = min(totale - 1, int(min(2.2, r["durate"][0] - 1) * FPS))
    cadute, b, p, t0, fatti0 = 0, None, None, time.time(), None
    try:
        while True:
            manca = [x for x in lista if not x[2].exists()]
            fatti = sum(a - k for k, a, f in lista if f.exists())
            fatti0 = fatti if fatti0 is None else fatti0
            if not manca and (d / "miniatura.jpg").exists():
                return totale
            try:
                if p is None:
                    b = apri()
                    p = apri_scena(b, scena, spec, r, video["formato"])
                if not (d / "miniatura.jpg").exists():
                    scrivi(d / "miniatura.jpg", base64.b64decode(p.esegui(f"__mac.foto({mini}, {1080 if video['formato'] == 'vertical' else 1920}, 0.9)", attesa=120)))
                    continue
                da, a, dest = manca[0]

                def passo(i):
                    n = fatti + i - da
                    v = (n - fatti0) / max(1e-3, time.time() - t0)
                    avanza(n / totale, (totale - n) / v if n - fatti0 > 20 else None)
                disegna(p, da, a, strada, dest, passo)
                passo(a)
                scrivi(d / "anteprima.jpg", base64.b64decode(p.esegui(f"__mac.foto({a - 1}, {270 if video['formato'] == 'vertical' else 480}, 0.7)", attesa=120)))
                cadute = 0
            except ErroreBrowser as e:
                cadute += 1
                print(f"immagini interrotte ({e}): riapro Chrome, tentativo {cadute}", flush=True)
                if b:
                    b.chiudi()
                b = p = None
                if cadute >= 3:
                    raise RuntimeError(f"Chrome non riesce a disegnare il video: {e}") from e
                time.sleep(2 * cadute)
    finally:
        if b:
            b.chiudi()


def unisci(d, totale, dest):
    """Pezzi + audio in un MP4 come quello dell'app: H.264 30 fps BT.709, AAC 256 kbit/s, pronto per lo streaming."""
    tutto = d / "tutto.h264"
    with open(tutto, "wb") as f:
        for p in sorted((d / "pezzi").glob("[0-9]*.h264")):
            with open(p, "rb") as x:
                shutil.copyfileobj(x, f)
    cod = "aac_at" if b" aac_at " in ff("-encoders").stdout else "aac"
    ff("-r", FPS, "-f", "h264", "-i", tutto, "-f", "f32le", "-ar", 48000, "-ac", 2, "-i", d / "audio.f32", "-map", "0:v", "-map", "1:a", "-c:v", "copy",
       "-bsf:v", "h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1:video_full_range_flag=0", "-c:a", cod, "-b:a", "256k",
       "-movflags", "+faststart", "-f", "mp4", dest)
    tutto.unlink()
    n = sum(r[:1].isdigit() for r in ff("-v", "error", "-i", dest, "-map", "0:v", "-c", "copy", "-f", "framecrc", "-").stdout.splitlines())
    if n != totale:
        raise RuntimeError(f"il video ha {n} fotogrammi invece di {totale}")


def video(d):
    d, t0 = Path(d), time.time()
    lav = leggi(d / "lavoro.json")
    v, strada = lav["video"], (leggi(d / "strada.json") or STRADE[0])
    fine = d / "finale"
    dico(fase="voce", progresso=0.01, dettaglio="preparo la voce")
    rate = fai_voce(v["audio"], d, avanza=lambda f: dico(fase="voce", progresso=round(0.01 + 0.07 * f, 3), dettaglio="registro la voce"))
    dico(fase="audio", progresso=0.09, dettaglio="compongo musica ed effetti")
    with Browser() as b:
        r = fai_audio(b, v["audio"], d, rate)
    print(f"audio: {sum(r['durate']):.1f} s, {r['misure']['lufs']:.1f} LUFS, musica {r['firma']}", flush=True)
    dico(fase="immagini", progresso=0.12, dettaglio="disegno le scene")
    totale = rendi(v, r, d, d / "scena", strada, lambda f, s: dico(fase="immagini", progresso=round(0.12 + 0.85 * f, 4), mancano_s=round(s) if s else None, dettaglio="disegno le scene"))
    dico(fase="unione", progresso=0.97, dettaglio="unisco video, voce e musica")
    shutil.rmtree(fine, ignore_errors=True)
    tmp = d / ".finale"
    shutil.rmtree(tmp, ignore_errors=True)
    tmp.mkdir()
    unisci(d, totale, tmp / "video.mp4")
    shutil.copy(d / "miniatura.jpg", tmp / "miniatura.jpg")
    file = [{"nome": p.name, "byte": p.stat().st_size, "sha256": hashlib.sha256(p.read_bytes()).hexdigest()} for p in sorted(tmp.iterdir())]
    sec = round(time.time() - t0, 1)
    scrivi(tmp / "esito.json", {"v": 1, "id": lav["id"], "tipo": "video", "file": file, "video": {
        "durate": r["durate"], "parlato": r["parlato"], "parole": r["parole"], "firma": r["firma"], "lufs": round(r["misure"]["lufs"], 2), "secondi_lavoro": sec}})
    os.replace(tmp, fine)
    print(f"video pronto: {totale / FPS:.1f} s fatti in {sec:.0f} s", flush=True)


# ---------------------------------------------------------------- misura

def campione(formato, look):
    r = {"durate": [2.0, 2.0], "parlato": [1.5, 1.5], "parole": [None, None], "battiti": [], "effetti": [], "rms": [0.5] * 240, "basso": []}
    s = [{"style": "reveal", "hero": "sphere", "duration": 2, "title": "Prova di velocità", "subtitle": "", "caption": "Il mare è salato, ma i fiumi no.", "speechStart": .1, "speechDur": 1.5},
         {"style": "city", "hero": "knot", "duration": 2, "title": "", "subtitle": "", "caption": "Ogni anno il 70 per cento.", "speechStart": .1, "speechDur": 1.5}]
    spec = {"seed": 7, "palette": {"bg": "#04050a", "a": "#2de2ff", "b": "#ff2d95"}, "look": look, "variant": 0, "shots": s, "samples": CAMPIONI}
    return {"formato": formato, "spec": spec, "audio": {"attacco": 0.12}}, r


def colori_giusti(p, seg, da, i, dim):
    """Confronta il fotogramma i del pezzo codificato con quello disegnato: scopre colori sbagliati, immagini capovolte o vuote."""
    w, h = dim
    jpg = base64.b64decode(p.esegui(f"__mac.foto({i}, {w}, 1)", attesa=120))
    a = np.frombuffer(subprocess.run([pezzi.ffmpeg(), "-v", "error", "-i", "-", "-vf", f"scale={w}:{h}", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], input=jpg, capture_output=True).stdout, np.uint8)
    b = np.frombuffer(ff("-v", "error", "-r", FPS, "-f", "h264", "-i", seg, "-vf", f"select=eq(n\\,{i - da}),scale={w}:{h}:in_color_matrix=bt709:in_range=tv:out_range=pc", "-frames:v", 1, "-f", "rawvideo", "-pix_fmt", "rgb24", "-").stdout, np.uint8)
    if len(a) != w * h * 3 or len(b) != len(a):
        return False, 999.0
    x, y = (z.reshape(h // 4, 4, w // 4, 4, 3).astype(float).mean((1, 3)) for z in (a, b))   # riquadri: la grana e i bordi non contano
    e = float(np.abs(x - y).mean())
    return e < 5, round(e, 2)


def misura(scena, uscita, fotogrammi=24, tmp=None):
    """Millisecondi per fotogramma con ogni strada, e scelta della piu' veloce tra quelle con i colori giusti."""
    tmp = Path(tmp or uscita).parent / "misura"
    shutil.rmtree(tmp, ignore_errors=True)
    tmp.mkdir(parents=True)
    esito = {"v": 1, "quando": time.time(), "strade": []}
    t0 = time.time()
    v, r = campione("vertical", "cinematic")
    for k, s in enumerate(STRADE):
        riserva = s.get("accelera") == "no-preference" or "libx264" in s.get("enc", [])
        if riserva and any(x["ok"] for x in esito["strade"]):
            continue                                    # le strade software servono solo se quelle del Mac non vanno
        dico(fase="misura", progresso=round(0.1 + 0.15 * k, 2), dettaglio=f"provo: {s['nome']}")
        try:
            with Browser() as b:                        # Chrome nuovo per ogni strada: se una lo fa cadere, le altre non c'entrano
                p = apri_scena(b, scena, specifica(v, r), r, "vertical")
                if "chrome" not in esito:
                    cap = p.esegui("__mac.capacita()")
                    esito.update(chrome=b.chiama("Browser.getVersion")["product"], avvio_s=round(time.time() - t0, 1), grafica=cap["grafica"], codec=cap["codec"],
                                 software=bool(re.search("swiftshader|llvmpipe|software", cap["grafica"] or "", re.I)))
                if s["via"] == "codec" and not esito["codec"].get(s["accelera"]):
                    raise RuntimeError("non disponibile")
                seg = tmp / f"s{k}.h264"
                disegna(p, 0, 6, s, seg)                # riscaldamento: programmi della scheda grafica, codificatore
                ms = disegna(p, 45, 45 + fotogrammi, s, seg)                    # a cavallo delle due scene
                ok, err = colori_giusti(p, seg, 45, 45 + fotogrammi - 3, (180, 320))
                esito["strade"].append(dict(s, ms=round(ms, 1), ok=ok, errore_colore=err))
        except (ErroreBrowser, RuntimeError) as e:
            esito["strade"].append(dict(s, ms=None, ok=False, errore=str(e)[:200]))
    buone = sorted((x for x in esito["strade"] if x["ok"]), key=lambda x: x["ms"])
    if not buone:
        raise RuntimeError("nessun modo di fare i video funziona su questo Mac: " + "; ".join(x.get("errore") or f"colori {x.get('errore_colore')}" for x in esito["strade"]))
    ms = [buone[0]["ms"]]                               # tempi su altri aspetti e formati, con la strada scelta
    with Browser() as b:
        for k, (fo, lo) in enumerate((("vertical", "documentary"), ("horizontal", "luxury"), ("vertical", "neon"))):
            dico(fase="misura", progresso=round(0.75 + 0.07 * k, 2), dettaglio="provo gli altri aspetti")
            v, r = campione(fo, lo)
            p = apri_scena(b, scena, specifica(v, r), r, fo)
            disegna(p, 0, 4, buone[0], tmp / "x.h264")
            ms.append(disegna(p, 50, 50 + fotogrammi // 2, buone[0], tmp / "x.h264"))
            p.chiudi()
    esito["strada"] = {k: x for k, x in buone[0].items() if k in ("nome", "via", "accelera", "enc")}
    esito["ms_fotogramma"] = round(sum(ms) / len(ms), 1)
    esito["ms_tutti"] = [round(x, 1) for x in ms]
    voce = 0.0
    try:
        from studio.voce import PROVA, Voce
        vo = Voce(os.environ.get("CANALIAI_VOCE") or pezzi.dove("voce"))
        t = time.time()
        x = vo.parla(PROVA)
        voce = (time.time() - t) / (len(x) / vo.rate)
        esito["voce"] = round(voce, 3)
    except Exception as e:  # noqa: BLE001 - voce non ancora scaricata
        esito["voce_errore"] = str(e)[:150]
    esito["secondi_per_secondo"] = round(esito["ms_fotogramma"] * FPS / 1000 + voce + 0.1, 2)
    esito["secondi_fissi"] = round(2 * esito["avvio_s"] + 8, 1)
    shutil.rmtree(tmp, ignore_errors=True)
    scrivi(uscita, esito)
    print(f"misura: {esito['ms_fotogramma']} ms a fotogramma con «{esito['strada']['nome']}», {esito['grafica']}", flush=True)


def sorveglia_genitore():
    """Se il programma principale muore, questo processo (e il suo Chrome) non resta acceso da solo."""
    padre = os.getppid()

    def guarda():
        while os.getppid() == padre:
            time.sleep(1)
        os.killpg(0, signal.SIGKILL) if os.getpgrp() == os.getpid() else os._exit(1)
    threading.Thread(target=guarda, daemon=True).start()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lavoro")
    ap.add_argument("--misura", nargs=2, metavar=("SCENA", "USCITA"))
    a = ap.parse_args()
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))     # chiude Chrome passando dai "finally"
    sorveglia_genitore()
    try:
        video(a.lavoro) if a.lavoro else misura(*a.misura)
    except (RuntimeError, OSError, ImportError) as e:
        print(str(e) or type(e).__name__, flush=True)
        sys.exit(1)


if __name__ == "__main__":
    main()
