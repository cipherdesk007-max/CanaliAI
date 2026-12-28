#!/usr/bin/env python3
"""Tabella delle chiamate al modello: token letti (nuovi e riusati), scritti, tetto. Uso: conta.py [-chat] prima.json dopo.json
I token sono quelli veri se trova il vocabolario di Qwen3.5 (TOKENIZER=.../tokenizer.json e il pacchetto "tokenizers"); se no li stima
(una parte ogni 3,2 caratteri, misurato su questi testi) e lo scrive. Le istruzioni gia' lette seguono PianoPrefissi (ModelTier.swift)."""
import json, os, sys

T = os.environ.get("TOKENIZER")
if T:
    from tokenizers import Tokenizer
    _t = Tokenizer.from_file(T)
    if hasattr(_t, "compile"): _t = _t.compile()      # tokenizers 1.x
    tok = lambda s: list(_t.encode(s, add_special_tokens=False).ids)
else:
    tok = lambda s: [hash(s[i:i + 16]) for i in range(0, len(s), 16) for _ in range(5)]   # 16 caratteri = 5 pezzi

def prompt(c):
    s = "<|im_start|>system\n" + c["sistema"] + "<|im_end|>\n" if c["sistema"] else ""
    a = tok(s)
    if FISSA in s: return a + tok("<|im_start|>user\n" + c["domanda"] + "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"), comune(a, tok(s[:s.index(FISSA)] + "-")), True
    return a + tok("<|im_start|>user\n" + c["domanda"] + "<|im_end|>\n<|im_start|>assistant\n<think>\n\n</think>\n\n"), len(a), False

def comune(a, b):
    n = 0
    for x, y in zip(a, b):
        if x != y: break
        n += 1
    return n

MINIMO = 48
FISSA = "\n\nSTATO DELL'APP ADESSO\n"      # chat: prima di qui e' sempre uguale, e la foto e' una sola (RichiestaVeloce.fissa)
def conta(chiamate):
    """Come GenerazioneVeloce: foto alla fine delle istruzioni e dove finisce la parte uguale a una domanda recente (2 foto circa)."""
    voci, recenti, out, modello = [], [], [], None
    for c in chiamate:
        carica = c["modello"] != modello or c.get("inizio", False)     # modello cambiato, o video nuovo (il modello era uscito dalla memoria)
        if carica: voci, recenti, modello = [], [], c["modello"]
        p, fine, chat_ = prompt(c)
        gia = max((len(v) for v in voci if len(v) < len(p) and p[:len(v)] == v), default=0)
        punti, ultimo = [], gia
        for x in sorted({fine} | ({max(comune(r, p) for r in recenti)} if recenti and not chat_ else set())):
            if x < len(p) and x - ultimo >= MINIMO: punti.append(x); ultimo = x
        voci = (voci + [p[:x] for x in punti])[-2:]
        recenti = ([p] + recenti)[:4]
        out.append(dict(chi=c["chi"], letti=len(p), nuovi=len(p) - gia, riusati=gia, scritti=len(tok(c["risposta"])) + 1, tetto=c["tetto"], modello=c["modello"], carica=int(carica)))
    return out

def righe(foglio):
    tot = {}
    for x in conta(foglio["chiamate"]):
        r = tot.setdefault(x["chi"], dict(volte=0, nuovi=0, riusati=0, scritti=0, carica=0, tetto=0, modello=x["modello"]))
        r["volte"] += 1; r["tetto"] = max(r["tetto"], x["tetto"])
        for k in ("nuovi", "riusati", "scritti", "carica"): r[k] += x[k]
    return tot

def chat(f):
    print("\nMessaggi di chat: domande al modello e token letti (la parte fissa e' gia' letta dal secondo messaggio in poi)")
    def giro(d):
        voci = [dict(chi="", sistema=q.split("\n§\n")[0], domanda=q.split("\n§\n", 1)[1], risposta="", tetto=0, modello="") for r in d for q in r["domande"]]
        c = iter(conta(voci))
        return [[next(c) for _ in r["domande"]] for r in d]
    g = [giro(d) for d in f]
    for i, r in enumerate(f[0]):
        print(f"  {r['frase'][:46]:46}" + "".join(f"| {len(x[i])} domande, {sum(y['nuovi'] for y in x[i]):5} nuovi {sum(y['riusati'] for y in x[i]):5} riusati " for x in g))

def main():
    f = [json.load(open(a)) for a in sys.argv[1:] if not a.startswith("-")]
    if "-chat" in sys.argv: return chat(f)
    print("token " + ("veri (vocabolario di Qwen3.5)" if T else "STIMATI dai caratteri"))
    for i, base in enumerate(f[0]):
        gruppi = [righe(g[i]) for g in f]
        print("\n" + base["caso"])
        testa = f"  {'chi':32}" + "".join(f"| {n:>6} {'nuovi':>6} {'riusati':>7} {'scritti':>7} {'tetto':>5} " for n in ["volte"] * len(f))
        print("  " + " " * 32 + "".join(f"| {n:^35}" for n in (["PRIMA", "DOPO"] if len(f) == 2 else ["ADESSO"]))); print(testa)
        nomi = list(dict.fromkeys(k for g in gruppi for k in g))
        for n in nomi:
            print(f"  {n[:32]:32}" + "".join((lambda r: f"| {r['volte']:6} {r['nuovi']:6} {r['riusati']:7} {r['scritti']:7} {r['tetto']:5} " if r else "|" + " " * 36)(g.get(n)) for g in gruppi))
        s = [{k: sum(r[k] for r in g.values()) for k in ("volte", "nuovi", "riusati", "scritti", "carica")} for g in gruppi]
        print(f"  {'TOTALE':32}" + "".join(f"| {t['volte']:6} {t['nuovi']:6} {t['riusati']:7} {t['scritti']:7} {'':5} " for t in s))
        if len(s) == 2:
            print("  differenza: " + ", ".join(f"{n} {100 * (s[1][k] - s[0][k]) / max(1, s[0][k]):+.0f}%" for k, n in (("volte", "chiamate"), ("nuovi", "token letti da capo"), ("scritti", "token scritti"))))
        print("  caricamenti del modello: " + " -> ".join(str(t["carica"]) for t in s))
        semplici = [[(n, r["volte"]) for n, r in g.items() if r["modello"] == "2B"] for g in gruppi]
        if any(semplici): print("  passi semplici al 2B: " + " -> ".join(", ".join(f"{n} {v}" for n, v in x) or "nessuno" for x in semplici))
        # ogni token scritto rilegge tutti i pesi del SUO modello una volta (byte da ModelTier.pesiTesto): non e' una misura di calore
        pesi = {"9B": 2_549_958_656, "2B": 1_059_315_904}
        print("  pesi letti per scrivere (Bonsai 9B, 2B per i passi semplici): " + " -> ".join(f"{sum(r['scritti'] * pesi[r['modello']] for r in g.values()) / 1e9:.0f} GB" for g in gruppi))
main()
