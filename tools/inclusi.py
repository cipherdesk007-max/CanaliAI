#!/usr/bin/env python3
"""Mette dentro l'app, prima di xcodegen, le cose grandi che altrimenti il telefono dovrebbe scaricare.

  python3 tools/inclusi.py voce            la voce naturale     -> CanaliAI/Resources/VoceInclusa
  python3 tools/inclusi.py profondita      quanto e' vicino ogni punto di una figura -> CanaliAI/Resources/ProfonditaInclusa (lo compila Xcode)
  python3 tools/inclusi.py modello <nome>  un modello AI        -> CanaliAI/Resources/ModelloIncluso (facoltativo)
  python3 tools/inclusi.py controlla <CanaliAI.app>   l'app compilata ha dentro tutto, con le impronte giuste
  python3 tools/inclusi.py chiave          la chiave della cache di GitHub per la voce e la profondita'

Nomi, misure e impronte SHA-256 della voce e del modello "2B" si leggono dal codice dell'app: c'e' un elenco solo.
Un modello nostro si descrive in modello/incluso/<nome>.json (vedi leggi_modello).
Ogni file si controlla sempre, anche quando arriva dalla cache. Se qualcosa manca o non torna, si ferma.
Solo libreria standard: deve girare sul Mac di GitHub cosi' com'e'.
"""
import hashlib, json, os, re, shutil, struct, subprocess, sys, time

RADICE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RISORSE = os.path.join(RADICE, "CanaliAI", "Resources")
CACHE = os.environ.get("INCLUSI_CACHE") or os.path.join(RADICE, ".cache-inclusi")
HF = "https://huggingface.co/%s/resolve/%s/"
TENTATIVI = int(os.environ.get("INCLUSI_TENTATIVI", "4"))


class Guaio(Exception):
    pass


def codice(p):
    with open(os.path.join(RADICE, "CanaliAI", p), encoding="utf-8") as f:
        return f.read()


def trova(rx, testo, cosa):
    m = re.search(rx, testo, re.S)
    if not m:
        raise Guaio("nel codice dell'app non trovo piu' " + cosa)
    return m.group(1)


def impronta(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def buono(p, byte, sha):
    return os.path.isfile(p) and os.path.getsize(p) == byte and impronta(p) == sha


def prendi(dove, nome, byte, sha, basi):
    """Il file verificato nella cache; se non c'e' lo scarica, riprendendo e provando ogni indirizzo."""
    p = os.path.join(dove, nome)
    if buono(p, byte, sha):
        return p
    os.makedirs(os.path.dirname(p), exist_ok=True)
    parte, ultimo = p + ".parte", ""
    for giro in range(TENTATIVI):
        for base in basi:
            if os.path.exists(parte) and os.path.getsize(parte) >= byte:
                os.remove(parte)
            r = subprocess.run(["curl", "-fsSL", "--connect-timeout", "20", "--speed-limit", "1000", "--speed-time", "60",
                                "-C", "-", "-o", parte, base + nome], stderr=subprocess.PIPE, text=True)
            if r.returncode == 0 and buono(parte, byte, sha):
                os.replace(parte, p)
                return p
            if r.returncode == 0:
                n = os.path.getsize(parte) if os.path.exists(parte) else 0
                ultimo = "arrivato ma diverso da quello atteso (%d byte invece di %d, o impronta sbagliata)" % (n, byte)
                if os.path.exists(parte):
                    os.remove(parte)
            else:
                ultimo = r.stderr.strip() or "curl si e' fermato con codice %d" % r.returncode
            print("  %s: %s" % (nome, ultimo), flush=True)
        if giro + 1 < TENTATIVI:
            time.sleep(int(os.environ.get("INCLUSI_ATTESA", "5")) * 2 ** giro)
    raise Guaio("%s non si scarica: %s" % (nome, ultimo))


def metti(da, a):
    os.makedirs(os.path.dirname(a), exist_ok=True)
    try:
        os.link(da, a)      # stesso disco: non occupa il doppio
    except OSError:
        shutil.copyfile(da, a)


def componi(cartella, file):
    """file: [(nome, percorso)]. La cartella prende il suo nome solo quando e' completa."""
    fine, prova = os.path.join(RISORSE, cartella), os.path.join(RISORSE, "." + cartella + "-nuova")
    shutil.rmtree(prova, ignore_errors=True)
    for nome, p in file:
        metti(p, os.path.join(prova, nome))
    shutil.rmtree(fine, ignore_errors=True)
    os.rename(prova, fine)
    return fine


# --- voce

def leggi_voce():
    s = codice("Voice/VoiceModelStore.swift")
    rev = trova(r'static let revision = "([0-9a-f]{40})"', s, "la revisione della voce")
    repo = re.findall(r'"([^"]+)"', trova(r"static let repositories = \[(.*?)\]", s, "i depositi della voce"))
    file = [(n, int(b.replace("_", "")), h) for n, b, h in re.findall(r'\.init\(path: "([^"]+)", bytes: ([\d_]+), sha256: "([0-9a-f]{64})"\)', s)]
    # un file cambiato di forma nel codice non deve sparire in silenzio
    if len(file) != trova(r"static let files: \[RemoteFile\] = \[(.*?)\n    \]", s, "l'elenco dei file della voce").count(".init(") or not file:
        raise Guaio("non riesco a leggere l'elenco dei file della voce dal codice")
    return rev, repo, file


def voce():
    rev, repo, file = leggi_voce()
    dove = os.path.join(CACHE, chiave())
    presi = [(n, prendi(dove, n, b, h, [HF % (r, rev) for r in repo])) for n, b, h in file]
    # la licenza viaggia con la voce (Open RAIL-M, punto 4)
    licenza = os.path.join(RISORSE, "Licenze-voce", "Licenza-Supertonic3-modello-OpenRAIL-M.txt")
    if not os.path.getsize(licenza):
        raise Guaio("manca la licenza della voce")
    componi("VoceInclusa", presi + [("LICENSE", licenza)])
    print("Voce dentro l'app: %d file, %.0f MB, impronte giuste." % (len(presi), sum(b for _, b, _ in file) / 1e6))


# --- profondita' delle figure

# Depth Anything V2 Small convertito da Apple (Apache 2.0; le taglie Base e Large no: non sono per uso commerciale). La licenza e' in Resources/Licenze-disegno.
PROFONDITA = ("apple/coreml-depth-anything-v2-small", "cfef6f6f2a70783dedc0bfae40cecbc2052285d3", "DepthAnythingV2SmallF16", [
    ("Manifest.json", 617, "2883ae290c48fe916dc5ececac03a7d847fa277165a49ef5652fa1d2b9cb55f7"),
    ("Data/com.apple.CoreML/model.mlmodel", 399433, "44ac97a3efcfd52113183fb2862ff59cd0368e9ec2e30a90a54980dd11407042"),
    ("Data/com.apple.CoreML/weights/weight.bin", 49419072, "fa60d9b6a155734f59029ebb882fd54e549bfaee3539c1a9cbd2cbbab64a0fed"),
])


def profondita():
    repo, rev, nome, file = PROFONDITA
    dove = os.path.join(CACHE, chiave())
    presi = [(nome + ".mlpackage/" + n, prendi(dove, nome + ".mlpackage/" + n, b, h, [HF % (repo, rev)])) for n, b, h in file]
    if not os.path.getsize(os.path.join(RISORSE, "Licenze-disegno", "Licenza-Depth-Anything-V2-Small-Apache-2.0.txt")):
        raise Guaio("manca la licenza del modello di profondita'")
    componi("ProfonditaInclusa", presi)
    print("Profondita' delle figure dentro l'app: %.0f MB, impronte giuste." % (sum(b for _, b, _ in file) / 1e6))


def chiave():
    """Una cartella sola nella cache: cambia se cambia la voce o la profondita'."""
    return "voce-%s-%s" % (leggi_voce()[0], PROFONDITA[1][:8])


# --- modello

def livelli():
    s = codice("Agents/ModelTier.swift")
    r = trova(r"var repo: String \{ scegli\((.*?)\) \}", s, "i nomi dei modelli")
    v = trova(r"var revisione: String \{\s*scegli\((.*?)\)\s*\}", s, "le revisioni dei modelli")
    c = trova(r"enum ModelTier: String[^{]*\{\s*case ([^\n]+)", s, "i livelli")
    nomi = re.findall(r'"([^"]+)"', c)
    return dict(zip(nomi, zip(re.findall(r'"([^"]+)"', r), re.findall(r'"([0-9a-f]{40})"', v))))


def leggi_modello(nome):
    """"2B" = il modello base che l'app scaricherebbe. Gli altri: modello/incluso/<nome>.json, per esempio
      {"nome": "...", "livello": "2B", "repo": "chi/quale", "revisione": "<commit>", "licenza": "Apache 2.0",
       "url": "https://.../",   (facoltativo: di serie Hugging Face a quella revisione)
       "file": [{"nome": "model.safetensors", "byte": 1, "sha": "..."}, ...]}
    "livello" e' la famiglia (2B, 4B, 9B) da cui viene. Tra i file serve anche LICENSE."""
    if not re.match(r"^[A-Za-z0-9][A-Za-z0-9._-]*$", nome):
        raise Guaio("nome del modello non valido")
    if nome == "2B":
        s = codice("Store/BaseModel.swift")
        repo, rev = livelli()["2B"]
        file = [{"nome": n, "byte": int(b.replace("_", "")), "sha": h} for n, b, h in re.findall(r'Pezzo\(nome: "([^"]+)", byte: ([\d_]+), sha: "([0-9a-f]{64})"\)', s)]
        if len(file) != trova(r"static let pezzi: \[Pezzo\] = \[(.*?)\n    \]", s, "i file del modello base").count("Pezzo("):
            raise Guaio("non riesco a leggere l'elenco dei file del modello base dal codice")
        return {"nome": "Qwen3.5 2B", "livello": "2B", "tipo": "base", "repo": repo, "revisione": rev, "licenza": "Apache 2.0", "file": file}
    p = os.path.join(RADICE, "modello", "incluso", nome + ".json")
    if not os.path.isfile(p):
        raise Guaio("non conosco il modello %s: manca modello/incluso/%s.json" % (nome, nome))
    with open(p, encoding="utf-8") as f:
        m = json.load(f)
    l = livelli()
    if m.get("livello") not in l:
        raise Guaio("il livello deve essere uno di " + ", ".join(l))
    for k in ("nome", "repo", "revisione", "licenza"):
        if not isinstance(m.get(k), str) or not m[k]:
            raise Guaio('nella descrizione del modello manca "%s"' % k)
    m["tipo"] = "base" if (m["repo"], m["revisione"]) == l[m["livello"]] else "specializzato"
    if m["tipo"] == "specializzato" and m["repo"] in [r for r, _ in l.values()]:
        raise Guaio("un modello nostro deve avere un \"repo\" suo, non quello del modello base")
    nomi = [f["nome"] for f in m["file"]]
    if len(set(nomi)) != len(nomi) or any(not re.match(r"^[A-Za-z0-9_][A-Za-z0-9._-]*$", n) or n == "manifesto.json" for n in nomi):
        raise Guaio("nomi dei file non validi")
    manca = {"config.json", "tokenizer.json", "tokenizer_config.json", "model.safetensors", "LICENSE"} - set(nomi)
    if manca:
        raise Guaio("nella descrizione del modello mancano " + ", ".join(sorted(manca)))
    return m


def conta_pesi(p):
    """(byte del testo, sa guardare le immagini) dall'intestazione safetensors."""
    with open(p, "rb") as f:
        n = struct.unpack("<Q", f.read(8))[0]
        t = json.loads(f.read(n))
    testo = occhi = 0
    for k, v in t.items():
        if k != "__metadata__":
            q = v["data_offsets"][1] - v["data_offsets"][0]
            if re.match(r"(model\.)?(vision_tower|visual|vision_model)\.", k):
                occhi += q
            else:
                testo += q
    return testo, occhi > 0


def modello(nome):
    m = leggi_modello(nome)
    dove = os.path.join(CACHE, "modello-%s-%s" % (nome, m["revisione"][:12]))
    base = m.get("url") or HF % (m["repo"], m["revisione"])
    presi = [(f["nome"], prendi(dove, f["nome"], f["byte"], f["sha"], [base if base.endswith("/") else base + "/"])) for f in m["file"]]
    testo, occhi = conta_pesi(dict(presi)["model.safetensors"])
    man = {k: m[k] for k in ("nome", "livello", "tipo", "repo", "revisione", "licenza")}
    man.update(v=1, immagini=occhi and "preprocessor_config.json" in dict(presi), pesiTesto=testo,
               file=[{k: f[k] for k in ("nome", "byte", "sha")} for f in m["file"]])
    if "LICENSE" not in dict(presi):
        presi.append(("LICENSE", os.path.join(RADICE, "modello", "incluso", "LICENSE-Apache-2.0.txt")))
    p = os.path.join(dove, "manifesto.json")
    with open(p, "w", encoding="utf-8") as f:
        json.dump(man, f, ensure_ascii=False, indent=1)
    componi("ModelloIncluso", presi + [("manifesto.json", p)])
    print("Modello dentro l'app: %s (%s), %.0f MB, impronte giuste." % (m["nome"], m["tipo"], sum(f["byte"] for f in m["file"]) / 1e6))


def controlla(app):
    """Nell'app compilata: la voce e la profondita' sempre, il modello se e' nel progetto."""
    for n, b, h in leggi_voce()[2]:
        if not buono(os.path.join(app, "VoceInclusa", n), b, h):
            raise Guaio("nell'app compilata manca o e' rovinato VoceInclusa/" + n)
    if not os.path.isfile(os.path.join(app, "VoceInclusa", "LICENSE")):
        raise Guaio("nell'app compilata manca la licenza della voce")
    # Xcode compila il modello di profondita' in una cartella .mlmodelc: i pesi restano un file solo
    pesi = os.path.join(app, PROFONDITA[2] + ".mlmodelc", "weights", "weight.bin")
    if not os.path.isfile(pesi) or os.path.getsize(pesi) < PROFONDITA[3][2][1] // 2:
        raise Guaio("nell'app compilata manca il modello di profondita' (%s.mlmodelc)" % PROFONDITA[2])
    d = os.path.join(app, "ModelloIncluso")
    if os.path.isdir(d):
        with open(os.path.join(d, "manifesto.json"), encoding="utf-8") as f:
            m = json.load(f)
        for x in m["file"]:
            if not buono(os.path.join(d, x["nome"]), x["byte"], x["sha"]):
                raise Guaio("nell'app compilata manca o e' rovinato ModelloIncluso/" + x["nome"])
        print("Nell'app c'e' il modello %s." % m["nome"])
    print("Nell'app ci sono la voce e la profondita', tutte intere.")


if __name__ == "__main__":
    try:
        a = sys.argv[1:]
        if a == ["voce"]:
            voce()
        elif a == ["profondita"]:
            profondita()
        elif a == ["chiave"]:
            print(chiave())
        elif len(a) == 2 and a[0] == "modello":
            modello(a[1])
        elif len(a) == 2 and a[0] == "controlla":
            controlla(a[1])
        else:
            raise Guaio("uso: inclusi.py voce | profondita | modello <nome> | controlla <app> | chiave")
    except Guaio as e:
        sys.exit("ERRORE: " + str(e))
