// Le cose che SUCCEDONO ai soggetti (non la camera che si muove): il sasso che scava il cratere, la luce che rimbalza nella neve. Ogni funzione va da k=0 (prima) a k=1 (dopo) e non ricorda niente.
import { THREE, V, maglia, istanze, palla, asta, alone, sposta, rumore, superficie } from './scienza-mat.js';
const G = THREE.Group, c01 = (x) => Math.min(1, Math.max(0, x)), esce = (x) => 1 - (1 - c01(x)) ** 3, TAU = Math.PI * 2;

/** Dove cade il sasso sulla sfera di raggio R (gradi) e quanto e' largo il cratere. `u` va nel materiale, `glsl` in fondo alla sua ricetta. */
export const IMPATTO = { az: 12, el: 6, largo: 0.27 };
export function impatto(R, K) {
  const a = IMPATTO.az * Math.PI / 180, e = IMPATTO.el * Math.PI / 180, n = V(Math.sin(a) * Math.cos(e), Math.sin(e), Math.cos(a) * Math.cos(e)), P = n.clone().multiplyScalar(R), r = IMPATTO.largo, uIk = { value: 1 }, u = { uIp: { value: P.clone() }, uIk };
  // conca, orlo rialzato, raggi chiari di polvere tutt'intorno: resta li' per sempre
  const glsl = `{float q=distance(vP,uIp)/(${r.toFixed(3)}*max(uIk,.001)),on=step(.001,uIk);vec3 z=vP-uIp;float an=atan(z.y,z.x),bo=q*(1.+.10*(fbm(vec3(cos(an)*2.4,sin(an)*2.4,3.))-.5));alt=mix(alt,alt*.25,on*(1.-smoothstep(.8,1.3,bo)));alt+=on*uIk*.075*((smoothstep(0.,1.,bo)-1.)*step(bo,1.)*1.5+.8*exp(-pow((bo-1.)*4.5,2.)));alt+=on*.02*exp(-pow(bo*5.,2.));float ra=on*exp(-max(0.,bo-1.)*1.15)*(.35+.85*smoothstep(.45,.75,fbm(vec3(cos(an)*5.,sin(an)*5.,bo*.5))));col=mix(col,vec3(.80,.78,.74),c01(ra)*.62*uIk);col=mix(col,vec3(.17,.16,.155),on*.65*(1.-smoothstep(.35,.86,bo)));}`.replace('c01(ra)', 'clamp(ra,0.,1.)');
  const g = new G(), t1 = V(0, 1, 0).cross(n).normalize(), t2 = n.clone().cross(t1).normalize(), da = n.clone().multiplyScalar(1).addScaledVector(t1, -0.55).addScaledVector(t2, 0.75).normalize();
  const sasso = maglia(sposta(new THREE.IcosahedronGeometry(1, 12), (v) => v.multiplyScalar(1 + 0.22 * rumore(v.x * 1.7, v.y * 1.7, v.z * 1.7) + 0.08 * rumore(v.x * 5, v.y * 5, v.z * 5))), K.M({ c: '#7a6a5c', r: 0.9, glsl: 'float f=fbm(vP*3.);col*=.6+.8*f;alt=.05*f;' })); g.add(sasso);
  const lampo = alone('#fff0c8', 1, 1); lampo.position.copy(P).addScaledVector(n, 0.05); lampo.material.depthTest = false; g.add(lampo); const N = 800, Q = Array.from({ length: N }, () => { const f = K.rnd() * TAU, s = 0.35 + 0.75 * K.rnd(), v = 0.3 + 0.75 * K.rnd() ** 1.6; return [Math.cos(f) * v, Math.sin(f) * v, v * s * 1.35, 0.004 + 0.012 * K.rnd() ** 4, 0.55 + 0.45 * K.rnd()]; }), sch = istanze(new THREE.IcosahedronGeometry(1, 0), K.M({ c: '#cbc4b8', r: 0.95, glsl: 'luce=vec3(.16,.13,.10);' }), N, () => {}, { colori: false }); g.add(sch);
  return { gruppo: g, u, glsl, punto: P, normale: n,
    colpo(k) {
      const T = 0.3, volo = c01(k / T), dopo = c01((k - T) / (1 - T)); sasso.visible = k < T; sasso.position.copy(P).addScaledVector(da, (1 - volo) * 2.6); sasso.rotation.set(volo * 3, volo * 2, 0); sasso.scale.setScalar(0.085); uIk.value = k >= 1 ? 1 : k < T ? 0 : esce(dopo * 3.2);
      const l = k < T || k >= 1 ? 0 : Math.max(0, 1 - dopo * 2.6); lampo.visible = l > 0; lampo.scale.setScalar(0.25 + 2.1 * l); lampo.material.opacity = Math.min(1, l * 1.4); sch.visible = k > T && k < 1;
      if (sch.visible) sch.userData.poni((i, o) => { const q = Q[i], t = c01(dopo / q[4]), h = q[2] * 1.9 * t * (1 - t); o.position.copy(P).addScaledVector(t1, q[0] * t).addScaledVector(t2, q[1] * t); const d = o.position.length(); o.position.multiplyScalar(R / d).addScaledVector(n, h); o.scale.setScalar(t >= 1 ? 0.0001 : q[3]); }, false);
    } };
}

/** Neve da vicino: tanti cristalli trasparenti; la luce bianca entra, rimbalza da uno all'altro ed esce in tutte le direzioni, ancora bianca. */
export function neve(p, K) {
  const g = new G(), N = 260, W = 1.55, H = 1.25, C = []; for (let i = 0; i < N; i++) { let b = null, bd = -1; for (let j = 0; j < 12; j++) { const x = (K.rnd() * 2 - 1) * W, y = (K.rnd() * 2 - 1) * H, z = -K.rnd() * 1.5; if (y > H * (0.72 + 0.2 * rumore(x * 1.4, 3, z))) continue; let d = 9; for (const q of C) d = Math.min(d, Math.hypot(x - q.x, y - q.y, z - q.z)); if (d > bd) { bd = d; b = V(x, y, z); } } if (b) C.push(b); }
  const R = C.map(() => [K.rnd() * TAU, K.rnd() * TAU, K.rnd() * TAU, 0.10 + 0.10 * K.rnd(), K.rnd() < 0.7 ? 0.22 : 1.5]), m = K.M({ c: '#eaf4ff', r: 0.14, lacca: 1, laccaR: 0.05, vetro: 0.30, rifra: 1.1, scrive: true, env: 1.5, glsl: 'alt=.03*vn(vP*4.+vII*9.);luce=vec3(.035,.05,.07);' });
  g.add(istanze(new THREE.CylinderGeometry(1, 1, 1, 6), m, C.length, (i, o) => { o.position.copy(C[i]); o.rotation.set(...R[i].slice(0, 3)); o.scale.set(R[i][3], R[i][3] * R[i][4], R[i][3]); }, { colori: false }));
  const rag = (w, k) => { const q = maglia(new THREE.CylinderGeometry(1, 1, 1, 12, 1), K.M({ c: '#ffffff', r: 1, somma: true, glsl: `luce=col*${k};` }), { cast: false, riceve: false, ordine: 4 }); q.material.depthTest = false; q.userData.w = w; q.visible = false; g.add(q); return q; };
  // sette strade: tutte entrano insieme dall'alto, poi ognuna rimbalza sui cristalli davanti ed esce dalla sua parte
  const davanti = C.filter((c) => c.z > -0.7 && Math.abs(c.x) < W * 0.8 && Math.abs(c.y) < H * 0.75), via = Array.from({ length: 7 }, (_, i) => { const a = -0.25 + (i / 6) * (Math.PI + 0.5), fuori = V(Math.cos(a) * 2.7, 0.15 + Math.sin(a) * 2.3, 0.7), L = [V(-1.5 + i * 0.05, 2.7, 0.6)]; let q = V(-0.15 + (i - 3) * 0.13, H * 0.62, -0.1); for (let j = 0; j < 5; j++) { let b = null, bd = 1e9; const s = j === 0 ? q : L.at(-1).clone().add(V((K.rnd() - 0.5) * 1.3 + Math.cos(a) * 0.25, j < 3 ? -0.35 * K.rnd() : 0.35 * K.rnd(), 0)); for (const c of davanti) { if (L.includes(c)) continue; const d = c.distanceTo(s); if (d < bd) { bd = d; b = c; } } L.push(b); } L.push(fuori); return L; });
  const T = via.map((L) => L.slice(1).map((b, j) => [rag(j ? 0.0055 : 0.008, 1.3), rag(j ? 0.02 : 0.028, 0.10), L[j], b])), urti = via.map((L) => L.slice(1, -1).map((c) => { const s = alone('#ffffff', 0.09, 0.7); s.position.copy(c); s.material.depthTest = false; s.visible = false; g.add(s); return s; }));
  const terra = maglia(superficie((u, v, q) => { const x = (u - 0.5) * 60, z = -30 + v * 36; q.set(x, -H - 0.05 + 0.9 * rumore(x * 0.16, 2, z * 0.16) * c01((-z - 1.5) / 6) + 0.05 * rumore(x, 5, z), z); }, 160, 120), K.M({ c: '#e4ebf3', lati: 2, r: 0.75, sss: '#cfe2ff', sssK: 0.2, glsl: 'float f=fbm(vP*2.2);col*=.86+.2*f;alt=.05*f+.012*vn(vP*22.);luce=vec3(.9)*step(.986,h31(floor(vP*42.)))*.35;' }), { cast: false, riceve: false }); terra.visible = false; g.add(terra);
  return { g, dim: [W * 1.02, H * 1.05, 0.6], mira: V(0, -0.02, -0.4), luce: { env: 1.05, key: 4 }, ancore: { cristalli: V(0.55, -0.35, 0), luce: V(-0.05, 0.6, 0) }, pezzi: { luce: T.flat().flatMap((q) => q.slice(0, 2)) }, anima() {},
    luogo(si) { terra.visible = si; },
    passo(k) { T.forEach((L, i) => { const nn = L.length, x = c01(k * 1.12 - i * 0.02) * nn; L.forEach(([a, b, p0, p1], j) => { const f = c01(x - j); for (const q of [a, b]) { q.visible = f > 0.001; if (f > 0.001) asta(q, p0, p0.clone().lerp(p1, f), q.userData.w); } if (urti[i][j]) urti[i][j].visible = x > j + 0.98; }); }); } };
}
void palla;
