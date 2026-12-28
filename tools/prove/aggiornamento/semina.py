#!/usr/bin/env python3
"""Riempie la cartella dati dell'app com'era con una versione vecchia: per tools/prove/aggiornamento e per l'iPhone simulato.

  semina.py <cartella dei dati> [versione]      versione = un commit di versioni/elenco.txt, di serie l'ultima pubblicata
Se la cartella ha gia' dei dati dell'app si ferma. Nel simulatore <cartella dei dati> e'
"$(xcrun simctl get_app_container <telefono> com.canaliai.app.ci data)", con l'app installata e mai aperta.
`togliPubblicati`: l'utente ha acceso (e la scelta e' scritta) "Tieni sul telefono solo cio' che serve": i video su YouTube da piu' di 3 giorni escono dal telefono.
Stampa in JSON: "avanzi" (deve sparire), "consumati" (spariscono solo perche' l'app aprendosi fa il suo lavoro: la migrazione da sola non li tocca), "doppioni" (sparisce solo se la voce e' dentro l'app), "impostazioni"."""
import json, os, plistlib, sys, time

QUI = os.path.dirname(os.path.abspath(__file__))
BUNDLE = "com.canaliai.app.ci"


def semina(casa, versione=None, togliPubblicati=True):
    with open(os.path.join(QUI, "versioni", "elenco.txt")) as f:
        righe = [r.split() for r in f if r.strip()]
    ordine = [r[0] for r in righe]
    versione = versione or ordine[-1]
    if versione not in ordine:
        sys.exit("versione sconosciuta: " + versione)
    formato = os.path.join(QUI, "versioni", dict(righe)[versione])
    da = lambda c: ordine.index(versione) >= ordine.index(c)   # la versione ha gia' le novita' di c?
    D, S, C = "Documents/", "Library/Application Support/", "Library/Caches/"
    if os.path.exists(os.path.join(casa, D + "canaliai.json")):
        sys.exit("qui ci sono gia' dei dati dell'app: non li tocco")
    avanzi, doppioni, consumati, vecchio = [], [], [], time.time() - 10 * 86400

    def metti(p, d=b"contenuto finto", lista=None):
        u = os.path.join(casa, p)
        os.makedirs(os.path.dirname(u), exist_ok=True)
        with open(u, "wb") as f:
            f.write(d if isinstance(d, bytes) else json.dumps(d).encode())
        if lista is not None:
            lista.append(p)

    db = json.load(open(os.path.join(formato, "canaliai.json")))
    canali = [c["id"].upper() for c in db["channels"]]
    video = [p["id"].upper() for p in db["projects"]]
    orfano = "55555555-5555-4555-8555-555555555555"
    metti(D + "canaliai.json", open(os.path.join(formato, "canaliai.json"), "rb").read())
    metti(D + "canaliai-training.jsonl", b'{"messages":[]}\n')
    for p in db["projects"]:
        for k in ("videoFile", "thumbnailFile"):
            if p.get(k):
                metti(D + "Videos/" + p[k], os.urandom(3000))
        quando = (p.get("publishAt") or 0) + 978307200      # le date di Swift partono dal 2001
        # la pulizia grande toglie i video gia' usciti, anche se l'interruttore e' spento
        if p["status"] == "uploaded" and p.get("youtubeVideoId") and p.get("videoFile") and quando < time.time():
            consumati.append(D + "Videos/" + p["videoFile"])
    metti(D + "Videos/registrazione.mp4", os.urandom(500))
    metti(D + "Videos/%s.video.mp4" % orfano, os.urandom(900), avanzi)
    metti(D + "Videos/%s.caf" % orfano, os.urandom(900), avanzi)
    metti(C + "huggingface/hub/models--mlx-community--Qwen3-1.7B-4bit/blobs/abc.incomplete", os.urandom(2000), avanzi)
    imp = {"googleClientId": "finto-client-id.apps.googleusercontent.com", "autoUpload": False, "fullAuto": False, "continuous": False, "everyHours": 12, "engine": "onDevice"}
    if da("51a8136"):
        metti(D + "Models/mio-modello/model.safetensors", os.urandom(4000)); metti(D + "Models/mio-modello/config.json", {})
        metti(D + "canaliai-setup.applied.json", {"v": 1}, avanzi)
    if da("d4a60b2"):
        metti(D + "Models/.canaliai-qwen-download/tokenizer.json", {}, avanzi)
    if da("518e38e"):
        metti(D + "canaliai-log.txt", b"riga di diario\n")
    if da("8be990d"):
        a = open(os.path.join(formato, "accesso.json"), "rb").read()
        for c in canali[:2]:
            metti(S + "tokens/%s.json" % c, a)
        imp.update(migratedOnDeviceAI=True, keepOnlyNeeded=togliPubblicati, pcURL="http://192.168.1.9:8765", pcCode="000000", pcName="Mac di prova")
    if da("e091222"):
        metti(D + "canaliai-chat.json", open(os.path.join(formato, "canaliai-chat.json"), "rb").read())
    if da("a20ffcc"):
        for n in ("memoria.md", "brand.md", "copertina.jpg"):
            metti(D + "Canali/Mare Prova/" + n)
    if da("0eda9fd"):
        metti(D + "Models/.importo-import/x.safetensors", os.urandom(1000))
    if da("247915d"):
        metti(D + "Esempi/foto-mare.jpg"); metti(D + "Canali/Mare Prova/stile.md")
        metti(D + "canaliai-regole.json", {"v": 1, "testo": "REGOLE DELL'UTENTE:\n- Frasi piu' corte", "regole": ["Frasi piu' corte"]})
        metti(D + "canaliai-app-stato.json", {"v": 1}); metti(D + "canaliai-app-vita.json", {"v": 1}); metti(D + "canaliai-pc-stato.json", {"v": 1})
        A = D + "Adattatori/canaliai-20261220-101010/"
        metti(A + "adapters.safetensors", os.urandom(5000))
        metti(A + "adapter_config.json", {"fine_tune_type": "lora", "num_layers": 16})
        # ricavato dal Mac dall'addestramento di serie: la versione nuova non lo usa e lo toglie, l'altro (senza scheda) resta
        V = D + "Adattatori/canaliai-20261222-090000/"
        metti(V + "adapters.safetensors", os.urandom(5000), avanzi)
        metti(V + "canaliai.json", {"id": "0123456789abcdef", "iniziale": False, "esempi": 115, "base": "mlx-community/Qwen3.5-2B-4bit"}, avanzi)
        metti(D + "Adattatori/.importo/adapter_config.json", {}, avanzi)
        metti(D + "Adattatori/.vecchio-usb/adapters.safetensors", os.urandom(700), avanzi)
        for m in ("Qwen3.5-2B-4bit", "Ternary-Bonsai-2-9B-mlx-2bit"):
            metti(S + "ModelloBase/%s/model.safetensors" % m, os.urandom(6000)); metti(S + "ModelloBase/%s/config.json" % m, {})
        metti(S + "ModelloBase/Qwen3.5-2B-4bit/.model.safetensors.parte", os.urandom(800), avanzi)
        metti(S + "ModelloBase/Qwen3.5-4B-MLX-4bit/.model.safetensors.parte", os.urandom(800))   # da riprendere: resta
        # il segno di una chiusura a meta': la prima apertura lo legge, lo scrive nel diario e lo toglie (Guardia)
        metti(S + "ai-al-lavoro.json", {"livello": "9B", "fase": "scriveva", "quando": time.time() - 978307200 - 10 * 86400, "sfondo": True}, consumati)
        imp.update(modelloBaseVoluto=True, browserMode=True, webResearch=True)
        imp["trending-" + canali[0]] = b"[]"
    if da("f32ce2c"):
        for n in ("onnx/vocoder.onnx", "onnx/text_encoder.onnx", "voice_styles/F1.json"):
            metti(S + "Voce/supertonic-3/" + n, os.urandom(5000), doppioni)
        metti(S + "Voce/supertonic-3/onnx/vocoder.onnx.parte", os.urandom(300), avanzi)
        metti(D + "lavori-mac/mac.json", {"v": 1}); metti(D + "lavori-mac/%s/lavoro.json" % video[2], {"v": 1}, consumati)
        # nessun video lo aspetta ("macStudio.aperti" non c'e' e quel video e' una bozza): un lavoro senza padrone si toglie, il video resta
        metti(D + "lavori-mac/%s/consegna/esito.json" % video[2], {"v": 1}, consumati)
        metti(D + "lavori-mac/.tolto-%s/lavoro.json" % orfano, {"v": 1}, avanzi)
        imp.update({"migratedNaturalVoice": True, "macStudio.modo": "automatico"})
    os.makedirs(os.path.join(casa, "Library/Preferences"), exist_ok=True)
    with open(os.path.join(casa, "Library/Preferences/%s.plist" % BUNDLE), "wb") as f:
        plistlib.dump(imp, f, fmt=plistlib.FMT_BINARY)
    for r, ds, fs in os.walk(casa, topdown=False):
        for n in fs + ds:
            os.utime(os.path.join(r, n), (vecchio, vecchio), follow_symlinks=False)
    return {"versione": versione, "avanzi": sorted(avanzi), "doppioni": sorted(doppioni), "consumati": sorted(consumati), "impostazioni": sorted(imp)}


if __name__ == "__main__":
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    print(json.dumps(semina(os.path.abspath(sys.argv[1]), *sys.argv[2:])))
