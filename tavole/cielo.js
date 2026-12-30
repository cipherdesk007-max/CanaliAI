// IMMAGINI=[p-collina.jpg,p-sera.jpg,p-luna.jpg,casa.png,albero.png,astronauta.png]
const TERRA=1400,RO='#ff3b30',BL='#1f7bff',VI='#9a3dff',ARC=['#ff3b30','#ff8a1f','#ffd92e','#36c95a','#1f9bff','#2b4fe0','#9a3dff'];
const SX=270,SY=650;                              // il sole sta sempre li'
function casa(x,y,h,f){ombra(x,y,h*.55,24,.45);im('casa',x,y+6,{h,ay:1,filtro:f})}
function albero(x,y,h,f){ombra(x,y,h*.45,22,.45);im('albero',x,y+8,{h,ay:1,filtro:f})}
function colle(t,{sf=0,cose=true,z=1.04}={}){posto('collina',{z,sf});if(cose){albero(870,TERRA,270);casa(690,TERRA,230)}}
/** raggio di luce largo, da un punto a un altro */
function raggio(x0,y0,x1,y1,l0,l1,c='#ffffff',a=1,u=1){if(a<=0||u<=0)return;const A=Math.atan2(y1-y0,x1-x0),L=Math.hypot(x1-x0,y1-y0)*u;l1=lerp(l0,l1,u);con(()=>{X.globalAlpha*=a;X.translate(x0,y0);X.rotate(A);X.shadowColor=rgba(c,.9);X.shadowBlur=40;X.fillStyle=grad(0,0,L,0,[0,rgba(c,.95)],[.85,rgba(c,.8)],[1,rgba(c,.0)]);X.beginPath();X.moveTo(0,-l0/2);X.lineTo(L,-l1/2);X.lineTo(L,l1/2);X.lineTo(0,l0/2);X.fill()})}
/** molecola dell'aria: due palline attaccate */
function aria(x,y,r,rot,c='#cfe6f7',a=1){con(()=>{X.globalAlpha*=a;X.translate(x,y);X.rotate(rot);palla(-r*.62,0,r,c);palla(r*.62,0,r,c)})}
const MOL=[[330,640],[700,560],[540,800],[860,790],[270,930],[640,1010],[880,1110],[400,1160],[690,1260],[230,1340],[520,1400],[900,1390]];
const fondoAria=()=>{X.fillStyle=grad(0,0,0,H,'#bfe6ff','#8accf7','#5fb1ee');X.fillRect(-200,-200,W+400,H+400)};
function molecole(t,a=1){MOL.forEach(([x,y],i)=>aria(x+7*Math.sin(t*1.1+i*2),y+7*Math.cos(t*.9+i),30,t*(.5+.3*rnd(i))*(i%2?1:-1)+i,i%4?'#e8f3fb':'#b9d3ea',a))}
/** occhio nostro */
function occhio(x,y,w){con(()=>{X.translate(x,y);X.scale(w/400,w/400);X.shadowColor='rgba(0,20,60,.35)';X.shadowBlur=30;X.shadowOffsetY=12;X.beginPath();X.moveTo(-200,0);X.quadraticCurveTo(0,-190,200,0);X.quadraticCurveTo(0,170,-200,0);X.closePath();X.fillStyle='#fff';X.fill();X.shadowColor='transparent';con(()=>{X.clip();const g=X.createRadialGradient(0,-10,20,0,-10,92);g.addColorStop(0,'#8a5a2b');g.addColorStop(.75,'#6b3f18');g.addColorStop(1,'#3b210b');X.fillStyle=g;X.beginPath();X.arc(0,-10,90,0,TAU);X.fill();X.fillStyle='#0d0a08';X.beginPath();X.arc(0,-10,42,0,TAU);X.fill();X.fillStyle='rgba(255,255,255,.9)';X.beginPath();X.arc(-28,-38,17,0,TAU);X.fill()});X.lineWidth=16;X.strokeStyle='#5b3a22';X.lineCap='round';X.beginPath();X.moveTo(-204,2);X.quadraticCurveTo(0,-196,204,2);X.stroke();for(let i=0;i<7;i++){const a=-Math.PI*(.24+.52*i/6),r=128;X.lineWidth=11;X.beginPath();X.moveTo(Math.cos(a)*r*1.12,Math.sin(a)*r*.80-4);X.lineTo(Math.cos(a)*(r+44)*1.15,Math.sin(a)*(r+44)*.88-6);X.stroke()}})}
SCENE=[
 // 1 luce bianca, cielo blu
 (t,s)=>{const b=da('bianca',.4),q=da('blu',.4),k=1+.03*ss(0,dura(),s);camera(k,()=>{colle(t);raggio(SX,SY,600,TERRA+20,70,330,'#ffffff',.78,.55+.45*out(0,.8,s));sole(SX,SY,118,t);testo('bianca',500,1010,{d:84,a:b*(1-q*.0),ruota:0});
   if(q>0){con(()=>{X.globalAlpha=.30*q*(.6+.4*Math.sin(t*7));X.fillStyle='#0a55ff';X.fillRect(-100,-100,W+200,1330)});testo('blu?',740,700,{d:190*elast(q)+1,c:'#ffdc2e'})}},540,1000)},
 // 2 il prisma
 (t,s)=>{const u=da('colori',.7),r=da('rosso',.3),v=da('violetto',.3);colle(t,{sf:12,cose:false,z:1.2});const px=430,py=930;raggio(-40,1085,px-30,py+15,46,46,'#ffffff',1,out(0,.5,s)*1.18);
   for(let i=0;i<7;i++){const y0=py-26+i*9,y1=760+i*92;con(()=>{X.globalAlpha=u;X.fillStyle=ARC[i];const L=lerp(px+50,1120,u),yy=(x)=>lerp(y0,y1,(x-px-50)/(1120-px-50));X.beginPath();X.moveTo(px+50,y0-5);X.lineTo(L,yy(L)-46*u-1);X.lineTo(L,yy(L)+47*u);X.lineTo(px+50,y0+6);X.fill()})}
   con(()=>{X.shadowColor='rgba(0,20,60,.4)';X.shadowBlur=30;X.shadowOffsetY=16;X.fillStyle=grad(px-190,py-200,px+190,py+190,'rgba(255,255,255,.85)','rgba(190,225,255,.55)','rgba(255,255,255,.75)');X.beginPath();X.moveTo(px,py-215);X.lineTo(px+205,py+150);X.lineTo(px-205,py+150);X.closePath();X.fill();X.shadowColor='transparent';X.lineWidth=10;X.lineJoin='round';X.strokeStyle='#ffffff';X.stroke()});
   testo('rosso',790,650,{d:72,c:'#ff8076',a:r});testo('violetto',720,1390,{d:72,c:'#d5a8ff',a:v})},
 // 3 onde lunghe e corte
 (t,s)=>{const a=ss(-.25,.8,s),l=da('lunghe',.35),c=da('corte',.35);colle(t,{sf:12,cose:false,z:1.2});const f=t*5;onda(-60,800,0,1200*a,300,95,RO,{l:26,f});onda(-60,1190,0,1200*a,205,95,BL,{l:26,f});
   const q=(y,p,k,n)=>{const x=430-p/2;quota(x,y,x+p,y,'#ffdc2e',k);testo(n,x+p+34,y,{d:70,al:'left',c:'#ffdc2e',a:k})};q(950,300,l,'lunga');q(1340,205,c,'corta')},
 // 4 le molecole dell'aria
 (t,s)=>{const g=da('molecole',.5);camera(1+.04*ss(0,dura(),s),()=>{colle(t);sole(SX,SY,100,t);raggio(SX,SY,600,TERRA+20,60,300,'#ffffff',.6);lente(540,1000,lerp(120,400,elast(ss(0,.8,s))),()=>{for(let i=0;i<9;i++){const x=300+(i%3)*240+(Math.floor(i/3)%2)*-40+22*Math.sin(t*1.3+i*2),y=770+Math.floor(i/3)*230+(i%2)*40+22*Math.cos(t*1.1+i);aria(x,y,38+12*g,t*(.6+.4*rnd(i))+i,i%4?'#ffffff':'#c3dcf2')}},{fondo:['#bfe6ff','#5fb1ee']})},540,1000);etichetta('molecole',700,1500-85,545,1060,0)},
 // 5 le rosse passano quasi tutte dritte
 (t,s)=>{const a=ss(P('onde')-.35,P('passano')+.4,t);fondoAria();molecole(t);[690,900,1085,1310].forEach((y,i)=>{if(i===2){const B=[640,1040];onda(-60,y,Math.atan2(B[1]-y,B[0]+60),720*Math.min(1,a*1.6),120,34,RO,{l:17,f:t*8});if(a>.62)onda(B[0],B[1],-.95,360*(a-.62)/.38,120,34,RO,{l:17,f:t*8,punta:true})}else onda(-60,y,0,1010*a,120,34,RO,{l:17,f:t*8,punta:true})})},
 // 6 le blu rimbalzano ovunque, quattro volte di piu'
 (t,s)=>{const a=da('blu',.6),r=da('rimbalzano',.7),q=da('quattro',.7);fondoAria();molecole(t);const C=[[540,800],[270,930],[700,1130]];
   [[320,680],[690,930]].forEach(([x,y],i)=>{onda(-60,y,0,(x+30)*a,84,30,BL,{l:15,f:t*9});for(let k=0;k<6;k++){const w=k/6*TAU+.52;onda(x+38*Math.cos(w),y+38*Math.sin(w),w,215*r,84,24,BL,{l:13,f:t*9,punta:true})}});
   if(q>0){con(()=>{X.globalAlpha=.72*q;X.fillStyle='#17305f';rr(110,1165,790,250,40);X.fill()});blocchi(420,1230,1,RO,'rosso',q);blocchi(420,1350,1+3*q,BL,'blu',q)}},
 // 7 il blu arriva da ogni punto del cielo
 (t,s)=>{const u=da('arriva',.9),ox=440,oy=1190;camera(1+.03*ss(0,dura(),s),()=>{colle(t);sole(150,620,70,t);for(let i=0;i<11;i++){const a=-Math.PI*(.06+.88*i/10),R=Math.min(700,(Math.cos(a)>0?950-ox:ox-45)/Math.abs(Math.cos(a)||1e-6)),x=ox+Math.cos(a)*R,y=oy+Math.sin(a)*R;const L=R-110;onda(x,y,Math.atan2(oy-y,ox-x),L*u*.94,84,18,BL,{l:14,f:t*9,punta:true})}ombra(ox,TERRA+18,110,18,.5);bimbo(ox,TERRA+20,250,{braccio:ss(.2,.8,s)})},540,1050)},
 // 8 sulla luna il cielo e' nero
 (t,s)=>{const n=da('nero',.4);camera(1.02+.05*ss(0,dura(),s),()=>{posto('luna',{z:1.04});sole(230,640,86,t,{c:['#ffffff','#ffffff','#fff2c4']});ombra(640,TERRA+10,230,34,.7);im('astronauta',620,TERRA+20,{h:560,ay:1});testo('niente aria',700,1290-590,{d:78,c:'#bfe2ff',a:da('aria')*(1-n)});testo('cielo nero',690,700,{d:78,c:'#ffdc2e',a:n})},540,1100)},
 // 9 il violetto rimbalza di piu', ma l'occhio lo vede poco
 (t,s)=>{const r=da('Rimbalza',.6),S1=ss(P('ma')-.2,P('ma')+.15,t),o=ss(P('nostri')-.35,P('nostri')-.05,t),oc=da('occhi',.3),po=da('poco',.5);if(S1<1){fondoAria();molecole(t);const a=da('violetto',.6);[[320,660],[700,900],[330,1170]].forEach(([x,y],i)=>{onda(-60,y,0,(x+30)*a,64,28,VI,{l:14,f:t*10});for(let k=0;k<9;k++){const w=k/9*TAU+.3+i*.4;onda(x+38*Math.cos(w),y+38*Math.sin(w),w,185*r,64,22,VI,{l:12,f:t*10,punta:true})}})}
   if(S1>0&&o<1)con(()=>{X.globalAlpha=S1;colle(t,{sf:12,cose:false,z:1.2});const m=da('Sole',.6);[720,880,1040].forEach((y)=>onda(330,y,0,610*m,84,26,BL,{l:20,f:t*9,punta:true}));onda(330,1210,0,610*m,64,26,VI,{l:16,f:t*10,punta:true});sole(215,965,170,t);testo('blu',640,620,{d:76,c:'#9fd0ff',a:m});testo('meno violetto',620,1330,{d:76,c:'#d5a8ff',a:da('meno')})});
   if(o>0)con(()=>{X.globalAlpha=o;colle(t,{sf:12,cose:false,z:1.2});occhio(690,960,480);onda(20,760,.30,440,84,26,BL,{l:24,f:t*9,punta:true});onda(20,1170,-.32,440,64,26,VI,{l:lerp(24,12,po),f:t*10,punta:true,a:1-.72*po});testo('blu',150,650,{d:80,c:'#9fd0ff',a:oc});testo('violetto',215,1330,{d:80,c:'#d5a8ff',a:oc})})},
 // 10 al tramonto attraversa piu' aria
 (t,s)=>{const cx=590,cy=1960,R=600,Q=745,T=ss(-.1,.5,s),m=da('molta',.5);X.fillStyle=grad(0,0,0,H,'#3b55c9','#7a6fe0','#f2a56b');X.fillRect(0,0,W,H);
   con(()=>{const g=X.createRadialGradient(cx,cy,R,cx,cy,Q);g.addColorStop(0,'#c9ecff');g.addColorStop(1,'#5bb5ff');X.fillStyle=g;X.beginPath();X.arc(cx,cy,Q,0,TAU);X.fill();const e=X.createRadialGradient(cx-150,cy-420,60,cx,cy,R);e.addColorStop(0,'#7fdc62');e.addColorStop(1,'#1f8a3a');X.fillStyle=e;X.beginPath();X.arc(cx,cy,R,0,TAU);X.fill()});
   const y0=cy-R,ex=cx,ey=y0-62,xa=cx-Math.sqrt(Q*Q-(cy-ey)*(cy-ey)),u=da('attraversa',.7);
   sole(ex,610,80,t,{al:.55});tratto([[ex,705],[ex,cy-Q]],{c:'#fff3b0',l:12,dash:[4,26],a:.75*T});tratto([[ex,cy-Q],[ex,ey-70]],{c:'#fff3b0',l:24,a:T*.8});testo('a mezzogiorno',ex+30,500,{d:60,a:T*.9});
   sole(95,ey,82,t,{c:['#fff2c9','#ffb84a','#ff6a2a']});tratto([[180,ey],[lerp(180,xa,cl(u*2)),ey]],{c:'#ffb84a',l:12,dash:[4,26]});if(u>.4)tratto([[xa,ey],[lerp(xa,ex-45,cl((u-.4)/.6)),ey]],{c:'#ff7a2a',l:24});
   testo('al tramonto',250,ey-140,{d:60,c:'#ffd0a0',a:da('tramonto')});ombra(ex,y0+4,40,9,.4);bimbo(ex,y0+6,96,{fx:-1});
   quota(xa,y0-10+26,ex-45,y0-10+26,'#ffdc2e',0);testo('poca aria',ex+45,1240,{d:54,al:'left',c:'#fff3b0',a:T*.95});testo('più aria',(xa+ex)/2-15,y0-118,{d:0.1+64*m,c:'#ffdc2e',a:m});etichetta('aria',900,1080,850,1335,.0)},
 // 11 il blu si perde, resta il rosso
 (t,s)=>{const p=ss(P('blu')-.2,P('strada')+.3,t),r=da('resta',.5);posto('sera',{z:1.04});sole(110,1130,92,t,{c:['#fff2c9','#ff9a3c','#ff4a1f']});albero(890,TERRA,300,'saturate(.9) brightness(.82) sepia(.35)');const Y=[1000,1130,1260];
   Y.forEach((y,i)=>{onda(215,y,0,lerp(300,620,ss(0,1,p*.6+r)),120,26,RO,{l:18,f:t*8,punta:true})});[[330,1050],[470,1190],[600,1075]].forEach(([x,y],i)=>{const q=cl(p*3-i);onda(215,y,0,(x-215)*Math.min(1,.4+q),84,22,BL,{l:14,f:t*9,a:1-.75*r});aria(x+20,y,24,t+i);for(let k=0;k<4;k++){const w=-Math.PI*(.18+.2*k)-(i%2)*.1;onda(x+20+34*Math.cos(w),y+34*Math.sin(w),w,230*q,84,20,BL,{l:13,f:t*9,punta:true,a:1-.65*r})}});
   con(()=>{X.globalAlpha=.24*r;X.fillStyle='#ff3a1a';X.fillRect(0,0,W,H)})},
 // 12 non e' dipinto: e' luce bianca che si sparpaglia
 (t,s)=>{const d=P('dipinto'),pe=ss(.0,.25,s)*(1-ss(P('luce')-.22,P('luce')+.05,t)),x=ss(P('non')+.05,P('dipinto')+.25,t)*pe,b=da('bianca',.4),u=da('sparpaglia',.8);camera(1+.03*ss(0,dura(),s),()=>{colle(t);if(pe>0){const v=ss(0,Math.max(.6,d-CUR.da),s),X0=lerp(480,860,v),yy=760+110*Math.sin(v*9);con(()=>{X.globalAlpha=pe;const Z=[];for(let i=0;i<=40;i++){const q=i/40*v;Z.push([lerp(480,860,q),760+110*Math.sin(q*9)])}tratto(Z,{c:'#0a4fe0',l:120});tratto(Z.map(([a,c])=>[a,c-22]),{c:'#2f7dff',l:46});X.translate(X0,yy);X.rotate(.6);X.fillStyle='#0a4fe0';X.beginPath();X.ellipse(0,20,58,80,0,0,TAU);X.fill();X.fillStyle=grad(-60,0,60,0,'#f4f6fa','#9aa6b6');rr(-58,60,116,90,10);X.fill();X.fillStyle=grad(-40,0,40,0,'#ffb35c','#c25a08');rr(-34,145,68,300,34);X.fill()});croce(640,900,170,x)}
   if(b>0){raggio(SX,SY,600,TERRA+20,70,330,'#ffffff',.78*b,b);for(let i=0;i<5;i++){const q=.26+.15*i,x0=lerp(SX,600,q),y0=lerp(SY,TERRA,q);for(const k of[-1,1]){const w=k<0?-2.4-.25*(i%3)+Math.PI*0:-.35-.28*(i%3);const L=(k<0?150:260)*u;onda(x0+k*(30+14*i),y0,k<0?Math.PI+.35-.3*(i%3):w,L,84,20,BL,{l:14,f:t*9,punta:true})}}}sole(SX,SY,118,t)},540,1000)},
];
