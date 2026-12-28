"""Argomenti delle prove: (nome, cosa, domanda, frase della voce)."""
VECCHI = [
 ("nube", "nuvola temporalesca", "Come si formano i fulmini?", "Dentro la nuvola il ghiaccio si scontra e separa le cariche."),
 ("vulcano", "vulcano", "Cosa c'e' dentro un vulcano?", "All'interno il magma sale dal camino."),
 ("cuore", "cuore umano", "Come batte il cuore?", "Le valvole si aprono e il sangue passa."),
 ("motore", "motore a scoppio", "Come funziona il motore di un'auto?", "Il pistone scende e comprime la miscela."),
 ("ape", "ape", "Come fanno il miele le api?", "L'ape raccoglie il nettare con la proboscide."),
 ("frigo", "frigorifero", "Come fa il freddo il frigorifero?", "Il gas gira nei tubi e porta via il calore."),
 ("piramide", "piramide egizia", "Come hanno costruito le piramidi?", "All'interno i corridoi portano alla camera del re."),
 ("occhio", "occhio umano", "Come vediamo i colori?", "La luce passa dalla pupilla e arriva alla retina."),
 ("pane", "pane", "Perche' il pane lievita?", "Le bolle di gas gonfiano l'impasto."),
 ("sottomarino", "sottomarino", "Come fa un sottomarino a scendere?", "I serbatoi si riempiono d'acqua.")]
PROVA = [
 ("orecchio", "orecchio umano", "Come sentiamo i suoni?", "Il timpano vibra e muove tre ossicini."),
 ("dente", "dente", "Perche' vengono le carie?", "I batteri bucano lo smalto e arrivano al nervo."),
 ("polmoni", "polmoni", "Come respiriamo?", "L'aria scende nei bronchi e arriva agli alveoli."),
 ("squalo", "squalo", "Perche' gli squali perdono i denti?", "Dietro ogni dente ne aspetta gia' un altro."),
 ("cactus", "cactus", "Come fa il cactus a vivere senza acqua?", "Il fusto si gonfia e tiene l'acqua per mesi."),
 ("uovo", "uovo di gallina", "Perche' l'uovo cotto diventa duro?", "Col calore l'albume diventa bianco e solido."),
 ("terra", "Terra", "Cosa c'e' al centro della Terra?", "Sotto il mantello c'e' un nucleo di ferro caldissimo."),
 ("microonde", "forno a microonde", "Come scalda il microonde?", "Le onde rimbalzano sulle pareti e scaldano l'acqua nel cibo."),
 ("batteria", "pila", "Come funziona una pila?", "Gli elettroni passano dal polo negativo al polo positivo."),
 ("bici", "bicicletta", "Perche' la bicicletta sta in piedi?", "La ruota davanti sterza da sola verso la caduta."),
 ("castello", "castello medievale", "Come si difendeva un castello?", "Dalle torri si tirava sui nemici, e il ponte levatoio si alzava."),
 ("pendolo", "orologio a pendolo", "Come misura il tempo un pendolo?", "Il pendolo oscilla e lascia scattare un ingranaggio alla volta."),
 ("buconero", "buco nero", "Cosa succede vicino a un buco nero?", "Il gas gira velocissimo intorno e diventa luminoso."),
 ("cometa", "cometa", "Perche' le comete hanno la coda?", "Il Sole scalda il ghiaccio, che diventa gas e polvere."),
 ("interessi", "interessi bancari", "Cosa sono gli interessi?", "I soldi messi da parte crescono un poco ogni anno."),
 ("memoria", "memoria", "Come fa il cervello a ricordare?", "I ricordi passano dall'ippocampo alla corteccia."),
 ("chiave", "serratura", "Come fa la chiave ad aprire la porta?", "I dentini alzano i perni all'altezza giusta."),
 ("aereo", "aereo", "Perche' l'aereo vola?", "L'aria passa sopra e sotto l'ala e la spinge in su.")]
# mai usati per mettere a punto: si guardano solo alla fine
NUOVI = [
 ("rene", "rene", "Come fanno i reni a pulire il sangue?", "Il sangue entra nel rene e i filtri tengono fuori le scorie."),
 ("iceberg", "iceberg", "Perche' gli iceberg galleggiano?", "Quasi tutto il ghiaccio resta nascosto sotto l'acqua."),
 ("camaleonte", "camaleonte", "Come cambia colore il camaleonte?", "Nella pelle ci sono cristalli che si allontanano e cambiano la luce."),
 ("lavatrice", "lavatrice", "Come lava la lavatrice?", "Il cestello gira e fa cadere i panni nell'acqua."),
 ("trabucco", "trabucco medievale", "Come abbattevano le mura nel Medioevo?", "Il contrappeso cade e il braccio lancia la pietra."),
 ("colosseo", "Colosseo", "Come funzionava il Colosseo?", "Sotto l'arena c'erano corridoi e montacarichi per gli animali."),
 ("saturno", "Saturno", "Di cosa sono fatti gli anelli di Saturno?", "Gli anelli sono pezzi di ghiaccio e roccia che girano intorno al pianeta."),
 ("razzo", "razzo spaziale", "Come fa un razzo ad andare nello spazio?", "I motori bruciano il carburante, e i serbatoi vuoti si staccano."),
 ("inflazione", "inflazione", "Che cos'e' l'inflazione?", "Con gli stessi soldi si riempie un carrello sempre piu' vuoto."),
 ("democrazia", "democrazia", "Come funziona la democrazia?", "Ogni cittadino mette la sua scheda nell'urna.")]
# presi dopo aver visto i testi dei NUOVI: nessuna regola e' nata guardando questi
FRESCHI = [
 ("mongolfiera", "mongolfiera", "Perche' la mongolfiera sale?", "Il bruciatore scalda l'aria dentro il pallone."),
 ("stomaco", "stomaco", "Come digeriamo?", "L'acido scioglie il cibo mentre i muscoli lo mescolano."),
 ("acquedotto", "acquedotto romano", "Come arrivava l'acqua a Roma?", "L'acqua scorre in discesa sopra gli archi."),
 ("giustizia", "giustizia", "Che cos'e' la giustizia?", "Il giudice pesa le ragioni di tutti prima di decidere.")]
# scelti il giorno dopo le figure di NUOVI e FRESCHI, prima di cambiare la ricetta: si guardano (testi e figure) solo quando non si tocca piu' niente
FINALI = [
 ("cervello", "cervello umano", "Perche' sogniamo?", "Mentre dormi la corteccia resta accesa e mescola i ricordi."),
 ("fungo", "fungo", "Come nascono i funghi?", "Sotto il cappello le lamelle lasciano cadere le spore."),
 ("tartaruga", "tartaruga marina", "Come fa la tartaruga a ritrovare la sua spiaggia?", "Nuota per migliaia di chilometri con le pinne davanti."),
 ("mulino", "mulino a vento", "Come funziona un mulino a vento?", "Le pale girano e fanno ruotare la macina."),
 ("ascensore", "ascensore", "Perche' l'ascensore non cade?", "Se i cavi si rompono, due ganasce si stringono sulle guide."),
 ("vichinga", "nave vichinga", "Come facevano i Vichinghi ad arrivare cosi' lontano?", "Lo scafo basso scivolava anche nei fiumi, spinto dai remi e dalla vela."),
 ("luna", "Luna", "Perche' la Luna ha i crateri?", "Ogni cratere e' la botta di un sasso caduto dallo spazio."),
 ("telescopio", "telescopio spaziale", "Come vede lontano un telescopio spaziale?", "Lo specchio raccoglie la luce e la manda agli strumenti."),
 ("debito", "debito pubblico", "Che cos'e' il debito pubblico?", "Lo Stato chiede soldi in prestito e promette di ridarli."),
 ("fortuna", "fortuna", "Esiste la fortuna?", "Se tiri un dado, ogni faccia ha la stessa probabilita'.")]
TUTTI = {a[0]: a for a in VECCHI + PROVA + NUOVI + FRESCHI + FINALI}
