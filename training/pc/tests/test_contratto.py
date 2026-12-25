#!/usr/bin/env python3
"""Il telefono finto deve somigliare alla libreria vera, e il convertitore deve dare gli stessi numeri di PEFT."""
import inspect, json, struct, sys, tempfile, unittest
from pathlib import Path

QUI = Path(__file__).resolve().parent
sys.path.insert(0, str(QUI.parent))


class Contratto(unittest.TestCase):
    def test_pymobiledevice3_vero(self):
        from pymobiledevice3 import exceptions as ex, usbmux
        from pymobiledevice3.lockdown import create_using_usbmux
        from pymobiledevice3.services.house_arrest import HouseArrestService as H
        from pymobiledevice3.services.installation_proxy import InstallationProxyService as P
        self.assertNotIn("finto", ex.__file__)

        def ha(f, *nomi):
            self.assertTrue(inspect.iscoroutinefunction(inspect.unwrap(getattr(f, "__func__", f))), f)
            p = inspect.signature(f).parameters
            for n in nomi:
                self.assertTrue(n in p or any(x.kind == x.VAR_KEYWORD for x in p.values()), f"{f}: {n}")
        ha(usbmux.list_devices)
        ha(create_using_usbmux, "serial", "connection_type", "autopair", "pair_timeout")
        ha(H.create, "documents_only")
        ha(P.get_apps, "application_type")
        for nome, par in dict(listdir=(), makedirs=(), stat=(), get_file_contents=(), set_file_contents=(), fopen=(), fwrite=(), fclose=(),
                              rename=(), rm=("force",), get_device_info=(), close=()).items():
            ha(getattr(H, nome), *par)
        for n in ("PasswordRequiredError", "PasscodeRequiredError", "PairingDialogResponsePendingError", "UserDeniedPairingError"):
            self.assertTrue(issubclass(getattr(ex, n), ex.PyMobileDevice3Exception))
        from pymobiledevice3.services.afc import AfcError
        import telefono
        self.assertEqual(AfcError.NO_SPACE_LEFT, telefono.SPAZIO_FINITO)
        self.assertEqual(ex.AfcException('x', AfcError.NO_SPACE_LEFT).status, telefono.SPAZIO_FINITO)
        self.assertTrue(issubclass(ex.AfcException, OSError) and issubclass(ex.AfcFileNotFoundError, ex.AfcException))

    def test_convertitore_uguale_a_peft(self):
        import numpy as np
        import converti_adattatore as c
        src = QUI.parent.parent / "modello-iniziale" / "adapter"
        with tempfile.TemporaryDirectory() as t:
            c.converti(src, Path(t) / "a", "prova")
            nuovi = c.leggi_safetensors(Path(t) / "a" / "adapters.safetensors")
            cfg = json.loads((Path(t) / "a" / "adapter_config.json").read_text())["lora_parameters"]
        vecchi = c.leggi_safetensors(src / "adapter_model.safetensors")
        pc = json.loads((src / "adapter_config.json").read_text())

        def np32(x): return (np.frombuffer(x[2], "<u2").astype("<u4") << 16).view("<f4").reshape(x[1])
        self.assertEqual(len(nuovi), len(vecchi))
        for m in ("0.linear_attn.in_proj_qkv", "3.self_attn.q_proj", "11.mlp.gate_proj", "23.mlp.down_proj", "22.linear_attn.out_proj"):
            A, B = (np32(vecchi[f"base_model.model.model.layers.{m}.lora_{x}.weight"]) for x in "AB")
            a, b = (np32(nuovi[f"language_model.model.layers.{m}.lora_{x}"]) for x in "ab")
            peft = (B @ A) * pc["lora_alpha"] / pc["r"]          # delta di W, forma [out, in]
            mlx = (a @ b).T * cfg["scale"]
            self.assertGreater(np.abs(peft).max(), 0)
            np.testing.assert_allclose(mlx, peft, rtol=0, atol=1e-6)


if __name__ == "__main__":
    unittest.main()
