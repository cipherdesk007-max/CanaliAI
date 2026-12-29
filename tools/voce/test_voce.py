"""python3 tools/voce/test_voce.py   (solo numpy e scipy: il modello non serve)"""
import sys, os; sys.path.insert(0, os.path.dirname(__file__))
import numpy as np, normalizzatore as N, voce as V
CASI = {
 "Nel 2026 il 37% degli italiani spende 4,99€ al mese.": "Nel duemilaventisei il trentasette per cento degli italiani spende quattro euro e novantanove al mese.",
 "Costa € 20, non 1.500 euro!": "Costa venti euro, non millecinquecento euro!",
 "Il 25/12/2026 alle 10:30": "Il venticinque dicembre duemilaventisei alle dieci e trenta",
 "1 minuto, 1 volta, 1 euro, 21 giorni": "un minuto, una volta, un euro, ventuno giorni",
 "Il Dott. Rossi e la sig.ra Bianchi, ecc. ecc.": "Il dottor Rossi e la signora Bianchi, eccetera eccetera.",
 "l'80% dei PC": "l'ottanta per cento dei pi ci", "perche' e' cosi'": "perché è così", "un po' di pane": "un po' di pane",
 "3,5 km a 120km/h": "tre virgola cinque chilometri a centoventi chilometri orari",
 "mezzo litro, 3/4 di tazza": "mezzo litro, tre quarti di tazza", "il XX secolo": "il ventesimo secolo", "dal 1° gennaio": "dal primo gennaio",
 "5.000.000€": "cinque milioni di euro", "1,5M di utenti e 10k follower": "uno virgola cinque milioni di utenti e diecimila follower",
 "NON FARLO MAI": "non farlo mai", "questo (molto bello) funziona": "questo, molto bello, funziona", "2-3 minuti": "due tre minuti",
 "iOS 18.2": "iOS diciotto punto due", "ho 3 GB": "ho tre giga", "Ciao 😀 mondo...": "Ciao mondo…", "20€/mese": "venti euro al mese",
 "4,99 euro.": "quattro euro e novantanove.", "Davvero?!": "Davvero?", "-20% oggi": "meno venti per cento oggi", "n. 5": "numero cinque",
 "007": "zero zero sette", "103 persone": "centotré persone", "ai canali": "ai canali", "L'AI": "L'ei ai", "la IA e la USB": "la i a e la u esse bi",
 "www.canale.it": "canale punto it", "0,50€": "cinquanta centesimi", "$1": "un dollaro", "-": "", "🔥🔥": "", "Prima – poi": "Prima, poi",
 "24/7": "ventiquattro ore su ventiquattro", "2024-2025": "duemilaventiquattro duemilaventicinque", "10x": "dieci volte", "50 %": "cinquanta per cento",
 "30°C": "trenta gradi", "1.234,56": "milleduecentotrentaquattro virgola cinquantasei", "iPhone 15 Pro Max": "aifon quindici Pro Max", "COVID-19": "covid diciannove",
 "<breath> Ciao": "<breath> Ciao",  "La piramide di Cheope, non di Chefren!": "La piramide di Kéope, non di Kéfren!", "l'opera d'Euclide e di ERATOSTENE.": "l'opera d'Euclìde e di Eratòstene.", "Chèope": "Chèope", "Pitagora": "Pitagora",
 "": "", "Costa 3 €.": "Costa tre euro.", "ore 21.15": "ore ventuno e quindici", "5 kg di pane": "cinque chili di pane", "2 milioni di euro": "due milioni di euro",
}
def main():
    bad = [(k, N.spoken(k), v) for k, v in CASI.items() if N.spoken(k) != v]
    for b in bad: print("NO", b)
    # posizioni UTF-16 e testo gia' pronto invariato
    t = "Ciao 😀 mondo, 20€"; b = t.encode("utf-16-le")
    for k in N.normalize(t): assert b[k.offset * 2:].decode("utf-16-le").startswith(k.raw)
    for v in CASI.values():
        if "'" not in v: assert N.spoken(v) == v, (v, N.spoken(v))
    for n in range(0, 200000, 7): assert N.cardinal(n)
    # frasi: ogni parola una volta sola, in ordine; niente pezzi enormi
    T = ["Questo trucco ti fa risparmiare 100€ al mese, e quasi nessuno lo conosce! Bastano 5 minuti per attivarlo dal telefono. Guarda fino alla fine, perché il terzo passaggio è quello che cambia davvero tutto.",
         "Allora, senti questa. Tutto qui.", "Sì", "Uno due tre quattro cinque sei sette otto nove dieci undici dodici tredici quattordici quindici sedici e diciassette diciotto diciannove venti ventuno ventidue ventitré ventiquattro",
         "Pane, latte, uova, farina e zucchero: tutto qui. Poi mescola bene. Inforna a 180° per 40 min e aspetta che la crosta diventi dorata!"]
    for t in T:
        k = N.normalize(t); c = V.phrase(k, V.text_seed(t)); print(c)
        assert [i for x in c for i, _ in x.words] == [i for i, w in enumerate(k) if w.spoken and not w.spoken.startswith("<")]
        assert all(len(x.text) < 260 and .85 < x.pace < 1.15 and 0 <= x.pause < .55 for x in c) and c[-1].pause == 0 and not c[0].breath
    # tempi: parole finte = scariche di suono con pause note
    rng = np.random.default_rng(1); parts, true, t = [], [], 0.0
    for d, g in [(.30, .02), (.20, .02), (.40, .20), (.25, .02), (.35, .02)]:
        n = int(d * V.SR); parts += [rng.standard_normal(n) * .1 * np.hanning(n) ** .5, np.zeros(int(g * V.SR))]; true.append(t); t += d + g
    y = np.concatenate(parts).astype(np.float32); w = V.word_times(y, [3, 2, 4, 2.5, 3.5], [False, False, True, False, False])
    print("tempi finti", [round(x, 2) for x in w], [round(x, 2) for x in true]); assert max(abs(a - b) for a, b in zip(w, true)) < .05
    # taglio e finitura
    z = np.concatenate([np.zeros(20000), y, np.zeros(30000)]).astype(np.float32); u = V.trim(z); assert abs(len(u) - len(y)) < 6000
    m = V.master(np.concatenate([y * 5, y * .3])); assert np.abs(m).max() <= .8901 and .08 < V.level(m) < .14
    f = V.pitch_track(np.sin(2 * np.pi * 220 * np.arange(V.SR) / V.SR).astype(np.float32)); assert abs(np.median(f[f > 0]) - 220) < 5
    assert abs(V.jitter(5, 1)) <= 1 and V.jitter(5, 1) == V.jitter(5, 1)
    print("ERRORI" if bad else "TUTTO A POSTO", len(CASI), "casi"); sys.exit(bool(bad))
main()
