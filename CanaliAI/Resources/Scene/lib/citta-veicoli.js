// Veicoli modellati per sezioni: carrozzeria curva, passaruota, vetri con montanti, fari, cerchi che girano. Anche autobus, tram, treno e camion.
// Asse: il muso guarda +z, ruote a y = 0. Nessun marchio e nessun modello vero.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { clamp01, lerp, smoothstep } from './math.js';
import { M, materia } from './citta-materia.js';
import { vesti } from './citta-cantiere.js';

const TIPI = {
  utilitaria: { L: 4.0, W: 1.76, H: 1.5, zA: 1.28, zP: -1.24, R: 0.31, cofano: 0.94, cintura: 0.96, coda: 1.0, vetro: [0.98, 0.18, -1.35, -1.86], mont: [-0.38] },
  berlina: { L: 4.72, W: 1.84, H: 1.45, zA: 1.42, zP: -1.4, R: 0.335, cofano: 0.9, cintura: 0.94, coda: 1.02, vetro: [0.98, 0.1, -1.02, -1.78], mont: [-0.38, -1.12] },
  familiare: { L: 4.75, W: 1.83, H: 1.48, zA: 1.42, zP: -1.36, R: 0.33, cofano: 0.92, cintura: 0.95, coda: 0.98, vetro: [0.98, 0.12, -1.92, -2.26], mont: [-0.38, -1.25] },
  suv: { L: 4.6, W: 1.9, H: 1.68, zA: 1.4, zP: -1.36, R: 0.37, cofano: 1.08, cintura: 1.1, coda: 1.12, vetro: [0.98, 0.22, -1.6, -2.1], mont: [-0.36, -1.2] },
  furgone: { L: 5.4, W: 2.0, H: 2.3, zA: 1.75, zP: -1.65, R: 0.35, cofano: 1.16, cintura: 1.2, coda: 1.2, vetro: [1.9, 1.02, -2.6, -2.66], mont: [0.02], cieco: 0.02 },
};
/** Spezza una griglia in piu' geometrie secondo classe(i, j), con le normali morbide calcolate sul tutto. */
function griglia(P, nu, nv, classe) {
  const g = new THREE.BufferGeometry(), ix = []; g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); const F = {};
  for (let i = 0; i < nu; i++) for (let j = 0; j < nv; j++) { const a = i * (nv + 1) + j, b = a + nv + 1, t = [a, a + 1, b, b, a + 1, b + 1]; ix.push(...t); const k = classe(i, j); if (k !== null) (F[k] ??= []).push(...t); }
  g.setIndex(ix); g.computeVertexNormals(); const o = {};
  for (const k in F) { const x = new THREE.BufferGeometry(); x.setAttribute('position', g.attributes.position); x.setAttribute('normal', g.attributes.normal); x.setIndex(F[k]); o[k] = x.toNonIndexed(); } return o;
}
const NERO = '#101113', GOMMA = '#17171a';
const sc = (w, h, d, x, y, z, rx = 0, ry = 0) => { const g = new THREE.BoxGeometry(w, h, d); g.rotateX(rx); g.rotateY(ry); g.translate(x, y, z); return g; };
function ruota(R, w, raggi, dett) {
  const l = [], r0 = R * 0.66, lat = (pts, seg) => { const g = new THREE.LatheGeometry(pts.map(([a, b]) => new THREE.Vector2(a, b)), seg); g.rotateZ(-Math.PI / 2); return g; }, sg = dett ? 28 : 9;
  l.push(vesti(lat(dett ? [[r0, -w * 0.42], [R * 0.93, -w * 0.5], [R * 0.99, -w * 0.4], [R, -w * 0.15], [R, w * 0.15], [R * 0.99, w * 0.4], [R * 0.93, w * 0.5], [r0, w * 0.42]] : [[r0, -w * 0.45], [R, -w * 0.42], [R, w * 0.42], [r0, w * 0.45]], sg), M.tessuto, GOMMA));
  for (const s of [-1, 1]) { const c = lat([[r0 * 1.02, w * 0.44 * s], [r0 * 0.93, w * 0.46 * s], [r0 * 0.88, w * 0.2 * s], [0.02, w * 0.16 * s]].slice(dett ? 0 : 1), sg); if (s < 0) c.index.array.reverse(); c.computeVertexNormals(); l.push(vesti(c, M.metallo, '#3a3c40')); }
  if (dett) for (let i = 0; i < raggi; i++) for (const s of [-1, 1]) { const g = new THREE.BoxGeometry(w * 0.1, r0 * 0.86, R * 0.15); g.translate(w * 0.33 * s, r0 * 0.47, 0); g.rotateX((i / raggi) * 6.2832); l.push(vesti(g, M.metallo, '#c4c8cc')); }
  if (dett) for (const s of [-1, 1]) { const g = new THREE.CylinderGeometry(R * 0.16, R * 0.16, w * 0.12, 12); g.rotateZ(Math.PI / 2); g.translate(w * 0.36 * s, 0, 0); l.push(vesti(g, M.metallo, '#9da1a6')); }
  return mergeGeometries(l);
}
function auto(tipo, dett) {
  const K = TIPI[tipo], { L, W, H, zA, zP, R } = K, hz = L / 2, van = tipo === 'furgone', [v1, v2, v3, v4] = K.vetro, yb = van ? 0.26 : 0.2, arc = R + 0.075;
  // altezza della carrozzeria sotto i vetri
  const top = (z) => { const cof = lerp(K.cofano - (van ? 0.12 : 0.19), K.cofano, smoothstep(hz, v1 + 0.15, z)), a = z > v1 ? cof : lerp(K.cintura, K.cofano, smoothstep(v1 - 1.4, v1, z)); return z < v4 + 0.5 ? lerp(K.coda - (tipo === 'berlina' ? 0.05 : 0), a, smoothstep(-hz, v4 + 0.5, z)) : a; };
  const righe = dett ? [[0.8, 0], [0.93, 0.03], [0.965, 0.1], [0.985, 0.3], [0.99, 0.5], [1.0, 0.66], [0.995, 0.74], [0.975, 0.86], [0.945, 0.945], [0.88, 0.985], [0.6, 1.012], [0, 1.03]] : [[0.82, 0], [0.965, 0.1], [1, 0.62], [0.97, 0.86], [0.88, 0.985], [0, 1.02]];
  // stazioni: fitte ai capi (spigolo tondo) e sui passaruota
  const zs = new Set(), rr = 0.13; const giri = dett ? 5 : 2; for (let i = 0; i <= giri; i++) { const a = (i / giri) * Math.PI / 2; zs.add(hz - rr + rr * Math.sin(a)); zs.add(-(hz - rr + rr * Math.sin(a))); }
  for (const c of [zA, zP]) for (let i = 0; i <= (dett ? 14 : 6); i++) zs.add(c - Math.cos((i / (dett ? 14 : 6)) * Math.PI) * arc); for (let i = 0; i <= (dett ? 22 : 7); i++) zs.add(lerp(-hz + rr, hz - rr, i / (dett ? 22 : 7))); const Z = [...zs].sort((a, b) => a - b).filter((z, i, a) => !i || z - a[i - 1] > 0.004), nr = righe.length;
  const punto = (z, j, lato) => {
    const [kx, ky] = righe[j], e = Math.max(0, Math.abs(z) - (hz - rr)) / rr, ins = rr * (1 - Math.sqrt(Math.max(0, 1 - e * e))) * 0.95, t = Math.abs(z) / hz, muso = 1 - 0.1 * Math.pow(t, 5) * (van ? 0.6 : 1); const tp = top(z) - ins * 0.7, b = yb + (0.1 * smoothstep(0.72, 1, t)) + ins * 0.6;
    let y = lerp(b, tp, ky), x = (W / 2 * muso - ins) * kx, svaso = 0; for (const c of [zA, zP]) { const d = Math.abs(z - c); if (d < arc) { y = Math.max(y, Math.min(tp - 0.02, R + Math.sqrt(arc * arc - d * d))); } svaso = Math.max(svaso, smoothstep(arc + 0.2, arc - 0.02, d)); }
    if (ky > 0.05 && ky < 0.8) x += 0.018 * svaso; const curva = Math.sign(z) * 0.15 * Math.pow(t, 9) * Math.pow(Math.abs(kx), 2) * (van ? 0.4 : 1); return [x * lato, y, z - curva];
  };
  const P = [], nv = nr * 2 - 2; for (const z of Z) { for (let j = 0; j < nr; j++) P.push(...punto(z, j, 1)); for (let j = nr - 2; j >= 0; j--) P.push(...punto(z, j, -1)); }
  const b = griglia(P, Z.length - 1, nv, (i, j) => { const q = j < nr - 1 ? j : nv - 1 - j; return dett ? (q < 2 ? 'n' : 'v') : (q < 1 ? 'n' : 'v'); }), ver = [b.v], rest = [vesti(b.n, M.tessuto, '#1c1d20')];
  // tappi ai due capi
  for (const s of [1, -1]) { // frontale e coda: superficie bombata a righe, non un ventaglio di triangoli
    const z = Z[s > 0 ? Z.length - 1 : 0], nx = dett ? 10 : 4, p = []; for (let i = 0; i <= nx; i++) for (let j = 0; j < nr; j++) { const a = punto(z, j, 1), k = (1 - (2 * i) / nx) * s, t = Math.min(1, Math.abs(z) / hz), m = W / 2, c0 = 0.15 * Math.pow(t, 9) * (van ? 0.4 : 1), kx = righe[j][0]; p.push(a[0] * k, a[1], a[2] + s * c0 * (kx * kx - Math.pow((a[0] * k) / m, 2)) + s * 0.012 * Math.sin(righe[j][1] * 9) * (1 - k * k)); } ver.push(griglia(p, nx, nr - 1, () => 'v').v); }
  // abitacolo: vetri inclinati, tetto in vernice, montanti
  const tetto = (z) => { const base = top(z) - 0.02; const c = H - 0.03 * Math.pow((z - (v2 + v3) / 2) / Math.max(0.3, (v2 - v3) / 2), 2); if (z >= v2) return lerp(c, base, Math.pow(clamp01((z - v2) / (v1 - v2)), 0.93)); if (z <= v3) return lerp(c, base, Math.pow(clamp01((v3 - z) / (v3 - v4)), tipo === 'berlina' ? 1.15 : 1.5)); return c; };
  const vz = new Set([v1, v2, v3, v4]); for (let i = 1; i < 6; i++) { vz.add(lerp(v1, v2, i / 6)); vz.add(lerp(v3, v4, i / 6)); } for (let i = 1; i < 8; i++) vz.add(lerp(v2, v3, i / 8)); for (const m of K.mont) { vz.add(m - 0.045); vz.add(m + 0.045); } const V = [...vz].sort((a, c) => a - c).filter((z, i, a) => !i || z - a[i - 1] > 0.006);
  const gr = [[1, 0], [0.985, 0.12], [0.93, 0.62], [0.9, 0.86], [0.86, 0.95], [0.78, 0.99], [0.45, 1.005], [0, 1.01]], ng = gr.length, hw = W / 2 * 0.93;
  const Q = []; const pg = (z, j, lato) => { const [kx, ky] = gr[j], bs = top(z) - 0.03, tt = tetto(z), al = Math.max(0.0, tt - bs), tum = (van ? 0.35 : 1) * 0.2 * (al / Math.max(0.1, H - K.cintura)) * ky; const st = Math.max(smoothstep(v2, v1, z), smoothstep(v3, v4, z)); return [lato * (hw * lerp(1, 0.96, st) - tum) * (ky >= 0.95 ? kx / 0.86 * 0.93 : 1), lerp(bs, tt, ky), z - Math.sign(z) * 0.06 * st * Math.pow(kx, 2)]; };
  for (const z of V) { for (let j = 0; j < ng; j++) Q.push(...pg(z, j, 1)); for (let j = ng - 2; j >= 0; j--) Q.push(...pg(z, j, -1)); }
  const ngv = ng * 2 - 2, c = griglia(Q, V.length - 1, ngv, (i, j) => { const z = (V[i] + V[i + 1]) / 2, q = j < ng - 1 ? j : ngv - 1 - j, inc = z > v2 || z < v3; if (q >= 4) return inc ? (z < v3 && van ? 'v' : 'g') : 'v'; if (q === 3) return 'v'; if (q === 0) return 'k'; if (K.cieco !== undefined && z < K.cieco) return 'v'; if (K.mont.some((m) => Math.abs(z - m) < 0.05)) return 'k'; if (z < v3 - (v3 - v4) * 0.35 || z > v1 - 0.12) return 'v'; return 'g'; });
  ver.push(c.v); if (c.g) rest.push(vesti(c.g, M.vetro, '#0d1115')); if (c.k) rest.push(vesti(c.k, M.vernice, NERO));
  // montanti chiari ai lati di parabrezza e lunotto
  if (dett) for (const [a, d] of [[v1, v2], [v3, v4]]) for (const s of [1, -1]) { const p = []; const n = 6; for (let i = 0; i < n; i++) { const za = lerp(a, d, i / n), zb = lerp(a, d, (i + 1) / n), A = pg(za, 4, s), B = pg(zb, 4, s), C = pg(za, 5, s), D = pg(zb, 5, s); for (const o of [A, B, C, D]) o[1] += 0.008; const f = (x, y, w) => p.push(...x, ...y, ...w); if ((s > 0) !== (a > d)) { f(A, C, B); f(C, D, B); } else { f(A, B, C); f(C, B, D); } } const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.computeVertexNormals(); ver.push(g); }
  // fondo e vani ruota scuri
  rest.push(vesti(sc(W * 0.86, 0.1, L * 0.9, 0, yb + 0.03, 0), M.tessuto, '#0a0a0b')); for (const z of [zA, zP]) rest.push(vesti(sc(W * 0.9, R * 1.75, arc * 1.98, 0, R * 1.02, z), M.tessuto, '#08080a'));
  const yF = top(hz - 0.2) - 0.17, mz = (x) => hz - 0.15 * Math.pow(Math.abs(x) / (W / 2), 2) * (van ? 0.4 : 1), fx = W * 0.36;
  for (const s of [-1, 1]) {
    rest.push(vesti(sc(W * 0.21, van ? 0.24 : 0.115, 0.14, s * fx, yF, mz(fx) - 0.05, 0, s * 0.3), M.vetro, '#d9e2ea'), vesti(sc(W * 0.15, 0.05, 0.02, s * fx, yF + 0.012, mz(fx) + 0.022, 0, s * 0.3), M.luce, '#fff2d8', 0.7));
    rest.push(vesti(sc(W * (van ? 0.1 : 0.22), van ? 0.42 : 0.105, 0.12, s * (van ? W * 0.44 : W * 0.365), top(-hz + 0.2) - (van ? 0.1 : 0.17), -mz(W * 0.36) + 0.035, 0, -s * 0.28), M.luce, '#b3121a', 0.32));
    if (dett) { rest.push(vesti(sc(0.17, 0.12, 0.1, s * (W / 2 + 0.05), K.cintura + 0.07, v1 - 0.42), M.vernice, NERO)); for (const z of [v2 - 0.42, K.mont[0] - 0.62]) if (z > v3 - 0.1 || van) rest.push(vesti(sc(0.02, 0.028, 0.19, s * (W / 2 - 0.004), K.cintura - 0.13, z), M.metallo, '#b9bdc2')); }
  }
  // mascherina, prese d'aria, targa, tergicristalli
  rest.push(vesti(sc(W * 0.4, 0.07, 0.05, 0, yF - 0.01, hz - 0.012), M.vernice, NERO), vesti(sc(W * 0.62, 0.13, 0.06, 0, yb + 0.21, hz - 0.03), M.vernice, NERO), vesti(sc(W * 0.7, 0.1, 0.06, 0, yb + 0.2, -hz + 0.03), M.vernice, NERO), vesti(sc(0.5, 0.11, 0.02, 0, yb + 0.3, hz + 0.01), M.vernice, '#e9e9e4'), vesti(sc(0.5, 0.11, 0.02, 0, top(-hz) - 0.27, -hz - 0.008), M.vernice, '#e9e9e4'));
  if (dett) { // linee delle portiere, a filo della lamiera
    const linea = (z, j0, j1) => { for (const s of [1, -1]) for (let j = j0; j < j1; j++) { const a = punto(z, j, s), e = punto(z, j + 1, s), g = new THREE.BufferGeometry(), o = 0.0035 * s, w = 0.007; const p = [a[0] + o, a[1], a[2] - w, a[0] + o, a[1], a[2] + w, e[0] + o, e[1], e[2] + w, a[0] + o, a[1], a[2] - w, e[0] + o, e[1], e[2] + w, e[0] + o, e[1], e[2] - w]; if (s > 0) for (let i = 0; i < 18; i += 9) for (let q = 0; q < 3; q++) [p[i + q], p[i + 3 + q]] = [p[i + 3 + q], p[i + q]]; g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.computeVertexNormals(); rest.push(vesti(g, M.tessuto, '#08080a')); } };
    linea(v1 - 0.28, 2, 8); linea(K.mont[0], 2, 8); if (!van) linea(Math.max(zP + arc + 0.02, K.mont[0] - 0.92), 2, 8);
    rest.push(vesti(sc(0.5, 0.012, 0.02, 0.2, top(v1) + 0.03, v1 - 0.07, 0, 0.12), M.vernice, NERO), vesti(sc(0.03, 0.02, 0.2, 0, H + 0.005, v3 + 0.2), M.vernice, NERO));
    if (tipo === 'familiare' || tipo === 'suv') for (const s of [-1, 1]) rest.push(vesti(sc(0.03, 0.03, (v2 - v3) * 0.86, s * W * 0.345, H + 0.008, (v2 + v3) / 2), M.metallo, '#8d9196'));
  }
  const pulisci = (g) => { const x = g.index ? g.toNonIndexed() : g; for (const k of Object.keys(x.attributes)) if (!['position', 'normal'].includes(k)) x.deleteAttribute(k); return x; };
  return { ver: mergeGeometries(ver.map(pulisci)), rest: mergeGeometries(rest), ruota: ruota(R, 0.21, 10, dett), ruote: [[W / 2 - 0.1, zA], [-W / 2 + 0.1, zA], [W / 2 - 0.1, zP], [-W / 2 + 0.1, zP]], R, L, W, H };
}
/** Cassone a spigoli tondi con finestrini in fila: autobus, tram, vagoni, camion. */
function cassone({ L, W, H, y0 = 0.35, vet = [1.15, 2.35], passo = 1.5, porte = [], muso = 0.25, R = 0.45, assi = [], strisce = 0, cabina = true, cieco = false, sotto = '#25282c' }) {
  const hz = L / 2, r = 0.22, sez = [[-0.42, 0], [-0.5, 0.05], [-0.5, (vet[0] - y0) / (H - y0)], [-0.497, (vet[1] - y0) / (H - y0)], [-0.485, 1 - 0.13], [-0.44, 1 - 0.035], [-0.3, 1], [0, 1.012]], ns = sez.length, zs = new Set(), fin = [];
  for (let i = 0; i <= 5; i++) { const a = (i / 5) * Math.PI / 2; for (const s of [-1, 1]) zs.add(s * (hz - muso + muso * Math.sin(a))); } const n = Math.max(1, Math.round((L - 2 * muso - 0.5) / passo)), p0 = -(n * passo) / 2; for (let i = 0; i < n; i++) { zs.add(p0 + i * passo + 0.07); zs.add(p0 + (i + 1) * passo - 0.07); fin.push(p0 + (i + 0.5) * passo); }
  const Z = [...zs].sort((a, b) => a - b).filter((z, i, a) => !i || z - a[i - 1] > 0.004), P = []; const pt = (z, j, s) => { const [kx, ky] = sez[j], e = Math.max(0, Math.abs(z) - (hz - muso)) / muso, ins = r * (1 - Math.sqrt(Math.max(0, 1 - e * e))); return [-(kx) * (W - 2 * ins) * s, lerp(y0, H - ins * 0.6, ky), z - Math.sign(z) * 0.22 * e * e * Math.pow(ky, 3)]; };
  for (const z of Z) { for (let j = 0; j < ns; j++) P.push(...pt(z, j, 1)); for (let j = ns - 2; j >= 0; j--) P.push(...pt(z, j, -1)); } const nv = ns * 2 - 2;
  const b = griglia(P, Z.length - 1, nv, (i, j) => { const z = (Z[i] + Z[i + 1]) / 2, q = j < ns - 1 ? j : nv - 1 - j; if (q === 0) return 'n'; if (q === 2 && !cieco) { const f = fin.findIndex((c) => Math.abs(c - z) < passo / 2 - 0.05); return f >= 0 || Math.abs(z) > hz - muso ? 'g' : 'k'; } return 'v'; });
  const pul = (g) => { for (const k of Object.keys(g.attributes)) if (!['position', 'normal'].includes(k)) g.deleteAttribute(k); return g.index ? g.toNonIndexed() : g; }, ver = [b.v], rest = [vesti(b.n, M.vernice, sotto)]; if (b.g) rest.push(vesti(b.g, M.vetro, '#0e1318')); if (b.k) rest.push(vesti(b.k, M.vernice, '#1a1c1f'));
  for (const s of [1, -1]) { const z = Z[s > 0 ? Z.length - 1 : 0], q = []; for (let j = 0; j < ns; j++) q.push(pt(z, j, 1)); for (let j = ns - 2; j >= 0; j--) q.push(pt(z, j, -1)); const p = [], c = [0, 1.4, z]; q.forEach((a, i) => { const d = q[(i + 1) % q.length]; p.push(...c, ...(s > 0 ? [...a, ...d] : [...d, ...a])); }); const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.computeVertexNormals(); ver.push(g);
    if (cabina) { rest.push(vesti(sc(W * 0.8, (vet[1] - vet[0]) * 1.12, 0.06, 0, (vet[0] + vet[1]) / 2 + 0.03, s * (hz - 0.055), -s * 0.12), M.vetro, '#0c1014')); for (const x of [-1, 1]) rest.push(vesti(sc(0.34, 0.14, 0.05, x * W * 0.34, y0 + 0.42, s * (hz - 0.01)), M.luce, s > 0 ? '#fff2d8' : '#b3121a', s > 0 ? 0.7 : 0.3)); rest.push(vesti(sc(W * 0.5, 0.2, 0.05, 0, vet[1] + (H - vet[1]) * 0.42, s * (hz - 0.1)), M.luce, '#ffb648', 0.25)); } }
  for (const z of porte) for (const s of [-1, 1]) rest.push(vesti(sc(0.04, H * 0.66, 1.15, s * (W / 2 + 0.004), y0 + 0.1 + H * 0.33, z), M.vetro, '#11161b'), vesti(sc(0.05, H * 0.66, 0.05, s * (W / 2 + 0.008), y0 + 0.1 + H * 0.33, z), M.vernice, '#2a2d31'));
  if (strisce) for (const s of [-1, 1]) rest.push(vesti(sc(0.02, 0.16, L - muso * 2, s * (W / 2 + 0.004), y0 + 0.28, 0), M.vernice, '#e9e6dd'));
  rest.push(vesti(sc(W * 0.62, 0.26, L * 0.3, 0, H + 0.1, L * 0.12), M.vernice, '#c9ccce'), vesti(sc(W * 0.5, 0.2, L * 0.14, 0, H + 0.08, -L * 0.25), M.vernice, '#b9bcbf'));
  return { ver: mergeGeometries(ver.map(pul)), rest: mergeGeometries(rest), ruota: ruota(R, 0.26, 8, true), ruote: assi.flatMap((z) => [[W / 2 - 0.16, z], [-W / 2 + 0.16, z]]), R, L, W, H };
}
const LUNGHI = {
  autobus: () => cassone({ L: 12, W: 2.55, H: 3.1, y0: 0.32, vet: [1.15, 2.5], assi: [3.7, -3.1], porte: [4.9, 0.2], R: 0.48, passo: 1.6 }),
  tram: () => cassone({ L: 10.6, W: 2.45, H: 3.35, y0: 0.24, vet: [1.1, 2.6], passo: 1.75, porte: [2.6, -2.6], muso: 0.16, R: 0.33, assi: [3.1, -3.1], strisce: 1 }),
  vagone: () => cassone({ L: 24, W: 2.85, H: 3.75, y0: 0.75, vet: [1.9, 2.9], passo: 1.9, porte: [10, -10], muso: 0.1, R: 0.46, assi: [9.4, 7, -7, -9.4], cabina: false, strisce: 1 }),
  motrice: () => cassone({ L: 24, W: 2.85, H: 3.75, y0: 0.75, vet: [1.9, 2.9], passo: 1.9, porte: [-10, 4], muso: 2.6, R: 0.46, assi: [9.0, 6.6, -7, -9.4], strisce: 1 }),
  camion: () => cassone({ L: 7.6, W: 2.5, H: 3.3, y0: 0.6, vet: [1.6, 2.4], passo: 3, muso: 0.12, R: 0.5, assi: [2.8, -2.2], cieco: true }),
};
const memo = new Map(); const geoDi = (tipo, dett) => { const k = tipo + (dett ? 1 : 0); if (!memo.has(k)) memo.set(k, TIPI[tipo] ? auto(tipo, dett) : LUNGHI[tipo]()); return memo.get(k); };
export const VEICOLI = [...Object.keys(TIPI), ...Object.keys(LUNGHI)];
export const misureVeicolo = (tipo) => { const g = geoDi(tipo, false); return { L: g.L, W: g.W, H: g.H }; };
export const TINTE_AUTO = ['#d9dadb', '#f0efec', '#22262b', '#5b6168', '#8f959b', '#7d1f22', '#1f3f66', '#b8bcbf', '#2e4a3c', '#c7b79c', '#14161a', '#a83a26'];

let ombraTex = null; const macchia = () => { if (ombraTex) return ombraTex; const N = 64, d = new Uint8Array(N * N * 4); for (let i = 0; i < N * N; i++) { const x = Math.abs((i % N) / (N - 1) * 2 - 1), y = Math.abs(Math.floor(i / N) / (N - 1) * 2 - 1); d[i * 4 + 3] = 215 * smoothstep(1, 0.62, x) * smoothstep(1, 0.8, y); } ombraTex = new THREE.DataTexture(d, N, N); ombraTex.magFilter = ombraTex.minFilter = THREE.LinearFilter; ombraTex.needsUpdate = true; return ombraTex; };
/**
 * lista: [{tipo, c, x, y, z, ry, dett, moto: (t) => ({x, y?, z, ry, s})}]  s = strada fatta in metri (fa girare le ruote).
 * Restituisce { gruppo, update(t) }.
 */
export function creaVeicoli(U, lista) {
  const g = new THREE.Group(), cat = {}, pezzi = [], vern = materia(U, { chiave: 'carrozzeria', colora: 'gRug = .2; gSpec = 1.5; gAlt = 0.; gMet = .12;' }), det = materia(U, { vertici: true, lati: true, chiave: 'finiture' });
  lista.forEach((x) => { const k = x.tipo + (x.dett ? 1 : 0); (cat[k] ??= []).push(x); });
  const O = new THREE.Object3D(), Wh = new THREE.Object3D(), C = new THREE.Color(), aw = new THREE.Matrix4(); O.rotation.order = 'YXZ';
  const mOmb = new THREE.MeshBasicMaterial({ map: macchia(), color: '#000000', transparent: true, depthWrite: false, fog: false });
  for (const k in cat) {
    const l = cat[k], G = geoDi(l[0].tipo, l[0].dett), n = l.length, gv = G.ver.clone(), a = new Float32Array(n * 4); for (let i = 0; i < n; i++) a.set([M.vernice, (i * 0.37) % 1, 0, 0], i * 4); gv.setAttribute('aMat', new THREE.InstancedBufferAttribute(a, 4));
    const v = new THREE.InstancedMesh(gv, vern, n), r = new THREE.InstancedMesh(G.rest, det, n), w = new THREE.InstancedMesh(G.ruota, det, n * G.ruote.length), om = new THREE.InstancedMesh(new THREE.PlaneGeometry(1, 1).rotateX(-Math.PI / 2), mOmb, n);
    l.forEach((x, i) => v.setColorAt(i, C.set(x.c || TINTE_AUTO[(i * 7 + 3) % TINTE_AUTO.length]))); for (const m of [v, r, w]) { m.castShadow = m !== w || Boolean(l[0].dett); m.receiveShadow = true; m.frustumCulled = false; g.add(m); } om.frustumCulled = false; om.renderOrder = 1; g.add(om);
    const metti = (x, i, p) => { O.position.set(p.x, p.y || 0, p.z); O.rotation.set(p.rx || 0, p.ry || 0, 0); O.updateMatrix(); v.setMatrixAt(i, O.matrix); r.setMatrixAt(i, O.matrix); G.ruote.forEach(([wx, wz], q) => { Wh.position.set(wx, G.R, wz); Wh.rotation.set(((p.s || 0) / G.R) % 6.2832, wx < 0 ? Math.PI : 0, 0, 'YXZ'); if (wx < 0) Wh.rotation.x *= -1; Wh.updateMatrix(); w.setMatrixAt(i * G.ruote.length + q, aw.multiplyMatrices(O.matrix, Wh.matrix)); }); Wh.position.set(0, 0.035, 0); Wh.rotation.set(0, 0, 0); Wh.scale.set(G.W * 1.2, 1, G.L * 1.08); Wh.updateMatrix(); om.setMatrixAt(i, aw.multiplyMatrices(O.matrix, Wh.matrix)); Wh.scale.set(1, 1, 1); };
    l.forEach((x, i) => metti(x, i, x.moto ? x.moto(0) : x)); const mobili = l.map((x, i) => [x, i]).filter(([x]) => x.moto); if (mobili.length) pezzi.push((t) => { for (const [x, i] of mobili) metti(x, i, x.moto(t)); for (const m of [v, r, w, om]) m.instanceMatrix.needsUpdate = true; });
  }
  return { gruppo: g, update(t) { for (const f of pezzi) f(t); } };
}
