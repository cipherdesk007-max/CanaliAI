// L'uragano visto dallo spazio, e aperto a spicchio: il vapore sale attorno all'occhio, l'aria gira ed esce in alto.
import { THREE, V, maglia, superficie, tubo, palla } from './scienza-mat.js';
import { sciame, frecce, s01, c01, lerp, esce, resto, caso, TAU } from './scienza-processi.js';
const G = THREE.Group;
const NUBE = `vec2 nube(float r,float an,float h){float occ=mix(.02,.21,uF);float sp=an-2.35*log(r+.09)+uR/(.35+r*1.1);vec2 dv=vec2(cos(sp),sin(sp)),qx=r*vec2(cos(an),sin(an));
    float br=.5+.5*cos(sp*2.+.6*fbm(vec3(qx*2.2,3.))),br2=.5+.5*cos(sp*5.+1.7),fl=fbm(vec3(dv*(1.2+r*1.4),r*4.2)*1.7),fi=fbm(vec3(dv*(3.+r*6.),r*13.+h*.8)*1.9);
    float cen=smoothstep(1.25,.4,r)*uF,d=mix(br*.62+br2*.16+.16,1.,cen)*(.5+.9*fl)+.55*(fi-.45);float bordo=mix(1.55,2.35,.35+.65*br)*mix(.62,1.,uF);
    d*=smoothstep(bordo,bordo*.55,r);d*=smoothstep(occ,occ+.05+.10*h,r-.07*h*h);float so=.17+.52*h+(1.-uF)*.1;return vec2(d,smoothstep(so,so+.14,d));}`;
const SPI = 'float an=atan(vP.z,vP.x),r=length(vP.xz);';
export function uragano(p, K) {
  const g = new G(), uF = { value: 1 }, uR = { value: 0 }, uTa = { value: 0 }, R = 2.0;
  // mare
  const mg = new THREE.PlaneGeometry(9, 9, 1, 1); mg.rotateX(-Math.PI / 2); const mare = maglia(mg, K.M({ c: '#0a2f52', r: 0.35, lacca: 0.6, laccaR: 0.3, glsl: 'float r=length(vP.xz);alt=.03*fbm(vP*9.+vec3(0.,uT*.2,0.));col=mix(vec3(.012,.07,.15),vec3(.004,.02,.05),smoothstep(.5,2.6,r));col+=vec3(.05,.10,.13)*smoothstep(.62,.8,vn(vP*26.))*smoothstep(1.4,.3,r);float bo=smoothstep(2.7,1.9,r);col*=bo;luce=col*.25;' }), { cast: false }); mare.position.y = -0.5; g.add(mare);
  // il corpo di nuvole: gusci sottili uno sull'altro; le braccia sono la stessa spirale a ogni quota (emisfero nord: antiorario visto dall'alto)
  const nG = 34, disco = superficie((u, v, q) => { const a = u * TAU, r = 0.05 + v * 2.35; q.set(r * Math.cos(a), 0, r * Math.sin(a)); }, 180, 60), nubi = [];
  for (let i = 0; i < nG; i++) { const h = i / (nG - 1), uH = { value: h }, m = maglia(disco, K.M({ vivi: true, c: '#ffffff', r: 1, env: 0.55, lati: 2, u: { uF, uR, uTa, uH }, funz: NUBE, vert: 'float rr=length(transformed.xz);float ax=smoothstep(.02,.05,uTa);transformed.y=-.36+uH*mix(.17+.12*exp(-pow((rr-.34)/.6,2.)),.36+.5*exp(-pow((rr-.34)/.55,2.)),ax)*mix(.5,1.,uF)-.04*rr*uH;', glsl: `${SPI}
    float ta=smoothstep(.02,.05,uTa);if(uTa>0.){float da=mod(an-1.5708+3.14159,6.28318)-3.14159;if(abs(da)<uTa)discard;}
    vec2 q=nube(r,an,uH);float d=q.x,a=q.y,occ=mix(.02,.21,uF),fi=fbm(vec3(vP.xz*7.,uH*2.));if(a<.02)discard;alt=.10*d;
    float om=smoothstep(.2,.8,fi);col=mix(vec3(.16,.22,.30),vec3(.95,.97,1.),pow(uH,.75))*mix(.6,1.1,om);col*=mix(.55,1.,smoothstep(occ,occ+.3,r+uH*.25));alfa=a*mix(.55,.8,uH);` , alfa: 1 }), { cast: false, riceve: false, ordine: 3 + i }); m.material.depthWrite = false; g.add(m); nubi.push(m); }
  // le due facce del taglio: la stessa nuvola vista di fianco, per leggere quanto e' alta
  const facce = [-1, 1].map((l) => { const an = Math.PI / 2 + l * 0.92, m = maglia(superficie((u, v, q) => { const r = 0.06 + u * 2.3; q.set(r * Math.cos(an), -0.36 + v * (0.36 + 0.5 * Math.exp(-(((r - 0.34) / 0.55) ** 2))) - 0.04 * r * v, r * Math.sin(an)); }, 90, 24), K.M({ c: '#ffffff', r: 1, env: 0.5, lati: 2, alfa: 1, u: { uF, uR }, funz: NUBE, glsl: `float r=.06+vU.x*2.3,h=vU.y;vec2 q=nube(r,${an.toFixed(4)},h);if(q.y<.05)discard;float gr=fbm(vec3(r*9.,h*7.,uT*.2)),pa=exp(-pow((r-.36-.12*h)/.12,2.));col=mix(vec3(.17,.24,.33),vec3(.80,.86,.92),clamp(h*.7+gr*.65-.15,0.,1.));col=mix(col,vec3(1.,.55,.25)*(.5+gr),pa*.55);luce=vec3(.9,.35,.1)*pa*.12;alfa=q.y;` }), { cast: false, riceve: false, ordine: 50 }); g.add(m); return m; });
  // vapore: palline azzurre dal mare, che girano verso il centro, salgono nella parete dell'occhio ed escono in alto
  const n = 900, F = caso(K, n, (i, r) => [r(), r(), r(), r()]), via = (s, a0, d, out) => { // s 0..1: 0-.45 a pelo d'acqua verso il centro, .45-.75 su, .75-1 fuori in alto
    let r, y; if (s < 0.45) { const k = s / 0.45; r = lerp(2.0, 0.36, Math.pow(k, 0.8)); y = -0.44 + 0.1 * d + 0.06 * k; } else if (s < 0.75) { const k = (s - 0.45) / 0.3; r = 0.36 + 0.10 * k * k; y = lerp(-0.34 + 0.08 * d, 0.62, s01(k)); } else { const k = (s - 0.75) / 0.25; r = lerp(0.46, 1.7, k * k * 0.6 + 0.4 * k); y = 0.62 + 0.1 * Math.sin(k * Math.PI) - 0.18 * k + 0.05 * d; }
    const verso = s < 0.75 ? 1 : -0.35, gir = s < 0.75 ? 2.35 * Math.log(2.1 / (r + 0.09)) : 2.35 * Math.log(2.1 / 0.55) - 0.9 * Math.log((r + 0.09) / 0.55); void verso; out.set(r * Math.cos(-(a0 + gir)), y, r * Math.sin(-(a0 + gir))); return out; };
  const col = [new THREE.Color('#5fb4ff'), new THREE.Color('#ff8a3c')], ar = sciame(K, n, () => '#6db9ff', { r: 0.3, lacca: 0.8, glsl: 'luce=col*.32;' }, palla(8, 6)), caldo = sciame(K, 340, () => '#ff7a2a', { r: 0.3, lacca: 0.8, glsl: 'luce=col*.45;' }, palla(8, 6)); g.add(ar.m, caldo.m); void col;
  const FC = caso(K, 340, (i, r) => [r(), r(), r(), r()]), fu = frecce(K, 4, 0.04, '#f4f6f8'), fo = frecce(K, 4, 0.034, '#6db9ff'); g.add(...fu.pezzi, ...fo.pezzi);
  const venti = [0, 1, 2, 3, 4, 5].map((i) => { const P = []; for (let j = 0; j <= 60; j++) P.push(via(0.02 + (j / 60) * 0.4, (i / 6) * TAU, 0.9, V())); return P; }), uW = { value: 0 }, wm = K.M({ c: '#8fd0ff', r: 1, env: 0, u: { uW }, alfa: 1, glsl: 'if(vU.x>uW)discard;float te=smoothstep(.35,.0,fract(uW*1.0-vU.x+0.*uT));luce=vec3(.3,.62,.95)*(.7+.6*te);col*=.1;alfa=smoothstep(.0,.15,vU.x);' }), sciaV = venti.map((P) => { const m = maglia(tubo(P, (t) => 0.012 + 0.014 * t, 90, 6), wm, { cast: false, riceve: false, ordine: 60 }); m.material.depthTest = false; g.add(m); return m; });
  void resto; void uTa;
  const v = V();
  return { g, dim: [1.75, 1.5, 0.6], mira: V(0, 0.02, 0), ancore: { mare: V(0.55, -0.4, 0.95), aria: V(0, 0.12, 0.35), venti: V(0, 0.1, 0), occhio: V(0, 0.2, 0), nuvole: V(0, 0.1, 0) }, pezzi: { mare: [mare], aria: [caldo.m], venti: sciaV, occhio: [nubi[nG - 1]], nuvole: nubi },
    passo(x, t) {
      const ev = x('mare', 'evapora'), sal = x('aria', 'solleva'), gi = x('venti', 'scorre'), fm = x.fatto('nuvole', 'forma') ? x('nuvole', 'forma') : 1, ap = x.vede('mare') || x.vede('aria') ? 1 : 0;
      uF.value = s01(fm); for (const m of facce) m.visible = ap > 0; uR.value = t * 0.32 - 2.2 * (1 - s01(fm)); uTa.value = ap * 0.92; uW.value = gi; for (const m of sciaV) m.visible = gi > 0.001;
      ar.m.visible = ap > 0; ar.poni((i, o) => { const [a, b, c, d] = F[i]; if (sal > 0 || x.fatto('aria', 'solleva')) { const s = resto(a + t * 0.075), lim = sal; if (s > 0.45 + 0.55 * lim) return; via(s, b * TAU, c, v); } else { // evapora: si staccano dal mare e salgono appena
        const an = Math.PI / 2 + (b * 2 - 1) * 1.1, r = 0.4 + 1.35 * Math.sqrt(a), q = resto(d + t * 0.22), su = c01((ev * 1.5 - 0.5 * c) / 0.6); if (!(ev > 0) || i % 2) return; v.set(r * Math.cos(an), -0.48 + 0.5 * q * su, r * Math.sin(an)); v.x += 0.02 * Math.sin(t * 2 + i); } const inS = Math.abs(Math.atan2(v.x, v.z)); if (inS > 1.0 && v.y > -0.3) return; o.position.copy(v); o.scale.setScalar(0.016 + 0.012 * d); });
      caldo.m.visible = sal > 0; caldo.poni((i, o) => { const [a, b, c, d] = FC[i], q = resto(a + t * 0.24), an = Math.PI / 2 + (b * 2 - 1) * 1.15 - q * 1.6, r = 0.36 + 0.09 * c + 0.12 * q * q; if (q > sal * 1.02) return; o.position.set(r * Math.cos(an), lerp(-0.42, 0.62, q), r * Math.sin(an)); o.scale.setScalar(0.024 * (0.7 + 0.5 * d) * s01((1 - q) * 8)); });
      const k = esce(sal); fu.metti((i) => { const an = Math.PI / 2 + (i - 1.5) * 0.48, r = 0.5; return [V(r * Math.cos(an), -0.3, r * Math.sin(an) + 0.05), V(r * Math.cos(an), -0.3 + 0.85 * k, r * Math.sin(an) + 0.05), k]; });
      const e = esce(ev); fo.metti((i) => { const an = Math.PI / 2 + (i - 1.5) * 0.5, r = 1.25; return [V(r * Math.cos(an), -0.45, r * Math.sin(an)), V(r * Math.cos(an), -0.45 + 0.5 * e, r * Math.sin(an)), e]; });
    } };
}
