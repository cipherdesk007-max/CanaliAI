"""P6b, esame dei due passi deboli: Controllore (frasi vere dette con altre parole, e false) e Riparatore. Fonti: temi di P6, mai in addestramento. Scritto il 29/12 prima di ogni esempio per questi passi.
tema | frase della fonte | V o F | frase del video | che cosa non va (solo F; e' il motivo dato al Riparatore)"""
import json
R = '''serratura a combinazione|7|V|Chi ruba la chiave non apre comunque, se non sa il codice.|
serratura a combinazione|7|F|Con la chiave in mano si apre anche senza sapere il codice.|la fonte dice che senza il codice non si apre
serratura a combinazione|8|V|Una cassaforte non murata va fatta più robusta, perché si può attaccare da quasi ogni lato.|
serratura a combinazione|8|F|Le casseforti a mobile possono avere pareti sottili perché sono poco esposte.|è il contrario: sono esposte e devono resistere di più
metronomo|8|V|Molti maestri di musica non lo amano, perché fa suonare in modo troppo meccanico.|
metronomo|8|F|Molti insegnanti lo consigliano perché rende lo studio più creativo.|la fonte dice che lo criticano perché rende lo studio poco creativo
metronomo|9|V|Oggi lo si trova anche come programma o su una pagina internet.|
compact disc|9|V|Su un CD le informazioni stanno in fila su una sola linea che gira a chiocciola.|
compact disc|9|F|Su un CD i dati sono organizzati come in un disco magnetico.|la fonte dice che è molto diversa da quella dei dischi magnetici
compact disc|10|V|La lettura comincia dal mezzo del disco e va verso il bordo.|
compact disc|10|F|La spirale parte dal bordo e arriva al centro.|la direzione è rovesciata: parte dal centro
marmitta catalitica|9|V|Quando è calda, toglie quasi tutto lo sporco dai gas di scarico.|
marmitta catalitica|9|F|Il catalizzatore funziona meglio quando è freddo.|la fonte dice che lavora una volta scaldato
marmitta catalitica|8|V|Se i gas prima e dopo sono uguali, il catalizzatore non lavora più e si accende una spia.|
marmitta catalitica|8|F|Se i valori prima e dopo sono identici, il catalizzatore funziona benissimo.|valori identici vogliono dire che è esaurito
differenziale|5|V|Ogni asse porta due piccoli ingranaggi, che toccano quelli attaccati ai semialberi.|
vulcano di fango|8|V|Sull'Etna il fango sale spinto da gas che vengono dal magma, forse per vecchi condotti.|
vulcano di fango|9|F|Vicino a Baku un vulcano di fango lanciò fiamme alte quindici chilometri.|sono 15 metri; i 15 km sono la distanza dalla città
cella a combustibile|10|V|Con quel materiale la cella può lavorare ben oltre i cento gradi, e spreca meno.|
cella a combustibile|10|F|Le celle col polibenzimidazolo lavorano solo a temperatura ambiente.|la fonte dice tra 125 e 200 gradi
distillazione|8|V|I piatti fanno incontrare meglio vapore e liquido, così i componenti si separano prima.|
distillazione|8|F|I piatti servono a ridurre il contatto tra le fasi per rallentare la separazione.|servono ad aumentare il contatto e la velocità
macchina da cucire|7|V|L'ago fa nascere un piccolo anello di filo e aiuta il crochet a prenderlo.|
macchina da cucire|7|F|Il crochet forma il cappio e l'ago lo afferra.|i ruoli sono scambiati: il cappio lo forma l'ago e il crochet lo afferra
arpa|5|V|Più una corda è lunga, più la nota è grave.|
arpa|5|F|Le corde più lunghe danno i suoni più acuti.|è il contrario: le più lunghe danno suoni bassi
arpa|4|V|Con i pedali la stessa corda può dare tre note diverse.|
arpa|4|F|Ogni corda può produrre sette note diverse.|le note sono tre; sette sono i pedali
didgeridoo|6|V|Con questo modo di respirare il suonatore non deve mai fermare il soffio.|
didgeridoo|6|F|La respirazione circolare serve a fare pause fra una nota e l'altra.|serve a non interrompere il flusso d'aria
paguro|6|V|Se ha paura si infila nel guscio, e torna fuori quando il pericolo è passato.|
paguro|6|F|Quando si sente in pericolo il paguro abbandona la conchiglia.|al contrario, ci rientra
lombrico|4|V|Di notte sale in superficie a mangiare pezzetti di piante.|
lombrico|4|F|Di giorno il lombrico sale in superficie a cacciare insetti.|la fonte dice di notte, e che mangia resti vegetali
lombrico|5|V|Ogni lombrico è maschio e femmina insieme.|
orche|8|V|Il morso dell'orca è debole per la sua taglia, perché i denti tagliano invece di schiacciare.|
orche|8|F|L'orca ha un morso fortissimo perché usa i denti per schiacciare le prede.|il morso è scarso e i denti servono a tagliare
orche|9|V|Le madri si occupano a lungo dei piccoli, per questo passano anni tra un parto e l'altro.|
orche|9|F|Le orche partoriscono ogni anno perché lasciano subito i piccoli.|passano da 3 a 8 anni, per le lunghe cure
ricci si chiudono|9|V|Nel sonno invernale il suo corpo diventa quasi freddo come il ghiaccio.|
ricci si chiudono|9|F|Durante il letargo la temperatura del riccio sale fino a 35 gradi.|durante il letargo scende a circa 2 gradi
ricci si chiudono|10|V|Il latte gli fa male, perché al suo corpo manca la sostanza per digerirlo.|
ricci si chiudono|10|F|Il latte è il cibo migliore per un riccio.|va evitato, perché non ha l'enzima lattasi
tasso|7|V|Dagli anni novanta i tassi aumentano, soprattutto perché c'è molta meno rabbia.|
tasso|7|F|I tassi diminuiscono da anni a causa della rabbia.|sono in forte crescita perché la rabbia è calata
vampiro|5|V|Nel primo mese il cucciolo beve solo il latte della mamma.|
vampiro|5|F|Il piccolo vampiro beve sangue dal primo giorno di vita.|il primo mese prende solo latte
vampiro|6|V|A cinque mesi è grande come un adulto e non prende più il latte.|
edera|7|V|Questo miele si indurisce in fretta, a volte già nell'alveare, ed è difficile tirarlo fuori.|
edera|7|F|Il miele di edera resta sempre liquido e si estrae facilmente.|cristallizza in fretta ed è difficile da estrarre
aglio|9|V|A dargli quell'odore sono sostanze che contengono zolfo.|
aglio|9|F|L'odore dell'aglio viene dallo zucchero che contiene.|viene da composti dello zolfo
aglio|8|F|L'aglio è nato in Egitto e da lì è arrivato in Asia.|le origini sono asiatiche, poi si è diffuso nel Mediterraneo
panna|5|V|Quando si apre la bomboletta il gas si allarga, fa le bolle e gonfia la panna.|
panna|5|F|Il gas si restringe quando si apre la valvola e così monta la panna.|il gas si espande
panna|6|V|Con l'anidride carbonica si spende meno, ma la panna diventa un po' acida.|
panna|6|F|L'anidride carbonica rende la panna più dolce.|la inacidisce leggermente
buchi|9|V|Mentre il formaggio matura nasce un gas che forma delle bolle, e restano i buchi.|
buchi|9|F|I buchi li fanno i casari a mano alla fine della stagionatura.|si formano da soli per l'anidride carbonica durante la maturazione
sale marino|4|V|L'acqua si fa sempre più salata da una vasca all'altra, e nell'ultima il sale si deposita.|
sale marino|4|F|Il sale si deposita già nelle prime vasche.|nelle prime si concentra, si deposita nella vasca finale
barbabietola|8|V|La pianta mette da parte lo zucchero come scorta di energia.|
barbabietola|8|F|La barbabietola produce zucchero per difendersi dagli insetti.|la fonte dice che è una riserva di energia
orticaria|6|V|Il più delle volte la scatena un cibo a cui si è allergici.|
orticaria|7|V|Alcune cellule del corpo liberano istamina, ed è questo che fa scoppiare l'orticaria.|
orticaria|7|F|L'orticaria acuta viene perché nel corpo manca l'istamina.|viene perché l'istamina viene rilasciata
sub|9|V|Di solito le bollicine si fermano nei polmoni, dove si sciolgono piano.|
sub|9|F|Le bolle di azoto si fermano sempre nel cuore.|si fermano nei capillari dei polmoni, e di solito, non sempre
mancini|9|V|In questi sport chi usa la sinistra è prezioso, perché da destra tira meglio.|
mancini|9|F|Nella pallamano i mancini sono poco cercati perché tirano male da destra.|sono molto ricercati perché da destra sono facilitati
balbettano|9|V|A parte la fatica nel parlare, stanno benissimo.|
balbettano|10|F|La balbuzie migliora quando gli altri si aspettano molto da chi parla.|peggiora quando le aspettative sono troppo alte
torba|6|V|Col tempo la torba può diventare carbone.|
torba|6|F|Il carbone col tempo si trasforma in torba.|è la torba che diventa carbone
brina|9|V|La brina che si scioglie in fretta ruba calore ai germogli e li rovina.|
brina|9|F|La brina protegge i germogli perché li tiene caldi.|toglie calore ai germogli e li danneggia
frana|8|V|La roccia cade quando il suo peso vince la forza che la teneva attaccata.|
frana|8|F|Il crollo avviene quando la roccia diventa più resistente del suo peso.|avviene quando la resistenza è minore del peso
deserto|9|V|Dove è così secco, gli oggetti antichi possono durare molto a lungo.|
deserto|9|F|Nei deserti i fossili si rovinano subito per colpa del caldo.|la siccità può aiutare a conservarli
Nettuno|9|V|Dalla sua scoperta ha fatto un solo giro intero intorno al Sole.|
Nettuno|9|F|Nettuno gira intorno al Sole in un anno.|ha completato una sola orbita dal 1846 al 2011
Nettuno|10|V|È così lontano che per molto tempo se n'è saputo poco.|
Nettuno|8|F|Le regioni polari sono la parte più scura della sua atmosfera.|sono più chiare del resto
pulsar|8|V|Un tempo si pensava che questi salti venissero da scosse della crosta della stella.|
pulsar|10|F|Le pulsar sono state ricreate in laboratorio per studiarle.|la fonte dice che quella materia è impossibile da riprodurre in laboratorio'''
T = json.load(open('p6_temi.json')); out = []
for l in R.split('\n'):
    t, n, v, f, m = l.split('|'); x = [y for y in T if t.lower() in y['id'].lower()]; assert len(x) == 1, (t, len(x)); assert int(n) <= len(x[0]['facts']); assert (v == 'F') == bool(m), l
    out.append(dict(tema=x[0]['id'], n=int(n), vera=v == 'V', frase=f, motivo=m, fonte=x[0]['facts'][int(n) - 1]))
if __name__ == '__main__': json.dump(out, open('p6_passi.json', 'w'), ensure_ascii=False, indent=0); print(len(out), sum(x['vera'] for x in out), 'vere')
