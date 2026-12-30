// I posti semplici: quando l'AI non ha disegnato il fondale, il motore se lo dipinge da solo, una volta per video (cielo, terreno, acqua, sotto l'acqua, stanza, stelle, dentro una cosa).
// Esce un'immagine come quella dell'AI: colore gia' pronto (sRGB) e, nell'alfa, quanto e' vicino. Da li' in poi la strada e' una sola (scena-posti.js).
// Solo conti: niente immagini scaricate, niente scritto per un argomento.
import { THREE } from './spiega.js';
export const TIPI = ['terra', 'acqua', 'sottacqua', 'cielo', 'stanza', 'spazio', 'dentro'], ORE = ['giorno', 'tramonto', 'notte'], MATERIE = ['sabbia', 'erba', 'roccia', 'neve', 'terriccio', 'asfalto', 'legno', 'piastrelle', 'acqua', 'nessuna'];

const TESTA = `precision highp float;precision highp int;varying vec2 q;uniform int uTipo,uMat,uOra;uniform float uOr,uAsp,uS,uSe;uniform vec3 uAl,uOz,uTe,uLc,uLd;
float h2(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
float h3(vec3 p){p=fract(p*.1031);p+=dot(p,p.zyx+31.32);return fract((p.x+p.y)*p.z);}
float n2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*f*(f*(f*6.-15.)+10.);return mix(mix(h2(i),h2(i+vec2(1,0)),f.x),mix(h2(i+vec2(0,1)),h2(i+vec2(1,1)),f.x),f.y);}
float n3(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);vec2 e=vec2(0,1);return mix(mix(mix(h3(i),h3(i+e.yxx),f.x),mix(h3(i+e.xyx),h3(i+e.yyx),f.x),f.y),mix(mix(h3(i+e.xxy),h3(i+e.yxy),f.x),mix(h3(i+e.xyy),h3(i+e.yyy),f.x),f.y),f.z);}
const mat2 G2=mat2(1.6,1.2,-1.2,1.6);
float fb(vec2 p,int n){float a=.5,s=0.;for(int i=0;i<8;i++){if(i>=n)break;s+=a*n2(p);p=G2*p+3.7;a*=.5;}return s;}
float cr(vec2 p,int n){float a=.5,s=0.,w=1.;for(int i=0;i<8;i++){if(i>=n)break;float v=1.-abs(2.*n2(p)-1.);v*=v;s+=a*v*w;w=clamp(v*1.6,0.,1.);p=G2*p+5.1;a*=.5;}return s;}
float fb3(vec3 p,int n){float a=.5,s=0.;for(int i=0;i<6;i++){if(i>=n)break;s+=a*n3(p);p=p*2.03+vec3(3.1,1.7,7.3);a*=.5;}return s;}
/* cumuli veri: uno strato di spessore vero, attraversato a passi, con la base piatta e la cima illuminata */
float nu(vec3 p,int n){float y=(p.y-13.)/11.;float cop=smoothstep(.46,.68,n2(p.xz*.0125+uSe*3.)*.72+.28*n2(p.xz*.04+uSe));float f=fb3(p*vec3(.075,.10,.075)+uSe*2.,n);return clamp((f-.80+.52*cop*(1.-pow(abs(y*1.5-.35),2.)*.55)*smoothstep(-.02,.10,y))*4.6,0.,1.);}
vec3 nuvole(vec3 d,vec3 s){float t=13./d.y,b=min(24./d.y,t+260.);if(t>900.)return s;float dt=(b-t)/44.,a=1.;t+=dt*h2(gl_FragCoord.xy);vec3 c=vec3(0.);for(int i=0;i<44;i++){vec3 p=d*t;float k=nu(p,5);if(k>.01){float l=nu(p+uLd*1.6,4)+nu(p+uLd*4.2,3)*1.2;float lu=exp(-l*1.5),g=1.-exp(-k*dt*.55);vec3 e=uLc*(uOra==2?.34:uOra==1?1.08:1.02)*lu+mix(uOz,uAl,.74)*(uOra==2?.42:.92)*(.62+.38*clamp((p.y-13.)/8.,0.,1.));e=mix(e,s,1.-exp(-t*.0021));c+=a*g*e;a*=1.-g;}t+=dt;if(a<.02)break;}return c+a*s;}
vec3 cielo(vec3 d,bool nubi){float e=max(d.y,0.),s=max(dot(d,normalize(vec3(uLd.x*.42,.10+.2*uLd.y,-1.))),0.);/* il chiarore si vede sempre, dalla parte della luce */vec3 c=mix(uOz,uAl,1.-exp(-e*(uOra==1?9.:15.)));c+=uLc*(pow(s,60.)*(uOra==1?.55:.22)+pow(s,9.)*(uOra==1?.22:.08))*(uOra==2?.4:1.);
if(uOra==2){vec2 g=vec2(atan(d.x,-d.z),d.y)*95.,i=floor(g);float r=h2(i+uSe),l=length(fract(g)-.5-.35*(vec2(h2(i+3.),h2(i+9.))-.5));c+=vec3(.85,.92,1.)*step(.90,r)*smoothstep(.10,.0,l)*(.35+1.6*h2(i+5.))*smoothstep(.0,.12,e);}
if(nubi&&d.y>.004)c=nuvole(d,c);
return c;}
`;
const TERRA = `
float piano(vec2 p){return smoothstep(9.,46.,length(p*vec2(.8,1.)));}
vec2 bosco(vec2 p){float b=0.,k=0.;for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){vec2 c=floor(p/5.)+vec2(x,y),o=(c+.5+.8*(vec2(h2(c),h2(c+31.))-.5))*5.;float si=step(.52,h2(c+77.)*.55+.55*n2(o*.035+uSe)),r=1.3+1.7*h2(c+11.),d=length(p-o)/r;if(d<1.&&si>.5){float v=r*1.5*sqrt(1.-d*d)*(.78+.34*n2(p*2.1+c));if(v>b){b=v;k=h2(c+5.);}}}return vec2(b,k);}
float alt(vec2 p,int n){float a=piano(p),h=0.,lon=smoothstep(60.,190.,-p.y);vec2 s=p+uSe*13.;
if(uMat==0){float w=fb(s*.03,3)*9.,u=(s.x*.42+s.y)*.060+w*.15,v=1.-abs(2.*fract(u+.5)-1.);v=pow(smoothstep(0.,1.,v),1.35);h=a*(3.4*v*(.35+1.1*n2(s*.021))+2.6*fb(s*.02,3)-2.5)*smoothstep(8.,60.,length(p))+smoothstep(90.,230.,-p.y)*9.*pow(cr(s*.008,3),1.3);h+=.012*sin((s.y+.45*s.x+1.7*fb(s*.35,3)*2.)*7.)*(1.-smoothstep(10.,40.,-p.y));h+=.10*(fb(s*.35,3)-.45);}
else if(uMat==1){h=a*(7.*fb(s*.022,4)-2.6)+.10*(fb(s*.5,4)-.45);h+=lon*26.*cr(s*.0085,n);if(p.y<-34.)h+=bosco(p).x*smoothstep(34.,46.,-p.y)*(1.-.4*lon);}
else if(uMat==3){h=a*(6.*fb(s*.024,4)-2.4)+.07*(fb(s*.4,3)-.45);h+=smoothstep(40.,150.,-p.y)*34.*cr(s*.0105,n);}
else if(uMat==2||uMat==4||uMat==9){float m=uMat==2?1.:.62;h=.16*(fb(s*.42,n)-.45)+(uMat==4?.05*sin(s.x*2.1+1.6*fb(s*.2,3)):.10*pow(n2(s*1.1),5.)*2.);h+=smoothstep(uMat==2?18.:42.,uMat==2?80.:150.,length(p))*m*32.*(cr(s*.014,n)-.10);h+=a*2.5*(fb(s*.05,4)-.5);}
else h=.012*(fb(s*3.,3)-.5);return h;}
vec3 suolo(vec3 p,vec3 n,float t){vec2 s=p.xz+uSe*13.;vec3 c=uTe;float g=fb(s*6.,4),m=fb(s*.6,4),v=smoothstep(60.,8.,t);
if(uMat==0){c*=.82+.30*m+.22*(g-.45)*v;c=mix(c,c*vec3(1.10,.94,.80),smoothstep(.35,.7,fb(s*.09,3)));}
else if(uMat==1){c*=.55+.75*m;c+=vec3(.05,.08,.0)*(fb(s*vec2(22.,9.),3)-.4)*v*2.;vec2 b=p.z<-34.?bosco(p.xz):vec2(0.);c=mix(c,uTe*mix(vec3(.24,.44,.30),vec3(.62,.80,.36),b.y)*(.35+1.25*fb(vec2(s.x*3.1+p.y*2.3,s.y*3.1-p.y*4.1),4)),smoothstep(.02,.25,b.x));vec2 fz=fract(s*5.)-.5;float fi=step(.965,h2(floor(s*7.*.7142857)))*smoothstep(.22,.12,length(fz));c=mix(c,h2(floor(s*7.)+3.)>.5?vec3(.95,.86,.25):vec3(.95,.92,.95),fi*v*smoothstep(.45,.6,m));float al=smoothstep(110.,170.,-p.z);c=mix(c,mix(vec3(.30,.34,.36),uTe,.35),al);}
else if(uMat==3){c=mix(vec3(.93,.96,1.),uTe,.35)*(1.+.12*m);float ro=smoothstep(.80,.62,n.y)*smoothstep(35.,60.,t);c=mix(c,vec3(.24,.26,.31)*(.7+.6*m),ro);c+=vec3(.7)*step(.996,h2(floor(s*40.)))*v*.5;}
else if(uMat==5){c*=.78+.35*g*v+.2*m;float r=abs(p.x+1.9);c=mix(c,vec3(.85,.80,.62),smoothstep(.10,.07,r)*step(.42,fract(p.z*.16))*.75);}
else{c*=.55+.62*m+.35*(g-.45)*v;float st=smoothstep(.35,.75,fract(p.y*.34+.8*fb(s*.03,3)));c=mix(c,c*vec3(1.22,1.02,.84),st*smoothstep(20.,50.,t));c*=mix(1.,.62,smoothstep(.75,.45,n.y));}
return c;}
float marcia(vec3 o,vec3 d,float mx){float t=.3,u=0.;for(int i=0;i<300;i++){vec3 p=o+d*t;float k=p.y-alt(p.xz,4);if(k<.0015*t){float a=u,b=t;for(int j=0;j<7;j++){float m=.5*(a+b);vec3 z=o+d*m;if(z.y<alt(z.xz,4))b=m;else a=m;}return b;}u=t;t+=max(k*.42,.006*t);if(t>mx||p.y>60.)break;}return -1.;}
/* case lontane: scatole con finestre, per i posti di citta' */
float case_(vec3 o,vec3 d,out vec3 col){float mi=1e9;col=vec3(0.);for(int i=0;i<34;i++){float f=float(i),z=-46.-f*3.4,x=(h2(vec2(f,uSe))-.5)*(44.+f*3.2),w=4.+7.*h2(vec2(f,3.)),a=6.+24.*pow(h2(vec2(f,8.)),1.7);if(abs(x)<3.+w*.3&&i<8)x+=x<0.?-9.:9.;vec3 lo=vec3(x-w*.5,-1.,z-w),hi=vec3(x+w*.5,a,z),A=(lo-o)/d,B=(hi-o)/d,m=min(A,B),M=max(A,B);float t=max(m.x,max(m.y,m.z)),e=min(M.x,min(M.y,M.z));if(t<e&&t>0.&&t<mi){mi=t;vec3 p=o+d*t,n=t==m.x?vec3(-sign(d.x),0,0):t==m.y?vec3(0,1,0):vec3(0,0,1);vec2 g=(n.z>.5?p.xy-vec2(x,0.):p.zy)*vec2(.9,.75),k=fract(g);float fi=step(.22,k.x)*step(k.x,.78)*step(.25,k.y)*step(k.y,.8)*step(n.y,.5),on=step(uOra==0?.93:.45,h2(floor(g)+f));vec3 b=mix(uTe,mix(vec3(.62,.50,.42),vec3(.52,.58,.66),h2(vec2(f,5.))),.75);b*=.35+.75*max(dot(n,uLd),0.);col=mix(b,mix(mix(uAl,uOz,.5)*.55,vec3(1.,.78,.42)*1.1,on),fi*.85);}}return mi<1e8?mi:-1.;}
vec4 posto(vec3 o,vec3 d){vec3 c;float t=marcia(o,d,420.),v=0.;vec3 cc;float tb=uMat==5?case_(o,d,cc):-1.;vec3 ae=mix(uOz,cielo(normalize(vec3(d.x,.03,d.z)),false),.6);
if(tb>0.&&(t<0.||tb<t))return vec4(mix(cc,ae,1.-exp(-tb*.0065)),.10+4./tb);
if(t<0.)return d.y<0.?vec4(ae,.02):vec4(cielo(d,true),0.);vec3 p=o+d*t;float e=max(.012,.0022*t);vec3 n=normalize(vec3(alt(p.xz-vec2(e,0),7)-alt(p.xz+vec2(e,0),7),2.*e,alt(p.xz-vec2(0,e),7)-alt(p.xz+vec2(0,e),7)));
float s=1.,k=.05+.004*t;vec3 a=p+n*k;for(int i=0;i<34;i++){vec3 z=a+uLd*k;float h=z.y-alt(z.xz,3);s=min(s,9.*h/k);if(s<.0)break;k+=max(.12,h*.7);if(k>90.)break;}s=smoothstep(0.,1.,s);
float df=max(dot(n,uLd),0.),am=.5+.5*n.y,bk=max(dot(n,normalize(vec3(-uLd.x,.25,-uLd.z))),0.);vec3 b=suolo(p,n,t),lu=uLc*(uOra==2?.42:1.22)*df*s+mix(uOz,uAl,.55)*(uOra==2?.55:.52)*am+uOz*.14*bk;c=b*lu;if(uMat==3)c+=uLc*pow(max(dot(reflect(d,n),uLd),0.),18.)*.18*s;
float f=1.-exp(-pow(t*.0052,1.25));c=mix(c,ae,f);return vec4(c,clamp(.02+3.2/t,0.,1.));}`;
const ACQUA = `
float on(vec2 p){float a=0.,k=1.;for(int i=0;i<6;i++){a+=k*(1.-abs(2.*n2(p)-1.));p=G2*p+2.3;k*=.46;}return a;}
float isola(vec2 s){return cr(s*.012,6)*17.*smoothstep(.44,.72,n2(s*.0062+uSe))-1.5;}
vec4 posto(vec3 o,vec3 d){vec3 c;float t=1e9;/* coste lontane */float ti=-1.;for(int i=0;i<150;i++){float k=95.+float(i)*2.6;vec3 p=o+d*k;if(p.y+1.<isola(p.xz+uSe*31.)){float a=k-2.6,b=k;for(int j=0;j<6;j++){float m=.5*(a+b);vec3 z=o+d*m;if(z.y+1.<isola(z.xz+uSe*31.))b=m;else a=m;}ti=b;break;}}
if(d.y<-.0004){t=-o.y/d.y;if(ti<0.||t<ti){vec3 p=o+d*t;vec2 s=p.xz*vec2(.8,1.35)+uSe*9.;float e=.02+.004*t,am=.115/(1.+t*.022),h=on(s*.9);vec3 n=normalize(vec3((h-on((s+vec2(e,0))*.9))*am/e,1.,(h-on((s+vec2(0,e))*.9))*am/e));vec3 r=reflect(d,n);r.y=abs(r.y);float f=.03+.97*pow(1.-max(dot(-d,n),0.),5.);f=min(f,.72);vec3 pr=mix(uTe*.55,uTe*1.35,smoothstep(.55,1.5,h)*.75);c=mix(pr,cielo(r,false),f);c+=uLc*pow(max(dot(r,uLd),0.),240.)*2.2;c+=uLc*.10*smoothstep(1.35,1.75,h);float fo=1.-exp(-t*.0045);c=mix(c,uOz,fo*.75);return vec4(c,clamp(.02+3.2/t,0.,1.));}}
if(ti>0.){vec3 p=o+d*ti;vec2 s=p.xz+uSe*31.;float e=.8,h=isola(s);vec3 n=normalize(vec3(h-isola(s+vec2(e,0)),e,h-isola(s+vec2(0,e))));c=mix(vec3(.16,.24,.16),vec3(.36,.32,.28),smoothstep(.5,.8,n.y))*(uLc*max(dot(n,uLd),0.)*1.2+mix(uAl,uOz,.5)*.6);c=mix(c,uOz,1.-exp(-ti*.0027));return vec4(c,.03);}
return vec4(cielo(d,true),0.);}`;
const SOTTO = `
float fo(vec2 p){vec2 s=p+uSe*17.;float a=smoothstep(7.,26.,length(p));return .10*(fb(s*.5,4)-.45)+a*(4.2*fb(s*.055,4)-1.3)+a*5.5*pow(cr(s*.045,5),1.6)*1.6;}
float ca(vec2 p){float a=n2(p*1.3+2.*vec2(n2(p*.9),n2(p*.9+4.))),b=n2(p*1.7+3.+2.*vec2(n2(p*1.1+8.),n2(p)));return pow(max(0.,1.-abs(a-b)*1.6),9.);}
vec4 posto(vec3 o,vec3 d){vec3 ac=mix(uOz*.62,uAl*1.15,smoothstep(-.05,.36,d.y+.05*n2(d.xy*9.)));vec3 c;float t=.4;bool si=false;/* mare aperto: niente fondale */if(uMat!=9)for(int i=0;i<150;i++){vec3 p=o+d*t;float k=p.y-fo(p.xz);if(k<.002*t){si=true;break;}t+=max(k*.45,.008*t);if(t>95.)break;}float v=0.;
if(si){vec3 p=o+d*t;float e=.02+.002*t;vec3 n=normalize(vec3(fo(p.xz-vec2(e,0))-fo(p.xz+vec2(e,0)),2.*e,fo(p.xz-vec2(0,e))-fo(p.xz+vec2(0,e))));vec2 s=p.xz+uSe*17.;vec3 b=mix(uTe*(.7+.5*fb(s*2.,4)),mix(uTe,uOz,.5)*.42*(.6+.8*fb(s*3.,4)),smoothstep(.86,.6,n.y));c=b*(uLc*(.30+.7*max(n.y,0.))*(.55+1.5*ca(s*.9)*exp(-t*.03))+uAl*.35);v=clamp(3./t,0.,1.);c=mix(c,ac,1.-exp(-t*.050));}else c=ac;
/* i raggi che scendono dalla superficie */vec2 u=vec2(d.x+.22*d.y,d.y);float an=(u.x+.35)/(1.35-u.y*1.1);float r=smoothstep(.42,.95,n2(vec2(an*17.+uSe,.3)))*.6+smoothstep(.5,.95,n2(vec2(an*41.+uSe,3.)))*.4;c+=mix(uLc,uAl,.35)*r*smoothstep(-.20,.32,u.y)*.42*(si?1.-exp(-t*.07):1.);
c+=uLc*.35*pow(clamp(d.y*2.6,0.,1.),2.);return vec4(c,v);}`;
const CIELO = `/* un mare di nuvole visto da sopra: gobbe tonde con le pieghe nette, luce radente da dietro, ombre nelle valli */
float bo(vec2 p){return abs(2.*n2(p)-1.);}
float hh(vec2 s,int n){float g=n2(s*.045+uSe),h=-5.1+2.9*g*g+(1.4+1.2*g)*bo(s*.26+uSe*2.)+.85*bo(G2*s*.25+4.);if(n>1)h+=.48*bo(s*1.05+7.);if(n>2)h+=.28*bo(G2*s*1.1+2.);return h;}
float den(vec3 p,int n){float h=hh(p.xz,n);return clamp((h-p.y)*1.7+(n>1?(fb3(p*vec3(1.1,1.5,1.1)+uSe,n>2?5:3)-.5)*2.3:0.),0.,1.);}
vec4 posto(vec3 o,vec3 d){vec3 s=cielo(d,false);{float e=max(d.y,.0);vec2 c=d.xz/(e+.12);float k=fb(vec2(c.x*.9+c.y*.25,c.y*2.6)+uSe*5.,6);s=mix(s,mix(uOz,uLc,.6)*1.05,smoothstep(.50,.80,k)*.55*smoothstep(.03,.2,e)*(uOra==2?.3:1.));}
vec3 c=vec3(0.);float a=1.,v=0.,t=.6;t+=.2*h2(gl_FragCoord.xy);vec3 lb=normalize(vec3(uLd.x,max(.26,uLd.y*.7),uLd.z));
for(int i=0;i<150;i++){vec3 p=d*t;if(t>210.||a<.02||(d.y>0.&&p.y>1.8))break;float gi=p.y-hh(p.xz,1);if(gi>1.7){t+=max(.12,min(gi*.55,.10*t+.4));continue;}float dt=.07+.017*t,k=den(p,3);if(k>.01){float l=0.,q=.22;for(int j=0;j<5;j++){l+=den(p+lb*q,2)*q*.8;q*=1.75;}float lu=exp(-l*2.7),po=1.-exp(-k*3.),y=clamp((p.y+4.2)/3.6,0.,1.);vec3 e=uLc*(uOra==2?.50:1.30)*lu*(.45+.7*po)+mix(uTe,uAl,.55)*(uOra==2?.36:.60)*(.10+.95*y*y);e=mix(e,mix(uOz,s,.4),1.-exp(-t*.010));float g=1.-exp(-k*dt*4.5);c+=a*g*e;v+=a*g*clamp(2.2/t,0.,1.);a*=1.-g;}t+=dt;}return vec4(c+a*(d.y<0.?mix(uOz,s,.4):s),v);}`;
const STANZA = `
/* una stanza: parete di fondo con una finestra, pavimento, la luce che entra in diagonale */
vec4 posto(vec3 o,vec3 d){float X=4.6,Z=-8.6,Y=4.4;vec3 lo=vec3(-X,0.,-60.),c;float tx=d.x>0.?(X-o.x)/d.x:(-X-o.x)/d.x,ty=d.y>0.?(Y-o.y)/d.y:-o.y/d.y,tz=(Z-o.z)/d.z;if(d.z>-.001)tz=1e9;float t=min(abs(tx),min(abs(ty),tz));vec3 p=o+d*t;bool wz=t==tz,wy=t==abs(ty),pav=wy&&d.y<0.;vec3 pa=uOz,L=normalize(vec3(sign(uLd.x+.01)*.72,.62,-.32));
float sx=sign(uLd.x+.01);vec2 fc=vec2(sx*2.45,2.15),fr=vec2(1.35,1.30);
vec3 n=wz?vec3(0,0,1):wy?vec3(0,d.y<0.?1:-1,0):vec3(-sign(d.x),0,0);
if(pav){vec2 g=p.xz;if(uMat==7||uMat==8){vec2 k=abs(fract(g*.85)-.5);float ju=smoothstep(.485,.465,max(k.x,k.y));c=uTe*(.82+.16*mod(floor(g.x*.85)+floor(g.y*.85),2.)+.12*fb(g*3.,4));c*=mix(.62,1.,ju);}else{float r=floor(g.x*2.1),y=g.y*.42+h2(vec2(r,4.))*7.;float ju=smoothstep(.0,.035,fract(g.x*2.1))*smoothstep(1.,.965,fract(g.x*2.1))*smoothstep(0.,.008,fract(y));c=uTe*(.68+.42*h2(vec2(r,floor(y)))+.34*(fb(vec2(g.x*22.,g.y*1.6),4)-.45));c*=mix(.5,1.,ju);}}
else{c=pa*(.93+.12*fb(p.xy*1.4+p.z,4));if(!wy){float zo=smoothstep(1.02,1.0,p.y);float bo=smoothstep(.03,.0,abs(p.y-1.02))+smoothstep(.30,.28,p.y);vec2 u=wz?p.xy:p.zy;float pn=smoothstep(.02,.0,abs(abs(fract(u.x*.75)-.5)-.38))*step(.42,p.y)*step(p.y,.92);c=mix(c,mix(pa,uAl,.55)*(1.-.28*pn),zo);c=mix(c,mix(pa,vec3(1.),.35),clamp(bo,0.,1.)*.75);}}
/* luce: la finestra illumina il pavimento e la parete di fronte; angoli piu' scuri */
float ao=1.;ao*=mix(.55,1.,smoothstep(0.,1.5,X-abs(p.x)))*mix(.62,1.,smoothstep(0.,1.5,p.z-Z+(wz?9.:0.)))*mix(.66,1.,smoothstep(0.,.9,p.y+(pav?9.:0.)));vec3 w=vec3(fc,Z)-p;float dw=length(w);float di=(wz?.5:max(dot(n,w/dw),0.))*9./(dw*dw+4.)+.16;vec3 lu=uLc*di*1.15+mix(uOz,uAl,.5)*.52;
{vec2 s=p.xz;float k=(p.z-Z)/.62;vec2 z=vec2(p.x+sx*.80*k,p.y+k*.55);vec2 e=abs(z-fc)/fr;float ma=smoothstep(1.03,.93,max(e.x,e.y))*smoothstep(.035,.07,abs(z.x-fc.x))*smoothstep(.035,.07,abs(z.y-fc.y));if(!wz)lu+=uLc*ma*(uOra==2?.45:1.25)*smoothstep(8.,1.,k);}
c*=lu*ao;
if(wz){vec2 e=abs(p.xy-fc)/fr;float m=max(e.x,e.y);if(m<1.){vec3 f=mix(uOz,uAl,smoothstep(1.,3.6,p.y))*(uOra==2?.7:1.05)+uLc*(uOra==2?.10:.42);float al=fb(p.xy*vec2(1.7,2.3)+uSe,5);f=mix(f,uTe*.45+uAl*.25,smoothstep(.02,-.06,p.y-1.35-1.1*al)*.8);float te=min(abs(p.x-fc.x),abs(p.y-fc.y));f=mix(vec3(.93)*lu*.75,f,smoothstep(.045,.06,te)*smoothstep(1.,.95,m));c=f;}else if(m<1.12)c=mix(vec3(.95),pa,.12)*lu*.95;/* davanzale */
/* due mensole, con quello che una stanza ha */vec2 u=p.xy-vec2(-sx*2.35,0.);for(int i=0;i<2;i++){float y=1.75+float(i)*1.05;if(abs(u.x)<1.25){float h=u.y-y;if(abs(h)<.045)c=mix(uTe,vec3(.7,.5,.32),.4)*lu*.9;else if(h>0.&&h<.75){float k=floor((u.x+1.25)*7.),r=h2(vec2(k,float(i)+uSe)),a=.34+.30*r;if(h<a&&r>.22){vec3 q=mix(mix(uAl,uTe,h2(vec2(k,7.))),h2(vec2(k,2.))>.55?vec3(.85,.45,.22):vec3(.88,.84,.76),.55);float f=fract((u.x+1.25)*7.);c=q*lu*(.55+.5*smoothstep(0.,.22,f)*smoothstep(1.,.8,f));}else c*=.80;}else if(h<0.&&h>-.22)c*=.72+.28*smoothstep(0.,-.22,h);}}}
{/* pulviscolo nella luce */float k=max(0.,1.-abs((d.x*8.-fc.x*1.1)+(d.y*8.+.6)*1.1*sx)*.34);c+=uLc*.10*k*(uOra==2?.4:1.);}
return vec4(c,wz?.16:clamp(1.6/t,0.,1.));}`;
const SPAZIO = `
vec4 posto(vec3 o,vec3 d){vec2 u=vec2(d.x,d.y);float b=u.y*.8+u.x*.5+.02;vec2 w=vec2(fb(u*7.+uSe,5),fb(u*7.+uSe+5.,5))-.45;float f=fb(u*9.+w*2.6+uSe,7),g=fb(u*16.-w*2.+3.,6);vec3 c=uTe*.05+uAl*.07;c+=mix(uAl,uOz,smoothstep(.35,.75,g))*pow(smoothstep(.30,.95,f+.30*exp(-b*b*34.)-.06),2.2)*1.0;c*=1.-.62*smoothstep(.45,.72,g)*exp(-b*b*40.);
for(int i=0;i<3;i++){float k=60.+70.*float(i);vec2 z=u*k+uSe*float(i+1),j=floor(z);float r=h2(j),l=length(fract(z)-.5-.6*(vec2(h2(j+2.),h2(j+6.))-.5));vec3 t=mix(vec3(1.,.82,.62),vec3(.72,.85,1.),h2(j+4.));c+=t*step(.80,r)*(exp(-l*l*260.)*1.5+exp(-l*l*30.)*.10*step(.965,r)*4.)*(.3+1.1*h2(j+8.));}
/* un pianeta grande in basso, coi bordi d'aria */vec3 C=vec3(9.,-61.,-60.);float R=57.5;vec3 oc=o-C;float B=dot(oc,d),D=B*B-dot(oc,oc)+R*R;float mis=sqrt(max(dot(oc,oc)-B*B,0.));vec3 L=normalize(vec3(uLd.x,.55,uLd.z*.5+.15));float v=0.;
if(D>0.&&-B-sqrt(D)>0.){float t=-B-sqrt(D);vec3 p=o+d*t,n=(p-C)/R;float m=fb3(n*5.+uSe,6),nu=fb3(n*vec3(9.,14.,9.)+m*2.,6),l=max(dot(n,L),0.),bo=pow(1.-max(dot(-d,n),0.),3.);vec3 b=mix(uTe*.55,uTe*1.25,smoothstep(.36,.62,m));b=mix(b,uOz*.45+.08,smoothstep(.52,.44,m)*.7);b=mix(b,vec3(.95),smoothstep(.50,.74,nu)*.75);c=b*uLc*(l*1.35+.02)+uAl*bo*1.1*(.15+l);v=.12;}
else{float e=max(mis-R,0.);c+=mix(uAl,uOz,.35)*exp(-e*1.5)*.9*(.35+.65*max(dot(normalize(o+d*max(-B,0.)-C),L),0.));}return vec4(c,v);}`;
const DENTRO = `
/* dentro una cosa: una cavita' che va in fondo, pareti morbide con la luce che le attraversa */
vec2 asse(float z){return vec2(.9*sin(z*.17+uSe)-.9*sin(uSe),.5*sin(z*.13+uSe*2.)-.5*sin(uSe*2.)+.1);}
float ca(vec3 p){vec2 a=p.xy-asse(-p.z);float r=length(a*vec2(1.,.82)),an=atan(a.y,a.x);return 2.9+.35*sin(an*3.+p.z*.5)-r-1.15*(fb3(p*.55+uSe,4)-.45)-.45*pow(1.-abs(sin(p.z*.95+.8*n2(vec2(an*1.3,p.z*.2)))),2.)-.18*(fb3(p*2.3,3)-.45);}
vec4 posto(vec3 o,vec3 d){vec3 p,c;float t=.2;bool si=false;for(int i=0;i<150;i++){p=o+d*t;float k=ca(p);if(k<.004*t){si=true;break;}t+=k*.42;if(t>60.)break;}vec2 e=vec2(.03+.003*t,0.);vec3 n=normalize(vec3(ca(p+e.xyy)-ca(p-e.xyy),ca(p+e.yxy)-ca(p-e.yxy),ca(p+e.yyx)-ca(p-e.yyx)));float v=fb3(p*1.4+uSe,5),ve=pow(1.-abs(2.*fb3(p*.9+3.,4)-.92),10.),lu=max(dot(n,normalize(vec3(uLd.x,.7,.55))),0.),bo=pow(1.-max(dot(n,-d),0.),2.2),dietro=smoothstep(.0,1.,.5-.5*n.z);
vec3 b=mix(uTe,mix(uTe,uOz,.6),v);c=b*(uLc*lu*.95+uAl*.34);c+=uOz*(.40*bo+.30*dietro)*(.6+.8*v);c=mix(c,uTe*.32+uOz*.10,ve*.45);c+=uLc*pow(max(dot(reflect(d,n),normalize(vec3(uLd.x,.7,.55))),0.),26.)*.30;
float f=1.-exp(-t*.060);vec3 fo=mix(uOz*1.12,uLc,.35)*(uOra==2?.6:1.);c=mix(c,mix(uAl,fo,exp(-t*.0)*smoothstep(4.,26.,t)),f);return vec4(si?c:fo,clamp(1.5/t,0.,1.)*.8);}`;
const CORPI = { terra: TERRA, acqua: ACQUA, sottacqua: SOTTO, cielo: CIELO, stanza: STANZA, spazio: SPAZIO, dentro: DENTRO };
const CODA = `void main(){vec3 d=normalize(vec3((q.x-.5)*uS*uAsp,(q.y-(1.-uOr))*uS,-1.)),o=vec3(0.,1.,0.);vec4 r=posto(o,d);vec3 c=max(r.rgb,0.);float m=max(c.r,max(c.g,c.b));c/=1.+max(0.,m-.72)*.62;c=mix(c*12.92,1.055*pow(max(c,vec3(1e-5)),vec3(1./2.4))-.055,step(.0031308,c));c+=(h2(gl_FragCoord.xy)-.5)/255.;gl_FragColor=vec4(clamp(c,0.,1.),r.a);}`;

/** Dipinge il posto e restituisce la tela (WebGLRenderTarget). A strisce: su un telefono un disegno solo troppo lungo farebbe cadere la grafica. */
export function dipingi(renderer, p, { seme = 1, w = 832, h = 1248, luce, S = 0.64, or = 0.42 }) {
  const rt = new THREE.WebGLRenderTarget(w, h, { type: THREE.UnsignedByteType, depthBuffer: false, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter, magFilter: THREE.LinearFilter }); const lin = (x) => new THREE.Color(x);
  const u = { uTipo: { value: TIPI.indexOf(p.tipo) }, uMat: { value: Math.max(0, MATERIE.indexOf(p.materia)) }, uOra: { value: Math.max(0, ORE.indexOf(p.ora)) }, uOr: { value: or }, uAsp: { value: w / h }, uS: { value: S }, uSe: { value: (seme % 97) * 0.37 }, uAl: { value: lin(p.colori.alto) }, uOz: { value: lin(p.colori.orizzonte) }, uTe: { value: lin(p.colori.terra) }, uLc: { value: lin(p.luce.colore) }, uLd: { value: luce } };
  const m = new THREE.ShaderMaterial({ uniforms: u, depthTest: false, depthWrite: false, blending: THREE.NoBlending, toneMapped: false, vertexShader: 'varying vec2 q;void main(){q=uv;gl_Position=vec4(position.xy,0.,1.);}', fragmentShader: TESTA + CORPI[p.tipo] + CODA }), s = new THREE.Scene(), k = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), m), cam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1); k.frustumCulled = false; s.add(k);
  const tm = renderer.toneMapping, prima = renderer.getRenderTarget(), auto = renderer.autoClear, om = renderer.shadowMap.autoUpdate; renderer.toneMapping = THREE.NoToneMapping; renderer.autoClear = false; renderer.shadowMap.autoUpdate = false; rt.scissorTest = true; const n = 12, gl = renderer.getContext(); rt.texture.generateMipmaps = false;
  for (let i = 0; i < n; i++) { const a = Math.max(0, Math.round((h * i) / n) - 2), b = Math.round((h * (i + 1)) / n); rt.scissor.set(0, a, w, b - a); if (i === n - 1) rt.texture.generateMipmaps = true; renderer.setRenderTarget(rt); renderer.render(s, cam); gl.flush(); }
  rt.scissorTest = false; renderer.setRenderTarget(prima); renderer.toneMapping = tm; renderer.autoClear = auto; renderer.shadowMap.autoUpdate = om; k.geometry.dispose(); m.dispose(); rt.texture.userData.condivisa = true; return rt;
}
