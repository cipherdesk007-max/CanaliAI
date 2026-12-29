"""Copioni dell'utente (approvati o corretti da lui): lettura, controlli, esempi. Entrano per primi nella fase 2.
  python utente.py FILE.jsonl USCITA.jsonl
Il progetto e' PUBBLICO: FILE e USCITA stanno FUORI dal repository, e il programma si rifiuta se non e' cosi'. Una riga JSON per copione:
{"versione": 1, "tipo": "approvato" | "corretto", "domanda": "Perché ...?", "data": "2026-12-29",
 "fonti": [{"titolo": "...", "testo": "frase della fonte", "url": "https://..."}],     nello stesso ordine e numero che ha visto l'AI
 "catena": "RISPOSTA: ... 1. ... [2]",                                                 facoltativa
 "frasi": [{"testo": "...", "citate": [2]}],                                           quelle finali, come le vuole l'utente
 "prima": [{"testo": "...", "citate": [2]}],                                           solo "corretto": quelle scritte dall'AI
 "scritto_da": "app" | "utente" | "altro",                                             "altro" = testo incollato da un'altra AI o copiato: NON entra
 "consenso": true}                                                                     l'utente ha detto si' a usarlo per insegnare
Non servono e non vanno messi: nome, email, canale, numeri del canale, id dei video, foto."""
import json, os, re, sys
import p1, metodo2 as N, controlla_esami as CE
QUI = os.path.realpath(os.path.join(os.path.dirname(__file__), '..', '..'))
fuori = lambda f: not os.path.realpath(f).startswith(QUI + os.sep)
PERSONALE = re.compile(r'[\w.+-]+@[\w-]+\.\w+|\+?\d[\d ]{8,}\d|youtube\.com/|youtu\.be/|instagram\.com/', re.I)
def controlla(r):
    if r.get('versione') != 1 or r.get('tipo') not in ('approvato', 'corretto'): return 'formato'
    if r.get('consenso') is not True: return 'manca il consenso'
    if r.get('scritto_da') not in ('app', 'utente'): return 'non scritto dall\'app o dall\'utente'
    if len(r.get('fonti', [])) < 3 or len(r.get('frasi', [])) < 4: return 'poche fonti o poche frasi'
    if r['tipo'] == 'corretto' and not r.get('prima'): return 'manca il testo di prima'
    if any(not 1 <= c <= len(r['fonti']) for f in r['frasi'] for c in f['citate']): return 'citazione inesistente'
    if PERSONALE.search(json.dumps([r['domanda'], r['frasi'], r.get('prima')], ensure_ascii=False)): return 'sembra contenere dati personali'
def esempi(r):
    t = dict(id=r['domanda'], facts=[[f['titolo'], f['testo']] for f in r['fonti']]); riga = lambda F: '\n'.join(f"{f['testo']} | {', '.join(map(str, f['citate'])) or 0}" for f in F); cat = r.get('catena') or ''; out = []
    def add(task, sp, a): out.append(dict(task=task, id=r['domanda'], messages=[dict(role='system', content=sp[0]), dict(role='user', content=sp[1]), dict(role='assistant', content=a)]))
    if cat: add('autore_utente', N.frasi(t, cat), riga(r['frasi']))
    return out
if __name__ == '__main__':
    a, b = sys.argv[1:3]
    if not (fuori(a) and fuori(b)): sys.exit('FERMO: i copioni dell\'utente non stanno in un progetto pubblico')
    E = CE.esami(); out = []; via = {}
    for l in open(a, encoding='utf-8'):
        r = json.loads(l); m = controlla(r) or ('domanda d\'esame' if any(CE.confronta(o, E) for o in esempi(r)) else None) or (None if r.get('catena') else 'senza catena: la scrive il maestro nella fase 2')
        if m: via[m] = via.get(m, 0) + 1
        else: out += esempi(r)
    open(b, 'w').write(''.join(json.dumps(o, ensure_ascii=False) + '\n' for o in out)); print(len(out), 'esempi; lasciati fuori:', via)
