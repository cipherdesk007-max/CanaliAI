# Voce + musica 19 dB sotto + suoni solo dove succede qualcosa; -14 LUFS, picco reale <= -1.5 dBTP. python monta.py giro0
import sys,json,subprocess,numpy as np,soundfile as sf,pyloudnorm as pl,librosa
from scipy.ndimage import uniform_filter1d
from scipy.signal import butter,sosfilt,resample_poly
G=sys.argv[1]; Q='/tmp/claude-0/s/504466622366/scratchpad/campione/lavoro'; SR=48000; T=json.load(open(f'{G}/tempi.json')); D=T['durata']; N=round(D*SR)
v,sr=sf.read(f'{Q}/voce/voce.wav'); v=v if v.ndim==1 else v.mean(1); v=librosa.resample(v,orig_sr=sr,target_sr=SR); v=np.pad(v,(0,max(0,N-len(v))))[:N]
bp=lambda x,a,b,o=2:sosfilt(butter(o,[a,b],'bandpass',fs=SR,output='sos'),x); hp=lambda x,a,o=2:sosfilt(butter(o,a,'highpass',fs=SR,output='sos'),x); lp=lambda x,a,o=2:sosfilt(butter(o,a,'lowpass',fs=SR,output='sos'),x)
v=hp(v,75); J=json.load(open(f'{Q}/voce/voce.json')); json.dump([f['inizio'] for f in J['frasi']],open(f'{Q}/suono/inizi.json','w'))
print(subprocess.run(['node',f'{Q}/suono/musica.js',str(D),f'{Q}/suono/m.f32','documentary','mysterious','7',f'{Q}/suono/inizi.json'],capture_output=True,text=True).stdout)
m=np.fromfile(f'{Q}/suono/m.f32',np.float32).reshape(-1,2)[:N].astype(float); m=np.pad(m,((0,N-len(m)),(0,0)))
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
I={ (x['piano'],x['evento']):x for x in T['tutte'] }; P=T['tagli']
q=lambda p,e:I[(p,e)]['da']
metti(0,aria(2.1,180,900,.15,1.2),-21,0,'vento della cabina')
for i,(dt,f,p) in enumerate([(.12,610,-.4),(.45,540,0),(.8,480,.4)]): metti(q(1,'apre')+dt,vetro(f),-15,p,'lastra che si stacca')
g=I[(2,'graffia')]; metti(g['da'],graffio(g['durata']),-18,.1,'graffio')
metti(P[3],aria(P[4]-P[3],70,520,.12,.25,.5),-15,.2,'vento fuori')
metti(q(4,'riempie'),aria(1.3,300,2400,.25,.8),-19,.5,'aria che esce')
metti(q(4,'spinge')+.12,tonfo(),-10,0,'spinta')
metti(q(5,'accende'),vetro(880,.2),-16,0,'un centimetro'); o=I[(5,'accende2')]['da']
for k in range(16): metti(o+.12+1.05*(k/16)**.6,vetro(700+k*22,.12),-22,(k%5-2)/3,'')
a=I[(6,'attraversa')]; metti(a['da'],aria(a['durata']+.9,900,5200,.12,.9,.3),-18,.1,'aria nel foro')
metti(q(7,'spinge')+.1,tonfo(.35,64),-15,-.4,'spinta da sinistra'); metti(q(7,'spinge')+.1,tonfo(.35,64),-15,.4,'spinta da destra')
c=I[(8,'carica')]; t=ar(int(1.2*SR)); metti(c['da'],(np.sin(2*np.pi*(58*t+4*np.sin(2*np.pi*1.7*t)/6))+.35*bp(R.normal(size=len(t)),160,420))*np.sin(np.pi*np.minimum(1,t/1.2))**1.2,-17,.2,'lastra sotto sforzo')
metti(q(9,'incrina'),crepa(),-8,0,'crepa')
metti(P[10],aria(1.3,250,3800,.04,1.),-15,.5,'aria che scappa'); metti(q(10,'carica')+.2,tonfo(.6,48),-9,-.1,'quella di mezzo regge')
z=I[(11,'asciuga')]; metti(z['da'],aria(z['durata'],1200,4200,.8,1.3),-25,0,'umidita che esce')
for i,(dt,f,p) in enumerate([(.45,500,-.3),(.8,610,.3)]): metti(q(12,'chiude')+dt,vetro(f),-14,p,'lastra che torna')
metti(P[13],aria(D-P[13],180,900,.4,1.2),-22,0,'vento della cabina')
S=S[:N]
# musica: 19 dB sotto la voce mentre si parla, piu' un'incavatura dove vive la voce
att=lp(np.abs(v),12); on=(att>10**((lv-22)/20)).astype(float); on=np.clip(uniform_filter1d(on,int(.3*SR))*3,0,1)
m=m*(10**((lv-19-M.integrated_loudness(m))/20)); m*= (10**((3*(1-on))/20))[:,None]*np.minimum(1,(D-ar(N))/.9)[:,None]; m*=10**((lv-19-M.integrated_loudness(m[on>.5]))/20)
giu=1-.35*on[:,None]; x=st+m+S*giu
def limita(x,tetto=10**(-1.6/20)):
    up=np.abs(resample_poly(x,4,1,axis=0)).max(1).reshape(-1,4).max(1)[:len(x)]; w=int(.005*SR); from scipy.ndimage import maximum_filter1d,uniform_filter1d
    g=np.minimum(1,tetto/np.maximum(up,1e-9)); g=-maximum_filter1d(-g,2*w+1); g=uniform_filter1d(g,w); return x*g[:,None]
for _ in range(4): y=limita(x); d=-14-M.integrated_loudness(y); x=x*10**(d/20)
y=limita(x); pk=20*np.log10(np.abs(resample_poly(y,4,1,axis=0)).max())
sf.write(f'{G}/audio.wav',y,SR,subtype='PCM_24'); Z={'lufs':round(M.integrated_loudness(y),2),'picco_dbtp':round(float(pk),2),'musica_sotto_la_voce_db':round(lv-M.integrated_loudness(m[on>.5]),2),'suoni':[z for z in lista if z[1]]}
json.dump(Z,open(f'{G}/audio.json','w'),ensure_ascii=False,indent=1); print({k:Z[k] for k in list(Z)[:3]})
