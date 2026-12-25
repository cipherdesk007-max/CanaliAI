"""Copia in Python (riferimento per i test) di CanaliAI/Agents/ScriptParser.swift: stessi nomi, stessa logica, stesse soglie.
Se cambi una delle due, cambia anche l'altra."""
import re, unicodedata

# ---------------------------------------------------------------- JSON tollerante
OPEN, CLOSE = '"“”„', '"“”'

class Loose:
    """Legge anche JSON rotto: virgolette interne, a capo nelle stringhe, virgole mancanti o di troppo, testo troncato."""
    def __init__(self, text):
        self.s, self.i, self.truncated, self.depth = text, 0, False, 0
    def ws(self):
        while self.i < len(self.s) and (self.s[self.i].isspace() or self.s[self.i] == ','): self.i += 1
    def peek(self, j):
        while j < len(self.s) and self.s[j].isspace(): j += 1
        return j
    def key_at(self, j):
        """A partire da j c'e' "chiave": ?"""
        j = self.peek(j)
        if j >= len(self.s) or self.s[j] not in OPEN: return False
        k = j + 1
        while k < len(self.s) and k - j < 30 and (self.s[k].isalnum() or self.s[k] in '_- '): k += 1
        if k >= len(self.s) or self.s[k] not in CLOSE or k == j + 1: return False
        k = self.peek(k + 1)
        return k < len(self.s) and self.s[k] == ':'
    def bare_key(self, k):
        """chiave: scritta senza virgolette"""
        st = k
        while k < len(self.s) and k - st < 20 and (self.s[k].isalnum() or self.s[k] == '_'): k += 1
        return k > st and k < len(self.s) and self.s[k] == ':'
    def string(self, is_key):
        self.i += 1; out = []
        while self.i < len(self.s):
            c = self.s[self.i]
            if c == '\\' and self.i + 1 < len(self.s):
                n = self.s[self.i + 1]; self.i += 2
                if n in 'ntr': out.append('\n' if n == 'n' else ' ')
                elif n == 'u' and self.i + 4 <= len(self.s) and re.fullmatch('[0-9a-fA-F]{4}', self.s[self.i:self.i + 4]):
                    v = int(self.s[self.i:self.i + 4], 16); self.i += 4
                    if not 0xD800 <= v <= 0xDFFF: out.append(chr(v))
                else: out.append(n)
                continue
            if c in CLOSE:
                j = self.peek(self.i + 1)
                if j >= len(self.s): self.i += 1; return ''.join(out)
                n = self.s[j]
                if is_key: closes = True
                elif n in ']}': closes = True
                elif n == ',':
                    k = self.peek(j + 1)
                    closes = k >= len(self.s) or self.s[k] in OPEN or self.s[k] in '{[]},' or self.s[k].isdigit() or self.bare_key(k)
                elif n in OPEN: closes = j > self.i + 1   # virgola dimenticata tra due stringhe
                else: closes = False
                if closes: self.i += 1; return ''.join(out)
            out.append(' ' if c.isspace() else c); self.i += 1
        self.truncated = True
        return ''.join(out)
    def value(self):
        self.ws()
        if self.i >= len(self.s): self.truncated = True; return None
        self.depth += 1
        try:
            if self.depth > 12: self.i = len(self.s); return None
            c = self.s[self.i]
            if c == '{': return self.obj()
            if c == '[': return self.arr()
            if c in OPEN: return self.string(False)
            st = self.i
            while self.i < len(self.s) and self.s[self.i] not in ',]}\n': self.i += 1
            if self.i == st: self.i += 1
            w = self.s[st:self.i].strip()
            return None if w in ('null', '') else w
        finally: self.depth -= 1
    def obj(self):
        self.i += 1; out = []
        while True:
            self.ws()
            if self.i >= len(self.s): self.truncated = True; return out_obj(out)
            c = self.s[self.i]
            if c == '}': self.i += 1; return out_obj(out)
            if c == ']': return out_obj(out)      # manca la }
            if c in OPEN: k = self.string(True)
            else:
                st = self.i
                while self.i < len(self.s) and self.s[self.i] not in ':,}]\n"': self.i += 1
                if self.i == st: self.i += 1; continue
                k = self.s[st:self.i].strip()
            self.ws()
            if self.i < len(self.s) and self.s[self.i] == ':': self.i += 1
            else: continue
            out.append((norm_key(k), self.value()))
    def arr(self):
        self.i += 1; out = []
        while True:
            self.ws()
            if self.i >= len(self.s): self.truncated = True; return out
            c = self.s[self.i]
            if c == ']': self.i += 1; return out
            if c == '}' or self.key_at(self.i): return out   # manca la ]
            v = self.value()
            if v is not None: out.append(v)

def out_obj(pairs): return {'__obj__': pairs}
def is_obj(v): return isinstance(v, dict)
def norm_key(k): return ''.join(c for c in fold(k) if c.isalnum())
def get(v, *names):
    if not is_obj(v): return None
    for n in names:
        for k, x in v['__obj__']:
            if k == n: return x
    return None

def fold(s): return ''.join(c for c in unicodedata.normalize('NFD', s.lower()) if not unicodedata.combining(c))

def strip_noise(text):
    s = text
    if '</think>' in s: s = s.split('</think>')[-1]
    return re.sub(r'```[a-zA-Z]*', '', s).strip()

def loose(text):
    """Prima { o [ in poi. Restituisce (valore, troncato) o None."""
    s = strip_noise(text)
    k = [p for p in (s.find('{'), s.find('[')) if p >= 0]
    if not k: return None
    p = Loose(s[min(k):]); v = p.value()
    return v, p.truncated

# ---------------------------------------------------------------- testo
FIELDS_TEXT = ('text', 'testo', 'line', 'riga', 'frase', 'narration', 'narrazione', 'voce', 'content')
KEY_LINES = ('lines', 'line', 'righe', 'frasi', 'copione', 'script', 'narration', 'narrazione', 'testo', 'text', 'scenes', 'scene', 'sentences')
KEY_TITLE = ('youtubetitle', 'title', 'titolo', 'titoloyoutube', 'videotitle')
KEY_DESC = ('description', 'descrizione', 'desc')
KEY_TAGS = ('tags', 'tag', 'keywords', 'parolechiave', 'hashtags')
KEY_CHAPTERS = ('chapters', 'capitoli', 'chapter', 'scaletta', 'outline')

def strings(v):
    """Lista di testi da qualunque forma: array, array di oggetti, oggetto numerato, testo unico."""
    if v is None: return []
    if isinstance(v, str): return [v]
    if isinstance(v, list): return [t for x in v for t in ([x] if isinstance(x, str) else strings(first_text(x)))]
    pairs = v['__obj__']
    t = first_text(v)
    if t is not None: return strings(t)
    return [x for _, x in pairs if isinstance(x, str)]
def first_text(v):
    if not is_obj(v): return v
    t = get(v, *FIELDS_TEXT)
    if t is not None: return t
    return None if not all(k[:1].isdigit() for k, _ in v['__obj__']) else [x for _, x in v['__obj__']]

LABEL = re.compile(r'^\s*(?:(?:scena|frase|riga|scene|line|capitolo)\s*\d+|gancio|hook|sviluppo|chiusura|finale|cta|narratore|voce)\s*[.):\-–]\s*', re.I)
NUMBER = re.compile(r'^\s*(?:\d{1,2}\s*[.)\]:]\s+|\d{1,2}\s*[\-–]\s+|[-*•–]\s+)')

TRIM = ' ,;"“”„«»*{}[]\\'
def clean(line):
    s = re.sub(r'\s+', ' ', line)
    s = s.replace('**', '').replace('__', '').replace('`', '')
    s = re.sub(r'[\[(][^\])]*\b(?:scena|musica|pausa|camera|inquadratura|voce|sfx|suono)\b[^\])]*[\])]', '', s, flags=re.I)
    s = re.sub(r'(?:\s*#[\w]+)+\s*$', '', s)
    for _ in range(2):
        s = NUMBER.sub('', s); s = LABEL.sub('', s)
    s = ''.join(c for c in s if not is_symbol(c))
    s = s.strip(TRIM)
    if len(s) > 2 and s[0] in "'’" and s[-1] in "'’": s = s[1:-1]   # frase tra apici (ma "e'" finale resta)
    s = re.sub(r'\s+([.,!?;:])', r'\1', re.sub(r'\s+', ' ', s)).strip()
    if s and s[-1] not in '.!?…:': s += '.'
    if s.endswith(':'): s = s[:-1] + '.'
    return s[:1].upper() + s[1:]
def is_symbol(c):
    o = ord(c)
    return 0x1F000 <= o <= 0x1FAFF or 0x2600 <= o <= 0x27BF or o in (0xFE0F, 0x200D, 0xFFFD)

def wrong_script(s):
    """Cinese, arabo, cirillico...: il modello ha cambiato lingua."""
    n = sum(1 for c in s if c.isalpha() and ord(c) > 0x24F)
    return n >= 2

def words(s): return [w for w in re.split(r"[^\w]+", fold(s)) if w]
STOP = set("""il lo la i gli le un uno una l d di a da in con su per tra fra del dello della dei degli delle al allo alla ai agli alle dal dallo dalla dai dagli dalle
nel nello nella nei negli nelle sul sullo sulla sui sugli sulle col e o ed od ma se che chi cui non piu ne ci si vi mi ti lo li io tu lui lei noi voi loro e c c' ha hai ho hanno abbiamo
sono sei siamo siete era erano essere avere fa fare come cosa quando dove perche anche solo gia molto tutto tutti tutta tutte ogni questo questa questi queste quello quella quelli quelle
suo sua suoi sue tuo tua tuoi tue mio mia nostro nostra poi ora adesso ecco cosi quindi pero mentre senza qui qua li la the a an of and or to in on for is are it its this that you your we with as at by from
el los las una y de que en es se con por para un der die das und ist von zu le les des et est du""".split())
def content(s): return [w for w in words(s) if w not in STOP and (len(w) >= 3 or w.isdigit() or w == 'ai')]
def common(a, b):
    n = 0
    for x, y in zip(a, b):
        if x != y: break
        n += 1
    return n
def same_word(a, b):
    if a == b: return True
    if a[0].isdigit() or b[0].isdigit(): return False
    n, m = common(a, b), min(len(a), len(b))
    return n >= 5 or (m >= 4 and n >= m - 1 and abs(len(a) - len(b)) <= 3)
def all_from(title, source):
    src = content(source)
    return all(any(same_word(w, x) for x in src) for w in content(title))
def overlap(a, b):
    y = content(b)
    return any(same_word(w, x) for w in content(a) for x in y)

def similar(a, b):
    x, y = set(words(a)), set(words(b))
    return bool(x) and bool(y) and len(x & y) / len(x | y) >= 0.75

# ---------------------------------------------------------------- frasi
MAX_WORDS = 24
def split_sentences(s):
    out, cur = [], ''
    i = 0
    while i < len(s):
        cur += s[i]
        if s[i] in '.!?…' and (i + 1 >= len(s) or s[i + 1].isspace()):
            if len(words(cur)) >= 3: out.append(cur.strip()); cur = ''
        i += 1
    if cur.strip():
        if out and len(words(cur)) < 3: out[-1] += ' ' + cur.strip()
        else: out.append(cur.strip())
    return out

TEMPLATE = ["Ecco la cosa che quasi nessuno conosce.", "Guardala da vicino: cambia tutto.", "E adesso immagina le conseguenze.",
            "Se ti e' piaciuto, iscriviti al canale.", "Ecco il punto che quasi nessuno spiega.", "Guardiamolo con un esempio concreto.",
            "Se ti e' stato utile, iscriviti al canale.", "E adesso il passo successivo."]
EXAMPLE = ["Su Venere un giorno dura piu' di un anno. Sembra impossibile?", "Su Venere un giorno dura piu' di un anno.", "Venere impiega 243 giorni terrestri per ruotare su se stessa.", "Venere ruota cosi' lentamente che...",
           "Ma ne bastano 225 per girare intorno al Sole.", "E ruota al contrario: li' il Sole sorge a ovest.", "Ecco perche' li' un anno finisce prima di un giorno.", "Segui il canale per altri segreti del sistema solare.",
           "Quando scrivi a ChatGPT, lui non cerca la risposta in un archivio.", "Indovina la parola successiva, una alla volta, come il completamento del telefono.",
           "Solo che ha letto una quantita' enorme di testi.", "Cosi' ha imparato quali parole stanno bene insieme.", "Ogni parola nuova dipende da tutte quelle prima.",
           "Ma come fa a scegliere proprio quella giusta?"]
# HookType.example in Models.swift
EXAMPLE += ["Perche' il mare e' salato, ma i fiumi no?", "Il tuo corpo brilla al buio, ma i tuoi occhi non lo vedono.", "Tre cuori, nove cervelli e sangue blu: e' il polpo.",
            "Smetti di caricare il telefono fino al cento per cento.", "Ecco cosa succede al corpo dopo un mese senza zucchero.", "Tutti temono gli squali, ma uccide di piu' una zanzara."]
def is_template(line): return any(similar(line, t) for t in TEMPLATE)
def is_example(l): return any(similar(l, e) for e in EXAMPLE)
def echoes(lines): return sum(map(is_example, lines))

# gli esempi divisi per argomento: se il video parla proprio di quello, le stesse parole vanno bene
EXAMPLE_SCRIPTS = [("Venere pianeti", EXAMPLE[:8]), ("ChatGPT chatbot intelligenza artificiale modelli linguistici reti neurali AI", EXAMPLE[8:14])] + [(e, [e]) for e in EXAMPLE[14:]]
def echoes_line(line, ex):
    if similar(line, ex): return True
    e, l = content(ex), content(line)
    same = sum(any(same_word(w, x) for x in l) for w in e)
    return same >= 3 and same * 10 >= len(e) * 7
def copies_example(lines, title, topic):
    """Il modello ha ricopiato un esempio del prompt al posto dell'argomento: nel titolo, nel gancio o in almeno due frasi."""
    for about, ex in EXAMPLE_SCRIPTS:
        if overlap(topic, about): continue
        copied = lambda s: any(echoes_line(s, e) for e in ex)
        if copied(title) or (lines and copied(lines[0])) or sum(map(copied, lines)) >= 2: return True
    return False

def tidy(raw, truncated=False, maximum=8, minimum=4):
    """Frasi pronte per la voce: pulite, senza doppioni, senza frasi fatte, della lunghezza giusta."""
    parts = []
    for r in raw:
        # virgolette dimenticate: due frasi finite nella stessa stringa
        r = re.sub(r'\s*["”]\s*,\s*["“]?\s*(?=[A-ZÀ-Ú])', '\n', r)
        r = re.sub(r'(?<=[.!?…]),\s*["“]\s*', '\n', r)
        parts += [p for p in r.split('\n') if p.strip()]
    if truncated and parts and not re.search(r'[.!?…]["”]?\s*$', parts[-1]): parts.pop()
    out = []
    few = len(parts) < minimum
    for p in parts:
        c = clean(p)
        for q in (split_sentences(c) if few or len(words(c)) > MAX_WORDS else [c]):
            q = q[:1].upper() + q[1:]
            if len(words(q)) < 2 or wrong_script(q) or is_template(q) or placeholder(q): continue
            if any(similar(q, o) for o in out): continue
            out.append(q)
    if len(out) > maximum: out = out[:maximum - 1] + [out[-1]]
    return out
def placeholder(s):
    f = fold(s)
    return bool(re.search(r'<[^>]*>|\.\.\.\s*\.?$', s)) and len(words(s)) <= 3 or bool(re.match(r'^(prima|seconda|terza|quarta|quinta|sesta|ultima|altra)? ?frase( \d+)?( qui)?\.?$', f)) or 'testo della frase' in f

# ---------------------------------------------------------------- formato a righe
def field(line, names):
    m = re.match(r'^[\s#*\-]*(' + '|'.join(names) + r')(?:\s+(?:youtube|del video))?\s*\**\s*[=:]\s*\**\s*(.+)$', fold_keep(line), re.I)
    return line[m.start(2):].strip(' *"“”') if m else None
def fold_keep(s): return s   # le etichette non hanno accenti

def from_lines(text):
    s = strip_noise(text)
    title, desc, tags, numbered, plain = '', '', [], [], []
    for row in s.split('\n'):
        row = row.strip()
        if not row or set(row) <= set('-*_=#'): continue
        if re.match(r'^[\s#*]*(lines|frasi|righe|testo|copione|narrazione)\s*:?\**\s*:?$', row, re.I): numbered, plain = [], []; continue
        t = field(row, ['titolo', 'title', 'youtubetitle'])
        if t is not None:
            if not title: title = t
            continue
        t = field(row, ['descrizione', 'description'])
        if t is not None: desc = t; continue
        t = field(row, ['tag', 'tags', 'parole chiave'])
        if t is not None: tags = split_tags(t); continue
        if NUMBER.match(row) or LABEL.match(row): numbered.append(row)
        elif len(words(row)) >= 3 and not row.endswith(':'): plain.append(row)
    return title, desc, tags, numbered if len(numbered) >= 3 else numbered + plain

def split_tags(t): return [x.strip(' #"“”.*[]') for x in re.split(r'[,;#]', t) if x.strip(' #"“”.*[]')]

# ---------------------------------------------------------------- copione
def script(text, truncated_hint=False, maximum=8, minimum=4):
    """-> dict(title, description, tags, lines) oppure None. Prova JSON tollerante, poi righe."""
    best = None
    r = loose(text)
    if r is not None:
        v, tr = r
        if isinstance(v, list): v = v[0] if v and get(v[0], *KEY_LINES) is not None and (get(v[0], *KEY_TITLE) is not None or get(v[0], *KEY_TAGS) is not None or get(v[0], 'lines') is not None) else out_obj([('lines', v)])
        inner = get(v, 'script', 'copione', 'video', 'risposta', 'response')
        if is_obj(inner) and get(inner, *KEY_LINES) is not None: v = inner
        # a volte la stessa chiave compare due volte: vale quella con piu' frasi sue (non copiate dall'esempio)
        raw, top = [], 0
        for k, x in (v['__obj__'] if is_obj(v) else []):
            if k not in KEY_LINES: continue
            n = sum(1 for l in tidy(strings(x), False, 99, minimum) if not is_example(l)) + 0.5
            if n > top: raw, top = strings(x), n
        if not raw and is_obj(v): raw = [x for k, x in v['__obj__'] if isinstance(x, str) and re.match(r'^(line|riga|frase|scena|scene)?\d+$', k)]
        t = get(v, *KEY_TITLE); d = get(v, *KEY_DESC); g = get(v, *KEY_TAGS)
        best = dict(title=t if isinstance(t, str) else '', description=d if isinstance(d, str) else '',
                    tags=[x for s in strings(g) for x in split_tags(s)], lines=tidy(raw, tr, maximum, minimum))
        if len(best['lines']) >= minimum: return best
        # tutto il copione scritto dentro la descrizione ("Titolo: … Lines: …"): succede col modello addestrato
        if '\n' in best['description']:
            t, _, g, raw = from_lines(best['description'])
            ln = tidy(raw, False, maximum, minimum)
            if len(ln) > len(best['lines']): best = dict(title=best['title'] or t, description=best['description'], tags=best['tags'] or g, lines=ln)
            if len(ln) >= minimum: return best
    s = strip_noise(text)
    if '{' not in s:
        t, d, g, raw = from_lines(s)
        alt = dict(title=t, description=d, tags=g, lines=tidy(raw, truncated_hint, maximum, minimum))
        if best is None or len(alt['lines']) > len(best['lines']): best = alt
    return best

def chapters(text):
    """Scaletta: titoli dei capitoli (3-6) da JSON o da righe numerate."""
    r = loose(text)
    raw, title, desc, tags = [], '', '', []
    if r is not None:
        v, _ = r
        if isinstance(v, list): v = out_obj([('chapters', v)])
        cv = get(v, *KEY_CHAPTERS)
        raw = []
        for x in (cv if isinstance(cv, list) else [cv] if cv is not None else []):
            if is_obj(x): x = get(x, 'title', 'titolo', 'name', 'nome', 'chapter', 'capitolo') or first_text(x)
            raw += strings(x)
        t = get(v, *KEY_TITLE); d = get(v, *KEY_DESC)
        title = t if isinstance(t, str) else ''; desc = d if isinstance(d, str) else ''
        tags = [x for s in strings(get(v, *KEY_TAGS)) for x in split_tags(s)]
    else:
        title, desc, tags, raw = from_lines_any(text)
    out = []
    for c in raw:
        c = clean(c).rstrip('.')
        if not c or wrong_script(c) or placeholder(c) or len(c) < 3: continue
        ws = c.split(' ')[:6]
        while len(ws) > 1 and fold(ws[-1]).strip("',") in STOP: ws.pop()
        c = ' '.join(ws)
        if any(fold(c) == fold(o) for o in out): continue
        out.append(c)
    return dict(title=title, description=desc, tags=tags, chapters=out[:6])
def from_lines_any(text):
    t, d, g, _ = from_lines(text)
    rows = [r for r in strip_noise(text).split('\n') if NUMBER.match(r) or LABEL.match(r)]
    return t, d, g, rows

def topics(text):
    r = loose(text)
    if r is None: raw = from_lines_any(text)[3]
    elif isinstance(r[0], list): raw = strings(r[0])
    else: raw = strings(get(r[0], 'topics', 'argomenti', 'topic', 'ideas', 'idee'))
    out = []
    for x in raw:
        t = clean(x).strip('.')
        if len(words(t)) < 2 or len(t) > 140 or wrong_script(t) or placeholder(t) or any(similar(o, t) for o in out): continue
        out.append(t)
    return out

# ---------------------------------------------------------------- titoli
def yt_title(raw, lines, topic, limit=70):
    """Titolo YouTube: deve parlare di quello che dice il video, altrimenti si ricava dal gancio o dall'argomento."""
    s = re.sub(r'\s*#\w+', '', raw.split('\n')[0])
    s = re.sub(r'\s+', ' ', s).strip(' ."“”*')
    s = ''.join(c for c in s if not is_symbol(c)).strip()
    src = topic + ' ' + ' '.join(lines)
    c = content(s)
    hits = sum(1 for w in c if any(same_word(w, x) for x in content(src)))
    ok = bool(c) and hits * 2 >= len(c) and not wrong_script(s) and not (echoes([s]) and not overlap(s, topic)) and len(words(s)) >= 2
    if not ok:
        if len(words(topic)) >= 4 and len(content(topic)) >= 2 and len(topic) <= limit: s = topic
        else:
            first = split_sentences(lines[0])[0] if lines else topic
            s = first.rstrip('.') if first else topic
    return cut(s, limit)
def cut(s, limit):
    if len(s) <= limit: return s
    p = s[:limit]
    return p[:p.rfind(' ')].rstrip(' ,;:-') if ' ' in p else p

CTA = re.compile(r"\biscriviti\b|\biscrivetevi\b"
    r"|(?<!\bse )(?<!\bche )(?<!\bnon )(?<!\btu )(?<!\bquando )(?<!\bmentre )\b(?:segui|seguici|seguimi|seguiteci)\b(?=\s+(?:il (?:nostro |mio )?canale|questo canale|la pagina|il profilo|per (?:altr|scopr|non perd|sapern|nuov|vedere|restare|rimanere|piu|più|ogni))|\s*[.!]|\s*$)"
    r"|\blascia un like\b|\bsubscribe\b|(?<!\byou )(?<!\bto )(?<!\bthat )\bfollow\b(?=\s+(?:us|me|the channel|this channel|for|along)\b|\s*[.!]|\s*$)"
    r"|\bsuscr[ií]b(?:ete|anse|ite)\b|\babonne-toi\b|\babonnez-vous\b|\babonniere?\b|\babonniert\b|\binscreva(?:-se|m-se)?\b", re.I)
INVITE_TAIL = re.compile(r"\s*[,;:]\s|\s+(?:per|e|ed|cosi'?|così|se|para|y|si|pour|et|for|to(?!\s+(?:the|our|my|this))|and|so|um|für|und|damit)\s", re.I)
LEAD = {'e', 'ed', 'ma', 'o', 'ecco', 'poi', 'quindi', 'cosi', 'adesso', 'ora', 'pero', 'che', 'se'}
def screen_title(raw, line, extra=''):
    """Titolo a schermo: ogni parola importante deve venire dalla frase detta (o da `extra`). Altrimenti si ricava dalla frase."""
    s = re.sub(r'\s+', ' ', raw).strip(' .,;:"“”*#')
    if not s: return ''
    ws = s.split(' ')
    while len(ws) > 1 and fold(ws[0]).strip("',") in LEAD: ws.pop(0)
    s = ' '.join(ws[:6])
    good = bool(content(s)) and not wrong_script(s) and all_from(s, line + ' ' + extra)
    if good: return s[:1].upper() + s[1:]
    return key_phrase(line)
ARTICLES = {'il', 'lo', 'la', 'i', 'gli', 'le', 'un', 'uno', 'una', 'the', 'a', 'an'}
def key_phrase(line):
    """La parte piu' significativa della frase: 1-4 parole di fila, senza cominciare o finire con parole vuote."""
    best, best_score = '', 0.0
    for clause in re.split(r'[,.;:!?…()"“”]+', line):
        ws = clause.split()
        for a in range(len(ws)):
            for n in range(1, 5):
                if a + n > len(ws): break
                win = ws[a:a + n]
                f = [fold(w).strip("'’") for w in win]
                if weak(f[0], first=True) or weak(f[-1], first=False): continue
                k = [w for w in f for w in content(w)]
                if not k: continue
                sc = min(3, len(k)) + 0.05 * sum(min(len(w), 9) for w in k[:3]) - 0.3 * n
                if any(w.isdigit() for w in k): sc += 1.2
                if any(w in ('di', 'del', 'della', 'dei', 'delle', 'degli', 'dello') for w in f[1:-1]): sc += 0.6
                if sum(len(w) for w in win) + n > 28: sc -= 1.5
                if sc > best_score + 1e-9:
                    art = a > 0 and fold(ws[a - 1]) in ARTICLES
                    best, best_score = ' '.join(ws[a - 1:a + n] if art else win), sc
    return best[:1].upper() + best[1:] if best_score >= 1.0 else ''
def weak(w, first):
    if w.isdigit(): return False
    if not content(w): return not (first and w.startswith(("l'", "l’", "un'", "dell'")) )
    return False

# ---------------------------------------------------------------- gancio e chiusura
FILLERS = [r"^(?:ciao|salve|hey|ehi|buongiorno|benvenut[oiae]|hola|hello|hi)\b[^,.!?:]{0,40}[,.!?:]\s*",
           r"^(?:allora|dunque|bene|ok|okay)\s*[,.:!]\s+",
           r"^in questo (?:video|short)\s*(?:,|vi|ti)?\s*(?:vedremo|vediamo|parleremo|parliamo|scopriremo|scopriamo|spiego|mostro|spieghero|ti spiego|vi spiego|parlo)?\s*(?:di\s+)?",
           r"^oggi\s*(?:,|vi|ti)?\s*(?:vedremo|vediamo|parleremo|parliamo|scopriremo|scopriamo|spiego|mostro|parlo)\s*(?:di\s+)?"]
def strip_fillers(s):
    out = s
    for _ in range(3):
        for f in FILLERS:
            m = re.match(f, fold_same(out))
            if m and m.end() > 0:
                rest = out[m.end():].strip()
                if len(words(rest)) >= 2: out = rest
    return out[:1].upper() + out[1:]
def fold_same(s):
    """Minuscole senza accenti ma con lo stesso numero di caratteri (gli indici restano validi)."""
    return ''.join((fold(c) or c)[:1] for c in s)
def shorten_hook(s, limit=12):
    """Solo dove finisce una frase vera, mai a una virgola; altrimenti resta e si segnala."""
    if len(words_ws(s)) <= limit: return s
    first = split_sentences(s)[0]
    return first if 4 <= len(words_ws(first)) <= limit else s
def words_ws(s): return s.split()
def shorten_cta(s):
    """'...payoff. Iscriviti al canale e attiva la campanella per non perderti nulla' -> '...payoff. Iscriviti al canale.' (parole del modello)"""
    m = CTA.search(s)
    if not m: return s
    head, verb, tail, rest = s[:m.start()], m.group(0), s[m.start():], ''
    e = re.search(r'[.!?…]', tail)
    if e: tail, rest = tail[:e.end()], tail[e.end():]
    if len(words_ws(tail)) <= 8: return s
    c = INVITE_TAIL.search(tail[len(verb):])
    if not c: return s
    short = verb + tail[len(verb):][:c.start()]
    if short == verb: short += {'segui': ' il canale', 'iscriviti': ' al canale', 'iscrivetevi': ' al canale', 'follow': ' the channel'}.get(verb.lower(), '')
    return head + short + ('!' if tail.endswith('!') else '.') + rest

# ---------------------------------------------------------------- accettazione
def accept(s, topic, maximum=8, minimum=4, long=False):
    """Copione completo e controllato, oppure None (mai testo di riserva). -> (script, problemi)"""
    if not s or copies_example(s['lines'], s['title'], topic): return None
    lines = [l for l in s['lines'] if overlap(l, topic) or not is_example(l)]
    if not lines: return None
    if not long:
        lines[0] = strip_fillers(lines[0])
        lines[0] = shorten_hook(lines[0])
        lines[-1] = shorten_cta(lines[-1])
    if len(lines) < minimum: return None
    title = yt_title(s['title'], lines, topic)
    tags = []
    for t in s['tags'] + content(topic):
        t = t.strip()
        if t and len(t) <= 40 and not wrong_script(t) and fold(t) not in [fold(x) for x in tags]: tags.append(t)
    desc = tidy_description(s['description'], topic)
    if len(words(desc)) < 4: desc = ' '.join(lines[:2]) + ''.join(' #' + ''.join(words(t)) for t in tags[:3])
    out = dict(title=title, description=desc, tags=tags[:12], lines=lines)
    return out, hook_problems(lines, title, topic, long)
def tidy_description(raw, topic):
    """Solo i paragrafi veri: senza etichette, doppioni e pezzi dell'esempio."""
    out = []
    for p in raw.split('\n'):
        p = re.sub(r'\s+', ' ', p).strip()
        if not p or re.match(r'^[\s#*]*(titolo|title|tags?|lines|frasi|righe|testo|copione)\s*:', p, re.I): 
            if p: break
            continue
        body = re.sub(r'(?:\s*#[\w]+)+\s*$', '', p)
        if wrong_script(p) or (not overlap(p, topic) and any(is_example(x) for x in split_sentences(body))) or any(similar(o, p) for o in out): continue
        out.append(p)
    return ' '.join(out[:4])
OFF_TOPIC = "il testo non parla dell'argomento"   # blocca: lo Sceneggiatore non usa mai un copione cosi'
FUNCTION_WORDS = [("it", "il lo gli di che sono della del nel perche non piu una un per come ogni e la si"), ("en", "the of and is are to in it that you how why what a"),
    ("es", "el los las que y es por una un como mas del en la se"), ("fr", "le les des et est une un que pourquoi dans pour du la"),
    ("de", "der die das und ist nicht wie warum ein eine den mit"), ("pt", "o os as que e em uma um por como nao mais do da")]
def language(s):
    ws = words(s); n = sorted(((sum(w in l.split() for w in ws), c) for c, l in FUNCTION_WORDS), key=lambda x: -x[0])
    return n[0][1] if n[0][0] > n[1][0] else None
def off_topic(lines, title, topic):
    text = ' '.join(lines)
    if not content(topic) or overlap(topic, text) or (overlap(topic, title) and overlap(title, text)): return False
    a, b = language(topic), language(text)
    return not (a and b and a != b)
def hook_problems(lines, title, topic='', long=False):
    out = []
    if not lines: return out
    if len(words_ws(lines[0])) > (16 if long else 12): out.append('gancio troppo lungo')
    if not overlap(title, ' '.join(lines[:3 if long else 2])): out.append('il gancio non mantiene il titolo')
    if off_topic(lines, title, topic): out.append(OFF_TOPIC)
    if not long:
        n = sum(len(words_ws(l)) for l in lines)
        if n < 45: out.append(f'testo troppo corto ({n} parole)')
        if n > 130: out.append(f'testo troppo lungo ({n} parole)')
    return out
