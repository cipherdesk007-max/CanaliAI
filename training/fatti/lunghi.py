"""Temi di studio per i video lunghi: scaletta scritta a mano; i fatti di ogni capitolo li sceglie grounding.pick(focus=capitolo)."""
import sys, grounding as G, studio
LUNGHI = {  # numero del tema: (titolo, [capitoli], capitoli da scrivere)
 80: ("Il muro di Berlino, spiegato da zero", ["Una città tagliata", "Perché lo costruirono", "Le fughe", "La notte del crollo", "Cosa resta oggi"], [0, 1, 2, 3]),
 0: ("Saturno e i suoi anelli, da vicino", ["Il pianeta con gli anelli", "Di cosa sono fatti", "Titano e le lune", "Le sonde in visita"], [0, 2, 3]),
 57: ("Come è nato l'euro, dall'inizio", ["Una moneta per tutti", "Il trattato di Maastricht", "Monete e banconote", "Chi lo usa oggi"], [1, 3]),
 26: ("Il linguaggio segreto delle api", ["Un ballo che parla", "La danza circolare", "La danza dell'addome", "La regina e le operaie"], [0, 2, 3]),
 105: ("La barriera corallina, spiegata da zero", ["Animali, non rocce", "Come cresce", "Chi ci vive", "I pericoli"], [2, 3]),
 70: ("Il viaggio di Marco Polo, tappa per tappa", ["Un ragazzo di Venezia", "La Via della seta", "Alla corte di Kublai Khan", "Il libro scritto in prigione"], [1, 2, 3]),
 52: ("Come funziona una banca, da zero", ["Dove vanno i tuoi soldi", "Le prime banche", "Prestiti e interessi", "Quando una banca fallisce"], [1, 2]),
 45: ("Il Parmigiano Reggiano, dal latte alla forma", ["Nato nei monasteri", "Latte e caglio", "La stagionatura", "Come riconoscerlo"], [1, 2, 3]),
 118: ("Phishing: come funziona e come difendersi", ["Il finto messaggio", "Da dove viene", "I trucchi più usati", "Come proteggersi"], [2, 3]),
 23: ("La febbre, spiegata da zero", ["Cosa succede nel corpo", "Il termostato nel cervello", "Come si misura", "Quando preoccuparsi"], [2, 3]),
 72: ("Galileo e il cannocchiale", ["Un professore curioso", "Lo sguardo verso il cielo", "Le lune di Giove", "Il processo"], [2, 3]),
 107: ("Il maremoto, spiegato da zero", ["Cos'è uno tsunami", "Come si forma", "I più famosi", "Come ci si salva"], [1, 3])}
def fatti(i, k=None, n=8):
    x = studio.temi()[i]
    return studio.facts(x, n=n) if k is None else studio.facts(x, focus=LUNGHI[i][1][k], n=n)
if __name__ == '__main__':
    for i in map(int, sys.argv[1:]):
        for k in LUNGHI[i][2]: print(f"\n#{i}.{k} {LUNGHI[i][1][k]} ({studio.temi()[i]['topic']})" + G.block(fatti(i, k)).replace(G.HEADER, '\n'))
