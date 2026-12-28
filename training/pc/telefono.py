"""L'iPhone attaccato col cavo USB: trova l'app CanaliAI (anche dentro LiveContainer) e legge/scrive nella sua cartella
Documents con AFC (pymobiledevice3). Solo USB: gli iPhone visti da usbmux in Wi-Fi vengono ignorati.

File scambiati (tutti in Documents dell'app). Il Mac scrive sempre un file provvisorio e poi lo rinomina.
  app -> Mac   canaliai.json, canaliai-chat.json        dati dell'app
               canaliai-training.jsonl + .json          esempi pronti e la loro impronta sha256 (se l'app li prepara)
               canaliai-richiesta.json                  {"id","azione","completo"}
               canaliai-app-stato.json                  adattatore in uso ed eventuale errore (facoltativo)
               canaliai-app-vita.json                   app davanti, lasciata o chiusa (studio/vita.py)
               canaliai-log.txt                         registro dell'app
  Mac -> app   canaliai-pc-stato.json                   avanzamento (vedi motore.stato_iphone)
               canaliai-regole.json                     {"v":2,"testo","regole","vietate","voci"} (due versi)
               Adattatori/<nome>/                       adattatore nuovo, compare tutto insieme
"""
import asyncio, hashlib, json, re

import dati

ATTESA = 40          # secondi massimi per un'operazione sul cavo
BLOCCO = 1024 * 1024
SPAZIO_FINITO = 18   # AfcError.NO_SPACE_LEFT
PIENO = "L'iPhone è pieno: libera almeno 100 MB e ricollega il cavo."
NOME_ADATTATORE = re.compile(r"^canaliai-\d{8}-\d{6}$")


class Aspetta(Exception):
    """Il telefono non è ancora utilizzabile. codice: assente | sblocca | autorizza | negato | app | programma."""

    def __init__(self, codice, messaggio):
        super().__init__(messaggio)
        self.codice = codice


class Pieno(Exception):
    """Spazio finito sull'iPhone."""


class Staccato(Exception):
    """Il cavo è stato staccato (o la connessione è caduta) a metà lavoro."""


class Telefono:
    def __init__(self, lockdown, afc, radice, live, processo=""):
        self.lockdown, self.afc, self.radice, self.live, self.processo = lockdown, afc, radice, live, processo
        self.nome = lockdown.all_values.get("DeviceName") or "iPhone"
        self.ios = lockdown.all_values.get("ProductVersion") or "?"

    # ------------------------------------------------------------ collegamento

    @classmethod
    async def collega(cls):
        try:
            from pymobiledevice3 import exceptions as ex
            from pymobiledevice3.lockdown import create_using_usbmux
            from pymobiledevice3.usbmux import list_devices
        except ImportError as e:
            raise Aspetta("programma", f"Manca una libreria ({e.name}): riapri CanaliAI-PC.command.") from e
        try:
            usb = [d for d in await asyncio.wait_for(list_devices(), ATTESA) if str(d.connection_type) == "USB"]
        except (ex.PyMobileDevice3Exception, OSError, asyncio.TimeoutError) as e:
            raise Aspetta("programma", "Il servizio Apple che gestisce il cavo non risponde: stacca e riattacca l'iPhone, "
                                       "o riavvia il Mac.") from e
        if not usb:
            raise Aspetta("assente", "Collega l'iPhone al Mac col cavo USB. Se è già collegato, sbloccalo.")
        try:
            # l'attesa massima vale per tutto: la libreria aspetta per sempre un iPhone che accetta e poi non risponde (stop del Mac)
            lock = await asyncio.wait_for(
                create_using_usbmux(serial=usb[0].serial, connection_type="USB", autopair=True, pair_timeout=10), ATTESA)
        except (ex.PasswordRequiredError, ex.PasscodeRequiredError) as e:
            raise Aspetta("sblocca", "Sblocca l'iPhone col codice.") from e
        except ex.PairingDialogResponsePendingError as e:
            raise Aspetta("autorizza", "Sull'iPhone tocca «Autorizza» e scrivi il codice.") from e
        except ex.UserDeniedPairingError as e:
            raise Aspetta("negato", "Sull'iPhone è stato toccato «Non autorizzare»: stacca e riattacca il cavo, poi tocca «Autorizza».") from e
        except (ex.PyMobileDevice3Exception, OSError, asyncio.TimeoutError) as e:
            raise Aspetta("sblocca", f"L'iPhone c'è ma non risponde ancora: sbloccalo e aspetta qualche secondo ({type(e).__name__}).") from e
        try:
            t = await asyncio.wait_for(cls._apri_app(lock, ex), 90)
        except Exception as e:
            await _chiudi(lock)
            if isinstance(e, (ex.PyMobileDevice3Exception, OSError, asyncio.TimeoutError)):
                raise Aspetta("sblocca", "Non riesco a leggere le app dell'iPhone: sbloccalo e lascialo collegato.") from e
            raise
        if t is None:
            await _chiudi(lock)
            raise Aspetta("app", "Non trovo YT Manager AI sull'iPhone: aprila una volta sul telefono e lascia il cavo collegato.")
        return t

    @classmethod
    async def _apri_app(cls, lock, ex):
        """Tra tutte le copie dell'app (installata da sola o in LiveContainer) sceglie quella usata per ultima."""
        from pymobiledevice3.services.house_arrest import HouseArrestService
        from pymobiledevice3.services.installation_proxy import InstallationProxyService
        proxy = InstallationProxyService(lockdown=lock)
        try:
            app = await proxy.get_apps(application_type="User")
        finally:
            await _chiudi(proxy)
        migliore = None
        for bundle, info in app.items():
            eseg = str(info.get("CFBundleExecutable", ""))
            live = "livecontainer" in (eseg + bundle).lower()
            if not live and eseg != "CanaliAI" and "canaliai" not in bundle.lower():
                continue
            trovata = None
            for solo_documenti in (False, True):   # contenitore intero, altrimenti solo Documents (condivisione file)
                try:
                    afc = await HouseArrestService.create(lock, bundle, documents_only=solo_documenti)
                except (ex.PyMobileDevice3Exception, OSError):
                    continue
                radice, quando = await cls._cartella(afc, live)
                if radice:
                    trovata = (quando, afc, radice, live, eseg)
                    break
                await _chiudi(afc)
            if trovata and (migliore is None or trovata[0] > migliore[0]):
                if migliore:
                    await _chiudi(migliore[1])
                migliore = trovata
            elif trovata:
                await _chiudi(trovata[1])
        return cls(lock, *migliore[1:]) if migliore else None

    @staticmethod
    async def _cartella(afc, live):
        """(cartella Documents di CanaliAI, ultima modifica dei dati) oppure (None, 0)."""
        from pymobiledevice3.exceptions import AfcException
        meglio = (None, 0.0)
        for base in ("/Documents", ""):
            candidate = [base]
            if live:
                try:
                    candidate = [f"{base}/Data/Application/{i}/Documents" for i in await afc.listdir(f"{base}/Data/Application")]
                except AfcException:
                    continue
            for c in candidate:
                try:
                    t = (await afc.stat(c + "/canaliai.json"))["st_mtime"].timestamp()
                except AfcException:
                    continue
                if meglio[0] is None or t > meglio[1]:
                    meglio = (c, t)
            if meglio[0] is not None:
                break
        return meglio

    async def chiudi(self):
        await _chiudi(self.afc)
        await _chiudi(self.lockdown)

    # ------------------------------------------------------------ l'app gira ancora?

    async def processo_aperto(self):
        """L'app e' fra i processi del telefono, anche sospesa? None se non si riesce a sapere. Non alza mai: e' solo un indizio in piu'."""
        try:
            from pymobiledevice3.services.os_trace import OsTraceService
            s = OsTraceService(lockdown=self.lockdown)
            try:
                r = await asyncio.wait_for(s.get_pid_list(), 8)
            finally:
                await _chiudi(s)
            nomi = {str(p.get("ProcessName") or "") for p in r["Payload"].values()}
            if "SpringBoard" not in nomi:            # elenco a meta', o fatto in un altro modo
                return None
            # i nomi lunghi arrivano tagliati; dentro LiveContainer il processo e' il suo
            miei = ("LiveContainer", "LiveProcess") if self.live else (self.processo[:15],)
            return any(n.startswith(m) for n in nomi for m in miei if m)
        except Exception:  # noqa: BLE001
            return None

    async def bloccato(self):
        """Il telefono e' bloccato col codice? None se non si sa."""
        try:
            x = await asyncio.wait_for(self.lockdown.get_value(key="PasswordProtected"), 8)
            return x if isinstance(x, bool) else None
        except Exception:  # noqa: BLE001
            return None

    # ------------------------------------------------------------ file

    async def _fai(self, coro):
        """Esegue un'operazione; se cade il collegamento alza Staccato, se il file non c'è alza FileNotFoundError."""
        from pymobiledevice3.exceptions import AfcException, AfcFileNotFoundError
        try:
            return await asyncio.wait_for(coro, ATTESA)
        except AfcFileNotFoundError as e:
            raise FileNotFoundError(str(e)) from e
        except AfcException:
            raise
        except Exception as e:   # rete, SSL, timeout, servizio chiuso: il telefono non c'è più
            raise Staccato(f"{type(e).__name__}: {e}") from e

    def _p(self, rel):
        return f"{self.radice}/{rel}"

    async def data(self, rel):
        """(ultima modifica, byte) del file, None se non c'è."""
        try:
            s = await self._fai(self.afc.stat(self._p(rel)))
            return s["st_mtime"].timestamp(), s["st_size"]
        except FileNotFoundError:
            return None

    async def leggi(self, rel):
        try:
            return await self._fai(self.afc.get_file_contents(self._p(rel)))
        except FileNotFoundError:
            return None

    async def scrivi(self, rel, contenuto):
        from pymobiledevice3.exceptions import AfcException
        tmp = self._p(f".{rel}.mac")
        await self._fai(self.afc.set_file_contents(tmp, contenuto))
        try:
            await self._fai(self.afc.rename(tmp, self._p(rel)))
        except (AfcException, FileNotFoundError):   # se questo iOS non sostituisce il file con rename: scrittura diretta
            await self._fai(self.afc.set_file_contents(self._p(rel), contenuto))

    async def scrivi_json(self, rel, obj):
        await self.scrivi(rel, json.dumps(obj, ensure_ascii=False).encode())

    # ------------------------------------------------------------ esempi

    async def esempi(self):
        """Righe .jsonl con gli esempi dell'utente. None = file a metà o illeggibili: si riprova al giro dopo."""
        man = await self.leggi("canaliai-training.json")
        if man:
            corpo = await self.leggi("canaliai-training.jsonl")
            try:
                if corpo is not None and hashlib.sha256(corpo).hexdigest() == json.loads(man)["sha256"]:
                    return corpo.decode("utf-8")
            except (ValueError, KeyError, TypeError):
                pass
            return None
        db, chat = await self.leggi("canaliai.json"), await self.leggi("canaliai-chat.json")
        if db is None:
            return None
        try:
            return dati.esempi_da_app(json.loads(chat) if chat else [])
        except (ValueError, AttributeError, TypeError, KeyError):
            return None

    # ------------------------------------------------------------ adattatori

    async def adattatori(self):
        """Nomi degli adattatori completi messi dal Mac, dal più vecchio al più nuovo."""
        from pymobiledevice3.exceptions import AfcException
        try:
            nomi = await self._fai(self.afc.listdir(self._p("Adattatori")))
        except (AfcException, FileNotFoundError):
            return []
        return sorted(n for n in nomi if NOME_ADATTATORE.match(n))

    async def installa(self, cartella, nome, avanzamento):
        from pymobiledevice3.exceptions import AfcException
        try:
            await self._copia(cartella, nome, avanzamento)
        except AfcException as e:
            if getattr(e, "status", None) == SPAZIO_FINITO:
                raise Pieno(PIENO) from e
            raise

    async def _copia(self, cartella, nome, avanzamento):
        """Copia l'adattatore in Adattatori/.<nome>-usb e alla fine lo rinomina: l'app non vede mai una copia a metà."""
        from pymobiledevice3.exceptions import AfcException
        libero = (await self._fai(self.afc.get_device_info())).get("FSFreeBytes", "")
        file = sorted(f for f in cartella.iterdir() if f.is_file())
        totale = sum(f.stat().st_size for f in file)
        if str(libero).isdigit() and int(libero) < totale + 50 * 2**20:
            raise Pieno(PIENO)
        await self._fai(self.afc.makedirs(self._p("Adattatori")))
        tmp = self._p(f"Adattatori/.{nome}-usb")
        for n in await self._fai(self.afc.listdir(self._p("Adattatori"))):   # avanzi di copie interrotte
            if n.startswith(".") and n.endswith("-usb"):
                await self._fai(self.afc.rm(self._p(f"Adattatori/{n}"), force=True))
        await self._fai(self.afc.makedirs(tmp))
        fatti = 0
        for f in file:
            h = await self._fai(self.afc.fopen(f"{tmp}/{f.name}", "w"))
            with open(f, "rb") as fh:
                while pezzo := fh.read(BLOCCO):
                    await self._fai(self.afc.fwrite(h, pezzo))
                    fatti += len(pezzo)
                    await avanzamento(fatti, totale)
            await self._fai(self.afc.fclose(h))
            if (await self._fai(self.afc.stat(f"{tmp}/{f.name}")))["st_size"] != f.stat().st_size:
                raise Staccato(f"copia incompleta di {f.name}")
        if nome in await self.adattatori():
            await self._fai(self.afc.rm(self._p(f"Adattatori/{nome}"), force=True))
        await self._fai(self.afc.rename(tmp, self._p(f"Adattatori/{nome}")))
        for vecchio in (await self.adattatori())[:-2]:   # sul telefono restano il nuovo e quello di prima
            try:
                await self._fai(self.afc.rm(self._p(f"Adattatori/{vecchio}"), force=True))
            except (AfcException, FileNotFoundError):
                pass


async def _chiudi(cosa):
    try:
        await asyncio.wait_for(cosa.close(), 5)
    except Exception:  # noqa: BLE001 - telefono già staccato
        pass
