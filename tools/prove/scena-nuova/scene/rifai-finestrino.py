# Aggiorna la scena del finestrino (solo dati) e i tempi dalla voce misurata. python3 rifai-finestrino.py voce.json
import json,re,sys,os
D=os.path.dirname(os.path.abspath(__file__)); s=json.load(open(D+'/finestrino.scena.json')); V=json.load(open(sys.argv[1])); F={f['id']:f for a in s['atti'] for f in a['frasi']}
norm=lambda x:re.sub(r'[^a-z0-9à-öø-ÿ]','',x.lower()); taglia=lambda t:[p for p in re.split(r"\s+|(?<=['’])",t) if p and norm(p)]
def imm(parola,parte,evento,piano,ambiente,lato,mossa,prima,dopo,**k): return {'id':'','parola':parola,'volta':k.get('volta',1),'parte':parte,'evento':evento,'argomenti':k.get('arg',{}),'prima':prima,'dopo':dopo,'taglio':k.get('taglio','no'),**({'taglio_parola':k['tp']} if 'tp' in k else {}),'vista':{'piano':piano,'ambiente':ambiente,'lato':lato,'mossa':mossa},'nascondi':k.get('nasc',[]),'insieme':k.get('ins',[]),'etichette':k.get('et',[]),'misura':k.get('mis')}
P='finestrino.'; G=[P+'lastra.graffi']; et=lambda a,t:{'ancora':P+a,'testo':t}
F['F4']['immagini']=[imm('piena','aereo.cabina','riempie','intero','luogo','tre_quarti','entra',"cabina tagliata a meta', vuota",'aria fitta dentro, rada fuori',taglio='frase'),imm('fuori',P+'aria.fuori','svuota','sezione','vuoto','fianco','entra','aria uguale dai due lati','fuori ne resta meno di un terzo',arg={'livello':{'fatto':'S4'}},taglio='parola',nasc=G,et=[et('aria.dentro','dentro'),et('aria.fuori','fuori')])]
F['F5']['immagini']=[imm('spinge',P+'aria.dentro','spinge','sezione','vuoto','fianco','entra','aria ferma','preme sulla lastra, che si accende',arg={'su':'lastra.mezzo'},nasc=G),imm('mezzo',P+'cella','accende','macro','vuoto','tre_quarti','entra','un centimetro quadrato inciso nel vetro','un peso da mezzo chilo li sopra',arg={'peso':500},taglio='parola',tp='più',et=[{'ancora':P+'cella','fatto':'S6'}],mis={'quale':P+'cella'}),imm('ogni',P+'griglia','conta','intero','vuoto','tre_quarti','esce','uno solo','tutti: la lastra intera sotto le frecce',taglio='parola',tp='ogni',nasc=G+[P+'lastra.esterna'])]
F['F6']['immagini']=[imm('mezzo',P+'foro','accende','macro','vuoto','fianco','entra','lastra di mezzo sotto sforzo','un anello mostra il foro',taglio='frase',nasc=G,et=[et('foro','foro')]),imm('passare',P+'aria.dentro','attraversa','macro','vuoto','fianco','entra','intercapedine vuota','si riempie passando dal foro',arg={'attraverso':'foro'},nasc=G,ins=[{'parte':P+'aria.intercapedine','evento':'riempie','argomenti':{'livello':1},'quando':'dopo'}])]
F['F7']['immagini']=[imm('uguale',P+'aria.intercapedine','spinge','macro','vuoto','fianco','gira','spinta da un lato solo','spinte uguali: la lastra si spegne',arg={'su':'lastra.mezzo','contro':'aria.dentro'},taglio='frase',nasc=G),imm('riposa',P+'lastra.mezzo','scarica','macro','vuoto','fianco','gira','vetro ormai grigio','vetro limpido e fermo',nasc=G)]
an={'parte':P+'foro','evento':'accende','argomenti':{},'quando':'dopo'}; F['F2']['immagini'][0]['insieme']=[an]; F['F11']['immagini'][0]['insieme']=[{**an,'quando':'taglio'}]
F['F1']['immagini'][0]['insieme']=[{**an,'quando':'taglio'}]; F['F11']['immagini'][-1]['insieme']=[an]
i14,i15=F['F9']['immagini']; i14['insieme']=[{**an,'quando':'taglio'}]; i14.update(evento='incrina',argomenti={}); i14['vista']={'piano':'intero','ambiente':'vuoto','lato':'dietro','mossa':'entra'}
F['F1']['sottotitoli']=['Perché il finestrino',"dell'aereo ha un *buco*?"]; F['F3']['sottotitoli']=['Quella che *tocchi* tu','serve solo','contro i *graffi*.']; F['F4']['sottotitoli']=['Ma lassù la cabina',"è piena d'*aria*,",'e *fuori*',"ce n'è *molta meno*."]
n=0
for a in s['atti']:
    for f in a['frasi']:
        for m in f['immagini']: n+=1; m['id']=f'I{n}'
T=[]
for f,v in zip([f for a in s['atti'] for f in a['frasi']],V['frasi']):
    w=taglia(f['testo']); q=v['parole']; assert [norm(x) for x in w]==[norm(x[0]) for x in q],(w,q); T.append({'id':f['id'],'inizio':v['inizio'],'fine':v['fine'],'parole':[[x,round(y[1],3),round(y[2],3)] for x,y in zip(w,q)]})
json.dump(s,open(D+'/finestrino.scena.json','w'),ensure_ascii=False,indent=1); json.dump({'versione':1,'scena':s['id'],'origine':'misurati','durata':round(V['durata'],3),'frasi':T},open(D+'/finestrino.tempi.json','w'),ensure_ascii=False,indent=1)
