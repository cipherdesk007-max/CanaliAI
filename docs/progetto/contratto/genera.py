# Scrive schemi, catalogo d'esempio e i due esempi. I tempi dell'esempio finestrino sono quelli misurati sulla voce vera.
import json,re,hashlib,unicodedata
W=lambda f,o:open(f,'w').write(json.dumps(o,ensure_ascii=False,indent=1)+'\n')
S=lambda mn=1,mx=80,**k:{"type":"string","minLength":mn,"maxLength":mx,**k}
N=lambda a,b:{"type":"number","minimum":a,"maximum":b}
I=lambda a,b:{"type":"integer","minimum":a,"maximum":b}
O=lambda req,**p:{"type":"object","additionalProperties":False,"required":req,"properties":p}
L=lambda it,a,b,**k:{"type":"array","items":it,"minItems":a,"maxItems":b,**k}
nome=S(1,40,pattern="^[a-z][a-z0-9_]*$"); parte=S(3,80,pattern=r"^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*){1,2}$"); fid=S(2,4,pattern="^S[0-9]{1,3}$")
valore={"oneOf":[{"type":"number"},{"type":"boolean"},S(1,80),O(["fatto"],fatto=fid)]}
args={"type":"object","maxProperties":8,"additionalProperties":valore}
schema={"$schema":"https://json-schema.org/draft/2020-12/schema","title":"scena.json",**O(
 ["versione","id","catalogo","formato","lingua","seme","domanda","risposta","struttura","aspetto","fatti","soggetti","atti"],
 versione={"const":1},id=S(1,64,pattern="^[A-Za-z0-9_-]+$"),catalogo=S(16,16,pattern="^[0-9a-f]{16}$"),formato={"enum":["verticale"]},lingua={"enum":["it"]},seme=I(1,2147483646),
 domanda=S(8,90),risposta=S(8,120),struttura={"enum":["smontaggio","credenza_ribaltata","catena_di_cause","confronto","salto_di_scala","viaggio"]},
 aspetto=O(["tinta","luce","ritmo"],tinta=nome,luce=nome,ritmo={"enum":["calmo","normale","serrato"]}),
 fatti=L({"oneOf":[
  O(["id","origine","soggetto","proprieta","valore","unita","decimali","condizione","citazione","sito","verifica"],id=fid,origine={"const":"fonte"},soggetto=S(),proprieta=S(),valore={"type":"number"},unita=S(0,24),decimali=I(0,6),condizione=S(0,160),citazione=S(0,400),sito=S(8,300,pattern="^https://"),verifica={"enum":["letta","da_riaprire"]}),
  O(["id","origine","soggetto","proprieta","valore","unita","decimali","conto","da"],id=fid,origine={"const":"calcolo"},soggetto=S(),proprieta=S(),valore={"type":"number"},unita=S(0,24),decimali=I(0,6),conto={"enum":["somma","differenza","prodotto","rapporto","complemento","aumento","converti"]},da=L(fid,1,4))]},0,24),
 soggetti={"type":"object","minProperties":1,"maxProperties":4,"propertyNames":nome,"additionalProperties":O(["costruttore","parametri"],costruttore=nome,parametri=args)},
 atti=L(O(["id","causa","continua","stato","frasi"],id=S(2,3,pattern="^A[1-9]$"),causa=S(4,160),continua={"type":"boolean"},stato={"type":"object","maxProperties":8,"additionalProperties":args},
  frasi=L(O(["id","testo","detto","fatti","sottotitoli","immagini"],id=S(2,3,pattern="^F[0-9]{1,2}$"),testo=S(2,160),detto=S(2,240),fatti=L(fid,0,4,uniqueItems=True),sottotitoli=L(S(1,40),0,8),
   immagini=L(O(["id","parola","volta","parte","evento","argomenti","prima","dopo","taglio","vista","nascondi","insieme","etichette","misura"],
    id=S(2,3,pattern="^I[0-9]{1,2}$"),parola=S(1,40),volta=I(1,9),parte=parte,evento=nome,argomenti=args,prima=S(2,80),dopo=S(2,80),
    taglio={"enum":["frase","parola","no"]},taglio_parola=S(1,40),durata=N(.2,3.5),
    vista=O(["piano","ambiente"],piano=nome,ambiente=nome,lato={"enum":["davanti","tre_quarti","fianco","dietro","alto","basso"]},mossa={"enum":["ferma","entra","esce","gira","scorre"]}),
    nascondi=L(parte,0,6,uniqueItems=True),
    insieme=L(O(["parte","evento","argomenti","quando"],parte=parte,evento=nome,argomenti=args,quando={"enum":["taglio","evento","dopo"]}),0,3),
    etichette=L({"oneOf":[O(["ancora","testo"],ancora=parte,testo=S(1,24)),O(["ancora","fatto"],ancora=parte,fatto=fid)]},0,2),
    misura={"oneOf":[{"type":"null"},O(["quale"],quale=parte,fatto=fid)]}),0,4)),1,3)),3,6))}
W('scena.schema.json',schema)
tschema={"$schema":"https://json-schema.org/draft/2020-12/schema","title":"tempi.json",**O(["versione","scena","origine","durata","frasi"],versione={"const":1},scena=S(1,64,pattern="^[A-Za-z0-9_-]+$"),origine={"enum":["stima","voce","misurati"]},durata=N(1,60),
 frasi=L(O(["id","inizio","fine","parole"],id=S(2,3,pattern="^F[0-9]{1,2}$"),inizio=N(0,60),fine=N(0,60),parole=L({"type":"array","prefixItems":[S(1,40),N(0,60),N(0,60)],"items":False,"minItems":3},1,40)),3,18))}
W('tempi.schema.json',tschema)

# ---------------------------------------------------------------- catalogo d'esempio
num=lambda a,b,p,u="",**k:{"tipo":"numero","min":a,"max":b,"predefinito":p,"unita":u,**k}
sc=lambda v,p,**k:{"tipo":"scelta","valori":v,"predefinito":p,**k}
par=lambda filtro,**k:{"tipo":"parte","fra":filtro,**k}
si=lambda p=False:{"tipo":"si_no","predefinito":p}
liv=lambda p:num(0,1,p)
ev=lambda tipo,d,prova,c=.02,persiste=True,suono=None,**k:{"tipo":tipo,"durata":d,"prova":prova,"cambia_min":c,"persiste":persiste,"suono":suono,**k}
VV=["avvicina","allontana","sorvola"]; cam={k:{} for k in VV}
cat={"versione":1,"impronta":"","estratto":True,
 "piani":{"intero":{"copre":.25},"medio":{"copre":.25},"macro":{"copre":.40},"sezione":{"copre":.40},"esploso":{"copre":.25},"panorama":{"copre":.15}},
 "luci":{"studio_nero":{"stato":"pronto","evoca":["meccanismo","materiale","forza"]},"luogo_tramonto":{"stato":"pronto","evoca":["volo","quota","viaggio"]},"studio_freddo":{"stato":"da_fare","evoca":["freddo","acqua","microscopio"]},"studio_caldo":{"stato":"da_fare","evoca":["corpo","calore","cucina"]},"luogo_giorno":{"stato":"da_fare","evoca":["citta","natura"]},"luogo_notte":{"stato":"da_fare","evoca":["cielo","luci","spazio"]}},
 "tinte":{"arancio":{"stato":"pronto","hex":"#ff5a12","evoca":["pressione","spinta","sforzo"]},"rosso":{"stato":"da_fare","hex":"#e5322d","evoca":["sangue","calore","pericolo"]},"giallo":{"stato":"da_fare","hex":"#ffc21a","evoca":["luce","elettricita","nervo"]},"verde":{"stato":"da_fare","hex":"#35c46a","evoca":["pianta","crescita"]},"ciano":{"stato":"da_fare","hex":"#25c7e8","evoca":["acqua","freddo","ghiaccio"]},"viola":{"stato":"da_fare","hex":"#9a6bff","evoca":["magnetismo","onda","chimica"]}},
 "eventi":{
  "avvicina":ev("camera",[.4,.7,1.5],"distanza_cala"),"allontana":ev("camera",[.6,1,2],"distanza_cresce"),"sorvola":ev("camera",[.6,1,2.5],"camera_si_sposta"),
  "zoom_scala":ev("camera",[.6,1.4,3],"soggetto_cambia",.2),
  "apre":ev("stato",[.8,1.5,2.5],"stato_cambia",suono="stacco",premette={"aperto":0}),"chiude":ev("stato",[.6,1.1,2],"stato_cambia",suono="stacco",premette={"aperto":1}),
  "seziona":ev("stato",[.5,.9,1.8],"stato_cambia"),"attraversa":ev("stato",[.7,1,2.5],"stato_cambia",suono="soffio",persiste=False,premette={"aria_intercapedine":0}),"scorre":ev("stato",[.8,1.5,3],"movimento",persiste=False),
  "riempie":ev("stato",[.6,1.2,2.5],"livello_sale",suono="soffio"),"svuota":ev("stato",[.6,1.2,2.5],"livello_scende",suono="soffio"),
  "conta":ev("stato",[.6,1.25,2.5],"numero_cresce"),"confronta":ev("stato",[.4,.6,1.5],"stato_cambia"),"trasforma":ev("stato",[.8,1.5,3],"stato_cambia",.05),
  "accende":ev("stato",[.3,.6,1.2],"stato_cambia"),"spinge":ev("stato",[.4,.6,1.2],"stato_cambia",suono="spinta",persiste=False),"carica":ev("stato",[.4,.8,1.5],"livello_sale",suono="spinta"),"scarica":ev("stato",[.4,.7,1.5],"livello_scende",premette={"sforzo":1}),
  "graffia":ev("stato",[.8,1.4,2.5],"stato_cambia",.003,suono="graffio"),"incrina":ev("stato",[.3,.55,1],"stato_cambia",suono="crepa"),"cede":ev("stato",[.5,.95,2],"stato_cambia",suono="scoppio"),"asciuga":ev("stato",[1,2.6,3.5],"livello_scende",premette={"appannamento":1}),
  "immerge":ev("stato",[.7,1.2,2.5],"stato_cambia",suono="acqua",premette={"immerso":0})},
 "costruttori":{}}
LV=["lastra.*"]
cat["costruttori"]["lastre"]={"stato":"pronto","dice":"lastre parallele una dietro l'altra: finestrini, vetri doppi, schermi, blindature","parole":["finestrino","vetro","schermo","blindato","strati"],"unita":"cm","scala_vera":True,"tinta_su":"aria e lastra sotto sforzo",
 "parametri":{"modello":sc(["finestrino_aereo","vetro_blindato","schermo_telefono"],"finestrino_aereo"),"foro":par(LV,facoltativo=True)},
 "modelli":{"finestrino_aereo":{"lastre":["graffi","mezzo","esterna"],"foro":"lastra.mezzo","ambienti":["vuoto","luogo"],"senza":[]},"vetro_blindato":{"lastre":["a","b","c","d","e"],"foro":None,"ambienti":["vuoto"],"senza":["foro","aria.*","cella","griglia","appannamento"]},"schermo_telefono":{"lastre":["vetro","tocco","schermo","retro"],"foro":None,"ambienti":["vuoto"],"senza":["foro","aria.*","cella","griglia","appannamento"]}},
 "parti":{
  "insieme":{"dice":"tutto l'oggetto","eventi":{**cam,"apre":{},"chiude":{},"seziona":{}}},
  "lastra.*":{"dice":"una lastra, col nome dato dal modello","eventi":{**cam,"accende":{},"confronta":{"con":par(LV)},"carica":{"sforzo":liv(1),"piega":si(False)},"scarica":{},"graffia":{"con_cosa":sc(["chiave"],"chiave")},"incrina":{},"cede":{}}},
  "foro":{"dice":"il foro nella lastra","eventi":{**cam,"accende":{}}},
  "aria.dentro":{"dice":"aria dal lato di chi guarda (+z)","eventi":{"riempie":{"livello":liv(1)},"svuota":{"livello":liv(.3)},"spinge":{"su":par(LV)},"attraversa":{"attraverso":par(["foro"])}}},
  "aria.fuori":{"dice":"aria dal lato opposto","eventi":{"riempie":{"livello":liv(1)},"svuota":{"livello":liv(.3)},"spinge":{"su":par(LV)}}},
  "aria.intercapedine":{"dice":"aria fra la lastra forata e la successiva","eventi":{"riempie":{"livello":liv(1)},"spinge":{"su":par(LV),"contro":par(["aria.dentro"],facoltativo=True)}}},
  "cella":{"dice":"un centimetro quadrato di lastra","eventi":{"accende":{}}},
  "griglia":{"dice":"tutti i centimetri quadrati","eventi":{"conta":{}}},
  "appannamento":{"dice":"velo di goccioline","eventi":{"riempie":{"livello":liv(1)},"asciuga":{}}}},
 "stati":{"aperto":liv(0),"aria_dentro":liv(1),"aria_fuori":liv(1),"aria_intercapedine":liv(0),"appannamento":liv(0)},
 "piani":["intero","medio","macro","sezione","esploso"],"ambienti":{"vuoto":["studio_nero","studio_freddo","studio_caldo"],"luogo":["luogo_tramonto"]},
 "ancore":["insieme","lastra.*","foro","aria.dentro","aria.fuori","aria.intercapedine","cella"],
 "misure":{"cella":{"unita":"cm","decimali":0},"foro":{"unita":"cm","decimali":1},"insieme":{"unita":"cm","decimali":0}},
 "esagera":{"carica.piega":"piega esagerata"},"non_sa":["mani e persone","lastre curve","vetro che cade a pezzi","fuoco"],
 "scheda_visiva":{"semplificato":["i granelli sono un segno della pressione, non molecole in scala","la flessione e' ingrandita"],"fonti":[],"controllata":None}}
cat["costruttori"]["aereo"]={"stato":"pronto","dice":"un tratto di fusoliera visto da fuori","parole":["aereo","cabina","fusoliera"],"unita":"cm","scala_vera":True,"tinta_su":"finestrini accesi","parametri":{},"modelli":{},
 "parti":{"fusoliera":{"dice":"la fiancata","eventi":cam},"finestrini":{"dice":"la fila di finestrini","eventi":{**cam,"accende":{}}}},"stati":{},"piani":["medio","panorama"],"ambienti":{"luogo":["luogo_tramonto"]},"ancore":["fusoliera","finestrini"],"misure":{},"esagera":{},"non_sa":["ali e motori","decollo","interno della cabina"],
 "scheda_visiva":{"semplificato":["fusoliera senza ali ne' coda"],"fonti":[],"controllata":None}}
cat["costruttori"]["vasca"]={"stato":"da_fare","dice":"una vasca d'acqua vista di lato, con un oggetto che galleggia o affonda","parole":["acqua","galleggia","affonda","ghiaccio"],"unita":"cm","scala_vera":True,"tinta_su":"acqua","parametri":{"oggetto":sc(["ghiaccio","legno","ferro"],"ghiaccio"),"densita_relativa":num(.05,20,.92)},"modelli":{},
 "parti":{"oggetto":{"dice":"il cubo","eventi":{**cam,"immerge":{},"accende":{},"trasforma":{"in":sc(["liquido"],"liquido")}}},"emersa":{"dice":"la parte del cubo sopra il pelo dell'acqua","eventi":{"accende":{},"confronta":{"con":par(["oggetto"])}}},"acqua":{"dice":"l'acqua","eventi":{"accende":{},"spinge":{"su":par(["oggetto"])}}}},
 "stati":{"immerso":liv(1)},"piani":["intero","medio","macro","sezione"],"ambienti":{"vuoto":["studio_nero","studio_freddo"]},"ancore":["oggetto","emersa","acqua"],"misure":{"oggetto":{"unita":"cm","decimali":0}},"esagera":{},"non_sa":["mare aperto","iceberg","bicchieri e bevande"],
 "scheda_visiva":{"semplificato":["onde piccole e regolari"],"fonti":[],"controllata":None}}
cat["costruttori"]["molecole"]={"stato":"da_fare","dice":"le stesse molecole in solido, liquido o gas","parole":["molecole","gela","fonde","vapore","ghiaccio"],"unita":"nm","scala_vera":False,"tinta_su":"i vuoti e i legami","parametri":{"sostanza":sc(["acqua"],"acqua"),"stato":sc(["solido","liquido","gas"],"liquido")},"modelli":{},
 "parti":{"tutte":{"dice":"tutte le molecole","eventi":{**cam,"zoom_scala":{"da":{"tipo":"parte_altro_soggetto"}},"scorre":{},"trasforma":{"in":sc(["solido","liquido","gas"],"solido")},"confronta":{"con":sc(["solido","liquido"],"liquido")}}},"legami":{"dice":"i legami fra le molecole","eventi":{"accende":{}}},"vuoti":{"dice":"i buchi della griglia di ghiaccio","eventi":{"accende":{}}},"scatola":{"dice":"una scatola uguale per i due stati","eventi":{"conta":{"confronto":sc(["solido_liquido"],"solido_liquido")}}}},
 "stati":{},"piani":["medio","macro"],"ambienti":{"vuoto":["studio_nero","studio_freddo"]},"ancore":["tutte","vuoti","scatola"],"misure":{},"esagera":{},"non_sa":["elettroni","reazioni chimiche","distanze in scala"],
 "scheda_visiva":{"semplificato":["molecole ingrandite rispetto ai vuoti","la griglia del ghiaccio deve essere esagonale, non cubica"],"fonti":[],"controllata":None}}
norm=lambda s:re.sub(r'[^a-z0-9à-öø-ÿ]','',unicodedata.normalize('NFC',s).lower())
taglia=lambda s:[p for p in re.split(r"\s+|(?<=['’])",s) if norm(p)]
cat['impronta']=hashlib.sha256(json.dumps({k:v for k,v in cat.items() if k!='impronta'},ensure_ascii=False,sort_keys=True,separators=(',',':')).encode()).hexdigest()[:16]
W('catalogo.esempio.json',cat)

def im(i,parola,parte,evento,prima,dopo,taglio,vista,arg=None,volta=1,nascondi=(),insieme=(),et=(),misura=None,**k):
    v=dict(zip(['piano','ambiente','lato','mossa'],vista.split()))
    return {"id":f"I{i}","parola":parola,"volta":volta,"parte":parte,"evento":evento,"argomenti":arg or {},"prima":prima,"dopo":dopo,"taglio":taglio,**k,"vista":v,"nascondi":list(nascondi),"insieme":[dict(zip(['parte','evento','argomenti','quando'],x)) for x in insieme],"etichette":[{"ancora":a,**({"fatto":t} if re.match(r'^S\d+$',t) else {"testo":t})} for a,t in et],"misura":misura}
def fr(i,righe,imm,fatti=(),detto=None):
    t=' '.join(righe).replace('*',''); return {"id":f"F{i}","testo":t,"detto":detto or t,"fatti":list(fatti),"sottotitoli":righe,"immagini":imm}
at=lambda i,causa,frasi,continua=True,stato=None:{"id":f"A{i}","causa":causa,"continua":continua,"stato":stato or {},"frasi":frasi}
fonte=lambda i,s,p,v,u,d,c,sito:{"id":i,"origine":"fonte","soggetto":s,"proprieta":p,"valore":v,"unita":u,"decimali":d,"condizione":c,"citazione":"","sito":sito,"verifica":"da_riaprire"}
calc=lambda i,s,p,v,u,d,conto,da:{"id":i,"origine":"calcolo","soggetto":s,"proprieta":p,"valore":v,"unita":u,"decimali":d,"conto":conto,"da":da}
G='finestrino.lastra.graffi'; ES='finestrino.lastra.esterna'; ME='finestrino.lastra.mezzo'; AD='finestrino.aria.dentro'; AF='finestrino.aria.fuori'; AI='finestrino.aria.intercapedine'; IN='finestrino.insieme'
pc,pf=75262.36,22632.04
fin={"versione":1,"id":"finestrino-001","catalogo":cat['impronta'],"formato":"verticale","lingua":"it","seme":41,"domanda":"Perché il finestrino dell'aereo ha un buco?","risposta":"Tiene a riposo la lastra di riserva","struttura":"smontaggio","aspetto":{"tinta":"arancio","luce":"studio_nero","ritmo":"normale"},
"fatti":[fonte("S1","finestrino di aereo di linea","numero di lastre",3,"lastre",0,"","https://gizmodo.com/why-is-there-a-hole-in-airplane-windows-1703660371"),
 fonte("S2","aria in cabina","pressione",pc,"Pa",0,"quota di cabina 2.438 m, limite di legge, atmosfera standard","https://www.law.cornell.edu/cfr/text/14/25.841"),
 fonte("S3","aria fuori","pressione",pf,"Pa",0,"quota 11.000 m, atmosfera standard","https://en.wikipedia.org/wiki/International_Standard_Atmosphere"),
 calc("S4","aria fuori","quota di quella in cabina",round(pf/pc,4),"",2,"rapporto",["S3","S2"]),
 calc("S5","lastra esterna","spinta su ogni m²",round(pc-pf,2),"Pa",0,"differenza",["S2","S3"]),
 calc("S6","lastra esterna","spinta su ogni cm²",round((pc-pf)/98066.5,4),"kg",2,"converti",["S5"])],
"soggetti":{"finestrino":{"costruttore":"lastre","parametri":{"modello":"finestrino_aereo","foro":"lastra.mezzo"}},"aereo":{"costruttore":"aereo","parametri":{}}},
"atti":[
 at(1,"non è un vetro solo, sono tre lastre con compiti diversi",[
  fr(1,["Perché il finestrino","dell'aereo ha un *buco*?"],[im(1,"finestrino",IN,"avvicina","finestrino intero, lontano","la lastra riempie lo schermo","frase","intero luogo tre_quarti entra"),im(2,"buco","finestrino.foro","avvicina","un puntino","il foro è enorme","no","macro luogo tre_quarti entra")]),
  fr(2,["Non è un vetro solo:","sono *tre lastre*,","una dietro l'altra."],[im(3,"tre",IN,"apre","un blocco solo","tre lastre staccate","frase","esploso vuoto fianco gira")],["S1"]),
  fr(3,["Quella che tocchi tu","serve solo","contro i *graffi*."],[im(4,"solo",G,"graffia","nessun segno","un graffio lungo, solo lì","frase","macro luogo tre_quarti entra",{"con_cosa":"chiave"})])],False),
 at(2,"in quota dentro c'è molta più aria che fuori, e spinge",[
  fr(4,["Ma lassù la cabina","è piena d'*aria*,","e fuori","ce n'è *molta meno*."],[im(5,"piena","aereo.finestrini","accende","finestrini spenti","dietro ogni finestrino c'è aria","frase","panorama luogo tre_quarti scorre"),im(6,"fuori",AF,"svuota","aria uguale dai due lati","fuori ne resta meno di un terzo","parola","sezione vuoto fianco entra",{"livello":{"fatto":"S4"}},nascondi=[G,ME],et=[(AD,"dentro"),(AF,"fuori")])],["S4"]),
  fr(5,["Quell'aria *spinge*:","più di *mezzo chilo*","su ogni","centimetro quadrato."],[im(7,"spinge",AD,"spinge","aria ferma","preme sulla lastra","no","sezione vuoto fianco entra",{"su":"lastra.esterna"},nascondi=[G,ME]),im(8,"mezzo","finestrino.cella","accende","un quadratino vuoto","una freccia lo preme","parola","macro vuoto tre_quarti entra",nascondi=[G,ME],et=[("finestrino.cella","S6")],misura={"quale":"finestrino.cella"},taglio_parola="più"),im(9,"ogni","finestrino.griglia","conta","uno solo","tutti quanti","no","intero vuoto tre_quarti esce",nascondi=[G,ME])],["S6"])]),
 at(3,"il foro porta la stessa pressione sui due lati della lastra di mezzo",[
  fr(6,["Il buco sta nella","lastra *di mezzo*,","e lascia","*passare* l'aria."],[im(10,"passare",AD,"attraversa","intercapedine vuota","si riempie dal foro","frase","macro vuoto fianco entra",{"attraverso":"foro"},nascondi=[G],insieme=[(AI,"riempie",{"livello":1},"dopo")])]),
  fr(7,["Così la pressione","è *uguale* sui due lati,","e quella lastra *riposa*."],[im(11,"uguale",AI,"spinge","nessuna freccia","frecce uguali sui due lati","frase","sezione vuoto fianco gira",{"su":"lastra.mezzo","contro":"aria.dentro"},nascondi=[G]),im(12,"riposa",ME,"scarica","accesa dallo sforzo","torna grigia: riposa","no","sezione vuoto fianco gira",nascondi=[G])])]),
 at(4,"lo sforzo va tutto alla lastra esterna, quella di mezzo è la riserva",[
  fr(8,["Tutta la *spinta*","arriva sull'ultima,","quella *esterna*."],[im(13,"spinta",ES,"carica","dritta e grigia","accesa e piegata in fuori","frase","sezione vuoto fianco esce",{"sforzo":1,"piega":True},nascondi=[G])]),
  fr(9,["E se si *rompe*?","Quella di mezzo è lì,","*pronta* a reggere."],[im(14,"rompe",ES,"incrina","lastra intera","crepa da parte a parte","frase","intero vuoto dietro entra",nascondi=[G]),im(15,"mezzo",ME,"carica","l'esterna si apre","quella di mezzo prende la spinta","parola","sezione vuoto fianco entra",{"sforzo":1,"piega":True},nascondi=[G],insieme=[(ES,"cede",{},"taglio")],et=[(ME,"riserva")],taglio_parola="Quella")])]),
 at(5,"quel foro tiene a riposo la riserva, e il vetro resta limpido",[
  fr(10,["Dal buco esce","anche l'*umidità*,","così il vetro","si appanna meno."],[im(16,"esce","finestrino.appannamento","asciuga","vetro appannato","si rivedono le nuvole","frase","medio luogo tre_quarti esce")]),
  fr(11,["Ecco a cosa serve","quel *buco*:","tiene a riposo","la lastra di *riserva*."],[im(17,"serve",IN,"chiude","lastre staccate","di nuovo un finestrino","frase","esploso vuoto tre_quarti gira"),im(18,"riserva",IN,"allontana","il foro enorme","la prima inquadratura","parola","intero luogo tre_quarti esce",taglio_parola="tiene")])],False,{"finestrino":{"appannamento":1}})]}
O_='vasca.oggetto'; M='molecole.tutte'; a,b=916.7,999.8
gh={"versione":1,"id":"ghiaccio-001","catalogo":cat['impronta'],"formato":"verticale","lingua":"it","seme":907,"domanda":"Perché il ghiaccio galleggia?","risposta":"Gelando, l'acqua si allarga e diventa più leggera","struttura":"salto_di_scala","aspetto":{"tinta":"ciano","luce":"studio_freddo","ritmo":"calmo"},
"fatti":[fonte("S1","ghiaccio","densità",a,"kg/m³",0,"0 °C, 1 atmosfera","https://en.wikipedia.org/wiki/Properties_of_water"),fonte("S2","acqua liquida","densità",b,"kg/m³",0,"0 °C, 1 atmosfera","https://en.wikipedia.org/wiki/Properties_of_water"),
 calc("S3","ghiaccio","densità rispetto all'acqua",round(a/b,4),"",2,"rapporto",["S1","S2"]),calc("S4","ghiaccio che galleggia","parte fuori dall'acqua",round((1-a/b)*100,2),"%",0,"complemento",["S3"]),calc("S5","acqua che gela","aumento di volume",round((b/a-1)*100,2),"%",0,"aumento",["S2","S1"])],
"soggetti":{"vasca":{"costruttore":"vasca","parametri":{"oggetto":"ghiaccio","densita_relativa":{"fatto":"S3"}}},"molecole":{"costruttore":"molecole","parametri":{"sostanza":"acqua","stato":"liquido"}}},
"atti":[
 at(1,"il ghiaccio è acqua, eppure non affonda",[
  fr(1,["Perché il ghiaccio","*galleggia*?"],[im(1,"galleggia",O_,"immerge","il cubo è sospeso sopra l'acqua","entra, risale e resta a galla","frase","intero vuoto davanti ferma")]),
  fr(2,["È acqua anche lui,","eppure *non affonda*."],[im(2,"affonda","vasca.emersa","accende","un cubo nell'acqua","si accende la punta che resta fuori","frase","macro vuoto basso scorre")])],False,{"vasca":{"immerso":0}}),
 at(2,"gelando le molecole si agganciano in una griglia piena di vuoti",[
  fr(3,["Il segreto è","nelle sue *molecole*."],[im(3,"molecole",M,"zoom_scala","il cubo grande","le molecole una per una","no","medio vuoto tre_quarti entra",{"da":"vasca.oggetto"})]),
  fr(4,["Da liquide *scivolano*","e stanno strette."],[im(4,"scivolano",M,"scorre","molecole vicine","scorrono una sull'altra","no","medio vuoto tre_quarti gira")]),
  fr(5,["Quando gelano,","si agganciano in una *griglia*","piena di *vuoti*."],[im(5,"griglia",M,"trasforma","ammassate e in disordine","una griglia ordinata","frase","medio vuoto davanti ferma",{"in":"solido"}),im(6,"vuoti","molecole.vuoti","accende","buchi che non si notano","i buchi si accendono","parola","macro vuoto davanti entra",et=[("molecole.vuoti","vuoto")])])],False),
 at(3,"le stesse molecole occupano più spazio, quindi pesano meno a parità di volume",[
  fr(6,["Le molecole sono le stesse,","ma lo *spazio* cresce."],[im(7,"spazio",M,"confronta","la griglia da sola","accanto al liquido è più grande","frase","medio vuoto alto esce",{"con":"liquido"},et=[(M,"S5")])],["S5"]),
  fr(7,["Così, a parità di spazio,","il ghiaccio *pesa meno*."],[im(8,"pesa","molecole.scatola","conta","due scatole uguali, vuote","in quella del ghiaccio ne entrano meno","frase","medio vuoto davanti ferma",{"confronto":"solido_liquido"})],["S3"])]),
 at(4,"l'acqua lo spinge su finché ne resta fuori una punta",[
  fr(8,["L'acqua lo *spinge* su,","e ne resta *fuori*","meno di un decimo."],[im(9,"spinge","vasca.acqua","spinge","il cubo è tutto sotto","l'acqua lo solleva","frase","sezione vuoto fianco ferma",{"su":"oggetto"}),im(10,"fuori","vasca.emersa","confronta","un cubo solo","la punta fuori contro tutto il resto","no","sezione vuoto fianco entra",{"con":"oggetto"},et=[("vasca.emersa","S4")])],["S4"]),
  fr(9,["Ecco perché resta a galla:","gelando, si *allarga*."],[im(11,"allarga",O_,"allontana","il cubo da vicino","la vasca intera, come all'inizio","frase","intero vuoto davanti esce")])],False)]}
W('esempio-finestrino.scena.json',fin); W('esempio-ghiaccio.scena.json',gh)

frasi=lambda s:[f for x in s['atti'] for f in x['frasi']]
# tempi veri della voce del campione: si riallineano ai pezzi di `testo`
import os
P='/tmp/claude-0/s/504466622366/scratchpad/campione/lavoro/voce/voce.json'
if os.path.exists(P):
    v=json.load(open(P)); out=[]
    for f,q in zip(frasi(fin),v['frasi']):
        car=[]
        for p,da,a in q['parole']:
            c=norm(p); car+=[(da+(a-da)*j/len(c),da+(a-da)*(j+1)/len(c)) for j in range(len(c))]
        n=0; w=[]
        for p in taglia(f['testo']):
            l=len(norm(p)); w.append([p,round(car[n][0],3),round(car[n+l-1][1],3)]); n+=l
        assert n==len(car),(f['id'],n,len(car)); out.append({"id":f['id'],"inizio":q['inizio'],"fine":q['fine'],"parole":w})
    W('esempio-finestrino.tempi.json',{"versione":1,"scena":fin["id"],"origine":"misurati","durata":round(v['durata'],3),"frasi":out})
t=.06; out=[]   # stima: 0,075 s a lettera + pause (solo per l'esempio)
for f in frasi(gh):
    i=t; w=[]
    for p in taglia(f['testo']):
        d=round(.05+.062*len(norm(p)),3); w.append([p,round(t,3),round(t+d,3)]); t+=d+(.18 if re.search(r'[,:;]$',p) else 0)
    out.append({"id":f['id'],"inizio":round(i,3),"fine":round(t,3),"parole":w}); t+=.42
W('esempio-ghiaccio.tempi.json',{"versione":1,"scena":gh["id"],"origine":"stima","durata":round(t+.1,3),"frasi":out})
