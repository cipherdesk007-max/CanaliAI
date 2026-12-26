#!/usr/bin/env python3
"""Il risultato da mandare a Claude: computer, versioni, addestramento, esame con le risposte vere, errori, registri.

  risultati/ultimo-risultato.txt   testo (pulsante Copia nella finestra)
  CanaliAI-per-Claude.zip          testo + esame + adattatore attuale, se c'è (~30 MB)

  python report.py --errore "..."  # usato dall'installer quando qualcosa va storto
"""
import argparse, os, platform, re, shutil, subprocess, sys, time, zipfile
from pathlib import Path

import adattatori
import dati
from comune import DAL_VIVO, ESAME, HOME, PACCHETTO, REGISTRO, RISULTATI, VERSIONE, coda_file, leggi_json, scrivi

RISULTATO = RISULTATI / "ultimo-risultato.txt"
LIBRERIE = ("torch", "transformers", "peft", "huggingface_hub", "safetensors", "pymobiledevice3", "pywebview")


def _sh(*cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=10).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def computer():
    from importlib.metadata import PackageNotFoundError, version
    ram = _sh("sysctl", "-n", "hw.memsize")
    out = [f"YT Manager AI per Mac {VERSIONE} · {platform.system()} {platform.mac_ver()[0] or platform.release()} · {platform.machine()}",
           f"CPU: {_sh('sysctl', '-n', 'machdep.cpu.brand_string') or platform.processor()} · core {os.cpu_count()}"
           + (f" · RAM {int(ram) // 2**30} GB" if ram.isdigit() else ""),
           f"Spazio libero: {shutil.disk_usage(HOME).free / 1e9:.0f} GB", f"Python {sys.version.split()[0]}"]
    for nome in LIBRERIE:
        try:
            out.append(f"  {nome} {version(nome)}")
        except PackageNotFoundError:
            out.append(f"  {nome}: non installato")
    return out


def modello():
    a = adattatori.attuale()
    i, e = a["info"], (leggi_json(HOME / "memo.json", {}) or {}).get("ultimo_esito")
    out = [f"Adattatore: {a['nome']} · {i.get('esempi')} esempi · errore di controllo {i.get('valid_loss')}" if a["nome"]
           else f"Adattatore: ancora nessuno (esempi tuoi: {dati.tutti()}, per cominciare ne servono {dati.MINIMO})", f"Precedente: {a['precedente'] or 'nessuno'}"]
    if e:
        out += [f"Ultimo addestramento: {e['esempi']} passaggi · errore {e.get('loss_prima')} -> {e.get('loss_dopo')} · "
                f"{e.get('secondi_per_esempio')} s per esempio · memoria {e.get('picco_gb')} GB · {e.get('modo')}",
                "loss: " + " ".join(str(x) for x in e.get("storia", []))]
    return out


def esempi():
    out = [f"  {f['nome']}: {f['esempi']} ({f['nuovi']} nuovi{'' if f['usato'] else ', SPENTO'}) "
           + ", ".join(f"{k} {n}" for k, n in f["tipi"]) for f in dati.elenco_file(adattatori.imparati())]
    return out + ["Regole dell'utente:", dati.testo_regole() or "  nessuna"]


def esame():
    r = leggi_json(ESAME)
    if not r or "video" not in r or "voto" not in r:
        return ["non ancora fatto"]
    out = [f"{r.get('data')} · {r.get('modello', '')} · {r['voto']} video col formato a posto", "(i fatti non sono controllati: leggi i copioni)"]
    for v in r["video"]:
        out += [f"\n### {v['argomento']}: {'formato a posto' if v['ok'] else 'da migliorare'} ({v['secondi']} s)", "; ".join(v["problemi"][:6]),
                "copione: " + v["copione"], "regia: " + v["regia"]]
    return out


def scrivi_rapporto(errore=""):
    parti = ["YT Manager AI: RISULTATO DEL MAC", time.strftime("%Y-%m-%d %H:%M"), "ESITO: " + (f"PROBLEMA: {errore}" if errore else "tutto a posto")]
    for titolo, f in (("COMPUTER", computer), ("MODELLO", modello), ("ESEMPI", esempi), ("ESAME", esame),
                      ("ULTIMO LAVORO", lambda: coda_file(DAL_VIVO, 60)), ("REGISTRO", lambda: coda_file(REGISTRO, 120)),
                      ("REGISTRO DELL'IPHONE", lambda: coda_file(HOME / "registro-iphone.txt", 60))):
        try:
            righe = f()
        except Exception as e:  # noqa: BLE001 - una parte che manca non deve far saltare le altre
            righe = [f"(non disponibile: {type(e).__name__}: {e})"]
        parti += ["", f"== {titolo} ==", *(righe or ["(vuoto)"])]
    testo = re.sub(r"(?i)(bearer|token|client[_ ]?id|password)[\"':= ]+[A-Za-z0-9._\-]{12,}", r"\1 ******", "\n".join(parti))
    scrivi(RISULTATO, testo.replace(str(Path.home()), "~"))
    return RISULTATO


def crea_pacchetto():
    a = adattatori.attuale()
    tmp = PACCHETTO.with_name(".pacchetto.tmp")
    with zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as z:
        for f in adattatori.PEFT if a["nome"] else ():
            z.write(a["cartella"] / f, f"adattatore/{f}")
        if a["nome"]:
            z.write(a["mlx"] / "canaliai.json", "adattatore/canaliai.json")
        for f, nome in ((RISULTATO, "risultato.txt"), (ESAME, "esame.json")):
            if f.exists():
                z.write(f, nome)
    os.replace(tmp, PACCHETTO)
    return PACCHETTO


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--errore", default="")
    f = scrivi_rapporto(ap.parse_args().errore)
    try:
        shutil.copy(f, Path.home() / "Desktop" / "CanaliAI-risultato.txt")
        print("Ho scritto CanaliAI-risultato.txt sulla Scrivania.")
    except OSError:
        print(f"Ho scritto {f}")
