# nuda = solo parole; uguale = stesse parole piu' la foto; adatta = parole che nominano la foto. I primi soggetti dell'elenco hanno sempre lo stesso seme
giro() { r/rif disegna "$@"; w/bin/python mostra.py $1; }
giro d-nuda nuda 384 0
giro d-adatta384 adatta 384 0
giro d-uguale384 uguale 384 0 motore,frigo,piramide,occhio
giro d-adatta256 adatta 256 0 motore,frigo,piramide,occhio,ascensore,mulino
# poca memoria: la rete a strati
giro d-strati adatta 384 1300 motore
