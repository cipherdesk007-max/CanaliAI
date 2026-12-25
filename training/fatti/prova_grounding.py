"""Prove del controllo dei fatti (numeri, nomi, citazioni, accenti). Gli stessi casi valgono per Grounding.swift (casi_grounding.json)."""
import json, sys
import grounding as G
F = [G.Fact('Polpo', "Il polpo ha tre cuori e otto braccia; vive in media da 1 a 2 anni.", (0, 0)), G.Fact('Polpo', "Nel XIX secolo Aristotele Rossi descrisse 1.500 esemplari nel golfo di Napoli.", (0, 1)), G.Fact('Polpo', "Pesa circa 2,8 kg e tra il 1840 e il 1850 ne furono pescati 5 milioni.", (0, 2))]
CASI = [("Il polpo ha tre cuori.", []), ("Il polpo ha 9 cuori.", ['numero 9']), ("Ha otto braccia.", []), ("Vive fino a venti anni.", ['numero 20']), ("Lo descrisse Aristotele Rossi nell'Ottocento.", []),
        ("Lo descrisse Charles Darwin nell'Ottocento.", ['nome Charles', 'nome Darwin']), ("Ne contò 1500 a Napoli.", []), ("Ne contò 1500 a Genova.", ['nome Genova']), ("Pesa quasi 3 chili.", []), ("Nel Settecento era raro.", ['numero 18° secolo']),
        ("Ne pescarono cinque milioni.", []), ("Ne pescarono 5 miliardi.", ['numero 5e+09']), ("Sei pronto per il polpo?", []), ("La NASA studia il polpo.", ['nome NASA']), ("Ha 8 braccia.", []), ("Ne pescarono 1500.", ['numero 1500 preso da un altro fatto'])]
err = 0
def check(a, b, what):
    global err
    if a != b: err += 1; print('KO', what, a, b)
for l, want in CASI: check([p for p in G.verify(l, F, 'Il polpo') if not p.startswith('non si')], want, l)
t, c = G.split_citations('{"lines": ["Perché ha tre cuori?", "Il polpo ha tre cuori. [1]", "Pesa 2,8 chili [3].", "Vive [1, 2] poco."]}')
check('[' in t.split('"lines": ')[1][1:], False, 'citazioni tolte'); check(G.cited("Il polpo ha tre cuori.", c), [1], 'fonte'); check(G.cited("Pesa 2,8 chili.", c), [3], 'fonte prima del punto')
check(G.declined('{"mancano": "non parlano di lumache"}'), 'non parlano di lumache', 'mancano'); check(G.declined('{"lines": ["a"]}'), None, 'non manca')
for a, b in [("Perche' e' cosi'?", "Perché è così?"), ("L'eta' della citta'", "L'età della città"), ("un po' di verita'", "un po' di verità"), ("C'e' gia' piu' virtu'", "C'è già più virtù"), ("Mori' nel 1900 e lascio' tutto", "Morì nel 1900 e lasciò tutto"), ("l'amico di Marco", "l'amico di Marco"), ("i anni '70", "i anni '70"), ("dell'eta' de' Medici", "dell'età de' Medici")]: check(G.accents(a), b, 'accenti')
check(len(G.sentences("Il mare è salato perché i fiumi portano sali. Alto circa, pesava poco e aveva una potenza di, molto più grande.\nNote\nQuesta frase non si deve leggere mai per nessun motivo.")), 1, 'frasi')
json.dump(dict(fatti=[[f.title, f.text] for f in F], casi=[dict(frase=l, problemi=w) for l, w in CASI]), open('casi_grounding.json', 'w'), ensure_ascii=False, indent=0)
print('errori:', err, 'su', len(CASI) + 14); sys.exit(bool(err))
