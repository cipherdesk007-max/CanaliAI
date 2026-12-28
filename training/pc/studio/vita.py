"""L'app sull'iPhone e' aperta, lasciata dietro o chiusa? Qui si decide se il Mac deve lavorare per lei.

  lasciata (Home, schermo bloccato)   il Mac va avanti: e' la Coda sul Mac
  chiusa (tolta dalle app aperte)     il Mac smette subito; il lavoro resta salvato e riparte quando l'app si riapre
  cavo staccato                       dopo CAVO secondi il Mac smette; se torna prima non e' successo niente

Tre indizi, dal piu' sicuro:
  1. Documents/canaliai-app-vita.json, scritto dall'app: {"v", "avvio", "stato": "davanti|dietro|chiusa", "battito"} (CanaliAI/Store/VitaApp.swift);
  2. l'elenco dei processi del telefono: iOS non avvisa un'app gia' sospesa quando la togli, ma dall'elenco sparisce;
  3. l'app "davanti" che non batte piu' da MUTA secondi: e' caduta, o iOS l'ha chiusa senza dirle niente.
Se il processo sparisce a telefono bloccato non l'ha tolto la persona (per farlo bisogna sbloccare): e' stato iOS per la memoria, e si va avanti.
Un'app di una versione di prima non scrive il file: contano solo l'elenco dei processi e il cavo.
"""

CAVO = 600         # secondi senza cavo prima di smettere: quanto aspetta l'app prima di rifare da sola i video in coda
MUTA = 60          # secondi senza battito con l'app davanti (batte ogni 5)
FRASI = {"app": "L'app sull'iPhone si è chiusa (da te o da iOS, per fare posto ad altre app): mi sono fermato. Riaprila e riprendo da dove ero.",
         "cavo": "Il cavo è staccato da un po': mi sono fermato. Ricollegalo e riprendo da dove ero."}


class Vita:
    def __init__(self, ora, ricordo=None):
        r = ricordo if isinstance(ricordo, dict) else {}
        self.chiusa, self.avvio = bool(r.get("chiusa")), r.get("avvio")     # chiusa anche se nel frattempo si e' riavviato il Mac
        self.staccato, self.stato, self.battito, self.quando = ora, None, None, ora
        self.manca, self.bloccato, self.ios, self.elenco_ok, self.c_e = 0, None, None, True, None

    def ricordo(self):
        return {"chiusa": self.chiusa, "avvio": self.avvio}

    def cavo(self, attaccato, ora):
        if attaccato:
            self.staccato = None
        elif self.staccato is None:
            self.staccato, self.manca, self.bloccato, self.c_e = ora, 0, None, None

    def file(self, d, ora):
        """Il contenuto di canaliai-app-vita.json appena letto (None: non c'e')."""
        if not isinstance(d, dict) or d.get("stato") not in ("davanti", "dietro", "chiusa"):
            return
        nuovo = (d.get("avvio"), d["stato"], d.get("battito"))
        if nuovo != (self.avvio, self.stato, self.battito):
            prima = (self.avvio, self.stato, self.battito)
            self.avvio, self.stato, self.battito = nuovo
            self.quando = ora
            if self.stato == "chiusa":
                self.chiusa = True
            elif not (prima[1] is None and self.chiusa and prima[0] == self.avvio):
                # un segno di vita nuovo: e' aperta. (Il primo file letto dopo un riavvio del programma, della stessa apertura che era chiusa, non lo e')
                self.chiusa, self.manca = False, 0
        if self.stato == "davanti" and self.c_e is not True and ora - self.quando > MUTA:
            self.chiusa = True

    def processi(self, c_e, bloccato, ora):
        """`c_e`: il processo dell'app e' nell'elenco del telefono (None: non si sa). `bloccato`: il telefono e' bloccato (None: non si sa)."""
        if not self.elenco_ok or c_e is None:
            self.c_e = None
            return
        if not c_e and self.stato == "davanti" and ora - self.quando < 12:
            if self.manca >= 3:          # batte ma nell'elenco non c'e': qui il processo ha un altro nome, e l'elenco non vale
                self.elenco_ok, self.c_e, self.manca = False, None, 0
                return
            self.manca += 1
            return
        self.c_e = c_e
        if c_e:
            self.manca, self.ios = 0, None
            if self.stato != "chiusa":
                self.chiusa = False
        else:
            self.manca += 1
            if self.manca == 1 and bloccato and self.bloccato is not False:      # gia' bloccato anche al giro prima: l'ha tolta iOS
                self.ios = self.avvio or True
            if self.manca >= 2 and self.ios is None:
                self.chiusa = True
        self.bloccato = bloccato

    def fermo(self, ora):
        """Perche' il Mac non deve lavorare per il telefono ("app" o "cavo"), o None."""
        if self.chiusa:
            return "app"
        return "cavo" if self.staccato is not None and ora - self.staccato > CAVO else None
