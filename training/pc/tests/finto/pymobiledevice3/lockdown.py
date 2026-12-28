import asyncio
from . import exceptions as ex
from ._cavo import cavo, controlla


class Lockdown:
    all_values = {"DeviceName": "iPhone di prova", "ProductVersion": "26.1"}
    async def close(self): pass

    async def get_value(self, domain=None, key=None):
        controlla()
        return cavo().get("bloccato", False) if key == "PasswordProtected" else None


async def create_using_usbmux(serial=None, connection_type=None, autopair=True, pair_timeout=None):
    assert serial == "USB1" and connection_type == "USB", "solo USB"
    controlla()
    if cavo().get("muto"):          # accetta la connessione e non risponde piu'
        await asyncio.sleep(3600)
    if cavo().get("errore"):
        raise getattr(ex, cavo()["errore"])("prova")
    return Lockdown()
