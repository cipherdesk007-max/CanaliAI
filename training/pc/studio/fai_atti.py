#!/usr/bin/env python3
"""Disegna sul Mac gli atti di un video, uno dopo l'altro, senza chiudere la pagina 3D. Lo lancia atti.py, in un processo a parte.

  python fai_atti.py --lavoro CARTELLA

Dentro CARTELLA: lavoro.json (gia' controllato), strada.json, fare.json = {"lista": [atti], "aspetta": bool}, riletto prima di ogni atto,
correzioni.json (il controllo immagini: se manca lo fa questa macchina e lo scrive). Gli Short del giro nuovo hanno in piu' scena.json e
tempi.json, gli stessi byte del telefono, e niente correzioni: la pagina ricalcola tutto da li'. Risultato: fatti/<nnn>/atto.mp4 + esito.json, che
compare tutto insieme. Dentro un atto si riprende dall'ultimo pezzo da 5 secondi. Voce, musica e unione le fa sempre il telefono.
"""
import argparse, hashlib, json, os, shutil, signal, sys, time
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path.insert(0, str(QUI.parent))

from studio.browser import Browser, ErroreBrowser
from studio.fai_video import FPS, PEZZO, STRADE, _aspetta, dico, disegna, ff, leggi, scrivi, sorveglia_genitore

ATTESA_NUOVI = 12        # secondi ad aspettare un altro atto prima di chiudere la pagina: riaprirla costa di piu'


def nome(n):
    return f"{n:03d}"


def quadri(a):
    return list(range(a["da"], a["a"], a["passo"]))


# __gl: i motori 3D aperti dalla pagina (negli Short del giro nuovo il canvas che si vede e' 2D, quello 3D sta dietro): serve a pagina.js per accorgersi se la scheda grafica cade
ERRORI = ("(() => { const f = HTMLCanvasElement.prototype.getContext, l = window.__gl = []; HTMLCanvasElement.prototype.getContext = function (t, ...a) { const c = f.call(this, t, ...a); "
          "if (c && /webgl/.test(t) && !l.includes(c)) l.push(c); return c; }; })(); "
          "window.__errors = []; addEventListener('error', (e) => __errors.push(String(e.message)), true); addEventListener('unhandledrejection', (e) => __errors.push(String(e.reason)));")


def file_della_pagina(lav, d):
    scena = d.parent / "scena" / lav["scena"]
    return {p.relative_to(scena).as_posix(): p for p in scena.rglob("*") if p.is_file()}


def apri_giro(b, lav, d):
    """Uno Short del giro nuovo (scena.json e tempi.json), come PaginaWebKit.apri sul telefono."""
    js = lambda n: json.dumps(leggi(d / n), ensure_ascii=True)  # noqa: E731  - riletti e riscritti: nella pagina entrano solo dati, mai codice
    p = b.pagina(360, 640, 3, file_della_pagina(lav, d), f"{ERRORI} window.__scena = {js('scena.json')}; window.__tempi = {js('tempi.json')};")
    p.vai()
    _aspetta(p, "window.__ready === true", 300)
    e = json.loads(p.esegui("window.__video.esito()", attesa=300))
    if not e.get("ok"):
        raise RuntimeError("la pagina non accetta la scena: " + "; ".join(str(x.get("messaggio")) for x in (e.get("errori") or [])[:2]))
    # stessi tagli del telefono, al fotogramma: se no gli atti non si attaccano
    linea = json.loads(p.esegui("window.__video.linea()", attesa=300))
    mia, sua = [(a["id"], a["da"], a["a"]) for a in linea["atti"]], [(a["id"], a["da"], a["a"]) for a in lav["atti"]]
    if linea["fotogrammi"] != lav["quadri"] or mia != sua:
        raise RuntimeError("qui gli atti vengono tagliati in un altro punto: li disegna il telefono")
    p.esegui((QUI / "pagina.js").read_text(encoding="utf-8"))
    return p


def prima_della_pagina(lav, correzioni):
    """Quello che SceneRenderer.makeWebView e PaginaAtti.apri mettono nella pagina prima che parta: gli stessi dati, nello stesso ordine."""
    js = lambda o: json.dumps(o, ensure_ascii=True)  # noqa: E731  - ascii: niente separatori di riga che rompono JavaScript
    s = (f"window.__spec = {js(lav['spec'])}; (function(){{ var r = {js(lav['rms'])}; window.__audio = {{ rate: 60, rms: r, low: {js(lav['basso']) if lav['basso'] else 'r'}, mid: r, high: r }}; }})();"
         + ERRORI)
    if correzioni is not None:
        s += f"(function(){{ var c = {js(correzioni)}; for (var i in c) {{ var s = window.__spec.shots[i]; if (s) Object.assign(s, c[i]); }} }})();"
    return s


def apri(b, lav, d):
    if lav.get("giro"):
        return apri_giro(b, lav, d)
    c = leggi(d / "correzioni.json")
    w, h = (360, 640) if lav["formato"] == "vertical" else (640, 360)
    p = b.pagina(w, h, 3, file_della_pagina(lav, d), prima_della_pagina(lav, c))
    p.vai()
    _aspetta(p, "window.__ready === true", 90)
    # lo stesso controllo del telefono (AttiRenderer.swift): le correzioni le decide solo chi arriva prima
    hz = max(0.3, min(3, 150 / max(1, lav["quadri"] / FPS)))
    q = json.loads(p.esegui(f"(async () => window.__qa ? JSON.stringify(await __qa.preflight({{ hz: {hz}, repair: {json.dumps(c is None)} }})) : 'null')()", attesa=600))
    if c is None:
        c = {str(k): v for k, v in ((q or {}).get("fixes") or {}).items()}
        scrivi(d / "correzioni.json", c)
        print(f"controllo immagini: scene corrette {len(c)}", flush=True)
    p.esegui((QUI / "pagina.js").read_text(encoding="utf-8"))
    return p


def pezzi_di(a, seg):
    """I pezzi da disegnare: 5 secondi alla volta, oppure un fotogramma alla volta nella prova delle immagini uguali."""
    if a["passo"] > 1:
        return [(i, i + 1, seg / f"{i:06d}.h264") for i in quadri(a)]
    return [(k, min(k + PEZZO, a["a"]), seg / f"{k:06d}.h264") for k in range(a["da"], a["a"], PEZZO)]


def chiudi_atto(d, lav, a, seg, secondi):
    """Pezzi -> atto.mp4 senza ricomprimere, contato, con la sua impronta."""
    n, tot = a["n"], len(quadri(a))
    tmp = d / "fatti" / f".{nome(n)}"
    shutil.rmtree(tmp, ignore_errors=True)
    tmp.mkdir(parents=True)
    tutto = seg / "tutto.264"
    with open(tutto, "wb") as f:
        for p in sorted(seg.glob("[0-9]*.h264")):
            with open(p, "rb") as x:
                shutil.copyfileobj(x, f)
    dest = tmp / "atto.mp4"
    ff("-r", FPS, "-f", "h264", "-i", tutto, "-map", "0:v", "-c:v", "copy", "-bsf:v", "h264_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1:video_full_range_flag=0",
       "-movflags", "+faststart", "-f", "mp4", dest)
    conta = sum(r[:1].isdigit() for r in ff("-v", "error", "-i", dest, "-map", "0:v", "-c", "copy", "-f", "framecrc", "-").stdout.splitlines())
    if conta != tot:
        shutil.rmtree(seg, ignore_errors=True)
        raise RuntimeError(f"l'atto ha {conta} fotogrammi invece di {tot}")
    x = dest.read_bytes()
    scrivi(tmp / "esito.json", {"v": 1, "id": lav["id"], "n": n, "quadri": tot, "byte": len(x), "sha256": hashlib.sha256(x).hexdigest(), "secondi": round(secondi, 1)})
    fine = d / "fatti" / nome(n)
    shutil.rmtree(fine, ignore_errors=True)
    os.replace(tmp, fine)
    shutil.rmtree(seg, ignore_errors=True)


def prossimo(d, lav):
    """(atto, aspetta) secondo l'ultimo elenco."""
    f = leggi(d / "fare.json") or {}
    per_n = {a["n"]: a for a in lav["atti"]}
    for n in f.get("lista") or []:
        if n in per_n and not (d / "fatti" / nome(n) / "esito.json").exists():
            return per_n[n], True
    return None, bool(f.get("aspetta"))


def lavora(d, apri_browser=Browser):
    d = Path(d)
    lav, strada = leggi(d / "lavoro.json"), leggi(d / "strada.json") or STRADE[0]
    b = p = None
    cadute, ozio = 0, time.time()
    try:
        while True:
            a, aspetta = prossimo(d, lav)
            if a is None:
                if not aspetta or time.time() - ozio > ATTESA_NUOVI:
                    return
                time.sleep(0.3)
                continue
            n, seg, tot = a["n"], d / "pezzi" / nome(a["n"]), len(quadri(a))
            seg.mkdir(parents=True, exist_ok=True)
            dico(atto=n, progresso=0.0, dettaglio="preparo le scene" if p is None else "disegno le scene")
            try:
                if p is None:
                    b = apri_browser()
                    p = apri(b, lav, d)
                if lav.get("giro"):                       # come il telefono prima di ogni atto: soggetti e programmi della scheda grafica gia' pronti
                    pronto = json.loads(p.esegui(f"window.__video.prepara({{ atto: {json.dumps(a['id'])} }})", attesa=300) or "{}")
                    if not pronto.get("ok"):
                        raise ErroreBrowser("l'atto non si prepara: " + "; ".join(str(x.get("messaggio")) for x in (pronto.get("errori") or [])[:2]))
                lista, t0 = pezzi_di(a, seg), time.monotonic()          # monotonic: le ore di stop del Mac non sono lavoro
                gia = sum(y - x for x, y, f in lista if f.exists())
                fatti = gia
                for da, al, dest in lista:
                    if dest.exists():
                        continue

                    def passo(i, base=fatti, da=da):
                        k = base + i - da
                        v = (k - gia) / max(1e-3, time.monotonic() - t0)
                        dico(atto=n, progresso=round(k / tot, 4), manca=round((tot - k) / v, 1) if k - gia > 10 else None, dettaglio="disegno le scene")
                    disegna(p, da, al, strada, dest, passo)
                    fatti += al - da
                    passo(al)
                # con un atto ripreso a meta' il tempo si riporta a tutti i fotogrammi: serve a dividere bene i prossimi
                chiudi_atto(d, lav, a, seg, (time.monotonic() - t0) * tot / max(1, tot - gia) if tot > gia else 0)
                dico(finito=n)
                cadute, ozio = 0, time.time()
            except ErroreBrowser as e:
                cadute += 1
                print(f"immagini interrotte ({e}): riapro Chrome, tentativo {cadute}", flush=True)
                if b:
                    b.chiudi()
                b = p = None
                if cadute >= 3:
                    raise RuntimeError(f"Chrome non riesce a disegnare: {e}") from e
                time.sleep(2 * cadute)
    finally:
        if b:
            b.chiudi()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--lavoro", required=True)
    a = ap.parse_args()
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))     # chiude Chrome passando dai "finally"
    sorveglia_genitore()
    try:
        lavora(a.lavoro)
    except (RuntimeError, OSError, ImportError) as e:
        print(str(e) or type(e).__name__, flush=True)
        sys.exit(1)


if __name__ == "__main__":
    main()
