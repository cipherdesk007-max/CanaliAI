import json,numpy as np,soundfile as sf
y,s=sf.read('voce/voce.wav'); V=json.load(open('voce/voce.json')); f=V['frasi'][7]; g=V['frasi'][8]; a,_=sf.read('voce/p7/arriva-2.wav'); R=[r for r in json.load(open('voce/p7/r.json')) if 'arriva' in r[6] and r[3]==2][0]
a=a/np.sqrt(np.mean(a**2))*.09; n=int(.008*s); a[:n]*=np.linspace(0,1,n); a[-n:]*=np.linspace(1,0,n); i=round(f['inizio']*s); j=round(g['inizio']*s); y[i-20:j-40]=0; y[i:i+len(a)]=a; sf.write('voce/voce.wav',y,s)
p=f['inizio']; f.update(testo=R[6],fine=round(p+len(a)/s,3),presa=2,testo_ok=R[0],mos=R[1],parole=[[w,round(p+b,3),round(p+e,3)] for w,b,e in R[5]]); json.dump(V,open('voce/voce.json','w'),ensure_ascii=False,indent=1); print(f)
