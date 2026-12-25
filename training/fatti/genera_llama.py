"""Prova con llama-server: python lgen.py porta out.json posti [task,...] ; stessa temperatura dell'app, stessi tetti di genera.py"""
import json,sys,time,urllib.request,concurrent.futures as cf
port,out,np=sys.argv[1],sys.argv[2],int(sys.argv[3]); tasks=sys.argv[4].split(',') if len(sys.argv)>4 else None
it=json.load(open(__import__('os').environ.get('PROVA','/home/user/canaliai/training/fatti/prova.json'))); it=[i for i in it if not tasks or i['task'] in tasks]
if len(sys.argv)>5: q={tuple(x) for x in json.load(open(sys.argv[5]))}; it=[i for i in it if (i['task'],i['id']) in q]
op=urllib.request.build_opener(urllib.request.ProxyHandler({}))
import os; TP=float(os.environ.get('TP',1)); TK=int(os.environ.get('TK',0))
def one(k,i):
    long=i['task'] in('short','short_oggi','trappola','capitolo','capitolo_oggi','scaletta')
    b=dict(messages=[dict(role='system',content=i['system']),dict(role='user',content=i['prompt'])],temperature=0.7,top_p=TP,top_k=TK,min_p=0,repeat_penalty=1.0,seed=k,max_tokens=600 if long else 450,cache_prompt=False,chat_template_kwargs=dict(enable_thinking=False))
    r=json.load(op.open(urllib.request.Request(f'http://127.0.0.1:{port}/v1/chat/completions',json.dumps(b).encode(),{'Content-Type':'application/json'}),timeout=3000))
    return dict(task=i['task'],id=i['id'],out=r['choices'][0]['message']['content'],n=r['usage']['completion_tokens'])
t=time.time(); R=[None]*len(it)
with cf.ThreadPoolExecutor(np) as ex:
    F={ex.submit(one,k,i):k for k,i in enumerate(it)}
    for n,f in enumerate(cf.as_completed(F),1):
        R[F[f]]=f.result(); json.dump([x for x in R if x],open(out,'w'),ensure_ascii=False,indent=0)
        if n%10==0: print(n,'/',len(it),round(time.time()-t),'s',sum(x['n'] for x in R if x),'token',flush=True)
print('fatto',round(time.time()-t),'s')
