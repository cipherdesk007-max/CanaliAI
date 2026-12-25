// node consegna.js cartella : tempi.json, fotogrammi per immagine (con e senza testi), misure sulla mappa a colori piatti -> grezzi.json
if(!process.env.DISPLAY){const r=require('child_process').spawnSync('xvfb-run',['-a','-s','-screen 0 1200x2100x24','node',...process.argv.slice(1)],{stdio:'inherit'});process.exit(r.status)}
const m=require('./motore.js'),fs=require('fs'),crypto=require('crypto');(async()=>{const G=process.argv[2];fs.mkdirSync(G+'/f',{recursive:true});const M=await m.apri({w:1080,h:1920,n:8}),p=M.p;
const I=await p.evaluate(()=>{const r=x=>+x.toFixed(3),fp=i=>V.T[i+1]??V.fine;return{durata:r(V.fine),tagli:V.T.map(r),pa:V.PA,tutte:V.immagini.map(x=>({piano:x.piano,frase:x.f,parola:x.parola,evento:x.evento,conta:x.conta,da:r(x.da),parola_a:r(x.t),durata:x.durata,istante:r(Math.min(x.da+x.durata,fp(x.piano)-.07)),prima:x.prima,dopo:x.dopo,soggetto:x.soggetto,copre:x.copre}))};});
const vis={};for(const x of I.tutte){const k=x.piano+x.evento;if(vis[k])x.evento+='2';vis[k]=1;}
fs.writeFileSync(G+'/tempi.json',JSON.stringify(I,null,1));const R=[];
for(const[i,x]of I.tutte.entries()){if(!x.conta)continue;
 const q=await p.evaluate(({i,t})=>{const x=V.immagini[i],W=[];const a=V.mappa(t);const somma=x.soggetto.reduce((s,n)=>s+(a.conta[n]||0),0);
  // evento avvenuto: stesso istante, stessa camera, con e senza le azioni di questa immagine
  V.disegna(t,{testo:false,campioni:4});const g=(c)=>{const k=document.createElement('canvas');k.width=270;k.height=480;const z=k.getContext('2d');z.drawImage(V.tela,0,0,270,480);return z.getImageData(0,0,270,480).data;};const A=g();const camA=V.E.stage.camera.position.toArray();
  const via=V.azioni.filter(e=>e.piano===x.piano&&e.da>=x.da-.25&&e.da<=x.da+.75);for(const e of via)V.azioni.splice(V.azioni.indexOf(e),1);let cam=null;if(!via.length||x.evento==='avvicina'||x.evento==='allontana'||(x.evento==='accende'&&x.piano===3)){V.disegna(Math.max(V.T[x.piano],x.da),{testo:false,campioni:4});cam=V.E.stage.camera.position.toArray();}else V.disegna(t,{testo:false,campioni:4});const B=g();V.azioni.push(...via);V.azioni.sort((a,b)=>a.da-b.da);
  let n=0;for(let j=0;j<A.length;j+=4)if(Math.abs(A[j]-B[j])+Math.abs(A[j+1]-B[j+1])+Math.abs(A[j+2]-B[j+2])>45)n++;
  return{copertura:somma,conta:a.conta,cambia:n/129600,confronto:cam?'inizio immagine -> istante':'con e senza evento, stessa camera'};},{i,t:x.istante});
 const s=await M.scatta(x.istante,`${G}/f/${String(R.length+1).padStart(2,'0')}.jpg`,{q:.95});await M.scatta(x.istante,`${G}/f/m${String(R.length+1).padStart(2,'0')}.jpg`,{testo:false,q:.95});
 R.push({n:R.length+1,parola:x.parola,evento:x.evento,istante:x.istante,...q,testi:s.testi});console.log(R.length,x.parola,(q.copertura*100).toFixed(0)+'%',(q.cambia*100).toFixed(0)+'%');}
// testi su tutto il video, ogni decimo di secondo (solo proiezione, niente disegno 3D)
const T=await p.evaluate(()=>{const o=[];for(let t=0;t<V.fine;t+=.1){V.aggiorna(t,V.pianoA(t));o.push([+t.toFixed(2),V.testi(t)]);}return o;});
// lo stato dipende solo da t: stessi fotogrammi chiesti in ordine diverso
const H=async t=>crypto.createHash('md5').update((await p.evaluate(t=>{V.disegna(t,{campioni:8});return V.tela.toDataURL('image/png');},t))).digest('hex');const P=[1.4,12.4,19.6,30.2],h1=[],h2=[];for(const t of P)h1.push(await H(t));for(const t of[...P].reverse())h2.unshift(await H(t));
fs.writeFileSync('grezzi.json',JSON.stringify({R,T,puro:{istanti:P,uguali:P.map((_,i)=>h1[i]===h2[i])}}));console.log('puro',P.map((_,i)=>h1[i]===h2[i]).join());await M.chiudi();})().catch(e=>{console.error(String(e).slice(0,1200));process.exit(1)});
