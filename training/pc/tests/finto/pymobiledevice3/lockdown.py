from . import exceptions as ex
from ._cavo import cavo, controlla


class Lockdown:
    all_values = {"DeviceName": "iPhone di prova", "ProductVersion": "26.1"}
    async def close(self): pass


async def create_using_usbmux(serial=None, connection_type=None, autopair=True, pair_timeout=None):
    assert serial == "USB1" and connection_type == "USB", "solo USB"
    controlla()
    if cavo().get("errore"):
        raise getattr(ex, cavo()["errore"])("prova")
    return Lockdown()
