"""Copia in Python di CanaliAI/Voice/ItalianTextNormalizer.swift: stessa logica, stesse tabelle.
Serve a provarla su Linux (dove Swift per iOS non si compila). Se cambi una, cambia anche l'altra."""
import re, unicodedata

UNITS = ["zero","uno","due","tre","quattro","cinque","sei","sette","otto","nove","dieci","undici","dodici","tredici",
         "quattordici","quindici","sedici","diciassette","diciotto","diciannove"]
TENS = ["","","venti","trenta","quaranta","cinquanta","sessanta","settanta","ottanta","novanta"]

def below1000(n):
    if n < 20: return UNITS[n]
    if n < 100:
        t, r = TENS[n // 10], n % 10
        if r == 0: return t
        return (t[:-1] if r in (1, 8) else t) + UNITS[r]
    h, r = n // 100, n % 100
    c = ("" if h == 1 else UNITS[h]) + "cento"
    if r == 0: return c
    return (c[:-1] if r == 8 or r // 10 == 8 else c) + below1000(r)

def cardinal(n):
    """Numeri in lettere fino a 999 miliardi; None se fuori misura."""
    if n < 0 or n >= 1_000_000_000_000: return None
    if n < 1000:
        w = below1000(n)
    elif n < 1_000_000:
        k, r = n // 1000, n % 1000
        w = "mille" if k == 1 else cut_uno(below1000(k)) + "mila"
        if r: w += below1000(r)
    else:
        div, one, many = (1_000_000, "un milione", "milioni") if n < 1_000_000_000 else (1_000_000_000, "un miliardo", "miliardi")
        k, r = n // div, n % div
        w = one if k == 1 else cut_uno(cardinal(k)) + " " + many
        return w if r == 0 else w + (" e " if r < 100 else " ") + cardinal(r)
    return w[:-1] + "é" if n > 20 and w.endswith("tre") else w

def cut_uno(w): return w[:-1] if w.endswith("uno") and w != "uno" else w.replace("é", "e")

ORD = ["", "primo","secondo","terzo","quarto","quinto","sesto","settimo","ottavo","nono","decimo"]
def ordinal(n, fem=False):
    if n < 1: return None
    if n <= 10: w = ORD[n]
    else:
        c = cardinal(n)
        if c is None or " " in c: return None
        if c.endswith("mila"): w = c[:-1] + "lesimo"
        elif c.endswith("mille"): w = c + "simo"
        elif c.endswith("tré"): w = c[:-1] + "eesimo"
        elif c.endswith("sei"): w = c + "esimo"
        else: w = c[:-1] + "esimo"
    return w[:-1] + "a" if fem else w

MONTHS = ["gennaio","febbraio","marzo","aprile","maggio","giugno","luglio","agosto","settembre","ottobre","novembre","dicembre"]
LETTERS = {"A":"a","B":"bi","C":"ci","D":"di","E":"e","F":"effe","G":"gi","H":"acca","I":"i","J":"gei","K":"cappa","L":"elle","M":"emme",
           "N":"enne","O":"o","P":"pi","Q":"cu","R":"erre","S":"esse","T":"ti","U":"u","V":"vu","W":"vu doppia","X":"ics","Y":"ipsilon","Z":"zeta"}
# unita': (singolare, plurale)
MEASURES = {
 "km":("chilometro","chilometri"),"m":("metro","metri"),"cm":("centimetro","centimetri"),"mm":("millimetro","millimetri"),
 "kg":("chilo","chili"),"g":("grammo","grammi"),"gr":("grammo","grammi"),"mg":("milligrammo","milligrammi"),
 "l":("litro","litri"),"ml":("millilitro","millilitri"),"cl":("centilitro","centilitri"),
 "gb":("giga","giga"),"mb":("mega","mega"),"tb":("tera","tera"),"kb":("cappa bi","cappa bi"),
 "h":("ora","ore"),"min":("minuto","minuti"),"sec":("secondo","secondi"),"s":("secondo","secondi"),"ms":("millisecondo","millisecondi"),
 "km/h":("chilometro orario","chilometri orari"),"m/s":("metro al secondo","metri al secondo"),
 "°c":("grado","gradi"),"°f":("grado fahrenheit","gradi fahrenheit"),"w":("watt","watt"),"kw":("chilowatt","chilowatt"),"kwh":("chilowattora","chilowattora"),
 "v":("volt","volt"),"mah":("milliampere","milliampere"),"hz":("hertz","hertz"),"mhz":("megahertz","megahertz"),"ghz":("gigahertz","gigahertz"),
 "kcal":("caloria","calorie"),"mq":("metro quadro","metri quadri"),"m²":("metro quadro","metri quadri"),"m³":("metro cubo","metri cubi"),
 "fps":("fotogramma al secondo","fotogrammi al secondo"),"px":("pixel","pixel"),"mln":("milione","milioni"),"mld":("miliardo","miliardi"),
 "%":("per cento","per cento"),"‰":("per mille","per mille")}
FEM_UNITS = {"h", "kcal"}
CURRENCY = {"€":("euro","euro","centesimi"),"$":("dollaro","dollari","centesimi"),"£":("sterlina","sterline","penny")}
PER = {"mese":"al mese","anno":"all'anno","giorno":"al giorno","ora":"all'ora","h":"all'ora","settimana":"a settimana","persona":"a persona","kg":"al chilo","notte":"a notte"}
SYMBOLS = {"&":"e","+":"più","=":"uguale","<":"minore di",">":"maggiore di","≥":"maggiore o uguale a","≤":"minore o uguale a","×":"per","÷":"diviso","→":"","±":"più o meno","≈":"circa"}
# abbreviazioni col punto (senza il punto finale)
ABBR = {"es":"esempio","p.es":"per esempio","ad es":"ad esempio","ecc":"eccetera","etc":"eccetera","dott":"dottor","dr":"dottor","dott.ssa":"dottoressa",
 "dr.ssa":"dottoressa","sig":"signor","sig.ra":"signora","sig.na":"signorina","sigg":"signori","prof":"professor","prof.ssa":"professoressa","ing":"ingegner","avv":"avvocato",
 "arch":"architetto","geom":"geometra","rag":"ragionier","on":"onorevole","art":"articolo","pag":"pagina","pagg":"pagine","cap":"capitolo","fig":"figura","vol":"volume",
 "n":"numero","nr":"numero","num":"numero","tel":"telefono","ca":"circa","max":"massimo","min":"minimo","a.c":"avanti Cristo","d.c":"dopo Cristo","s.p.a":"esse pi a",
 "s.r.l":"esse erre elle","u.s.a":"usa","p.s":"post scriptum","v":"vedi","cit":"citato","gen":"gennaio","feb":"febbraio","mar":"marzo","apr":"aprile","mag":"maggio","giu":"giugno","lug":"luglio",
 "ago":"agosto","set":"settembre","ott":"ottobre","nov":"novembre","dic":"dicembre"}
ABBR_NO_DOT = {"sig.ra","sig.na","dott.ssa","prof.ssa","dr.ssa","ecc","a.c","d.c","s.p.a","s.r.l"}
MONTH_ABBR = {"gen","feb","mar","apr","mag","giu","lug","ago","set","ott","nov","dic"}
# solo dopo un numero o prima di un numero hanno senso
ABBR_NEED_NUMBER_AFTER = {"n","art","v","on","cap","vol"}
# sigle e nomi con pronuncia propria (confronto in minuscolo). Le parole che il modello legge gia' bene non ci sono.
SAY = {"gpu":"gi pi u","cpu":"ci pi u","llm":"elle elle emme","gpt":"gi pi ti","chatgpt":"ciatt gi pi ti","openai":"open ei ai",
 "usb":"u esse bi","dna":"di enne a","pc":"pi ci","tv":"ti vu","ue":"u e","vs":"contro","ceo":"ci i o","seo":"seo","iva":"iva","spid":"spid","inps":"imps","suv":"suv","ufo":"ufo","ong":"o enne gi",
 "ok":"okei","diy":"di ai uai","faq":"faq","url":"u erre elle","app":"app","led":"led","gps":"gi pi esse","pdf":"pi di effe","html":"acca ti emme elle","sms":"esse emme esse",
 "nba":"enne bi ei","api":"api","3d":"tre di","2d":"due di","4k":"quattro cappa","8k":"otto cappa","5g":"cinque gi","4g":"quattro gi","mp3":"emme pi tre","mp4":"emme pi quattro","b2b":"bi tu bi",
 "h24":"acca ventiquattro","24/7":"ventiquattro ore su ventiquattro","wifi":"uai fai","wi-fi":"uai fai","co2":"ci o due","ps5":"pi esse cinque","ps4":"pi esse quattro"}
# queste valgono solo tutte maiuscole: minuscole sono parole normali ("ai canali")
SAY_CAPS = {"AI":"ei ai","IA":"i a","IT":"ai ti","PA":"pi a","PM":"pi emme","AR":"a erre","VR":"vu erre","UK":"u cappa","EU":"e u","TG":"ti gi","PIL":"pil","USA":"usa","NASA":"nasa","SI":"sì"}
ENGLISH = {"iphone":"aifon","google":"gugol","bluetooth":"blutut","chatbot":"ciatbot","deepfake":"dipfeik","update":"apdeit","claude":"clod","machine":"mascin","learning":"lerning","screen":"scrin","tool":"tul","tools":"tuls"}
ACCENT = {"perche'":"perché","poiche'":"poiché","finche'":"finché","affinche'":"affinché","benche'":"benché","anziche'":"anziché","cosicche'":"cosicché","ne'":"né","se'":"sé","piu'":"più","giu'":"giù",
 "cosi'":"così","puo'":"può","gia'":"già","cioe'":"cioè","la'":"là","li'":"lì","si'":"sì","e'":"è","c'e'":"c'è","dov'e'":"dov'è","cos'e'":"cos'è","com'e'":"com'è","pero'":"però","cio'":"ciò","sara'":"sarà","citta'":"città",
 "verita'":"verità","novita'":"novità","qualita'":"qualità","meta'":"metà","eta'":"età","universita'":"università","realta'":"realtà","possibilita'":"possibilità","fara'":"farà","avra'":"avrà","potra'":"potrà",
 "dovra'":"dovrà","dara'":"darà","andra'":"andrà","caffe'":"caffè","lunedi'":"lunedì","martedi'":"martedì","mercoledi'":"mercoledì","giovedi'":"giovedì","venerdi'":"venerdì","perfin'":"perfino"}
TLD = {"it","com","org","net","eu","io","ai","app","tv","me","info"}
END = ".,;:!?…"
OPEN = "\"«“”‘([{'*_~"
CLOSE = "\"»“”’)]}'*_~"

def is_emoji(c):
    u = ord(c)
    return u in (0xFE0F, 0x200D, 0x20E3) or 0x1F000 <= u <= 0x1FAFF or 0x2600 <= u <= 0x27BF or 0x2B00 <= u <= 0x2BFF or 0xE0000 <= u <= 0xE007F

class Token:
    def __init__(s, offset, raw): s.offset, s.raw, s.spoken = offset, raw, ""
    def __repr__(s): return f"{s.raw}->{s.spoken}"

def split(text):
    out, i, u = [], 0, 0
    cur, start = "", 0
    for c in text:
        n = len(c.encode("utf-16-le")) // 2
        if c.isspace():
            if cur: out.append(Token(start, cur)); cur = ""
        else:
            if not cur: start = u
            cur += c
        u += n
    if cur: out.append(Token(start, cur))
    return out

def parse_number(s):
    """'1.234,5' -> (1234, '5', ','); il punto separa le migliaia solo se i gruppi sono di tre cifre."""
    if not s or not s[0].isdigit() or not s[-1].isdigit(): return None
    if any(c not in "0123456789.," for c in s) : return None
    dec, mark = "", ""
    if "," in s:
        a = s.split(",")
        if len(a) != 2: 
            if all(len(x) == 3 for x in a[1:]) and "." not in s: return (int("".join(a)), "", "")
            return None
        s, dec, mark = a[0], a[1], ","
        if "." in dec or not dec: return None
    g = s.split(".")
    if len(g) > 1:
        if g[0] and len(g[0]) <= 3 and g[0] != "0" and all(len(x) == 3 for x in g[1:]): s = "".join(g)
        elif len(g) == 2 and not dec and g[0] and g[1]: s, dec, mark = g[0], g[1], "."
        else: return None
    return (int(s), dec, mark) if len(s) <= 12 else None

def say_decimal(n, dec, word):
    a = cardinal(n)
    if a is None: return None
    if not dec: return a
    zeros = len(dec) - len(dec.lstrip("0"))
    if zeros == len(dec): return f"{a} {word} zero"
    rest = dec[zeros:]
    d = cardinal(int(rest)) if len(rest) <= 3 else " ".join(UNITS[int(c)] for c in rest)
    return f"{a} {word} " + "zero " * zeros + d

def say_money(num, cur):
    n, dec, _ = num
    one, many, cents = CURRENCY[cur]
    if len(dec) in (1, 2) and int(dec) > 0:
        c = int(dec) * (10 if len(dec) == 1 else 1)
        if n == 0: return f"{cardinal(c)} {cents}"
        if n >= 1000 or len(dec) == 2:
            return say_money((n, "", ""), cur) + " e " + cardinal(c)
        return say_decimal(n, dec, "virgola") + " " + many
    if n == 1: return ("una " if cur == "£" else "un ") + one
    w = cardinal(n)
    if w is None: return None
    w = cut_uno(w) if n % 100 != 1 or n > 100 else w
    return w + (" di " if n >= 1_000_000 and n % 1_000_000 == 0 else " ") + many

def say_measure(num, unit):
    n, dec, _ = num
    s, p = MEASURES[unit]
    if n == 1 and not dec and unit not in "%‰": return ("un'" if s[0] in "aeiou" and unit in FEM_UNITS else "una " if unit in FEM_UNITS else "un ") + s
    w = say_decimal(n, dec, "virgola")
    return None if w is None else f"{w} {p}"

def is_numeric(raw):
    t = raw.strip(OPEN + CLOSE + END + "+-−")
    return parse_number(t) is not None

def spell(s): return " ".join(LETTERS[c] for c in s.upper() if c in LETTERS)

# nomi propri che la voce sbaglia, sentiti al riascolto
NOMI = {"cheope":"Kéope","chefren":"Kéfren","eratostene":"Eratòstene","euclide":"Euclìde"}

def core(s, prev, nxt):
    """Come si legge il cuore di una parola (senza punteggiatura ai lati)."""
    if not s: return ""
    if s in SYMBOLS: return SYMBOLS[s]
    if s in CURRENCY: return CURRENCY[s][1]
    if s in ("%", "‰"): return MEASURES[s][0]
    low = s.lower()
    if low in ACCENT: return ("È" if s[0] == "E" else ACCENT[low]) if low == "e'" else ACCENT[low]
    if low in NOMI: return NOMI[low]
    if s in SAY_CAPS: return SAY_CAPS[s]
    if low in SAY: return SAY[low]
    if low in ENGLISH: return ENGLISH[low]
    if s[0] == "#" and len(s) > 1: return core(re.sub(r"(?<=[a-zà-ù])(?=[A-Z])", " ", s[1:]), prev, nxt) if s[1:].isalpha() else core(s[1:], prev, nxt)
    if s[0] == "@" and len(s) > 1: return s[1:].replace("_", " ").replace(".", " ")
    if " " in s: return " ".join(core(x, "", "") for x in s.split(" "))
    # articolo o preposizione con apostrofo: "l'80%", "dell'AI"
    q = s.find("'")
    if 0 < q < len(s) - 1: return s[:q + 1] + core(s[q + 1:], "", nxt)
    m = re.fullmatch(r"(?:https?://)?(?:www\.)?((?:[\w-]+\.)+([a-z]{2,4}))(?:/\S*)?", low)
    if m and m.group(2) in TLD and any(c.isalpha() for c in m.group(1).split(".")[0]): return " punto ".join(m.group(1).replace("-", " ").split("."))
    if any(c.isdigit() for c in s):
        v = number(s, prev, nxt)
        if v is not None: return v
    if not any(c.isalpha() for c in s): return "" if not any(c.isdigit() for c in s) else " ".join(UNITS[int(c)] for c in s if c in "0123456789")
    if low in MEASURES and is_numeric(prev): return MEASURES[low][0 if prev.strip(OPEN + CLOSE) == "1" else 1]
    if "/" in s: return " ".join(core(x, "", "") for x in s.split("/") if x) if "e/o" != low else "e o"
    if "-" in s: return " ".join(core(x, "", "") for x in s.split("-") if x)
    if s.isupper() and s.isalpha() and len(s) > 1:
        if not any(c in "AEIOUÀÈÉÌÒÙ" for c in s): return spell(s) if len(s) <= 5 else low
        return low
    if s.isupper() and len(s) > 1: return low
    return s

def number(s, prev, nxt):
    p, n = prev.lower().strip(OPEN + CLOSE + END), nxt.lower().strip(OPEN + CLOSE + END)
    # segno
    if s[0] in "+-−" and len(s) > 1 and (s[1].isdigit() or s[1] in CURRENCY):
        v = number(s[1:], prev, nxt)
        return None if v is None else ("più " if s[0] == "+" else "meno ") + v
    if s[0] in "~<>≥≤" and len(s) > 1:
        v = number(s[1:], prev, nxt)
        return None if v is None else {"~":"circa","<":"meno di",">":"più di","≥":"almeno","≤":"al massimo"}[s[0]] + " " + v
    # "20€/mese"
    m = re.fullmatch(r"(.+)/([a-z]+)", s)
    if m and m.group(2) in PER and m.group(1)[-1] in "€$£%0123456789" :
        v = number(m.group(1), prev, "")
        if v is not None: return f"{v} {PER[m.group(2)]}"
    if s[0] in CURRENCY:
        x = parse_number(s[1:])
        if x: return say_money(x, s[0])
        m = re.fullmatch(r"([\d.,]+)([kKMB])", s[1:]); 
        if m: return scaled(m, CURRENCY[s[0]][1])
    if s[-1] in CURRENCY:
        x = parse_number(s[:-1])
        if x: return say_money(x, s[-1])
        m = re.fullmatch(r"([\d.,]+)([kKMB])", s[:-1])
        if m: return scaled(m, CURRENCY[s[-1]][1])
    # date
    m = re.fullmatch(r"(\d{1,2})[/.-](\d{1,2})[/.-](\d{4}|\d{2})", s)
    if m and 1 <= int(m[1]) <= 31 and 1 <= int(m[2]) <= 12:
        y = int(m[3]) + (2000 if len(m[3]) == 2 else 0)
        return f"{day(int(m[1]))} {MONTHS[int(m[2]) - 1]} {cardinal(y)}"
    m = re.fullmatch(r"(\d{4})-(\d{2})-(\d{2})", s)
    if m and 1 <= int(m[2]) <= 12 and 1 <= int(m[3]) <= 31: return f"{day(int(m[3]))} {MONTHS[int(m[2]) - 1]} {cardinal(int(m[1]))}"
    # ore
    m = re.fullmatch(r"(\d{1,2}):(\d{2})(?::(\d{2}))?", s)
    if not m and p in ("ore", "alle", "dalle", "le", "delle"): m = re.fullmatch(r"(\d{1,2})\.(\d{2})()", s)
    if m and int(m[1]) <= 24 and int(m[2]) < 60:
        h = "una" if int(m[1]) == 1 else cardinal(int(m[1]))
        if int(m[2]): h += " e " + cardinal(int(m[2]))
        if m[3] and int(m[3]): h += " e " + cardinal(int(m[3])) + " secondi"
        return h
    m = re.fullmatch(r"(\d{1,3})/(\d{1,3})", s)
    if m:
        a, b = int(m[1]), int(m[2])
        if p in ("il", "del", "al", "dal", "entro") and 1 <= a <= 31 and 1 <= b <= 12: return f"{day(a)} {MONTHS[b - 1]}"
        if b == 2 and a == 1: return "mezza" if n.endswith("a") else "mezzo"
        if 3 <= b <= 10 and 0 < a < b: return "un " + ORD[b] if a == 1 else cardinal(a) + " " + ORD[b][:-1] + "i"
        return cardinal(a) + " su " + cardinal(b)
    # intervalli e formati: "10-15", "2024-2025", "1920x1080", "10x", "x10"
    m = re.fullmatch(r"([\d.,]+)[-–]([\d.,]+)(\D*)", s)
    if m:
        a, b = number(m[1], "", ""), number(m[2] + m[3], "", nxt if not m[3] else "")
        if a and b: return a + " " + b
    m = re.fullmatch(r"(\d+)[x×](\d+)", s)
    if m: return cardinal(int(m[1])) + " per " + cardinal(int(m[2]))
    m = re.fullmatch(r"([\d.,]+)[x×]", s)
    if m and parse_number(m[1]): return say_decimal(*parse_number(m[1])[:2], "virgola") + " volte"
    m = re.fullmatch(r"[x×](\d+)", s)
    if m: return "per " + cardinal(int(m[1]))
    m = re.fullmatch(r"(\d+)([°ºª])", s)
    if m:
        k = int(m[1])
        if m[2] == "°" and (k > 31 or n in ("c", "gradi", "all'ombra")): return cardinal(k) + (" gradi" if n != "gradi" else "")
        return ordinal(k, m[2] == "ª")
    m = re.fullmatch(r"(\d+)(%|‰)?(?:esimo|esima)", s)
    if m: return ordinal(int(m[1]), s.endswith("a"))
    # numero con unita' attaccata
    m = re.fullmatch(r"([\d.,]*\d)([^\d.,].*)", s)
    if m:
        x, u = parse_number(m[1]), m[2]
        if x:
            if u in ("k", "K", "M", "B"): return scaled(m, None)
            if u.lower() in MEASURES: return say_measure(x, u.lower())
            if u.lower() == "x": return cardinal(x[0]) + " volte"
    x = parse_number(s)
    if x:
        k, dec, mark = x
        if not dec and len(s) > 1 and s[0] == "0": return " ".join(UNITS[int(c)] for c in s)
        if dec:
            unit = n in CURRENCY or n in MEASURES or n in ("per", "euro", "milioni", "miliardi", "gradi", "volte")
            return say_decimal(k, dec, "virgola" if mark == "," or unit else "punto")
        if k == 1 and n and n[0].isalpha() and p not in ("numero", "n", "punto", "passo", "capitolo", "livello", "parte", "fase", "regola", "a", "e", "o", "il", "da"):
            if n in MONTHS: return "primo"
            if n in MEASURES: return "una" if n in FEM_UNITS else "un"
            if n in ("euro", "milione", "miliardo", "dollaro"): return "un"
            if n.endswith("a") and n not in ("problema","tema","sistema","programma"): return "una"
            return "uno" if n[0] == "z" or (n[0] == "s" and len(n) > 1 and n[1] not in "aeiouh") else "un" if n[-1] in "oe" or n in ("video","bit","giga","clic","click","post","like","link") else "uno"
        if k == 1 and n in MONTHS: return "primo"
        return cardinal(k)
    # lettere e cifre mescolate: "GPT4", "iPhone15", "GPT-4"
    parts = [q for q in re.findall(r"\d+(?:[.,]\d+)?|[^\d\-–/.,]+", s)]
    if len(parts) > 1: return " ".join(filter(None, (core(q, "", "") for q in parts)))
    return None

def day(d): return "primo" if d == 1 else cardinal(d)

def scaled(m, money):
    x = parse_number(m[1])
    if not x: return None
    n, dec, _ = x
    if m[2] in "kK":
        if dec:
            v = float(f"{n}.{dec}") * 1000
            w = cardinal(int(round(v)))
        else: w = cardinal(n * 1000)
        return w + (" " + money if money else "")
    one, many = ("milione", "milioni") if m[2] == "M" else ("miliardo", "miliardi")
    w = "un " + one if n == 1 and not dec else say_decimal(n, dec, "virgola") + " " + many
    return w + (" di " + money if money else "")

def normalize(text):
    """Una voce per ogni parola scritta (divisa dagli spazi): dove comincia nel testo e come si legge ("" = non si legge)."""
    toks = split(text)
    clean = [unicodedata.normalize("NFC", "".join(c for c in t.raw if not is_emoji(c))).replace("’", "'").replace("‘", "'").replace("`", "'").replace("´", "'") for t in toks]
    skip = set()
    def comma(i):
        for k in range(i - 1, -1, -1):
            if toks[k].spoken:
                if toks[k].spoken[-1] not in END: toks[k].spoken += ","
                return
    for i, t in enumerate(toks):
        if i in skip: continue
        s = clean[i]
        prev = clean[i - 1] if i else ""
        nxt = clean[i + 1] if i + 1 < len(toks) else ""
        if not s: continue
        # etichette di espressione del modello
        if s.lower() in ("<breath>", "<laugh>", "<sigh>"): t.spoken = s.lower(); continue
        if s and all(c in "-–—" for c in s): comma(i); continue
        opened = s[0] in "([{"
        # punteggiatura ai lati
        a, b = 0, len(s)
        while a < b and s[a] in OPEN: a += 1
        tail = ""
        closed = False
        while b > a and (s[b - 1] in END or s[b - 1] in CLOSE):
            c = s[b - 1]
            if c == "'" and (s[a:b].lower() in ACCENT or (b - a > 1 and s[b - 2].isalpha())): break
            if c in END: tail = c + tail
            elif c in ")]}": closed = True
            b -= 1
        body = s[a:b]
        if not any(c.isalnum() for c in body) and body not in SYMBOLS and body not in CURRENCY and body not in ("%", "‰"):
            if tail and any(x.spoken for x in toks[:i]):
                for k in range(i - 1, -1, -1):
                    if toks[k].spoken:
                        toks[k].spoken = toks[k].spoken.rstrip(END) + tail[-1]; break
            continue
        if opened: comma(i)
        # trattino lungo attaccato: "parola—altra"
        body = body.replace("—", ", ") if "—" in body and not body[0] == "—" else body.strip("—")
        # abbreviazioni col punto
        spoken = None
        key = body.lower()
        nn = nxt.strip(OPEN)
        if tail.startswith(".") and not tail.startswith("..") and key in ABBR or key in ABBR_NO_DOT or (key == "max" and nn[:1].isdigit()):
            ok = key in ABBR
            if key in ABBR_NEED_NUMBER_AFTER and not (nn[:1].isdigit()): ok = False
            if key in MONTH_ABBR and not is_numeric(prev): ok = False
            if key == "min" and is_numeric(prev): ok = False
            if ok:
                spoken = ABBR[key]
                if tail == ".":
                    # il punto dell'abbreviazione non chiude la frase, a meno che dopo ci sia una maiuscola (o niente)
                    title = key in ("dott","dr","sig","prof","ing","avv","arch","geom","rag","on","sigg","sig.ra","dott.ssa","prof.ssa","dr.ssa","sig.na")
                    if nxt and (title or not nn[:1].isupper()): tail = ""
        # "4,99 euro" e "€ 20"
        if spoken is None:
            nb = nxt.rstrip(END + CLOSE); nt = nxt[len(nb):]
            cur = {"euro":"€","dollari":"$","sterline":"£"}.get(nb.lower(), nb if nb in CURRENCY else None)
            x = parse_number(body)
            if x and cur and not tail and (len(x[1]) == 2 and x[2] == "," or nb in CURRENCY):
                spoken = say_money(x, cur); tail = "".join(c for c in nt if c in END); skip.add(i + 1)
            elif body in CURRENCY and not tail and parse_number(nb):
                spoken = say_money(parse_number(nb), body); tail = "".join(c for c in nt if c in END); skip.add(i + 1)
            elif re.fullmatch(r"[IVXLC]+", body) and nb.lower() in ("secolo", "sec"):
                spoken = ordinal(roman(body))
        if spoken is None: spoken = core(body, prev, nxt)
        # "alle 1:00" -> "all'una"
        if spoken.split(" ")[0] == "una" and ":" in body and i and toks[i - 1].spoken.lower() in ("alle", "dalle", "delle", "le"):
            toks[i - 1].spoken = toks[i - 1].spoken[:-1] + "'"
        if spoken:
            if closed and not tail: tail = ","
            if len(tail) > 1: tail = "?" if "?" in tail else "…" if tail[-1] in "….," else tail[-1]
            t.spoken = spoken + tail
    # "l' 80": niente da fare, resta com'e'
    return toks

def roman(s):
    v = {"I":1,"V":5,"X":10,"L":50,"C":100}; t = 0
    for a, b in zip(s, s[1:] + " "): t += -v[a] if b != " " and v[a] < v[b] else v[a]
    return t

def spoken(text): return " ".join(t.spoken for t in normalize(text) if t.spoken)
