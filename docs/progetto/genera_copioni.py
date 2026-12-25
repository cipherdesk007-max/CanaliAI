import json
def I(su,sog,az,pi,co,*et): return dict(su=su,soggetto=sog,azione=az,piano=pi,copre=co,etichette=list(et))
def S(v,f,*im): return dict(voce=v,fonte=f,fatto=bool(f),immagini=list(im))
W="[D1](https://onlinelibrary.wiley.com/doi/10.1002/mus.10323)"; K="[D2](https://pmc.ncbi.nlm.nih.gov/articles/PMC3639753/)"; D="[D3](https://pmc.ncbi.nlm.nih.gov/articles/PMC8294484/)"; H="[D4](https://pmc.ncbi.nlm.nih.gov/articles/PMC3885627/)"; N="[D5](https://pubmed.ncbi.nlm.nih.gov/24416318/)"; T="[D6](https://www.scielo.br/j/anp/a/hdzv9mY7G9wPkyCvCHwcv9q/)"
G="[A1](https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371)"; M="[A2](https://www.mentalfloss.com/transportation/planes-airports/why-airplane-windows-have-tiny-holes)"
R="[V1](https://www.sciencedirect.com/science/article/abs/pii/S1296207418303868)"; VV="[V2](https://visit.venice.it/things-to-do/rialto-bridge)"; F="[V3](https://visit.venice.it/plan-your-trip/how-was-venice-built)"
c=[
dict(titolo="Perché le dita si raggrinziscono in acqua?",struttura="2, falsa credenza ribaltata",scene=[
 S("In acqua, le tue dita non si gonfiano: si restringono.",W,I("In","polpastrello","l'acqua sale e lo copre","macro",.6),I("restringono","polpastrello","le pieghe si formano sotto gli occhi","macro",.7)),
 S("Sembra pelle che si inzuppa, come una spugna.","",I("Sembra","pelle in sezione","gocce azzurre scendono verso l'interno, poi rimbalzano","sezione",.8)),
 S("Ma se il nervo del dito è tagliato, le pieghe non arrivano.",T,I("Ma","dito trasparente","il nervo giallo si accende dalla mano alla punta","medio",.55,"nervo"),I("dito","dito trasparente","il nervo si interrompe e si spegne","macro",.6),I("pieghe","due dita affiancate","uno si riempie di pieghe, l'altro resta liscio","medio",.6)),
 S("Il comando parte dai nervi: i vasi sanguigni si stringono.",W,I("Il","dito trasparente","un impulso corre lungo il nervo","segue",.55),I("vasi","polpastrello in sezione","i vasi rossi si assottigliano","sezione",.85,"vasi")),
 S("La polpa perde volume, la pelle sopra no, e si piega.",K,I("La","polpastrello in sezione","la polpa rosa cala","sezione",.85,"polpa"),I("pelle","polpastrello in sezione","la pelle ora troppo grande si increspa","macro",.8,"pelle")),
 S("A cosa serve? Forse a tenere meglio.","",I("A","bicchiere bagnato","scivola tra due dita lisce","medio",.5)),
 S("Uno studio del 2013 diceva di sì: biglie bagnate, spostate più in fretta.",N,I("Uno","due mani con biglie bagnate","una biglia sfugge alla mano liscia","alto",.5),I("spostate","due mani con biglie bagnate","la mano rugosa svuota prima la ciotola","medio",.5)),
 S("Uno del 2014, però, non l'ha ritrovato.",H,I("Uno","due mani con biglie bagnate","mano liscia e mano rugosa finiscono insieme","alto",.5)),
 S("Nel 2021 hanno misurato che basta meno forza sul bagnato.",D,I("Nel","due dita e cilindro bagnato","le dita rugose lo sollevano","medio",.5),I("forza","due dita e cilindro bagnato","la freccia della forza si accorcia","segue",.6,"forza")),
 S("Quindi non è l'acqua che ti gonfia le dita: sei tu che stringi.",W,I("Quindi","polpastrello","le pieghe si vedono da vicinissimo","macro",.7),I("tu","polpastrello","l'acqua scende, la pelle torna liscia come all'inizio","macro",.6))]),
dict(titolo="Perché il finestrino dell'aereo ha un buco?",struttura="4, smontaggio a strati",scene=[
 S("Perché l'aereo ha un buco nel finestrino?","",I("Perché","finestrino","la camera corre verso il forellino, fuori scorrono le nuvole","medio",.65),I("buco","finestrino","il forellino riempie lo schermo","macro",.7)),
 S("Perché non è un vetro solo: sono tre lastre.",G,I("Perché","finestrino di profilo","la camera gira di lato","medio",.55),I("vetro","tre lastre","si separano una dopo l'altra","esploso",.6,"interna","di mezzo","esterna")),
 S("Quella che tocchi tu ferma solo i graffi.",G,I("Quella","lastra interna","un dito la tocca, un graffio resta lì","macro",.6)),
 S("Le altre due devono reggere la pressione.",G,I("Le","due lastre strutturali","si accendono, la prima si fa trasparente","esploso",.6)),
 S("Ad alta quota l'aria della cabina spinge verso fuori.",G,I("Ad","aereo e poi parete in sezione","puntini d'aria premono contro la parete","sezione",.7)),
 S("Il buco sta nella lastra di mezzo, e fa passare quell'aria.",G,I("Il","lastra di mezzo","la camera scende sul foro","macro",.6),I("passare","lastra di mezzo","i puntini attraversano il foro e riempiono lo spazio","sezione",.8,"aria")),
 S("Pressione uguale sui due lati: lo sforzo va tutto all'esterna.",G,I("Pressione","tre lastre in sezione","frecce uguali si annullano ai lati di quella di mezzo","sezione",.7),I("tutto","lastra esterna","si colora e flette appena, visibilmente esagerata","macro",.7,"sforzo")),
 S("E se si rompe? C'è quella di mezzo, di riserva.",G,I("E","lastra esterna","una crepa la attraversa","macro",.8),I("quella","lastra di mezzo","si illumina e prende le frecce","sezione",.7,"riserva")),
 S("In più, da lì esce l'umidità, e il finestrino si appanna meno.",M,I("In","finestrino","la nebbia si ritira a partire dal foro","macro",.7),I("finestrino","finestrino","dietro torna nitida l'ala con le nuvole","medio",.65)),
 S("Quel buco nel finestrino non è un difetto: tiene pronta la riserva.",G,I("Quel","tre lastre","si richiudono in un colpo","esploso",.6),I("difetto","finestrino","la camera indietreggia fino alla prima inquadratura","medio",.65))]),
dict(titolo="Su cosa poggia davvero il ponte di Rialto?",struttura="5, dal visibile al nascosto",scene=[
 S("Questo ponte di pietra poggia sul legno.",R,I("Questo","ponte di Rialto","volo radente sull'acqua verso l'arco","generale",.55),I("poggia","ponte di Rialto","la camera si tuffa e scopre la foresta di pali","segue",.8)),
 S("Sotto Venezia c'è acqua, e poi fango molle.",F,I("Sotto","laguna in sezione","la camera scende attraverso l'acqua","sezione",.9),I("fango","laguna in sezione","un blocco di pietra affonda nel fango","sezione",.7,"fango")),
 S("Così, prima della pietra, piantarono migliaia di pali.",VV,I("Così","palo di legno","un maglio lo batte, affonda a ogni colpo","medio",.5),I("migliaia","foresta di pali","i pali si moltiplicano fino all'orizzonte","alto",.8)),
 S("Soprattutto tronchi di ontano, e qualcuno di larice.",R,I("Soprattutto","tronco tagliato","ruota e mostra gli anelli","macro",.7,"ontano","larice")),
 S("Attraversano il fango e puntano all'argilla più compatta.",VV,I("Attraversano","palo di legno","la camera scende con lui fino allo strato chiaro","segue",.5,"argilla")),
 S("Ma il legno bagnato non marcisce?","",I("Ma","palo di legno","all'aria i funghi lo coprono e si sbriciola","macro",.6)),
 S("Ai funghi serve ossigeno, e lì sotto quasi non ce n'è.","[V4](https://www.factsmate.com/fact/venice-built-on-millions-of-wooden-piles)",I("Ai","palo di legno","bollicine d'ossigeno restano in alto, il fango chiude tutto","sezione",.7,"ossigeno")),
 S("I ricercatori hanno esaminato quei pali: in generale stanno bene.",R,I("I","palo di legno","un prelievo sottile esce dal legno","medio",.6),I("generale","fibre del legno","al microscopio le celle sono quasi tutte intere","macro",.9)),
 S("Un campione di ontano, però, era pieno di batteri.",R,I("Un","fibre del legno","macchie scure mangiano le pareti delle celle","macro",.9,"batteri")),
 S("Tu fotografi la pietra del ponte: il lavoro lo fa il legno.",R,I("Tu","foresta di pali","la camera risale lungo i pali","segue",.7),I("lavoro","ponte di Rialto","riemerge sull'acqua, stessa inquadratura dell'inizio","generale",.55))])]
json.dump(c,open("copioni.json","w"),ensure_ascii=False,indent=1)
