import numpy as np, soundfile as sf, librosa, warnings, re, difflib, subprocess; warnings.filterwarnings("ignore")
from supertonic import TTS
from speechmos import dnsmos
from transformers import pipeline
asr=pipeline("automatic-speech-recognition","openai/whisper-small")
tts=TTS(model_dir="models/supertonic-3",auto_download=True,intra_op_num_threads=3,inter_op_num_threads=1); sr=44100
st=tts.get_voice_style(voice_name="F2")
norm=lambda t: re.sub(r"[^\w ]"," ",re.sub(r"<\w+>","",t).lower().replace("5","cinque").replace("100","cento")).split()
def trim(a):
    y,_=librosa.effects.trim(a,top_db=42,frame_length=1024,hop_length=256); return y
def best(t,speed,steps,n):
    out=[]
    for k in range(n):
        np.random.seed(100+k)
        a=trim(np.asarray(tts.synthesize(t,voice_style=st,lang="it",total_steps=steps,speed=speed)[0]).squeeze())
        b=librosa.resample(a,orig_sr=sr,target_sr=16000)
        r=asr({"raw":b.copy(),"sampling_rate":16000},generate_kwargs={"language":"it","task":"transcribe"})["text"]
        ok=difflib.SequenceMatcher(None,norm(t),norm(r)).ratio()
        f0,v,_=librosa.pyin(b,fmin=90,fmax=450,sr=16000,frame_length=1024); f=f0[v]; sp=float(np.std(12*np.log2(f/np.median(f))))
        m=dnsmos.run(np.pad(b,(0,max(0,16000*2-len(b)))).clip(-.99,.99),sr=16000)["ovrl_mos"]
        out.append((ok>0.93, m+0.25*min(sp,4.5), ok,sp,m,k,a))
    out.sort(key=lambda x:(x[0],x[1]) if x[0] else (x[0],x[2]),reverse=True); x=out[0]
    print(f"  {t[:45]!r} presa {x[5]} testo {x[2]:.2f} intonazione {x[3]:.1f}st qualita {x[4]:.2f}",flush=True); return x[6]
def build(name,parts,steps=16,n=3):
    print(name,flush=True); y=[np.zeros(int(.08*sr))]
    for t,sp,g in parts: y+= [best(t,sp,steps,n), np.zeros(int(g*sr))]
    sf.write(f"umana/{name}.wav",np.concatenate(y),sr)
0 and build("A",[("Questo trucco ti fa risparmiare cento euro al mese,",1.08,.16),("e quasi nessuno lo conosce!",1.0,.38),
 ("<breath> Bastano cinque minuti per attivarlo dal telefono.",1.16,.34),("<breath> Guarda fino alla fine,",1.05,.2),
 ("perché il terzo passaggio è quello che cambia davvero tutto.",1.02,.2)])
build("B",[("Allora, senti questa.",1.12,.3),("Con un trucco semplicissimo risparmi cento euro al mese.",1.1,.22),("E quasi nessuno lo conosce!",1.0,.4),
 ("<breath> Ci metti cinque minuti, dal telefono. Tutto qui.",1.14,.36),("<breath> Però resta fino alla fine, eh?",1.1,.24),
 ("Perché il terzo passaggio... è quello che cambia davvero tutto.",1.0,.2)])
