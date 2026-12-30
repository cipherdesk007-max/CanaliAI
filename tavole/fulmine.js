// IMMAGINI=[p-temporale.jpg,casa.png,albero.png,nuvola.png,chicco.png]
const TERRA=1400,CASA=[255,TERRA,300],ALB=[800,TERRA,270];
const cielo=(o={})=>posto('temporale',{z:1.05,...o});
/** la nuvola protagonista: sempre lo stesso disegno; b = luce dentro */
function nube(x,y,w,{b=0,a=1}={}){im('nuvola',x,y,{w,a});if(b>0)con(()=>{X.globalCompositeOperation='lighter';im('nuvola',x,y,{w,a:.5*b*a})})}
function casa(x=CASA[0],y=CASA[1],h=CASA[2]){ombra(x,y,h*.55,26,.5);im('casa',x,y+6,{h,ay:1})}
function albero(x=ALB[0],y=ALB[1],h=ALB[2]){ombra(x,y,h*.45,24,.5);im('albero',x,y+8,{h,ay:1})}
const NY=580,NW=790,BASE=NY+190;                 // nuvola: centro, larghezza, fondo
function valle(t,{luce=0,sf=0,cose=true}={}){cielo({sf});if(cose){albero();casa()}nube(540+6*Math.sin(t*.5),NY,NW,{b:luce})}
const lampo=(a)=>{if(a>0)con(()=>{X.fillStyle=`rgba(236,226,255,${a})`;X.fillRect(-300,-300,W+600,H+600)})};
const CIMA=ALB[1]-ALB[2]+18;                      // punta dell'albero
const trem=(t)=>.78+.22*Math.sin(t*31)*Math.sin(t*17);
/** dentro la nuvola: sbuffi chiari su viola */
function dentro(t){X.fillStyle=grad(0,0,0,H,'#8f8fe6','#6f6fd0','#4b52ad','#39418f');X.fillRect(-200,-200,W+400,H+400);for(let i=0;i<26;i++){const x=(rnd(i)*1500+t*(14+18*rnd(i+2)))%1500-200,y=rnd(i+50)*1950;sbuffo(x,y,190+190*rnd(i+9),.34,i%3?'214,214,255':'160,160,235')}}
function grano(x,y,h,rot=0,a=1){im('chicco',x,y,{h,rot,a})}
const VI='#ff6a1f',BL='#2aa0ff';
SCENE=[
 // 1 fulmine e sole a confronto
 (t,s)=>{const c=da('cinque',.8),q=da('Sole',.35),k=1+.03*ss(0,dura(),s);camera(k,()=>{valle(t,{luce:.35*trem(t),cose:false});albero(235,TERRA-10,300);fulmine(420,BASE-40,240,TERRA-290,5,{a:trem(t),l:20});
   lampo(.5*(1-ss(0,.35,s)))},440,1000);const z=elast(ss(0,.7,q));if(q>0){lente(790,955,125*z,()=>{sole(790,955,112,t)},{fondo:['#5fb6ff','#2f6fd6']})}
   con(()=>{X.globalAlpha=.62*Math.max(c,.0001);X.fillStyle='#1c2050';rr(440,1115,510,315,40);X.fill()});testo('fulmine',478,1162,{d:54,al:'left',a:ss(0,.2,c)});blocchi(480,1235,5*c,'#ff8a1f','',ss(0,.2,c));testo('Sole',478,1312,{d:54,al:'left',a:q});blocchi(480,1383,1,'#ffd23c','',q)},
 // 2 nasce dal ghiaccio
 (t,s)=>{const g=da('ghiaccio',.6),k=lerp(1,1.25,ss(0,dura(),s));camera(k,()=>{valle(t,{sf:0});},540,NY);if(g>0)lente(540,900,400*elast(g),()=>{con(()=>{X.translate(0,0);dentro(t)});for(const[x,y,r,i]of[[380,760,95,1],[690,720,80,2],[430,1080,70,3],[720,1090,88,4]])cristallo(x+6*Math.sin(t+i),y+8*Math.sin(t*1.3+i),r,t*.3+i);grano(545,920,250,.1*Math.sin(t))},{})},
 // 3 il vento su, i chicchi giu'
 (t,s)=>{const v=da('porta',.5),g=da('chicchi',.4);dentro(t);for(const x of[200,540,880])freccia(x,1400,-Math.PI/2,(620+30*Math.sin(t*5+x))*v,46,BL,.55*v);
   for(let i=0;i<9;i++){if(i>7)break;const x=150+(i%4)*245+(i>3?70:0),y=1420-((s*225+(i%4)*330+(i>3?480:0))%960);cristallo(x+16*Math.sin(t*2+i),y,50+18*rnd(i),t*.8+i,ss(0,.3,s)*Math.min(1,(y-450)/90))}
   if(g>0){for(let i=0;i<5;i++){const x=[300,690,470,850,170][i],y=470+(((t-P('chicchi'))*430+i*215+rnd(i)*70)%960);grano(x,y,130,t*2+i,g*Math.min(1,(1440-y)/90))}for(const x of[395,770])freccia(x,640,Math.PI/2,480*g,40,VI,g)}
   },
 // 4 si scontrano e si caricano; poi positivi sopra, negativi sotto
 (t,s)=>{const h=P('scontrano'),c=da('caricano',.3),W2=ss(P('positivi')-.4,P('positivi')-.1,t);if(W2<1){dentro(t);const u=cl((t-(CUR.da))/(h+.12-CUR.da)),e=u<1?u*u:1,b=ss(h+.12,h+1.2,t),yc=lerp(1330,1075,e)-190*b,yg=lerp(560,850,e)+190*b;cristallo(540-60*b,yc,125,t*.9);grano(545+50*b,yg,240,t*.6);const z=ss(h+.10,h+.18,t)*(1-ss(h+.3,h+.6,t));if(z>0)for(let i=0;i<12;i++){const a=i/12*TAU;tratto([[540+Math.cos(a)*90,960+Math.sin(a)*90],[540+Math.cos(a)*(150+70*z),960+Math.sin(a)*(150+70*z)]],{c:'#ffe34d',l:16,a:z})}
    carica(700-60*b,yc-60,58*elast(c),1,1);carica(735+30*b,yg+30,58*elast(c),-1,1)}
   if(W2>0)con(()=>{X.globalAlpha=W2;cielo();nube(540,930,1130);const p=da('positivi',.4),n=da('negativi',.4);for(let i=0;i<7;i++){carica(405+i*47,735+(i%2)*85+6*Math.sin(t*3+i),36*elast(cl(p*1.6-i*.08)),1);carica(215+i*108,1085+(i%2)*42+6*Math.sin(t*3+i),40*elast(cl(n*1.6-i*.08)),-1)}})},
 // 5 il fondo attira cariche dal terreno
 (t,s)=>{const u=da('attira',.6),p=da('positive',.6);camera(1+.03*ss(0,dura(),s),()=>{valle(t);for(let i=0;i<8;i++)carica(250+i*82,BASE-58+(i%2)*26+4*Math.sin(t*3+i),29,-1);for(let i=0;i<5;i++)freccia(215+i*160,1090,-Math.PI/2,(215+14*Math.sin(t*6+i))*u,30,'#ffd23c',.95*u);
   for(let i=0;i<9;i++){const x0=i*150-60,x1=150+i*95;carica(lerp(x0,x1,p),TERRA+22-(i%2)*20-6*Math.abs(Math.sin(t*3+i)),33,1,ss(0,.35,p))}},540,1050)},
 // 6 la scia scende a scatti
 (t,s)=>{const A=P('scende'),Z=P('metri')+.1,n=7,u=cl((t-A)/(Z-A))*n,i=Math.floor(u),v=Math.min(n,i+ss(0,.25,u-i)),m=da('50',.3);posto('temporale',{z:1.6,y:260});const Q=via(520,800,560,1425,9,n,70);saetta(Q,{u1:v/n,l:9,a:.85,c:'#9d7bff'});for(let q=0;q<=Math.min(n,Math.floor(v+.01));q++)palla(Q[q][0],Q[q][1],15,'#d9c6ff');if(v<n&&u-i<.3){const q=parte(Q,0,v/n).pop();if(q)sbuffo(q[0],q[1],90,.9,'225,205,255')}
   nube(540,330,1700);for(let q=0;q<8;q++)carica(130+q*115,720+(q%2)*40,38,-1);quota(Q[3][0]+120,Q[3][1],Q[4][0]+(Q[3][0]-Q[4][0])+120,Q[4][1],'#ffdc2e',m);testo('50 m',Q[3][0]+175,(Q[3][1]+Q[4][1])/2,{d:80,al:'left',c:'#ffdc2e',a:m})},
 // 7 dall'albero o dal tetto ne sale un'altra
 (t,s)=>{const a=da('albero',.5),b=da('tetto',.5),c=da('sale',.6);cielo({z:1.35,x:.6,y:60});con(()=>{X.translate(0,20);casa(270,1400,520);albero(785,1400,540)});saetta(via(690,540,770,740,9,4,30),{l:9,a:.8*trem(t),c:'#9d7bff'});sbuffo(770,740,60,.8,'225,205,255');nube(540,230,1300);
   saetta(via(785,890,778,lerp(870,775,Math.max(.45*a,c)),21,5,16),{l:9,a:a*trem(t),c:'#ff9a4d'});saetta(via(270,905,262,lerp(890,800,b),22,4,12),{l:7,a:b*trem(t+1)*(1-.4*c),c:'#ff9a4d'});for(let i=0;i<4;i++){carica(715+i*46,960+(i%2)*40,24*a,1);carica(195+i*50,985+(i%2)*34,24*b,1)}},
 // 8 si toccano
 (t,s)=>{const h=P('toccano'),u=cl((t-CUR.da)/(h+.15-CUR.da)),e=u*u,z=ss(h+.1,h+.25,t),st=da('strada',.6);cielo({z:1.35,x:.6,y:60});albero(560,1420,520);nube(540,230,1300);const g=lerp(150,0,e),A=via(500,600,550,800,9,5,26),B=via(565,925,550,800,21,4,14);saetta(A,{l:12+8*st,a:.9,c:'#9d7bff',u1:1-g/300});saetta(B,{l:12+8*st,a:.9,c:st>.5?'#9d7bff':'#ff9a4d',u1:1-g/220});
   if(z>0){const q=1-ss(h+.25,h+.8,t);con(()=>{X.globalAlpha=q;const G=X.createRadialGradient(550,800,0,550,800,300*z);G.addColorStop(0,'rgba(255,255,255,1)');G.addColorStop(.4,'rgba(255,225,130,.7)');G.addColorStop(1,'rgba(255,200,80,0)');X.fillStyle=G;X.fillRect(200,450,700,700)});tratto([...Array(41)].map((_,i)=>[550+(60+230*z)*Math.cos(i/40*TAU),800+(60+230*z)*Math.sin(i/40*TAU)]),{c:'#ffe34d',l:14,a:q})}
   if(st>0)for(let i=0;i<4;i++){const w=(t*.9+i/4)%1,p=parte([...A,...[...B].reverse().slice(1)],0,Math.max(.02,w)).pop();palla(p[0],p[1],17,'#ffffff',st)}},
 // 9 il lampo corre dal basso verso l'alto
 (t,s)=>{const A=P('corre')-.1,Z=P('alto')+.15,u=cl((t-A)/(Z-A)),f=ss(Z,Z+.08,t);camera(1+.03*ss(0,dura(),s),()=>{valle(t,{luce:.6*f*trem(t)});const o=[620,BASE-40,ALB[0]-6,CIMA,5];saetta(via(...o),{l:5,a:.55*ss(0,.3,s),c:'#9d7bff'});if(u>0){fulmine(...o,{l:20,u0:Math.max(.0001,1-u),a:f>0?trem(t):1,rami:f>.5});if(u<1){const p=parte(via(...o),0,1-u).pop()||[620,BASE-40];sbuffo(p[0],p[1],130,1,'255,250,235')}}},540,1000);
   freccia(500,1330,-Math.PI/2,470*u,56,VI,ss(0,.1,u));testo('al rallentatore',480,480,{d:72,c:'#ffdc2e',a:da('lampo')*(1-f)});lampo(.35*f*(1-ss(Z+.1,Z+.4,t)))},
 // 10 largo pochi centimetri, 30.000 gradi
 (t,s)=>{const r=da('pochi',.4),g=ss(P('arriva')-.1,P('30000')+.7,t);cielo({z:1.5,sf:14,y:100});const x=430,w=138;con(()=>{const G=X.createLinearGradient(x-w*2,0,x+w*2,0);G.addColorStop(0,'rgba(170,120,255,0)');G.addColorStop(.32,'rgba(190,150,255,.75)');G.addColorStop(.40,'#ffffff');G.addColorStop(.60,'#ffffff');G.addColorStop(.68,'rgba(190,150,255,.75)');G.addColorStop(1,'rgba(170,120,255,0)');X.beginPath();X.fillStyle=G;for(let y=0;y<H;y+=4){const d=Math.round((13*Math.sin(y*.011+t*9)+8*Math.sin(y*.023-t*13))*2)/2;con(()=>{X.translate(d,0);X.fillRect(x-w*2,y,w*4,4)})}});
   // riga in centimetri: 1 cm = 92 px, il canale ne copre tre
   con(()=>{X.globalAlpha=r;X.translate(0,60*(1-r));X.shadowColor='rgba(0,0,0,.4)';X.shadowBlur=24;X.shadowOffsetY=12;X.fillStyle=grad(0,1190,0,1330,'#ffe08a','#f5b52a');rr(78,1190,740,140,18);X.fill();X.shadowColor='transparent';X.strokeStyle='#4a3000';for(let i=0;i<=70;i++){const q=108+i*9.2;if(q>800)break;X.lineWidth=i%10?3:6;X.beginPath();X.moveTo(q,1190);X.lineTo(q,1190+(i%10?i%5?26:38:56));X.stroke()}X.font='800 40px Figtree';X.fillStyle='#4a3000';X.textAlign='center';for(let i=0;i<8;i++)X.fillText(i,108+i*92,1296)});
   quota(x-w,1130,x+w,1130,'#ffdc2e',r);testo('circa 3 cm',x,1050,{d:76,c:'#ffdc2e',a:r});termometro(880,900,560,.06+.90*g,ss(0,.25,s));testo((Math.round(g*300)*100).toLocaleString('it').replace(/^(\d)(\d{3})$/,'$1.$2')+'°',740,510,{d:96,a:da('arriva'),c:g>.98?'#ffdc2e':'#fff'})},
 // 11 l'aria si scalda, si allarga, fa il tuono
 (t,s)=>{const c=da('scalda',.5),e=ss(P('allarga')-.1,P('allarga')+.7,t),T=da('tuono',.4),k=1;cielo({z:1.4,sf:6,y:80});const x=540;for(let i=0;i<64;i++){const a=rnd(i)*TAU,R=90+300*Math.sqrt(rnd(i+20)),y=500+rnd(i+90)*900,d=(rnd(i+3)*2-1),x0=x+d*330,near=1-Math.min(1,Math.abs(d)*330/210),h=c*near,xx=x0+Math.sign(d||1)*e*(200*near+90)*(.45+1.1*rnd(i+55))+7*Math.sin(t*(5+9*h)+i);palla(xx,y+7*Math.cos(t*(4+9*h)+i*2),21+9*h,scalda(h),1)}
   saetta(via(x,380,x,1500,31,16,24),{l:26,a:trem(t)*(1-.55*T)});for(const y of[720,950,1180])for(const d of[-1,1])freccia(x+d*70,y,d>0?0:Math.PI,300*e*(1-T),42,VI,e*(1-T));
   if(T>0)for(let i=0;i<4;i++){const u=((t-P('tuono')+.12)*1.1-i*.24);if(u>0){const R=90+620*u;for(const d of[0,Math.PI])tratto([...Array(17)].map((_,j)=>{const q=d-.75+1.5*j/16;return[x+R*Math.cos(q),950+R*Math.sin(q)*1.05]}),{c:'#fff',l:22*(1-cl(u*.8))+5,a:cl(1.3-u)})}}},
 // 12 conta i secondi; poi al chiuso
 (t,s)=>{const K=ss(P('E')-.25,P('E')+.1,t),C=P('chiuso');if(K<1){const L=P('lampo'),A=P('ogni')-.15,Z=P('tre')+.35,q=cl((t-A)/(Z-A)),km=da('chilometro',.35);cielo({z:1.05});nube(740,640,560,{b:ss(L-.1,L,t)*(1-ss(L+.4,L+.7,t))});ombra(255,TERRA,190,24,.5);im('casa',220,TERRA+6,{h:300,ay:1});const f=ss(L-.12,L-.04,t)*(1-ss(L+.35,L+.7,t));if(f>0){fulmine(760,770,800,TERRA+6,5,{l:13,a:f*trem(t)});lampo(.25*f*(1-ss(L,L+.3,t)))}
    ombra(800,TERRA+10,70,14,.6);if(q>0)for(let i=0;i<3;i++){const u=q-i*.10;if(u>0){const xx=lerp(790,370,u);tratto([...Array(13)].map((_,j)=>{const w=Math.PI-.5+j/12;return[xx+110-110*Math.cos(w-Math.PI)*1,1230+190*Math.sin(w)]}),{c:'#fff',l:14-3*i,a:.95-.25*i})}}
    const n=Math.min(3,1+Math.floor(q*2.999));if(q>0){con(()=>{X.fillStyle='rgba(28,32,80,.75)';X.beginPath();X.arc(245,800,150,0,TAU);X.fill();X.strokeStyle='#ffdc2e';X.lineWidth=18;X.lineCap='round';X.beginPath();X.arc(245,800,150,-Math.PI/2,-Math.PI/2+TAU*q);X.stroke()});testo(n,245,790,{d:190,c:'#ffdc2e'});testo(n>1?'secondi':'secondo',245,890,{d:44})}
    quota(375,TERRA+20,790,TERRA+20,'#ffdc2e',km);testo('1 km',582,1345,{d:92,c:'#ffdc2e',a:km})}
   if(K>0)con(()=>{X.globalAlpha=K;cielo({z:1.3,y:40});nube(740,560,900);const u=cl((t-P('E')+.2)/(P('al')+.05-P('E'))),x=lerp(980,340,u),h=lerp(330,300,u);ombra(330,TERRA+10,430,34,.5);im('casa',330,TERRA+16,{h:760,ay:1});const v=1-ss(C-.02,C+.33,t);ombra(x,TERRA+20,80*v,14,.5);bimbo(x,TERRA+22,h,{passo:t*11,fx:-1,a:v});const w=da('tuono',.3)*(1-ss(P('vai')+.2,P('vai')+.6,t));for(let i=0;i<3;i++)tratto([...Array(13)].map((_,j)=>{const a=Math.PI*.35+Math.PI*.35*j/12,R=250+i*70+30*Math.sin(t*8);return[760+R*Math.cos(a),640+R*Math.sin(a)*.8]}),{c:'#fff',l:13,a:w*(1-.25*i)});if(v<1)con(()=>{X.globalCompositeOperation='lighter';X.globalAlpha=(1-v)*.55;sbuffo(330,1270,330,1,'255,200,90')})})},
 // 13 si torna alla nuvola: ghiaccio dentro, fulmine come all'inizio
 (t,s)=>{const g=da('ghiaccio',.5),n=P('nuvola'),f=ss(n+.05,n+.12,t);camera(1+.03*ss(0,dura(),s),()=>{valle(t,{luce:.4*f*trem(t),cose:false});albero(235,TERRA-10,300);if(f>0)fulmine(420,BASE-40,240,TERRA-290,5,{a:f*trem(t),l:20});lente(745,960,205*elast(ss(0,.5,s)),()=>{dentro(t);for(const[x,y,r,i]of[[655,870,52,1],[855,900,46,2],[845,1060,50,3],[645,1050,44,4]])cristallo(x,y+6*Math.sin(t*2+i),r,t*.4+i);grano(747,970,lerp(105,165,g),.2*Math.sin(t*2))},{manico:Math.PI*.3})},440,1000);lampo(.4*f*(1-ss(n+.12,n+.5,t)))},
];
