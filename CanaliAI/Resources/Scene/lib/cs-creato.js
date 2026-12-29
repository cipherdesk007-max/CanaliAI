// "creato": un soggetto che nel catalogo non c'e', fatto apposta per un video. Entra coi dati dentro scena.json (campo `creati`): o le righe di una scultura, o una foto libera scontornata.
// Qui non si esegue niente che venga dal modello: solo forme, misure e parole di elenchi chiusi. La scheda che esce e' come quella degli altri costruttori.
import { THREE, V, maglia, istanze, palla } from './scienza-mat.js';
import { clamp01, lerp, smoothstep } from './math.js';
import { CAMERA, STUDI, scheda } from './catalogo-base.js';
import { accendibile } from './cs-scienza.js';
import { costruisci, FORME, fuse } from './creato-forme.js';
import { schedaSchema, schematico, guastiSchema, EV_SCHEMA, statoSchema, TETTO_PASSI } from './cs-schema.js';
import { pulisciProfondita, rilievo as rilievoVero, allargaColore } from './cs-rilievo.js';
import { schedaMacchie, macchiato, caricaMacchie, guastiMacchie, EV_MACCHIE, EVENTI_MACCHIE, segna, tintura } from './cs-macchie.js';
import { FLUSSI, conPieno, diParte, flussi, onde as ondeFlusso, pieno, sposta } from './cs-flussi.js';
import { schedaDisegno, disegnato, caricaDisegni, guastiDisegno, EV_DISEGNI } from './cs-disegno.js';

export const TETTI = { pezzi: 12, copie: 12, triangoli: 9e5, creati: 7, foto: 3.2e6, profondita: 1.6e6 };
const COL = { nero: '#33353b', grigio: '#8d9298', bianco: '#e6e4de', marrone: '#6f4a2e', giallo: '#d9a62a', rosso: '#a83226', arancio: '#c96f2c', verde: '#4d7a3a', blu: '#3d5f8a', rosa: '#c98d86', beige: '#bfa883' };
/** Livello approvato: quasi tutto grigio. Il colore vero resta come un'ombra di tinta, il solo colore forte e' quello della parte accesa. */
/** Il nero grande sul fondo nero sparirebbe: diventa antracite. */
const tintaDi = (r, righe) => (r.colore === 'nero' && Math.max(...r.m) > 0.4 * Math.max(...righe.flatMap((q) => q.m)) ? '#565a63' : COL[r.colore] || COL.grigio);
const sobrio = (hex, k) => { const c = new THREE.Color(hex), l = c.r * 0.3 + c.g * 0.55 + c.b * 0.15; return c.lerp(new THREE.Color(l, l * 1.0, l * 1.02), k); };
const v3 = (c) => `vec3(${c.r.toFixed(4)},${c.g.toFixed(4)},${c.b.toFixed(4)})`;
const MAT = {
  pelle: { r: 0.5, spec: 0.5, lacca: 0.25, laccaR: 0.4, glsl: 'float n=fbm(vP*3.1),p=vn(vP*26.);col*=.72+.5*n;alt=.012*p+.02*n;rug=.42+.2*p;' },
  pelo: { r: 0.8, env: 0.7, glsl: 'vec3 q=vP*vec3(34.,9.,20.)+2.5*fbm(vP*3.);float n=vn(q),m=vn(q*2.3);col*=.55+.62*n*m+.32*fbm(vP*2.4);alt=.03*n+.016*m;rug=.75;' },
  metallo: { r: 0.32, m: 0.85, env: 1.25, glsl: 'float n=vn(vec3(vP.x*3.,vP.y*60.,vP.z*3.)),g=fbm(vP*4.);col*=.82+.26*g;rug=.24+.14*n+.14*g;' },
  legno: { r: 0.42, lacca: 0.35, laccaR: 0.25, glsl: 'float a=fbm(vec3(vP.x*3.2,vP.y*.7,vP.z*3.2)+.3),v=vn(vec3(vP.x*38.,vP.y*2.2,vP.z*38.)),an=fract(a*9.);col*=.62+.42*smoothstep(0.,.8,an)*(1.-smoothstep(.85,1.,an))+.26*v;alt=.006*v;rug=.36+.2*v;' },
  vetro: { r: 0.05, vetro: 0.12, vetroMax: 0.95, rifra: 0.4, lacca: 1, env: 1.5 },
  pietra: { r: 0.85, env: 0.7, glsl: 'float n=fbm(vP*5.),m=vn(vP*30.);col*=.55+.7*n+.14*m;alt=.05*n+.012*m;rug=.8;' },
  plastica: { r: 0.32, lacca: 0.6, laccaR: 0.18, glsl: 'col*=.93+.12*vn(vP*3.);' },
  gomma: { r: 0.75, env: 0.6, glsl: 'float n=vn(vP*18.);col*=.8+.3*n;alt=.008*n;' },
  ossa: { r: 0.4, sss: '#ffd9a8', sssK: 0.4, glsl: 'float n=fbm(vP*4.);col*=.76+.4*n;alt=.012*n;' },
  stoffa: { r: 0.9, env: 0.5, glsl: 'float w=sin(vP.x*150.)*sin(vP.y*150.+vP.z*150.);col*=.84+.12*w+.16*fbm(vP*3.);alt=.003*w;' },
  foglia: { r: 0.5, lacca: 0.2, sss: '#cfe88a', sssK: 0.6, glsl: 'float n=fbm(vP*5.);col*=.68+.55*n;alt=.012*n;' },
};
const MOT = {
  strisce: (a) => `{float s=smoothstep(-.12,.12,sin(vP.${a}*11.+.7*vn(vP*3.)));col=mix(col,vec3(.018),s*.9);}`,
  macchie: () => '{vec3 w=vor(vP.xy*2.6+vP.z*1.7);col=mix(col,col*.16,smoothstep(.34,.22,w.x));}',
  mattoni: () => '{vec3 b=vP*vec3(5.,8.5,5.);float r=floor(b.y),x=(abs(vO.x)>.6?b.z:b.x)+.5*mod(r,2.),fy=fract(b.y),fx=fract(x);float c=smoothstep(0.,.09,fy)*smoothstep(1.,.91,fy)*smoothstep(0.,.06,fx)*smoothstep(1.,.94,fx);col*=mix(.42,.8+.4*h31(vec3(floor(x),r,3.)),c);alt+=.03*c;}',
};
/** Che cosa sa fare ogni parte: dipende dalla forma, non dal nome. Lo stesso elenco sta in Creato.swift (una prova li confronta). */
export function eventiDi(c, p) {
  if (c.via === 'macchie') return EVENTI_MACCHIE[p === 'insieme' ? 'insieme' : 'parte'];
  if (c.via === 'foto') return [...(p === 'insieme' ? ['propaga', 'libera', 'assorbe', 'ricopre', 'scalda', 'raffredda', 'forma'] : ['accende', 'scalda', 'libera', 'assorbe', 'propaga', 'ricopre']), ...FLUSSI[p === 'insieme' ? 'insieme' : 'parte']];
  const M = fuse(c.righe); if (p === 'insieme') return [...(M.size ? [] : ['separa']), ...(c.righe.some((r) => r.dove === 'dentro') ? ['seziona'] : []), 'libera', 'assorbe', 'propaga'];
  if (M.has(p)) return ['accende', 'scalda', 'libera', 'assorbe', 'propaga', 'riempie', 'svuota'];
  const f = c.righe.find((r) => r.id === p)?.forma, E = ['accende', 'scalda', 'gonfia', 'libera', 'assorbe', 'propaga'];
  if (['ala', 'pinna', 'foglia', 'zampa'].includes(f)) E.push('batte'); if (['ruota', 'ingranaggio', 'pedali', 'lancetta', 'molla'].includes(f)) E.push('orbita'); if (['tubo', 'filo', 'corno', 'corde', 'cilindro', 'capsula'].includes(f)) E.push('scorre'); if (['tornio', 'uovo', 'palla', 'scatola', 'cilindro', 'sagoma', 'goccia', 'capsula', 'cupola'].includes(f)) E.push('riempie', 'svuota');
  return E;
}
export function schedaDi(c) {
  if (c.via === 'schema') return schedaSchema(c); if (c.via === 'disegno') return schedaDisegno(c); if (c.via === 'macchie') return schedaMacchie(c);
  const parti = { insieme: { dice: c.dice, eventi: { ...CAMERA, ...Object.fromEntries(eventiDi(c, 'insieme').map((e) => [e, {}])) } } }; for (const p of c.parti) parti[p.id] = { dice: p.dice, eventi: { ...CAMERA, ...Object.fromEntries(eventiDi(c, p.id).map((e) => [e, {}])) }, parole: p.parole };
  return scheda({ dice: c.dice, parole: c.parole, tinta_su: 'la parte nominata', parti, piani: c.righe?.some((r) => r.dove === 'dentro') ? ['intero', 'medio', 'macro', 'sezione'] : ['intero', 'medio', 'macro'], ambienti: { vuoto: STUDI }, non_sa: ['persone'], scheda_visiva: { semplificato: [c.via === 'foto' ? (c.foto?.generata === true ? "disegnata dall'AI, con la profondita' stimata: di dietro non si vede" : 'foto vera con un rilievo aggiunto: di dietro non si vede') : 'forma semplificata, creata apposta per questo video'], fonti: [], controllata: null } });
}

const PR = ['scalda', 'raffredda', 'gonfia', 'libera', 'assorbe', 'propaga', 'batte', 'orbita', 'scorre', 'separa', 'riempie', 'svuota', 'ricopre', 'solleva', 'cade', 'galleggia', 'spinge', 'allinea', 'forma', 'stringe'];
export const EV = { accende: (S, k, a, p) => { S.acceso = p; S.forza = k; segna(S, p, 'accende', k); }, seziona: (S, k) => { S.taglio = k; } };
for (const e of PR) EV[e] = (S, k, a, p) => { segna(S, p, e, k); if (e === 'svuota' ? k > 0.001 : e === 'riempie') delete S.pr[p + (e === 'svuota' ? ' riempie' : ' svuota')]; };

/** Particelle e onde: le stesse per scultura e foto. Partono dalla parte nominata. */
const BOLLE = (uPa) => new THREE.ShaderMaterial({ transparent: true, depthWrite: false, uniforms: { uPa }, vertexShader: 'varying vec3 n;void main(){vec4 p=modelViewMatrix*instanceMatrix*vec4(position,1.);n=normalize(position);gl_Position=projectionMatrix*p;}', fragmentShader: 'varying vec3 n;uniform vec3 uPa;void main(){vec3 N=normalize(n);float b=pow(1.-clamp(N.z,0.,1.),2.2),l=smoothstep(.90,.97,dot(N,normalize(vec3(-.45,.55,.7)))),m=smoothstep(.95,.99,dot(N,normalize(vec3(.4,-.5,.75))));gl_FragColor=vec4(mix(uPa,vec3(1.),.35+.65*l),clamp(.10+.75*b+l+.35*m,0.,1.));}' });
function processi(ctx, g, grossa = 1) { // grossa: davanti a una figura piatta i grani di sempre non si vedevano
  const n = 46, M = maglia; void M; const uPa = { value: ctx.tinta }, suo = ctx.tinta.clone(), mat = ctx.M({ c: '#ffffff', r: 0.3, lacca: 0.5, u: { uPa }, glsl: 'col=uPa;luce=col*.55;' }), P = Array.from({ length: n }, () => { const a = ctx.rnd() * 6.283, z = ctx.rnd() * 1.7 - 0.7, r = Math.sqrt(1 - Math.min(1, z * z)); return { d: V(Math.cos(a) * r, 0.25 + Math.sin(a) * r * 0.9, z * 0.8).normalize(), f: ctx.rnd(), s: 0.018 + 0.03 * ctx.rnd() ** 2, o: V(ctx.rnd() - 0.5, ctx.rnd() - 0.5, ctx.rnd() - 0.5) }; });
  const pal = istanze(palla(14, 10), mat, n, () => {}, { colori: false, cast: false }); pal.userData.tinta = 'processo'; g.add(pal);
  const onde = Array.from({ length: 4 }, () => { const m = maglia(new THREE.TorusGeometry(1, 0.012, 8, 90), new THREE.MeshBasicMaterial({ color: ctx.tinta, transparent: true, depthWrite: false }), { cast: false, riceve: false, ordine: 8 }); m.userData.tinta = 'processo'; g.add(m); return m; });
  // gas e liquidi che escono sono bolle: trasparenti, col riflesso, e salgono
  const bol = istanze(palla(18, 14), BOLLE(uPa), n, () => {}, { colori: false, cast: false }); bol.userData.tinta = 'processo'; bol.renderOrder = 10; g.add(bol);
  const flusso = flussi(ctx, g), viaggio = ondeFlusso(ctx, g);
  return (S, box, t, az = 0, corsa = 1.5, fermi = false, v = null, c0 = 0) => { // corsa = quanto lontano vanno le particelle; fermi = le frecce le mette chi chiama
    if (!fermi) flusso(S, box, t, az, v, c0);
    const k = Object.entries(S.pr).filter(([q, v]) => /(libera|assorbe)$/.test(q) && v > 0.002 && v <= 1).at(-1), w = Object.entries(S.pr).filter(([q, v]) => q.endsWith('propaga') && v > 0.002).at(-1); const inBolle = k && k[0].endsWith('libera') && ctx.fluido?.(k[0]); pal.visible = Boolean(k) && !inBolle; bol.visible = Boolean(inBolle);
    if (inBolle) { uPa.value = suo.set(inBolle); const b = box(k[0].split(' ')[0]), c = b.getCenter(V()), s = b.getSize(V()); bol.userData.poni((i, o) => { const q = P[i], u = (q.f * 7.3 + t * (0.32 + 0.2 * q.f)) % 1, on = smoothstep(q.f * 0.6, q.f * 0.6 + 0.2, k[1]), y = u * (0.35 * s.y + 0.75 + 0.35 * q.f); o.position.set(c.x + q.o.x * s.x * 0.8 + 0.07 * Math.sin(t * 2.6 + i), c.y + q.o.y * s.y * 0.4 + y, c.z + s.z / 2 + 0.1); o.scale.setScalar(q.s * grossa * 1.1 * on * smoothstep(0, 0.12, u) * (1 + 0.3 * u) * smoothstep(1, 0.8, u) + 1e-5); }, false); } const onda = w && v?.onda; onde.forEach((o) => (o.visible = Boolean(w) && !onda)); viaggio(onda ? box(w[0].split(' ')[0]) : null, w?.[1] ?? 0, t, az, onda);
    if (k && !inBolle) { const fl = ctx.fluido?.(k[0]); uPa.value = fl ? suo.set(fl) : ctx.tinta; const [p, e] = k[0].split(' '), b = box(p), c = b.getCenter(V()), s = b.getSize(V()), via = e === 'libera'; pal.userData.poni((i, o) => { const q = P[i], u = clamp01(k[1] * 1.7 - q.f * 0.7), x = via ? u : 1 - u; o.position.copy(c).add(V(q.o.x * s.x, q.o.y * s.y, q.o.z * s.z).multiplyScalar(0.7)).addScaledVector(q.d, x * corsa); o.position.z += via ? 0.15 * x : 0.1 * x; o.position.y += 0.02 * Math.sin(t * 3 + q.f * 9); o.scale.setScalar(q.s * grossa * smoothstep(0, 0.12, u) * (via ? 1 - 0.35 * u : lerp(0.4, 1, smoothstep(1, 0.9, u))) + 1e-5); }, false); }
    // a fine corsa gli anelli restano, uno dentro l'altro: un'onda che sparisce non farebbe vedere niente. Guardano sempre la camera
    if (w && !onda) { const b = box(w[0].split(' ')[0]), c = b.getCenter(V()), s = b.getSize(V()), r0 = Math.min(0.5, Math.max(s.x, s.y) * 0.35), a = az * Math.PI / 180, fo = Math.abs(Math.sin(a)) * s.x / 2 + Math.abs(Math.cos(a)) * s.z / 2 + 0.05; onde.forEach((o, i) => { const u = Math.min(clamp01(w[1] * 1.6 - i * 0.2), 0.86 - 0.2 * i); o.rotation.y = a; o.position.set(c.x + Math.sin(a) * fo, c.y, c.z + Math.cos(a) * fo); o.scale.setScalar(r0 + u * 1.6); o.material.opacity = 0.85 * smoothstep(0, 0.1, u) * (1 - u); o.visible = u > 0 && u < 1; }); }
  };
}

const LATI = { davanti: [14, 8], tre_quarti: [38, 14], fianco: [78, 6], dietro: [205, 9], alto: [34, 52], basso: [30, -14] };
function scolpito(ctx, c) {
  const g = new THREE.Group(), F = costruisci(c.righe.slice(0, TETTI.pezzi)), U = { k: { value: 0 }, tinta: { value: ctx.tinta }, q: { value: new THREE.Vector4() }, c: { value: V() } }, per = {}, corsa = {}; if (F.triangoli > TETTI.triangoli) throw new Error('scultura troppo pesante');
  const haDentro = F.pezzi.some((q) => q.riga.dove === 'dentro');
  // la pelle unica: colore per punto, e in uv.x dove va il disegno (strisce, macchie), in uv.y quanto appartiene alla parte accesa
  const PL = F.pelle, uPl = { uKp: { value: 0 }, uLv: { value: new THREE.Vector2(-99, 99) }, uTi: { value: ctx.tinta } }; let lucida = ''; if (PL) {
    const n = PL.geo.attributes.position.count, C = new Float32Array(n * 3), uv = PL.geo.attributes.uv, col = PL.righe.map((r) => sobrio(tintaDi(r, c.righe), 0.45)), mo = PL.righe.map((r) => r.motivo).find(Boolean); for (let i = 0; i < n; i++) { let a = 0, b = 0, c0 = 0, m = 0; PL.pesi.forEach((w, k) => { const x = w[i]; a += col[k].r * x; b += col[k].g * x; c0 += col[k].b * x; if (PL.righe[k].motivo) m += x; }); C.set([a, b, c0], i * 3); uv.setXY(i, m, 0); } PL.geo.setAttribute('color', new THREE.BufferAttribute(C, 3)); const r0 = PL.righe[0], lungo = PL.righe.find((r) => r.motivo) || r0, a = 'xyz'[lungo.m.indexOf(Math.max(...lungo.m))];
    PL.mat = ctx.M({ ...MAT[r0.mat], c: '#ffffff', vivi: true, u: uPl, ...(haDentro ? { taglio: 'x' } : {}), glsl: MAT[r0.mat].glsl + (mo && MOT[mo] ? `{vec3 c0=col;float a0=alt;${MOT[mo](a)}col=mix(c0,col,smoothstep(.35,.65,vU.x));alt=a0;}` : '') + 'float w_=smoothstep(.3,.62,vU.y)*uKp*smoothstep(uLv.x-.03,uLv.x+.03,vP.y)*smoothstep(uLv.y+.03,uLv.y-.03,vP.y),l_=dot(col,vec3(.3,.55,.15));col=mix(col*(1.-.55*uKp*(1.-w_)),uTi*(.3+1.1*l_),w_*.8);luce+=uTi*.08*w_;' + (haDentro ? 'if(!gl_FrontFacing){col=vec3(.32,.30,.29)*(.8+.3*fbm(vP*6.));alt=0.;rug=.8;}' : '') }); PL.mesh = maglia(PL.geo, PL.mat); PL.mesh.userData.tinta = 'pelle'; g.add(PL.mesh); }
  const pesaPelle = (id) => { if (!PL || lucida === id) return; lucida = id; const k = PL.righe.findIndex((r) => r.id === id), uv = PL.geo.attributes.uv; for (let i = 0; i < uv.count; i++) uv.setY(i, k < 0 ? 0 : PL.pesi[k][i]); uv.needsUpdate = true; };
  for (const q of F.pezzi) {
    if (q.fusa) { q.g = new THREE.Group(); q.mesh = []; q.mat = PL.mat; corsa[q.riga.id] = { value: -1 }; per[q.riga.id] = q; continue; }
    const r = q.riga, m = MAT[r.mat] || MAT.plastica, a = (() => { const s = q.is[0].m; return 'xyz'[s.indexOf(Math.max(...s))]; })(), dentro = r.dove === 'dentro', uS = (corsa[r.id] = { value: -1 }), vetro = m.vetro !== undefined && r.colore !== 'nero' && (q === F.pezzi[0] || r.m[1] > 14 || ['ala', 'disco'].includes(r.forma)), base = vetro || r.mat !== 'vetro' ? m : MAT.plastica, ala = r.forma === 'ala';
    const glsl = (base.glsl || '') + (r.motivo && MOT[r.motivo] ? MOT[r.motivo](r.motivo === 'strisce' ? a : '') : '') + (ala ? 'float ve=1.-smoothstep(.0,.05,vor(vP.xz*7.).y-vor(vP.xz*7.).x);col=mix(col,vec3(.05),ve*.7);' + (vetro ? 'alfa=max(alfa,.35+ve*.5);' : '') : '') + `if(uS>=0.){float b=vP.y*3.+vP.x*2.+vP.z*2.-uT*4.;float o=smoothstep(.55,.95,sin(b*2.2))*smoothstep(0.,.15,uS)*smoothstep(1.6,1.,uS);col=mix(col,uTi,o);luce+=uTi*o*.5;}` + (haDentro && !dentro ? 'if(!gl_FrontFacing){col=vec3(.32,.30,.29)*(.8+.3*fbm(vP*6.));alt=0.;rug=.8;}' : '');
    const mat = ctx.M({ ...base, c: sobrio(tintaDi(r, c.righe), 0.45), glsl, u: { uS, uTi: { value: ctx.tinta } }, ...(haDentro && !dentro ? { taglio: 'x' } : {}), ...(ala ? { lati: 2 } : {}) }); accendibile(mat, U);
    q.g = new THREE.Group(); q.mesh = q.is.map((i) => { const x = maglia(i.geo, mat, { cast: !vetro }); if (['ala', 'foglia', 'pinna'].includes(r.forma)) mat.side = THREE.DoubleSide; x.userData.tinta = 'p_' + r.id; const t = new THREE.Group(); t.position.copy(i.a); x.position.copy(i.a).negate(); t.add(x); t.userData = i; q.g.add(t); return t; }); q.mat = mat; g.add(q.g); per[r.id] = q;
  }
  const base = F.pezzi[0], fuori = (q) => { if (q === base) return V(); const d = q.centro.clone().sub(base.centro); if (d.length() < 0.12) d.set(0, 0, 1); const r = q.riga.dove; if (r === 'dentro') d.set(0, 0, 1); return d.normalize().multiplyScalar(r === 'dentro' ? 1.35 : 0.42 + 0.35 * q.centro.distanceTo(base.centro)); };
  const box = (p) => { const q = per[p]; if (!q) return new THREE.Box3().setFromCenterAndSize(V(), F.dim.clone()); return q.box.clone(); }, passo = processi(ctx, g), minimoBox = (b) => { const c0 = b.getCenter(V()), s = b.getSize(V()); return new THREE.Box3().setFromCenterAndSize(c0, V(Math.max(s.x, 0.5), Math.max(s.y, 0.5), Math.max(s.z, 0.3))); }, ax = V(), mp = V();
  // una cosa lunga di fianco e' una striscia sottile in uno schermo verticale: la si guarda piu' di sbieco e cresce
  const lungo = F.dim.z > F.dim.x * 1.7, piatto = F.dim.z < F.dim.x * 0.5, azDi = (lato, q) => { let az = LATI[lato][0]; if (lato === 'dietro') return az; if (lungo) az = Math.min(54, az + 14); if (piatto) az = Math.min(30, az * 0.6); return q && lungo && q.box.getCenter(ax).z < -0.35 ? Math.max(az, 74) : az; };
  return {
    gruppo: g, triangoli: F.triangoli, note: F.note, tinte: { insieme: null, ...Object.fromEntries(F.pezzi.map((q) => [q.riga.id, [q.fusa ? 'pelle' : 'p_' + q.riga.id]])) },
    posa(S, t, v) {
      const interno = v.parti.some((p) => per[p]?.riga.dove === 'dentro'), tg = haDentro ? Math.max(S.taglio, v.piano === 'sezione' && !v.eventi.includes('seziona') || interno ? 1 : 0) : 0; ctx.liv.uX.value = tg > 0.001 ? lerp(F.dim.x / 2 + 0.05, 0.0, tg) : 1e3;
      const ap = S.pr['insieme separa'] || 0, pr = (p, e) => S.pr[p + ' ' + e] ?? 0; let attiva = S.acceso, forza = S.forza, zona = [0, 0, 0, 0];
      // un colore solo alla volta, l'ultimo dato: una parte scaldata prima non copre quella accesa dopo
      const co = tintura(S.pr, /(scalda|riempie|svuota|accende)$/); if (co) { const [q, k, via] = co, [id, e] = q.split(' '); attiva = id; forza = k; if (per[id] && e !== 'scalda' && e !== 'accende') { const { min, max } = per[id].box, l = via ?? k; forza = via ? k / via : 1; zona = [2, -9, lerp(min.y - 0.05, max.y + 0.05, e === 'riempie' ? l : 1 - l), 0.025]; } }
      for (const q of F.pezzi) {
        const id = q.riga.id, gf = 1 + 0.35 * pr(id, 'gonfia'), bt = pr(id, 'batte'), or = pr(id, 'orbita'), sc = pr(id, 'scorre'); q.g.position.copy(fuori(q)).multiplyScalar(ap); corsa[id].value = sc > 0.001 && sc < 1 ? 0.2 + sc : sc >= 1 ? 1 : -1;
        for (const i of q.mesh) { const d = i.userData; i.scale.setScalar(gf); i.rotation.set(0, 0, 0); if (['ruota', 'ingranaggio', 'pedali', 'molla'].includes(q.riga.forma)) { mp.copy(d.geo.boundingBox.getCenter(V())); i.position.copy(mp); i.children[0].position.copy(mp).negate(); const e = d.m.indexOf(q.riga.forma === 'molla' ? Math.max(...d.m) : Math.min(...d.m)); ax.set(e === 0 ? 1 : 0, e === 1 ? 1 : 0, e === 2 ? 1 : 0); i.quaternion.setFromAxisAngle(ax, or * 5.6); } else if (q.riga.forma === 'lancetta') i.rotation.z = -or * 5.6 * (d.lancetta === -0.9 ? 1 : 0.0833); else if (bt) { const w = Math.sin(bt * 6.283 * 5.25) * 0.55 * smoothstep(0, 0.1, bt); if (ab(d.dir[0]) > 0.5 || d.lato) i.rotation.z = w * (d.lato || 1); else i.rotation.x = w; } }
      }
      if (PL) { const f = per[attiva]?.fusa; if (f) pesaPelle(attiva); uPl.uKp.value = per[attiva] ? forza : 0; if (!f) pesaPelle(''); uPl.uLv.value.set(-99, zona[0] === 2 && f ? zona[2] : 99); }
      U.k.value = per[attiva] ? forza : 0; for (const q of F.pezzi) if (q.mat.userData.acc) q.mat.userData.acc.value = q.riga.id === attiva ? 1 : 0; U.q.value.set(...zona); passo(S, box, t, azDi(v.lato || 'tre_quarti'));
    },
    scatola: (p) => (p === 'insieme' ? box(p) : minimoBox(box(p))), centraSu: (p) => (p === 'insieme' ? null : undefined),
    ancora(p) { const q = per[p]; if (!q) return V(0, F.dim.y * 0.5, 0); if (q.fusa) { if (!q.anc) { const k = PL.righe.findIndex((r) => r.id === p), P = PL.geo.attributes.position, c0 = q.is[0].lato && q.is[1] ? V(q.box.max.x, q.centro.y, q.centro.z) : q.centro, dv = V(0.35, 0.3, 1).normalize(); let b = -1e9; q.anc = q.centro.clone(); for (let j = 0; j < P.count; j += 2) if (PL.pesi[k][j] > 0.6) { const e = V(P.getX(j), P.getY(j), P.getZ(j)), x = e.dot(dv) - 1.4 * e.distanceTo(c0); if (x > b) { b = x; q.anc = e; } } } return q.anc.clone(); } const i = q.is.reduce((a, b) => ((b.geo.boundingBox?.max.z ?? 0) + (b.lato > 0 ? 0.05 : 0) > (a.geo.boundingBox?.max.z ?? 0) ? b : a)), P = i.geo.attributes.position; if (!q.anc) { const c0 = i.geo.boundingBox.getCenter(V()), dv = V(0.35, 0.3, 1).normalize(); let b = -1e9; for (let j = 0; j < P.count; j += 3) { const e = V(P.getX(j), P.getY(j), P.getZ(j)), k = e.dot(dv) - 1.6 * Math.hypot(e.x - c0.x, e.y - c0.y); if (k > b) { b = k; q.anc = e; } } } return q.anc.clone().add(q.g.position); },
    vista({ lato, parte: p, evento, piano }) { const L = LATI[lato], q = per[p]; if (evento === 'seziona' || q?.riga.dove === 'dentro' || (haDentro && piano === 'sezione')) return { az: 62, el: 12 }; if (evento === 'separa') return { az: 48, el: 14, riempie: [0.62, 0.5] };  const tutto = p === 'insieme' ? { riempie: { intero: [0.92, 0.72], medio: [1.05, 0.84] }[piano] } : {}; return { az: azDi(lato, q), el: L[1], ...(tutto.riempie ? tutto : {}) }; },
    luci: { k: 1.35, env: 1.1 }, libera() {},
  };
}
const ab = Math.abs;

/** Media su un quadrato di lato 2R+1, contando solo i punti dentro la sagoma. */
function media(Z, A, W, H, R) {
  const passa = (S, P, n, m, di) => { const O = new Float32Array(S.length), Q = new Float32Array(S.length); for (let j = 0; j < m; j++) { let s = 0, w = 0; for (let i = -R; i < n; i++) { const a = i + R, b = i - R - 1; if (a < n) { s += S[di(a, j)]; w += P[di(a, j)]; } if (b >= 0) { s -= S[di(b, j)]; w -= P[di(b, j)]; } if (i >= 0) { O[di(i, j)] = s; Q[di(i, j)] = w; } } } return [O, Q]; };
  let P = A, S = Z.map((q, i) => q * A[i]); [S, P] = passa(S, P, W, H, (i, j) => j * W + i); [S, P] = passa(S, P, H, W, (i, j) => i * W + j); return S.map((q, i) => (P[i] > 0.5 ? q / P[i] : Z[i]));
}
/** La sagoma senza i pezzetti staccati (sassi, rami, l'altra scarpa): resta il pezzo grande e quelli almeno un decimo di lui. */
function pulisci(m) {
  const w = m.width, h = m.height, k = document.createElement('canvas'); k.width = w; k.height = h; const x = k.getContext('2d', { willReadFrequently: true }); x.drawImage(m, 0, 0); const I = x.getImageData(0, 0, w, h), d = I.data, di = new Int32Array(w * h), pila = new Int32Array(w * h), n = [0];
  for (let s = 0; s < w * h; s++) { if (di[s] || d[s * 4] < 108) continue; const q = n.length; let c = 0, p = 0; pila[p++] = s; di[s] = q; while (p) { const i = pila[--p], a = i % w; c++; for (const j of [a ? i - 1 : -1, a < w - 1 ? i + 1 : -1, i - w, i + w]) if (j >= 0 && j < w * h && !di[j] && d[j * 4] >= 108) { di[j] = q; pila[p++] = j; } } n.push(c); }
  const g = n.reduce((a, b) => Math.max(a, b), 0); for (let i = 0; i < w * h; i++) if (n[di[i]] < g * 0.1) d[i * 4] = d[i * 4 + 1] = d[i * 4 + 2] = 0; x.putImageData(I, 0, 0); return k;
}
/** Quanto schiarire (o smorzare) la foto: una balena scura sul fondo nero non si vedeva. Guarda solo il soggetto. */
function esposizione(f, m) {
  const w = 160, h = Math.max(20, Math.round((w * f.height) / f.width)), leggi = (i) => { const k = document.createElement('canvas'); k.width = w; k.height = h; const x = k.getContext('2d', { willReadFrequently: true }); x.drawImage(i, 0, 0, w, h); return x.getImageData(0, 0, w, h).data; }, a = leggi(f), b = leggi(m), L = [];
  for (let i = 0; i < w * h; i++) if (b[i * 4] > 170) L.push((0.3 * a[i * 4] + 0.55 * a[i * 4 + 1] + 0.15 * a[i * 4 + 2]) / 255); if (L.length < 30) return { k: 1, g: 1, n: 0 }; L.sort((p, q) => p - q);
  // una foto con la foschia davanti (campana dietro un vetro) non ha neri: si toglie il velo
  const n = Math.min(0.2, 0.85 * L[(L.length * 0.02) | 0] ** 2.2), alto = L[(L.length * 0.92) | 0] ** 2.2 - n, mezzo = Math.max(1e-3, L[(L.length * 0.5) | 0] ** 2.2 - n), k = Math.min(3.2, Math.max(0.72, 0.5 / Math.max(0.02, alto))), g = Math.min(1, Math.max(0.62, Math.log(0.16) / Math.log(Math.min(0.9, Math.max(1e-3, mezzo * k))))); return { k, g, n };
}
/** Foto con la sua profondita' (stessa cornice, chiaro = vicino): griglia fitta attorno al soggetto, vedi cs-rilievo.js. */
function conProfondita(f, m, p) {
  if (p.width * p.height > 5e6 || Math.abs((p.width / p.height) / (f.width / f.height) - 1) > 0.04) throw new Error('profondita\' non valida');
  const tela = (w, h, fn) => { const k = document.createElement('canvas'); k.width = w; k.height = h; const x = k.getContext('2d', { willReadFrequently: true }); fn(x); return [k, x]; }, foto = f.width / f.height;
  // dove sta il soggetto
  const w0 = foto >= 1 ? 256 : Math.max(32, Math.round(256 * foto)), h0 = foto >= 1 ? Math.max(32, Math.round(256 / foto)) : 256, S = tela(w0, h0, (x) => x.drawImage(m, 0, 0, w0, h0))[1].getImageData(0, 0, w0, h0).data; let x0 = w0, x1 = 0, y0 = h0, y1 = 0; for (let j = 0; j < h0; j++) for (let i = 0; i < w0; i++) if (S[(j * w0 + i) * 4] > 127) { x0 = Math.min(x0, i); x1 = Math.max(x1, i + 1); y0 = Math.min(y0, j); y1 = Math.max(y1, j + 1); } if (x1 <= x0) return null; const box = [x0 / w0, y0 / h0, x1 / w0, y1 / h0];
  const lx = (box[2] - box[0]) * foto, ly = box[3] - box[1], lato = Math.max(lx, ly) / 250, W = Math.ceil(lx / lato) + 7, H = Math.ceil(ly / lato) + 7, u0 = box[0] - 3 * lato / foto, v0 = box[1] - 3 * lato, tot = [foto / lato, 1 / lato], leggi = (i) => tela(W, H, (x) => { x.imageSmoothingQuality = 'high'; x.drawImage(i, -u0 * tot[0], -v0 * tot[1], tot[0], tot[1]); })[1].getImageData(0, 0, W, H).data, a = leggi(m), b = leggi(p), A = Float32Array.from({ length: W * H }, (_, i) => a[i * 4] / 255), Z = pulisciProfondita(Float32Array.from({ length: W * H }, (_, i) => (b[i * 4] + b[i * 4 + 1] + b[i * 4 + 2]) / 765), A, W, H); if (!Z) return null;
  // quanto e' profondo davvero non lo sa nessuno: mezza misura del lato corto, come una cosa tonda
  const P = (0.55 * Math.min(lx, ly) + 0.08 * Math.max(lx, ly)) / lato, G = rilievoVero(Z, A, W, H, P); if (!G.idx.length) return null;
  const gr = Math.min(1, 1024 / Math.max(f.width, f.height)), w = Math.round(f.width * gr), h = Math.round(f.height * gr), [k, x] = tela(w, h, (q) => q.drawImage(f, 0, 0, w, h)), I = x.getImageData(0, 0, w, h); allargaColore(I.data, tela(w, h, (q) => q.drawImage(m, 0, 0, w, h))[1].getImageData(0, 0, w, h).data, w, h); x.putImageData(I, 0, 0);
  return { colore: k, vera: G, Z, A, W, H, P, box, lato, u0, v0 };
}
/** Foto scontornata con un rilievo: la sagoma si gonfia dal bordo verso il centro. La camera non gira mai dietro. */
async function caricaFoto(c, vera = false) {
  const img = async (u, tetto = TETTI.foto) => { if (!/^data:image\/(?:jpeg|png);base64,/.test(u) || u.length > tetto) throw new Error('foto non valida'); const x = new Image(); x.src = u; await x.decode(); return x; }, [f, m] = await Promise.all([img(c.foto.immagine), img(c.foto.maschera)]);
  const tex = (x, srgb) => { const t = new THREE.Texture(x); if (srgb) t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; t.generateMipmaps = true; t.minFilter = THREE.LinearMipmapLinearFilter; t.needsUpdate = true; t.userData.condivisa = true; return t; };
  if (f.width * f.height > 5e6 || m.width * m.height > 5e6 || Math.max(f.width / f.height, f.height / f.width) > 8) throw new Error('foto non valida');
  const mp = pulisci(m), luce = esposizione(f, mp);
  if (vera && c.foto.profondita) { const R = conProfondita(f, mp, await img(c.foto.profondita, TETTI.profondita)); if (R) return { f: tex(R.colore, true), m: tex(mp, false), luce, ar: f.width / f.height, ...R }; } // una mappa che non si legge (sagoma minuscola) lascia il rilievo di sempre
  const W = 150, H = Math.max(20, Math.round((W * m.height) / m.width)), k = document.createElement('canvas'); k.width = W; k.height = H; const x = k.getContext('2d', { willReadFrequently: true }); x.drawImage(mp, 0, 0, W, H); const d = x.getImageData(0, 0, W, H).data, A = new Float32Array(W * H); for (let i = 0; i < W * H; i++) A[i] = d[i * 4] / 255;
  // distanza dal bordo (due passate), poi gonfiata come un cuscino e lisciata
  const D = new Float32Array(W * H); for (let i = 0; i < W * H; i++) D[i] = A[i] > 0.5 ? 1e4 : 0; const S2 = Math.SQRT2, at = (i, j) => (i < 0 || j < 0 || i >= W || j >= H ? 0 : D[j * W + i]); for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) if (D[j * W + i]) D[j * W + i] = Math.min(D[j * W + i], at(i - 1, j) + 1, at(i, j - 1) + 1, at(i - 1, j - 1) + S2, at(i + 1, j - 1) + S2); for (let j = H - 1; j >= 0; j--) for (let i = W - 1; i >= 0; i--) if (D[j * W + i]) D[j * W + i] = Math.min(D[j * W + i], at(i + 1, j) + 1, at(i, j + 1) + 1, at(i + 1, j + 1) + S2, at(i - 1, j + 1) + S2);
  let mx = 1; for (const q of D) mx = Math.max(mx, q); let Z = Float32Array.from(D, (q) => Math.sqrt(1 - (1 - Math.min(1, q / (mx * 0.75))) ** 2) * Math.sqrt(mx)); for (let n = 0; n < 5; n++) { const B = new Float32Array(Z.length); for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) { let s = 0, w = 0; for (let b = -1; b <= 1; b++) for (let a = -1; a <= 1; a++) { const p = i + a, q = j + b; if (p >= 0 && q >= 0 && p < W && q < H) { s += Z[q * W + p]; w++; } } B[j * W + i] = s / w; } Z = B; }
  // il manico di una chitarra e le gambe di un tavolo venivano a onde: la profondita' segue la forma grande, non ogni chiavetta. Media larga, pesata sulla sagoma
  const R = Math.max(3, Math.round(Math.min(W, H) * 0.07)); for (let n = 0; n < 2; n++) Z = media(Z, A, W, H, R);
  let x0 = W, x1 = 0, y0 = H, y1 = 0; for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) if (A[j * W + i] > 0.5) { x0 = Math.min(x0, i); x1 = Math.max(x1, i + 1); y0 = Math.min(y0, j); y1 = Math.max(y1, j + 1); } const zm = Math.max(...Z, 1e-3);
  return { f: tex(f, true), m: tex(mp, false), luce, ar: f.width / f.height, Z: Z.map((q) => q / zm), A, W, H, box: x1 > x0 ? [x0 / W, y0 / H, x1 / W, y1 / H] : [0, 0, 1, 1] };
}
/** La zona di una parte la indica un occhio, larga: qui si stringe su quello che della figura ci sta davvero dentro, e il punto dell'etichetta cade sulla figura e non nel vuoto accanto. */
function precisa(T, z) {
  const si = dentroSagoma(T), N = 64, P = [];
  for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) { const u = lerp(z[0], z[2], (i + 0.5) / N), v = lerp(z[1], z[3], (j + 0.5) / N); if (si(u, v)) P.push([u, v]); }
  if (P.length < N * N * 0.04) return { z, punto: [(z[0] + z[2]) / 2, (z[1] + z[3]) / 2] };
  const U = P.map((p) => p[0]), W = P.map((p) => p[1]), a = (z[2] - z[0]) / N, b = (z[3] - z[1]) / N, q = [Math.min(...U) - a, Math.min(...W) - b, Math.max(...U) + a, Math.max(...W) + b].map((x, i) => (i < 2 ? Math.max(x, z[i]) : Math.min(x, z[i]))), cu = (q[0] + q[2]) / 2, cv = (q[1] + q[3]) / 2;
  return { z: q, punto: P.reduce((m, p) => (Math.hypot((p[0] - cu) * T.ar, p[1] - cv) < Math.hypot((m[0] - cu) * T.ar, m[1] - cv) - 1e-9 ? p : m)) };
}
/** Una parte che da fuori non si vede (niente zona: le casse dentro lo scafo) sta nel corpo della figura: dove la sagoma e' larga, senza antenne e manici. */
function corpo(T) {
  const [x0, y0, x1, y1] = T.box, N = 60, si = dentroSagoma(T), G = Array.from({ length: N }, (_, j) => Array.from({ length: N }, (_, i) => +si(lerp(x0, x1, (i + 0.5) / N), lerp(y0, y1, (j + 0.5) / N)))), R = G.map((r) => r.reduce((a, b) => a + b, 0)), max = Math.max(...R), ok = R.map((v, j) => (v > 0.5 * max ? j : -1)).filter((j) => j >= 0); if (!ok.length) return T.box;
  const a = ok[0], b = ok.at(-1), C = G[0].map((_, i) => G.slice(a, b + 1).reduce((s, r) => s + r[i], 0)), cm = Math.max(...C), co = C.map((v, i) => (v > 0.25 * cm ? i : -1)).filter((i) => i >= 0); return [lerp(x0, x1, co[0] / N), lerp(y0, y1, a / N), lerp(x0, x1, (co.at(-1) + 1) / N), lerp(y0, y1, (b + 1) / N)];
}
const dentroSagoma = (T) => (u, v) => { const x = Math.floor(T.vera ? ((u - T.u0) * T.ar) / T.lato : u * T.W), y = Math.floor(T.vera ? (v - T.v0) / T.lato : v * T.H); return x >= 0 && y >= 0 && x < T.W && y < T.H && T.A[y * T.W + x] > 0.5; };
function fotografato(ctx, c, T) {
  const vera = T.vera;
  const g = new THREE.Group(), [bx0, by0, bx1, by1] = T.box, larg = (bx1 - bx0) * T.ar, alt = by1 - by0, k = 3.5 / Math.max(larg * 1.15, alt), PX = (u) => (u - (bx0 + bx1) / 2) * T.ar * k, PY = (v) => ((by0 + by1) / 2 - v) * k, muove = { y: 0, gira: 0 }, prof = vera ? T.P * T.lato * k : 0.2 * Math.min(larg, alt) * k + 0.12;
  const alt3 = vera ? (u, v) => altezza(T, u, v) : (u, v) => { const x = clamp01(u) * (T.W - 1), y = clamp01(v) * (T.H - 1), i = Math.min(T.W - 2, x | 0), j = Math.min(T.H - 2, y | 0), a = x - i, b = y - j, q = (p, r) => T.Z[r * T.W + p]; return (q(i, j) * (1 - a) + q(i + 1, j) * a) * (1 - b) + (q(i, j + 1) * (1 - a) + q(i + 1, j + 1) * a) * b; };
  const nx = 170, geoVera = vera && magliaVera(T, PX, PY, T.lato * k), ny = Math.min(260, Math.max(40, Math.round(nx * alt / larg))), geo = geoVera || new THREE.PlaneGeometry(1, 1, nx, ny), p = geo.attributes.position, uv = geo.attributes.uv; if (!vera) { for (let i = 0; i < p.count; i++) { const u = lerp(bx0, bx1, uv.getX(i)), v = lerp(by1, by0, uv.getY(i)); p.setXYZ(i, PX(u), PY(v), prof * (alt3(u, v) - 0.5)); uv.setXY(i, u, 1 - v); } geo.computeVertexNormals(); }
  const U = { uF: { value: T.f }, uMk: { value: T.m }, uZo: { value: new THREE.Vector4(0.5, 0.5, 0.1, 0.1) }, uK: { value: 0 }, uTi: { value: ctx.tinta }, uFl: { value: 0 }, uOr: { value: 0 }, uCr: { value: -1 }, uBo: { value: 1 }, uLi: { value: 1 }, uLu: { value: new THREE.Vector3(T.luce.k, T.luce.g, T.luce.n) } };
  // la foto porta gia' la sua luce: il materiale ne aggiunge poca, dal bordo, come negli studi approvati
  const mat = ctx.M({ c: '#ffffff', r: 0.62, spec: 0.35, env: 0.35, rilK: 0.5, u: U, lati: 2, glsl: vera ? GLSL_VERA : `float mk=texture2D(uMk,vU).r;if(mk<.42)discard;if(uCr>=0.&&vU.y>uCr)discard;vec3 f=max(vec3(0.),texture2D(uF,vU).rgb-uLu.z)*uLu.x;{float l0=max(1e-3,dot(f,vec3(.3,.55,.15)));f*=pow(min(l0,1.),uLu.y)/min(l0,1.);f=f/(1.+max(0.,l0-.75)*.7);}float l=dot(f,vec3(.3,.55,.15));vec2 q=(vec2(vU.x,1.-vU.y)-uZo.xy)/uZo.zw;float z=1.-smoothstep(.72,1.08,pow(pow(abs(q.x),2.6)+pow(abs(q.y),2.6),1./2.6));float riga=0.;if(uOr>1.5&&uOr<3.5)z=1.;if(uOr>.5&&uOr<2.5){float su=1.-uZo.y-uZo.w,li=su+2.1*uZo.w*uK+.03*(vn(vP*4.)-.5);riga=z*smoothstep(.022,.004,abs(vU.y-li));z*=smoothstep(li+.02,li-.02,vU.y);}float a=z*(uOr>.5&&uOr<2.5?step(.001,uK):uK);vec3 gr=mix(vec3(l),f,.55);gr=pow(gr,vec3(.92))*1.16;col=mix(gr*(1.-.5*uK*uLi),uTi*(.04+1.05*l)+.10*l*l,a*.84*uLi);if(uFl>.5){col=mix(gr,uTi*(.30+.75*l),a*.62);col=mix(col,vec3(1.),riga*.8*step(.02,uK)*step(uK,.985));}else if(uOr>3.5){float bu=mix(.36,.86,smoothstep(.20,.32,uZo.z)),t=pow(pow(abs(q.x),2.6)+pow(abs(q.y),2.6),1./2.6),an=uBo*smoothstep(.035,.012,abs(t-.97))*smoothstep(.34,.22,uZo.z);col=mix(gr,gr*mix(bu,1.22,z)+uTi*an*.95,uK);}luce=col*(.52+.12*a);col*=.56;float bo=smoothstep(.42,.72,mk);col*=bo;luce*=bo;alt=.05*l;rug=.62;`, ...(vera ? { aux: true, r: 0.55, env: 0.6 } : {}) }), M = maglia(geo, mat); M.userData.tinta = 'foto'; g.add(M);
  const punti = {}, Z = Object.fromEntries(c.parti.map((q) => { const z = c.foto.zone?.[q.id]; if (!z) return [q.id, corpo(T)]; const p = precisa(T, z); punti[q.id] = p.punto; return [q.id, p.z]; })), box = (q) => { const z = Z[q] || [bx0, by0, bx1, by1]; return new THREE.Box3(V(PX(z[0]), PY(z[3]), -prof * 0.5), V(PX(z[2]), PY(z[1]), prof * 0.5)); }, passo = processi(ctx, g, 2.4), acqua = ctx.tinta.clone(), cent = (z) => [(z[0] + z[2]) / 2, (z[1] + z[3]) / 2];
  return {
    gruppo: g, triangoli: vera ? vera.idx.length / 3 : nx * ny * 2, tinte: Object.fromEntries(['insieme', ...c.parti.map((q) => q.id)].map((q) => [q, ['foto']])),
    posa(S, t, v) { // ricopre: il colore sale dal basso e resta; scalda: prende tutta la zona insieme. Sull'intero vale la sagoma, senza bordo ovale
      Object.assign(muove, { x: 0, ruota: 0, scala: 1 }, sposta(S, t, alt * k, v, (v?.fl || {})['insieme allinea'])); { const ru = muove.ruota || 0, tondo = alt / larg > 0.72 && alt / larg < 1.4; M.position.set(muove.x || 0, muove.y, 0); M.rotation.set(0, tondo ? 0 : 0.85 * Math.sin(ru * 0.8), muove.gira - (tondo ? ru : 0)); M.scale.setScalar(muove.scala || 1); } let lieve = false; // un colore che la frase non dice e' solo una luce leggera
      { const cresce = v?.eventi?.some((e, i) => e === 'forma' && v.parti[i] === 'insieme'); U.uCr.value = cresce ? 1 - by1 + (by1 - by0) * fasce(S.pr['insieme forma'] ?? 0) : -1; } U.uBo.value = v?.piano === 'macro' ? 0 : 1; const sc = tintura(S.pr, /(scalda|raffredda|ricopre|accende|riempie|svuota)$/), livello = sc && /(riempie|svuota)$/.exec(sc[0])?.[1], id = sc ? sc[0].split(' ')[0] : S.acceso, z = Z[id] || (id === 'insieme' ? [bx0, by0, bx1, by1] : null), tutto = id === 'insieme'; U.uOr.value = livello || sc?.[0].endsWith('ricopre') ? (tutto ? 2 : 1) : !sc || sc[0].endsWith('accende') ? 4 : tutto ? 3 : 0; { const ric = sc?.[0].endsWith('ricopre'), fl = (livello || ric) && ctx.fluido?.(sc[0]); lieve = ric && !fl; U.uTi.value = sc?.[0].endsWith('raffredda') ? acqua.set('#3fa9ff') : fl || ric ? acqua.set(fl || '#ffffff') : ctx.tinta; U.uFl.value = livello ? 1 : 0; } U.uK.value = z ? (livello ? pieno(livello, sc[2] ? 1 : sc[1]) * (sc[2] ? sc[1] / sc[2] : 1) : sc ? sc[1] : S.forza) : 0; U.uLi.value = lieve ? 0.35 : 1; if (z) { const [x, y] = cent(z); U.uZo.value.set(x, y, Math.max(0.03, (z[2] - z[0]) / 2), Math.max(0.03, (z[3] - z[1]) / 2)); } passo(S, box, t, 0, 1.5, false, v, 0); },
    scatola: (q) => { const b = box(q); if (q === 'insieme') return b; const s = b.getSize(V()), m = b.getCenter(V()); return new THREE.Box3().setFromCenterAndSize(m, V(Math.max(s.x, 1.1), Math.max(s.y, 1.1), prof)); }, centraSu: (q) => (q === 'insieme' ? null : undefined),
    ancora(q) { const [x, y] = punti[q] || cent(Z[q] || [bx0, by0, bx1, by1]); return V(PX(x), PY(y), prof * (alt3(x, y) - 0.5) + 0.02).setY(PY(y) + muove.y); }, giri: vera ? [-25, 25] : [-17, 17], lontano: 1.34,
    vista({ parte, piano, lato, evento, mossa }) { if (parte === 'insieme' && ['solleva', 'cade', 'galleggia', 'spinge', 'allinea', 'scorre', 'orbita', 'gonfia', 'stringe'].includes(evento)) return { az: vera ? { fianco: 16, dietro: -14, tre_quarti: 11 }[lato] ?? 4 : 6, el: 2, riempie: evento === 'spinge' ? [0.7, 0.56] : ['scorre', 'orbita', 'gonfia'].includes(evento) ? [0.84, 0.46] : [0.86, 0.5] }; const az = vera ? (evento === 'sorvola' ? 4 : { davanti: 2, tre_quarti: 13, fianco: mossa === 'ferma' ? 25 : 19, dietro: mossa === 'ferma' ? -25 : -16, alto: 8, basso: -8 }[lato]) : { davanti: 2, tre_quarti: 9, fianco: 13, dietro: -13, alto: 6, basso: -6 }[lato], el = { alto: 9, basso: -7 }[lato] ?? 2; const r = parte === 'insieme' && evento === 'propaga' ? [0.62, 0.5] : parte === 'insieme' ? { intero: [0.92, 0.72], medio: [0.94, 0.84] }[piano] : Z[parte] ? diParte((Z[parte][2] - Z[parte][0]) / (bx1 - bx0), (Z[parte][3] - Z[parte][1]) / (by1 - by0), piano, evento) : null; return { az, el, ...(r ? { riempie: r } : {}) }; }, luci: vera ? { k: 1.15, env: 0.9 } : { k: 0.7, env: 0.7 }, libera() { T.f.dispose(); T.m.dispose(); },
  };
}

/** Altezza 0...1 in un punto della foto; fuori dalla sagoma vale il punto pieno piu' vicino. */
function altezza(T, u, v) {
  const x = Math.min(T.W - 1, Math.max(0, Math.round(((u - T.u0) * T.ar) / T.lato - 0.5))), y = Math.min(T.H - 1, Math.max(0, Math.round((v - T.v0) / T.lato - 0.5))); for (let r = 0; r < 60; r++) for (let b = -r; b <= r; b++) for (let a = -r; a <= r; a += Math.abs(b) === r ? 1 : Math.max(1, 2 * r)) { const p = x + a, q = y + b; if (p >= 0 && q >= 0 && p < T.W && q < T.H && T.A[q * T.W + p] >= 0.5) return T.Z[q * T.W + p]; } return 0.5;
}
/** Dalle celle della griglia alle misure della scena. */
function magliaVera(T, PX, PY, s) {
  const G = T.vera, n = G.aux.length, p = new Float32Array(n * 3), N = new Float32Array(n * 3), w = new Float32Array(n * 2), U = (x) => T.u0 + ((x + 0.5) * T.lato) / T.ar, W = (y) => T.v0 + (y + 0.5) * T.lato, g = new THREE.BufferGeometry();
  for (let i = 0; i < n; i++) { p[i * 3] = PX(U(G.pos[i * 3])); p[i * 3 + 1] = PY(W(G.pos[i * 3 + 1])); p[i * 3 + 2] = G.pos[i * 3 + 2] * s; N[i * 3] = G.nor[i * 3]; N[i * 3 + 1] = -G.nor[i * 3 + 1]; N[i * 3 + 2] = G.nor[i * 3 + 2]; w[i * 2] = U(G.uv[i * 2]); w[i * 2 + 1] = 1 - W(G.uv[i * 2 + 1]); }
  g.setAttribute('position', new THREE.BufferAttribute(p, 3)); g.setAttribute('normal', new THREE.BufferAttribute(N, 3)); g.setAttribute('uv', new THREE.BufferAttribute(w, 2)); g.setAttribute('aux', new THREE.Float32BufferAttribute(G.aux, 1)); g.setIndex(G.idx); return g;
}
/** Come il materiale delle foto, ma la forma e' vera: la luce e l'ombra le mette la scena, e il contorno e' gia' tagliato (niente scarti). vA = quanta luce arriva a fianchi e velo. */
/** Uno strato dopo l'altro, dal basso: ogni fascia sale e si ferma un attimo. */
const fasce = (k) => { const n = 7, x = 1 + clamp01(k) * (n - 1), i = Math.floor(x); return (i + smoothstep(0, 0.6, x - i)) / n + (k > 0.995 ? 0.05 : 0); };
const GLSL_VERA = `if(uCr>=0.&&vU.y>uCr)discard;vec3 f=max(vec3(0.),texture2D(uF,vU).rgb-uLu.z)*uLu.x;{float l0=max(1e-3,dot(f,vec3(.3,.55,.15)));f*=pow(min(l0,1.),uLu.y)/min(l0,1.);f=f/(1.+max(0.,l0-.75)*.7);}float l=dot(f,vec3(.3,.55,.15));vec2 q=(vec2(vU.x,1.-vU.y)-uZo.xy)/uZo.zw;float z=1.-smoothstep(.72,1.08,pow(pow(abs(q.x),2.6)+pow(abs(q.y),2.6),1./2.6));float riga=0.;if(uOr>1.5&&uOr<3.5)z=1.;if(uOr>.5&&uOr<2.5){float su=1.-uZo.y-uZo.w,li=su+2.1*uZo.w*uK+.03*(vn(vP*4.)-.5);riga=z*smoothstep(.022,.004,abs(vU.y-li));z*=smoothstep(li+.02,li-.02,vU.y);}float a=z*(uOr>.5&&uOr<2.5?step(.001,uK):uK);vec3 gr=mix(vec3(l),f,.8);col=mix(gr*(1.-.5*uK*uLi),uTi*(.04+1.05*l)+.10*l*l,a*.84*uLi);if(uFl>.5){col=mix(gr,uTi*(.30+.75*l),a*.62);col=mix(col,vec3(1.),riga*.8*step(.02,uK)*step(uK,.985));}else if(uOr>3.5){float bu=mix(.36,.86,smoothstep(.20,.32,uZo.z)),t=pow(pow(abs(q.x),2.6)+pow(abs(q.y),2.6),1./2.6),an=uBo*smoothstep(.035,.012,abs(t-.97))*smoothstep(.34,.22,uZo.z);col=mix(gr,gr*mix(bu,1.22,z)+uTi*an*.95,uK);}luce=col*(.13+.2*a)*vA*vA;col*=vA;alt=.03*l*step(.99,vA);rug=.55;`;

/** La stessa foto, piccola, come oggetto di uno schema: un pezzo solo, nello stile degli altri. */
const rilievo = (T) => (B) => {
  const [x0, y0, x1, y1] = T.box, ar = (x1 - x0) * T.ar / (y1 - y0), k = 2.2 / Math.max(ar, 1), w = ar * k, h = k, n = Math.round(Math.sqrt(6000 * ar)), nx = Math.min(110, Math.max(24, n)), ny = Math.min(110, Math.max(24, Math.round(6000 / nx))), g = new THREE.PlaneGeometry(1, 1, nx, ny), p = g.attributes.position, uv = g.attributes.uv, pr = 0.22 * Math.min(w, h) + 0.08;
  for (let i = 0; i < p.count; i++) { const u = lerp(x0, x1, uv.getX(i)), v = lerp(y1, y0, uv.getY(i)), a = Math.min(T.W - 1, Math.round(u * (T.W - 1))), b = Math.min(T.H - 1, Math.round(v * (T.H - 1))); p.setXYZ(i, (uv.getX(i) - 0.5) * w, (uv.getY(i) - 0.5) * h, pr * (T.Z[b * T.W + a] - 0.5)); uv.setXY(i, u, 1 - v); } g.computeVertexNormals(); B.p('f', g);
  /* da che parte sale: una rampa, una salita */ const col = (a, b) => { let n = 0, m = 0; for (let i = Math.round(a * T.W); i < b * T.W; i++) for (let j = 0; j < T.H; j++) { m++; if (T.A[j * T.W + i] > 0.5) n++; } return n / Math.max(1, m); }, q = (x1 - x0) / 4, d = col(x1 - q, x1) - col(x0, x0 + q);
  return { sale: Math.abs(d) > 0.12 ? Math.sign(d) : 0, gira: [-0.1, 0.02], u: { uF: { value: T.f }, uMk: { value: T.m }, uLu: { value: new THREE.Vector3(T.luce.k, T.luce.g, T.luce.n) } } };
};

/** Voce come quelle del catalogo, fatta dai dati di un video. */
export function voceCreata(c) {
  const pronte = {}, conFoto = c.via === 'schema' ? (c.schema.oggetti || []).map((o, i) => [i, o]).filter(([, o]) => o.foto) : [];
  if (c.via === 'schema') return { risorse: conFoto.length ? async () => { for (const [i, o] of conFoto) pronte[i] ||= rilievo(await caricaFoto(o)); } : undefined, scheda: schedaSchema(c), eventi: EV_SCHEMA, premetti: (S, k, v, p, e) => { if (k === 'pr') delete S.pr[p + ' ' + e]; }, stato0: () => statoSchema(c), scala: 1, crea: (ctx) => schematico(ctx, c, pronte) };
  if (c.via === 'disegno') { let F = null; return { scheda: schedaDisegno(c), eventi: EV_DISEGNI, premetti: (S, k, v, p, e) => { if (k === 'pr') delete S.pr[p + ' ' + e]; }, stato0: () => ({ pr: {} }), scala: 1, risorse: async () => { F = await caricaDisegni(c); }, crea: (ctx) => disegnato(ctx, c, F) }; }
  if (c.via === 'macchie') { let T = null; return { scheda: schedaMacchie(c), eventi: EV_MACCHIE, premetti: conPieno((S, k, v, p, e) => { if (k === 'pr') delete S.pr[p + ' ' + e]; else if (k in S) S[k] = v; }), stato0: () => ({ pr: {}, acceso: '', forza: 0 }), scala: 1, risorse: async () => { T ||= await caricaMacchie(c); }, crea: (ctx) => macchiato(ctx, c, T, processi) }; }
  let foto = null; return { scheda: schedaDi(c), eventi: EV, premetti: conPieno((S, k, v, p, e) => { if (k === 'pr') delete S.pr[p + ' ' + e]; else if (k in S) S[k] = v; }), stato0: () => ({ pr: {}, acceso: '', forza: 0, taglio: 0 }), scala: 1, risorse: c.via === 'foto' ? async () => { foto = await caricaFoto(c, true); } : undefined, crea: (ctx) => (c.via === 'foto' ? fotografato(ctx, c, foto) : scolpito(ctx, c)) };
}
const ID = /^[a-z][a-z0-9_]{0,39}$/, DOVE = ['base', 'sopra', 'sotto', 'davanti', 'dietro', 'lati', 'dentro', 'attorno'];
/** Solo le voci scritte nell'elenco: "constructor" e "toString" in un oggetto ci sono sempre, e passavano per una forma. */
const voce = (o, k) => typeof k === 'string' && Object.hasOwn(o, k), num = (x, a, b) => typeof x === 'number' && x >= a && x <= b, breve = (x, n) => typeof x === 'string' && x.length > 0 && x.length <= n, B64 = /^data:image\/(jpeg|png);base64,/;
/** Lati di una JPEG o PNG letti dall'intestazione, senza aprirla: 3 MB possono nascondere un'immagine da un miliardo di punti. null = non si capisce. */
export function lati(u) {
  let b; try { b = atob(u.slice(u.indexOf(',') + 1, u.indexOf(',') + 1 + 262144)); } catch { return null; } const c = (i) => b.charCodeAt(i), w = (i) => (c(i) << 8) | c(i + 1);
  if (b.startsWith('\x89PNG')) return b.length > 24 ? [w(16) * 65536 + w(18), w(20) * 65536 + w(22)] : null; if (c(0) !== 0xff || c(1) !== 0xd8) return null;
  for (let i = 2; i + 9 < b.length;) { if (c(i) !== 0xff) return null; const m = c(i + 1); if (m === 0xff) { i++; continue; } if (m >= 0xc0 && m <= 0xcf && ![0xc4, 0xc8, 0xcc].includes(m)) return [w(i + 7), w(i + 5)]; if (m === 0xda || w(i + 2) < 2) return null; i += 2 + w(i + 2); } return null;
}
const immagine = (u, max, tipo) => typeof u === 'string' && u.length <= max && B64.test(u) && (!tipo || u.startsWith(tipo)) && (() => { const l = lati(u); return Boolean(l) && l[0] >= 16 && l[1] >= 16 && l[0] * l[1] <= 5e6; })();
/** La profondita' e' un'immagine come le altre, con la stessa cornice della foto; `generata` e' un si' o un no. */
const guastiMappa = (f, tettoFoto, tetto) => { const E = [], c = (x) => x !== undefined && x !== null, R = (u) => { const [w, h] = lati(u); return w / h; }; if (c(f?.generata) && typeof f.generata !== 'boolean') E.push('generata non valida'); if (c(f?.profondita) && (!immagine(f.profondita, tetto) || !immagine(f.immagine, tettoFoto) || Math.abs(R(f.profondita) / R(f.immagine) - 1) > 0.04)) E.push('profondita\' non valida'); return E; };
/** Controllo dei dati: elenchi chiusi e tetti. [] = va bene. Non si ferma mai con un errore: dati storti sono un guasto come gli altri. */
export function guastiCreati(cr) {
  const E = [], no = (d, m) => E.push({ codice: 'creato_non_valido', dove: String(d).slice(0, 60), messaggio: m, livello: 'blocca' }); if (cr === undefined || cr === null) return E; if (typeof cr !== 'object' || Array.isArray(cr)) { no('creati', 'non e\' un elenco'); return E; } const N = Object.entries(cr); if (N.length > TETTI.creati) { no('creati', 'troppi soggetti creati'); return E; }
  for (const [n, c] of N) try {
    if (!ID.test(n) || !n.startsWith('creato_')) no(n, 'nome non valido'); if (!breve(c.nome, 60) || !breve(c.dice, 90) || !Array.isArray(c.parole) || c.parole.length > 12 || c.parole.some((w) => !breve(w, 40))) no(n, 'nome o parole non validi');
    if (!Array.isArray(c.parti) || c.parti.length > (c.via === 'schema' ? TETTO_PASSI : TETTI.pezzi) || c.parti.some((p) => !ID.test(p.id) || p.id === 'insieme' || !breve(p.dice, 60) || !Array.isArray(p.parole)) || new Set(c.parti.map((p) => p.id)).size !== c.parti.length) no(n, 'parti non valide');
    if (c.via === 'scultura') { const R = c.righe, v = new Set(); if (!Array.isArray(R) || R.length < 2 || R.length > TETTI.pezzi) { no(n, 'numero di righe'); continue; }
      for (const r of R) { if (!voce(FORME, r.forma) || !voce(COL, r.colore) || !voce(MAT, r.mat) || !ID.test(r.id) || v.has(r.id) || !DOVE.includes(r.dove) || (r.verso && (!Array.isArray(r.verso) || r.verso.length > 2 || r.verso.some((x) => !DOVE.includes(x)))) || !Array.isArray(r.m) || r.m.length !== 3 || r.m.some((x) => !num(x, 0.1, 110)) || !Number.isInteger(r.quante) || !num(r.quante, 1, TETTI.copie) || (r.motivo && !voce(MOT, r.motivo)) || (r.su && !v.has(r.su)) || (r.s && (!Array.isArray(r.s) || r.s.length > 9 || r.s.some((x) => !num(x, 0.1, 100))))) no(n + '.' + r.id, 'riga non valida'); v.add(r.id); }
    } else if (c.via === 'foto') { if (!immagine(c.foto?.immagine, TETTI.foto, 'data:image/jpeg') || !immagine(c.foto?.maschera, 8e5)) no(n, 'foto non valida'); for (const x of guastiMappa(c.foto, TETTI.foto, TETTI.profondita)) no(n, x); if (!c.foto?.credito && c.foto?.propria !== true && c.foto?.generata !== true) no(n, 'foto senza provenienza'); for (const [k, z] of Object.entries(c.foto?.zone || {})) if (!ID.test(k) || !Array.isArray(z) || z.length !== 4 || z.some((x) => !num(x, 0, 1)) || z[2] <= z[0] || z[3] <= z[1]) no(n, 'zona non valida'); } else if (c.via === 'schema') { for (const x of guastiSchema(c)) no(n, x); const F = (c.schema.oggetti || []).filter((o) => o?.foto !== undefined); if (F.length > 5) no(n, 'troppe foto'); for (const o of F) if (!immagine(o.foto?.immagine, TETTI.foto, 'data:image/jpeg') || !immagine(o.foto?.maschera, 8e5) || !o.foto?.credito && o.foto?.propria !== true && o.foto?.generata !== true || guastiMappa(o.foto, TETTI.foto, 9e5).length) no(n, 'foto non valida'); } else if (c.via === 'macchie') { for (const x of guastiMacchie(c)) no(n, x); } else if (c.via === 'disegno') { for (const x of guastiDisegno(c, immagine)) no(n, x); } else no(n, 'via sconosciuta');
  } catch { no(n, 'dati storti'); }
  return E;
}
