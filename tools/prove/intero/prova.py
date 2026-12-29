#!/usr/bin/env python3
"""Un caso della prova intera, dalla frase in chat al file MP4 (vedi prova.sh): prova.py CASO BIN USCITA
Alla fine guarda il video finito, non quello che i passi dicono di aver fatto."""
import json, os, re, subprocess, sys, time, unittest, wave
from pathlib import Path

QUI = Path(__file__).resolve().parent
RADICE = QUI.parents[2]
sys.path[:0] = [str(RADICE / "training/pc/tests"), str(RADICE / "training/pc")]
from test_insieme import Insieme
from studio import fai_video as V

np = V.np
CASO, BIN, D = QUI / "registrate" / sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
SCENA = Path(os.environ["SCENA"])
FF, FP = os.environ.get("CANALIAI_FFMPEG", "ffmpeg"), os.environ.get("FFPROBE", "ffprobe")
W, H, HZ = 360, 640, 24000
T0 = time.time()
senza_swift = {k: v for k, v in os.environ.items() if k != "LD_LIBRARY_PATH"}
leggi = lambda n: json.loads((D / n).read_text())  # noqa: E731


def dico(t): print(f"  {time.time() - T0:5.1f} s  {t}", flush=True)


def esci(t):
    print(f"NO    {sys.argv[1]}: {t}", flush=True)
    os._exit(1)


def lancia(*c):
    if subprocess.run([str(x) for x in c]).returncode:
        esci(f"si e' fermato in {Path(c[0]).name}: il motivo e' qui sopra")


def ff(*a, **k):
    r = subprocess.run([FF, "-v", "error", "-y", *map(str, a)], capture_output=True, env=senza_swift, **k)
    if r.returncode:
        esci(f"ffmpeg: {r.stderr.decode()[-300:]}")
    return r.stdout


def punti(file, filtro="null", w=W, h=H):
    x = np.frombuffer(ff("-i", file, "-vf", filtro, "-f", "rawvideo", "-pix_fmt", "rgb24", "-"), np.uint8)
    return x.reshape(-1, h, w, 3)


def voce(v):
    """L'audio finto: un suono diverso per ogni parola, silenzio fra una frase e l'altra."""
    x = np.zeros(int(v["durata"] * HZ), np.float32)
    for f in v["frasi"]:
        parole = f.get("parole") or list(np.linspace(f["inizio"], f["fine"], 6)[:-1])
        for k, (a, b) in enumerate(zip(parole, parole[1:] + [f["fine"]])):
            t = np.arange(int(a * HZ), min(len(x), int(b * HZ))) / HZ
            if len(t):
                x[int(a * HZ):int(a * HZ) + len(t)] = .3 * np.sin(2 * np.pi * (140 + 23 * (k % 7)) * t) * np.hanning(len(t)) ** .3
    with wave.open(str(D / "voce.wav"), "wb") as o:
        o.setnchannels(1), o.setsampwidth(2), o.setframerate(HZ)
        o.writeframes((x * 32767).astype("<i2").tobytes())


class Vera(Insieme):
    def parti(self):
        self.registro = open(self.home / "uscita.txt", "a")
        self.addCleanup(self.registro.close)
        self.p = subprocess.Popen([sys.executable, str(QUI / "mac.py")], stdout=self.registro, stderr=subprocess.STDOUT,
                                  env=dict(senza_swift, CANALIAI_HOME=str(self.home), FINTO_IPHONE=str(self.disco), CANALIAI_ESAME="0", CANALIAI_PORTA=str(self.porta), CANALIAI_PYTHON_OK="1", **self.env))
        self.aspetta(self.gui, "finestra")

    def runTest(self):
        self.env = {"PROVA_STRADA": json.dumps(V.STRADE[3]), "CANALIAI_FFMPEG": FF, "CANALIAI_VOCE": "x", "CANALIAI_CHROME": os.environ["CHROME_MAC"]}
        self.cavo(collegato=True)
        self.parti()
        dico("programma del Mac acceso, cavo collegato")
        r = subprocess.run([str(BIN / "percorso"), "--mac", str(D), str(self.docs), str(self.home / "telefono"), str(SCENA)], stdout=subprocess.PIPE, text=True)
        diario = (self.home / "uscita.txt").read_text(errors="replace")
        (D / "diario-mac.txt").write_text(diario)
        print("".join(x + "\n" for x in r.stdout.splitlines() if not x.startswith("ATTO ")), end="", flush=True)
        if r.returncode:
            esci("il Mac non ha finito gli atti. Ultime righe del suo registro:\n" + diario[-1500:])
        guai = [x for x in diario.splitlines() if re.search(r"Traceback|Exception|\berrore\b|non riesc|interrott", x, re.I)]
        if guai:
            esci("il registro del Mac ha errori: " + " | ".join(guai[:3]))
        unisci([Path(x.split(" ", 3)[3]) for x in r.stdout.splitlines() if x.startswith("ATTO ")])


def unisci(file):
    """Al posto di Muxer (AVFoundation). Con tutti i fotogrammi gli atti si attaccano come sono; con uno ogni `passo` ognuno resta sullo schermo fino al suo seguente."""
    L, finale = leggi("dafare.json"), D / "finale.mp4"
    coda = ["-i", D / "voce.wav", "-map", "0:v", "-map", "1:a", "-c:a", "aac", "-b:a", "96k"]
    if L["passo"] == 1:
        (D / "elenco.txt").write_text("".join(f"file '{f}'\n" for f in file))
        ff("-f", "concat", "-safe", "0", "-i", D / "elenco.txt", *coda, "-c:v", "copy", finale)
        return
    p = subprocess.Popen([FF, "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r", "10", "-i", "-", *map(str, coda), "-c:v", "libx264", "-preset", "ultrafast", "-crf", "20", "-pix_fmt", "yuv420p", str(finale)], stdin=subprocess.PIPE, env=senza_swift)
    tutti = {}
    for a, f in zip(L["atti"], file):
        q = punti(f)
        attesi = range(a["da"], a["a"], a["passo"])
        if len(q) != len(attesi):
            esci(f"l'atto {a['n'] + 1} ha {len(q)} fotogrammi invece di {len(attesi)}")
        tutti |= dict(zip(attesi, q))
    quando = sorted(tutti)
    for k in range(0, L["quadri"], 3):
        p.stdin.write(tutti[max(x for x in quando if x <= k)].tobytes())
    p.stdin.close()
    if p.wait():
        esci("il video non si unisce")


def controlla():
    L, tempi, scena, v, finale = leggi("dafare.json"), leggi("tempi.json"), leggi("scena.json"), leggi("giro/voce.json"), D / "finale.mp4"
    if not finale.exists():
        esci("il file MP4 non c'e'")
    info = json.loads(subprocess.run([FP, "-v", "error", "-show_streams", "-show_format", "-of", "json", str(finale)], capture_output=True, env=senza_swift).stdout)
    tipi = {s["codec_type"]: s for s in info["streams"]}
    if set(tipi) != {"video", "audio"}:
        esci(f"tracce del video: {sorted(tipi)}")
    for che, d in (("il file", info["format"]["duration"]), ("il video", tipi["video"]["duration"]), ("l'audio", tipi["audio"]["duration"])):
        if abs(float(d) - tempi["durata"]) > 0.3:
            esci(f"{che} dura {float(d):.2f} s, i tempi della scena dicono {tempi['durata']:.2f}")
    # fotogrammi: due al secondo, piccoli
    q = punti(finale, "fps=2,scale=90:160", 90, 160).astype(np.int16)
    neri = [i / 2 for i, x in enumerate(q) if x.mean() < 6 or x.std() < 4]
    if neri:
        esci(f"fotogrammi neri o vuoti a {neri[:6]} secondi")
    fermo, inizio = max(4.0, 2.5 * L["passo"] / 30), 0
    for i in range(1, len(q) + 1):
        if i == len(q) or np.abs(q[i] - q[inizio]).mean() > 0.6:
            if (i - inizio) / 2 > fermo:
                esci(f"immagine ferma da {inizio / 2:.1f} a {i / 2:.1f} secondi")
            inizio = i
    # audio: si sente dove c'e' una frase, tace fra una e l'altra
    x = np.abs(np.frombuffer(ff("-i", finale, "-map", "0:a", "-ac", "1", "-ar", HZ, "-f", "s16le", "-"), np.int16).astype(np.float32)) / 32768
    forte = lambda a, b: float(x[int(a * HZ):int(b * HZ)].mean())  # noqa: E731
    mute = [f["id"] for f in tempi["frasi"] if forte(f["inizio"], f["fine"]) < .05]
    piene = [a["id"] for a, b in zip(tempi["frasi"], tempi["frasi"][1:]) if b["inizio"] - a["fine"] > .3 and forte(a["fine"] + .1, b["inizio"] - .08) > .02]
    if mute or piene:
        esci(f"audio fuori tempo: frasi mute {mute}, pause con la voce {piene}")
    # le figure della scheda: una per immagine della scena, nessuna nera, nessuna uguale a un'altra
    ids, viste = [m["id"] for a in scena["atti"] for f in a["frasi"] for m in f["immagini"]], {}
    for i in ids:
        f = D / f"giro/{i}.jpg"
        if not f.exists():
            esci(f"manca la figura {i}")
        p = punti(f, "scale=60:106", 60, 106)[0].astype(np.int16)
        if p.std() < 4:
            esci(f"la figura {i} e' vuota")
        viste[i] = p
    # sottotitoli: dove il telefono dice che c'e' il testo, il fotogramma del Mac deve somigliare a quello con le scritte, non a quello senza
    detti = 0
    for a, f in zip(L["atti"], L["prove"]):
        con, senza = (punti(D / f"telefono-{a['n']}{x}.png")[0].astype(np.int16) for x in ("", "-senza"))
        suo = punti(finale, f"select=gte(t\\,{f / 30 - .001:.3f}),scale={W}:{H}")[0].astype(np.int16)
        dove = np.abs(con - senza).max(2) > 60
        parla = any(x["inizio"] + .2 < f / 30 < x["fine"] for x in tempi["frasi"])
        if parla and dove.sum() < 150:
            esci(f"a {f / 30:.1f} secondi la voce parla e i sottotitoli non ci sono")
        if dove.sum() >= 150:
            if np.abs(suo - con)[dove].mean() >= np.abs(suo - senza)[dove].mean() * .6:
                esci(f"a {f / 30:.1f} secondi nel video finito mancano i sottotitoli")
            detti += 1
    if detti * 2 < len(L["atti"]):
        esci(f"sottotitoli visti solo in {detti} atti su {len(L['atti'])}")
    male = [r for r in (D / "diario.txt").read_text().splitlines() if re.search(r"^\[(?:Pagina|Conti)\].*(?:rifiutata|nera)|^ERRORE", r)]
    if male:
        esci("il diario ha avvisi d'errore: " + male[0])
    print(f"ok    {sys.argv[1]}: {finale.stat().st_size // 1024} KB, {float(info['format']['duration']):.1f} s (tempi {tempi['durata']:.1f}), {len(tempi['frasi'])} frasi con voce, {len(ids)} figure, {len(L['atti'])} atti del Mac, sottotitoli visti in {detti}", flush=True)


lancia(BIN / "chat", CASO, D)
lancia(BIN / "percorso", CASO, D)
voce(leggi("giro/voce.json"))
r = unittest.TextTestRunner(stream=open(D / "unittest.txt", "w")).run(Vera())
if not r.wasSuccessful():
    esci("il telefono finto o il programma del Mac non partono:\n" + (r.errors + r.failures)[0][1][-1500:])
dico("atti uniti con la voce")
controlla()
# il foglio: le frasi brutte si dicono sempre, e fermano la prova solo con BELLO=1. Si giudicano con gli occhi, e una scena da rifare non vuol dire che la strada e' rotta
f = subprocess.run([sys.executable, Path(__file__).with_name("foglio.py"), D], capture_output=True, text=True)
print("".join(f"      {r}\n" for r in (f.stdout + f.stderr).splitlines()), end="", flush=True)
if f.returncode and (os.environ.get("BELLO") == "1" or "foglio: " not in f.stdout):
    esci("il foglio ha frasi brutte")
