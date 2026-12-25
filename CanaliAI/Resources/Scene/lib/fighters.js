// Campioni originali di CanaliAI: corpo, scheletro e mosse, tutto procedurale (nessun file, nessuna animazione esterna).
// Ogni campione ha nome, forma e colori SUOI: non rappresentano personaggi di altri. Gli stessi id sono in Agents/Storie.swift.
// Idee riprese da progetti aperti (nessun codice copiato): pose interpolate da una tabella di mosse e fermo sul colpo
// (liyupi/niulai-game, MIT), gambe che seguono il terreno (nirholas/three-ws-motion, Apache-2.0).
import { THREE, clamp01, lerp, ease } from './stage.js';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';

const C = (x) => new THREE.Color(x), TAU = Math.PI * 2;

/** el = elemento (forma del colpo a distanza), c = colore principale, d = scuro, e = dettaglio, g = luce; h = altezza, w = corporatura. */
export const FIGHTERS = {
  zefira: { name: 'Zefira', el: 'vento', c: '#e9f3ea', d: '#1f5f63', e: '#f2795c', g: '#9ff5dc', h: 1.0, w: 0.86 },
  basalto: { name: 'Basalto', el: 'pietra', c: '#565b66', d: '#2b2e36', e: '#7d8490', g: '#ff7a2a', h: 1.08, w: 1.42 },
  lumen: { name: 'Lumen', el: 'luce', c: '#f1e7cf', d: '#39407a', e: '#c9a25a', g: '#ffe07a', h: 1.1, w: 0.92 },
  ottone: { name: 'Ottone', el: 'ingranaggi', c: '#c68a3e', d: '#4a3323', e: '#4fa08c', g: '#8ff0d0', h: 0.98, w: 1.22 },
  marea: { name: 'Marea', el: 'acqua', c: '#3a7bd0', d: '#1b2f66', e: '#c6a3f2', g: '#66e6ff', h: 1.03, w: 0.94 },
  felce: { name: 'Felce', el: 'foglie', c: '#8a6a45', d: '#4a3827', e: '#58a848', g: '#c9f56a', h: 1.06, w: 1.0 },
  cenere: { name: 'Cenere', el: 'fuoco', c: '#4a4348', d: '#262226', e: '#b8a99c', g: '#ff5a30', h: 1.02, w: 1.04 },
  notturna: { name: 'Notturna', el: 'ombra', c: '#6b4fa3', d: '#251c44', e: '#d8d2ea', g: '#c58bff', h: 1.05, w: 0.88 },
};

// ---------------------------------------------------------------- corpo
/** Corpo articolato: { root, set(posa), hand(lato), parts }. Guarda verso +z; alto circa 1.9 * h. */
export function buildFighter(id) {
  const F = FIGHTERS[id] || FIGHTERS.zefira, w = F.w, root = new THREE.Group(), body = new THREE.Group(), tick = []; root.add(body); body.scale.setScalar(F.h);
  const phy = (color, rough = 0.5, metal = 0) => new THREE.MeshStandardMaterial({ color, roughness: rough, metalness: metal, envMapIntensity: 1.1 });
  const met = id === 'ottone' ? 0.85 : 0, M = { c: phy(F.c, met ? 0.32 : 0.55, met), d: phy(F.d, 0.6), e: phy(F.e, 0.45, met * 0.5), g: new THREE.MeshBasicMaterial({ color: C(F.g).multiplyScalar(1.6), fog: false }) };
  for (const k in M) M[k].emissiveIntensity = 1;
  const put = (parent, geo, m, x = 0, y = 0, z = 0, r = [0, 0, 0], s = [1, 1, 1]) => { const o = new THREE.Mesh(geo, M[m]); o.position.set(x, y, z); o.rotation.set(...r); o.scale.set(...s); o.castShadow = m !== 'g'; o.receiveShadow = m !== 'g'; parent.add(o); return o; };
  const J = (parent, x, y, z) => { const g = new THREE.Group(); g.position.set(x, y, z); parent.add(g); return g; };
  const box = (a, b, c, r = 0.05) => new RoundedBoxGeometry(a, b, c, 3, Math.min(r, Math.min(a, b, c) * 0.45)), sph = (r) => new THREE.SphereGeometry(r, 24, 16), cone = (r, h, n = 20) => new THREE.ConeGeometry(r, h, n), cyl = (a, b, h, n = 20) => new THREE.CylinderGeometry(a, b, h, n);
  /** Segmento affusolato che scende lungo -y. */
  const limb = (parent, a, b, len, m) => { put(parent, new THREE.LatheGeometry([[0.001, 0.02], [a * 0.8, 0], [a, -len * 0.22], [lerp(a, b, 0.7), -len * 0.65], [b, -len * 0.94], [0.001, -len]].reverse().map(([x, y]) => new THREE.Vector2(x, y)), 20), m); };

  const hips = J(body, 0, 0.98, 0), spine = J(hips, 0, 0.08, 0), chest = J(spine, 0, 0.26, 0), neck = J(chest, 0, 0.3, 0);
  put(hips, box(0.32 * w, 0.2, 0.22 * w, 0.08), 'd'); put(spine, sph(0.15), 'd', 0, 0.1, 0, [0, 0, 0], [w, 1.25, 0.8 * w]);
  if (id === 'ottone') { put(chest, sph(0.29), 'c', 0, 0.04, 0, [0, 0, 0], [1, 1.02, 0.86]); put(chest, new THREE.TorusGeometry(0.285, 0.025, 10, 40), 'e', 0, 0.02, 0, [Math.PI / 2, 0, 0], [1, 0.86, 1]); }
  else put(chest, box(0.44 * w, 0.36, 0.26 * w, 0.1), 'c', 0, 0.07, 0);
  put(neck, cyl(0.055, 0.065, 0.12), 'd', 0, 0.02, 0);
  const head = J(neck, 0, 0.17, 0), arm = {}, leg = {};
  for (const [k, sx] of [['L', 1], ['R', -1]]) {
    const sh = J(chest, sx * (0.25 * w + 0.03), 0.17, 0), el = J(sh, 0, -0.31, 0), ha = J(el, 0, -0.29, 0);
    put(sh, sph(0.085 * Math.sqrt(w)), 'e'); limb(sh, 0.07 * w, 0.052 * w, 0.31, 'd'); put(el, sph(0.055 * w), 'e'); limb(el, 0.064 * w, 0.045 * w, 0.29, 'c'); put(ha, box(0.105 * w, 0.12, 0.12 * w, 0.045), 'e', 0, -0.04, 0);
    const hi = J(hips, sx * 0.105 * w, -0.06, 0), kn = J(hi, 0, -0.44, 0), fo = J(kn, 0, -0.42, 0);
    limb(hi, 0.098 * w, 0.068 * w, 0.44, 'd'); put(kn, sph(0.07 * w), 'e'); limb(kn, 0.08 * w, 0.05 * w, 0.42, 'c'); put(fo, box(0.115 * w, 0.09, 0.27, 0.04), 'd', 0, -0.015, 0.055);
    arm[k] = { sh, el, ha }; leg[k] = { hi, kn, fo };
  }
  // ---- segni particolari: la sagoma si riconosce anche da lontano
  const fore = (fn) => { fn(arm.L, 1); fn(arm.R, -1); };
  switch (id) {
    case 'zefira': {
      put(head, sph(0.135), 'c', 0, 0.04, 0, [0, 0, 0], [0.86, 1.18, 0.95]); put(head, box(0.02, 0.17, 0.02, 0.008), 'g', 0, 0.05, 0.128);
      for (let i = 0; i < 3; i++) put(head, cone(0.045, 0.42 - i * 0.07), 'e', 0, 0.2 - i * 0.09, -0.16 - i * 0.03, [-1.15 - i * 0.35, 0, 0], [0.45, 1, 1.2]);
      fore((a) => put(a.el, cone(0.07, 0.24), 'e', 0, -0.1, -0.09, [-2.5, 0, 0], [0.3, 1, 1]));
      ribbons(chest, 2, 0.95, 0.09, 'e'); break; }
    case 'basalto': {
      put(head, new THREE.CylinderGeometry(0.13, 0.17, 0.24, 6), 'c', 0, -0.02, 0.02); put(head, box(0.18, 0.03, 0.03, 0.01), 'g', 0, 0.02, 0.145);
      const hex = (p, r, h, x, y, z, rz) => put(p, new THREE.CylinderGeometry(r, r, h, 6), 'c', x, y, z, [0, 0, rz]);
      for (const s of [1, -1]) { hex(chest, 0.11, 0.42, s * 0.36, 0.28, 0, -s * 0.35); hex(chest, 0.085, 0.3, s * 0.48, 0.2, 0.05, -s * 0.55); hex(chest, 0.08, 0.34, s * 0.27, 0.36, -0.1, -s * 0.15); }
      put(chest, new THREE.OctahedronGeometry(0.09), 'g', 0, 0.08, 0.18, [0, 0, 0], [1, 1.4, 0.5]); fore((a) => hex(a.el, 0.115, 0.26, 0, -0.17, 0, 0)); for (const k of ['L', 'R']) hex(leg[k].kn, 0.13, 0.28, 0, -0.24, 0, 0); break; }
    case 'lumen': {
      put(head, sph(0.16), 'g', 0, 0.09, 0, [0, 0, 0], [0.9, 1.05, 0.9]); for (let i = -2; i <= 2; i++) put(head, new THREE.TorusGeometry(0.155 * Math.cos(i * 0.5), 0.012, 8, 32), 'e', 0, 0.09 + i * 0.066, 0, [Math.PI / 2, 0, 0]);
      put(head, cyl(0.06, 0.12, 0.06), 'd', 0, 0.28, 0); put(head, new THREE.TorusGeometry(0.05, 0.012, 8, 20), 'e', 0, 0.36, 0);
      put(hips, new THREE.CylinderGeometry(0.17, 0.36, 0.56, 14, 1, true), 'd', 0, -0.24, 0).material.side = THREE.DoubleSide; put(chest, new THREE.TorusGeometry(0.17, 0.03, 10, 30), 'e', 0, 0.24, 0, [Math.PI / 2, 0, 0]); break; }
    case 'ottone': {
      put(head, cyl(0.15, 0.17, 0.2, 28), 'c', 0, 0.02, 0); put(head, sph(0.15), 'c', 0, 0.12, 0, [0, 0, 0], [1, 0.55, 1]); put(head, new THREE.TorusGeometry(0.075, 0.022, 10, 28), 'e', 0, 0.04, 0.155); put(head, cyl(0.06, 0.06, 0.03, 24), 'g', 0, 0.04, 0.155, [Math.PI / 2, 0, 0]);
      const key = J(chest, 0, 0.05, -0.28); put(key, cyl(0.025, 0.025, 0.18), 'e', 0, 0, -0.04, [Math.PI / 2, 0, 0]); for (const s of [1, -1]) put(key, new THREE.TorusGeometry(0.085, 0.024, 8, 24), 'e', s * 0.1, 0, -0.14); tick.push((t) => { key.rotation.z = t * 1.6; });
      put(chest, cyl(0.04, 0.05, 0.26), 'e', 0.17, 0.3, -0.12, [0, 0, -0.2]); break; }
    case 'marea': {
      put(head, sph(0.14), 'c', 0, 0.03, 0, [0, 0, 0], [0.85, 1.05, 1.1]); put(head, new THREE.CylinderGeometry(0.3, 0.3, 0.025, 24, 1, false, 0, Math.PI), 'e', 0, 0.08, -0.05, [0, 0, Math.PI / 2], [1, 1, 0.8]);
      for (const s of [1, -1]) { put(head, sph(0.03), 'g', s * 0.075, 0.05, 0.12); for (let i = 0; i < 3; i++) put(chest, sph(0.018), 'g', s * (0.06 + i * 0.045), 0.16 - i * 0.05, 0.128); }
      fore((a, s) => put(a.el, new THREE.CylinderGeometry(0.2, 0.2, 0.02, 20, 1, false, 0, Math.PI), 'e', s * 0.03, -0.14, -0.03, [0, 0, Math.PI / 2], [1, 1, 0.8])); for (const k of ['L', 'R']) put(leg[k].kn, new THREE.CylinderGeometry(0.17, 0.17, 0.02, 20, 1, false, 0, Math.PI), 'e', 0, -0.2, -0.03, [0, 0, Math.PI / 2], [1, 1, 0.8]); break; }
    case 'felce': {
      put(head, new THREE.DodecahedronGeometry(0.15), 'c', 0, 0.02, 0, [0.2, 0.3, 0], [0.85, 1.15, 0.9]); for (const s of [1, -1]) { put(head, box(0.05, 0.022, 0.02, 0.008), 'g', s * 0.055, 0.04, 0.128, [0, 0, s * 0.35]); const b = J(head, s * 0.07, 0.13, 0); put(b, cyl(0.012, 0.024, 0.3), 'c', s * 0.07, 0.12, 0, [0, 0, -s * 0.55]); put(b, cyl(0.008, 0.016, 0.18), 'c', s * 0.18, 0.21, 0, [0, 0, -s * 1.2]); put(b, sph(0.045), 'e', s * 0.26, 0.24, 0, [0, 0, 0], [1.3, 0.4, 0.8]); put(b, sph(0.05), 'e', s * 0.15, 0.27, 0, [0, 0, 0], [0.5, 1.4, 0.8]); }
      for (let i = 0; i < 11; i++) { const a = (i / 11) * TAU; put(chest, sph(0.12), 'e', Math.sin(a) * 0.2, 0.2 - (i % 2) * 0.09, Math.cos(a) * 0.13, [Math.cos(a) * 0.65, 0, -Math.sin(a) * 0.65], [0.55, 1.35, 0.2]); } break; }
    case 'cenere': {
      put(head, sph(0.14), 'd', 0, 0.02, 0, [0, 0, 0], [0.9, 1.1, 0.95]); put(head, box(0.17, 0.028, 0.03, 0.01), 'g', 0, 0.045, 0.12); put(head, new THREE.TorusGeometry(0.13, 0.03, 10, 28), 'e', 0, 0.12, -0.01, [Math.PI / 2 - 0.25, 0, 0]);
      const fl = []; for (let i = 0; i < 5; i++) { const f = put(head, cone(0.055 - Math.abs(i - 2) * 0.008, 0.3), 'g', (i - 2) * 0.045, 0.24, -0.02 - Math.abs(i - 2) * 0.02, [-0.35, 0, -(i - 2) * 0.16]); f.geometry.translate(0, 0.08, 0); f.position.y -= 0.09; fl.push(f); } tick.push((t) => fl.forEach((f, i) => { f.scale.y = 0.85 + 0.35 * Math.sin(t * (11 + i * 2.3) + i * 2); f.rotation.x = -0.35 + 0.15 * Math.sin(t * 7 + i); }));
      put(chest, new THREE.TorusGeometry(0.1, 0.018, 8, 24), 'g', 0, 0.09, 0.14); fore((a) => put(a.el, new THREE.TorusGeometry(0.07, 0.016, 8, 24), 'g', 0, -0.2, 0, [Math.PI / 2, 0, 0])); break; }
    default: {
      put(head, sph(0.13), 'd', 0, 0.03, 0, [0, 0, 0], [0.9, 1.15, 0.95]); for (const s of [1, -1]) put(head, sph(0.026), 'g', s * 0.05, 0.05, 0.112, [0, 0, s * 0.5], [1.5, 0.6, 0.5]);
      put(head, new THREE.TorusGeometry(0.2, 0.035, 10, 40, Math.PI * 1.15), 'e', 0, 0.2, -0.02, [0, 0, Math.PI * 0.925 + 0.0]); const halo = put(chest, new THREE.TorusGeometry(0.42, 0.016, 8, 60), 'g', 0, 0.16, -0.24); tick.push((t) => { halo.rotation.set(Math.sin(t * 0.9) * 0.14, Math.cos(t * 0.7) * 0.14, 0); });
      ribbons(chest, 1, 0.8, 0.34, 'd'); }
  }
  /** Nastri di stoffa: ondeggiano con il tempo e con la velocita' (funzione pura, nessuna fisica). */
  function ribbons(parent, n, len, width, m) {
    const N = 12; for (let k = 0; k < n; k++) {
      const g = new THREE.PlaneGeometry(width, len, 1, N), o = new THREE.Mesh(g, M[m].clone()); o.material.side = THREE.DoubleSide; o.castShadow = true; o.position.set(n > 1 ? (k - 0.5) * 0.16 : 0, 0.18, -0.14); parent.add(o);
      const p = g.attributes.position; tick.push((t, v = 0) => { for (let i = 0; i <= N; i++) { const q = i / N, a = 0.35 + 0.5 * q + clamp01(Math.abs(v) * 0.25) * 0.8; for (const j of [0, 1]) { const x = (j - 0.5) * width * (1 - (n > 1 ? 0.45 * q : -0.35 * q)); p.setXYZ(i * 2 + j, x + Math.sin(t * 3.1 + q * 4 + k * 2) * 0.05 * q, -q * len * Math.cos(a), -q * len * Math.sin(a) + Math.sin(t * 5 + q * 6 + k) * 0.05 * q); } } p.needsUpdate = true; g.computeVertexNormals(); });
    }
  }
  root.traverse((o) => { o.frustumCulled = false; });

  const v = new THREE.Vector3(), low = () => { let m = 9; for (const k of ['L', 'R']) { leg[k].fo.getWorldPosition(v); m = Math.min(m, v.y); } hips.getWorldPosition(v); return Math.min(m - 0.06 * F.h, v.y - 0.13 * F.h); };
  return {
    root, F, height: 1.92 * F.h, chest, head, mats: M,
    /** Mette la posa; se `air` e' 0 il piede (o il bacino, a terra) piu' basso tocca il pavimento. */
    set(p, t, speed = 0) {
      body.position.set(0, 0, 0); body.rotation.set(p.pitch, p.yaw, p.roll); hips.rotation.set(p.lean, 0, 0); spine.rotation.set(p.bend * 0.5, p.twist * 0.5, p.side); chest.rotation.set(p.bend * 0.5, p.twist * 0.5, 0); neck.rotation.set(p.nod, p.look, 0);
      for (const [k, s] of [['L', 1], ['R', -1]]) { arm[k].sh.rotation.set(-p['s' + k], 0, s * p['o' + k], 'ZXY'); arm[k].el.rotation.set(-p['e' + k], 0, -s * p['i' + k]); leg[k].hi.rotation.set(-p['h' + k] - p.lean * 0.6, 0, s * p['a' + k]); leg[k].kn.rotation.x = p['k' + k]; leg[k].fo.rotation.x = p['h' + k] - p['k' + k] + p.lean * -0.4 + p['f' + k]; }
      tick.forEach((f) => f(t, speed)); root.updateMatrixWorld(true);
      body.position.y = (-(low() - root.position.y)) * (1 - p.air); root.updateMatrixWorld(true);
    },
    hand: (k, out) => arm[k].ha.getWorldPosition(out), core: (out) => chest.getWorldPosition(out),
    /** Lampo di chi e' colpito: schiarisce tutto il corpo per un istante. */
    flash(k, color) { for (const m of ['c', 'd', 'e']) { M[m].emissive.set(color); M[m].emissiveIntensity = k; } },
  };
}

// ---------------------------------------------------------------- pose (radianti; "s" spalla avanti, "o" braccio in fuori, "e" gomito, "i" avambraccio in dentro, "h" coscia avanti, "a" gamba in fuori, "k" ginocchio, "f" punta)
const ZERO = { pitch: 0, yaw: 0, roll: 0, lean: 0, bend: 0, twist: 0, side: 0, nod: 0, look: 0, air: 0, sL: 0, oL: 0.12, eL: 0.2, iL: 0, sR: 0, oR: 0.12, eR: 0.2, iR: 0, hL: 0, aL: 0.05, kL: 0.05, fL: 0, hR: 0, aR: 0.05, kR: 0.05, fR: 0 };
const pose = (o) => ({ ...ZERO, ...o });
const STAND = pose({ sL: 0.08, eL: 0.25, sR: 0.05, eR: 0.25, aL: 0.1, aR: 0.1 });
const GUARD = pose({ lean: 0.12, bend: 0.12, twist: 0.35, nod: -0.1, look: -0.3, sL: 0.95, oL: 0.18, eL: 1.55, iL: 0.15, sR: 0.65, oR: 0.22, eR: 2.0, iR: 0.25, hL: 0.5, aL: 0.12, kL: 0.55, hR: -0.28, aR: 0.16, kR: 0.5 });
const g = (o) => ({ ...GUARD, ...o });
const BLOCK = g({ bend: 0.3, twist: 0.1, nod: 0.25, look: 0, sL: 1.35, eL: 1.9, iL: 0.55, sR: 1.3, eR: 1.95, iR: 0.55, hL: 0.6, kL: 0.85, hR: -0.35, kR: 0.75 });
const DOWN = pose({ pitch: -1.5, air: 0, sL: 0.3, oL: 1.2, eL: 0.3, sR: 0.2, oR: 1.3, eR: 0.4, hL: 0.35, kL: 0.6, hR: 0.05, kR: 0.15, nod: 0.15 });
const KNEEL = pose({ lean: 0.2, bend: 0.45, nod: 0.45, sL: 0.7, eL: 0.6, sR: 0.25, eR: 0.5, hL: 1.45, kL: 1.5, hR: -0.1, kR: 1.75, fR: 0.5 });
const WIN = pose({ bend: -0.15, nod: -0.25, sR: 2.75, oR: 0.2, eR: 0.35, sL: -0.1, oL: 0.55, eL: 1.35, iL: 0.7, aL: 0.18, aR: 0.18 });
const CHARGE = pose({ lean: 0.15, bend: -0.1, sL: -0.3, oL: 0.7, eL: 1.2, sR: -0.3, oR: 0.7, eR: 1.2, hL: 0.35, aL: 0.25, kL: 0.65, hR: -0.1, aR: 0.25, kR: 0.45, nod: -0.2 });

/** Mosse: [secondi rispetto al colpo, posa]. Il colpo arriva sempre a 0, cosi' suoni e lampi cadono nello stesso istante. */
export const MOVES3D = {
  pugno: { reach: 0.92, keys: [[-0.5, GUARD], [-0.22, g({ twist: 0.85, sR: 0.05, oR: 0.35, eR: 2.0, hL: 0.7, kL: 0.8 })], [0, g({ lean: 0.22, twist: -0.75, look: 0.6, sR: 1.6, oR: 0.05, eR: 0.08, iR: 0, sL: 0.5, eL: 2.0, hL: 0.85, kL: 0.75, hR: -0.6, kR: 0.25 })], [0.14, g({ lean: 0.22, twist: -0.7, look: 0.6, sR: 1.55, eR: 0.15, sL: 0.5, eL: 2.0, hL: 0.8, kL: 0.75, hR: -0.55, kR: 0.3 })], [0.45, GUARD]] },
  montante: { reach: 0.72, keys: [[-0.6, GUARD], [-0.24, g({ lean: 0.4, bend: 0.4, twist: 0.7, sR: -0.35, eR: 1.2, hL: 1.0, kL: 1.5, hR: 0.1, kR: 1.4 })], [0, g({ lean: -0.05, bend: -0.25, twist: -0.6, look: 0.4, nod: -0.4, sR: 2.45, oR: 0.05, eR: 0.7, sL: 0.1, eL: 1.4, hL: 0.3, kL: 0.2, hR: -0.2, kR: 0.1, fR: 0.5 })], [0.25, g({ bend: -0.25, twist: -0.6, nod: -0.4, sR: 2.7, eR: 0.5, sL: 0.1, eL: 1.2, hL: 0.15, kL: 0.15, hR: -0.1, kR: 0.4 })], [0.6, GUARD]] },
  calcio: { reach: 1.12, keys: [[-0.5, GUARD], [-0.2, g({ twist: 0.5, hR: 1.35, kR: 1.9, aR: 0.2, sL: 0.6, oL: 0.6, sR: 0.2, oR: 0.6, hL: 0.05, kL: 0.3 })], [0, g({ lean: -0.35, bend: 0.1, twist: -0.3, hR: 1.85, kR: 0.08, fR: -0.5, sL: 0.5, oL: 0.8, eL: 0.8, sR: -0.5, oR: 0.6, eR: 0.7, hL: 0.05, kL: 0.2 })], [0.15, g({ lean: -0.35, twist: -0.3, hR: 1.8, kR: 0.15, sL: 0.5, oL: 0.8, eL: 0.8, sR: -0.5, oR: 0.6, hL: 0.05, kL: 0.25 })], [0.5, GUARD]] },
  giravolta: { reach: 1.1, keys: [[-0.6, GUARD], [-0.28, g({ yaw: 1.6, lean: 0.1, hR: 0.6, kR: 1.4, sL: 0.6, oL: 0.9, eL: 1.0, sR: 0.3, oR: 0.8, hL: 0.1, kL: 0.5 })], [0, g({ yaw: 6.0, lean: -0.3, side: 0.2, hR: 1.75, aR: 0.35, kR: 0.05, fR: -0.4, sL: 0.3, oL: 1.1, eL: 0.4, sR: -0.3, oR: 1.0, eR: 0.4, hL: 0.05, kL: 0.15 })], [0.2, g({ yaw: 6.6, lean: -0.2, hR: 1.3, aR: 0.4, kR: 0.4, sL: 0.3, oL: 1.0, sR: -0.2, oR: 0.8, hL: 0.05, kL: 0.3 })], [0.55, g({ yaw: TAU })]] },
  // chi vola parte dall'alto e arriva con il pugno teso
  picchiata: { reach: 0.95, fly: 1.7, keys: [[-1.0, GUARD], [-0.62, pose({ air: 1, lean: 0.1, bend: -0.2, sL: -0.3, oL: 0.8, sR: 0.2, oR: 0.5, eR: 1.6, hL: 0.5, kL: 1.1, hR: -0.2, kR: 0.8 })], [-0.2, pose({ air: 0.9, pitch: 0.9, nod: -0.6, sR: 2.7, eR: 0.1, sL: -0.4, oL: 0.4, hL: -0.1, kL: 0.3, hR: -0.35, kR: 0.4, fL: 0.7, fR: 0.7 })], [0, pose({ air: 0.4, pitch: 0.55, nod: -0.4, sR: 2.1, eR: 0.05, sL: -0.4, oL: 0.4, hL: 0.7, kL: 0.9, hR: -0.35, kR: 0.5 })], [0.25, g({ lean: 0.5, bend: 0.3, sR: 1.0, eR: 0.4, hL: 1.2, kL: 1.5, hR: -0.1, kR: 1.4 })], [0.65, GUARD]] },
  // colpo a distanza: carica con le mani al fianco, poi spinge in avanti
  energia: { ranged: true, keys: [[-1.0, GUARD], [-0.72, g({ twist: 0.95, look: -0.7, sL: 0.35, eL: 1.55, iL: 0.7, sR: -0.25, eR: 1.6, iR: 0.2, hL: 0.8, kL: 0.95, hR: -0.35, kR: 0.8 })], [-0.26, g({ lean: 0.2, twist: 1.05, look: -0.8, sL: 0.3, eL: 1.6, iL: 0.7, sR: -0.35, eR: 1.65, hL: 0.9, kL: 1.1, hR: -0.4, kR: 0.9 })], [-0.14, g({ lean: 0.22, twist: 0, look: 0, sL: 1.62, eL: 0.1, oL: 0, iL: 0.1, sR: 1.62, eR: 0.1, oR: 0, iR: 0.1, hL: 0.9, kL: 0.8, hR: -0.6, kR: 0.3 })], [0.3, g({ lean: 0.18, twist: 0, look: 0, sL: 1.6, eL: 0.12, oL: 0, iL: 0.1, sR: 1.6, eR: 0.12, oR: 0, iR: 0.1, hL: 0.85, kL: 0.8, hR: -0.55, kR: 0.3 })], [0.65, GUARD]] },
};
/** Cosa fa chi riceve il colpo. */
export const REACT = {
  colpo: { back: 0.45, keys: [[-0.02, GUARD], [0.08, g({ lean: -0.3, bend: -0.4, twist: -0.5, nod: -0.55, look: 0.5, sL: 0.3, oL: 0.7, eL: 0.9, sR: 0.1, oR: 0.9, eR: 0.8, hL: 0.7, kL: 0.5, hR: -0.35, kR: 0.7 })], [0.22, g({ lean: -0.1, bend: 0.25, nod: 0.3, sL: 0.6, eL: 1.2, sR: 0.4, eR: 1.4, hR: -0.5, kR: 0.7 })], [0.5, GUARD]] },
  parata: { back: 0.18, keys: [[-0.3, GUARD], [-0.08, BLOCK], [0.05, { ...BLOCK, bend: 0.42, lean: -0.05 }], [0.25, BLOCK], [0.5, GUARD]] },
  schiva: { back: 0.25, side: 0.75, keys: [[-0.32, GUARD], [-0.04, g({ side: -0.5, lean: 0.25, bend: 0.3, twist: 0.6, hL: 0.9, aL: 0.35, kL: 1.3, hR: 0.1, aR: 0.4, kR: 1.0 })], [0.2, g({ side: -0.35, lean: 0.2, hL: 0.8, aL: 0.3, kL: 1.1, hR: 0, aR: 0.3, kR: 0.8 })], [0.5, GUARD]] },
  // colpo finale: vola all'indietro, cade e resta a terra (di piu' non serve: niente sangue, niente ferite)
  ko: { back: 1.35, up: 0.7, keys: [[-0.02, GUARD], [0.07, pose({ air: 0.6, pitch: -0.3, bend: 0.5, nod: 0.3, sL: 1.2, eL: 0.4, sR: 1.2, eR: 0.4, hL: 0.8, kL: 0.4, hR: 0.6, kR: 0.4 })], [0.32, pose({ air: 1, pitch: -1.0, bend: 0.25, sL: 1.5, oL: 0.5, eL: 0.3, sR: 1.4, oR: 0.6, eR: 0.3, hL: 0.7, kL: 0.5, hR: 0.35, kR: 0.5 })], [0.62, { ...DOWN, air: 0.1 }], [0.78, { ...DOWN, pitch: -1.42, hL: 0.6, hR: 0.3 }], [0.95, DOWN]] },
};
export const STILL = { guardia: GUARD, ferma: STAND, vittoria: WIN, ginocchio: KNEEL, carica: CHARGE, terra: DOWN };

export const mix = (a, b, k) => { if (k <= 0) return a; if (k >= 1) return b; const o = {}; for (const q in ZERO) o[q] = lerp(a[q], b[q], k); return o; };
/** Posa a `d` secondi dal colpo: il pugno accelera verso il bersaglio e poi rientra piano. */
export function sample(keys, d) {
  if (d <= keys[0][0]) return keys[0][1]; if (d >= keys.at(-1)[0]) return keys.at(-1)[1];
  let i = 0; while (d > keys[i + 1][0]) i++; const [a, p] = keys[i], [b, q] = keys[i + 1], k = (d - a) / (b - a); return mix(p, q, b === 0 ? k * k * (1.6 - 0.6 * k) : ease.inOutSine(k));
}
/** Respiro e molleggio: nessuno resta immobile. */
export function alive(p, t, k = 1) { const s = Math.sin(t * 4.2), o = { ...p }; o.bend += 0.035 * s * k; o.kL += 0.07 * (1 + s) * k; o.kR += 0.07 * (1 + s) * k; o.hL += 0.035 * (1 + s) * k; o.hR += 0.035 * (1 + s) * k; o.sL += 0.05 * Math.sin(t * 4.2 + 0.7) * k; o.sR += 0.05 * Math.sin(t * 4.2 + 1.2) * k; return o; }
/** Corsa: una sola fase guida tutto, `speed` in unita' al secondo. */
export function run(t, speed = 4.4) {
  const f = t * speed * 2.05, s = Math.sin(f), c = Math.cos(f);
  return pose({ lean: 0.24, bend: 0.12, nod: -0.25, twist: s * 0.3, air: 0.0, hL: 0.25 + s * 0.85, kL: 0.35 + Math.max(0, -c) * 0 + Math.max(0, Math.sin(f + 1.9 + Math.PI)) * 1.55, hR: 0.25 - s * 0.85, kR: 0.35 + Math.max(0, Math.sin(f + 1.9)) * 1.55, sL: 0.1 - s * 0.95, eL: 1.6, sR: 0.1 + s * 0.95, eR: 1.6, oL: 0.1, oR: 0.1 });
}
export function fly(t) { const s = Math.sin(t * 2.4); return pose({ air: 1, pitch: 1.12 + 0.05 * s, nod: -0.75, bend: -0.12, sR: 2.75 + 0.05 * s, eR: 0.12, sL: -0.25, oL: 0.35, eL: 0.35, hL: -0.1, kL: 0.35 + 0.1 * s, hR: -0.25, kR: 0.2 - 0.08 * s, fL: 0.8, fR: 0.8 }); }
export function hover(t) { const s = Math.sin(t * 2.2); return pose({ air: 1, bend: -0.1, sL: 0.1, oL: 0.6 + 0.08 * s, eL: 0.5, sR: 0.1, oR: 0.6 + 0.08 * s, eR: 0.5, hL: 0.4, kL: 0.9 + 0.1 * s, hR: -0.05, kR: 0.4 - 0.1 * s, fL: 0.6, fR: 0.6 }); }
