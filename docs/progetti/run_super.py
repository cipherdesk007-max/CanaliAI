import time, numpy as np, soundfile as sf, warnings; warnings.filterwarnings("ignore")
from supertonic import TTS
text=open("text.txt").read().strip()
tts=TTS(model_dir="/tmp/claude-0/s/504466622366/scratchpad/tts/models/supertonic-3", auto_download=True, intra_op_num_threads=1, inter_op_num_threads=1)
sr=getattr(tts,"sample_rate",None) or 44100
for v in ["F1","F2","F3","M1","M2","M3"]:
    st=tts.get_voice_style(voice_name=v)
    tts.synthesize("Ciao.", voice_style=st, lang="it")
    c=time.process_time(); w=time.time()
    wav,dur=tts.synthesize(text, voice_style=st, lang="it")
    cp=time.process_time()-c
    a=np.asarray(wav).squeeze(); d=len(a)/sr
    sf.write(f"wav/supertonic3_{v}.wav", a, sr)
    print(f"supertonic3 {v}: sr {sr} audio {d:.2f}s cpu1thr {cp:.2f}s cpuRTF {cp/d:.3f} wall {time.time()-w:.2f}s", flush=True)
