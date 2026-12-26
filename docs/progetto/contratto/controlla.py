# Controllo di riferimento: schema + significato contro il catalogo. Uso: controlla.py catalogo scena tempi   |   controlla.py --prove
# Swift e pagina devono dare gli stessi codici sugli stessi file (vedi prove-sbagliate.json).
import json,sys,copy,re,math,fnmatch
from jsonschema import Draft202012Validator as D
import os; Q=os.path.dirname(os.path.abspath(__file__)); J=lambda f:json.load(open(f)); sys.argv[0]='x'
import unicodedata
norm=lambda s:re.sub(r'[^a-z0-9à-öø-ÿ]','',unicodedata.normalize('NFC',s).lower()); taglia=lambda s:[p for p in re.split(r"\s+|(?<=['’])",s) if norm(p)]
def controlla(cat,sc,te=None,pubblica=False):
    E=[]; e=lambda c,dove,che='',liv='blocca':E.append((liv,c,dove,che))
    for x in D(J(Q+'/scena.schema.json')).iter_errors(sc): e('forma_non_valida','/'.join(map(str,x.path)),x.message[:120])
    if E: return E
    if sc['catalogo']!=cat['impronta']: e('catalogo_diverso','catalogo'); return E
    F={}
    for f in sc['fatti']:
        if f['id'] in F: e('doppione',f['id'])
        if f['origine']=='calcolo':
            if any(x not in F for x in f['da']): e('fatto_ignoto',f['id']); continue
            a=[F[x]['valore'] for x in f['da']]; pc=100 if f['unita']=='%' else 1
            try: v={'somma':lambda:sum(a),'differenza':lambda:a[0]-a[1],'prodotto':lambda:math.prod(a),'rapporto':lambda:a[0]/a[1],'complemento':lambda:(1-a[0])*pc,'aumento':lambda:(a[0]/a[1]-1)*pc,'converti':lambda:a[0]/98066.5 if (F[f['da'][0]]['unita'],f['unita'])==('Pa','kg') else None}[f['conto']]()
            except (IndexError,ZeroDivisionError): v=None
            if v is None or abs(v-f['valore'])>abs(v)*.002: e('conto_sbagliato',f['id'],f"viene {v}")
        elif f['verifica']!='letta' or not f['citazione']: e('fatto_non_letto',f['id'],f['sito'],'blocca' if pubblica else 'avvisa')
        F[f['id']]=f
    fatto=lambda i,dove:F.get(i) or e('fatto_ignoto',dove,i)
    for k in ('tinta','luce'):
        v=cat['tinte' if k=='tinta' else 'luci'].get(sc['aspetto'][k])
        if not v: e('aspetto_ignoto',k,sc['aspetto'][k])
        elif v['stato']!='pronto': e('non_pronto',k,sc['aspetto'][k],'avvisa')
    def val(p,v,sog,dove):
        if isinstance(v,dict): f=fatto(v['fatto'],dove); v=f['valore'] if f else None
        if v is None: return
        t=p['tipo']; ok={'numero':lambda:type(v) in(int,float) and p['min']<=v<=p['max'],'si_no':lambda:type(v) is bool,'scelta':lambda:v in p['valori'],'parte':lambda:isinstance(v,str) and any(fnmatch.fnmatchcase(v,g) for g in p['fra']) and bool(trova(sog,v)),'parte_altro_soggetto':lambda:isinstance(v,str) and v.split('.')[0]!=sog and bool(spezza(v))}[t]()
        if not ok: e('argomento_non_valido',dove,str(v))
    def tutti(P,V,sog,dove):
        for k in V:
            if k not in P: e('argomento_non_valido',f'{dove}.{k}','sconosciuto')
            else: val(P[k],V[k],sog,f'{dove}.{k}')
        for k,p in P.items():
            if k not in V and 'predefinito' not in p and not p.get('facoltativo'): e('argomento_non_valido',f'{dove}.{k}','manca')
    C={n:cat['costruttori'].get(s['costruttore']) for n,s in sc['soggetti'].items()}
    mod=lambda n:C[n]['modelli'].get(sc['soggetti'][n]['parametri'].get('modello',C[n]['parametri'].get('modello',{}).get('predefinito')),{})
    def trova(n,p):
        c=C.get(n)
        if not c: return None
        if p.startswith('lastra.') and 'lastra.*' in c['parti']: return c['parti']['lastra.*'] if p[7:] in mod(n).get('lastre',[]) else None
        if any(fnmatch.fnmatchcase(p,g) for g in mod(n).get('senza',[])): return None
        return c['parti'].get(p)
    def spezza(p):
        n,r=p.split('.',1); q=trova(n,r); return (n,r,q) if q else None
    for n,s in sc['soggetti'].items():
        if not C[n]: e('costruttore_ignoto',n,s['costruttore']); continue
        if C[n]['stato']!='pronto': e('non_pronto',n,s['costruttore'],'avvisa')
        tutti(C[n]['parametri'],s['parametri'],n,f'soggetti.{n}')
    if any(x[0]=='blocca' and x[1]=='costruttore_ignoto' for x in E): return E
    ids=set(); prec=None; nfr=[]
    def evento(p,ev,A,dove):
        z=spezza(p)
        if not z: e('parte_ignota',dove,p); return None
        if ev not in cat['eventi']: e('evento_ignoto',dove,ev); return z
        if ev not in z[2]['eventi']: e('evento_non_ammesso',dove,f'{ev} su {p}; ammessi: '+', '.join(z[2]['eventi'])); return z
        tutti(z[2]['eventi'][ev],A,z[0],dove); return z
    for a in sc['atti']:
        for n,st in a['stato'].items():
            if n not in C: e('parte_ignota',a['id'],n)
            else: tutti({k:v for k,v in C[n]['stati'].items()},st,n,a['id']+'.stato')
        primo=True; ni=sum(len(f['immagini']) for f in a['frasi'])
        if not 1<=ni<=5: e('troppe_o_poche_immagini',a['id'],str(ni))
        elif not 2<=ni<=4: e('ritmo_atto',a['id'],str(ni),'avvisa')
        for f in a['frasi']:
            nfr.append(f); w=[norm(x) for x in taglia(f['testo'])]
            for i in f['fatti']: fatto(i,f['id'])
            if len(f['testo'].split())>(12 if len(nfr)==1 else 18): e('frase_lunga',f['id'])
            if f['sottotitoli'] and norm(''.join(f['sottotitoli']))!=norm(f['testo']): e('sottotitoli_diversi',f['id'])
            if re.search(r'\d',f['testo']) and not f['fatti']: e('numero_a_mano',f['id'])
            for m in f['immagini']:
                d=m['id']
                if d in ids: e('doppione',d)
                ids.add(d)
                if w.count(norm(m['parola']))<m['volta']: e('parola_non_trovata',d,m['parola'])
                if 'taglio_parola' in m and (m['taglio']!='parola' or norm(m['taglio_parola']) not in w): e('parola_non_trovata',d,m['taglio_parola'])
                z=evento(m['parte'],m['evento'],m['argomenti'],d)
                for x in m['insieme']: evento(x['parte'],x['evento'],x['argomenti'],d+'.insieme')
                if primo and m['taglio']=='no' and m['evento']!='zoom_scala': e('primo_senza_taglio',d)
                primo=False
                if prec==(m['parte'],m['evento']) : e('evento_ripetuto',d,liv='avvisa')
                prec=(m['parte'],m['evento'])
                for p in m['nascondi']:
                    if not spezza(p): e('parte_ignota',d,p)
                    elif p==m['parte']: e('soggetto_nascosto',d,p)
                if not z: continue
                c=C[z[0]]; amb=mod(z[0]).get('ambienti') or list(c['ambienti'])
                if m['vista']['piano'] not in c['piani']: e('piano_non_ammesso',d,m['vista']['piano'])
                if m['vista']['ambiente'] not in amb: e('ambiente_non_ammesso',d,m['vista']['ambiente'])
                an=lambda p:spezza(p) and any(fnmatch.fnmatchcase(p.split('.',1)[1],g) for g in C[p.split('.')[0]]['ancore'])
                for x in m['etichette']:
                    if not an(x['ancora']): e('ancora_ignota',d,x['ancora'])
                    if 'fatto' in x: fatto(x['fatto'],d)
                    elif re.search(r'\d',x['testo']): e('numero_a_mano',d,x['testo'])
                if m['misura']:
                    n,r=m['misura']['quale'].split('.',1)
                    if n not in C or r not in C[n]['misure'] or not C[n]['scala_vera']: e('misura_non_ammessa',d,m['misura']['quale'])
                    if 'fatto' in m['misura']: fatto(m['misura']['fatto'],d)
    if [f['id'] for f in nfr]!=[f'F{i+1}' for i in range(len(nfr))] or [a['id'] for a in sc['atti']]!=[f'A{i+1}' for i in range(len(sc['atti']))]: e('ordine_sbagliato','atti')
    if te is not None:
        for x in D(J(Q+'/tempi.schema.json')).iter_errors(te): e('forma_non_valida','tempi/'+'/'.join(map(str,x.path)),x.message[:120])
        if any(x[2].startswith('tempi/') for x in E): return E
        if te['scena']!=sc['id']: e('tempi_non_combaciano','scena')
        elif [f['id'] for f in te['frasi']]!=[f['id'] for f in nfr] or any([p[0] for p in t['parole']]!=taglia(f['testo']) for t,f in zip(te['frasi'],nfr)): e('tempi_non_combaciano','parole')
        else:
            u=0
            for f in te['frasi']:
                for p,da,al in f['parole']:
                    if da<u-1e-6 or al<=da: e('tempi_disordinati',f['id'],p)
                    u=da
            if u>te['durata']: e('tempi_disordinati','durata')
        if not 25<=te['durata']<=50: e('durata',str(te['durata']))
    return E
if __name__=='__main__':
    if sys.argv[1:]==['--prove']:
        cat=J(Q+'/catalogo.esempio.json'); male=0
        for n in ('finestrino','ghiaccio'):
            s,t=J(f'{Q}/esempio-{n}.scena.json'),J(f'{Q}/esempio-{n}.tempi.json'); E=controlla(cat,s,t); b=[x for x in E if x[0]=='blocca']; male+=bool(b)
            print(n,'BLOCCA' if b else 'valido',b,'avvisi:',sorted({x[1]+':'+x[2] for x in E if x[0]=='avvisa'}),'durata',t['durata'])
        for p in J(Q+'/prove-sbagliate.json'):
            s=J(f"{Q}/{p['base']}.scena.json"); t=J(f"{Q}/{p['base']}.tempi.json"); o={'scena':s,'tempi':t}; *k,u=p['dove']; x=o
            for i in k: x=x[i]
            x[u]=p['metti']
            c=sorted({x[1] for x in controlla(cat,s,t) if x[0]=='blocca'}); ok=c==p['attesi']; male+=not ok; print('ok ' if ok else 'NO ',p['nome'],c)
        sys.exit(bool(male))
    c,s,t=map(J,sys.argv[1:4]); E=controlla(c,s,t); [print(*x,sep=' | ') for x in E]; sys.exit(any(x[0]=='blocca' for x in E))
