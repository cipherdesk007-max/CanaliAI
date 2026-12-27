"""Copia in Python di `Giro.stessaIdea` (Prove.swift) e delle parole di ScriptParser.swift, ramo lavori/unita-dopo 5c160a4."""
import re, unicodedata
STOP = set("""il lo la i gli le un uno una l d di a da in con su per tra fra del dello della dei degli delle al allo alla ai agli alle dal dallo dalla dai dagli dalle
nel nello nella nei negli nelle sul sullo sulla sui sugli sulle col e o ed od ma se che chi cui non piu ne ci si vi mi ti li io tu lui lei noi voi loro c ha hai ho hanno abbiamo
sono sei siamo siete era erano essere avere fa fare come cosa quando dove perche anche solo gia molto tutto tutti tutta tutte ogni questo questa questi queste quello quella quelli quelle
suo sua suoi sue tuo tua tuoi tue mio mia nostro nostra poi ora adesso ecco cosi quindi pero mentre senza qui qua the an of and or to on for is are it its this that you your we with as at by from
el los las y de que en es se por para der die das und ist von zu les des et est du""".split())
CONIUGATE = set("o a i io are ere ire ando endo ato uto ito ata ano ono ore ori orazione azione orifere orifera oripare oripara".split())
def fold(s): return ''.join(c for c in unicodedata.normalize('NFD', s.lower()) if not unicodedata.combining(c))
def content(s): return [w for w in re.findall(r'\w+', fold(s)) if w == 'ai' or (w not in STOP and (len(w) >= 3 or w.isdigit()))]
def coniugata(v, w): return v.endswith('iamo') and len(v) >= 7 and w.startswith(v[:-4]) and w[len(v) - 4:] in CONIUGATE
def stessa_parola(a, b):
    if a == b: return True
    if not a or not b or a[0].isnumeric() or b[0].isnumeric(): return False
    n = next((k for k, (x, y) in enumerate(zip(a, b)) if x != y), min(len(a), len(b))); m = min(len(a), len(b))
    if 3 <= n < 5 and (coniugata(a, b) or coniugata(b, a)): return True
    return n >= 5 or (m >= 4 and n >= m - 1 and abs(len(a) - len(b)) <= 3)
def gia_detto(nuova, detta):
    x, y = set(content(nuova)), set(content(detta))
    return 0 if len(x) < 2 else sum(any(stessa_parola(w, z) for z in y) for w in x) / len(x)
def causa(t): return bool(re.search(r'\b(?:perche|poiche|siccome|a causa|grazie a|dovut\w+)\b', fold(t)))
def stessa_idea(nuova, vecchia): return gia_detto(nuova, vecchia) >= 0.3 and (causa(vecchia) or not causa(nuova))
if __name__ == '__main__':   # gli stessi casi di tools/prove/giro/giro.swift
    S = stessa_idea
    assert S("Lo stelo cresce più velocemente sul lato ombroso.", "Questo accumulo fa crescere lo stelo più velocemente sul lato ombroso.")
    assert S("Il miele è un alimento dolce che dura a lungo.", "Questo processo crea un alimento stabile e dolce che si conserva a lungo.")
    assert not S("La pianta ha il nome greco di Helianthus.", "Il sole colpisce solo una parte dello stelo.")
    assert not S("Tagliare la cipolla sotto l'acqua evita di piangere.", "Questo meccanismo naturale protegge gli occhi dal danno.")
    assert not S("L'alta e la bassa marea si alternano due volte al giorno perché l'onda di marea viene riflessa dalla costa.", "L'alta e la bassa marea si alternano due volte al giorno.")
    print('ok')
