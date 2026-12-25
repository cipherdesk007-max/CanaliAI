"""P2 del progetto: numeri scambiati. 20 frasi FALSE (il numero esiste, ma in un altro fatto dello stesso blocco) e le 20 gemelle VERE.
Controlli: oggi = il numero compare in un fatto qualsiasi | citato = il numero sta nel fatto citato e la frase ne usa le parole (due casi: il modello cita il fatto giusto, o quello da cui ha preso il numero)
| scheda = il numero lo mette il codice; la frase deve nominare la proprieta' della scheda scelta. Le proprieta' sono scritte a mano: per la scheda e' il caso migliore, non quello di un Notaio che sbaglia."""
import json, os, re
import grounding as G, script_ref as S
I = {}
for f in ('prova.json', 'prova2.json'):
    for i in json.load(open(f)):
        if i['task'] == 'short': I[i['topic']] = [G.Fact(t, x, k) for k, (t, x) in enumerate(i['facts'])]
# tema | vera | falsa | fatto vero | fatto del numero rubato | proprieta' vera | proprieta' rubata
D = [l.split(' | ') for l in '''La costruzione del Colosseo | Il terremoto che fece crollare il lato sud è del 1349. | Il terremoto che fece crollare il lato sud è del 1744. | 8 | 9 | terremoto crollo | editto Benedetto spoliazioni
La costruzione del Colosseo | Tito inaugurò il Colosseo nell'80. | Tito inaugurò il Colosseo nel 126. | 2 | 10 | Tito inaugurò | Colosso spostato Adriano
Il canale di Suez | Il canale di Suez è lungo 193,30 chilometri. | Il canale di Suez è lungo 97 chilometri. | 4 | 6 | lunghezza lungo | navi giorno capacità
Il canale di Suez | Nel 2020 sono passate più di 18.500 navi. | Nel 2015 sono passate più di 18.500 navi. | 5 | 7 | navi attraversato passate | inaugurato cerimonia nuovo
A cosa servono i reni | In media un rene è lungo 12 centimetri. | In media un rene è lungo 25 centimetri. | 8 | 9 | lungo larghi spessi | volume massimo anni
A cosa servono i reni | I vasi del rene arrivano a circa 160 chilometri. | I vasi del rene arrivano a circa 30 chilometri. | 10 | 9 | vasi vascolarizzazione lunghezza | volume massimo anni
Come nacque il violino | Paganini nacque a Genova nel 1782. | Paganini nacque a Genova nel 1890. | 6 | 10 | Paganini nacque | fiaba trascrizione creazione
Come funziona il frigorifero | Einstein brevettò un frigorifero nel 1930. | Einstein brevettò un frigorifero nel 1915. | 7 | 6 | Einstein brevettò | Mellowes compressore
Perché i fenicotteri sono rosa | L'apertura alare arriva a 240 centimetri. | L'apertura alare arriva a 187 centimetri. | 7 | 8 | apertura alare | maschi altezza
Perché i fenicotteri sono rosa | Pallas descrisse il fenicottero rosa nel 1811. | Pallas descrisse il fenicottero rosa nel 187. | 9 | 8 | Pallas descritto descrisse | maschi altezza
Come funziona il codice a barre | Il primo prodotto letto da un lettore fu venduto nel 1974. | Il primo prodotto letto da un lettore fu venduto nel 1952. | 7 | 4 | prodotto venduto supermarket | brevettarono ovali invenzione
Come funziona il sonar | Paul Langevin inventò il sonar nel 1917. | Paul Langevin inventò il sonar nel 1951. | 4 | 6 | Langevin inventato inventò | Italia studio costruzione
Perché il polpo ha tre cuori | Il polpo ha 3 cuori. | Il polpo ha 8 cuori. | 3 | 8 | cuori | braccia
Perché la Torre di Pisa pende | La torre è alta 57 metri. | La torre è alta 14.453 metri. | 2 | 3 | alta alto altezza | massa tonnellate peso
Marie Curie e i due premi Nobel | Il Nobel per la chimica arrivò nel 1911. | Il Nobel per la chimica arrivò nel 1903. | 3 | 1 | chimica | prima donna
La macchina Enigma | I matematici polacchi la decifrarono nel 1932. | I matematici polacchi la decifrarono nel 1918. | 4 | 5 | polacchi decifrarla matematici | Scherbius brevetto sviluppata
Come funziona il Bitcoin | Il Bitcoin fu creato nel 2009. | Il Bitcoin fu creato nel 1996. | 1 | 6 | creato Nakamoto | criptovaluta concetto Dai
Cosa succede dentro un buco nero | Schwarzschild teorizzò i buchi neri nel 1916. | Schwarzschild teorizzò i buchi neri nel 1967. | 6 | 5 | Schwarzschild teorizzato | termine coniato Wheeler
La bolla dei tulipani | Nel 1636 il bulbo era il quarto prodotto esportato. | Nel 1623 il bulbo era il quarto prodotto esportato. | 3 | 6 | prodotto esportazione quarto | costare fiorini singolo
A cosa serve il sonno | Il sonno REM è circa il 25% della notte. | Il sonno REM è circa il 5% della notte. | 10 | 3 | REM durata totale notte | cellule attività volte'''.split('\n')]
def oggi(l, F, t): return not G.verify(l, F, t, '', False, False)
def nel(l, f): return all(G.number_ok(n, G.numbers(f.text)) for n in G.numbers(l))
def citato(l, f): return nel(l, f) and G.support(l, f.text) >= 0.5
def scheda(l, p): return any(S.same_word(w, x) for w in S.content(l) for x in S.content(p))
r = dict(oggi=[0, 0], citato_giusto=[0, 0], citato_rubato=[0, 0], scheda=[0, 0]); righe = []
for t, v, fa, a, b, pa, pb in D:
    F = I[t]; A, B = F[int(a) - 1], F[int(b) - 1]
    assert nel(fa, B) or nel(fa, G.Fact('', B.text + ' ' + A.text, 0)), ('il numero falso deve esistere', fa, B.text)
    e = dict(oggi=(oggi(v, F, t), oggi(fa, F, t)), citato_giusto=(citato(v, A), citato(fa, A)), citato_rubato=(citato(v, A), citato(fa, B)), scheda=(scheda(v, pa), scheda(fa, pb)))
    righe.append(dict(vera=v, falsa=fa, esito=e))
    for k, (x, y) in e.items(): r[k][0] += not x; r[k][1] += y
print('| controllo | false che passano | vere bocciate |\n|---|---|---|')
for k, (x, y) in r.items(): print(f'| {k} | {y}/20 | {x}/20 |')
for q in righe:
    s = [k for k, (x, y) in q['esito'].items() if y] ; w = [k for k, (x, y) in q['esito'].items() if not x]
    print('passa in', s, '|', q['falsa'], *(['  VERA BOCCIATA da', w, q['vera']] if w else []))
