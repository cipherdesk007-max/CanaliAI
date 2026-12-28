"""L'elenco dei processi del telefono: cavo.json dice quali ("processi"); senza, iOS non lo da'."""
from .._cavo import cavo, controlla


class OsTraceService:
    def __init__(self, lockdown): pass
    async def close(self): pass

    async def get_pid_list(self):
        controlla()
        if (p := cavo().get("processi")) is None:
            raise ConnectionError("servizio non disponibile")
        return {"Status": "RequestSuccessful", "Payload": {str(100 + n): {"ProcessName": x} for n, x in enumerate(p)}}
