// Forme lisce e chiuse (un cuore, un dinosauro) da una funzione distanza: si scrive "qui c'e' una palla, li' un tubo, uniti morbidi" e ne esce una superficie sola.
import { THREE, V } from './scienza-mat.js';
const mi = Math.min, ma = Math.max, ra = Math.sqrt;

/** Unione, sottrazione morbide: k = quanto si fondono. */
export const unisci = (a, b, k) => { if (!(k > 0)) return mi(a, b); const h = ma(k - Math.abs(a - b), 0) / k; return mi(a, b) - h * h * k * 0.25; };
export const togli = (a, b, k = 0) => -unisci(-a, b, k);
export const sfera = (x, y, z, c, r) => ra((x - c[0]) ** 2 + (y - c[1]) ** 2 + (z - c[2]) ** 2) - r;
/** Ellissoide di centro c e raggi r (distanza approssimata, giusta vicino alla superficie). */
export function uovo(x, y, z, c, r) { const a = x - c[0], b = y - c[1], d = z - c[2], k0 = ra((a / r[0]) ** 2 + (b / r[1]) ** 2 + (d / r[2]) ** 2), k1 = ra((a / r[0] ** 2) ** 2 + (b / r[1] ** 2) ** 2 + (d / r[2] ** 2) ** 2); return k1 < 1e-6 ? -mi(r[0], r[1], r[2]) : (k0 * (k0 - 1)) / k1; }
/** Tronco fra a e b, grosso ra in a e rb in b; sz schiaccia lungo z. */
export function osso(x, y, z, a, b, r0, r1) { const bx = b[0] - a[0], by = b[1] - a[1], bz = b[2] - a[2], px = x - a[0], py = y - a[1], pz = z - a[2], t = ma(0, mi(1, (px * bx + py * by + pz * bz) / (bx * bx + by * by + bz * bz))); return ra((px - bx * t) ** 2 + (py - by * t) ** 2 + (pz - bz * t) ** 2) - (r0 + (r1 - r0) * t); }
/** Tubo lungo una curva: P = punti [x,y,z,r]. Torna [distanza, z della mezzeria nel punto piu' vicino]. */
export function catena(P, n = 28) {
  const c = new THREE.CatmullRomCurve3(P.map((q) => V(q[0], q[1], q[2]))), S = Array.from({ length: n + 1 }, (_, i) => { const p = c.getPoint(i / n), u = (i / n) * (P.length - 1), j = mi(P.length - 2, Math.floor(u)); return [p.x, p.y, p.z, P[j][3] + (P[j + 1][3] - P[j][3]) * (u - j)]; }), B = new THREE.Box3().setFromPoints(S.map((q) => V(...q))), R = ma(...S.map((q) => q[3]));
  return { curva: c, d(x, y, z, sottile = 0) { const w = ma(B.min.x - x, x - B.max.x, B.min.y - y, y - B.max.y, B.min.z - z, z - B.max.z); if (w > R + 0.35) return [w - R, 0]; let m = 1e9, zz = 0; for (let i = 0; i < n; i++) { const a = S[i], b = S[i + 1], bx = b[0] - a[0], by = b[1] - a[1], bz = b[2] - a[2], px = x - a[0], py = y - a[1], pz = z - a[2], t = ma(0, mi(1, (px * bx + py * by + pz * bz) / (bx * bx + by * by + bz * bz))), d = ra((px - bx * t) ** 2 + (py - by * t) ** 2 + (pz - bz * t) ** 2) - (a[3] + (b[3] - a[3]) * t) + sottile; if (d < m) { m = d; zz = a[2] + bz * t; } } return [m, zz]; } };
}
/**
 * Dalla distanza alla superficie ("surface nets"): d(x,y,z) negativa dentro, scatola da A a B, passo h. colora(x,y,z,n) -> [r,g,b] facoltativo.
 * Le zone lontane dalla superficie si saltano a blocchi: il lavoro cresce con la superficie, non col volume.
 */
export function scultura(d, A, B, h, colora) {
  const N = [0, 1, 2].map((i) => Math.ceil((B[i] - A[i]) / h / 4) * 4 + 1), [nx, ny, nz] = N, W = new Float32Array(nx * ny * nz), id = (i, j, k) => i + nx * (j + ny * k), px = (i) => A[0] + i * h, py = (j) => A[1] + j * h, pz = (k) => A[2] + k * h, lim = h * 4 * 0.87 * 1.5 + h;
  W.fill(1); for (let k = 0; k < nz; k += 4) for (let j = 0; j < ny; j += 4) for (let i = 0; i < nx; i += 4) {
    const c = d(px(i + 1.5), py(j + 1.5), pz(k + 1.5)), lontano = Math.abs(c) > lim; for (let c3 = k; c3 < mi(nz, k + 4); c3++) for (let c2 = j; c2 < mi(ny, j + 4); c2++) for (let c1 = i; c1 < mi(nx, i + 4); c1++) W[id(c1, c2, c3)] = lontano ? c : d(px(c1), py(c2), pz(c3));
  }
  const P = [], I = [], dove = new Int32Array(nx * ny * nz).fill(-1), sp = [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]];
  for (let k = 0; k < nz - 1; k++) for (let j = 0; j < ny - 1; j++) for (let i = 0; i < nx - 1; i++) {
    const o = id(i, j, k), v = [W[o], W[o + 1], W[o + nx], W[o + nx + 1], W[o + nx * ny], W[o + nx * ny + 1], W[o + nx * ny + nx], W[o + nx * ny + nx + 1]]; let dentro = 0; for (let q = 0; q < 8; q++) if (v[q] < 0) dentro++; if (!dentro || dentro === 8) continue;
    let x = 0, y = 0, z = 0, m = 0; for (const [a, b] of sp) if (v[a] < 0 !== v[b] < 0) { const t = v[a] / (v[a] - v[b]); x += (a & 1) + ((b & 1) - (a & 1)) * t; y += ((a >> 1) & 1) + (((b >> 1) & 1) - ((a >> 1) & 1)) * t; z += (a >> 2) + ((b >> 2) - (a >> 2)) * t; m++; }
    dove[o] = P.length / 3; P.push(px(i + x / m), py(j + y / m), pz(k + z / m));
  }
  const quad = (a, b, c, e, g) => { if (a < 0 || b < 0 || c < 0 || e < 0) return; if (g) I.push(a, b, c, a, c, e); else I.push(a, c, b, a, e, c); }, X = nx, Y = nx * ny;
  for (let k = 1; k < nz - 1; k++) for (let j = 1; j < ny - 1; j++) for (let i = 1; i < nx - 1; i++) { const o = id(i, j, k), s = W[o] < 0; if (s !== W[o + 1] < 0) quad(dove[o - X - Y], dove[o - Y], dove[o], dove[o - X], s); if (s !== W[o + X] < 0) quad(dove[o - 1 - Y], dove[o - 1], dove[o], dove[o - Y], s); if (s !== W[o + Y] < 0) quad(dove[o - 1 - X], dove[o - X], dove[o], dove[o - 1], s); }
  const g = new THREE.BufferGeometry(), n = P.length / 3, No = new Float32Array(P.length), Co = colora ? new Float32Array(P.length) : null, e = h * 0.5, v = V();
  for (let i = 0; i < n; i++) { const x = P[i * 3], y = P[i * 3 + 1], z = P[i * 3 + 2]; v.set(d(x + e, y, z) - d(x - e, y, z), d(x, y + e, z) - d(x, y - e, z), d(x, y, z + e) - d(x, y, z - e)).normalize(); No[i * 3] = v.x; No[i * 3 + 1] = v.y; No[i * 3 + 2] = v.z; if (Co) Co.set(colora(x, y, z, v), i * 3); }
  g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); g.setAttribute('normal', new THREE.BufferAttribute(No, 3)); g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(n * 2), 2)); if (Co) g.setAttribute('color', new THREE.BufferAttribute(Co, 3)); g.setIndex(I); return g;
}
/** Il punto della superficie visto da fuori lungo z: serve ad appoggiarci sopra una vena o un occhio. */
export function appoggia(d, x, y, z0 = 3, s = 0) { let z = z0; for (let i = 0; i < 80; i++) { const q = d(x, y, z); if (q < 0.002) break; z -= ma(q * 0.7, 0.002); if (z < -z0) return null; } return V(x, y, z + s); }
