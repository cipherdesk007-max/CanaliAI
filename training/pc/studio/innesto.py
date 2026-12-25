"""Aggancia lo studio al motore senza toccare i suoi file: basta `studio.innesto.innesta(m)` dopo aver creato il Motore, prima della finestra."""
import asyncio, threading
from pathlib import Path

QUI = Path(__file__).resolve().parent


def innesta(m):
    import adattatori
    import gui
    from .studio import Studio

    # la prima volta l'adattatore iniziale si crea da piu' fili insieme (finestra, coda, cavo) e uno cancella la copia dell'altro: uno alla volta
    attuale, solo_uno = adattatori.attuale, threading.RLock()

    def _attuale():
        with solo_uno:
            return attuale()
    adattatori.attuale = _attuale
    s = m.studio = Studio(m)

    # ---- coda: testi e video passano davanti all'addestramento
    prossimo, esegui, spegni, sessione = m.prossimo, m.esegui, m.spegni, m.sessione

    def _prossimo():
        j = s.prossimo()
        if j:
            return j
        return None if j is False else prossimo()

    def _esegui(j):
        if j["tipo"] != "studio":
            return esegui(j)
        veglia = m._sveglio()
        try:
            s.esegui(j)
        finally:
            if veglia:
                veglia.terminate()

    def _spegni(*a):
        s.spegni()
        spegni(*a)
    m.prossimo, m.esegui, m.spegni = _prossimo, _esegui, _spegni

    # ---- cavo: il dialogo dei lavori accanto alla sessione di sempre; un'operazione AFC alla volta sullo stesso collegamento
    async def _sessione(t):
        turno, fai = asyncio.Lock(), t._fai

        async def uno_alla_volta(coro):
            try:
                await turno.acquire()
            except BaseException:
                coro.close()
                raise
            try:
                return await fai(coro)
            finally:
                turno.release()
        t._fai = uno_alla_volta
        parti = [asyncio.create_task(sessione(t)), asyncio.create_task(s.dialogo(t))]
        try:
            fatte, _ = await asyncio.wait(parti, return_when=asyncio.FIRST_COMPLETED)
            for f in fatte:
                f.result()             # un cavo staccato arriva al motore come sempre
        finally:
            for p in parti:
                p.cancel()
            await asyncio.gather(*parti, return_exceptions=True)
    m.sessione = _sessione

    # ---- finestra: stessa pagina e stesse protezioni, con una sezione in piu'
    azione, crea = gui.azione, gui.crea_handler
    gui.azione = lambda mm, nome, o: s.azione(nome, o) if nome.startswith("studio_") else azione(mm, nome, o)

    def crea_handler(mm, porta):
        class H(crea(mm, porta)):
            def do_GET(self):
                via, _, q = self.path.partition("?")
                if via not in ("/", "/gui") and not via.startswith("/studio/"):
                    return super().do_GET()
                if not self.fidato():
                    return
                try:
                    if via == "/studio/stato":
                        return self.manda(200, s.per_finestra())
                    if via == "/studio/finestra.js":
                        return self.manda(200, (QUI / "finestra.js").read_bytes(), "text/javascript")
                    if via == "/studio/foto":
                        f = s.foto(q[3:39] if q.startswith("id=") else "")
                        return self.manda(200, f, "image/jpeg") if f else self.manda(404, {"errore": "non trovata"})
                    if via in ("/", "/gui"):
                        pagina = (gui.HERE / "gui.html").read_bytes()
                        return self.manda(200, pagina.replace(b"</body>", b'<script src="/studio/finestra.js"></script></body>'), "text/html")
                    self.manda(404, {"errore": "non trovato"})
                except (BrokenPipeError, ConnectionResetError):
                    pass
                except Exception as e:  # noqa: BLE001
                    self.manda(500, {"errore": f"{type(e).__name__}: {e}"})
        return H
    gui.crea_handler = crea_handler
    return s
