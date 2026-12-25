# Confronto oggettivo delle voci: errori di parola (whisper), qualita' DNSMOS, ampiezza dell'intonazione.
import json,re,sys,numpy as np,soundfile as sf,librosa,warnings; warnings.filterwarnings("ignore")
from supertonic import TTS
from faster_whisper import WhisperModel
from speechmos import dnsmos
import jiwer,copy
T='/tmp/claude-0/s/504466622366/scratchpad/tts/'
F=json.load(open('copione.json'))['frasi']; test=[F[i] for i in (0,1,4,8)]
tts=TTS(model_dir=T+"models/supertonic-3",auto_download=False,intra_op_num_threads=2,inter_op_num_threads=1)
m=WhisperModel("small",device="cpu",compute_type="int8",cpu_threads=2)
n=lambda s:re.sub(r"\s+"," ",re.sub(r"[^\w\s]"," ",s.lower())).strip()
def stile(v):
    if v!='F2F5': return tts.get_voice_style(voice_name=v)
    a=tts.get_voice_style(voice_name='F2'); b=tts.get_voice_style(voice_name='F5')
    for k in ('ttl','dp'): setattr(a,k,(getattr(a,k)*.7+getattr(b,k)*.3).astype(np.float32))
    return a
for v in ['F2F5','F2','F1','F4','F5','M1','M2','M3','M5']:
    st=stile(v); W=[];Q=[];P=[];D=[]
    for i,t in enumerate(test):
        np.random.seed(7); a=np.asarray(tts.synthesize(t,voice_style=st,lang="it",total_steps=12,speed=1.1)[0]).squeeze(); a=librosa.effects.trim(a,top_db=42)[0]
        b=librosa.resample(a,orig_sr=44100,target_sr=16000); h=" ".join(s.text for s in m.transcribe(b,language="it")[0]); W.append(jiwer.wer(n(t),n(h)))
        Q.append(dnsmos.run(np.pad(b,(0,max(0,32000-len(b)))).clip(-.99,.99),sr=16000)["ovrl_mos"]); f,o,_=librosa.pyin(b,fmin=60,fmax=450,sr=16000,frame_length=1024); f=f[o]; P.append(np.std(12*np.log2(f/np.median(f)))); D.append(len(a)/44100)
    print(f"{v:5s} WER {np.mean(W):.3f} MOS {np.mean(Q):.2f} intonazione {np.mean(P):.1f}st durata {sum(D):.1f}s",flush=True)
