#!/usr/bin/env python3
"""Prototipo di studio: controlla un copione Short scena per scena. Uso: python3 -I controlla_short.py copioni.json [--tabella]
Tempi STIMATI (parole/secondo + pause); nell'app vanno sostituiti con wordTimes, che ha gia' il tempo vero di ogni parola."""
import json,re,sys
PPS=2.75; PAUSA=.28; TESTA=.12   # 2,75 parole/s mentre parla, 0,28 s a fine frase
STOP=set("il lo la i gli le un uno una di a da in con su per tra fra e o ma che non è sono si se al del della dei delle dal nel nella sul ai quel quella quelle questo come più".split())
BANALI=r"^(ciao|oggi|in questo video|sapevi che|benvenut|allora)"
INVITO=r"\b(iscriviti|seguici|segui il canale|lascia un like|cosa ne pensi|commenta|campanella)\b"
sill=lambda w:max(1,len(re.findall(r"[aeiouàèéìòù]+",w.lower())))
par=lambda s:re.findall(r"[\w'’]+",s)
def tempi(sc):
    t=0; im=[]; fr=[]
    for k,s in enumerate(sc):
        w=par(s["voce"]); t0=t; t+=TESTA; tot=sum(sill(x) for x in w); d=len(w)/PPS; acc=0; pos=[]
        for x in w: pos.append(t+d*acc/tot); acc+=sill(x)
        for j,g in enumerate(s["immagini"]):
            i=next((n for n,x in enumerate(w) if x.lower()==g["su"].lower()),None)
            im.append(dict(g,frase=k,t=t0 if j==0 else (pos[i] if i is not None else None),trovata=i is not None))
        t+=d+PAUSA*(2 if s["voce"].endswith("?") else 1); fr.append((t0,t))
    for a,b in zip(im,im[1:]+[{"t":t}]): a["dur"]=(b["t"] or 0)-(a["t"] or 0)
    return im,fr,t
def controlla(c):
    E=[];A=[]; sc=c["scene"]; im,fr,T=tempi(sc); n=sum(len(par(s["voce"])) for s in sc); g=sc[0]["voce"]
    ok=lambda v,m,l=E: None if v else l.append(m)
    ok(len(par(g))<=12,"R1 gancio oltre 12 parole"); ok(not re.search(BANALI,g.lower()),"R2 apertura banale")
    ok(im[0].get("copre",0)>=.40,"R3 il primo soggetto copre meno del 40%"); ok(im[0]["azione"]!="fermo","R4 primo fotogramma fermo")
    ok(1.2<=im[0]["dur"]<=3,"R5 prima immagine %.1f s (1,2-3)"%im[0]["dur"],A)
    ok(25<=T<=50,"R6 durata %.1f s"%T); ok(65<=n<=130,"R7 %d parole"%n); ok(2.2<=n/T<=3.0,"R8 ritmo %.2f parole/s"%(n/T))
    for k,s in enumerate(sc):
        ok(len(par(s["voce"]))<=18,"R9 frase %d troppo lunga"%(k+1))
        if any(ch.isdigit() for ch in s["voce"]) or s.get("fatto"): ok(s.get("fonte"),"R10 frase %d senza fonte"%(k+1))
        ok(not re.search(INVITO,s["voce"].lower()),"R11 invito generico nella frase %d"%(k+1))
    for k,g in enumerate(im):
        ok(g["trovata"],"R12 immagine %d: '%s' non e' nella frase"%(k+1,g["su"]))
        ok(1.0<=g["dur"]<=4.5,"R13 immagine %d dura %.1f s"%(k+1,g["dur"]),A); ok(g["azione"]!="fermo","R14 immagine %d: non succede niente"%(k+1))
        ok(g.get("copre",0)>=.25,"R15 immagine %d: soggetto troppo piccolo"%(k+1)); ok(len(g.get("etichette",[]))<=3,"R16 immagine %d: oltre 3 etichette"%(k+1))
    med=sorted(g["dur"] for g in im)[len(im)//2]; ok(2<=med<=3.5,"R17 mediana cambio immagine %.1f s"%med,A)
    for a,b,d in zip(im,im[1:],im[2:]): ok(not(a["piano"]==b["piano"]==d["piano"]),"R18 tre inquadrature uguali di fila (%s, %.0f s)"%(a["piano"],a["t"]),A)
    ok(im[-1]["soggetto"]==im[0]["soggetto"],"R19 la chiusura non torna al soggetto iniziale")
    a={x.lower() for x in par(sc[0]["voce"])}-STOP; b={x.lower() for x in par(sc[-1]["voce"])}-STOP; ok(a&b,"R20 la chiusura non riprende una parola del gancio",A)
    ok(any(re.search(r"^(ma|però|e se|eppure)\b|\?$|\bperò\b",s["voce"].lower()) for s in sc[1:-1]),"R21 nessuna svolta a meta'",A)
    return E,A,im,fr,T,n,med
if __name__=="__main__":
    for c in json.load(open(sys.argv[1])):
        E,A,im,fr,T,n,med=controlla(c)
        print("%s### %s"%("\n",c["titolo"])); print("Struttura %s. %d parole, %.1f s stimati, %.2f parole/s, %d immagini, mediana %.1f s, %.0f cambi/min. Errori: %s. Avvisi: %s."%(c["struttura"],n,T,n/T,len(im),med,60*(len(im)-1)/T,E or "nessuno",A or "nessuno"))
        if "--tabella" in sys.argv:
            print("\n| Tempo | Voce (parola che comanda in **grassetto**) | Cosa si vede e cosa succede | Piano, copertura | Fonte |\n|---|---|---|---|---|")
            for g in im:
                s=c["scene"][g["frase"]]; first=s["immagini"][0]["su"]==g["su"]
                v=re.sub(r"\b%s\b"%re.escape(g["su"]),"**%s**"%g["su"],s["voce"],count=1) if first else "… **%s**"%g["su"]
                print("| %.1f-%.1f | %s | %s; %s%s | %s, %.0f%% | %s |"%(g["t"],g["t"]+g["dur"],v,g["soggetto"],g["azione"]," ["+", ".join(g["etichette"])+"]" if g.get("etichette") else "",g["piano"],100*g["copre"],s.get("fonte","") if first else ""))
