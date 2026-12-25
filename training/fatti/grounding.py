"""Copioni ancorati ai fatti: riferimento in Python di CanaliAI/Agents/Grounding.swift (stessi nomi, stessa logica, stesse soglie).
1) pick: dalle voci di Wikipedia sceglie poche frasi utili e le numera; 2) il modello scrive solo da quelle e cita [n];
3) verify: numeri, date e nomi di ogni frase devono esserci nei fatti; 4) audit: tiene, segnala o scarta le frasi.
Se cambi una delle due versioni, cambia anche l'altra."""
import re, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'tools/tests'))
import script_ref as S

MAX_FACTS, MAX_CHARS, MIN_FACTS = 10, 1900, 4
# parole della domanda che non dicono di cosa si parla
ASK = set("funziona funzionano funzionava spiegato spiegata spiegare zero davvero succede successo storia vero vera veri segreto segreti nascita nasce nascono nata nato esiste esistono serve servono "
          "significa vuol dire capire sapere fatto fatti cosi tanto tanta tanti molti prima dopo mai sempre stato stata puo possono deve devono chiama chiamano inventato inventata inventa scoperta scoperto origine anni anno mondo volta volte modo".split())
CUT = re.compile(r'^(note|bibliografia|voci correlate|altri progetti|collegamenti esterni|filmografia|discografia|riferimenti|fonti)\s*$', re.I)
ABBR = re.compile(r"\b(?:a|d|C|ca|sec|secc|es|ecc|prof|dott|dr|ing|art|n|nn|p|pp|cit|vol|fig|St|S|Mr|Dr|etc|lat|gr|ingl|ted|fr|D\.Lgs|Lgs|[A-Z])\.$")


def keywords(topic):
    out = []
    for w in S.content(topic):
        if w not in ASK and w not in out: out.append(w)
    return out or S.content(topic)


def clean_text(t):
    t = re.sub(r'\([^()]{0,160}\)', '', t)           # parentesi: pronunce, lingue, date di nascita ripetute
    t = re.sub(r'\[[^\]]{0,60}\]', '', t)
    t = re.sub(r'\s+', ' ', t)
    return re.sub(r'\s+([.,;:!?])', r'\1', t).replace(' ,', ',').strip()


def sentences(text):
    """Frasi vere di una voce: niente titoli di sezione, elenchi, note, formule."""
    out = []
    for para in text.split('\n'):
        p = para.strip()
        if CUT.match(p.strip('= ')): break
        if len(p) < 40 or p[-1] not in '.!?»"”)': continue
        p = clean_text(p); cur = ''
        for w in p.split(' '):
            cur = (cur + ' ' + w).strip()
            if w and (w[-1] in '.!?' or w[-2:] in ('.»', '."', '.”')) and not ABBR.search(cur):
                out.append(cur); cur = ''
        if len(cur) > 30: out.append(cur)
    return [s for i, s in enumerate(out) if usable(s, i < 6)]


# film, canzoni e giochi che citano l'argomento: quasi mai utili
POP = re.compile(r"\b(romanz\w*|film|canzon\w*|album|videogioc\w*|gioco|cantant\w*|brano|episodio|serie televisiv\w*|cartone|fumett\w*|personaggio|regista|festival|zecchino|cover|edizione)\b")


def usable(s, intro=False):
    n = len(s.split())
    if not 7 <= n <= (50 if intro else 40) or len(s) > (330 if intro else 280): return False
    if not s[0].isupper() and not s[0].isdigit() and s[0] not in '«"“': return False
    if re.search(r'[{}\\=|<>]|https?:|displaystyle|ISBN', s) or s.count('"') % 2: return False
    if S.wrong_script(s): return False
    # misura persa nel testo di partenza ("alta circa , con una potenza di.")
    if re.search(r"\b(?:di|a|da|con|per|circa|oltre|tra|fra|fino a|alto|alta|lungo|lunga|pesa|pesava|in|al|del|dai|ai|e)\s*[,.;:]|\b(?:di|circa|oltre) e\b|,\s*,|\b(?:di|a|da|circa|oltre|tra|ai|agli|e) (?:km|m|cm|mm|kg|g|t|W|kW|litri|metri|chilometri|°C|anni luce)\b", s): return False
    return True


# comincia rimandando a una frase che qui non c'e': fuori contesto non si capisce
DANGLING = re.compile(r"^(questo|questa|questi|queste|tale|tali|cio|esso|essa|essi|esse|egli|ella|quest'|inoltre|infatti|tuttavia|pero|quindi|percio|pertanto|anche|ma|e|lo stesso|la stessa|il primo|il secondo|entrambi|costui|in tal|in questo|in questa|a questo|per questo|di conseguenza|al contrario|invece|a lui|a lei|di lui|di lei|lui|lei|loro|altri|altre|altra|altro|altrimenti|ad esempio|per esempio|successivamente|ne|vi|fu|era|erano|furono)\b", re.I)


class Fact:
    def __init__(self, title, text, order, url=''):
        title = re.sub(r'\s*\([^)]*\)$', '', title)
        self.title, self.text, self.order, self.url = title, text, order, url
    def __repr__(self): return f'{self.title}: {self.text}'


def candidates(articles):
    """articles: [(titolo, testo completo)] in ordine di pertinenza."""
    out = []
    for a, (title, text) in enumerate(articles):
        for i, s in enumerate(sentences(text)[:400]): out.append(Fact(title, s, (a, i)))
    return out


def pick(facts, topic, focus='', used=(), limit=MAX_FACTS):
    """Le frasi piu' utili per l'argomento (e per il capitolo `focus`), senza doppioni, nell'ordine delle voci."""
    keys = keywords(topic); foc = [k for k in keywords(focus) if k not in keys] if focus else []
    toks = {id(f): S.content(f.text) for f in facts}
    def has(f, k): return any(S.same_word(k, w) for w in toks[id(f)])
    n = max(1, len(facts))
    freq = {k: sum(has(f, k) for f in facts) / n for k in keys + foc}
    def score(f):
        a, i = f.order; s = 0.0
        for k in keys: s += (1.6 - min(1.0, 4 * freq[k])) if has(f, k) else 0
        for k in foc: s += 2 * (1.6 - min(1.0, 4 * freq[k])) if has(f, k) else 0
        s += 0.5 if S.overlap(f.title, topic) else 0
        s += 1.5 if i == 0 else 1.0 if i < 5 else 0.4 if i < 12 else 0
        s -= 1.3 if POP.search(S.fold(f.text)) and not POP.search(S.fold(topic)) else 0
        s -= 0.35 * a
        s += 0.35 if re.search(r'\d', f.text) else 0
        s += 0.3 if re.search(r"\b(perche|poiche|grazie|dovut|causa|quindi|permett|serv|consent|signific)", S.fold(f.text)) else 0
        s -= 0.9 if i and DANGLING.match(S.fold(f.text)) else 0
        m = len(f.text.split()); s -= 0.03 * max(0, m - 28)
        return s
    taken, chars = [], 0
    pool = sorted((f for f in facts if f.text not in used), key=lambda f: (-score(f), f.order))
    for f in pool:
        if len(taken) >= limit: break
        if not (S.overlap(topic + ' ' + focus, f.text + ' ' + f.title)): continue
        if any(jaccard(toks[id(f)], toks[id(g)]) > 0.5 for g in taken): continue
        if chars + len(f.text) > MAX_CHARS: continue
        taken.append(f); chars += len(f.text)
    return sorted(taken, key=lambda f: f.order)


def jaccard(a, b):
    a, b = set(a), set(b); return len(a & b) / max(1, len(a | b))


HEADER = '\n\nFATTI NUMERATI (da Wikipedia):\n'
RULES = ('\nCOME USARE I FATTI: scrivi SOLO cose che si leggono nei fatti numerati, con parole tue. In fondo a ogni frase metti il numero del fatto usato tra parentesi quadre, per esempio [2]. '
         'Numeri, date e nomi: solo quelli scritti nei fatti, copiati uguali. Una domanda e l\'invito a iscriversi non hanno numero. '
         'Se i fatti non parlano dell\'argomento, rispondi solo {"mancano": "cosa manca"}.')


def block(facts, cite=False):
    """Va in memory.research (cite=False per Critico e scaletta, True per chi scrive il copione)."""
    if not facts: return ''
    out, last = HEADER, None
    for i, f in enumerate(facts):
        out += f'[{i+1}] ' + (f'({f.title}) ' if f.title != last else '') + f.text + '\n'; last = f.title
    return out.rstrip('\n') + (RULES if cite else '')


# ---------------------------------------------------------------- citazioni
CITE = re.compile(r'\s*\[\s*(\d{1,2}(?:\s*[,;e]\s*\d{1,2})*)\s*\](\s*\.)?')

def split_citations(raw):
    """Testo senza [n] + elenco (frase, [numeri]) nell'ordine in cui compaiono."""
    cites, last = [], 0
    for m in CITE.finditer(raw):
        before = re.split(r'["“”\n]', raw[last:m.start()])[-1].strip()
        if not before: before = re.split(r'["“”\n]', raw[:m.start()].rstrip('" ,\n”'))[-1].strip()
        cites.append((before, [int(x) for x in re.findall(r'\d+', m.group(1))])); last = m.end()
    return CITE.sub(lambda m: '.' if m.group(2) and raw[m.start() - 1] not in '.!?' else '', raw), cites


def cited(line, cites):
    for before, ids in cites:
        a, b = S.words(before), S.words(line)
        if a and b and (a == b or jaccard(a, b) >= 0.7 or (len(a) >= 4 and ' '.join(a) in ' '.join(b))): return ids
    return []


def declined(raw):
    """Il modello dice che i fatti non bastano: cosa manca, oppure None."""
    r = S.loose(raw)
    if not r: return None
    v = S.get(r[0], 'mancano')
    return v if isinstance(v, str) and v.strip() else None


# ---------------------------------------------------------------- numeri
UNITS = dict(due=2, tre=3, quattro=4, cinque=5, sei=6, sette=7, otto=8, nove=9, dieci=10, undici=11, dodici=12, tredici=13, quattordici=14, quindici=15, sedici=16,
             diciassette=17, diciotto=18, diciannove=19, venti=20, trenta=30, quaranta=40, cinquanta=50, sessanta=60, settanta=70, ottanta=80, novanta=90, cento=100, duecento=200,
             trecento=300, quattrocento=400, cinquecento=500, seicento=600, settecento=700, ottocento=800, novecento=900, mille=1000, duemila=2000, tremila=3000, quattromila=4000, cinquemila=5000, diecimila=10000, centomila=100000)
MULT = dict(mila=1e3, mille=1e3, migliaia=0, milione=1e6, milioni=1e6, miliardo=1e9, miliardi=1e9)
CENTURY = dict(duecento=13, trecento=14, quattrocento=15, cinquecento=16, seicento=17, settecento=18, ottocento=19, novecento=20)
ORD = dict(primo=1, secondo=2, terzo=3, quarto=4, quinto=5, sesto=6, settimo=7, ottavo=8, nono=9, decimo=10, undicesimo=11, dodicesimo=12, tredicesimo=13, quattordicesimo=14, quindicesimo=15, sedicesimo=16,
           diciassettesimo=17, diciottesimo=18, diciannovesimo=19, ventesimo=20, ventunesimo=21)
ABOUT = {'circa', 'quasi', 'oltre', 'piu', 'meno', 'intorno', 'attorno'}

def roman(w):
    v = dict(I=1, V=5, X=10, L=50, C=100, D=500, M=1000); n = 0
    for a, b in zip(w, w[1:] + ' '): n += -v[a] if v.get(b, 0) > v[a] else v[a]
    return n

def numbers(text):
    """[(valore, approssimato)]; i secoli diventano ('s', n)."""
    out = []; t = re.sub(r"[’`]", "'", text)
    for m in re.finditer(r'\b([IVXLCDM]{1,6})\s+(?:secolo|sec\b)', t): out.append((('s', roman(m.group(1))), False))
    toks = [x for x in re.findall(r"(?<!\d)\d{1,3}(?:[.,\u00a0 ]\d{3})+(?![\d])(?:,\d+)?|\d+(?:[.,]\d+)?|[^\W\d_]+", t)]
    low = [S.fold(x) for x in toks]
    for i, (raw, w) in enumerate(zip(toks, low)):
        nxt = low[i + 1] if i + 1 < len(low) else ''; prev = low[i - 1] if i else ''
        if raw[0].isdigit():
            if re.fullmatch(r'\d{1,3}(?:[. \u00a0]\d{3})+(?:,\d+)?', raw): v = float(re.sub(r'[. \u00a0]', '', raw).replace(',', '.'))
            else: v = float(raw.replace(',', '.'))
        elif w in CENTURY and (prev in 'x' or raw) and nxt not in MULT and (i == 0 or prev in ('nel', 'del', 'dell', 'nell', 'dall', 'all', 'sull', 'dal', 'il', 'l', 'al', 'primo', 'tardo', 'pieno', 'fine')) and raw[0].isupper():
            out.append((('s', CENTURY[w]), False)); continue
        elif w in ORD and nxt == 'secolo': out.append((('s', ORD[w]), False)); continue
        elif w == 'sei' and (prev in ('tu', 'ci', 'ti', 'che', 'non', 'se') or nxt in ('tu', 'un', 'una', 'il', 'la', 'lo', 'in', 'a', 'gia', 'piu', 'stato', 'stata', 'mai', 'pronto', 'pronta', 'sicuro', 'sicura', '')): continue
        elif w in UNITS: v = float(UNITS[w])
        elif w == 'un' and nxt in MULT: v = 1.0
        elif w.endswith('mila') and w[:-4] in UNITS: v = UNITS[w[:-4]] * 1000.0
        else: continue
        if nxt in MULT and MULT[nxt] and not (w == 'mille'): v *= MULT[nxt]
        near = {prev, low[i - 2] if i > 1 else '', low[i - 3] if i > 2 else ''}
        out.append((v, bool(near & ABOUT)))
    return out

def number_ok(n, have):
    v, about = n
    for h, _ in have:
        if isinstance(v, tuple) or isinstance(h, tuple):
            if v == h: return True
            # anno 1840 <-> XIX secolo
            if isinstance(v, tuple) and not isinstance(h, tuple) and 1000 <= h <= 2100 and int((h - 1) // 100 + 1) == v[1]: return True
        elif v == h or (h < 1000 and v in (h * 1e3, h * 1e6, h * 1e9)) or (about and h and abs(v - h) / h <= 0.08): return True
    return False


# ---------------------------------------------------------------- nomi
def names(text):
    """Parole con la maiuscola che non aprono una frase: persone, luoghi, sigle."""
    out = []; start = True
    for m in re.finditer(r"[^\W_][\w]*|[.!?:«\"“…]", text):
        w = m.group(0)
        if not w[0].isalnum(): start = True; continue
        if w[0].isupper():
            if (not start or (len(w) >= 2 and w.isupper() and not re.fullmatch('[IVXLCDM]+', w))) and len(w) >= 2 and not re.fullmatch('[IVXLCDM]+', w): out.append(w)
        # dopo l'apostrofo (l'Italia) non e' un inizio
        start = start and text[m.end():m.end() + 1] in ("'", '’') and False
    return out

OK_NAMES = {'terra', 'sole', 'luna', 'iscriviti', 'segui', 'youtube', 'shorts', 'stato', 'stati', 'paese', 'paesi', 'internet', 'nord', 'sud', 'est', 'ovest', 'medioevo'}
def name_ok(w, have):
    f = S.fold(w)
    if f in OK_NAMES or f in {S.fold(k) for k in CENTURY}: return True
    return any(f == h or (len(f) >= 4 and S.same_word(f, h)) for h in have)


# ---------------------------------------------------------------- controllo
FILLER = set("sembra pensa pensi pensare credi credere sai sapevi vedi vedere guarda guardare senti immagina prova basta serve parte cosa cose punto motivo ragione risposta domanda trucco segreto grande piccolo vero vera proprio invece nulla niente nessuno tutti qualcosa "
             "resta rimane diventa arriva succede ecco oggi giorno anni anno volta vita mondo gente persone casa mano occhi storia nome chiama chiamato chiamava semplice strano incredibile curioso altro altri altra altre stesso stessa ancora sotto sopra dentro fuori insieme".split())
MIN_SUPPORT = 0.34

def is_invite(line): return bool(re.search(r'\b(?:iscriv\w*|segui(?:ci|mi|te)?|seguite|subscribe|follow)\b', S.fold(line)))

def support(line, source):
    """Quota delle parole importanti della frase che si trovano nel testo dei fatti."""
    ws = [w for w in S.content(line) if w not in FILLER and not w.isdigit()]
    if not ws: return 1.0
    src = S.content(source); return sum(any(S.same_word(w, x) for x in src) for w in ws) / len(ws)

MIN_TIE = 0.34   # scelto su prova_p2.py e casi_scambi2.txt: ferma 36 scambi su 40
MEASURES = [(r'(?<=\d)\s*(?:kg|chilogramm[oi])\b', ' chili'), (r'(?<=\d)\s*km\b', ' chilometri'), (r'(?<=\d)\s*cm\b', ' centimetri'), (r'(?<=\d)\s*mm\b', ' millimetri'), (r'(?<=\d)\s*m\b', ' metri')]
def units(t):
    for a, b in MEASURES: t = re.sub(a, b, t)
    return t
def tie(line, fact):
    """Quota delle parole importanti della frase (tolte quelle del titolo della voce, comuni a tutti i fatti) che stanno in QUEL fatto."""
    title = S.content(fact.title); ws = [w for w in S.content(units(line)) if w not in FILLER and not w.isdigit() and not any(S.same_word(w, t) for t in title)]
    if not ws: return 1.0
    src = S.content(units(fact.text)); return sum(any(S.same_word(w, x) for x in src) for w in ws) / len(ws)

def swapped(n, line, facts):
    """Il numero sta solo in fatti che c'entrano poco con la frase, e un altro fatto, senza quel numero, c'entra di piu'."""
    w = [f for f in facts if number_ok(n, numbers(f'{f.title}. {f.text}'))]; best = max((tie(line, f) for f in w), default=1)
    return best < MIN_TIE and any(tie(line, f) > best for f in facts if f not in w)

def verify(line, facts, topic, extra='', first=False, last=False):
    """Problemi della frase; [] = tutto si ritrova nei fatti. `extra`: nome del canale, titolo dei capitoli."""
    source = ' '.join(f'{f.title}. {f.text}' for f in facts); out = []
    have = numbers(source + ' ' + topic + ' ' + extra); free = numbers(topic + ' ' + extra)
    for n in numbers(line):
        if not isinstance(n[0], tuple) and n[0] <= 3 and not re.search(r'(?<![\d.,])[123](?![\d.,]*\d)', line): continue   # "due inventori", "tre passaggi": conteggi, non dati
        if not number_ok(n, have):
            v = n[0]; out.append('numero ' + (f'{v[1]}° secolo' if isinstance(v, tuple) else f'{v:g}'))
        elif not number_ok(n, free) and swapped(n, line, facts):
            v = n[0]; out.append('numero ' + (f'{v[1]}° secolo' if isinstance(v, tuple) else f'{v:g}') + ' preso da un altro fatto')
    known = set(S.words(source + ' ' + topic + ' ' + extra))
    for w in names(line):
        if not name_ok(w, known): out.append('nome ' + w)
    if not (is_invite(line) and last) and not line.rstrip().endswith('?'):
        s = support(line, source + ' ' + topic)
        if s < MIN_SUPPORT: out.append(f'non si trova nei fatti ({round(s * 100)}%)')
    return out

def audit(lines, cites, facts, topic, extra=''):
    """[(frase, fatti citati, problemi)]"""
    out = []
    for i, l in enumerate(lines):
        ids = [k for k in cited(l, cites) if 1 <= k <= len(facts)]
        out.append((l, ids, verify(l, facts, topic, extra, i == 0, i == len(lines) - 1)))
    return out


REWRITE_SYSTEM = "Correggi una frase di un video usando solo il fatto dato. Rispondi solo con la frase corretta, senza commenti."
def rewrite_prompt(line, problems, fact):
    return f"Fatto: {fact.title}: {fact.text}\nFrase da correggere: {line}\nErrori: {', '.join(problems)} (non c'e' nel fatto)\n\nRiscrivi la frase: massimo 20 parole, facile da dire ad alta voce, solo cose scritte nel fatto."

def closest(line, ids, facts):
    """Il fatto da usare per riscrivere: quello citato, altrimenti il piu' vicino."""
    if ids: return facts[ids[0] - 1]
    return max(facts, key=lambda f: support(line, f.text))


# ---------------------------------------------------------------- accenti: "perche'" -> "perché"
ACC = {"perche": "perché", "poiche": "poiché", "finche": "finché", "affinche": "affinché", "benche": "benché", "anziche": "anziché", "cosicche": "cosicché", "ne": "né", "se": "sé", "piu": "più", "puo": "può", "gia": "già", "giu": "giù", "cio": "ciò",
       "cosi": "così", "e": "è", "c'e": "c'è", "cioe": "cioè", "pero": "però", "percio": "perciò", "la": "là", "li": "lì", "si": "sì", "di": "dì", "lassu": "lassù", "quaggiu": "quaggiù", "laggiu": "laggiù", "meta": "metà", "tre": "tré", "ventitre": "ventitré", "caffe": "caffè", "te": "tè", "tribu": "tribù", "virtu": "virtù", "gioventu": "gioventù", "schiavitu": "schiavitù"}
def accents(s):
    """Apostrofo al posto dell'accento (tastiere vecchie): la voce sintetica legge male "perche'"."""
    def f(m):
        w = m.group(1); low = w.lower()
        if low in ("po", "mo", "di", "fa", "va", "da", "sta", "be", "to", "ca", "te", "la", "tre", "se", "si", "ne", "li") and low not in ("ne", "li", "la", "se"): return m.group(0)
        r = ACC.get(low)
        if r is None:
            if re.search(r'(?:it|t|lt|nt|rt)a$', low) and len(low) > 2: r = low[:-1] + 'à'
            elif re.search(r'(?:era|ira|ora|ara)$', low) and len(low) > 3: r = low[:-1] + 'à'
            elif re.search(r'(?:ro|to|no|co|so|vo|do|lo|go|zo|po|bo|io)$', low) and len(low) > 3: r = low[:-1] + 'ò'
            elif re.search(r'che$', low): r = low[:-1] + 'é'
            elif re.search(r'(?:edi|udi|idi|odi|ri|ni|pi|ti|ci|ui|li|gi|vi)$', low) and len(low) > 3: r = low[:-1] + 'ì'
            else: return m.group(0)
        if w[0].isupper(): r = r[0].upper() + r[1:]
        return r
    return re.sub(r"(?<![\w])((?:c['’])?[A-Za-zàèéìòù]+)['’](?=$|[\s.,;:!?)\]\"”])", f, s)
