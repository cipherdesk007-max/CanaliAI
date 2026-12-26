// "Scienza spiegata": superfici organiche morbide (labbra, pelle, occhio, foglia, capello). Forme e colori calcolati in codice.
import { THREE, V, maglia, istanze, superficie, tubo, rumore, palla, asta, ombraTagliata, alone } from './scienza-mat.js';
import { clamp01, lerp, ease, smoothstep, seg } from './math.js';
const G = THREE.Group, num = (x, d) => (typeof x === 'number' && isFinite(x) ? x : d);
export const catmull = (P, t) => { const n = P.length - 1, x = Math.max(0, Math.min(n - 1e-6, t * n)), i = Math.floor(x), f = x - i, a = P[Math.max(0, i - 1)], b = P[i], c = P[i + 1], d = P[Math.min(n, i + 2)]; return b.map((_, j) => 0.5 * (2 * b[j] + (c[j] - a[j]) * f + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * f * f + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * f * f * f)); };

// ---- labbra: profilo (x avanti, y su, quanto e' labbro) portato lungo la bocca, che arretra e si assottiglia verso gli angoli
const PROFILO = [[-0.62, 2.5, 0], [-0.52, 1.95, 0], [-0.4, 1.5, 0], [-0.24, 1.14, 0], [-0.03, 0.95, 0.5], [0.22, 0.74, 1], [0.36, 0.47, 1], [0.3, 0.2, 1], [0.02, 0.045, 1], [-0.34, 0.0, 1], [-0.02, -0.045, 1], [0.27, -0.2, 1], [0.35, -0.5, 1], [0.2, -0.82, 1], [-0.06, -1.02, 0.5], [-0.3, -1.22, 0], [-0.38, -1.52, 0], [-0.26, -1.95, 0], [-0.22, -2.4, 0], [-0.36, -2.9, 0]];
function bocca(K, tinta, pelle, seme) {
  const nu = 120, nv = 150, fn = (u, v, p) => { // u = lungo la bocca, v = lungo il profilo
    const z = (u * 2 - 1) * 1.75, q = catmull(PROFILO, 1 - v), c = Math.abs(z) / 1.42, pin = c < 1 ? Math.pow(1 - c * c, 0.62) : 0, dentro = Math.abs(q[1]) < 1.02 ? 1 : 0, giu = lerp(1, pin, dentro ? 1 : Math.exp(-(Math.abs(q[1]) - 1.02) * 1.4)), arco = 0.055 * Math.exp(-(((Math.abs(z) - 0.27) / 0.16) ** 2)) - 0.075 * Math.exp(-((z / 0.12) ** 2));
    let x = q[0], y = q[1]; const vicino = Math.exp(-Math.abs(y) * 0.5); if (Math.abs(y) < 1.02) { x = lerp(-0.27, x, giu); y *= lerp(0.12, 1, giu); } else y = Math.sign(y) * (Math.abs(y) - 1.02 + 1.02 * lerp(0.12, 1, giu)); if (y > 0) y += arco * Math.exp(-(((q[1] - 0.95) / 0.35) ** 2)) * 1.6;
    x -= 0.36 * z * z + 0.02 * z * z * z * z; x += 0.018 * rumore(z * 3 + seme, y * 3, seme) * vicino; p.set(x, y, z);
  };
  const g = superficie(fn, nu, nv, (u, v) => { const z = (u * 2 - 1) * 1.75, w = catmull(PROFILO, 1 - v)[2]; return clamp01(w) * (Math.abs(z) < 1.42 ? 1 : 0); });
  const m = K.M({ aux: true, lati: 2, r: 0.42, lacca: 0.45, laccaR: 0.24, laccaN: 0.8, sss: '#ff7a60', sssK: 0.8, u: { uTinta: { value: new THREE.Color(tinta) }, uPelle: { value: new THREE.Color(pelle) } }, glsl: `
float zz=vU.x*2.-1.,lab=smoothstep(.3,.72,vA+.16*(vn(vec3(vP.zy*13.,1.))-.5));
float w=vP.z*8.+3.4*fbm(vec3(vP.z*2.6,vP.y*.9,3.))+sin(vP.y*2.+vP.z*4.)*.4;
float f1=abs(fract(w)-.5)*2.,f2=abs(fract(w*2.37+.8*vn(vP*3.)+.3)-.5)*2.;float mo=vn(vec3(vP.z*9.,vP.y*2.,7.));
float solchi=1.-.55*exp(-f1*f1*34.)*(.35+.9*mo)-.32*exp(-f2*f2*26.)*(1.-.6*mo)-.10*vn(vec3(vP.z*34.,vP.y*8.,1.));
vec3 P2=uPelle*(.92+.16*fbm(vP*7.));vec3 L2=uTinta*(.62+.48*solchi)*mix(.72,1.08,smoothstep(.0,.32,abs(vP.y)))*(.9+.22*fbm(vP*3.));
col=mix(P2,L2,lab);vec3 po=vor(vP.zy*34.);alt=mix((po.y-po.x)*.0016+vn(vP*70.)*.0006,solchi*.026+.0012*vn(vP*48.)+.02*fbm(vP*4.),lab);rug=mix(.62,.34+.1*mo,lab);`, fine: 'outgoingLight*=smoothstep(2.0,.95,vP.y)*smoothstep(-2.35,-1.15,vP.y)*smoothstep(-1.45,-.62,vP.x)*smoothstep(1.72,1.3,abs(vP.z));' });
  return maglia(g, m);
}
// ---- pelle a strati
function pelle(p, K) {
  const g = new G(), W = 1.75, H = 1.35, Z = 1.0, alto = (x, z) => H * 0.72 + 0.05 * rumore(x * 1.6, z * 1.6, 2) + 0.025 * rumore(x * 5, z * 5, 4), geo = new THREE.BoxGeometry(W * 2, H * 2, Z * 2, 110, 60, 60), q = geo.attributes.position, v = V();
  for (let i = 0; i < q.count; i++) { v.fromBufferAttribute(q, i); const t = (v.y + H) / (2 * H); v.y = -H + t * (alto(v.x, v.z) + H); q.setXYZ(i, v.x, v.y, v.z); } geo.computeVertexNormals();
  const tono = new THREE.Color(p.colore || '#d9a07c'), fx = { uMel: { value: 0 }, uRos: { value: 0 }, uGon: { value: 0 }, uFl: { value: 0 }, uFk: { value: 0 } }; // cambiano solo coi processi (scienza-processi.js)
  g.add(maglia(geo, K.M({ r: 0.55, sss: '#ff6a4a', sssK: 0.55, lacca: 0.25, laccaR: 0.35, u: { uC: { value: tono }, uMel: fx.uMel, uRos: fx.uRos }, glsl: `
float top=smoothstep(.55,.8,vO.y),prof=.972+.05*fbm(vec3(vP.xz*1.2,2.))-vP.y,x=abs(vO.z)>.5?vP.x:vP.z;vec2 q=vec2(x+(abs(vO.z)>.5?0.:9.),vP.y);
float o1=.13+.05*sin(q.x*7.)*vn(vec3(q.x*2.,1.,1.))+.05*vn(vec3(q.x*6.,3.,1.)),o2=1.02+.1*fbm(vec3(q.x*2.,1.,4.));
vec3 ep=mix(uC*1.02,vec3(.62,.24,.2),smoothstep(.35,1.,prof/o1));ep*=.9+.2*vn(vec3(q*vec2(12.,70.),1.));
float fi=fbm(vec3(q.x*3.+2.*fbm(vec3(q*2.,1.)),q.y*15.+4.*fbm(vec3(q*1.6,6.)),2.));vec3 de=mix(vec3(.63,.2,.19),vec3(.9,.5,.43),smoothstep(.28,.62,fi));
vec3 c=vor(q*4.6);float bo=smoothstep(0.,.32,c.y-c.x);vec3 ad=mix(vec3(.72,.38,.14),vec3(.98,.78,.4),bo)*(.88+.2*c.z);
float s1=smoothstep(o1-.012,o1+.012,prof),s2=smoothstep(o2-.03,o2+.03,prof);vec3 lato=mix(mix(ep,de,s1),ad,s2);
float al=mix(mix(.004*vn(vec3(q*vec2(14.,60.),1.)),.022*fi,s1),.085*bo*(1.-.5*c.x),s2);
vec3 pl=vor(vP.xz*9.);float sol=smoothstep(0.,.16,pl.y-pl.x);vec3 ps=uC*(.8+.24*sol)*(.92+.18*fbm(vec3(vP.xz*2.,8.)));ps=mix(ps,ps*vec3(.50,.36,.27),uMel);ps=mix(ps,ps*vec3(1.12,.52,.46),uRos);lato=mix(lato,lato*vec3(.72,.58,.5),uMel*(1.-s1));lato=mix(lato,lato*vec3(1.15,.62,.58),uRos*(1.-s1)*.8);
col=mix(lato,ps,top);alt=mix(al,.014*sol+.004*vn(vec3(vP.xz*40.,1.)),top);rug=mix(.42,.6,top);` })));
  // peli con il loro bulbo in rilievo sul taglio, ghiandola e vasi
  const peloM = K.M({ c: '#7d5338', r: 0.38, sss: '#c98a5e', sssK: 0.3 }), guaina = K.M({ c: '#e08f78', r: 0.4, lacca: 0.6, sss: '#ff5a3a' }), P0 = [[-1.02, 0.94], [0.42, 1.0], [1.3, -0.1], [-0.35, -0.2], [0.75, 0.25], [-1.35, -0.45]];
  P0.forEach(([x, z], i) => { const y = alto(x, z), l = 0.75 + 0.35 * K.rnd(), pie = 0.35 + 0.25 * K.rnd(), davanti = z > 0.9, a = V(x - 0.18, y - 0.95, z), b = V(x, y, z); if (davanti) g.add(maglia(tubo([a, a.clone().lerp(b, 0.5), b], (t) => 0.045 + 0.05 * Math.exp(-(((t - 0.06) / 0.1) ** 2)), 40, 14), guaina)); g.add(maglia(tubo([davanti ? V(a.x, a.y + 0.05, z + 0.055) : b.clone().add(V(-0.02, -0.1, 0)), b.clone().add(V(0.0, 0.02, davanti ? 0.03 : 0)), V(x + pie * 0.35, y + l * 0.6, z + 0.04), V(x + pie, y + l, z + 0.1)], (t) => 0.026 * (1 - t * 0.75), 40, 8), peloM)); });
  const vaso = (c, dy, dz) => maglia(tubo([V(-W, -0.42 + dy, Z), V(-1.0, -0.3 + dy, Z + dz), V(-0.3, -0.5 + dy, Z + dz), V(0.5, -0.33 + dy, Z + dz), V(1.1, -0.48 + dy, Z + dz), V(W, -0.36 + dy, Z)], 0.052, 90, 14), K.M({ c, r: 0.3, lacca: 0.8, sss: c, u: { uGon: fx.uGon, uFl: fx.uFl, uFk: fx.uFk }, vert: 'transformed+=normal*uGon;', glsl: 'float fg=fract(vU.x*9.-uFl);float g=smoothstep(0.,.25,fg)*smoothstep(.75,.45,fg);col=mix(col,mix(col*.45,col*1.5+vec3(.12),g),uFk);' })); g.add(vaso('#c2262a', 0, 0.02), vaso('#3d5fb0', -0.15, 0.015));
  for (const x of [-0.45, 0.95]) g.add(maglia(tubo([V(x, -0.12, Z), V(x + 0.05, 0.1, Z + 0.02), V(x - 0.02, 0.45, Z), V(x + 0.04, alto(x, Z) - 0.12, Z), V(x + 0.03, alto(x, Z), Z)], 0.026, 40, 10), guaina), maglia(tubo(Array.from({ length: 26 }, (_, i) => V(x + 0.12 * Math.sin(i * 1.9), -0.18 - 0.1 * Math.cos(i * 1.3), Z + 0.04 * Math.sin(i * 2.7))), 0.035, 160, 8), guaina));
  return { g, fx, dim: [2.0, 1.65, 1], mira: V(0, 0.1, 0), suolo: -H, vista: { az: [-0.5, -0.24], el: [0.42, 0.26], zoom: [1.06, 0.98] }, fuoco: V(0.35, 0.35, Z), ancore: { epidermide: V(1.25, alto(1.25, Z) - 0.06, Z), derma: V(0.1, 0.28, Z), ipoderma: V(0.2, -1.0, Z), grasso: V(-0.9, -0.95, Z), pelo: V(P0[1][0] + 0.12, alto(0.42, 1) + 0.38, 1.05), bulbo: V(0.26, 0.1, 1.08), ghiandola: V(-0.45, -0.2, 1.05), vaso: V(0.5, -0.36, 1.05), superficie: V(-0.3, alto(-0.3, 0.5), 0.5) } };
}
// ---- occhio: intero, poi il piano di taglio scorre fino al centro e mostra le parti interne vere (la faccia tagliata e' una sezione calcolata)
const ZOCC = `
float cornea(vec3 p){return length(p-vec3(.62,0.,0.))-.98;}
float bulbo(vec3 p){return min(length(p)-1.5,cornea(p));}`;
function occhio(p, K) {
  const g = new G(), uPu = { value: 0.36 }, uQ = { value: 9 }, iride = new THREE.Color(p.colore || '#3f7fa6'), R = 1.5, raggio = (d) => { const xx = 0.62 * d.x, disc = xx * xx - 0.62 * 0.62 + 0.98 * 0.98; return Math.max(R, xx + Math.sqrt(Math.max(0, disc))); };
  const est = new THREE.SphereGeometry(1, 144, 96); est.rotateZ(-Math.PI / 2); { const q = est.attributes.position, v = V(); for (let i = 0; i < q.count; i++) { v.fromBufferAttribute(q, i).normalize(); v.multiplyScalar(raggio(v)); q.setXYZ(i, v.x, v.y, v.z); } est.computeVertexNormals(); }
  const sclera = maglia(est, K.M({ taglio: 'z', r: 0.22, lacca: 1, laccaR: 0.05, laccaN: 0.12, sss: '#ff8a70', sssK: 0.35, u: { uI: { value: iride }, uPu }, funz: ZOCC, glsl: `
float a=atan(vP.y,vP.z),d=length(vP.yz),fr=step(0.,vP.x);
float ve=pow(1.-abs(2.*vn(vec3(a*5.,vP.x*3.,1.)+1.6*fbm(vP*2.4))-1.),14.)+.7*pow(1.-abs(2.*fbm(vP*5.+3.)-1.),18.);float van=smoothstep(.75,1.35,mix(9.,d,fr));
col=mix(vec3(.93,.9,.86),vec3(.75,.12,.1),clamp(ve*.75,0.,.8)*van);col=mix(col,vec3(.86,.62,.55),smoothstep(.1,-1.2,vP.x)*.45);
if(fr>.5&&d<.78){float r=d/.72,f=fbm(vec3(cos(a)*7.,sin(a)*7.,r*1.6)),fi=.5+.5*sin(a*90.+f*16.),f2=vn(vec3(a*22.,r*3.,2.));
 vec3 ir=mix(uI*.42,uI*1.75,smoothstep(.2,.8,f*.6+.35*fi*f2+.12));ir=mix(ir,vec3(.75,.5,.2),.55*smoothstep(.62,.36,r)*(.5+f));ir*=smoothstep(1.03,.84,r)*mix(.55,1.1,smoothstep(.36,.6,r));
 float pu=smoothstep(uPu,uPu+.025,r);col=mix(vec3(.004),ir,pu);col=mix(col,vec3(.9,.87,.83),smoothstep(.98,1.09,r));rug=.35;alt=.0;}
else alt=ve*.006*van;` })); sclera.customDepthMaterial = ombraTagliata(K.u, 'z'); g.add(sclera);
  // interno (guscio) e faccia del taglio
  const faccia = maglia(new THREE.PlaneGeometry(3.6, 3.2, 1, 1), K.M({ r: 0.35, lacca: 0.6, laccaR: 0.2, lati: 2, u: { uI: { value: iride }, uQ }, funz: ZOCC, glsl: `
vec3 q=vec3(vP.xy,uQ);float b=bulbo(q);float ne=length(q-vec3(-1.95,-.18,0.));vec2 nv=vec2(q.x+1.5,q.y+.18);bool nervo=q.x<-1.3&&abs(nv.y)<.2&&length(q.z)<.2;if(b>0.&&!nervo)discard;
float s=-length(q)+1.5,co=smoothstep(.0,.02,-(length(q)-1.5)+0.);float av=q.x;
vec3 vit=mix(vec3(.30,.14,.12),vec3(.10,.075,.10),smoothstep(-1.4,.7,q.x));vit*=.8+.35*fbm(q*2.2);col=vit;alt=0.;
if(q.x<.98){float t=s;if(t<.10){col=vec3(.9,.86,.8)*(.85+.2*vn(q*20.));alt=.02;}else if(t<.17&&q.x<.86){col=vec3(.42,.07,.06)*(.7+.6*vn(q*24.));alt=.01;}else if(t<.235&&q.x<.62){col=vec3(.93,.55,.33)*(.86+.25*vn(q*vec3(40.,40.,1.)));alt=.016;}}
if(q.x>.86){float c=-cornea(q);if(c<.085){col=vec3(.55,.68,.78);alt=.02;}else if(length(q)>1.41||q.x>1.12){col=mix(vec3(.05,.1,.14),vec3(.1,.17,.22),vn(q*3.));}}
float ir=abs(q.x-(1.07+.05*abs(q.y)));if(ir<.045&&abs(q.y)>.27&&abs(q.y)<.82){col=uI*(.8+.8*vn(q*vec3(8.,40.,1.)));alt=.03;}
vec2 cp=vec2(q.x-.93,abs(q.y)-.9);if(length(cp*vec2(.9,1.))<.17&&s>.09){col=vec3(.66,.24,.2)*(.7+.6*vn(q*vec3(12.,50.,1.)));alt=.03;}
if(nervo){float w=abs(nv.y);col=mix(vec3(.97,.84,.52),vec3(.82,.45,.3),smoothstep(.1,.2,w))*(.8+.3*vn(vec3(q.x*5.,q.y*70.,1.)));alt=.02*vn(vec3(q.x*3.,q.y*50.,2.));}
rug=.32;` }), { cast: false }); g.add(faccia);
  const lente = maglia(new THREE.SphereGeometry(1, 64, 40), K.M({ c: '#bfe3ff', r: 0.06, vetro: 0.3, lacca: 1, laccaR: 0.03, rifra: 0.9, glsl: 'luce=vec3(.05,.1,.14)*(.5+.5*smoothstep(.0,1.,length(vP.xy)));' }), { cast: false, ordine: 3 }); lente.scale.set(0.27, 0.56, 0.46); lente.position.set(0.76, 0, 0); g.add(lente);
  const nervo = maglia(tubo([V(-1.36, -0.18, 0), V(-1.8, -0.2, 0), V(-2.3, -0.34, 0)], 0.215, 30, 24), K.M({ taglio: 'z', c: '#e3b48f', r: 0.45, sss: '#ff7a55', glsl: 'col*=.8+.3*vn(vec3(vP.x*3.,atan(vP.y+.2,vP.z)*7.,1.));alt=.012*vn(vec3(vP.x*3.,atan(vP.y+.2,vP.z)*7.,1.));' })); nervo.customDepthMaterial = ombraTagliata(K.u, 'z'); g.add(nervo);
  const raggi = p.raggi === true ? [-0.62, 0, 0.62].map((y) => { const m = maglia(new THREE.CylinderGeometry(1, 1, 1, 8), K.M({ c: '#ffd36b', r: 1, somma: true, glsl: 'luce=col*1.6;' }), { cast: false, riceve: false, ordine: 4 }); const b = m.clone(); g.add(m, b); return { y, a: m, b }; }) : [];
  const t0 = num(p.taglio?.da, 0), t1 = p.taglio === false ? 0 : num(p.taglio?.a, num(p.taglio, 1)); // 0 = intero, 1 = tagliato a meta'
  return { g, fx: { uPu }, dim: [1.95, 1.55, 1.2], mira: V(-0.15, 0, 0), vista: t1 > 0.3 ? { az: [0.62, 0.1], el: [0.14, 0.05], zoom: [1.0, 0.98] } : { az: [1.25, 0.8], el: [0.06, 0.1], zoom: [0.95, 0.78] }, fuoco: V(-1.32, 0.1, 0), lente: 0.03,
    ancore: { cornea: V(1.58, 0.12, 0), iride: V(1.1, 0.55, 0.02), pupilla: V(1.12, 0, 0), cristallino: V(0.76, -0.2, 0.3), retina: V(-1.02, 0.78, 0), 'nervo ottico': V(-1.75, -0.2, 0.05), nervo: V(-1.75, -0.2, 0.05), vitreo: V(-0.4, 0.2, 0), sclera: V(-0.4, 1.4, 0), coroide: V(-0.7, -1.16, 0) },
    anima(t, k) { const c = lerp(t0, t1, ease.inOutCubic(clamp01((k - 0.1) / 0.5))), z = c > 0.001 ? lerp(1.52, 0.0, clamp01(c)) : 9; K.u.uZ.value = z; faccia.visible = z < 1.5; faccia.position.z = z; uQ.value = z; lente.visible = z < 0.4; const L = clamp01((k - 0.5) / 0.3); raggi.forEach((r) => { asta(r.a, V(2.6, r.y, 0.05), V(lerp(2.6, 0.78, clamp01(L * 2)), r.y * lerp(1, 0.82, clamp01(L * 2)), 0.05), 0.012); const e = clamp01(L * 2 - 1); r.b.visible = e > 0; asta(r.b, V(0.78, r.y * 0.82, 0.05), V(lerp(0.78, -1.26, e), r.y * 0.82 * (1 - e), 0.05), 0.012); r.a.visible = L > 0; }); }};
}
// ---- foglia
function foglia(p, K) {
  const g = new G(), Lu = 3.9, largo = (t) => 1.16 * Math.pow(Math.sin(Math.PI * Math.pow(t, 0.78)), 0.82) * (1 - 0.15 * t), geo = superficie((u, v, q) => { const x = u * 2 - 1, w = largo(v) * (1 + 0.03 * Math.sin(v * 46) * Math.abs(x)), a = Math.abs(x); q.set(x * w * (1 - 0.12 * a * a), (v - 0.48) * Lu, 0.42 * Math.pow(a, 1.35) * w - 0.62 * (v - 0.35) ** 2 + 0.05 * Math.sin(v * 13 - a * 5) * a + 0.09 * rumore(x * 1.6, v * 5, 3) * a); }, 90, 170);
  const c = new THREE.Color(p.colore || '#4f9a2e'), fx = { uLk: { value: 0 }, uLin: { value: 0 } };
  g.add(maglia(geo, K.M({ lati: 2, r: 0.42, lacca: 0.45, laccaR: 0.28, sss: '#b7ff3a', sssK: 0.95, u: { uC: { value: c }, uLk: fx.uLk, uLin: fx.uLin }, glsl: `
float x=vU.x*2.-1.,s=abs(x),t=vU.y;float n=9.5;float cv=t*n-s*1.55-.25*s*s+(x>0.?.42:0.);float ve=smoothstep(.13*(1.1-s),.0,1.-abs(fract(cv+.5)-.5)*2.);
float mid=smoothstep(.05*(1.25-t),.0,s);vec3 z=vor(vec2(x*largo_(t)*13.,t*44.));float re=smoothstep(.13,.0,z.y-z.x);vec3 z2=vor(vec2(x*largo_(t)*34.,t*116.));float r2=smoothstep(.16,0.,z2.y-z2.x);
float V1=max(mid,ve*.85);col=uC*(.7+.4*fbm(vP*2.5))*(.88+.18*z.z)*mix(1.,.8,s);col=mix(col,uC*1.5+vec3(.18,.2,.06),clamp(V1*.85+re*.28+r2*.1,0.,1.));
alt=-.02*V1-.007*re-.0025*r2+.012*vn(vP*vec3(6.,6.,1.));rug=.4+.15*vn(vP*20.);float lp=fract((t-.42*s)*5.-uLin);luce=vec3(.25,.75,1.)*uLk*(V1*1.3+re*.25)*(.12+smoothstep(.0,.3,lp)*smoothstep(.62,.36,lp));col=mix(col,vec3(.62,.5,.16),smoothstep(.975,1.,s)*.6);`, funz: 'float largo_(float t){return 1.16*pow(max(0.,sin(3.14159*pow(t,.78))),.82);}' })));
  g.add(maglia(tubo([V(0, -2.75, -0.55), V(0.02, -2.2, -0.42), V(0, -1.75, -0.2), V(0, -1.2, -0.06)], (t) => 0.06 * (1 - 0.55 * t), 40, 12), K.M({ c: '#8bb24a', r: 0.45, sss: '#c8ff50' })));
  if (p.rugiada !== false) { const d = K.M({ c: '#f2fff4', r: 0.03, vetro: 0.1, lacca: 1, laccaR: 0.02, rifra: 1.1 }), pos = geo.attributes.position, nn = geo.attributes.normal, N = 26, S0 = Array.from({ length: N }, () => { const i = Math.floor((0.12 + 0.7 * K.rnd()) * 170) * 91 + Math.floor((0.12 + 0.76 * K.rnd()) * 90), r = 0.035 + 0.11 * K.rnd() ** 3; return [i, r]; }); g.add(istanze(palla(28, 18), d, N, (i, o) => { const [k, r] = S0[i], z = nn.getZ(k) < 0 ? -1 : 1; o.position.set(pos.getX(k) + nn.getX(k) * r * 0.3 * z, pos.getY(k) + nn.getY(k) * r * 0.3 * z, pos.getZ(k) + nn.getZ(k) * r * 0.3 * z); o.lookAt(o.position.x + nn.getX(k), o.position.y + nn.getY(k), o.position.z + nn.getZ(k)); o.scale.set(r, r, r * 0.62); }, { colori: false, ordine: 2 })); }
  g.rotation.set(-0.3, 0, -0.32); const an = (x, y, z) => () => V(x, y, z).applyEuler(g.rotation);
  return { g, fx, dim: [1.75, 2.3, 0.4], mira: V(0, -0.1, 0), vista: { az: [-0.5, 0.25], el: [0.12, 0.05], zoom: [1.02, 0.9] }, fuoco: an(0.45, 0.3, 0.1), luce: { rimA: 60, rimB: 40 }, ancore: { nervatura: an(0, 0.5, 0), venatura: an(0.5, 0.9, 0.1), picciolo: an(0, -2.4, -0.45), bordo: an(1.02, 0, 0.3), superficie: an(0.45, 0.3, 0.1) } };
}
// ---- capello: cuticola a scaglie sovrapposte, taglio con corteccia e midollo
function capello(p, K) {
  const g = new G(), c = new THREE.Color(p.colore || '#6b3f22'), H = 4.6, R = 0.82, geo = new THREE.CylinderGeometry(R, R, H, 180, 260, true); geo.translate(0, 0, 0);
  { const q = geo.attributes.position, v = V(); for (let i = 0; i < q.count; i++) { v.fromBufferAttribute(q, i); const a = Math.atan2(v.z, v.x), y = v.y * 2.1 + 0.75 * rumore(Math.cos(a) * 1.7 + 5, v.y * 0.6, Math.sin(a) * 1.7) + 0.35 * rumore(Math.cos(a) * 5, v.y * 1.4, Math.sin(a) * 5), f = y - Math.floor(y), k = 1 + 0.075 * (1 - f); const r = R * k; q.setXYZ(i, Math.cos(a) * r, v.y, Math.sin(a) * r); } geo.computeVertexNormals(); }
  g.add(maglia(geo, K.M({ r: 0.38, lacca: 0.5, laccaR: 0.25, sss: '#ff9a50', sssK: 0.6, u: { uC: { value: c } }, glsl: 'float a=atan(vP.z,vP.x);float f=fbm(vec3(a*9.,vP.y*3.,1.));col=uC*(.75+.6*f);alt=.012*vn(vec3(a*40.,vP.y*3.,1.))+.006*fbm(vP*18.);rug=.34+.25*f;' })));
  const cima = maglia(new THREE.CircleGeometry(R * 1.05, 96), K.M({ r: 0.5, u: { uC: { value: c } }, glsl: `float d=length(vP.xy)/${R};vec3 z=vor(vP.xy*13.);float cut=smoothstep(.9,.93,d);col=uC*(1.1+.8*z.z)*mix(.55,1.1,smoothstep(0.,.25,z.y-z.x));alt=.03*smoothstep(0.,.3,z.y-z.x);float mi=smoothstep(.24,.17,d+.05*vn(vP*9.));col=mix(col,uC*.28,mi);alt-=.1*mi*vn(vP*14.);float an=abs(fract(d*42.)-.5)*2.;col=mix(col,uC*(1.5+.7*an),cut);alt=mix(alt,.012*an,cut);` })); cima.rotation.x = -Math.PI / 2; cima.position.y = H / 2 - 0.005; g.add(cima); g.rotation.z = -0.38; g.rotation.x = 0.55;
  const an = (x, y, z) => () => V(x, y, z).applyEuler(g.rotation); g.position.y = -0.55;
  return { g, dim: [1.5, 2.1, 0.8], mira: V(0.35, 0.1, 0), vista: { az: [-0.35, 0.3], el: [0.3, 0.2], zoom: [1, 0.86] }, fuoco: () => an(0, 0.5, R)().add(g.position), ancore: { cuticola: () => an(0.3, 0.2, R * 0.95)().add(g.position), corteccia: () => an(0.45, H / 2, 0.1)().add(g.position), midollo: () => an(0, H / 2, 0)().add(g.position) }, misure: { diametro: () => [an(-R * 1.03, H / 2 + 0.12, -R)().add(g.position), an(R * 1.03, H / 2 + 0.12, -R)().add(g.position), -1] }, anima(t) { g.rotation.y = t * 0.12; } };
}

export const ORGANICI = {
  labbra: { parole: ['labbra', 'labbro', 'bacio', 'baciare', 'baciato', 'bocca'], m: 0.05, crea(p, K) {
    const g = new G(), a = bocca(K, p.colore || '#b5303c', p.pelle || '#e6ae90', 1), una = p.coppia === false, ga = new G(); ga.add(a); g.add(ga); let gb = null;
    if (!una) { gb = new G(); const b = bocca(K, p.colore2 || p.colore || '#a8283f', p.pelle2 || p.pelle || '#c98f6c', 9); gb.add(b); gb.rotation.y = Math.PI; g.add(gb); } else ga.rotation.y = -Math.PI / 2 + 0.35;
    const punta = 0.375, G0 = num(p.distanza, 1.5); let d = G0;
    return { g, dim: una ? [1.6, 1.7, 0.6] : [1.35, 1.95, 0.8], mira: V(0, 0, 0), vista: una ? { az: [-0.2, 0.2], el: [0.02, 0.08], zoom: [1, 0.86] } : { az: [0.3, 0.06], el: [0.1, 0.02], zoom: [1.0, 0.86] }, fuoco: V(0, 0.48, 0), lente: 0.035, luce: { key: 3.0, hemi: 0.9, env: 0.75, pos: [-1.2, 5.5, 9] },
      misure: { distanza: () => [V(-d / 2, 0.47, 0), V(d / 2, 0.47, 0), 1] }, ancore: { labbro: V(-0.5, 0.6, 0.3) },
      anima(t, k, q) { if (una) return; d = q.valore !== null && q.muove ? Math.max(0.02, q.valore * G0) : q.valore !== null ? G0 : lerp(G0, 0.06, ease.inOutSine(clamp01(k))); ga.position.x = -d / 2 - punta; gb.position.x = d / 2 + punta; ga.rotation.z = 0.012 * Math.sin(t * 1.1); gb.rotation.z = 0.012 * Math.sin(t * 1.3 + 1); } }; } },
  pelle: { parole: ['pelle', 'epidermide', 'derma', 'brufoli', 'sudore', 'abbronzatura'], m: 0.004, crea: pelle },
  occhio: { parole: ['occhio', 'occhi', 'retina', 'cornea', 'pupilla', 'vista'], m: 0.024, crea: occhio },
  foglia: { parole: ['foglia', 'foglie', 'clorofilla'], m: 0.08, crea: foglia },
  capello: { parole: ['capello', 'capelli', 'cuticola', 'barba'], m: 8e-5, crea: capello },
};
