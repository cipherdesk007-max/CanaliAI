"""Il programma vero del Mac (training/pc/dati.py) alle prese col file dell'iPhone. Lo chiama main.swift."""
import json, sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "training/pc"))
import dati, quaderno  # noqa: E402

file, cosa, arg = Path(sys.argv[1]), sys.argv[2], (sys.argv[3:] or [""])[0]


def cavo():
    la = file.read_bytes() if file.exists() else None
    dati.unisci_iphone(la)
    nuovo = dati.per_l_iphone(la)
    if nuovo:
        file.write_text(json.dumps(nuovo, ensure_ascii=False), encoding="utf-8")


ora = dati.impostazioni()["regole"]
if cosa == "id":
    print(quaderno.id_dal_testo(arg))
elif cosa == "blocco":
    print(dati.testo_regole())
elif cosa == "finestra":
    # la finestra e' aperta da prima (arg = com'era), il telefono intanto ha cambiato: si salva una regola nuova
    viste = json.loads(arg)
    cavo()
    assert dati.salva_regole([{"testo": "Scritta a finestra aperta"}] + viste, viste) is None
    cavo()
    print([r["testo"] for r in dati.impostazioni()["regole"]])
elif cosa == "mostra":
    print(json.dumps(ora, ensure_ascii=False))
else:
    if cosa in ("aggiungi", "solo-mac"):
        assert dati.salva_regole([{"testo": arg}] + ora, ora) is None
    if cosa == "togli":
        assert dati.salva_regole([r for r in ora if r["testo"] != arg], ora) is None
    if cosa != "solo-mac":
        cavo()
    print([r["testo"] for r in dati.impostazioni()["regole"]])
