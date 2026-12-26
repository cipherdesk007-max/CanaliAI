// Mare di nuvole visto da un aereo: marcia nel volume, luce del sole con ombra dentro la nuvola. Si calcola una volta sola.
// nuvole W H az0 az1 el0 el1 out.ppm   (angoli in gradi; az 0 = verso -z, el 0 = orizzonte). Uscita: luce lineare x/(1+x) in sRGB.
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
typedef struct{float x,y,z;}v3; static inline v3 V(float x,float y,float z){v3 r={x,y,z};return r;}
static inline unsigned H(int x,int y,int z){unsigned h=x*374761393u^y*668265263u^z*1440662683u;h=(h^(h>>13))*1274126177u;return h^(h>>16);}
static inline float R(int x,int y,int z){return (H(x,y,z)&0xffffff)/16777215.f;}
static inline float no(float x,float y,float z){int i=floorf(x),j=floorf(y),k=floorf(z);float a=x-i,b=y-j,c=z-k;a=a*a*(3-2*a);b=b*b*(3-2*b);c=c*c*(3-2*c);
#define L(p,q,t) ((p)+((q)-(p))*(t))
 return L(L(L(R(i,j,k),R(i+1,j,k),a),L(R(i,j+1,k),R(i+1,j+1,k),a),b),L(L(R(i,j,k+1),R(i+1,j,k+1),a),L(R(i,j+1,k+1),R(i+1,j+1,k+1),a),b),c);}
static float dens(v3 p,int oct){ if(p.y<0||p.y>2.9f)return 0; float m=.55f*no(p.x*.16f+9,3,p.z*.16f)+.45f*no(p.x*.42f,7,p.z*.42f+4); // dove
 float to=fmaxf(0,m-.5f); float alt=.36f+1.5f*fmaxf(0,m-.36f)+9.f*to*to*2.2f+2.2f*to; if(alt>2.9f)alt=2.9f; float h=p.y/alt; if(h>1)return 0; float a=.5f,s=0,f=1.15f; float tot=0;
 for(int i=0;i<oct;i++){float n=no(p.x*f+i*17.1f,p.y*f*1.15f+i*3.f,p.z*f); n=1-fabsf(2*n-1); s+=a*(i<2?no(p.x*f+31,p.y*f,p.z*f+5):n);tot+=a;a*=.52f;f*=2.13f;}
 s/=tot; float cov=.17f+.52f*powf(h,1.5f); float d=(s-cov)*(m*1.3f+.35f); return d>0?fminf(1,d*5.5f):0;}
int main(int c,char**a){int W=atoi(a[1]),Hh=atoi(a[2]);float A0=atof(a[3]),A1=atof(a[4]),E0=atof(a[5]),E1=atof(a[6]);const float G=M_PI/180; float saz=atof(a[8])*G,sel=atof(a[9])*G;
 v3 S=V(sinf(saz)*cosf(sel),sinf(sel),-cosf(saz)*cosf(sel)); unsigned char*B=malloc(W*Hh*3);
 #pragma omp parallel for schedule(dynamic,4)
 for(int y=0;y<Hh;y++)for(int x=0;x<W;x++){float az=(A0+(A1-A0)*(x+.5f)/W)*G,el=(E1+(E0-E1)*(y+.5f)/Hh)*G; float acc[3]={0,0,0}; for(int aa=0;aa<2;aa++){ az=(A0+(A1-A0)*(x+.25f+.5f*aa)/W)*G; el=(E1+(E0-E1)*(y+(aa?.7f:.3f))/Hh)*G; v3 d=V(sinf(az)*cosf(el),sinf(el),-cosf(az)*cosf(el));
  float mu=d.x*S.x+d.y*S.y+d.z*S.z, u=fmaxf(d.y,0);
  float k=powf(1-u,5.f), k2=powf(1-u,14.f); float sky[3]={.022f+.20f*k+.80f*k2,.075f+.34f*k+.46f*k2,.26f+.52f*k+.16f*k2};
  float gl=powf(fmaxf(mu,0),6)*.22f+powf(fmaxf(mu,0),60)*.8f+powf(fmaxf(mu,0),900)*5.f; float sc[3]={1.f,.70f,.40f};
  // cirri sottili in alto
  if(d.y>.02f){float t=6/d.y;float n=no(d.x*t*.25f+d.z*t*.1f,1,d.z*t*.05f)*.5f+no(d.x*t*.7f+40,4,d.z*t*.12f)*.3f+no(d.x*t*2.2f,8,d.z*t*.4f)*.2f;float q=fmaxf(0,n-.60f)*.9f*fminf(1,d.y*6);for(int i=0;i<3;i++)sky[i]=sky[i]*(1-q)+q*(i==0?1.05f:i==1?.86f:.74f)*(1+.5f*gl);}
  float disk=mu>cosf(.45f*G)?30.f:0; float T=1,C[3]={0,0,0}; const float cy=4.9f;
  if(d.y<-.004f){float t0=(cy-2.9f)/-d.y,t1=cy/-d.y; t0=fmaxf(t0,0); t1=fminf(t1,160); float t=t0; float ph=(1-.36f)/(4*M_PI*powf(1+.36f-2*.6f*mu,1.5f))*.75f+(1-.04f)/(4*M_PI*powf(1+.04f+2*.2f*mu,1.5f))*.45f; int jit=H(x,y,9+aa)&1023; t+=.02f*jit/1024.f*fmaxf(1,t*.2f);
   int st=0; while(t<t1&&T>.012f&&st++<900){float dt=.011f+.0024f*t; v3 p=V(d.x*t,cy+d.y*t,d.z*t); int oc=t<14?7:t<40?6:4; float D=dens(p,oc);
     if(D>0){float sh=0,q=.07f;for(int i=0;i<6;i++){v3 s=V(p.x+S.x*q,p.y+S.y*q,p.z+S.z*q);sh+=dens(s,i<2?5:3)*q*.62f;q*=1.75f;}
       float ex=D*15.f, be=.78f*expf(-sh*11.f)+.22f*expf(-sh*2.6f), pw=1-.55f*expf(-D*7-sh*5); float hh=fminf(1,p.y/1.3f); float amb=.16f+.52f*hh; float Q=expf(-ex*dt); float li=be*pw*ph*46.f;
       float fg=1-expf(-powf(t/62.f,1.35f)); float I[3]={li*1.15f+amb*.34f,li*.86f+amb*.50f,li*.56f+amb*.82f}; float hz[3]={1.02f+gl*1.1f,.875f+gl*.72f,.90f+gl*.36f};
       for(int i=0;i<3;i++)C[i]+=T*(1-Q)*(I[i]*(1-fg)+hz[i]*fg); T*=Q;}
     t+=D>0?dt:dt*2.4f;}
   float hz[3]={1.02f+gl*1.1f,.875f+gl*.72f,.90f+gl*.36f}, deep[3]={.20f,.32f,.52f}; float fg=1-expf(-powf(cy/-d.y/70.f,1.35f)); for(int i=0;i<3;i++)C[i]+=T*(deep[i]*(1-fg)+hz[i]*fg); T=0;}
  float g[3],mx=0; for(int i=0;i<3;i++){float v=fminf(C[i]+T*(sky[i]+gl*sc[i]+disk),6.f); g[i]=.80f*powf(v,1.55f); mx=fmaxf(mx,g[i]);} for(int i=0;i<3;i++)acc[i]+=.5f*fminf(2.6f,g[i]/(1.f+.16f*mx)); }
  for(int i=0;i<3;i++){float v=sqrtf(acc[i]/2.6f); B[(y*W+x)*3+i]=fminf(255.f,v*255+((H(x,y,i)&255)/255.f));}
 }
 FILE*f=fopen(a[7],"wb");fprintf(f,"P6\n%d %d\n255\n",W,Hh);fwrite(B,1,W*Hh*3,f);}
