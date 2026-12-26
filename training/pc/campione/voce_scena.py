# La voce di una scena qualsiasi: legge scena.json, scrive voce.wav, voce.json e tempi.json (tempi delle parole misurati con whisper, non stimati).
# python voce_scena.py scena.json cartella modelli/supertonic-3 [M1|F1]. Solo per le prove sul computer: nell'app lo fanno SpeechEngine e LineaDelTempo.
import sys,json,re,os,difflib,numpy as np,soundfile as sf,librosa,warnings; warnings.filterwarnings("ignore")
from supertonic import TTS
from faster_whisper import WhisperModel
SC,G,MD=sys.argv[1:4]; VOCE=(sys.argv[4:]+['M1'])[0]; SR=44100; os.makedirs(G,exist_ok=True); s=json.load(open(SC)); F=[(a['id'],f['id'],f['testo']) for a in s['atti'] for f in a['frasi']]
tts=TTS(model_dir=MD,auto_download=False,intra_op_num_threads=2,inter_op_num_threads=1); st=tts.get_voice_style(voice_name=VOCE); W=WhisperModel("small",device="cpu",compute_type="int8",cpu_threads=2)
n=lambda x:re.sub(r"[^\w]","",x.lower()); taglia=lambda x:[p for p in re.split(r"\s+|(?<=['’])",x) if n(p)]
y=[np.zeros(int(.06*SR))]; pos=.06; out=[]
for i,(atto,fid,t) in enumerate(F):
    best=None
    for k in range(3):
        np.random.seed(300+k); a=np.asarray(tts.synthesize(t,voice_style=st,lang="it",total_steps=12,speed=1.08)[0]).squeeze(); a=librosa.effects.trim(a,top_db=42,frame_length=1024,hop_length=256)[0]
        b=librosa.resample(a,orig_sr=SR,target_sr=16000); w=[x for g in W.transcribe(b,language="it",word_timestamps=True)[0] for x in g.words]
        ok=difflib.SequenceMatcher(None,n(t),n("".join(x.word for x in w))).ratio()
        if best is None or ok>best[0]: best=(ok,a,w)
        if ok>.97: break
    ok,a,w=best; d=len(a)/SR; pp=taglia(t)
    # ogni parola scritta prende il tempo della lettera corrispondente in quello che whisper ha sentito
    L=[(c,x.start+(x.end-x.start)*j/max(1,len(n(x.word)))) for x in w for j,c in enumerate(n(x.word))]; A=n("".join(pp)); mappa={}
    for q in difflib.SequenceMatcher(None,A,"".join(c for c,_ in L)).get_matching_blocks():
        for j in range(q.size): mappa[q.a+j]=L[q.b+j][1]
    ini=[]; c=0
    for p in pp: ini.append(next((mappa[j] for j in range(c,c+len(n(p))) if j in mappa),None)); c+=len(n(p))
    ini[0]=0. if ini[0] is None else ini[0]; ult=0
    for j in range(len(ini)):   # buchi: a meta' strada; mai all'indietro
        if ini[j] is None:
            z=next((h for h in range(j,len(ini)) if ini[h] is not None),None); e=ini[z] if z else d; ini[j]=ini[j-1]+(e-ini[j-1])/((z or len(ini))-j+1)
        ini[j]=max(ini[j],ult); ult=ini[j]+.01
    fine=ini[1:]+[d]; a=a/np.sqrt(np.mean(a**2))*.09; f=int(.008*SR); a[:f]*=np.linspace(0,1,f); a[-f:]*=np.linspace(1,0,f)
    out.append(dict(id=fid,testo=t,inizio=round(pos,3),fine=round(pos+d,3),testo_ok=round(ok,3),parole=[[p,round(pos+u,3),round(pos+max(v,u+.03),3)] for p,u,v in zip(pp,ini,fine)]))
    print(fid,round(ok,2),round(d,2),flush=True); ultima=i==len(F)-1; salto=not ultima and F[i+1][0]!=atto
    y+=[a,np.zeros(int((.75 if ultima else .46 if salto else .34)*SR))]; pos=sum(map(len,y))/SR
y=np.concatenate(y); sf.write(f'{G}/voce.wav',y,SR); D=len(y)/SR; json.dump(dict(voce=VOCE,durata=D,frasi=out),open(f'{G}/voce.json','w'),ensure_ascii=False,indent=1)
json.dump(dict(versione=1,scena=s['id'],origine='voce',durata=round(D,3),frasi=[{k:f[k] for k in('id','inizio','fine','parole')} for f in out]),open(f'{G}/tempi.json','w'),ensure_ascii=False); print('durata',round(D,2),'peggiore',min(f['testo_ok'] for f in out))
