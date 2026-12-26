import soundfile as sf,librosa,numpy as np
from faster_whisper import WhisperModel
x,s=sf.read('../giro0/audio.wav'); x=librosa.resample(x.mean(1),orig_sr=s,target_sr=16000).astype(np.float32)
m=WhisperModel('small',device='cpu',compute_type='int8',cpu_threads=1); r,_=m.transcribe(x,language='it',beam_size=3)
for z in r: print(round(z.start,1),z.text)
