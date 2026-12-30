import json, shutil
from datetime import datetime
from .._cavo import CAVO, DISCO, cavo, consuma, controlla
from ..exceptions import AfcException, AfcFileNotFoundError


class HouseArrestService:
    @classmethod
    async def create(cls, lockdown, bundle_id, documents_only=False):
        controlla()
        s = cls(); s.aperti = {}
        return s

    def _p(self, p, deve=True):
        controlla()
        q = DISCO / p.lstrip("/")
        if deve and not q.exists():
            raise AfcFileNotFoundError(p)
        return q

    async def close(self): pass
    async def listdir(self, filename): return [x.name for x in self._p(filename).iterdir()]
    async def makedirs(self, filename): self._p(filename, False).mkdir(parents=True, exist_ok=True)
    async def stat(self, filename):
        s = self._p(filename).stat()
        return {"st_size": s.st_size, "st_mtime": datetime.fromtimestamp(s.st_mtime), "st_ifmt": "S_IFREG"}
    async def get_file_contents(self, filename): return self._p(filename).read_bytes()
    async def set_file_contents(self, filename, data): self._p(filename, False).write_bytes(data); consuma(0)
    async def fopen(self, filename, mode="r"):
        if "Adattatori" in filename and cavo().get("rifiuta"):
            c = cavo(); CAVO.write_text(json.dumps(dict(c, tentativi=c.get("tentativi", 0) + 1)))
            raise AfcException("Failed to write to the file.", 18)
        h = len(self.aperti) + 1; self.aperti[h] = open(self._p(filename, False), "wb"); return h
    async def fwrite(self, handle, data):
        if cavo().get("pieno") and self.aperti[handle].name.endswith("/.prova-cavo") and self.aperti[handle].tell() > 2_000_000:      # iPhone con pochi MB liberi
            c = cavo(); CAVO.write_text(json.dumps(dict(c, tentativi=c.get("tentativi", 0) + 1)))
            raise AfcException("Failed to write to the file.", 18)
        self.aperti[handle].write(data); self.aperti[handle].flush(); consuma(len(data))
    async def fclose(self, handle): self.aperti.pop(handle).close()
    async def rename(self, source, target):
        t = self._p(target, False)
        if t.is_dir(): raise AfcException("esiste gia'")
        self._p(source).rename(t)
    async def rm(self, filename, match=None, force=False):
        q = self._p(filename); shutil.rmtree(q) if q.is_dir() else q.unlink(); return []
    async def get_device_info(self): return {"FSFreeBytes": "50000000000"}
