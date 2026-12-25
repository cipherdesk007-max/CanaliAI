#!/usr/bin/env python3
"""Esame del modello: scrive copione e regia per alcuni video di prova, sempre sugli stessi argomenti (mai usati per
addestrare), e controlla ogni risposta con le regole dell'app. Lo lancia motore.py dopo ogni addestramento.

  python esame.py --adattatore ~/CanaliAI-PC/modelli/adattatori/<nome> -n 3

Risultato in ~/CanaliAI-PC/risultati/esame.json: {"data", "voto": "2/3", "video": [{"argomento", "ok", "secondi",
"problemi", "copione", "regia"}]}. "ok" e "voto" dicono solo che la FORMA e' giusta (JSON, lunghezze, stili): se quello che c'e' scritto
e' vero non lo controlla nessuno, va letto. Uscita: righe leggibili piu' righe "@{json}" con l'avanzamento.
"""
import argparse, json, re, sys, time

if __name__ == "__main__":
    import _python_giusto
    _python_giusto.assicura()

from comune import BASE, ESAME, scrivi_json
from dati import SEMI, con_regole

STYLES = {"reveal", "turntable", "flythrough", "city", "orbs"}
HEROES = {"knot", "sphere", "crystal", "cube", "torus", "capsule"}
MAX_LINE_WORDS, MAX_HOOK_WORDS, MAX_TITLE_WORDS, MAX_SUB_WORDS = 22, 14, 6, 6


# ---------------------------------------------------------------- prompt (stessi dell'app, dagli esempi)

def load_templates():
    writer, director, channels = None, None, {}
    for f in sorted(SEMI.glob("seed-*.jsonl")):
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
        req = urllib.request.Request(url, headers={"User-Agent": "python-urllib/3 (educational)"})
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


# Esame fisso: sempre gli stessi argomenti (mai usati per addestrare), cosi' i voti di oggi e di domani si confrontano.
EXAM = [("Cosmo", "Perche' Marte e' rosso"), ("Corpo", "Perche' sbadigliamo quando altri sbadigliano"),
        ("Tech", "Come fa il telefono a sapere dove sei senza internet"), ("Storia", "Come si scriveva prima della carta"),
        ("Cosmo", "Perche' le stelle brillano a intermittenza"), ("Tech", "Perche' la batteria si consuma di piu' al freddo")]


# ---------------------------------------------------------------- esame

def scrivi_testo(torch, tok, model, msgs, max_token, avanza):
    from transformers.generation.stopping_criteria import StoppingCriteria
    testo = tok.apply_chat_template(msgs, tokenize=False, add_generation_prompt=True, enable_thinking=False)
    enc = tok(testo, return_tensors="pt", add_special_tokens=False)
    n = enc["input_ids"].shape[1]

    class Conta(StoppingCriteria):
        def __call__(self, ids, scores, **k):
            fatti = ids.shape[1] - n
            if fatti % 25 == 0:
                avanza(fatti)
            return torch.zeros(ids.shape[0], dtype=torch.bool)
    with torch.inference_mode():
        out = model.generate(**enc, max_new_tokens=max_token, do_sample=False, use_cache=True, stopping_criteria=[Conta()],
                             pad_token_id=tok.pad_token_id or tok.eos_token_id)
    return tok.decode(out[0][n:], skip_special_tokens=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--adattatore", required=True)
    ap.add_argument("--base", default=BASE)
    ap.add_argument("-n", type=int, default=3)
    a = ap.parse_args()
    import torch
    import train_torch as tt
    tt.sorveglia_genitore()
    try:
        tt.os.nice(5)
    except OSError:
        pass
    wtpl, dtpl, canali = load_templates()
    tt.avanza(fase="esame", dettaglio="esame: carico il modello")
    tok, model = tt.carica(a.base, a.adattatore, False)
    model.eval()
    prove = EXAM[:a.n]
    video = []
    for i, (canale, argomento) in enumerate(prove):
        def avanza(parte, quota):
            return lambda fatti: tt.avanza(fase="esame", progresso=round((i + quota + min(0.5, fatti / 1200)) / len(prove), 3),
                                           dettaglio=f"esame: video di prova {i + 1} di {len(prove)}, scrivo {parte}")
        tt.log(f"esame: {argomento}")
        t0 = time.monotonic()
        copione = scrivi_testo(torch, tok, model, con_regole(writer_prompt(
            wtpl, argomento, canali.get(canale) or next(iter(canali.values())), research(argomento))), 600, avanza("il copione", 0))
        w = parse_json(copione)
        problemi, regia = check_writer(w), ""
        if not problemi:
            regia = scrivi_testo(torch, tok, model, con_regole(director_prompt(dtpl, w["lines"])), 600, avanza("la regia", 0.5))
            problemi = check_director(parse_json(regia), len(w["lines"]))
        video.append({"argomento": argomento, "ok": not problemi, "secondi": round(time.monotonic() - t0), "problemi": problemi,
                      "copione": copione[:2500], "regia": regia[:2000]})
        tt.log("  ", "formato a posto (i fatti non sono controllati)" if not problemi else "; ".join(problemi[:3]), f"({video[-1]['secondi']} s)")
    voto = f"{sum(v['ok'] for v in video)}/{len(video)}"
    scrivi_json(ESAME, {"data": time.strftime("%Y-%m-%d %H:%M"), "voto": voto, "video": video})
    tt.log(f"esame: {voto} video col formato a posto · i fatti non sono controllati · picco di memoria {tt.picco_gb():.1f} GB")


if __name__ == "__main__":
    main()
