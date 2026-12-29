#!/usr/bin/env python3
"""Telefono e Mac insieme: il motore vero del Mac con lo studio, contro un telefono finto che scrive gli stessi file dell'app.

  python -m unittest tests/test_insieme.py
  INSIEME_SWIFT=/percorso/prova …      in piu', contro il codice Swift vero dell'app (tools/prove/insieme, programma compilato da prova.sh)
  INSIEME_CHROME=1 …                   in piu', un atto vero disegnato con Chrome (lento)
"""
import asyncio, hashlib, json, os, shutil, subprocess, sys, tempfile, time, types, unittest, unittest.mock, uuid
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path[:0] = [str(QUI), str(QUI.parent)]
from test_studio import SCENA, Telefono as Base

SHA = lambda x: hashlib.sha256(x).hexdigest()  # noqa: E731


class Insieme(Base):
    def setUp(self):
        super().setUp()
        self.at = self.lm / "atti"
        self.rev = 100
        self.finto(pausa=0.05)

    def scena(self):
        voci = []
        for p in sorted((x for x in SCENA.rglob("*") if x.is_file()), key=lambda x: x.relative_to(SCENA).as_posix()):
            n = p.relative_to(SCENA).as_posix()
            if not (n.endswith(".js") and n.startswith(("lib/", "vendor/"))):
                voci.append({"nome": n, "byte": p.stat().st_size, "sha256": SHA(p.read_bytes())})
        i = SHA("".join(f"{v['nome']}\n{v['byte']}\n{v['sha256']}\n" for v in voci).encode())
        d = self.at / "scena" / i
        if not d.exists():
            t = self.at / ".scena-prova"                 # come l'app: compare tutta insieme
            for v in voci:
                (t / v["nome"]).parent.mkdir(parents=True, exist_ok=True)
                shutil.copy(SCENA / v["nome"], t / v["nome"])
            (t / "elenco.json").write_text(json.dumps(voci))
            d.parent.mkdir(parents=True, exist_ok=True)
            t.rename(d)
        return i

    def video(self, atti=4, file=None, giro=None, **altro):
        i = str(uuid.uuid4()).upper()
        lav = {"v": 1, "id": i, "titolo": "Il mare", "formato": "vertical", "scena": self.scena(), "campioni": 8, "quadri": atti * 90,
               "spec": {"seed": 7, "palette": {}, "campoNuovo": {"x": [1, 2]}, "shots": [{"style": "reveal", "hero": "sphere", "duration": 3, "caption": "È salato"}] * atti},
               "rms": [0.5] * atti * 180, "basso": [], "atti": [{"n": n, "da": n * 90, "a": n * 90 + 90, "passo": 1} for n in range(atti)]} | altro | (giro or {})
        t = self.at / f".{i}"
        t.mkdir(parents=True)
        (t / "lavoro.json").write_text(json.dumps(lav))
        for n, x in (file or {}).items():
            (t / n).write_bytes(x)
        t.rename(self.at / i)
        return i

    def giro(self, atti=4, sha=SHA, tempi=b'{"versione": 1, "durata": 12.000000000000002}', **altro):
        """Uno Short del giro nuovo, come lo mette sul cavo LavoriInsieme.swift: niente spec, scena.json e tempi.json accanto."""
        scena = '{"versione": 1, "atti": [], "titolo": "Perché è salato"}'.encode()
        dati = {"spec": None, "rms": [], "giro": {"scena": SHA(scena), "tempi": sha(tempi)}, "atti": [{"n": n, "da": n * 90, "a": n * 90 + 90, "passo": 1, "id": f"A{n + 1}"} for n in range(atti)]}
        return self.video(atti, {"scena.json": scena, "tempi.json": tempi, "correzioni.json": b"{}"}, dati, **altro)

    def elenco(self, *lista, attivo=None):
        self.rev += 1
        o = {"v": 1, "rev": self.rev, "lista": [{"id": i, "n": n} for i, n in lista], "telefono": "disegna atto 1", "coda": [{"titolo": "Il mare", "frase": "2 atti su 4", "fatti": 2, "atti": 4, "attivo": bool(lista) if attivo is None else attivo}]}
        (self.at / ".c").write_text(json.dumps(o))
        os.replace(self.at / ".c", self.at / "compiti.json")
        return self.rev

    def stato_atti(self):
        try:
            return json.loads((self.at / "stato.json").read_text())
        except (OSError, ValueError):
            return {}

    def arrivato(self, i, n):
        d = self.at / i / "fatti" / f"{n:03d}"
        return lambda: (d / "esito.json").exists() and d

    def disegnati(self): return (self.home / "atti.txt").read_text().split() if (self.home / "atti.txt").exists() else []
    def corso(self, i, n): return lambda: self.stato_atti().get("corso", {}).get("id") == i and self.stato_atti()["corso"]["n"] == n

    # ------------------------------------------------------------

    def test_strada(self):
        self.cavo(collegato=True); self.parti()
        p = self.aspetta(lambda: (self.lm / "mac.json").exists() and json.loads((self.lm / "mac.json").read_text()), "Mac presente")
        self.assertTrue(p["atti"]["pronto"]); self.assertTrue(p["atti"]["versione"])
        i = self.video()
        self.elenco((i, 3), (i, 2))
        for n in (3, 2):
            d = self.aspetta(self.arrivato(i, n), f"atto {n}")
            e, x = json.loads((d / "esito.json").read_text()), (d / "atto.mp4").read_bytes()
            self.assertEqual((e["v"], e["id"], e["n"], e["quadri"], e["byte"], e["sha256"]), (1, i, n, 90, len(x), SHA(x)))
        self.assertEqual(self.disegnati(), [f"{i}/3", f"{i}/2"], "nell'ordine dell'elenco, una volta sola, e solo i suoi")
        self.assertEqual(json.loads((self.at / i / "correzioni.json").read_text()), {"0": {"exposure": 0.9}}, "il controllo immagini arriva al telefono")
        lav = json.loads((self.home / "studio/atti" / i / "lavoro.json").read_text())
        self.assertEqual(lav["spec"]["campoNuovo"], {"x": [1, 2]}, "lo spec passa intero")
        self.assertEqual(self.http("/studio/stato")["insieme"]["telefono"], "disegna atto 1")
        for n in (3, 2):
            shutil.rmtree(self.at / i / "fatti" / f"{n:03d}")          # importati
        self.elenco((i, 1))
        self.aspetta(self.arrivato(i, 1), "un altro atto")
        shutil.rmtree(self.at / i); self.elenco()                       # video finito
        self.aspetta(lambda: not (self.home / "studio/atti" / i).exists(), "il Mac butta i suoi file")
        time.sleep(2)
        self.assertFalse((self.at / i).exists(), "e non ricrea cartelle tolte dall'app")
        self.assertEqual(len(self.disegnati()), 3)

    def test_atto_ripreso_dal_telefono(self):
        self.finto(pausa=1.0); self.cavo(collegato=True); self.parti()
        i = self.video()
        self.elenco((i, 3), (i, 2))
        self.aspetta(self.corso(i, 3), "disegna il 3")
        r = self.elenco((i, 2))                                         # il 3 se lo riprende il telefono
        s = self.aspetta(lambda: self.stato_atti().get("letta") == r and self.stato_atti(), "elenco letto")
        self.assertNotEqual((s.get("corso") or {}).get("n"), 3, "quando dice di aver letto l'ha gia' lasciato")
        self.finto(pausa=0.05)
        self.aspetta(self.arrivato(i, 2), "fa l'altro")
        self.assertFalse(self.arrivato(i, 3)())
        self.assertEqual(self.disegnati(), [f"{i}/3", f"{i}/2"])

    def test_cavo_staccato(self):
        self.finto(pausa=0.4); self.cavo(collegato=True); self.parti()
        i = self.video()
        self.elenco((i, 3), (i, 2), (i, 1))
        self.aspetta(self.corso(i, 3), "comincia")
        self.cavo(collegato=False)
        self.aspetta(lambda: len(self.disegnati()) >= 2, "continua anche senza cavo", 40)
        self.elenco((i, 2), (i, 1))                                     # intanto il telefono si e' ripreso il 3 (fatto da lui)
        self.cavo(collegato=True)
        self.aspetta(self.arrivato(i, 2), "consegna al ritorno", 40); self.aspetta(self.arrivato(i, 1), "e finisce", 40)
        self.assertFalse(self.arrivato(i, 3)(), "quello che il telefono non vuole piu' non si manda")
        self.assertEqual(len(self.disegnati()), len(set(self.disegnati())), "niente rifatto")

    def test_errore_e_file_rovinato(self):
        self.finto(pausa=0.02, rompi_atti=[3]); self.cavo(collegato=True); self.parti()
        i = self.video()
        r = self.elenco((i, 3), (i, 2))
        g = self.aspetta(lambda: self.stato_atti().get("guasti"), "errore detto all'app")[0]
        self.assertEqual((g["id"], g["n"], g["rev"]), (i, 3, r)); self.assertIn("scheda grafica", g["perche"])
        d = self.aspetta(self.arrivato(i, 2), "gli altri vanno avanti lo stesso")
        self.finto(pausa=0.02)
        self.elenco((i, 3), (i, 2))                                     # elenco nuovo: si ritenta
        self.aspetta(self.arrivato(i, 3), "ritentato")
        prima = len(self.disegnati())
        shutil.rmtree(d); self.elenco((i, 2))                           # arrivato rovinato: l'app lo butta e lo richiede
        self.aspetta(self.arrivato(i, 2), "rimandato")
        self.assertEqual(len(self.disegnati()), prima, "senza ridisegnarlo")
        shutil.rmtree(d); self.elenco((i, 2))
        self.aspetta(self.arrivato(i, 2), "la seconda volta")
        self.assertEqual(len(self.disegnati()), prima + 1, "si rifa'")

    def test_correzioni_del_telefono(self):
        self.finto(pausa=0.02); self.cavo(collegato=True); self.parti()
        i = self.video()
        (self.at / i / "correzioni.json").write_text('{"1": {"bloom": 0.4}}')
        self.elenco((i, 3))
        self.aspetta(self.arrivato(i, 3), "atto")
        mie = lambda: json.loads((self.home / "studio/atti" / i / "correzioni.json").read_text())  # noqa: E731
        self.assertEqual(mie(), {"1": {"bloom": 0.4}}, "usa quelle del telefono")
        self.finto(pausa=1.0); self.elenco((i, 2)); self.aspetta(self.corso(i, 2), "disegna")
        (self.at / i / "correzioni.json").write_text('{"1": {"bloom": 0.2}}')      # il telefono le ha rifatte mentre il cavo era staccato
        self.aspetta(lambda: mie() == {"1": {"bloom": 0.2}}, "vale il telefono"); self.finto(pausa=0.02)
        self.aspetta(self.arrivato(i, 2), "rifatto con quelle giuste")
        self.assertEqual(self.disegnati().count(f"{i}/2"), 2)

    def test_programma_chiuso_a_meta(self):
        self.finto(pausa=0.5); self.cavo(collegato=True); self.parti()
        i = self.video()
        self.elenco((i, 3), (i, 2))
        self.aspetta(self.corso(i, 2), "il secondo", 40)
        self.p.kill(); self.p.wait()
        self.finto(pausa=0.02); self.parti()
        self.aspetta(self.arrivato(i, 2), "riprende da solo", 40); self.aspetta(self.arrivato(i, 3), "il primo c'e'")
        self.assertEqual(self.disegnati().count(f"{i}/3"), 1, "quello finito resta")

    def test_giro_nuovo(self):
        self.finto(pausa=0.3); self.cavo(collegato=True); self.parti()
        p = self.aspetta(lambda: (self.lm / "mac.json").exists() and json.loads((self.lm / "mac.json").read_text()), "Mac presente")
        self.assertIs(p["atti"]["giro"], True, "dice di saperlo fare")
        i, rotto, brutto = self.giro(), self.giro(sha=lambda x: "0" * 64), self.giro(tempi=b"[1, 2")
        r = self.elenco((i, 3), (i, 2), (rotto, 1), (brutto, 0))
        self.aspetta(self.corso(i, 3), "disegna")
        self.cavo(collegato=False)                                      # cavo staccato a meta' atto
        self.aspetta(lambda: len(self.disegnati()) >= 2, "il Mac continua", 40)
        self.elenco((i, 2), (rotto, 1), (brutto, 0))                    # il 3 se l'e' ripreso il telefono
        self.cavo(collegato=True)
        self.aspetta(self.arrivato(i, 2), "consegna al ritorno", 40)
        self.assertFalse(self.arrivato(i, 3)(), "quello del telefono non si manda")
        g = self.aspetta(lambda: len(self.stato_atti().get("guasti", [])) == 2 and self.stato_atti()["guasti"], "gli altri li fa il telefono")
        self.assertEqual({x["id"]: x["perche"] for x in g}, {rotto: "tempi.json rovinato o mancante", brutto: "tempi.json scritto male"})
        self.assertEqual(self.disegnati(), [f"{i}/3", f"{i}/2"], "niente rifatto, niente disegnato da file rovinati")
        d = self.home / "studio/atti" / i
        self.assertEqual(json.loads((d / "tempi.json").read_text())["durata"], 12.000000000000002, "stessi numeri del telefono")
        self.assertEqual([a["id"] for a in json.loads((d / "lavoro.json").read_text())["atti"]], ["A1", "A2", "A3", "A4"])

    def test_lavori_non_validi(self):
        self.cavo(collegato=True); self.parti()
        brutto = self.video(atti=2, formato="quadrato")
        lungo = self.video(atti=2, atti_=0)
        r = self.elenco((brutto, 0), (lungo, 1))
        self.aspetta(self.arrivato(lungo, 1), "quello buono si fa")
        self.aspetta(lambda: [g["id"] for g in self.stato_atti().get("guasti", [])] == [brutto] and self.stato_atti()["letta"] == r, "quello scritto male lo fa il telefono")
        from studio import atti, protocollo
        for n in ("../x", "/etc/passwd", ".nascosto", "a/../../b", "a//b", "a\nb"):
            self.assertFalse(atti.NOME_FILE.match(n) and ".." not in n, n)
        with self.assertRaises(protocollo.NonValido):
            atti.valida(b'{"v":1', "x")

    def test_oggetti_dentro_la_scena(self):
        """Foto e oggetti 3D fatti apposta viaggiano dentro `creati`: li' e solo li' passa un testo lungo, e solo se e' base64."""
        from studio import atti, protocollo as P
        grosso = "AbC+/9" * 466_034 + "=="                                 # un oggetto intero: 65.536 macchie da 32 byte
        scena = lambda **x: {"creati": {"creato_statua": {"macchie": {"dati": "AA==", **x}}}, "atti": [{"testo": "Ecco"}]}  # noqa: E731
        atti._json(scena(dati=grosso)); atti._json(scena(immagine="data:image/jpeg;base64," + grosso))
        for x in (scena(dati=grosso + "<"), scena(dati="A" * 3_200_001), scena(dati="parola " * 4000), {"atti": [{"testo": grosso}]}, {"altro": {"creati": grosso}}):
            with self.assertRaises(P.NonValido):
                atti._json(x)
        posto = lambda x: {"posti": {"P1": {"immagine": "data:image/jpeg;base64," + x}}}  # noqa: E731     i posti disegnati (Posto.swift)
        atti._json(posto("AbC+" * 90_000))
        for x in (posto("AbC+" * 100_000), posto("parola " * 4000)):
            with self.assertRaises(P.NonValido):
                atti._json(x)
        foto = lambda k, x: {"spec": {"shots": [{"reale": [{k: x}]}]}}  # noqa: E731     foto vere dei video lunghi: src, maschera e fotogrammi
        for k, x in (("src", "data:image/jpeg;base64," + grosso), ("maschera", "data:image/jpeg;base64," + grosso), ("foto", ["data:image/jpeg;base64," + grosso] * 3)):
            atti._json(foto(k, x))
        for x in (foto("src", grosso + "<"), foto("src", "A" * 6_700_001), {"spec": {"shots": [{"title": grosso}]}}, {"spec": {"reale": grosso}}):
            with self.assertRaises(P.NonValido):
                atti._json(x)

    def test_nomi_con_a_capo(self):
        """`$` in Python accetta un a capo in fondo: un nome cosi' non deve passare."""
        from studio import atti, protocollo as P
        for r, n in ((P.ID, str(uuid.uuid4()).upper()), (P.IMPRONTA, "a" * 64), (P.COLORE, "#a0b1c2"), (atti.NOME_FILE, "index.html"), (atti.ATTO, "A1")):
            self.assertTrue(r.match(n)); self.assertFalse(r.match(n + "\n"), n)

    def test_disco_del_mac_pieno(self):
        """La pagina 3D non ci sta: il collegamento resta su, il Mac dice perche', e quando c'e' posto si va avanti da soli."""
        self.env["PROVA_DISCO_PIENO"] = str(self.home / "pieno")
        (self.home / "pieno").write_text("x")
        self.finto(pausa=0.02); self.cavo(collegato=True); self.parti()
        i = self.giro()
        self.elenco((i, 3))
        self.aspetta(lambda: self.righe("No space left"), "lo dice", 30)
        time.sleep(4)
        self.assertEqual(self.righe("problema col telefono"), 0, "il collegamento non cade")
        self.assertLessEqual(self.righe("pagina 3D dell'app non leggibile"), 1, "e non ritenta ogni secondo")
        self.assertFalse(list((self.home / "studio/atti").glob(".*")), "niente copie a meta' sul disco pieno")
        self.assertEqual(self.disegnati(), [])
        (self.home / "pieno").unlink()
        self.aspetta(self.arrivato(i, 3), "c'e' posto: riparte da solo", 80)

    def test_due_short_in_coda(self):
        self.finto(pausa=0.05); self.cavo(collegato=True); self.parti()
        a, b = self.giro(), self.giro()
        self.elenco((a, 3), (b, 3), (b, 2))
        for i, n in ((a, 3), (b, 3), (b, 2)):
            d = self.aspetta(self.arrivato(i, n), f"atto {n}")
            self.assertEqual((d / "atto.mp4").read_text(), f"mac {i} {n}", "ogni atto al suo video")
        shutil.rmtree(self.at / a); self.elenco((b, 1))                  # il primo e' finito: l'altro non ne risente
        self.aspetta(self.arrivato(b, 1), "l'altro va avanti")
        self.assertEqual(len(self.disegnati()), 4)

    def test_cavo_che_va_e_viene(self):
        self.finto(pausa=0.12); self.cavo(collegato=True); self.parti()
        i = self.giro()
        self.elenco(*[(i, n) for n in (3, 2, 1, 0)])
        self.aspetta(self.corso(i, 3), "comincia")
        for k in range(6):
            self.cavo(collegato=False); time.sleep(0.4 + 0.3 * (k % 3)); self.cavo(collegato=True); time.sleep(0.9)
        for n in range(4):
            d = self.aspetta(self.arrivato(i, n), f"atto {n}", 60)
            e = json.loads((d / "esito.json").read_text())
            self.assertEqual(e["sha256"], SHA((d / "atto.mp4").read_bytes()))
        self.assertEqual(sorted(self.disegnati()), [f"{i}/{n}" for n in range(4)], "niente rifatto")

    def test_addestramento_in_pausa(self):
        self.finto(pausa=0.2); self.esempi(12); self.cavo(collegato=True); self.parti()
        self.aspetta(self.fase("addestro"), "addestramento partito")
        i = self.video()
        self.elenco((i, 3))
        d = self.aspetta(self.arrivato(i, 3), "atto fatto durante l'addestramento", 40)
        self.assertEqual(self.righe("addestramento sospeso"), 1)
        shutil.rmtree(d); self.elenco(attivo=True); time.sleep(5)        # il Mac e' libero, ma il telefono sta ancora finendo il video
        self.assertFalse(self.fase("addestro")(), "l'addestramento aspetta la fine del video")
        self.finto(pausa=0.02); self.elenco(attivo=False)
        self.aspetta(self.consegnati, "poi riprende e finisce", 60)

    @unittest.skipUnless(os.environ.get("INSIEME_SWIFT"), "serve il programma di tools/prove/insieme (TIENI=percorso prova.sh)")
    def test_codice_vero_dell_app(self):
        """Uno Short e un video lungo: le decisioni e i file sono quelli del codice Swift dell'app, dall'altra parte c'e' il motore vero."""
        self.finto(pausa=0.1); self.cavo(collegato=True); self.parti()
        r = subprocess.run([os.environ["INSIEME_SWIFT"], "--telefono", str(self.docs), str(self.home / "telefono"), str(SCENA)], capture_output=True, text=True, timeout=110)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr + (self.home / "uscita.txt").read_text()[-2000:])
        righe = [x.split() for x in r.stdout.splitlines() if x.split()[-1:] in (["giusto"], ["SBAGLIATO"])]
        self.assertTrue(righe and all(x[2] == "giusto" for x in righe), r.stdout)
        mac = [x[0] for x in righe if x[1] == "mac"]
        self.assertTrue(mac and len(mac) < len(righe), "hanno lavorato tutti e due")
        self.assertEqual(len(self.disegnati()), len(mac), "il Mac non ha disegnato niente a vuoto")


class Pezzi(unittest.TestCase):
    """Casi che nella realta' chiedono minuti, un iPhone pieno o un Mac che si addormenta: solo la parte del Mac che decide."""
    ID = "00000000-0000-4000-8000-000000000001"

    def setUp(self):
        from studio import atti as A
        t = tempfile.TemporaryDirectory(); self.addCleanup(t.cleanup)
        self.A, self.casa = A, Path(t.name)
        p = unittest.mock.patch.object(A, "CASA", self.casa); p.start(); self.addCleanup(p.stop)
        self.s = types.SimpleNamespace(m=types.SimpleNamespace(telefono={"collegato": True}), testi=unittest.mock.Mock(), chiusura=False, aperti=lambda: [], _basta=lambda j: False)
        self.a = A.Atti(self.s)
        (self.casa / "scena/x").mkdir()
        (self.casa / self.ID).mkdir()
        (self.casa / self.ID / "breve.json").write_text(json.dumps({"titolo": "Il mare", "scena": "x", "atti": 4}))
        self.k = (self.ID, 1)
        self.a.lista, self.a.letta = [self.k], 7

    def finito(self):
        d = self.casa / self.ID / "fatti/001"; d.mkdir(parents=True)
        (d / "atto.mp4").write_bytes(b"x"); (d / "esito.json").write_text("{}")

    def test_iphone_pieno(self):
        """Tre volte senza spazio: l'atto esce da `pronti` e torna al telefono, e la finestra dice perche'."""
        from telefono import Pieno
        stato, pieno = {}, True

        class C:
            async def elenco(self, rel): return []
            async def scrivi(self, rel, x): stato.update(x)
            async def metti_cartella(self, *_):
                if pieno:
                    raise Pieno("L'iPhone è pieno")
                return True
        self.finito()
        for volta in (1, 2):
            asyncio.run(self.a._consegna(C(), self.k)); asyncio.run(self.a._battito(C()))
            self.assertEqual((stato["pronti"], stato["guasti"]), ([{"id": self.ID, "n": 1}], []), f"alla {volta} si aspetta ancora")
            self.assertGreater(self.a._no[self.k], time.time() + 50, "una prova al minuto")
            self.assertIn("libera un po' di spazio", self.a.per_finestra()["mac"])
        asyncio.run(self.a._consegna(C(), self.k)); asyncio.run(self.a._battito(C()))
        self.assertEqual(stato["pronti"], [])
        self.assertEqual([(g["id"], g["n"], g["rev"]) for g in stato["guasti"]], [(self.ID, 1, 7)])
        self.assertEqual(self.a.da_fare(), [], "il Mac non lo ridisegna da solo")
        self.assertIn("iPhone è pieno", self.a.per_finestra()["mac"], "si vede anche dopo")
        self.a.guasti.clear(); self.finito(); pieno = False              # l'app lo richiede, e adesso c'e' posto
        asyncio.run(self.a._consegna(C(), self.k))
        self.assertIn(self.k, self.a.consegnati); self.assertEqual(self.a.per_finestra()["mac"], "libero")

    def test_memoria_piena_si_dice(self):
        import psutil
        from studio import studio as S
        vuota = types.SimpleNamespace(available=1e9)
        with unittest.mock.patch.object(psutil, "virtual_memory", lambda: vuota), unittest.mock.patch.object(S, "DISCO_VIDEO", 0), unittest.mock.patch.object(self.A, "log"):
            self.a.esegui()
            self.assertIn(self.k, self.a.guasti)
            self.assertEqual(self.a.per_finestra()["mac"], "non disegno: memoria del Mac piena, chiudi qualche app")
            self.a.ultimo_no = (time.time() - self.A.AVVISO - 1, "vecchio"); self.assertEqual(self.a.per_finestra()["mac"], "libero", "dopo un po' non vale piu'")
            self.a.ultimo_no = (time.time(), "memoria"); vuota.available = 9e9; self.a.guasti.clear()
            self.s._processo = lambda cmd, j: self.finito()
            self.a.esegui()
        self.assertEqual(self.a.per_finestra()["mac"], "manda un atto al telefono"); self.assertEqual(self.a.ultimo_no[1], "", "riuscito: non se ne parla piu'")

    def test_pagina_lenta(self):
        """Il tempo dichiarato vale anche se la pagina e' occupata e non risponde."""
        from studio import fai_atti as F, fai_video as V
        attese, lav = [], {"scena": "x", "quadri": 90, "atti": [{"id": "A1", "da": 0, "a": 90}]}

        class P:
            errori = []
            def vai(self): pass
            def esegui(self, js, attesa=60, silenzio=None):
                attese.append(attesa)
                return json.dumps({"ok": True}) if "esito" in js else json.dumps({"fotogrammi": 90, "atti": lav["atti"]}) if "linea()" in js else True
        V._aspetta(P(), "x", 120); self.assertAlmostEqual(attese.pop(), 120, delta=1)
        d = self.casa / self.ID
        for n in ("scena.json", "tempi.json"):
            (d / n).write_text("{}")
        F.apri_giro(types.SimpleNamespace(pagina=lambda *_: P()), lav, d)
        for x in attese[:3]:
            self.assertAlmostEqual(x, 300, delta=1)

    def test_stop_a_meta_atto(self):
        """Il Mac dorme tre ore a meta' atto: l'orologio salta, il tempo di lavoro no."""
        from studio import fai_atti as F
        d = self.casa / self.ID
        lav = {"id": self.ID, "atti": [{"n": 1, "da": 0, "a": 300, "passo": 1}]}
        for n, x in (("lavoro.json", lav), ("strada.json", {}), ("fare.json", {"lista": [1], "aspetta": False})):
            (d / n).write_text(json.dumps(x))
        salto, secondi, vero, dette = [0], [], time.time, []

        def disegna(p, da, a, strada, dest, passo):
            salto[0] += 3 * 3600; dest.write_bytes(b"x")

        def chiudi(d, lav, a, seg, s):
            secondi.append(s); self.finito()
        with unittest.mock.patch.multiple(F, disegna=disegna, chiudi_atto=chiudi, apri=lambda *_: None, dico=lambda **k: dette.append(k)), unittest.mock.patch.object(time, "time", lambda: vero() + salto[0]):
            F.lavora(d, lambda: unittest.mock.Mock())
        self.assertLess(secondi[0], 60); self.assertLess(max(x.get("manca") or 0 for x in dette), 60)


@unittest.skipUnless(os.environ.get("INSIEME_CHROME"), "disegna davvero con Chrome: lento")
class Disegno(unittest.TestCase):
    """fai_atti.py vero, con la pagina 3D vera."""

    def test_atto_vero(self):
        import tempfile
        from studio import fai_atti as F, fai_video as V
        with tempfile.TemporaryDirectory() as t:
            d = Path(t) / "lavoro"
            d.mkdir()
            shutil.copytree(SCENA, Path(t) / "scena/x")
            v, r = V.campione("vertical", "cinematic")
            spec = V.specifica(v, r) | {"samples": int(os.environ.get("CANALIAI_CAMPIONI", "8"))}
            atti = [{"n": 0, "da": 13, "a": 18, "passo": 1}, {"n": 1, "da": 15, "a": 75, "passo": 30}]
            V.scrivi(d / "lavoro.json", {"v": 1, "id": "A", "formato": "vertical", "scena": "x", "quadri": 120, "spec": spec, "rms": r["rms"], "basso": [], "atti": atti})
            V.scrivi(d / "strada.json", V.STRADE[3])
            for lista in ([0], [1]):                                  # due aperture diverse: la seconda usa le correzioni scritte dalla prima
                V.scrivi(d / "fare.json", {"lista": lista, "aspetta": False})
                F.lavora(d)
                self.assertTrue((d / "correzioni.json").exists())
            def quadro(n, k):
                return V.np.frombuffer(V.ff("-v", "error", "-i", d / f"fatti/{n:03d}/atto.mp4", "-vf", f"select=eq(n\\,{k})", "-frames:v", 1, "-f", "rawvideo", "-pix_fmt", "rgb24", "-").stdout, V.np.uint8).astype(int)
            for n, tot in ((0, 5), (1, 2)):
                self.assertEqual(json.loads((d / f"fatti/{n:03d}/esito.json").read_text())["quadri"], tot)
            a, b, c = quadro(0, 2), quadro(1, 0), quadro(1, 1)
            self.assertEqual(len(a), 1080 * 1920 * 3)
            uguali, diversi = abs(a - b).mean(), abs(a - c).mean()
            print(f"stesso fotogramma da due aperture: {uguali:.2f} su 255; scene diverse: {diversi:.2f}")
            self.assertLess(uguali, 2, "lo stesso fotogramma viene uguale")
            self.assertGreater(diversi, 2)

    def test_oggetti_3d_grandi(self):
        """Lo Short piu' pesante che l'app puo' mandare: tre oggetti 3D interi (via "macchie", 65.536 macchie l'uno, piu' di 8 MB di scena). Passa i controlli del Mac ed esce disegnato."""
        import base64, tempfile
        import numpy as np
        from studio import atti as A, fai_atti as F, fai_video as V
        from studio.browser import Browser

        def palla(rgb, n=65_536):                                 # un .splat: posizione e misure in float, colore, rotazione (128 = 0)
            r = np.random.default_rng(3).normal(size=(n, 3))
            f = np.empty((n, 6), "<f4")
            f[:, :3], f[:, 3:] = 0.5 * r / np.linalg.norm(r, axis=1, keepdims=True), 0.008
            b = np.empty((n, 8), "u1")
            b[:] = (*rgb, 255, 255, 128, 128, 128)
            return base64.b64encode(np.hstack([f.view("u1").reshape(n, 24), b]).tobytes()).decode()
        prova = QUI.parents[2] / "tools/prove/giro/contratto"
        scena, tempi = (json.loads((prova / f"provino3d.{x}.json").read_text()) for x in ("scena", "tempi"))
        scena["catalogo"] = json.loads((SCENA / "catalogo.json").read_text())["impronta"]
        c, colori = next(iter(scena["creati"].values())), {"uno": (220, 60, 40), "due": (60, 190, 70), "tre": (60, 90, 230)}
        scena["creati"] = {f"creato_{k}": c | {"nome": k, "parole": [k], "macchie": c["macchie"] | {"dati": palla(v)}} for k, v in colori.items()}
        scena["soggetti"] = {f"s{i}": {"costruttore": f"creato_{k}", "parametri": {}} for i, k in enumerate(colori)}
        for i, a in enumerate(scena["atti"]):
            a["frasi"][0]["immagini"][0]["parte"] = f"s{i % 3}.insieme"
        byte = {"scena": json.dumps(scena).encode(), "tempi": json.dumps(tempi).encode()}
        self.assertGreater(len(byte["scena"]), 8_000_000)
        self.assertLess(len(byte["scena"]), A.MASSIMO)
        with tempfile.TemporaryDirectory() as t:
            i, d = str(uuid.uuid4()).upper(), Path(t) / "lavoro"
            d.mkdir()
            shutil.copytree(SCENA, Path(t) / "scena" / ("0" * 64), ignore=shutil.ignore_patterns("lib", "vendor"))      # come sul cavo: senza i sorgenti
            for n, x in byte.items():
                (d / f"{n}.json").write_bytes(x)
                A._json(json.loads(x))
            with Browser() as b:                                  # i tagli li dice la pagina, come fa sul telefono
                p = b.pagina(360, 640, 1, F.file_della_pagina({"scena": "0" * 64}, d), f"{F.ERRORI} window.__scena = {json.dumps(scena)}; window.__tempi = {json.dumps(tempi)};")
                p.vai()
                F._aspetta(p, "window.__ready === true", 120)
                e = json.loads(p.esegui("window.__video.esito()"))
                self.assertTrue(e["ok"], [x for x in e.get("errori") or [] if x["livello"] != "avvisa"])
                linea = json.loads(p.esegui("window.__video.linea()"))
            lav = A.valida(json.dumps({"v": 1, "id": i, "titolo": "Oggetti", "formato": "vertical", "scena": "0" * 64, "campioni": 8, "quadri": linea["fotogrammi"], "rms": [], "basso": [],
                                       "giro": {n: SHA(x) for n, x in byte.items()}, "atti": [a | {"n": n, "passo": 1} for n, a in enumerate(linea["atti"])]}).encode(), i)
            for a in lav["atti"]:
                a["passo"] = 100_000                              # un fotogramma per atto: qui non c'e' la scheda grafica
            V.scrivi(d / "lavoro.json", lav)
            V.scrivi(d / "strada.json", V.STRADE[3])
            V.scrivi(d / "fare.json", {"lista": [0, 1, 2], "aspetta": False})
            F.lavora(d)
            for n, (nome, rgb) in enumerate(colori.items()):
                q = np.frombuffer(V.ff("-v", "error", "-i", d / f"fatti/{n:03d}/atto.mp4", "-frames:v", 1, "-f", "rawvideo", "-pix_fmt", "rgb24", "-").stdout, np.uint8).reshape(1920, 1080, 3).astype(int)
                k, altri = int(np.argmax(rgb)), [x for x in range(3) if x != int(np.argmax(rgb))]
                suoi = float((q[..., k] > q[..., altri].max(-1) + 40).mean())
                print(f"oggetto {nome}: {100 * suoi:.0f}% del fotogramma")
                self.assertGreater(suoi, 0.03, f"l'oggetto {nome} si vede, col suo colore")


for _n in [n for n in dir(Base) if n.startswith("test_") and n not in vars(Insieme)]:
    setattr(Insieme, _n, None)
del Base

if __name__ == "__main__":
    unittest.main()
