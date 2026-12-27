import json
from math import comb
def seg(a,b):
    n=a+b; return min(1,2*sum(comb(n,i) for i in range(min(a,b)+1))/2**n) if n else 1
D={n:json.load(open(f'risposte/p5_ctrl_{n}.json')) for n in('base','maestro')};W={};N={};T=[];P={}
for p in(1,2,3):
    K=json.load(open(f'cieco/p5_{p}/chiave.json'));nm={}
    for l in open(f'cieco/p5_{p}/foglio.txt'):
        if l.startswith('======== '):n,q=l[9:].strip().split('. ',1);nm[n]=q;T.append(q);P[q]=p
    for r in'ab':
        for l in open(f'cieco/p5_{p}/voti-{r}.txt'):
            w=l.rstrip().split(maxsplit=5)
            if len(w)>=5 and w[0]+w[1] in K:
                k=(r,nm[w[0]],K[w[0]+w[1]]);W[k]=(int(w[2]),int(w[3]),float(w[4]));N[k]=w[5] if len(w)>5 else ''
for r in'ab':
    g=[sum(W[r,q,x][0]>W[r,q,y][0] for q in T) for x,y in(('maestro','base'),('base','maestro'))]
    h=[sum(W[r,q,x][1]>W[r,q,y][1] for q in T) for x,y in(('maestro','base'),('base','maestro'))]
    print(r,'solo falsi maestro/base',g,seg(*g),'solo risponde maestro/base',h,seg(*h))
    for t in('NS','RI','IN'):print('  ',t,{n:sum(t in N[r,q,n].replace('.',' ').replace(';',' ').replace(',',' ').replace(':',' ').split() for q in T) for n in D})
for n in D:
    d=D[n];f2=[q for q in T if W['a',q,n][0] and W['b',q,n][0]];f1=[q for q in T if W['a',q,n][0] or W['b',q,n][0]]
    nd=[q for q in T if q in d and not d[q]['dubbi']]
    print(n,'falsi entrambi',len(f2),'almeno uno',len(f1),'| senza dubbi',len(nd),'di cui falsi(almeno uno/entrambi)',sum(q in f1 for q in nd),sum(q in f2 for q in nd),'| pubblicabili (0 falsi, spiega, voto>=6 entrambi)',sum(all(W[r,q,n][0]==0 and W[r,q,n][1] and W[r,q,n][2]>=6 for r in'ab') for q in T),'| righe',sum(len(d[q]['righe']) for q in d)/len(d))
    for q in f2:print('   FF',q,'|',N['a',q,n],'||',N['b',q,n])
print('accordo falsi',sum(W['a',q,n][0]==W['b',q,n][0] for q in T for n in D),'/180')
x=sorted(T,key=lambda q:sum(W[r,q,'maestro'][2]-W[r,q,'base'][2] for r in'ab'))
for q in x[:6]+x[-6:]:print('DIFF',q,{n:[W[r,q,n] for r in'ab'] for n in D})
b=sorted(T,key=lambda q:-sum(W[r,q,'maestro'][2] for r in'ab'))[0]
for q in[b,x[0]]:
    for n in D:print('\n##',q,n);print('\n'.join(map(str,D[n].get(q,{}).get('righe',['-']))))
for q in T:
  for n in D:
    for z in D[n].get(q,{}).get('righe',[]):
        if 'iscriv' in str(z):print('ISTR',n,q,z)
