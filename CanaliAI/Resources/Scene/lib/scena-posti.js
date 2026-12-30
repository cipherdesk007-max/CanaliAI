// Il posto dove succedono le cose: un fondale con profondita', un terreno che prende l'ombra, la luce accordata. Il fondale lo disegna l'AI (scena.json -> posti); se manca lo dipinge il motore (scena-dipinti.js).
// Come sta in piedi: l'immagine si proietta dalla camera ferma del piano su un terreno vero (sotto l'orizzonte) e su una parete lontana e curva (sopra). Muovendosi, terreno e lontananza scorrono da soli in modo diverso.
// Tutto dipende solo da (scena, t). Le immagini si aprono in `apriPosti`, prima del primo fotogramma, e `chiudi` le butta. Non entra mai nei conti (userData.fondo).
import { dipingi, TIPI, ORE, MATERIE } from './scena-dipinti.js';
import { lati } from './cs-creato.js';
import { THREE, camera } from './spiega.js';
const G = Math.PI / 180, TETTO = 4e5, ALTA = 0.64; // ALTA = quanto spazio copre in altezza l'immagine, in tangenti: lo schermo ne vede 0,536
/** Altezza della camera coi posti: l'orizzonte deve cadere a circa il 40% dall'alto: la figura sta per terra e la sua cima esce nel cielo. */
export const ALTEZZE = { davanti: 2.2, tre_quarti: 5, fianco: 3.4, dietro: 3.4, alto: 13, basso: 0.9 };
const SENZA_TERRA = ['sottacqua', 'cielo', 'spazio', 'dentro'];

// ---------------------------------------------------------------- controllo dei dati
const E400 = /^data:image\/(jpeg|png);base64,/;
/** [] = va bene. Le stesse regole di Posto.guasti in Swift. La forma (tipi, limiti, campi in piu') la guarda gia' lo schema. */
export function guastiPosti(sc) {
  const E = [], no = (d, m) => E.push({ livello: 'blocca', codice: 'posto_non_valido', dove: String(d).slice(0, 60), messaggio: m }), P = sc?.posti, A = Array.isArray(sc?.atti) ? sc.atti : [], usati = new Set(A.map((a) => a?.posto).filter((x) => x !== undefined));
  if (P === undefined || P === null) { for (const n of usati) no(n, 'posto che non esiste'); return E; } if (typeof P !== 'object' || Array.isArray(P)) { no('posti', 'non e\' un elenco'); return E; }
  const N = Object.entries(P); if (!N.length || N.length > 3) no('posti', 'da 1 a 3 posti'); for (const n of usati) if (!Object.hasOwn(P, n)) no(n, 'posto che non esiste');
  for (const [n, p] of N) try {
    if (!/^P[1-3]$/.test(n)) no(n, 'nome non valido'); if (!usati.has(n)) no(n, 'posto mai usato'); if (!TIPI.includes(p.tipo) || !ORE.includes(p.ora) || !MATERIE.includes(p.materia)) no(n, 'tipo, ora o materia non validi');
    if (['alto', 'orizzonte', 'terra'].some((k) => !/^#[0-9a-f]{6}$/.test(p.colori?.[k]))) no(n, 'colori non validi'); const l = p.luce || {}; if (!(l.az >= -180 && l.az <= 180 && l.el >= 0 && l.el <= 80 && l.forza >= 0.4 && l.forza <= 1.6) || !/^#[0-9a-f]{6}$/.test(l.colore)) no(n, 'luce non valida');
    if (p.immagine !== undefined) { const a = ok(p.immagine, 'data:image/jpeg'); if (!a) { no(n, 'immagine non valida'); continue; } if (p.generata !== true || !p.inglese || !(p.orizzonte >= 0.15 && p.orizzonte <= 0.75)) no(n, 'immagine senza provenienza o orizzonte'); if (p.profondita !== undefined) { const b = ok(p.profondita, 'data:image/png'); if (!b || Math.abs(b[0] / b[1] / (a[0] / a[1]) - 1) > 0.04) no(n, 'profondita\' non valida'); } } else if (p.profondita !== undefined) no(n, 'profondita\' senza immagine');
  } catch { no(n, 'dati storti'); }
  return E;
}
const ok = (u, tipo) => { if (typeof u !== 'string' || u.length > TETTO || !E400.test(u) || !u.startsWith(tipo)) return null; const l = lati(u); return l && l[0] >= 64 && l[1] >= 64 && l[0] * l[1] <= 5e6 && Math.abs(l[0] / l[1] - 2 / 3) < 0.03 ? l : null; };

/** Il posto di un atto. Chi non ce l'ha prende quello dell'atto prima, o il primo; un progetto vecchio una stanza coi suoi colori. */
export function postoDi(sc, ia, m) {
  if (sc.posti) { for (let i = ia; i >= 0; i--) if (sc.atti[i].posto) return { nome: sc.atti[i].posto, ...sc.posti[sc.atti[i].posto] }; const n = sc.atti.find((a) => a.posto)?.posto ?? Object.keys(sc.posti)[0]; return { nome: n, ...sc.posti[n] }; }
  const mix = (a, b, k) => '#' + new THREE.Color(a).lerp(new THREE.Color(b), k).getHexString(); return { nome: 'S' + m.a, tipo: 'stanza', ora: 'giorno', materia: 'legno', colori: { alto: m.b, orizzonte: mix(m.f, '#ffffff', 0.12), terra: mix(m.a, '#a8683a', 0.45) }, luce: { az: 55, el: 38, colore: '#fff0d8', forza: 1 } };
}

/** Chi si e' immerso si vede sott'acqua, coi colori del suo stesso mare. */
export const sottAcqua = (p) => ({ nome: p.nome + ' sotto', tipo: 'sottacqua', ora: p.ora, materia: 'sabbia', colori: p.colori, luce: p.luce });

// ---------------------------------------------------------------- disegno
const VERT = 'varying vec3 r;varying vec2 q;void main(){q=position.xy;vec4 v=inverse(projectionMatrix)*vec4(position.xy,1.,1.);r=transpose(mat3(viewMatrix))*(v.xyz/v.w);gl_Position=vec4(position.xy,1.,1.);}';
const FRAG = `precision highp float;varying vec3 r;varying vec2 q;uniform sampler2D uF,uD,uRu;uniform vec3 uC0,uM,uTe,uAl,uOz,uLc,uLw;uniform vec4 uB;/* destra e avanti della camera ferma */uniform float uS,uOr,uAsp,uY,uR,uT,uNi,uSf,uK,uQd,uHD,uTr,uAc,uVi,uDx,uLu,uBu;uniform vec3 uNe;uniform int uMt;
float n2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return texture2D(uRu,(i+f+.5)/128.).r;}/* una sola lettura al posto di quattro conti */
float dep(vec2 v){return uHD<.5?0.:uQd>.5?texture2D(uF,v).a:texture2D(uD,v).r;}
/* fuori dai lati l'immagine torna indietro come in uno specchio */vec2 sp(vec2 v){v=abs(mod(v+1.,2.)-1.);return v;}
vec2 dove(vec3 X){vec3 p=X-uC0;float z=max(.05,dot(p.xz,uB.zw));return vec2(.5+uDx+dot(p.xz,uB.xy)/z/(uS*uAsp),1.-uOr+p.y/z/uS);}
vec3 lin(vec3 c){return c*(c*(c*.305306+.682171)+.012523);}
vec3 tex(vec2 v,float l){vec2 e=vec2(exp2(l)*.62)/vec2(832.,1248.);if(l<1.)return lin(textureLod(uF,sp(v),l).rgb);vec3 c=textureLod(uF,sp(v+e*vec2(.4,.9)),l).rgb+textureLod(uF,sp(v-e*vec2(.4,.9)),l).rgb;return lin(c*.5);}
void main(){vec3 d=normalize(r),C=cameraPosition;float tg=uTr>.5&&d.y<-1e-4?(uY-C.y)/d.y:1e9;
/* la parete curva attorno alla figura */vec2 o=C.xz-uM.xz;float a=dot(d.xz,d.xz),b=dot(o,d.xz),c0=dot(o,o),R=uR,t=(-b+sqrt(max(b*b-a*(c0-R*R),0.)))/max(a,1e-5);vec2 v=dove(C+d*t);
if(uHD>.5&&tg>t){for(int i=0;i<2;i++){float k=dep(sp(v));R=uR*mix(1.35,.62,smoothstep(.0,.45,k));t=(-b+sqrt(max(b*b-a*(c0-R*R),0.)))/max(a,1e-5);v=dove(C+d*t);}}
bool su=tg<t;vec3 X=C+d*min(t,tg);if(su)v=dove(X);float fuori=max(0.,-v.y),dz=length(X-C),alto=smoothstep(.02,.30,v.y-1.+uOr);
v.x+=alto*uT*.0035*uVi;/* le nuvole camminano piano */
float gr=0.;if(su&&uAc>.5){vec2 s=X.xz*vec2(1.1,1.9);float o1=n2(s+vec2(uT*.35,uT*.55)),o2=n2(s*2.3-vec2(uT*.5,uT*.2));v+=vec2(o1-.5,o2-.5)*mix(.011,.020,uQd)/(1.+dz*.04);gr=smoothstep(.62,.95,o1*.6+o2*.5);}
if(su&&v.y<.04)v.y=mix(v.y,.04+.25*abs(v.y-.04),1.);
float l=uSf+(su?-.4:.0)+fuori*3.;vec3 c=tex(v,max(0.,l));c=mix(c,uTe*(.30+.5*uLu),clamp(fuori*.55,0.,.85));
if(su){float vic=smoothstep(14.,3.,dz);vec2 s=X.xz;if(uAc<.5){if(vic>.01){float g=n2(s*3.1)*.6+n2(s*12.3)*.4;c*=1.+(g-.5)*.45*uK*vic;/* la materia da vicino, in misura vera: increspature di sabbia, fili d'erba, sassi e crepe */float w=n2(s*.8)*2.4;if(uMt==0){float r=sin(s.y*7.5+s.x*1.6+w*2.6+n2(s*2.3)*1.6);c*=1.+(.16*r+.10*smoothstep(.55,1.,r))*vic*(.45+.55*n2(s*.45+3.));}else if(uMt==1){float b=n2(vec2(s.x*34.+w*3.,s.y*7.))*.6+n2(vec2(s.x*17.-w,s.y*4.))*.4;c*=1.+(b-.48)*1.25*vic;}else if(uMt==2){float k=abs(n2(s*1.7+w*.3)-.5)*2.,p=n2(s*5.2);c*=(1.-.24*vic*smoothstep(.14,.0,k))*(1.+.55*vic*(smoothstep(.62,.80,p)*.6-smoothstep(.66,.60,p)*smoothstep(.52,.62,p)*.35));}else if(uMt==3)c*=1.+.10*vic*sin(s.y*3.+w*4.);}/* ombre di nuvole che passano */c*=1.-.20*uVi*smoothstep(.50,.72,n2(s*.10+vec2(uT*.11,uT*.05)));}else c+=uLc*gr*.10*vic;}
else if(v.y>1.02)c=mix(c,uAl,clamp((v.y-1.02)*2.2,0.,.9));
{float L=dot(c,vec3(.25,.6,.15));c*=mix(.80,1.10,smoothstep(.04,.50,L));/* i disegni dell'AI escono un poco spenti */if(uQd<.5)c=max(vec3(0.),mix(vec3(dot(c,vec3(.25,.6,.15))),c,1.22));}c=mix(c,c*uNe,uNi);/* vicinissimo e spaccati: il posto si abbassa e lascia parlare il dentro */
/* la frase dice "di notte": lo stesso posto con la luce della luna, blu e mai nero, e le stelle dove c'e' il cielo */if(uBu>.5){float L=dot(c,vec3(.25,.6,.15));c=mix(vec3(L),c,.35)*vec3(.085,.15,.36)+vec3(.008,.018,.065);if(!su&&uVi>.5){vec2 g=v*vec2(60.,90.),i=floor(g),f=fract(g)-.5;float a=n2(i*1.7+.5),b=n2(i*2.9+7.);f-=vec2(a-.5,b-.5)*.6;c+=vec3(.85,.92,1.)*smoothstep(.24,.04,length(f))*step(.78,b)*smoothstep(1.-uOr+.03,1.-uOr+.16,v.y)*(.6+.4*sin(uT*2.+a*40.));}}
/* la fascia dove si legge: un cielo bianco si smorza appena */float y=q.y,f=smoothstep(.30,.56,y)*smoothstep(1.05,.70,y);float L=dot(c,vec3(.25,.6,.15));c*=1.-.34*f*smoothstep(.30,.80,L);
/* si scioglie in anticipo la curva finale (Neutral), se no i colori del fondale uscirebbero piu' scuri e carichi di come sono */{float m=min(c.r,min(c.g,c.b));c=min(c,vec3(1.));float p=max(c.r,max(c.g,c.b));if(p>.76){float w=min(p,.925);c*=(.0576/(1.-w)+.52)/p;}c+=m<.04?sqrt(max(m,0.)*.16)-m:.04;}
gl_FragColor=vec4(c,1.);}`;
/** Pulviscolo, neve, plancton: granelli minuscoli e sfocati fra la camera e la figura. Danno aria al posto. */
const POLV_V = 'attribute vec4 s;uniform vec3 uM,uV;uniform float uT,uD,uG,uPx;varying float a;void main(){vec3 p=fract(s.xyz+uV*uT*(.6+.8*s.w)+.03*sin(uT*.7+s.wxy*40.))-.5;p=uM+p*vec3(1.5,1.3,1.8)*uD;vec4 v=viewMatrix*vec4(p,1.);float z=-v.z;gl_Position=projectionMatrix*v;float f=abs(z-uD)/uD;gl_PointSize=clamp(uPx*uG*(.35+s.w)*(1.+5.*f*f)/max(z,.2)*uD,1.,uPx*.045);a=(.20+.8*fract(s.w*7.))*smoothstep(.12,.45,z/uD)/(1.+9.*f*f)*(.6+.4*sin(uT*1.3+s.x*60.));}';
const POLV_F = 'precision highp float;uniform vec3 uCo;uniform float uO;varying float a;void main(){float r=length(gl_PointCoord-.5)*2.;gl_FragColor=vec4(uCo,uO*a*smoothstep(1.,.15,r));}';

export function preparaPosti(E) {
  const { scene, renderer } = E, vuota = new THREE.DataTexture(new Uint8Array(4), 1, 1); vuota.needsUpdate = true; const rumore = new THREE.DataTexture(Uint8Array.from({ length: 128 * 128 * 4 }, (_, i) => { const x = Math.sin(((i >> 2) + 1) * 12.9898) * 43758.5453; return (x - Math.floor(x)) * 256; }), 128, 128); rumore.wrapS = rumore.wrapT = THREE.RepeatWrapping; rumore.minFilter = rumore.magFilter = THREE.LinearFilter; rumore.needsUpdate = true; const V = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z), C = (x) => new THREE.Color(x);
  const u = Object.fromEntries(Object.entries({ uF: vuota, uD: vuota, uRu: rumore, uC0: V(), uM: V(), uTe: C('#888'), uAl: C('#888'), uOz: C('#888'), uLc: C('#fff'), uLw: V(), uNe: C('#fff'), uB: new THREE.Vector4(1, 0, 0, -1), uS: ALTA, uOr: 0.42, uAsp: 2 / 3, uY: 0, uR: 10, uT: 0, uNi: 0, uSf: 0, uK: 1, uQd: 0, uHD: 0, uTr: 1, uAc: 0, uVi: 1, uDx: 0, uLu: 1, uBu: 0, uMt: -1 }).map(([k, value]) => [k, { value }]));
  const quadro = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({ uniforms: u, vertexShader: VERT, fragmentShader: FRAG, depthWrite: false })); quadro.frustumCulled = false; quadro.renderOrder = 1000; /* ultimo dei pieni: dietro alle figure non si calcola niente */ quadro.userData.fondo = 1;
  // il terreno vero: si vede solo l'ombra che riceve, e sfuma prima del bordo della zona d'ombra
  const uO = { uCe: { value: V() }, uRa: { value: 5 } }, om = new THREE.ShadowMaterial({ opacity: 0.5, depthWrite: false }); om.onBeforeCompile = (s) => { Object.assign(s.uniforms, uO); s.vertexShader = s.vertexShader.replace('void main() {', 'varying vec3 vWw;void main(){vWw=(modelMatrix*vec4(position,1.)).xyz;'); s.fragmentShader = s.fragmentShader.replace('void main() {', 'varying vec3 vWw;uniform vec3 uCe;uniform float uRa;void main(){if(length(vWw.xz-uCe.xz)>uRa)discard;').replace('#include <tonemapping_fragment>', 'gl_FragColor.a*=smoothstep(1.,.45,length(vWw.xz-uCe.xz)/uRa);\n#include <tonemapping_fragment>'); };
  const terra = new THREE.Mesh(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2), om); terra.receiveShadow = true; terra.userData.fondo = 1; terra.renderOrder = -800;
  const n = 70, gp = new THREE.BufferGeometry(), S = new Float32Array(n * 4); for (let i = 0; i < n * 4; i++) { const x = Math.sin((i + 1) * 127.1) * 43758.5453; S[i] = x - Math.floor(x); } gp.setAttribute('position', new THREE.BufferAttribute(new Float32Array(n * 3), 3)); gp.setAttribute('s', new THREE.BufferAttribute(S, 4));
  const uP = Object.fromEntries(Object.entries({ uM: V(), uV: V(), uT: 0, uD: 9, uG: 0.01, uPx: 1920, uCo: C('#fff'), uO: 0.5 }).map(([k, value]) => [k, { value }])), polv = new THREE.Points(gp, new THREE.ShaderMaterial({ uniforms: uP, vertexShader: POLV_V, fragmentShader: POLV_F, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending })); polv.frustumCulled = false; polv.renderOrder = 60; polv.userData.fondo = 1;
  const g = new THREE.Group(); g.add(quadro, terra, polv); g.visible = false; scene.add(g); let aperti = new Map(); const prova = new THREE.PerspectiveCamera(30, 0.5625, 0.01, 1e4), cT = C('#fff'), cN = C('#9fc0ff'), q3 = V();
  /** Un cielo piccolo coi tre colori e un pannello dove sta la luce: da qui i riflessi. */
  const riflessi = (p, dir) => { const s = new THREE.Scene(), m = new THREE.ShaderMaterial({ side: THREE.BackSide, toneMapped: false, uniforms: { a: { value: C(p.colori.alto) }, o: { value: C(p.colori.orizzonte) }, t: { value: C(p.colori.terra) }, l: { value: dir }, c: { value: C(p.luce.colore) } }, vertexShader: 'varying vec3 d;void main(){d=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}', fragmentShader: 'varying vec3 d;uniform vec3 a,o,t,l,c;void main(){vec3 n=normalize(d);vec3 k=n.y>0.?mix(o,a,smoothstep(0.,.8,n.y)):mix(o,t*.55,smoothstep(0.,-.18,n.y));k=mix(vec3(dot(k,vec3(.33))),k,.72)*1.25;float s=max(dot(n,l),0.);k+=c*(smoothstep(.90,.97,s)*7.+pow(s,6.)*.9);vec3 r=normalize(vec3(-l.x,.35,-l.z));k+=vec3(1.)*smoothstep(.90,.96,dot(n,r))*2.4;gl_FragColor=vec4(k,1.);}' }), b = new THREE.Mesh(new THREE.SphereGeometry(20, 32, 24), m), pm = new THREE.PMREMGenerator(renderer), tm = renderer.toneMapping; s.add(b); renderer.toneMapping = THREE.NoToneMapping; const rt = pm.fromScene(s, 0.02); renderer.toneMapping = tm; pm.dispose(); b.geometry.dispose(); m.dispose(); return rt; };
  /** Sempre da dietro e di lato, dalla parte che dice il posto: cosi' l'ombra viene verso chi guarda e la terra si vede. In faccia ci pensa la cupola; le figure hanno gia' la loro luce dipinta. */
  const versoDi = (p, az0 = 0) => { const z = p.luce.az, a = (z < 0 ? -1 : 1) * (146 + Math.abs(z) * 0.09) * G + az0, e = Math.min(58, Math.max(27, p.luce.el)) * G; return V(Math.sin(a) * Math.cos(e), Math.sin(e), Math.cos(a) * Math.cos(e)); };
  const tessuto = async (d) => { const x = new Image(); x.src = d; await x.decode(); const t = new THREE.Texture(x); t.generateMipmaps = true; t.minFilter = THREE.LinearMipmapLinearFilter; t.anisotropy = 4; t.colorSpace = THREE.NoColorSpace; t.needsUpdate = true; t.userData.condivisa = true; return t; };
  E.posti = {
    /** Apre (o dipinge) i posti di questo video. Un'immagine che non si apre lascia il posto del motore: un fondale non ferma mai un video. */
    async apri(L, seme) { this.chiudi(); for (const p of L) { if (aperti.has(p.nome)) continue; const v = { p }; if (p.immagine) try { v.f = await tessuto(p.immagine); v.or = p.orizzonte; if (p.profondita) v.d = await tessuto(p.profondita); } catch { v.f = null; } if (!v.f) { v.or = 0.42; v.rt = dipingi(renderer, p, { seme, luce: versoDi(p), S: ALTA, or: v.or }); v.f = v.rt.texture; } v.env = riflessi(p, versoDi(p)); aperti.set(p.nome, v); } },
    chiudi() { for (const v of aperti.values()) { v.env.dispose(); v.rt?.dispose(); if (!v.rt) v.f?.dispose(); v.d?.dispose(); } aperti = new Map(); g.visible = false; },
    spegni() { g.visible = false; },
    /** Camera ferma del piano: da qui l'immagine cade giusta sul terreno. pi = il piano, con la sua p.cam gia' pronta; y0 = dove poggia la figura. */
    ferma(pi) { if (pi.fermo?.cam === pi.cam) return pi.fermo; const c = camera(prova, pi.cam, (pi.da + pi.a) / 2, pi.vivo ?? 0.35, pi.su), a = Math.atan2(prova.position.x - c.m[0], prova.position.z - c.m[2]), f = { cam: pi.cam, C0: prova.position.clone(), M: V(...c.m), d: c.d, az: a, y: pi.terra ?? c.m[1] - 1.75 }; f.C0.y = Math.min(Math.max(f.C0.y, f.y + 0.13 * c.d), f.y + 0.34 * c.d); f.giu = Math.max(0, Math.atan2(f.C0.y - f.M.y, f.d)); return (pi.fermo = f); },
    luce(pi, c, o) {
      const v = aperti.get(pi.posto.nome), p = pi.posto, f = this.ferma(pi), { chiave, cupola, Luce } = E, notte = pi.notte ? 0.62 : p.ora === 'notte' ? 0.8 : 1, fz = p.luce.forza; scene.environment = v.env.texture; scene.environmentRotation.set(0, f.az, 0); scene.environmentIntensity = 0.62 * (o.env ?? 1) * notte; scene.background.set('#000');
      chiave.color.set(p.luce.colore); if (pi.notte) chiave.color.lerp(cN, 0.7); chiave.intensity = 2.3 * fz * (o.k ?? 1) * notte; cupola.color.set(p.colori.alto).lerp(cT, 0.55); cupola.intensity = 1.9 * (o.c ?? 1); Luce.morbida = 0.16; Luce.r = o.r ?? Math.max(c.d * 0.46, 2.6); Luce.dir.copy(versoDi(p, f.az)); { const z = f.az - Math.sign(p.luce.az || 1) * 0.6; Luce.asse.set(Math.sin(z) * 0.75, 0.8, Math.cos(z) * 0.75); } Luce.asse.normalize(); return f;
    },
    accendi(pi, t, c) {
      const v = aperti.get(pi.posto.nome), p = pi.posto, f = this.ferma(pi), forte = ['macro', 'sezione'].includes(pi.imm[0].vista.piano), senza = SENZA_TERRA.includes(p.tipo) && !pi.sullAcqua; g.visible = true;
      u.uF.value = v.f; u.uD.value = v.d || vuota; u.uQd.value = v.rt ? 1 : 0; u.uHD.value = (v.rt || v.d) && !['stanza', 'spazio'].includes(p.tipo) ? 1 : 0; /* una parete e' piatta */ u.uOr.value = v.or; u.uC0.value.copy(f.C0); u.uM.value.copy(f.M); u.uB.value.set(Math.cos(f.az), -Math.sin(f.az), -Math.sin(f.az), -Math.cos(f.az)); u.uY.value = f.y; u.uR.value = f.d * 1.55; u.uT.value = t; u.uTr.value = senza ? 0 : 1; u.uAc.value = p.tipo === 'acqua' ? 1 : 0; u.uVi.value = ['stanza', 'spazio', 'dentro'].includes(p.tipo) ? 0 : 1;
      u.uTe.value.set(p.colori.terra); u.uAl.value.set(p.colori.alto); u.uOz.value.set(p.colori.orizzonte); u.uLc.value.set(p.luce.colore); u.uLu.value = p.luce.forza; u.uBu.value = pi.notte && p.ora !== 'notte' && !['spazio', 'dentro'].includes(p.tipo) ? 1 : 0; u.uNi.value = forte ? 1 : 0; u.uNe.value.set('#c3c8d0'); u.uSf.value = forte ? 3.2 : v.rt ? 0.7 : 0.35; u.uK.value = ['legno', 'piastrelle', 'neve'].includes(p.materia) ? 0.25 : 1;
      // lo stesso posto con un taglio diverso: ogni piano guarda un poco piu' in la'
      u.uMt.value = { sabbia: 0, erba: 1, roccia: 2, terriccio: 2, asfalto: -1, neve: 3 }[p.materia] ?? -1; u.uDx.value = [0, 0.07, -0.08, 0.04, -0.05][pi.n % 5]; u.uS.value = Math.min(1, Math.max(ALTA, (1.12 * Math.tan(15 * G + f.giu)) / (1 - v.or), (1.03 * Math.tan(15 * G - f.giu)) / v.or)) * (forte ? 1.2 : 1); /* larga quanto basta: il bordo sotto e quello sopra non entrano in quadro */
      terra.visible = !senza; if (!senza) { terra.position.set(f.M.x, f.y + 0.002 * f.d, f.M.z); terra.scale.setScalar(E.Luce.r * 2.05); uO.uCe.value.copy(f.M); uO.uRa.value = E.Luce.r * 1.02; om.color.set(p.colori.terra).multiplyScalar(0.10); om.opacity = p.tipo === 'acqua' ? 0.28 : 0.62; }
      const sotto = p.tipo === 'sottacqua', neve = p.materia === 'neve', fuori = ['terra', 'acqua'].includes(p.tipo); polv.visible = p.tipo !== 'spazio' && !(p.tipo === 'acqua'); uP.uM.value.copy(f.M); uP.uT.value = t; uP.uD.value = f.d; uP.uPx.value = renderer.domElement.height; uP.uG.value = neve ? 0.0052 : sotto ? 0.0042 : 0.0030; uP.uV.value.copy(neve ? q3.set(0.03, -0.11, 0.02) : sotto ? q3.set(0.01, 0.045, 0.01) : fuori ? q3.set(0.055, 0.004, 0.012) : q3.set(0.006, 0.008, 0.004)); uP.uCo.value.set(neve || sotto ? '#ffffff' : p.luce.colore); uP.uO.value = neve ? 0.75 : sotto ? 0.42 : 0.30;
    },
    /** Quanto forte e' l'ombra dei piedi: zero dove non c'e' terra. */
    terraY: () => (g.visible && terra.visible ? terra.position.y : undefined),
    appoggio: () => (g.visible && terra.visible ? om.opacity / 0.62 : 0),
    libera() { this.chiudi(); scene.remove(g); quadro.geometry.dispose(); quadro.material.dispose(); terra.geometry.dispose(); om.dispose(); gp.dispose(); polv.material.dispose(); vuota.dispose(); rumore.dispose(); },
  };
  return E;
}
