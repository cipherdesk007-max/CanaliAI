// Cantiere: raccoglie i pezzi (scatole, cilindri, coni, archi, forme libere) e li monta in pochissime chiamate di disegno.
// Ogni pezzo ha una materia (citta-materia.js) e un colore. Le misure sono in metri.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { M, materia, ombraTaglio } from './citta-materia.js';

const _m = new THREE.Matrix4(), _q = new THREE.Quaternion(), _e = new THREE.Euler(), _p = new THREE.Vector3(), _s = new THREE.Vector3(), _c = new THREE.Color();
const prisma = () => { // tetto a due falde: base 1x1, colmo lungo x, alto 1
  const g = new THREE.BufferGeometry(), P = [], I = (a, b, c, d) => { P.push(...a, ...b, ...c); if (d) P.push(...a, ...c, ...d); }, h = 0.5;
  const A = [-h, 0, h], B = [h, 0, h], C = [h, 0, -h], D = [-h, 0, -h], E = [-h, 1, 0], F = [h, 1, 0]; I(A, B, F, E); I(C, D, E, F); I(B, C, F); I(D, A, E); I(D, C, B, A);
  g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); g.computeVertexNormals(); return g;
};
export const FORME = {
  box: () => new THREE.BoxGeometry(1, 1, 1), cil: () => new THREE.CylinderGeometry(0.5, 0.5, 1, 24), cil8: () => new THREE.CylinderGeometry(0.5, 0.5, 1, 8), cono: () => new THREE.ConeGeometry(0.5, 1, 28), sfera: () => new THREE.SphereGeometry(0.5, 18, 12), testa: () => new THREE.IcosahedronGeometry(0.5, 1), busto: () => new THREE.CylinderGeometry(0.5, 0.42, 1, 6), falde: prisma,
  tondo: () => new THREE.CylinderGeometry(0.5, 0.5, 1, 48), quarto: () => new THREE.CylinderGeometry(0.36, 0.5, 1, 20),
};
/** Attributi per pezzo su una geometria istanziata. */
export function istanze(forma, lista, mat, U, { ombra = true, riceve = true, taglio = false } = {}) {
  const g = typeof forma === 'string' ? FORME[forma]() : forma, n = lista.length, m = new THREE.InstancedMesh(g, mat, n), a = new Float32Array(n * 4), fac = lista.some((x) => x.f), f1 = fac && new Float32Array(n * 4), f2 = fac && new Float32Array(n * 4);
  m.instanceColor = new THREE.InstancedBufferAttribute(new Float32Array(n * 3), 3);
  lista.forEach((x, i) => { _e.set(x.rx || 0, x.ry || 0, x.rz || 0, 'YXZ'); m.setMatrixAt(i, _m.compose(_p.set(x.x, x.y, x.z), _q.setFromEuler(_e), _s.set(x.w, x.h, x.d))); m.setColorAt(i, _c.set(x.c)); a.set([x.m || 0, x.s ?? ((i * 0.6180339) % 1), x.pz || 0, 0], i * 4); if (fac) { f1.set(x.f, i * 4); f2.set(x.g, i * 4); } });
  g.setAttribute('aMat', new THREE.InstancedBufferAttribute(a, 4)); if (fac) { g.setAttribute('aFac', new THREE.InstancedBufferAttribute(f1, 4)); g.setAttribute('aFac2', new THREE.InstancedBufferAttribute(f2, 4)); }
  m.castShadow = ombra; m.receiveShadow = riceve; if (taglio) m.customDepthMaterial = ombraTaglio(U); m.computeBoundingSphere(); return m;
}
/** Come istanze, ma divise per quartieri: quello che la camera (o l'ombra) non vede non si disegna. */
export function quartieri(forma, lista, mat, U, opz = {}, prepara = null) {
  const lato = 170, B = new Map(); if (lista.length < 400) B.set('', lista); else for (const x of lista) { const lungo = Math.max(x.w, x.d) > 400, k = lungo ? 'L' : `${Math.round(x.x / lato)},${Math.round(x.z / lato)}`; let b = B.get(k); if (!b) B.set(k, (b = [])); b.push(x); }
  // quartieri quasi vuoti insieme: meno chiamate di disegno
  const resto = []; for (const [k, b] of [...B]) if (B.size > 1 && b.length < 60) { resto.push(...b); B.delete(k); } if (resto.length) B.set('resto', resto);
  const g = new THREE.Group(), base = typeof forma === 'string' ? FORME[forma]() : forma; for (const b of B.values()) { const q = new THREE.BufferGeometry(); q.setIndex(base.index); for (const k in base.attributes) q.setAttribute(k, base.attributes[k]); const m = istanze(q, b, mat, U, opz); if (prepara) prepara(m); g.add(m); } return g;
}
/** Geometria libera con materia e colore uguali per tutti i vertici: pronta da fondere. */
export function vesti(g, m, colore, s = 0.3) {
  const n = g.attributes.position.count, a = new Float32Array(n * 4), c = new Float32Array(n * 3); _c.set(colore); for (let i = 0; i < n; i++) { a.set([m, s, 0, 0], i * 4); c.set([_c.r, _c.g, _c.b], i * 3); }
  const o = g.index ? g.toNonIndexed() : g; const na = o.attributes.position.count; if (na !== n) return vesti(o, m, colore, s);
  o.setAttribute('aMat', new THREE.BufferAttribute(a, 4)); o.setAttribute('color', new THREE.BufferAttribute(c, 3)); for (const k of Object.keys(o.attributes)) if (!['position', 'normal', 'aMat', 'color'].includes(k)) o.deleteAttribute(k); if (!o.attributes.normal) o.computeVertexNormals(); return o;
}

export class Cantiere {
  constructor(U, { taglio = false } = {}) { this.U = U; this.taglio = taglio; this.p = {}; this.vetri = {}; this.fac = []; this.liberi = []; this.liberiVetro = []; this.pila = [new THREE.Matrix4()]; this.ancore = {}; }
  /** Sposta (e ruota intorno a y) tutto quello che si aggiunge dentro f. */
  dentro(x, y, z, ry, f) { const T = this.pila.at(-1).clone().multiply(new THREE.Matrix4().makeRotationY(ry || 0).setPosition(x, y, z)); this.pila.push(T); f(this); this.pila.pop(); return this; }
  _posa(o) { const T = this.pila.at(-1); if (this.pila.length === 1) return o; _p.set(o.x, o.y, o.z).applyMatrix4(T); o.x = _p.x; o.y = _p.y; o.z = _p.z; o.ry = (o.ry || 0) + Math.atan2(T.elements[8], T.elements[0]); return o; }
  /** Pezzo con centro in x,z e BASE in y. */
  add(forma, m, c, x, y, z, w, h, d, o = {}) { const k = { m, c, x, y: y + h / 2, z, w, h, d, ...o }; if (forma === 'falde') k.y = y; this._posa(k); const dove = m === M.vetro && o.trasp !== false ? this.vetri : this.p; (dove[forma] ??= []).push(k); return this; }
  box(m, c, x, y, z, w, h, d, o) { return this.add('box', m, c, x, y, z, w, h, d, o); }
  cil(m, c, x, y, z, w, h, o) { return this.add('cil', m, c, x, y, z, w, h, w, o); }
  /** Asta fra due punti. */
  asta(m, c, a, b, sp, forma = 'cil8') { const d = new THREE.Vector3(b[0] - a[0], b[1] - a[1], b[2] - a[2]), l = d.length(), ry = Math.atan2(d.x, d.z), rx = Math.acos(Math.max(-1, Math.min(1, d.y / l))); const k = this._posa({ m, c, x: (a[0] + b[0]) / 2, y: (a[1] + b[1]) / 2, z: (a[2] + b[2]) / 2, w: sp, h: l, d: sp, ry, rx }); (this.p[forma] ??= []).push(k); return this; }
  /** Volume con facciata disegnata: finestre in passo, piano terra diverso. */
  facciata(m, c, x, y, z, w, h, d, { piano = 3.1, passo = 3.2, fw = 1.3, fh = 1.7, stile = 0, terra = 4, accese = 0.4, ry = 0, s } = {}) { this.fac.push(this._posa({ m, c, x, y: y + h / 2, z, w, h, d, ry, s: s ?? ((this.fac.length * 0.754877) % 1), f: [piano, passo, fw, fh], g: [stile, terra, accese, 0] })); return this; }
  libera(g, m, c, s) { const v = vesti(g, m, c, s); v.applyMatrix4(this.pila.at(-1)); (m === M.vetro ? this.liberiVetro : this.liberi).push(v); return this; }
  ancora(nome, x, y, z, extra = {}) { const v = new THREE.Vector3(x, y, z).applyMatrix4(this.pila.at(-1)); this.ancore[nome] = { p: v, ...extra }; return this; }
  monta(mats = {}) {
    const g = new THREE.Group(), U = this.U, taglio = this.taglio, mm = mats.solido || materia(U, { taglio }), ml = mats.libero || materia(U, { taglio, vertici: true, lati: true }), mv = mats.vetro || materia(U, { taglio, vetro: true, lati: true }), mvl = materia(U, { taglio, vetro: true, vertici: true, lati: true });
    for (const k in this.p) g.add(quartieri(k, this.p[k], mm, U, { taglio }));
    if (this.fac.length) g.add(quartieri('box', this.fac, mats.facciata || materia(U, { facciata: true, taglio }), U, { taglio }));
    for (const k in this.vetri) { const m = istanze(k, this.vetri[k], mv, U, { ombra: false, taglio }); m.renderOrder = 5; g.add(m); }
    const fondi = (l, mt, ombra) => { if (!l.length) return; const x = new THREE.Mesh(mergeGeometries(l), mt); x.castShadow = ombra; x.receiveShadow = true; if (taglio) x.customDepthMaterial = ombraTaglio(U); if (!ombra) x.renderOrder = 5; g.add(x); };
    fondi(this.liberi, ml, true); fondi(this.liberiVetro, mvl, false);
    return g;
  }
}
/** Superficie da una griglia di punti: f(u, v) -> [x, y, z]. */
export function superficie(nu, nv, f, chiusa = false) {
  const p = [], ix = []; for (let j = 0; j <= nv; j++) for (let i = 0; i <= nu; i++) p.push(...f(i / nu, j / nv)); const w = nu + 1;
  for (let j = 0; j < nv; j++) for (let i = 0; i < nu; i++) { const a = j * w + i; ix.push(a, a + 1, a + w, a + 1, a + w + 1, a + w); }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setIndex(ix); g.computeVertexNormals(); return g;
}
