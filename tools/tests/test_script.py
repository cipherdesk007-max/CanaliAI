"""Prove del parser del copione con risposte rotte (come quelle vere di un modello da 2B). python3 test_script.py"""
import json, sys
from script_ref import *
L = ["Perche' il mare e' salato, ma i fiumi no?", "La pioggia scioglie i sali delle rocce.", "I fiumi li portano al mare da milioni di anni.",
     "L'acqua evapora, il sale resta.", "Segui il canale per altri segreti del mare."]
good = json.dumps({"youtubeTitle": "Perche' il mare e' salato", "description": "Il sale arriva dalle rocce. #mare", "tags": ["mare", "sale"], "lines": L}, ensure_ascii=False)
cases = {
 'json giusto': good,
 'markdown': "Ecco il copione:\n```json\n" + good + "\n```\nSpero ti piaccia!",
 'think': "<think>vediamo {\"a\": 1}</think>\n" + good,
 'senza tags e descrizione': json.dumps({"youtubeTitle": "Il mare salato", "lines": L}),
 'tags come testo': good.replace('["mare", "sale"]', '"mare, sale"'),
 'chiavi italiane': json.dumps({"titolo": "Il mare salato", "descrizione": "x", "frasi": L}),
 'chiave Title': json.dumps({"title": "Il mare salato", "Lines": L}),
 'troncato in una frase': good[:good.index('Segui') + 9],
 'troncato dopo una virgola': good[:good.index('"Segui')],
 'virgola finale': good.replace('mare."]', 'mare.",]').replace(']}', '],}'),
 'manca ]': good.replace('mare."]}', 'mare."}'),
 'mancano ]}': good.replace('mare."]}', 'mare."'),
 'manca ] dei tag': good.replace('"sale"],', '"sale",'),
 'virgolette interne': good.replace('il sale resta.', 'il "sale marino", dicono, resta.'),
 'virgolette interne a fine frase': good.replace('il sale resta.', 'resta il \\"sale\\"').replace('\\"sale\\"', '"sale"'),
 'virgolette curve': good.replace('"', '”').replace('{”', '{“').replace('[”', '[“'),
 'a capo nelle stringhe': good.replace('scioglie i sali', 'scioglie\ni sali'),
 'virgole mancanti': good.replace('", "', '"\n"'),
 'righe come oggetti': json.dumps({"youtubeTitle": "Mare", "lines": [{"scene": i, "text": l} for i, l in enumerate(L)]}),
 'righe numerate in oggetto': json.dumps({"title": "Mare", "lines": {str(i + 1): l for i, l in enumerate(L)}}),
 'righe line1..5': json.dumps({"title": "Mare", **{f"line{i+1}": l for i, l in enumerate(L)}}),
 'testo unico': json.dumps({"title": "Mare", "script": ' '.join(L)}),
 'array nudo': json.dumps(L),
 'array con un oggetto': '[' + good + ']',
 'array di oggetti con testo': json.dumps([{'scena': i, 'text': l} for i, l in enumerate(L)]),
 'annidato': '{"script": ' + good + '}',
 'chiavi senza virgolette': '{youtubeTitle: "Mare salato", tags: ["a"], lines: ' + json.dumps(L) + '}',
 'numerate nel JSON': json.dumps({"youtubeTitle": "Mare", "lines": [f"{i+1}. {l}" for i, l in enumerate(L)]}),
 'etichette nel JSON': json.dumps({"youtubeTitle": "Mare", "lines": ["Gancio: " + L[0], "Scena 2: " + L[1]] + L[2:]}),
 'righe semplici': "TITOLO: Perche' il mare e' salato\n" + '\n'.join(f"{i+1}. {l}" for i, l in enumerate(L)),
 'righe markdown': "**Titolo:** Il mare\n\n" + '\n'.join(f"**{i+1}.** {l}" for i, l in enumerate(L)),
 'elenco puntato': '\n'.join(f"- {l}" for l in L),
 'paragrafi': "Ecco il testo:\n\n" + '\n\n'.join(L),
 'frase per riga con emoji': '\n'.join(f"{i+1}) 🌊 {l} #mare" for i, l in enumerate(L)),
 'paragrafo unico': ' '.join(L),
 'doppioni': json.dumps({"lines": L[:4] + L[1:4] + L[4:]}),
 'virgoletta di chiusura dimenticata': good.replace('rocce.", "I fiumi', 'rocce., "I fiumi'),
 'frasi in piu': json.dumps({"lines": L[:4] + ["Il Mar Morto e' dieci volte piu' salato.", "Per questo ci galleggi.", "Un litro contiene trentacinque grammi di sale.", "In totale basterebbe a coprire i continenti."] + L[4:]}),
}
bad = {
 'vuoto': '', 'rifiuto': "Mi dispiace, non posso aiutarti.", 'json vuoto': '{}', 'frasi vuote': '{"youtubeTitle":"x","lines":["","",""]}',
 'una frase': json.dumps({"lines": ["Il mare e' salato."]}), 'segnaposto': json.dumps({"lines": ["...", "frase 1", "frase 2", "frase 3", "<testo>"]}),
 'cinese': json.dumps({"lines": ["海水为什么是咸的呢", "因为岩石里的盐", "河流把盐带到海里", "水蒸发了盐留下", "关注频道"]}, ensure_ascii=False),
 'copione predefinito': json.dumps({"lines": ["Programmazione e AI: pronto a scoprirlo?"] + TEMPLATE[:4]}),
 'solo parentesi': '[[[[[[[[[[[[[[[[[[[[[[[[[[[', 'spazzatura': '}{][",":,"{', 'solo metadati': '{"youtubeTitle": "Mare", "description": "Il mare e\' salato. Lo spieghiamo bene. Con esempi. Tanti.", "tags": ["a","b"]',
}
if __name__ != '__main__': sys.exit = lambda *_: None
err = 0
def check(c, name, info=''):
    global err
    if not c: err += 1; print('KO', name, info)
for n, t in cases.items():
    r = script(t); ln = r['lines'] if r else []
    need = 4
    check(len(ln) >= need and "mare" in ' '.join(ln).lower(), n, r)
    check(all(l[-1] in '.!?…' and not l[0].isdigit() and '"' not in l[:1] for l in ln), n + ' (pulizia)', ln)
    if not n.startswith(('troncato', 'frasi in piu', 'virgolette interne')): check(ln == L, n + ' (identico)', ln)
for n, t in bad.items():
    r = script(t); check(not r or len(r['lines']) < 4, 'da rifiutare: ' + n, r)
# troncare in OGNI punto non deve mai bloccare ne' dare frasi a meta'
for i in range(len(good)):
    r = script(good[:i])
    for l in (r['lines'] if r else []): check(l in L, f'troncato a {i}', l)
# rumore casuale: nessun crash
import random
rnd = random.Random(1)
for _ in range(4000):
    g = list(good)
    for _ in range(rnd.randint(1, 8)): g[rnd.randrange(len(g))] = rnd.choice(['"', ',', '{', ']', '}', '[', '', '\n', ':', '\\', '”'])
    script(''.join(g)); chapters(''.join(g))
# titoli
T = [("ECCOCI IN FUORI", "Ecco la cosa che quasi nessuno conosce.", None), ("CAMBIA LA MATERIA", "Guardala da vicino: cambia tutto.", None),
     ("Ossidi di ferro", "Il pianeta e' ricoperto da ossidi di ferro.", "Ossidi di ferro"), ("243 giorni", "Venere impiega 243 giorni terrestri.", "243 giorni"),
     ("500 giorni", "Venere impiega 243 giorni terrestri.", None), ("", "Il mare e' salato.", ""), ("Riflessione", "Questi composti riflettono la luce rossa.", "Riflessione")]
for raw, line, want in T:
    got = screen_title(raw, line)
    if want is not None: check(got == want, f'titolo {raw!r}', got)
    else: check(got != raw[:1] + raw[1:] and (not got or all_from(got, line)), f'titolo {raw!r}', got)
    print(f'  {raw!r} + {line!r} -> {got!r}')
for l in L + ["Il cervello consuma un quinto della tua energia.", "ChatGPT indovina la parola successiva, una alla volta.", "Una rete neurale impara dagli errori.", "Il Sole sorge a ovest.", "Tre miliardi di parametri decidono la risposta."]:
    print('  frase chiave:', key_phrase(l), '<-', l)
check(yt_title("Il gatto volante", L, "Perche' il mare e' salato") == "Perche' il mare e' salato", 'titolo youtube')
check(yt_title("Eccoci qui", L, "Mare") == "Perche' il mare e' salato, ma i fiumi no?", 'titolo dal gancio', yt_title("Eccoci qui", L, "Mare"))
check(len(yt_title("mare " * 40, L, "Mare")) <= 70, 'titolo lungo')
# gancio
HOOKS_WHOLE = ["Se bevi acqua di mare, il tuo corpo perde piu' liquidi di quelli che riceve.", "Quando il Sole si spegnera', la Terra restera' al buio per sempre e gelera'.",
               "Hai mai visto un polpo cambiare colore, forma e pelle in meno di un secondo netto?", "Bene comune e proprieta' privata: chi decide davvero?",
               "Il mare e' salato da miliardi di anni, e il motivo e' nascosto nelle rocce che la pioggia scioglie ogni giorno."]
INVITES = [("Iscriviti al canale per scoprire altri segreti del mare ogni settimana.", "Iscriviti al canale."), ("Segui il canale per scoprire ogni giorno un nuovo segreto del corpo umano!", "Segui il canale!"),
           ("Iscriviti per scoprire tutti gli altri segreti nascosti del mare profondo.", "Iscriviti al canale."), ("Se ti e' piaciuto, iscriviti al canale e attiva la campanella per i prossimi video.", "Se ti e' piaciuto, iscriviti al canale."),
           ("Suscríbete al canal para descubrir muchos más secretos del mar cada día.", "Suscríbete al canal."), ("Abonne-toi à la chaîne pour découvrir d'autres secrets de la mer chaque semaine.", "Abonne-toi à la chaîne."),
           ("Subscribe to the channel for more secrets of the deep ocean every week.", "Subscribe to the channel."), ("Abonniere den Kanal, um jede Woche neue Geheimnisse des Meeres zu entdecken.", "Abonniere den Kanal."),
           ("Iscriviti al canale e attiva la campanella per non perderti nulla. Il sale resta nel mare.", "Iscriviti al canale. Il sale resta nel mare.")] + [(x, x) for x in [
           "Se segui questa regola ogni giorno, dopo una settimana dormirai molto meglio.", "Things like this happen every day in the deep ocean, far away from any light.",
           "Il sale resta nel mare, e i pesci ci vivono bene seguendo un equilibrio delicato che dura da milioni di anni.", "Il seguito della storia lo conosci: il mare continua a salire ogni anno, senza fermarsi mai.",
           "Segui il canale per altri segreti."]]
G = [("Ciao a tutti, oggi vediamo perché il mare è salato", "Perché il mare è salato"), ("In questo video ti spiego perché dormiamo", "Perché dormiamo"),
     ("Allora, il mare è salato da sempre.", "Il mare è salato da sempre."), ("Oggi il mare è più caldo di ieri.", "Oggi il mare è più caldo di ieri."), ("Benvenuti sul canale! Il ghiaccio galleggia.", "Il ghiaccio galleggia.")]
for a, b in G: check(strip_fillers(a) == b, 'riempitivi', strip_fillers(a))
check(strip_fillers("Bene, il mare e' salato.") == "Il mare e' salato.", 'riempitivo con virgola')
# mai tagliato a una virgola: meta' frase non dice niente (resta intera e si segnala)
for l in HOOKS_WHOLE:
    check(shorten_hook(strip_fillers(l)) == l, 'gancio tagliato a meta\'', shorten_hook(strip_fillers(l)))
    if len(l.split()) > 12: check('gancio troppo lungo' in hook_problems([l], l), 'gancio lungo non segnalato', l)
check(shorten_hook("Il mare e' salato da sempre. Il motivo e' nascosto nelle rocce che la pioggia scioglie ogni giorno, piano piano") == "Il mare e' salato da sempre.", 'gancio con due frasi')
c = shorten_cta("Ecco perche' il ghiaccio galleggia. Iscriviti al canale e attiva la campanella per non perderti nulla")
check(c == "Ecco perche' il ghiaccio galleggia. Iscriviti al canale.", 'invito', c)
for a, b in INVITES: check(shorten_cta(a) == b, 'invito', shorten_cta(a))
# argomento: un testo che parla d'altro blocca, anche se il titolo e' quello giusto; lingue diverse non si confrontano
CATS = ["Il gatto dorme sedici ore ogni giorno.", "Le sue zampe hanno cuscinetti morbidi per camminare in silenzio.", "I baffi misurano i passaggi stretti nel buio.", "Segui il canale per altre curiosita' sui felini."]
check(off_topic(CATS, "Il gatto dorme molto", "Perche' il mare e' salato"), 'fuori tema')
check(off_topic(CATS, "Perche' il mare e' salato", "Perche' il mare e' salato"), 'fuori tema con titolo giusto')
check(not off_topic(L, "Il mare", "Perche' il mare e' salato"), 'in tema')
check(not off_topic(["The sea is full of salt.", "It comes from the rocks."], "Why the sea is salty", "Perche' il mare e' salato"), 'altra lingua')
check(not off_topic(CATS, "Il gatto", "5G"), 'argomento senza parole da confrontare')
for l in L + [c, "Iscriviti", "Iscriviti al canale e attiva la campanella per non perderti nulla"]: check(shorten_cta(l).strip(), 'invito vuoto')
# scaletta
O = ["Una parola alla volta", "Il gioco delle probabilita'", "Come si allena", "Perche' a volte sbaglia"]
for n, t in {'json': json.dumps({"youtubeTitle": "Come scrive", "chapters": O}), 'troncata': json.dumps({"youtubeTitle": "x", "chapters": O})[:-6], 'oggetti': json.dumps({"chapters": [{"title": o, "durata": "1 min"} for o in O]}),
             'righe': "TITOLO: Come scrive\n" + '\n'.join(f"{i+1}. {o}" for i, o in enumerate(O)), 'Capitolo n': '\n'.join(f"Capitolo {i+1}: {o}" for i, o in enumerate(O))}.items():
    r = chapters(t); check(len(r['chapters']) >= 3 and r['chapters'][0] == O[0], 'scaletta ' + n, r)
check(len(chapters("Non posso")['chapters']) < 3, 'scaletta vuota')
# argomenti
for t in ['{"topics": ["Perche\' il mare e\' salato", "Il ghiaccio galleggia sempre"]}', '["Perche\' il mare e\' salato", "Il ghiaccio galleggia sempre"', "1. Perche' il mare e' salato\n2. Il ghiaccio galleggia sempre"]:
    check(topics(t) == ["Perche' il mare e' salato", "Il ghiaccio galleggia sempre"], 'argomenti', topics(t))
# accettazione: esempi ricopiati e copioni vuoti non passano mai
topic = "Perche' il mare e' salato"
check(accept(script(good), topic) is not None and accept(script(good), topic)[1] == ['testo troppo corto (39 parole)'], 'accetta', accept(script(good), topic))
check(accept(script(json.dumps({"youtubeTitle": "x", "lines": EXAMPLE[:6]})), "Come funziona la fotosintesi") is None, 'esempio ricopiato')
for n, t in bad.items(): check(accept(script(t), topic) is None, 'accettato per sbaglio: ' + n)
m = accept(script('\n'.join(L)), topic)[0]
check(m['tags'] and m['description'] and m['title'], 'dati mancanti ricavati', m)
# copie vere del modello da 2B (dalle prove del 25/12): cambia qualche parola ma parla dell'esempio, non dell'argomento
COPIE = [("Cos'è l'inflazione", {"youtubeTitle": "Perché il mare è salato ma i fiumi no", "lines": ["Perché il mare è salato mentre i fiumi sono dolci?", "La risposta sta nell'acqua che entra nel mondo marino.", "L'inflazione è un po' come il sale.", "I prezzi salgono piano ogni anno.", "Segui il canale per altri segreti."]}),
         ("Come nasce un arcobaleno", {"youtubeTitle": "Come nascono gli arcobaleni", "lines": ["Perche' il mare e' salato, ma i fiumi no?", "Il sole passa sopra le nuvole, creando le prime gocce.", "Tra queste goccioline, la luce si divide in colori.", "Come nasce il vero arcobaleno? Esplora il canale.", "Segui il canale per altri segreti del mondo naturale."]}),
         ("Cos'è il debito pubblico", {"youtubeTitle": "Il debito", "lines": EXAMPLE[8:14] + ["Il debito pubblico è quanto lo Stato deve a chi gli presta soldi.", "Si tratta di titoli di Stato."]})]
for to, d in COPIE: check(accept(script(json.dumps(d)), to) is None, 'copia accettata: ' + to)
check(not copies_example(L, "Perche' il mare e' salato", topic), "l'argomento dell'esempio si puo' trattare")
check(not copies_example(EXAMPLE[8:10], "", "Come funziona ChatGPT"), "ChatGPT si puo' trattare")
check(not copies_example(["Marte e' rosso per la ruggine.", "Un giorno dura 24 ore e 37 minuti.", "Segui il canale per altri segreti del sistema solare."], "Marte", "Perche' Marte e' rosso"), 'una frase simile non basta')
# risposte VERE di Qwen3.5-2B (base e addestrato): buone, o rifiutate con ragione
import os
real = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'fixtures/risposte_vere.json')))
refused = [r['topic'] for r in real if accept(script(r['out']), r['topic']) is None]
check(sorted(refused) == ["Come fa il telefono a sapere dove sei senza internet", "Perche' Marte e' rosso", "Perche' le stelle brillano a intermittenza"], 'risposte vere rifiutate', refused)
for r in real:
    a = accept(script(r['out']), r['topic'])
    if a: check(not echoes(a[0]['lines']) and 'Venere' not in a[0]['description'], 'esempio nel copione vero', a[0])
print('errori:', err, '| casi buoni', len(cases), '| da rifiutare', len(bad), '| troncamenti', len(good), '| rumore 4000 | risposte vere', len(real))
sys.exit(1 if err else 0)
