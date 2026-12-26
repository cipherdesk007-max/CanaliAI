# Voce + musica 19 dB sotto + suoni solo dove succede qualcosa; -14 LUFS, picco reale <= -1.5 dBTP. python monta_linea.py <cartella con linea.json> <scena.json> <cartella voce>
# I suoni nascono dagli eventi della scena (tipo di evento -> suono), non dal singolo video.
import sys,json,subprocess,numpy as np,soundfile as sf,pyloudnorm as pl,librosa
from scipy.ndimage import uniform_filter1d
from scipy.signal import butter,sosfilt,resample_poly
G,SC,VO=sys.argv[1:4]; Q=__import__('os').path.dirname(__import__('os').path.abspath(__file__)); SR=48000; T=json.load(open(f'{G}/linea.json')); D=T['durata']; N=round(D*SR)
v,sr=sf.read(f'{VO}/voce.wav'); v=v if v.ndim==1 else v.mean(1); v=librosa.resample(v,orig_sr=sr,target_sr=SR); v=np.pad(v,(0,max(0,N-len(v))))[:N]
bp=lambda x,a,b,o=2:sosfilt(butter(o,[a,b],'bandpass',fs=SR,output='sos'),x); hp=lambda x,a,o=2:sosfilt(butter(o,a,'highpass',fs=SR,output='sos'),x); lp=lambda x,a,o=2:sosfilt(butter(o,a,'lowpass',fs=SR,output='sos'),x)
v=hp(v,75); J=json.load(open(f'{VO}/voce.json')); json.dump([f['inizio'] for f in J['frasi']],open(f'{G}/inizi.json','w'))
print(subprocess.run(['node',f'{Q}/musica.js',str(D),f'{G}/m.f32','documentary','mysterious','7',f'{G}/inizi.json'],capture_output=True,text=True).stdout)
m=np.fromfile(f'{G}/m.f32',np.float32).reshape(-1,2)[:N].astype(float); m=np.pad(m,((0,N-len(m)),(0,0)))
M=pl.Meter(SR); lv=M.integrated_loudness(v); st=np.stack([v,v],1)
R=np.random.default_rng(5); S=np.zeros((N+SR*4,2)); lista=[]
ar=lambda n:np.arange(n)/SR
def metti(t,x,db,pan=0.,nome=''):
    x=np.asarray(x,float); w=1024; e=np.sqrt(max(uniform_filter1d(x*x,w).max(),0)+1e-12); x=x/e*10**((lv+db)/20); i=int(t*SR); 
    if i<0: x=x[-i:]; i=0
    n=min(len(x),len(S)-i); S[i:i+n,0]+=x[:n]*np.cos((pan+1)*np.pi/4)*1.414; S[i:i+n,1]+=x[:n]*np.sin((pan+1)*np.pi/4)*1.414; lista.append([round(t,2),nome,db])
def vetro(f,d=.35):  # lastra che si stacca o si appoggia: tonfo corto + due parziali di acrilico
    t=ar(int(d*SR)); x=np.sin(2*np.pi*f*t)*np.exp(-t*34)+.5*np.sin(2*np.pi*f*2.76*t)*np.exp(-t*52)+.9*np.sin(2*np.pi*150*t)*np.exp(-t*38); return x*np.minimum(1,t*1500)+.25*bp(R.normal(size=len(t)),1500,6000)*np.exp(-t*160)
def aria(d,a,b,att,coda,mod=0.):
    n=int(d*SR); t=ar(n); x=R.normal(size=n); k=np.clip(t/d,0,1); x=bp(x,a,b); e=np.minimum(1,t/att)*np.minimum(1,(d-t)/coda); return x*e**1.5*(1+mod*lp(R.normal(size=n),7)*25)
def tonfo(d=.5,f=52): t=ar(int(d*SR)); return np.sin(2*np.pi*(f*t+ (1-np.exp(-t*30))*2.2))*np.exp(-t*9)*np.minimum(1,t*400)+.12*lp(R.normal(size=len(t)),500)*np.exp(-t*30)
def graffio(d):
    n=int(d*SR); t=ar(n); g=np.repeat(R.uniform(.35,1,int(d*95)+2),SR//95+1)[:n]; g=lp(g,160); x=bp(R.normal(size=n),2600,7600)*g+.35*bp(R.normal(size=n),900,1500)*g; return x*np.minimum(1,t/.05)*np.minimum(1,(d-t)/.12)
def crepa():
    n=int(1.1*SR); t=ar(n); x=np.zeros(n)
    for a,k in [(0,1.)]+[(float(z),float(R.uniform(.12,.5))) for z in np.sort(R.exponential(.16,22))]:
        i=int(a*SR); 
        if i<n-10: u=ar(n-i); f=R.uniform(1800,5200); x[i:]+=k*(hp(R.normal(size=n-i),1500)*np.exp(-u*R.uniform(120,300))+.4*np.sin(2*np.pi*f*u)*np.exp(-u*90))
    return x+.8*np.sin(2*np.pi*85*t)*np.exp(-t*22)
IM={i['id']:i for a in json.load(open(SC))['atti'] for f in a['frasi'] for i in f['immagini']}; P=T['piani']; fuori=lambda i:'fuori' in i['parte'] or 'cabina' in i['parte']
def spinta(t,db,pan): metti(t+.1,tonfo(.45,56),db,pan,'spinta')
# rumore d'ambiente: sottile ma sempre presente, cosi' le pause non sono mai vuote; piu' forte nei piani girati "sul posto"
x=aria(D,120,700,.3,.6); metti(0,x,-14.5,0,'fondo della stanza')
for p in P:
    if p['ambiente']=='luogo': metti(max(0,p['da']-.05),aria(p['a']-p['da']+.1,140,900,.15,.25),-22,0,'vento sul posto')
for z in T['immagini']:
    i=IM[z['id']]; e=i['evento']; t=z['parola_a']; fine=next(p for p in P if p['n']==z['piano'])['a']; d=min(1.8,max(.4,fine-t))
    if e in('apre','chiude'):
        for k,(dt,f,pn) in enumerate([(.12,610,-.4),(.42,540,0),(.72,480,.4)]): metti(t+dt,vetro(f),-15,pn,'pezzi che si staccano' if e=='apre' else 'pezzi che tornano')
    elif e=='graffia': metti(t,graffio(max(.7,z['istante']-t+.2)),-18,.1,'graffio')
    elif e in('riempie','svuota'): metti(t,aria(d,300,2400,.25,d*.5),-18,.3,'aria che si sposta')
    elif e=='attraversa': metti(t,aria(d+.6,900,5200,.12,.8,.3),-18,.1,'aria nel foro')
    elif e=='spinge': spinta(t,-11,0)
    elif e=='accende': metti(t,vetro(880,.2),-17,0,'si accende')
    elif e=='conta':
        for k in range(16): metti(t+.1+.95*(k/16)**.6,vetro(700+k*22,.12),-22,(k%5-2)/3,'conta' if not k else '')
    elif e in('carica','scarica'): a=ar(int(1.2*SR)); metti(t,(np.sin(2*np.pi*(58*a+4*np.sin(2*np.pi*1.7*a)/6))+.35*bp(R.normal(size=len(a)),160,420))*np.sin(np.pi*np.minimum(1,a/1.2))**1.2,-16,.2,'sforzo')
    elif e=='incrina': metti(t,crepa(),-8,0,'crepa')
    elif e=='asciuga': metti(t,aria(max(1.2,d),1200,4200,.5,.6),-23,0,'umidita che esce')
    for q in i['insieme']:
        if q['evento']=='cede': metti(next(p for p in P if p['n']==z['piano'])['da'],aria(1.3,250,3800,.04,1.),-15,.4,'cede')
S=S[:N]
# musica: 19 dB sotto la voce mentre si parla, piu' un'incavatura dove vive la voce
att=lp(np.abs(v),12); on=(att>10**((lv-22)/20)).astype(float); on=np.clip(uniform_filter1d(on,int(.1*SR))*1.3,0,1)
m=m*(10**((lv-19-M.integrated_loudness(m))/20)); m*= (10**((11*(1-on))/20))[:,None]*np.minimum(1,(D-ar(N))/.35)[:,None]; m*=10**((lv-19-M.integrated_loudness(m[on>.5]))/20)
giu=1-.75*on[:,None]; x=st+m+S*giu
def limita(x,tetto=10**(-1.6/20)):
    up=np.abs(resample_poly(x,4,1,axis=0)).max(1).reshape(-1,4).max(1)[:len(x)]; w=int(.005*SR); from scipy.ndimage import maximum_filter1d,uniform_filter1d
    g=np.minimum(1,tetto/np.maximum(up,1e-9)); g=-maximum_filter1d(-g,2*w+1); g=uniform_filter1d(g,w); return x*g[:,None]
for _ in range(4): y=limita(x); d=-14-M.integrated_loudness(y); x=x*10**(d/20)
y=limita(x); pk=20*np.log10(np.abs(resample_poly(y,4,1,axis=0)).max())
sf.write(f'{G}/audio.wav',y,SR,subtype='PCM_24'); Z={'lufs':round(M.integrated_loudness(y),2),'picco_dbtp':round(float(pk),2),'musica_sotto_la_voce_db':round(lv-M.integrated_loudness(m[on>.5]),2),'suoni':[z for z in lista if z[1]]}
json.dump(Z,open(f'{G}/audio.json','w'),ensure_ascii=False,indent=1); print({k:Z[k] for k in list(Z)[:3]})
