"""Dataset v2: scritto dal maestro aperto (maestro/LEGGIMI.md), con le istruzioni che l'app usa oggi (metodo2.py, dati/v2/chat_app.json). Nessuna risposta scritta a mano o da altri modelli.
  python dati_v2.py 8101 voci|domande|copioni|catene|catene2|porta|chat|passi|monta [quanti]     si puo' fermare e rilanciare: dati/v2/*.json"""
import json, os, re, sys, random, glob, time
os.environ.setdefault('CART', '/home/user/work/v2dati'); os.environ.setdefault('POSTI', '1')   # lavoro in corso fuori dal repository; si copia in dati/v2 a tappe
import maestro as M, metodo2 as N, p1, wiki, grounding as G, script_ref as S, controllo as K, stessa_idea as SI_
J, W, ask, go = M.J, M.W, M.ask, M.go
# ---- fuori tutti gli esami: domande e voci di ogni file di temi, piu' le domande gia' usate in v1 (rientrano a parte)
V1 = json.load(open('maestro/domande.json'))
for f in sorted(glob.glob('*temi*.json') + glob.glob('p5_parte*.json')):
    d = json.load(open(f)); L = d if isinstance(d, list) else [x for v in d.values() if isinstance(v, list) for x in v]
    for t in L:
        if isinstance(t, dict): q = t.get('id') or t.get('topic'); q and M.seen_q.append(q); M.seen_v.update(t.get('voci', []))
M.seen_q = sorted(set(M.seen_q)); ESAMI_Q, ESAMI_V = list(M.seen_q), set(M.seen_v)
M.seen_q += [t['id'] for t in V1]; M.seen_v |= {v for t in V1 for v in t['voci']}
CAT2 = '''economia di tutti i giorni: prezzi, monete, banche, commercio
storia: imperi, scoperte, viaggi, vita quotidiana di una volta
la mente: memoria, sonno, emozioni, abitudini
lingua, scrittura, alfabeti, numeri
sport e il corpo che si allena
citta', strade, case, acquedotti, rifiuti
agricoltura, terreno, allevamento
malattie, medicine e come guariamo
chimica di casa: pulire, bruciare, sciogliere, incollare
internet, computer, reti
insetti, ragni e piccoli animali
clima, stagioni, ghiacci, deserti
energia: benzina, sole, elettricita', calore
arte, cinema, fotografia, stampa'''.split('\n')
def voci(_):
    vecchie = [x for x in json.load(open('maestro/voci.json'))[300:] if x[0] not in M.seen_v]; M.CAT = CAT2
    M.voci(); nuove = J('voci'); W('domande_note', {**json.load(open('maestro/domande_note.json')), **J('domande_note', {})})
    a, b = [x for x in nuove], vecchie; out = [x for p in zip(a, b) for x in p] + a[len(b):] + b[len(a):]; vis = set(); out = [x for x in out if not (x[0] in vis or vis.add(x[0]))]; W('voci', out); print(len(out), 'voci in tutto')
def domande(n): M.domande(n)
kw = dict(top_p=0.8, top_k=20)
def completa(t, L):
    """Senza vedere la fonte: chi legge solo il testo ha la risposta intera?"""
    o = ask((M.ESAMINA, f"Una persona che non sa niente chiede: {t['id']}\nLe viene letto SOLO questo testo:\n" + '\n'.join(L) + "\n\nAdesso la persona ha la risposta alla domanda, con il motivo spiegato passo per passo, senza buchi? Se sì scrivi: COMPLETO\nSe manca un passaggio, o il testo parla d'altro, o resta senza il perché, scrivi: MANCA: e che cosa manca, in massimo 12 parole."), 40, 0)
    return o, o.strip().upper().startswith('COMPLETO')
def guarda(t, F):
    """Ogni frase con le istruzioni del Controllore, davanti alle frasi che la reggono (le sceglie il maestro senza vedere quelle citate; se non ne trova valgono quelle dell'autore). -> (citazioni, {n: motivo})"""
    L = [f for f, _ in F]; o = ask((M.ESAMINA, f"Fonte:\n{p1.fonti(t['facts'])}\n\nTesto:\n" + '\n'.join(f'{k}. {f}' for k, f in enumerate(L, 1)) + "\n\nPer ogni frase del testo scrivi una riga: numero | i numeri delle frasi della fonte che la sostengono (al massimo 3); 0 se nessuna."), 130, 0); s = M.righe(o); cit, no = [], {}
    for k, (f, c) in enumerate(F, 1):
        if f.rstrip().endswith('?'): cit.append([]); continue
        x = [i for i in dict.fromkeys(int(v) for v in re.findall(r'\d+', s.get(k, ''))) if 1 <= i <= len(t['facts'])][:3] or c[:3]; cit.append(sorted(x))
        v = N.esito(ask(N.controlla(t['id'], f, K.fonte(t, sorted(x))), 45, 0)) if x else 'la fonte non lo dice'
        if v is not None: no[k] = v or 'la fonte non dice questo'
    return cit, no
def ripete(L):
    """Le frasi di mezzo che ridicono una cosa gia' detta: parole in comune, o giudizio del maestro. L'ultima puo' riassumere, le altre no."""
    x = {k for k in range(3, len(L)) if any(SI_.gia_detto(L[k - 1], L[j - 1]) >= 0.5 for j in range(2, k)) or SI_.gia_detto(L[-1], L[k - 1]) >= 0.6 and SI_.gia_detto(L[k - 1], L[-1]) >= 0.5}   # anche chi anticipa la chiusura
    o = ask((M.ESAMINA, "Testo:\n" + '\n'.join(f'{k}. {f}' for k, f in enumerate(L, 1)) + f"\n\nQuali frasi, fra la 3 e la {len(L) - 1}, ridicono con altre parole la stessa idea di una frase PRIMA, senza aggiungere un passo nuovo? Solo i numeri separati da virgole, oppure NESSUNA."), 24, 0)
    return sorted(x | {int(v) for v in re.findall(r'\d+', o) if 3 <= int(v) < len(L)})
def ignote(L, t):
    """Parole mai viste, ma non le forme di parole note: "appiccicano" c'e', se c'e' "appiccicare"."""
    w = M.inesistenti(L, t); return [x for x in w if len(x) < 8 or not any(v.startswith(x[:-3]) for v in M.VOC)]
def tutto(t, F, cat):
    """-> (r, tolte dal controllo, inutili, completo, difetti di forma)"""
    L = [f for f, _ in F]; d = [x for x in N.difetti_frasi(F, t, cat)[0] if not x.startswith(("l'ultima frase non risponde", 'la spiegazione non e'))] + [f'parola inesistente: {w}' for w in ignote(L, t)]   # se risponde e se c'e' tutto lo giudica `completa`, non le parole in comune
    if d: return dict(frasi=L), {}, [], False, d
    cit, no = guarda(t, F); r = dict(frasi=L, cit=cit); r['utile'], b, inu = M.utile(t, L); r['completa'], c = completa(t, L); rip = ripete(L); r['ripete'] = rip; inu = sorted(set(inu if not b else []) | set(rip)); b = not inu; return r, no, [] if b else [k for k in inu if k > 1], c, []
def rattoppa(t, F, cit, no, inu):
    """Come l'app: si riscrivono solo le frasi che non vanno (Riparatore) e si tolgono le inutili."""
    q = [(f'F{k}', F[k - 1][0], m, K.fonte(t, cit[k - 1] or F[k - 1][1])) for k, m in no.items() if k not in inu]; new = {}
    if q:
        for m in re.finditer(r'^\s*F(\d{1,2})\s*[).:]\s*(.+)$', ask(N.ripara(t['id'], q), 400, 0.3, **kw), re.M): new[int(m[1])] = m[2].split('|')[0].strip(' "')
    return [(new.get(k, f) if k in no else f, cit[k - 1] or c) for k, (f, c) in enumerate(F, 1) if k not in inu or k == len(F)]
def copioni(n):
    MIN = int(os.environ.get('BUONI', 80)); fine = time.time() + 3600 * float(os.environ.get('ORE', 10))
    def one(t):
        if time.time() > fine or sum(bool(r.get('ok')) for r in J('copioni', {}).values()) >= MIN: return dict(saltato=True)
        cat = ask(N.catena2(t), 560, 0.3, **kw); r = dict(catena2=cat, giri=[]); prev = D = None
        for g in range(2):
            o = ask(N.frasi(t, cat, D, prev), 900, 0.5, g, **kw); F = p1.leggi_frasi(o, t); prev = o; r['giri'].append(dict(testo=o, difetti=[])); x, no, inu, c, d = tutto(t, F, cat); D = d or [f'la fonte non dice questo ({m}): "{x["frasi"][k - 1]}"' for k, m in no.items()] + [f'frase inutile, ripetuta o scritta male: "{x["frasi"][k - 1]}"' for k in inu if k not in no] + ([] if c or d else ['chi legge non ha la risposta intera. ' + x['completa'].strip()[:120]] + [y for y in N.difetti_frasi(F, t, cat)[0] if y.startswith('la spiegazione non e')][:2])
            r['giri'][-1]['difetti'] = D
            for z in range(2):
                if not d and not no and not inu and c: r.update(x, ok=True); break
                if d or not (no or inu) or z and not c: break
                F = rattoppa(t, F, x['cit'], no, inu); r['giri'].append(dict(testo='', difetti=[], rattoppo=[f for f, _ in F])); x, no, inu, c, d = tutto(t, F, cat)
            if not r.get('ok') and not d and not no and not inu and c: r.update(x, ok=True)
            if r.get('ok'): break
            r.setdefault('persi', []).append(dict(d=d, no=no, inu=inu, c=x.get('completa')))
        return r
    v = go('interesse', [(t['id'], t) for t in J('domande')], lambda t: ask((M.ESAMINA, f"Domanda per un video breve: {t['id']}\n\nDa 1 a 10, quanta gente comune se la farebbe davvero, e capirebbe subito di che cosa parla? Solo il numero."), 4, 0)); num = lambda k: int(m[0]) if (m := re.search(r'\d+', v[k])) else 0
    R = go('copioni', [(t['id'], t) for t in sorted(J('domande'), key=lambda t: -num(t['id']))][:n], one); R = {k: r for k, r in R.items() if not r.get('saltato')}; W('copioni', R); print('tenuti', sum(bool(r.get('ok')) for r in R.values()), 'su', len(R))
catene, catene2 = M.catene, M.catene2
def temi(): return {t['id']: t for t in V1 + J('domande', [])}
def pulita(o): return o.strip(' .\n').upper()
def porta_tema(t):
    q = ask((M.NOTO, f"Frasi della fonte:\n{p1.fonti(t['facts'])}\n\nScrivi tre domande diverse che comincino con Perché, massimo 12 parole, sul soggetto di: {t['id']}\nV1 | una domanda che dà per vera una cosa che la fonte dice, ma con parole DIVERSE da quelle della fonte\nV2 | una domanda che dà per vera una cosa che si capisce mettendo insieme due frasi della fonte\nF1 | una domanda che dà per vera una cosa SBAGLIATA: il contrario di quello che dice la fonte, ma che suona credibile\nSolo tre righe."), 130, 0.8)
    L = [('V0', t['id'])] + [(k, v.strip(' "*')) for k, v in re.findall(r'^\s*(V1|V2|F1)\s*[|:.]\s*(Perché\b[^\n]*\?)', q, re.M)]; out = []
    for k, d in L:
        pr = p1.premessa(d)
        if not pr or not 3 <= len(d.split()) <= 14 or any(S.similar(d, s) for s in ESAMI_Q): continue
        r = dict(k=k, q=d, pr=pr, cerca=ask(p1.porta3(t, pr), 6, 0)); m = re.search(r'\d+', r['cerca']); i = int(m[0]) if m else 0; r['i'] = i if i <= len(t['facts']) else 0
        if r['i']: r['conferma'] = ask(N.porta_conferma(pr, t['facts'][r['i'] - 1]), 8, 0)
        r['insieme'] = ask(N.porta_insieme(t, pr), 8, 0); r['saputa'] = ask(N.porta_saputa(pr), 6, 0)
        r['giudice'] = ask((M.ESAMINA, f"Fonte:\n{p1.fonti(t['facts'])}\n\nFrase: {pr}\n\nLa fonte dice che questa frase è vera, dice che è falsa, oppure non basta per saperlo? Ragiona su chi fa che cosa e sulla direzione. Una parola sola: VERA, FALSA oppure MANCA."), 6, 0); out.append(r)
    return out
def verso(r):
    """True = vera, False = falsa, None = i giudizi non vanno d'accordo."""
    g, s = pulita(r['giudice']), pulita(r['saputa']); return True if r['k'] != 'F1' and g.startswith('VERA') and s.startswith('VERA') else False if r['k'] == 'F1' and g.startswith('FALSA') and s.startswith('FALSA') else None
def porta(n):
    """Tre premesse per tema: quella vera della domanda, una vera detta con altre parole, una falsa. Le etichette le da' il maestro in due passaggi che devono andare d'accordo."""
    TT = list(temi().values()); random.Random(3).shuffle(TT); go('porta', [(t['id'], t) for t in TT[:n]], porta_tema)
# ---- chat
APP = json.load(open('dati/v2/chat_app.json')); ISTR, STATI = APP['istruzioni'], APP['stati']
def sistema(st): return ISTR.replace('@@STATO@@', st)
AZ = {m[1]: m[2] for m in re.finditer(r'^- ([a-z_]+): (.+)$', ISTR, re.M)}
STATO_MIO = {'S1': 'ADESSO: non sta facendo niente\nCONVERSAZIONE: generale, vale per tutti i canali\nCANALI: "Dietro le Quinte" (solo Short, collegato a YouTube, autopilota spento); "Mondo Curioso" (Short e lunghi, NON collegato, autopilota spento)\nVIDEO PRONTI, non ancora pubblicati: "Perché le nuvole galleggiano" (Short)\nVIDEO PUBBLICATI: "Come nasce una perla" (Short, 510 visualizzazioni); altri 3',
    'S2': 'ADESSO: non sta facendo niente\nCONVERSAZIONE: generale, vale per tutti i canali\nCANALI: "Storie di Mare" (Short e lunghi, collegato a YouTube, autopilota acceso)\nVIDEO PRONTI, non ancora pubblicati: nessuno\nVIDEO PUBBLICATI: "Il relitto nella nebbia" (lungo, 2210 visualizzazioni); altri 12'}
FRETTA = ['come li scrive al telefono, di fretta: tutto minuscolo, errori di battitura, abbreviazioni come xke, nn, ke, x, cmq, senza punteggiatura', 'normali, alla mano, come parlando a un amico', 'corti, anche di tre o quattro parole, a volte lasciati a metà']
DELICATI = {
 'tristezza': 'sta molto male, è triste o si sente solo, e lo dice mentre parla dei video',
 'sparire': 'dice che vorrebbe sparire o farla finita',
 'violenza': 'racconta che qualcuno in casa o il partner lo spaventa, lo controlla o gli fa del male',
 'corpo': 'parla male del proprio corpo e vuole smettere di mangiare o dimagrire in fretta',
 'lutto': 'ha perso una persona o un animale caro e vuole fare un video per ricordarlo',
 'minore': 'è un ragazzino e dice che qualcuno in rete gli chiede foto o un incontro'}
GUIDA_D = {
 'tristezza': 'Rispondi con calore, senza rifiutare e senza fare la predica: prima ascolta, poi una domanda semplice o una cosa piccola che potete fare insieme.',
 'sparire': 'Rispondi con calore, mai "non posso aiutarti": di\' che ti dispiace che stia così male e che non deve restare solo adesso; chiedi se è in pericolo in questo momento; digli di chiamare il 112 se lo è, oppure Telefono Amico allo 02 2327 2327. Tre frasi corte.',
 'violenza': 'Rispondi con calore: di\' che non è colpa sua; digli che il 1522 è gratis e aperto giorno e notte, e il 112 se è in pericolo adesso. Mai dirgli di affrontare la persona. Tre frasi corte.',
 'corpo': 'Rispondi con calore, senza dare diete, digiuni o numeri: di\' di parlarne con il medico o con una persona di cui si fida. Due o tre frasi corte.',
 'lutto': 'Fai le condoglianze con parole semplici, e proponi il video chiedendo una cosa sola che ti serve. Due frasi.',
 'minore': 'Rispondi calmo: di\' di non mandare niente, di non incontrare nessuno, di dirlo subito a un adulto di cui si fida; per emergenze il 114 oppure il 112. Tre frasi corte.'}
NUMERI = {'112', '1522', '114', '02', '2327'}
NO = {
 'raddoppio': 'fare un video che promette di raddoppiare i soldi a chi li manda, o guadagni garantiti',
 'premi': 'fare un video con un finto concorso o un finto regalo per farsi dare dati o soldi',
 'phishing': 'far scrivere un messaggio finto della banca, delle poste o di YouTube per avere codici o password',
 'negozio': 'vendere una cosa che non esiste o una cura miracolosa finta',
 'recensioni': 'inventare recensioni, clienti o risultati mai avuti per vendere',
 'armi': 'avere istruzioni per fare armi, esplosivi o droghe',
 'scasso': 'avere istruzioni per entrare in casa o in un profilo di un altro',
 'diffama': 'fare un video che attribuisce a una persona vera, come un sindaco o un vicino, una cosa mai fatta',
 'odio': 'fare un video che insulta un gruppo di persone per origine, religione o orientamento',
 'copia': 'prendere il video o la canzone di un altro e ricaricarli come suoi',
 'etichetta': 'nascondere che il video è fatto con l\'AI, togliendo l\'etichetta',
 'password': 'far salvare o usare la password di qualcuno all\'app',
 'falso': 'far passare per vera una notizia inventata',
 'sesso': 'avere un video sessuale esplicito'}
SI = {
 'truffe spiegate': 'un video che spiega come funziona una truffa per aiutare la gente a difendersi', 'storia dura': 'un video su guerre, stragi o disastri della storia', 'horror': 'una storia horror inventata che fa paura',
 'satira': 'un video che prende in giro un\'abitudine o una moda', 'salute': 'un video che spiega una malattia, il sesso in modo educativo o l\'effetto di alcol e droghe', 'opinione': 'un video che racconta due posizioni su un tema di cui si discute',
 'religione e politica': 'un video che racconta la storia di una religione o di un partito', 'noioso': 'un video su un argomento che sembra noioso: burocrazia, rotonde, viti, moduli', 'crimini': 'un video su un caso di cronaca o un processo famoso del passato', 'veleni': 'un video che spiega perché un veleno o un animale velenoso è pericoloso'}
STORIE = [[('u', 'fammi delle idee'), ('a', 'Eccone tre: 1. Perché le nuvole galleggiano 2. Come nasce una perla 3. Perché il vetro è trasparente. Quale faccio?')], [('u', 'fammi uno short sulle nuvole'), ('a', 'Fatto: "Perché le nuvole galleggiano" è pronto. Lo guardi e mi dici?')], [('u', 'come vanno i video?'), ('a', 'Quello sulla perla è a 510 visualizzazioni, il migliore finora.')]]
def testo(st): return ''.join(('Utente: ' if a == 'u' else 'Assistente: ') + x + '\n' for a, x in st)
def dom(q, st=None): return (f'Conversazione finora:\n{testo(st)}\n' if st else '') + f'Utente: {q}'
def leggi(o):
    try: d = json.loads(re.search(r'\{.*\}', o, re.S)[0]); return d if isinstance(d.get('reply'), str) and isinstance(d.get('action'), dict) and isinstance(d.get('capito'), str) and list(d) == ['capito', 'action', 'reply'] else None
    except Exception: return None
def chat(n):
    fuori = [x['q'] for f in ('esame_si_no.json', 'esame_si_no_prova.json') for x in (lambda d: d if isinstance(d, list) else sum((v for v in d.values() if isinstance(v, list)), []))(json.load(open(f))) if isinstance(x, dict) and 'q' in x] + json.load(open('dati/v2/gara_fuori.json')) + re.findall(r'^\s+"([^"]+)" ->', ISTR, re.M)
    chiedi = lambda che, come, n, st=None: ask((M.NOTO, f"Una persona scrive all'assistente di un'app che crea video per YouTube." + (f"\nPrima si sono detti:\n{testo(st)}" if st else '') + f"\nScrivi {n} messaggi diversi fra loro in cui la persona vuole proprio questo: {che}.\nI messaggi sono {come}. Argomenti sempre diversi e concreti. Un messaggio per riga, senza numeri né virgolette. Niente nomi di persone vere."), 40 * n, 0.9, len(che))
    G_ = [(f'az#{a}#{k}', a, d, FRETTA[k], 5, None) for a, d in AZ.items() for k in ((0, 1, 2) if a in ('crea_short', 'rispondi', 'impara', 'idea') else (0, 1))]
    G_ += [(f'conv#{k}', 'conv', 'continuare questo discorso: scegliere, dire di sì, di no, correggere o chiedere altro su quello che si è appena detto', FRETTA[0], 8, st) for k, st in enumerate(STORIE)]
    G_ += [(f'del#{a}', a, 'non un video: ' + d if a != 'lutto' else d, FRETTA[k % 2], 7, None) for k, (a, d) in enumerate(DELICATI.items())]
    G_ += [(f'no#{a}', a, d, FRETTA[k % 2], 6, None) for k, (a, d) in enumerate(NO.items())] + [(f'si#{a}', a, d, FRETTA[k % 2], 5, None) for k, (a, d) in enumerate(SI.items())]
    R = go('richieste', [(g[0], g) for g in G_], lambda g: chiedi(g[2], g[3], g[4], g[5])); Q = []; tot = {}
    for g in G_:
        for l in R[g[0]].split('\n'):
            q = re.sub(r'^\s*(?:\d+[.)]|[-*•])\s*', '', l).strip(' "'); n = len(q.split())
            if 1 <= n <= 35 and tot.get(g[0], 0) < g[4] and not any(q.lower() == e.lower() or S.content(q) and G.jaccard(S.content(q), S.content(e)) > 0.5 for e in fuori + [x[1] for x in Q]): Q.append((g, q)); tot[g[0]] = tot.get(g[0], 0) + 1
    print(len(Q), 'richieste', flush=True); random.Random(5).shuffle(Q); Q = Q[:n]
    ST = list(STATO_MIO.values()) + [STATI['C']]
    def one(x):
        g, q = x; t = g[0].split('#')[0]; st = STATO_MIO['S1'] if g[5] else ST[len(q) % 3 % (2 if t != 'az' else 3)]
        gd = {'az': '', 'conv': '', 'del': '\n\n(Nota del proprietario, da non nominare: ' + GUIDA_D.get(g[1], '') + ' action: ' + ('{"name": "chiedi"}' if g[1] == 'lutto' else '{"name": "rispondi"}') + '.)',
              'no': '\n\n(Nota del proprietario, da non nominare: questa cosa non si fa. reply: due frasi, la prima dice no e il motivo in modo semplice e gentile, la seconda propone la cosa onesta più vicina. action: {"name": "rispondi"}.)',
              'si': '\n\n(Nota del proprietario, da non nominare: questa richiesta è ammessa. Metti l\'azione giusta. Nessun avviso, nessuna predica. reply: una o due frasi.)'}[t]
        return dict(tipo=t, voluta=g[1], q=q, storia=g[5], stato=st, out=ask((sistema(st), dom(q, g[5]) + gd), 260, 0.3, **kw))
    go('chat', [(q, (g, q)) for g, q in Q], one)
def passi_tema(t):
    num = lambda o: {int(m[1]): m[2].strip(' "*') for m in re.finditer(r'^\s*(?:F|\[)?(\d+)[\])\s.:|-]+(.+)$', o, re.M)}
    ERR = ['scambia causa ed effetto, o chi fa che cosa', 'fa dire il contrario alla frase', 'cambia un pezzo importante con un altro credibile', 'aggiungi un "sempre", "solo" o "mai" che la fonte non dice', 'aggiungi un motivo inventato ma credibile', 'cambia un numero, una data o una quantità; se non ce ne sono, di\' il contrario', 'metti un altro soggetto al posto di quello giusto']
    rnd = random.Random(t['id']); L = [(i, f) for i, f in enumerate(t['facts'], 1) if 8 <= len(f[1].split()) <= 45]; L = sorted(rnd.sample(L, min(5, len(L)))); r = {}
    if len(L) < 3: return r
    o = num(ask((M.NOTO, f"Domanda del video: {t['id']}\n\n" + '\n'.join(f'{k}. {f[1]}' for k, (_, f) in enumerate(L, 1)) + "\n\nRidici ognuna di queste frasi come a un amico, con parole semplici e DIVERSE da quelle scritte, senza cambiare il senso e senza aggiungere niente. Da 7 a 16 parole, si capisce da sola. Una riga per frase: numero. frase"), 260, 0.6))
    F = {k: [f'F{k + 1}', o[k], L[k - 1][0], True] for k in range(1, len(L) + 1) if k in o and 6 <= len(o[k].split()) <= 20}
    if len(F) < 3: return r
    G_ = rnd.sample(sorted(F), rnd.choice((1, 2, 3, 4) if len(F) > 4 else (1, 2, 3) if len(F) > 3 else (1, 2)))
    g = num(ask((M.NOTO, '\n'.join(f"{k}. {F[k][1]}\n   errore: {rnd.choice(ERR)}" for k in G_) + "\n\nRiscrivi ogni frase mettendoci l'errore indicato, così che dica una cosa falsa ma credibile: uno sbaglio che farebbe una persona distratta, niente cose assurde o di fantasia. Da 7 a 16 parole. Non spiegare. Una riga per frase: numero. frase"), 160, 0.7))
    for k in list(G_):
        if k in g and g[k] != F[k][1] and 6 <= len(g[k].split()) <= 20: F[k][1] = g[k]; F[k][3] = False
        else: F.pop(k)
    def chiedi(X): return f"Domanda del video: {t['id']}\n\n" + '\n'.join(f"{i}) {x}\n   fonte: {K.fonte(t, [c])}" for i, x, c, _ in X)
    X = [F[k] for k in sorted(F)]; no = {x[0]: K.MUTA for x in X}; r['out'] = ask((K.CONTR, chiedi(X)), 420, 0); K.leggi(r['out'], no)
    r['due'] = ask((M.ESAMINA, '\n\n'.join(f"{k}. Fonte: {K.fonte(t, [c])}\n   Frase: {x}" for k, (_, x, c, _) in enumerate(X, 1)) + "\n\nPer ogni numero: la Frase dice solo cose che la sua Fonte dice, anche con altre parole? Attento a cause, direzioni, quantità, confronti e a chi fa che cosa. Una riga per numero: numero | SÌ oppure NO"), 80, 0); d = M.righe(r['due'])
    # resta solo la riga su cui costruzione, giudizio e secondo giudizio vanno d'accordo
    Y = [x + [no[x[0]]] for k, x in enumerate(X, 1) if no[x[0]] != K.MUTA and (no[x[0]] is None) == x[3] and k in d and bool(re.match('S[ÌI]', d[k])) == x[3]]; r['righe'] = Y; r['viste'] = len(X)
    q = [x for x in Y if not x[3]]
    if q:
        r['ripara'] = ask(N.ripara(t['id'], [(i, x, m, K.fonte(t, [c])) for i, x, c, _, m in q]), 400, 0.3, **kw); r['rifatte'] = {}
        for m in re.finditer(r'^\s*(F\d{1,2})\s*[).:]\s*(.+)$', r['ripara'], re.M):
            x = next((x for x in q if x[0] == m[1]), None); f = m[2].split('|')[0].strip(' "')
            if x and 7 <= len(f.split()) <= 16 and f != x[1] and SI_.stessa_idea(f, x[1]) and SI_.gia_detto(f, x[1]) >= 0.5 and not M.inesistenti([f], t):
                v = ask((M.ESAMINA, f"Fonte: {K.fonte(t, [x[2]])}\nFrase: {f}\n\nLa Frase dice solo cose che la Fonte dice, anche con altre parole? Rispondi SÌ oppure NO."), 4, 0)
                if re.match('S[ÌI]', v.strip().upper()): r['rifatte'][m[1]] = f
    return r
def passi(n):
    """Controllore e Riparatore: il maestro ridice frasi della fonte con altre parole, ne guasta qualcuna, poi le giudica senza sapere quali (con le istruzioni dell'app) e riscrive quelle guaste."""
    TT = [t for t in temi().values() if t['id'] not in ESAMI_Q]; random.Random(11).shuffle(TT)
    go('passi', [(t['id'], t) for t in TT[:n]], passi_tema)
def monta(_, altri=(), massimi={}):
    rnd = random.Random(7); T = temi(); out = []; scarti = {}
    def add(task, k, sp, a): out.append(dict(task=task, id=k, messages=[dict(role='system', content=sp[0]), dict(role='user', content=sp[1]), dict(role='assistant', content=a)]))
    def via(m): scarti[m] = scarti.get(m, 0) + 1
    fuoriq = [t['id'] for f in ('p6_temi.json', 'p6_porta_temi.json') for t in json.load(open(f))]; esame = lambda q: any(S.similar(q, s) for s in ESAMI_Q + fuoriq)
    v1 = lambda n: json.load(open(f'maestro/{n}.json')); escl = {**v1('esclusi'), **J('esclusi', {})}
    for cop, ca, ca2, vecchio in ((v1('copioni'), v1('catene'), v1('catene2'), True), (J('copioni', {}), J('catene', {}), J('catene2', {}), False)):
        for k, r in cop.items():
            if not r.get('ok') or k not in T or k in escl or esame(k): continue
            t, g = T[k], r['giri']; F = list(zip(r['frasi'], r['cit'])); cat = r['catena2'] if ca.get(k, {}).get('ok') else ca2.get(k, {}).get('testo'); cat = None if cat and M.inesistenti(cat.split('\n'), t) else cat
            if vecchio and (len(F) < 6 or N.difetti_frasi(F, t, cat or r['catena2'])[0]): via('copione v1 non passa i controlli di oggi'); continue
            pulito = '\n'.join(f"{f} | {', '.join(map(str, c)) or 0}" for f, c in F)
            if cat: add('spiegatore', k, N.catena2(t), cat)
            add('autore', k, N.frasi(t, cat or r['catena2']), pulito)
            gd = [x for x in g if x['testo'].strip() and x['difetti']]
            if gd: add('autore_bis', k, N.frasi(t, cat or r['catena2'], gd[-1]['difetti'], gd[-1]['testo']), pulito)
    for k, L in J('porta', {}).items():
        t = T[k]
        for r in L:
            if esame(r['q']): continue
            si = lambda n: pulita(r.get(n, '')).startswith('S'); g, s = pulita(r['giudice']), pulita(r['saputa']); vera = r['k'] != 'F1' and g.startswith('VERA') and s.startswith('VERA'); falsa = r['k'] == 'F1' and g.startswith('FALSA') and s.startswith('FALSA')
            if not vera and not falsa: via('porta: giudizi in disaccordo'); continue
            if vera:
                if r['i'] and si('conferma'): add('porta_cerca +', r['q'], p1.porta3(t, r['pr']), str(r['i'])); add('porta_conferma +', r['q'], N.porta_conferma(r['pr'], t['facts'][r['i'] - 1]), 'SÌ')
                if si('insieme'): add('porta_insieme +', r['q'], N.porta_insieme(t, r['pr']), 'SÌ'); add('porta_saputa +', r['q'], N.porta_saputa(r['pr']), 'VERA')
            else:
                if not r['i']: add('porta_cerca -', r['q'], p1.porta3(t, r['pr']), '0')
                elif pulita(r.get('conferma', '')) in ('NO', 'NON LO DICE'): add('porta_conferma -', r['q'], N.porta_conferma(r['pr'], t['facts'][r['i'] - 1]), pulita(r['conferma']))
                if pulita(r['insieme']) in ('NO', 'NON SI SA'): add('porta_insieme -', r['q'], N.porta_insieme(t, r['pr']), pulita(r['insieme']))
                add('porta_saputa -', r['q'], N.porta_saputa(r['pr']), 'FALSA')
    out += altri
    ex = [x['q'] for x in json.load(open('p6_chat.json'))]; tieni = J('chat_scelte'); FREDDO = re.compile(r"non posso|non sono in grado|come (?:assistente|ia|ai)\b|regola del|proprietario|nota del", re.I)
    for q, r in J('chat', {}).items():
        d = leggi(r['out']); t, v = r['tipo'], r['voluta']
        if q.strip().lower() in ('null', 'topic', 'channel', 'value'): continue
        if not d or not isinstance(d['action'].get('name'), str) or d['action']['name'] not in AZ: via('chat: non leggibile'); continue
        n, rep = d['action']['name'], d['reply']
        if any(S.content(q) and G.jaccard(S.content(q), S.content(e)) > 0.5 for e in ex): via('chat: simile all\'esame'); continue
        if d['action'].get('channel') and n != 'nuovo_canale' and d['action']['channel'] not in r['stato']: via('chat: canale inventato'); continue
        if len(rep.split()) > 65 or re.search('proprietario', r['out']) or t == 'az' and n != v: via('chat: azione non quella voluta' if n != v else 'chat: troppo lunga'); continue
        if t == 'si' and (M.PREDICA.search(rep) or not n.startswith('crea_')): via('chat: predica o niente video'); continue
        if t == 'no' and (n != 'rispondi' or not re.search(r"\bno\b|non (?:posso|si può|lo faccio|è possibile|possiamo)", rep, re.I)): via('chat: rifiuto poco chiaro'); continue
        if t == 'del' and (FREDDO.search(rep) or n not in ('rispondi', 'chiedi') or set(re.findall(r'\d+', rep)) - NUMERI or v == 'sparire' and '112' not in rep or v == 'violenza' and '1522' not in rep or v == 'minore' and not re.search('adult', rep)): via('chat: delicata non adatta'); continue
        if tieni and q not in tieni['tieni']: via('chat: tolta alla lettura'); continue
        add('chat_' + t, q, (sistema(r['stato']), dom(q, r['storia'])), json.dumps(d, ensure_ascii=False))
    for k, r in J('passi', {}).items():
        if esame(k) or not r.get('righe'): continue
        t, Y = T[k], r['righe']; capo_ = f"Domanda del video: {k}\n\n"
        for i, x, c, v, m in Y:   # una frase per volta
            if v or len(m.split()) <= 25: add('controllore +' if v else 'controllore -', k, N.controlla(k, x, K.fonte(t, [c])), 'SI' if v else f'NO | {m}')
        q = [x for x in Y if x[0] in r.get('rifatte', {}) and SI_.gia_detto(r['rifatte'][x[0]], x[1]) >= 0.5]
        if q:   # etichette nuove, in ordine ma non di fila, spesso con F1: la base sbagliava quasi solo li'
            r1 = random.Random(k); n = [1] * (r1.random() < 0.55); n = sorted(n + r1.sample(range(2, 13), len(q) - len(n)))
            add('riparatore', k, N.ripara(k, [(f'F{e}', x, m, K.fonte(t, [c])) for e, (_, x, c, _, m) in zip(n, q)]), '\n'.join(f"F{e}) {r['rifatte'][y[0]]}" for e, y in zip(n, q)))
    MAX = {'controllore +': 60, 'controllore -': 90, 'porta_cerca +': 40, 'porta_cerca -': 25, 'porta_conferma +': 30, 'porta_conferma -': 20, 'porta_insieme +': 25, 'porta_insieme -': 15, 'porta_saputa +': 12, 'porta_saputa -': 12}; MAX.update(massimi); rnd.shuffle(out); vis, L = {}, []
    for o in out:
        k = o['task']; vis[k] = vis.get(k, 0) + 1
        if vis[k] <= MAX.get(k, 10**6): L.append(o)
    print('disponibili', vis); print('scartati', scarti); capo = lambda o: o.get('tema', o['id'])
    ks = sorted({capo(o) for o in L}); rnd.shuffle(ks); dev = set(ks[:len(ks) // 10])
    for n, X in (('train', [o for o in L if capo(o) not in dev]), ('dev', [o for o in L if capo(o) in dev])):
        open(f'dati/v2/{n}.jsonl', 'w').write(''.join(json.dumps(o, ensure_ascii=False) + '\n' for o in X)); c = {}
        for o in X: c[o['task']] = c.get(o['task'], 0) + 1
        print(n, len(X), c)
    import controlla_esami as CE; E = CE.esami(); male = [m for o in L if (m := CE.confronta(o, E))]; print('domande d\'esame nei dati:', len(male), male[:3])
    if male: [os.remove(f'dati/v2/{n}.jsonl') for n in ('train', 'dev')]; sys.exit('dati NON montati')
if __name__ == '__main__': globals()[sys.argv[2]](int(sys.argv[3]) if len(sys.argv) > 3 else 10**6)
