import json,re,difflib,numpy as np,soundfile as sf,librosa,warnings; warnings.filterwarnings("ignore")
from supertonic import TTS
from faster_whisper import WhisperModel
from speechmos import dnsmos
T='/tmp/claude-0/s/504466622366/scratchpad/tts/'; SR=44100; t="Tutta la spinta finisce sull'ultima, quella esterna."
tts=TTS(model_dir=T+"models/supertonic-3",auto_download=False,intra_op_num_threads=2,inter_op_num_threads=1); m=WhisperModel("small",device="cpu",compute_type="int8",cpu_threads=2); st=tts.get_voice_style(voice_name='M1'); n=lambda s:re.sub(r"[^\w]"," ",s.lower()).split()
import os; os.makedirs('voce/p7',exist_ok=True); R=[]
import sys
for t,v in [("Tutta la spinta arriva sull'ultima, quella esterna.",1.04),("Tutta la spinta la prende l'ultima, quella esterna.",1.04),("La spinta la prende tutta l'ultima, quella esterna.",1.04)]:
  for k in range(4):
    np.random.seed(700+k); a=np.asarray(tts.synthesize(t,voice_style=st,lang="it",total_steps=16,speed=v)[0]).squeeze(); a=librosa.effects.trim(a,top_db=42,frame_length=1024,hop_length=256)[0]; b=librosa.resample(a,orig_sr=SR,target_sr=16000)
    # due ascolti: da sola e con silenzio attorno
    W=[]; oks=[]
    for x in (b,np.pad(b,(8000,12000))):
        w=[w for s in m.transcribe(x,language="it",word_timestamps=True)[0] for w in s.words]; oks.append(difflib.SequenceMatcher(None,n(t),n(" ".join(z.word for z in w))).ratio()); W.append([[z.word.strip(),round(z.start,3),round(z.end,3)] for z in w])
    q=dnsmos.run(np.pad(b,(0,max(0,32000-len(b)))).clip(-.99,.99),sr=16000)["ovrl_mos"]; sf.write(f'voce/p7/{t.split()[3]}-{k}.wav',a,SR); R.append((min(oks),round(float(q),2),v,k,round(len(a)/SR,3),W[0],t)); print(R[-1][:5],[w[0]+f'@{w[1]}' for w in W[0]],flush=True)
json.dump(R,open('voce/p7/r.json','w'))
