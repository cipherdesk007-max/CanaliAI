from types import SimpleNamespace
from ._cavo import cavo


async def list_devices():
    c = cavo()
    rete = [SimpleNamespace(serial="WIFI", connection_type="Network")]      # non deve mai essere usato
    return rete + ([SimpleNamespace(serial="USB1", connection_type="USB")] if c.get("collegato") else [])
