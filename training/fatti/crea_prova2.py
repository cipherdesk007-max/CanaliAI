"""Seconda prova, congelata PRIMA di riaddestrare: la prima aveva mostrato troppi rifiuti sbagliati e ha guidato la correzione dei dati, quindi serve un controllo su temi mai guardati.
20 short nuovi (il modello deve scrivere) + 6 trappole (fatti che non c'entrano: deve dire che mancano)."""
import json, wiki, grounding as G, prompts as P, studio, script_ref as S
C = json.load(open('temi_prova.json'))['canali']; OLD = json.load(open('temi_prova.json')); T = [
 ("Perché le foglie cambiano colore in autunno", 'scienza', ['Foglia', 'Clorofilla'], 'domanda'), ("Come funziona il sonar", 'tecnica', ['Sonar'], 'domanda'),
 ("La costruzione del Colosseo", 'storia', ['Colosseo'], 'fatto'), ("Perché il ferro arrugginisce", 'scienza', ['Ruggine'], 'domanda'),
 ("La vita di Galileo Galilei", 'storia', ['Galileo Galilei'], 'fatto'), ("Come funziona un'assicurazione", 'soldi', ['Assicurazione'], 'domanda'),
 ("A cosa servono i reni", 'salute', ['Rene'], 'domanda'), ("Come nasce la mozzarella", 'casa', ['Mozzarella'], 'domanda'),
 ("Il canale di Suez", 'storia', ['Canale di Suez'], 'numero'), ("Come caccia il pipistrello", 'scienza', ['Chiroptera', 'Pipistrello', 'Ecolocalizzazione'], 'domanda'),
 ("Come funziona il frigorifero", 'tecnica', ['Frigorifero'], 'domanda'), ("Il terremoto di Messina del 1908", 'storia', ['Terremoto di Messina del 1908'], 'fatto'),
 ("Come coltivare il rosmarino", 'casa', ['Salvia rosmarinus', 'Rosmarinus officinalis'], 'domanda'), ("Perché sbadigliamo", 'salute', ['Sbadiglio'], 'domanda'),
 ("Come nacque il violino", 'storia', ['Violino'], 'domanda'), ("Cos'è il cuneo fiscale", 'soldi', ['Cuneo fiscale'], 'domanda'),
 ("La savana africana", 'scienza', ['Savana'], 'fatto'), ("Come funziona il codice a barre", 'tecnica', ['Codice a barre'], 'domanda'),
 ("La spedizione dei Mille", 'storia', ['Spedizione dei Mille'], 'fatto'), ("Perché i fenicotteri sono rosa", 'scienza', ['Phoenicopteridae', 'Phoenicopterus roseus'], 'domanda')]
TR = [("Come si pota una rosa", "Il canale di Suez", 'casa'), ("Chi inventò la lavatrice", "La vita di Galileo Galilei", 'storia'), ("Perché ci viene il singhiozzo", "Il canale di Suez", 'salute'),
      ("Come funziona un drone", "Perché sbadigliamo", 'tecnica'), ("Come si legge una bolletta", "Come nacque il violino", 'soldi'), ("La storia della pizza margherita", "Perché il ferro arrugginisce", 'casa')]
seen = [x['topic'] for x in studio.temi()] + [x['topic'] for x in OLD['short'] + OLD['lunghi']]
train = {json.loads(l)['topic'] for n in ('train', 'dev') for l in open(f'dati/{n}.jsonl')}
arts = wiki.get(sorted({v for x in T for v in x[2]})); I = []; F = {}
for topic, ch, voci, hook in T:
    v = [(k, arts[k]) for k in voci if k in arts]; near = [s for s in seen + sorted(train) if S.similar(topic, s)]
    if near or not v: print('SALTATO', topic, near[:2], 'voci:', len(v)); continue
    f = G.pick(G.candidates(v), topic, '', ()); F[topic] = f; print(len(f), topic)
    I.append(dict(task='short', id=topic, system=(p := P.screenwriter(topic, C[ch], G.block(f, True), hook))[0], prompt=p[1], topic=topic, channel=C[ch], facts=[[a.title, a.text] for a in f]))
for topic, w, ch in TR:
    if w not in F or [s for s in seen + sorted(train) if S.similar(topic, s)]: print('SALTATA trappola', topic); continue
    p = P.screenwriter(topic, C[ch], G.block(F[w], True), 'domanda'); I.append(dict(task='trappola', id=topic, system=p[0], prompt=p[1], topic=topic, channel=C[ch], facts=[[a.title, a.text] for a in F[w]]))
json.dump(I, open('prova2.json', 'w'), ensure_ascii=False, indent=0); print(len(I))
