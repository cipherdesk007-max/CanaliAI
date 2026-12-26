# Voce del campione: piu' prese per frase, si tiene la migliore; tempi delle parole misurati sull'audio (whisper), non stimati.
import json,re,difflib,numpy as np,soundfile as sf,librosa,warnings; warnings.filterwarnings("ignore")
from supertonic import TTS
from faster_whisper import WhisperModel
from speechmos import dnsmos
T='/tmp/claude-0/s/504466622366/scratchpad/tts/'; SR=44100; VOCE='M1'
F=json.load(open('copione.json'))['frasi']
VEL=[1.04,1.1,1.1,1.1,1.08,1.08,1.1,1.06,1.05,1.12,1.02]; PAUSA=[.42,.32,.36,.34,.42,.42,.40,.50,.42,.42,.75]
tts=TTS(model_dir=T+"models/supertonic-3",auto_download=False,intra_op_num_threads=2,inter_op_num_threads=1)
m=WhisperModel("small",device="cpu",compute_type="int8",cpu_threads=2)
n=lambda s:re.sub(r"[^\w]"," ",s.lower()).split(); st=tts.get_voice_style(voice_name=VOCE)
y=[np.zeros(int(.06*SR))]; pos=.06; out=[]
for i,t in enumerate(F):
    best=None
    for k in range(5):
        np.random.seed(300+k); a=np.asarray(tts.synthesize(t,voice_style=st,lang="it",total_steps=16,speed=VEL[i])[0]).squeeze(); a=librosa.effects.trim(a,top_db=42,frame_length=1024,hop_length=256)[0]
        b=librosa.resample(a,orig_sr=SR,target_sr=16000); sg=[w for s in m.transcribe(b,language="it",word_timestamps=True)[0] for w in s.words]
        ok=difflib.SequenceMatcher(None,n(t),n(" ".join(w.word for w in sg))).ratio(); q=dnsmos.run(np.pad(b,(0,max(0,32000-len(b)))).clip(-.99,.99),sr=16000)["ovrl_mos"]
        f,o,_=librosa.pyin(b,fmin=60,fmax=350,sr=16000,frame_length=1024); f=f[o]; p=float(np.std(12*np.log2(f/np.median(f))))
        v=(ok>.95, ok if ok<=.95 else q+.18*min(p,4.5))
        if best is None or v>best[0]: best=(v,k,ok,q,p,a,[(w.word.strip(),round(w.start,3),round(w.end,3)) for w in sg])
    _,k,ok,q,p,a,w=best; a=a/np.sqrt(np.mean(a**2))*.09; f=int(.008*SR); a[:f]*=np.linspace(0,1,f); a[-f:]*=np.linspace(1,0,f)
    d=len(a)/SR; out.append(dict(i=i,testo=t,inizio=round(pos,3),fine=round(pos+d,3),presa=k,testo_ok=round(ok,3),mos=round(float(q),2),intonazione=round(p,1),parole=[[x,round(pos+s,3),round(pos+e,3)] for x,s,e in w]))
    print(i,k,round(ok,2),round(float(q),2),round(p,1),round(pos,2),round(d,2),[(x,round(pos+s,2)) for x,s,e in w],flush=True)
    y+=[a,np.zeros(int(PAUSA[i]*SR))]; pos=sum(map(len,y))/SR
y=np.concatenate(y); sf.write('voce/voce.wav',y,SR); json.dump(dict(voce=VOCE,durata=len(y)/SR,frasi=out),open('voce/voce.json','w'),ensure_ascii=False,indent=1); print('durata',len(y)/SR)
