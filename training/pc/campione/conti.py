import json,sys,numpy as np
from PIL import Image,ImageFilter,ImageDraw,ImageFont
G=sys.argv[1]; Q=json.load(open('grezzi.json')); T=json.load(open(G+'/tempi.json')); V=json.load(open('voce/voce.json')); cop=json.load(open('copione.json'))
def mis(f):
    im=Image.open(f).convert('RGB').resize((450,800),Image.LANCZOS); a=np.asarray(im).astype(float)/255; l=a@[.2126,.7152,.0722]; g=Image.fromarray((l*255).astype('uint8')); med=np.asarray(g.filter(ImageFilter.MedianFilter(3))).astype(float)/255; m=l>.03
    mx=a.max(2);mn=a.min(2);s=(mx-mn)/np.maximum(mx,1e-6); r,gg,b=a[...,0],a[...,1],a[...,2]; ar=(r>.5)&(r>gg*1.6)&(gg>b*1.2)
    return {'scintille_per_mille':round(float(((l-med)>.12)[m].mean()*1000),2),'neri_5pc':round(float(np.percentile(l,5)),3),'bianchi_bruciati_pc':round(float((mn>.985).mean()*100),2),'arancio_pc':round(float(ar.mean()*100),1)}
LUOGO={0,3,11,13}; out=[]; C=[x for x in T['tutte'] if x['conta']]
for r,x in zip(Q['R'],C):
    d={'n':r['n'],'parola':r['parola'],'evento':r['evento'].rstrip('2'),'istante':r['istante'],'copertura_pc':round(r['copertura']*100,1),'minimo_pc':x['copre']*100,'copertura_ok':r['copertura']>=x['copre'],'cambia_pc':round(r['cambia']*100,1),'confronto':r['confronto'],'evento_avvenuto':r['cambia']>.004,**mis(f"{G}/f/m{r['n']:02d}.jpg")}
    d['scintille_ok']=d['scintille_per_mille']<6; d['neri_ok']=d['neri_5pc']<(.15 if x['piano'] in LUOGO else .05); out.append(d)
sov=fuori=0; el=set(); righ=[]
for t,L in Q['T']:
    for i,a in enumerate(L):
        if a['y0']<288 or a['y1']>1248 or a['x0']<0 or a['x1']>1080: fuori+=1; el.add((t,a['testo']))
        if a['tipo']=='righello': righ.append(abs(a['cm']-a['vero'])/a['vero']*100)
        for b in L[i+1:]:
            if a['x0']<b['x1'] and b['x0']<a['x1'] and a['y0']<b['y1'] and b['y0']<a['y1']: sov+=1; el.add((t,a['testo'],b['testo']))
J={'immagini':out,'numero_immagini':len(out),'durata_s':T['durata'],'testi':{'istanti_controllati':len(Q['T']),'sovrapposti':sov,'fuori_fascia_288_1248':fuori,'quali':sorted(map(str,el))[:12]},'righello':{'errore_max_pc':round(max(righ),3),'misura':'1 cm'},'stato_solo_da_t':Q['puro'],
 'pressione':{'cabina_Pa':75262,'fuori_Pa':22632,'kg_per_cm2':round((T['pa']['cabina']-T['pa']['fuori'])/98066.5,3) if T.get('pa') else None,'fuori_su_dentro':round(22632/75262,3)}}
try: J['audio']={k:v for k,v in json.load(open(G+'/audio.json')).items()}
except Exception as e: pass
J['tutto_ok']=all(d['copertura_ok'] and d['evento_avvenuto'] and d['scintille_ok'] and d['neri_ok'] for d in out) and sov==0 and fuori==0 and all(Q['puro']['uguali']); json.dump(J,open(G+'/conti.json','w'),ensure_ascii=False,indent=1)
for d in out: print(d['n'],d['parola'],d['evento'],d['istante'],'cop',d['copertura_pc'],'cambia',d['cambia_pc'],'scint',d['scintille_per_mille'],'neri',d['neri_5pc'],'bruc',d['bianchi_bruciati_pc'],'' if d['copertura_ok'] and d['evento_avvenuto'] and d['scintille_ok'] and d['neri_ok'] else '<<<')
print(J['testi'],J['righello'],J['stato_solo_da_t'],J['pressione'])
# fogli
n=len(C); col=6; w,h=360,640; rg=-(-n//col); f1=ImageFont.truetype('pagina_font.ttf',22) if __import__('os').path.exists('pagina_font.ttf') else ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',19)
def testo(d,x,y,s,w):
    r='';yy=y
    for p in s.split():
        if d.textlength(r+' '+p,font=f1)>w and r: d.text((x,yy),r,font=f1,fill='#eee'); yy+=25; r=p
        else: r=(r+' '+p).strip()
    d.text((x,yy),r,font=f1,fill='#eee')
fr=cop['frasi'] if isinstance(cop,dict) else cop; fr=[z if isinstance(z,str) else z.get('testo') or z.get('frase') for z in fr]
for nome,pre,sotto in (('foglio','',1),('muto','m',0)):
    H=h+(110 if sotto else 0)+8; S=Image.new('RGB',(col*(w+8)+8,rg*H+8),'#1b1b1d'); d=ImageDraw.Draw(S)
    for i,x in enumerate(C):
        X=8+(i%col)*(w+8); Y=8+(i//col)*H; S.paste(Image.open(f"{G}/f/{pre}{i+1:02d}.jpg").resize((w,h),Image.LANCZOS),(X,Y))
        if sotto: testo(d,X+4,Y+h+8,f"{i+1}. {fr[x['frase']]}",w-10)
    S.save(f'{G}/{nome}.png')
