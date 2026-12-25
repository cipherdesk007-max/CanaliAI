#!/usr/bin/env python3
"""Palestra del modello CanaliAI (sul PC).

  python palestra.py parla              # scrivi un argomento: il modello fa copione + regia, tu vedi il voto
  python palestra.py esercizi -n 20     # 20 argomenti nuovi: tiene SOLO le risposte perfette come nuovi esempi
  python palestra.py esercizi -n 20 --addestra   # ...e poi riaddestra (incrementale) con quelle

Come funziona "esercizi" (auto-miglioramento con filtro severo, tipo "rejection sampling"):
  1. prende un argomento nuovo per ogni canale;
  2. il modello scrive il copione (Sceneggiatore) e poi la regia (Regista), con gli stessi prompt dell'app;
  3. ogni risposta passa i controlli delle regole dell'app (JSON, numero di frasi, parole, gancio,
     chiusura, stili, oggetti, titoli). Una sola regola sbagliata = scartata;
  4. le risposte perfette vanno in ~/CanaliAI-PC/dati/esercizi-train.jsonl e il prossimo training le usa.
I dati veri dei tuoi video (dall'app) restano i piu' importanti: gli esercizi servono a fissare il formato.
"""
import argparse, json, os, random, re, subprocess, sys, time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
if __name__ == "__main__":
    import _python_giusto
    _python_giusto.assicura()


def _mps_ok(torch):
    """La GPU "MPS" funziona solo sui Mac con chip Apple (memoria unificata). Sui Mac Intel con scheda AMD
    PyTorch la segnala disponibile ma poi si ferma ("MPS backend is only supported on devices with unified
    memory"): li' si usa la CPU."""
    import platform
    return (platform.machine() == "arm64" and getattr(torch.backends, "mps", None) is not None
            and torch.backends.mps.is_available())

HERE = Path(__file__).resolve().parent
HOME = Path(os.environ.get("CANALIAI_HOME", Path.home() / "CanaliAI-PC"))
DATA = HOME / "dati"
TRAINED = HOME / "modelli" / "canaliai" / "merged"
SEEDS = HERE.parent / "data"
OUT = DATA / "esercizi-train.jsonl"

STYLES = {"reveal", "turntable", "flythrough", "city", "orbs"}
HEROES = {"knot", "sphere", "crystal", "cube", "torus", "capsule"}
MAX_LINE_WORDS, MAX_HOOK_WORDS, MAX_TITLE_WORDS, MAX_SUB_WORDS = 22, 14, 6, 6

TOPICS = {
    "Cosmo": ["Perche' la Luna si allontana dalla Terra", "Le stelle di neutroni pesano come montagne",
              "Un anno su Mercurio dura meno di un giorno", "Il suono non viaggia nello spazio",
              "Saturno galleggerebbe nell'acqua", "La luce del Sole che vedi e' vecchia di 8 minuti",
              "Su Titano piove metano", "Esistono pianeti senza stella", "Il buco nero al centro della Via Lattea",
              "Le comete hanno due code", "Giove protegge la Terra dagli asteroidi", "Le aurore su altri pianeti"],
    "Storia": ["I Romani usavano il cemento che dura ancora", "Le piramidi non le costruirono schiavi",
               "Il fuoco greco: l'arma segreta di Bisanzio", "La biblioteca di Alessandria",
               "Gli antichi Egizi usavano il dentifricio", "La Grande Muraglia non si vede dallo spazio",
               "I Vichinghi arrivarono in America prima di Colombo", "Il calendario dei Maya",
               "Le terme romane erano social network", "Napoleone non era basso", "Pompei sotto la cenere",
               "Il codice di Hammurabi"],
    "Corpo": ["Ogni giorno produci un litro di saliva", "Le ossa sono piu' forti del cemento",
              "Il cuore batte 100.000 volte al giorno", "Lo stomaco si rinnova ogni pochi giorni",
              "Perche' ci vengono i brividi", "Il naso riconosce migliaia di odori", "Perche' sbadigliamo",
              "Le impronte digitali sono uniche anche nei gemelli", "Il fegato si rigenera",
              "I muscoli che usi per sorridere", "Quanto sangue c'e' nel corpo", "Perche' sogniamo"],
    "Tech": ["Il primo SMS della storia", "Perche' la tastiera e' QWERTY", "Il primo hard disk pesava una tonnellata",
             "Come funziona il GPS", "Il bug informatico era un insetto vero", "Il Wi-Fi e' nato in Australia",
             "Perche' i chip sono fatti di silicio", "La prima foto digitale", "Come funziona il touch screen",
             "Il primo videogioco", "Perche' le batterie si consumano", "Internet viaggia sotto il mare"],
}


def log(*a):
    print(time.strftime("[%H:%M:%S]"), *a, flush=True)


# ---------------------------------------------------------------- prompt (stessi dell'app, dagli esempi)

def load_templates():
    writer, director, channels = None, None, {}
    for f in sorted(SEEDS.glob("seed-*.jsonl")) + sorted(DATA.glob("canaliai-training*.jsonl")):
        for line in open(f, encoding="utf-8"):
            if not line.strip():
                continue
            m = json.loads(line)["messages"]
            u = m[1]["content"]
            if u.startswith("Argomento:"):
                writer = writer or m
                ch = u.split("\n")[1]
                key = next((k for k, words in {"Cosmo": "Cosmo", "Storia": "Storia", "Corpo": "Corpo",
                                               "Tech": "Tech"}.items() if words in ch), ch)
                channels.setdefault(key, ch)
            elif u.startswith("Narrazione"):
                director = director or m
    if not writer or not director:
        sys.exit("mancano gli esempi iniziali (training/data/seed-*.jsonl)")
    return writer, director, channels


def writer_prompt(tpl, topic, channel_line, facts=""):
    lines = tpl[1]["content"].split("\n")
    lines[0] = f"Argomento: {topic}"
    lines[1] = channel_line
    body = "\n".join(lines)
    if "\n\nFATTI VERIFICATI" in body:  # l'esempio aveva gia' i suoi fatti: si tolgono
        body = body[:body.index("\n\nFATTI VERIFICATI")]
    return [{"role": "system", "content": tpl[0]["content"]}, {"role": "user", "content": body + facts}]


def director_prompt(tpl, narr):
    u = tpl[1]["content"]
    head = "Narrazione (una riga = una scena):\n"
    rest = u[u.index("\n\nPer ogni riga"):]
    rest = re.sub(r"esattamente \d+ scene", f"esattamente {len(narr)} scene", rest)
    body = "\n".join(f"{i + 1}. {t}" for i, t in enumerate(narr))
    return [{"role": "system", "content": tpl[0]["content"]}, {"role": "user", "content": head + body + rest}]


# ---------------------------------------------------------------- ricerca (come il Ricercatore dell'app)

def research(topic, lang="it"):
    """Fatti da Wikipedia, stesso blocco che l'app aggiunge ai prompt (Research.swift). Senza rete: ""."""
    import urllib.parse, urllib.request
    def get(url):
        req = urllib.request.Request(url, headers={"User-Agent": "CanaliAI/1.0 (palestra; divulgazione)"})
        with urllib.request.urlopen(req, timeout=8) as r:
            return json.loads(r.read().decode("utf-8"))
    for l in ([lang, "en"] if lang != "en" else ["en"]):
        try:
            q = urllib.parse.urlencode({"action": "query", "list": "search", "srsearch": topic[:200], "srlimit": 3, "format": "json", "utf8": 1})
            hits = get(f"https://{l}.wikipedia.org/w/api.php?{q}")["query"]["search"]
            facts = []
            for h in hits[:3]:
                path = urllib.parse.quote(h["title"].replace(" ", "_"), safe="")
                d = get(f"https://{l}.wikipedia.org/api/rest_v1/page/summary/{path}")
                if len(d.get("extract") or "") > 40:
                    facts.append((d["title"], d["extract"][:600]))
        except Exception:  # noqa: BLE001
            facts = []
        if facts:
            text = "\n\nFATTI VERIFICATI (da Wikipedia): usali per non sbagliare, riscrivili con parole tue, non inventare altro.\n"
            for t, e in facts:
                line = f"- {t}: {e}\n"
                if len(text) + len(line) > 1500:
                    break
                text += line
            return text
    return ""


# ---------------------------------------------------------------- controlli (regole dell'app)

def parse_json(text):
    if "</think>" in text:
        text = text.split("</think>", 1)[1]
    a, b = text.find("{"), text.rfind("}")
    if a < 0 or b <= a:
        return None
    try:
        return json.loads(text[a:b + 1])
    except json.JSONDecodeError:
        return None


def words(s):
    return len(str(s).split())


def check_writer(obj):
    errs = []
    if not isinstance(obj, dict):
        return ["non e' JSON valido"]
    lines = obj.get("lines")
    if not isinstance(lines, list) or not all(isinstance(x, str) and x.strip() for x in lines):
        return ["manca 'lines'"]
    if not 5 <= len(lines) <= 7:
        errs.append(f"{len(lines)} frasi (servono 5-7)")
    if lines and words(lines[0]) > MAX_HOOK_WORDS:
        errs.append(f"gancio di {words(lines[0])} parole (max {MAX_HOOK_WORDS})")
    for i, l in enumerate(lines):
        if words(l) > MAX_LINE_WORDS:
            errs.append(f"frase {i + 1} di {words(l)} parole (max {MAX_LINE_WORDS})")
    if lines and not re.search(r"iscriv|segui|subscribe", lines[-1], re.I):
        errs.append("l'ultima frase non invita a iscriversi")
    title = obj.get("youtubeTitle", "")
    if not isinstance(title, str) or not 10 <= len(title) <= 70:
        errs.append("titolo YouTube assente o oltre 70 caratteri")
    desc = obj.get("description", "")
    if not isinstance(desc, str) or desc.count("#") < 2:
        errs.append("descrizione senza hashtag")
    tags = obj.get("tags")
    if not isinstance(tags, list) or not 3 <= len(tags) <= 10:
        errs.append("tag mancanti (3-10)")
    if len(set(l.strip().lower() for l in lines)) < len(lines):
        errs.append("frasi ripetute")
    else:
        ws = [set(re.findall(r"\w+", l.lower())) for l in lines]
        for i in range(len(ws)):
            for j in range(i + 1, len(ws)):
                if len(ws[i]) >= 5 and len(ws[i] & ws[j]) / max(1, min(len(ws[i]), len(ws[j]))) > 0.7:
                    errs.append(f"frasi {i + 1} e {j + 1} quasi uguali")
    if any(re.search(r"\w'e'", l) for l in lines + [title if isinstance(title, str) else ""]):
        errs.append("accento sbagliato (perch'e' invece di perche')")
    return errs


def check_director(obj, n):
    if not isinstance(obj, dict) or not isinstance(obj.get("shots"), list):
        return ["manca 'shots'"]
    shots, errs = obj["shots"], []
    if len(shots) != n:
        errs.append(f"{len(shots)} scene invece di {n}")
    for i, s in enumerate(shots):
        if not isinstance(s, dict):
            errs.append(f"scena {i + 1} non valida"); continue
        st = s.get("style")
        if st not in STYLES:
            errs.append(f"scena {i + 1}: stile '{st}' sconosciuto")
        if st in ("reveal", "turntable") and s.get("hero") not in HEROES:
            errs.append(f"scena {i + 1}: oggetto '{s.get('hero')}' sconosciuto")
        if words(s.get("title", "")) > MAX_TITLE_WORDS:
            errs.append(f"scena {i + 1}: titolo oltre {MAX_TITLE_WORDS} parole")
        if words(s.get("subtitle", "")) > MAX_SUB_WORDS:
            errs.append(f"scena {i + 1}: sottotitolo oltre {MAX_SUB_WORDS} parole")
        if i and isinstance(shots[i - 1], dict) and shots[i - 1].get("style") == st:
            errs.append(f"scene {i} e {i + 1} con lo stesso stile")
    if shots and isinstance(shots[0], dict) and shots[0].get("style") != "reveal":
        errs.append("la prima scena deve essere 'reveal'")
    return errs


# ---------------------------------------------------------------- modello

def training_running():
    """Un altro processo sta addestrando (lucchetto flock di canaliai_pc). L'esame lanciato dal training stesso
    (CANALIAI_LUCCHETTO_MIO=1) puo' partire: il lucchetto e' del processo che l'ha avviato."""
    if os.environ.get("CANALIAI_LUCCHETTO_MIO") == "1":
        return False
    try:
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        import canaliai_pc
        return canaliai_pc.lock_owner() is not None
    except Exception:  # noqa: BLE001
        return False


class Model:
    def __init__(self, path):
        if training_running():
            sys.exit("Il Mac sta addestrando il modello: aspetta che finisca (la RAM serve al training), poi riapri la palestra.")
        import torch
        from transformers import AutoModelForCausalLM, AutoTokenizer
        self.torch = torch
        if torch.cuda.is_available():
            self.dev, dt = "cuda", torch.float16
        elif _mps_ok(torch):
            self.dev, dt = "mps", torch.float16
        else:
            self.dev, dt = "cpu", torch.bfloat16
        log(f"carico {path} su {self.dev}…")
        self.tok = AutoTokenizer.from_pretrained(path)
        self.m = AutoModelForCausalLM.from_pretrained(path, dtype=dt).to(self.dev).eval()

    def chat(self, messages, max_tokens=700, temperature=0.7):
        try:
            text = self.tok.apply_chat_template(messages, tokenize=False, add_generation_prompt=True, enable_thinking=False)
        except TypeError:
            text = self.tok.apply_chat_template(messages, tokenize=False, add_generation_prompt=True)
        enc = self.tok(text, return_tensors="pt", add_special_tokens=False)
        ids = {"input_ids": enc["input_ids"].to(self.dev), "attention_mask": enc["attention_mask"].to(self.dev)}
        with self.torch.no_grad():
            out = self.m.generate(**ids, max_new_tokens=max_tokens, do_sample=True, temperature=temperature, top_p=0.9,
                                  pad_token_id=self.tok.pad_token_id or self.tok.eos_token_id)
        return self.tok.decode(out[0][ids["input_ids"].shape[1]:], skip_special_tokens=True)


def compact(o):
    return json.dumps(o, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def one_video(model, wtpl, dtpl, topic, channel_line, verbose):
    wmsg = writer_prompt(wtpl, topic, channel_line, research(topic))
    t0 = time.time()
    w = parse_json(model.chat(wmsg))
    werr = check_writer(w)
    if verbose:
        print(json.dumps(w, ensure_ascii=False, indent=1) if w else "(risposta non JSON)")
        print("  copione:", "PERFETTO" if not werr else "; ".join(werr), f"({time.time() - t0:.0f}s)")
    if werr:
        return None, werr
    dmsg = director_prompt(dtpl, w["lines"])
    t0 = time.time()
    d = parse_json(model.chat(dmsg))
    derr = check_director(d, len(w["lines"]))
    if verbose:
        print(json.dumps(d, ensure_ascii=False) if d else "(risposta non JSON)")
        print("  regia:", "PERFETTA" if not derr else "; ".join(derr), f"({time.time() - t0:.0f}s)")
    if derr:
        return None, derr
    # stessa forma delle risposte che l'app usa per l'addestramento
    wans = {"description": w["description"], "lines": w["lines"], "tags": w["tags"], "youtubeTitle": w["youtubeTitle"]}
    dans = {"shots": [{"hero": s.get("hero", "knot"), "style": s["style"], "subtitle": s.get("subtitle", ""),
                       "title": s.get("title", "")} for s in d["shots"]]}
    return [compact({"messages": wmsg + [{"role": "assistant", "content": compact(wans)}]}),
            compact({"messages": dmsg + [{"role": "assistant", "content": compact(dans)}]})], []


def used_topics():
    seen = set()
    for f in list(SEEDS.glob("*.jsonl")) + list(DATA.glob("*.jsonl")):
        for line in open(f, encoding="utf-8"):
            if line.startswith('{') and '"Argomento: ' in line:
                m = re.search(r'Argomento: ([^\\]+)', line)
                if m:
                    seen.add(m.group(1).strip().lower())
    return seen


def cmd_parla(a):
    wtpl, dtpl, chans = load_templates()
    model = Model(a.modello)
    names = list(chans)
    print("\nCanali:", ", ".join(f"{i + 1}) {n}" for i, n in enumerate(names)))
    while True:
        try:
            k = input("\nCanale [1]: ").strip() or "1"
            topic = input("Argomento (vuoto per uscire): ").strip()
        except (EOFError, KeyboardInterrupt):
            break
        if not topic:
            break
        ch = chans[names[min(len(names), max(1, int(k) if k.isdigit() else 1)) - 1]]
        one_video(model, wtpl, dtpl, topic, ch, verbose=True)


def cmd_esercizi(a):
    wtpl, dtpl, chans = load_templates()
    model = Model(a.modello)
    seen = used_topics()
    pool = [(c, t) for c, ts in TOPICS.items() for t in ts if t.lower() not in seen]
    random.Random(int(time.time())).shuffle(pool)
    if a.argomenti:
        extra = [l.strip() for l in open(a.argomenti, encoding="utf-8") if l.strip()]
        pool = [(list(chans)[0], t) for t in extra] + pool
    pool = pool[: a.n]
    DATA.mkdir(parents=True, exist_ok=True)
    existing = set(open(OUT, encoding="utf-8").read().splitlines()) if OUT.exists() else set()
    good, reasons = 0, {}
    for i, (c, topic) in enumerate(pool, 1):
        ch = chans.get(c) or next(iter(chans.values()))
        log(f"esercizio {i}/{len(pool)}: {topic}")
        lines, errs = one_video(model, wtpl, dtpl, topic, ch, verbose=a.verbose)
        if lines:
            new = [l for l in lines if l not in existing]
            with open(OUT, "a", encoding="utf-8") as f:
                for l in new:
                    f.write(l + "\n")
            existing.update(new)
            good += 1
            log("  perfetto: aggiunto agli esempi")
        else:
            for e in errs:
                key = re.sub(r"\d+", "N", e)
                reasons[key] = reasons.get(key, 0) + 1
            log("  scartato:", "; ".join(errs[:3]))
    print("\n" + "=" * 50)
    print(f"  Perfetti: {good}/{len(pool)}  ({100 * good // max(1, len(pool))}%)")
    if reasons:
        print("  Errori piu' frequenti (su questi il modello deve migliorare):")
        for k, v in sorted(reasons.items(), key=lambda x: -x[1])[:6]:
            print(f"   - {v}x {k}")
    print(f"  Esempi nuovi in {OUT}")
    print("=" * 50)
    if a.addestra and good:
        # il server CanaliAI PC fa il training incrementale: impara solo gli esempi nuovi (questi compresi)
        del model
        try:
            from urllib import request as rq
            code = (HOME / "codice.txt").read_text().strip()
            req = rq.Request("http://127.0.0.1:8765/train/start", data=b"{}", method="POST",
                             headers={"Authorization": "Bearer " + code, "Content-Type": "application/json"})
            rq.urlopen(req, timeout=10).read()
            log("training avviato su CanaliAI PC: guarda la sua finestra; a fine training scarica il modello sul telefono")
        except Exception as e:  # noqa: BLE001
            log(f"CanaliAI PC non risponde ({e}): avvialo e tocca 'Addestra il modello sul PC' sull'iPhone")


# Esame fisso: sempre gli stessi argomenti (mai usati per addestrare), cosi' i voti di oggi e di domani si confrontano.
EXAM = [("Cosmo", "Perche' Marte e' rosso"), ("Corpo", "Perche' sbadigliamo quando altri sbadigliano"),
        ("Tech", "Come fa il telefono a sapere dove sei senza internet"), ("Storia", "Come si scriveva prima della carta"),
        ("Cosmo", "Perche' le stelle brillano a intermittenza"), ("Tech", "Perche' la batteria si consuma di piu' al freddo")]


def cmd_esame(a):
    """Esame del modello: stessi argomenti ogni volta, risultato in JSON (lo legge report.py)."""
    wtpl, dtpl, chans = load_templates()
    model = Model(a.modello)
    res = {"model": a.modello, "date": time.strftime("%Y-%m-%d %H:%M"), "videos": []}
    for c, topic in EXAM[: a.n]:
        ch = chans.get(c) or next(iter(chans.values()))
        log(f"esame: {topic}")
        t0 = time.time()
        facts = research(topic)
        wmsg = writer_prompt(wtpl, topic, ch, facts)
        wtext = model.chat(wmsg, temperature=0.3)
        w = parse_json(wtext)
        werr = check_writer(w)
        v = {"topic": topic, "research": bool(facts), "writer_ok": not werr, "writer_errors": werr, "writer": wtext[:2500]}
        if not werr:
            dtext = model.chat(director_prompt(dtpl, w["lines"]), temperature=0.3)
            derr = check_director(parse_json(dtext), len(w["lines"]))
            v.update({"director_ok": not derr, "director_errors": derr, "director": dtext[:2000]})
        v["secs"] = round(time.time() - t0)
        log("  ", "PERFETTO" if not werr and not v.get("director_errors") else "; ".join((werr or v.get("director_errors") or [])[:3]))
        res["videos"].append(v)
    ok = sum(1 for v in res["videos"] if v["writer_ok"] and v.get("director_ok"))
    res["score"] = f"{ok}/{len(res['videos'])}"
    Path(a.json).parent.mkdir(parents=True, exist_ok=True)
    Path(a.json).write_text(json.dumps(res, ensure_ascii=False, indent=1), encoding="utf-8")
    log(f"esame: {res['score']} perfetti · risultato in {a.json}")


def main():
    ap = argparse.ArgumentParser(description="Palestra del modello CanaliAI")
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("parla", "esercizi", "esame"):
        sp = sub.add_parser(name)
        sp.add_argument("--modello", default=str(TRAINED) if TRAINED.exists() else os.environ.get("BASE", "Qwen/Qwen3.5-2B"))
        if name == "esercizi":
            sp.add_argument("-n", type=int, default=12, help="quanti video di prova")
            sp.add_argument("--argomenti", default="", help="file con un argomento per riga (facoltativo)")
            sp.add_argument("--addestra", action="store_true")
            sp.add_argument("-v", "--verbose", action="store_true")
        if name == "esame":
            sp.add_argument("-n", type=int, default=3, help="quanti video d'esame (max 6)")
            sp.add_argument("--json", default=str(HOME / "risultati" / "esame.json"))
    a = ap.parse_args()
    {"parla": cmd_parla, "esercizi": cmd_esercizi, "esame": cmd_esame}[a.cmd](a)


if __name__ == "__main__":
    main()
