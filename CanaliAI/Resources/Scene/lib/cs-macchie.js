// "macchie": un oggetto 3D vero, visto da ogni lato, fatto di decine di migliaia di macchie sfumate (gaussian splats). Lo inventa la rete 3D da un disegno ritagliato.
// Qui arrivano solo i numeri: un file .splat come lo scrive save_splat di TripoSplat (32 byte a macchia), in base64. Niente viene eseguito.
// A ogni campione: ordine dal fondo, disegno in un riquadro a parte (li' i colori si mescolano come nell'addestramento), poi una lastra che lo porta in scena con la sua profondita'.
// Tutto dipende solo dai dati, dalla camera e dal tempo: stesso fotogramma, stessa immagine.
import { THREE, V, RUMORE } from './scienza-mat.js';
import { clamp01, lerp, smoothstep } from './math.js';
import { CAMERA, STUDI, scheda } from './catalogo-base.js';
import { FLUSSI, diParte, pieno, sposta } from './cs-flussi.js';

export const TETTO_MACCHIE = 65536, MINIMO_MACCHIE = 256, BYTE = 32, PESO_MACCHIE = Math.ceil((TETTO_MACCHIE * BYTE) / 3) * 4;
const G = 48, OMBRE = 26000, ALTO = 3.5, LATI = { davanti: [4, 5], tre_quarti: [32, 14], fianco: [78, 7], dietro: [205, 10], alto: [28, 46], basso: [24, -14] };

// ---------------------------------------------------------------- lettura
/** base64 -> byte, o null. */
function byte(s) { if (typeof s !== 'string' || !s.length || s.length > PESO_MACCHIE || s.length % 4 || !/^[A-Za-z0-9+/]+={0,2}$/.test(s)) return null; let b; try { b = atob(s); } catch { return null; } const o = new Uint8Array(b.length); for (let i = 0; i < o.length; i++) o[i] = b.charCodeAt(i); return o; }
/**
 * Il formato di save_splat (TripoSplat, e chi lo segue): posizione 3 float, misura 3 float, colore e opacita' 4 byte, rotazione 4 byte (w x y z, 128 = 0). L'asse y va in giu' e il davanti sta verso +x.
 * Restituisce le macchie nel verso della scena (y in su, davanti verso z), o una frase che dice che cosa non va.
 */
export function leggiSplat(o) {
  if (!o || !o.length || o.length % BYTE) return 'misura del file'; const n = o.length / BYTE; if (n < MINIMO_MACCHIE || n > TETTO_MACCHIE) return 'numero di macchie';
  const d = new DataView(o.buffer, o.byteOffset, o.length), P = new Float32Array(n * 3), S = new Float32Array(n * 6), C = new Uint8Array(n * 4), A = new Float32Array(n * 3), piu = new Float32Array(n); let pieni = 0; const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
  for (let i = 0, b = 0; i < n; i++, b += BYTE) {
    const x = d.getFloat32(b, true), y = d.getFloat32(b + 4, true), z = d.getFloat32(b + 8, true), s = [d.getFloat32(b + 12, true), d.getFloat32(b + 16, true), d.getFloat32(b + 20, true)];
    if (!(Math.abs(x) < 100 && Math.abs(y) < 100 && Math.abs(z) < 100)) return 'posizione'; if (!s.every((q) => q > 0 && q < 50)) return 'misura di una macchia'; // NaN e infinito cadono qui
    let w = (o[b + 28] - 128) / 128, a = (o[b + 29] - 128) / 128, e = (o[b + 30] - 128) / 128, f = (o[b + 31] - 128) / 128; const l = Math.hypot(w, a, e, f); if (l < 0.3) return 'rotazione'; w /= l; a /= l; e /= l; f /= l;
    // colonne della rotazione, gia' con gli assi della scena: (x, y, z) -> (z, -y, x)
    const R = [2 * (a * f - w * e), -2 * (a * e + w * f), 1 - 2 * (e * e + f * f), 2 * (e * f + w * a), -(1 - 2 * (a * a + f * f)), 2 * (a * e - w * f), 1 - 2 * (a * a + e * e), -2 * (e * f - w * a), 2 * (a * f + w * e)], q = s.map((k) => k * k), t = (j, k) => R[j] * R[k] * q[0] + R[3 + j] * R[3 + k] * q[1] + R[6 + j] * R[6 + k] * q[2];
    P[i * 3] = z; P[i * 3 + 1] = -y; P[i * 3 + 2] = x; S.set([t(0, 0), t(0, 1), t(0, 2), t(1, 1), t(1, 2), t(2, 2)], i * 6); const m = s.indexOf(Math.min(...s)), og = [...s].sort((p, k) => p - k); A.set([R[m * 3], R[m * 3 + 1], R[m * 3 + 2]], i * 3); piu[i] = 1 - og[0] / og[1]; // asse piu' corto, e quanto e' davvero piatta
    for (let k = 0; k < 4; k++) C[i * 4 + k] = o[b + 24 + k]; if (o[b + 27] > 25) { pieni++; [z, -y, x].forEach((v, k) => { lo[k] = Math.min(lo[k], v); hi[k] = Math.max(hi[k], v); }); }
  }
  if (pieni < MINIMO_MACCHIE / 2) return 'quasi tutto trasparente'; if (Math.max(...hi.map((v, k) => v - lo[k])) < 1e-3) return 'macchie tutte in un punto'; return { n, P, S, C, A, piu };
}

// ---------------------------------------------------------------- preparazione: pulizia, misure, forma piena
const centili = (v, a, b) => { const s = Float32Array.from(v).sort(); return [s[Math.floor((s.length - 1) * a)], s[Math.ceil((s.length - 1) * b)]]; };
/** Toglie il velo e i pezzetti staccati nell'aria, mette l'oggetto al centro nella misura della scena, e trova da che parte guarda la superficie. `az` = gradi di cui girarlo. */
function prepara(L, az = 0) {
  const ca = Math.cos(az), sa = Math.sin(az), I = []; for (let i = 0; i < L.n; i++) if (L.C[i * 4 + 3] >= 10) I.push(i);
  const p0 = (i) => { const x = L.P[i * 3], z = L.P[i * 3 + 2]; return [x * ca + z * sa, L.P[i * 3 + 1], z * ca - x * sa]; }, Q = I.map(p0), peso = I.map((i) => L.C[i * 4 + 3] / 255);
  const B = [0, 1, 2].map((k) => centili(Q.map((q) => q[k]), 0.001, 0.999)), lato = Math.max(...B.map(([a, b]) => b - a), 1e-6) * 1.08, or = B.map(([a, b]) => (a + b) / 2 - lato / 2), cella = (q) => { const c = q.map((v, k) => Math.floor(((v - or[k]) / lato) * G)); return c.some((v) => v < 0 || v >= G) ? -1 : (c[2] * G + c[1]) * G + c[0]; };
  // pezzi staccati: si contano le celle piene che si toccano (anche di spigolo); sotto lo 0,15% del peso e' polvere
  const D = new Float32Array(G ** 3), dove = Q.map((q, j) => { const i = I[j] * 6; return L.S[i] + L.S[i + 3] + L.S[i + 5] > (0.2 * lato) ** 2 ? -1 : cella(q); }); /* una macchia grande quasi quanto l'oggetto e' un guasto: basta lei a coprire tutto lo schermo */ dove.forEach((c, j) => { if (c >= 0) D[c] += peso[j]; }); const gr = new Int32Array(G ** 3), pesi = [0]; let tot = 0;
  for (let s = 0; s < D.length; s++) { if (gr[s] || D[s] < 0.5) continue; const g = pesi.length, pila = [s]; let w = 0; gr[s] = g; while (pila.length) { const c = pila.pop(), x = c % G, y = ((c / G) | 0) % G, z = (c / (G * G)) | 0; w += D[c]; for (let k = 0; k < 27; k++) { const a = x + (k % 3) - 1, b = y + (((k / 3) | 0) % 3) - 1, e = z + ((k / 9) | 0) - 1; if (a < 0 || b < 0 || e < 0 || a >= G || b >= G || e >= G) continue; const q = (e * G + b) * G + a; if (!gr[q] && D[q] >= 0.5) { gr[q] = g; pila.push(q); } } } pesi.push(w); tot += w; }
  const ok = dove.map((c) => c >= 0 && gr[c] > 0 && pesi[gr[c]] > tot * 0.0015), T = []; ok.forEach((v, j) => { if (v) T.push(j); }); if (T.length < MINIMO_MACCHIE / 2) throw new Error('macchie troppo sparse');
  // misure vere, poi tutto in unita' della scena: alto al massimo 3,5
  const M = [0, 1, 2].map((k) => centili(T.map((j) => Q[j][k]), 0.0005, 0.9995)), dim0 = M.map(([a, b]) => b - a), c0 = M.map(([a, b]) => (a + b) / 2), k = ALTO / Math.max(Math.hypot(dim0[0], dim0[2]) * 0.95, dim0[1], 1e-6), n = T.length, dim = V(...dim0.map((v) => Math.max(v * k, 0.05)));
  // dentro o fuori: dal bordo del cubo si allaga tutto il vuoto; cio' che resta asciutto e' pieno. Sfumato, il suo pendio dice da che parte guarda la superficie
  const pieno = new Float32Array(G ** 3).fill(1), pila = []; const bagna = (c) => { if (pieno[c] === 1 && (D[c] < 0.5 || pesi[gr[c]] <= tot * 0.0015)) { pieno[c] = 0; pila.push(c); } }; for (let a = 0; a < G; a++) for (let b = 0; b < G; b++) for (const e of [0, G - 1]) { bagna((e * G + b) * G + a); bagna((b * G + e) * G + a); bagna((b * G + a) * G + e); }
  while (pila.length) { const c = pila.pop(), x = c % G, y = ((c / G) | 0) % G, z = (c / (G * G)) | 0; if (x) bagna(c - 1); if (x < G - 1) bagna(c + 1); if (y) bagna(c - G); if (y < G - 1) bagna(c + G); if (z) bagna(c - G * G); if (z < G - 1) bagna(c + G * G); }
  let F = pieno; for (let giro = 0; giro < 2; giro++) for (const p of [1, G, G * G]) { const O = new Float32Array(F.length); for (let c = 0; c < F.length; c++) O[c] = (F[c] * 2 + (F[c - p] ?? 0) + (F[c + p] ?? 0)) / 4; F = O; }
  const leggi = (q) => { const g = q.map((v, i) => Math.min(G - 2.001, Math.max(1, ((v - or[i]) / lato) * G - 0.5))), i = g.map(Math.floor), f = g.map((v, j) => v - i[j]), v = (a, b, c) => F[((i[2] + c) * G + i[1] + b) * G + i[0] + a]; return lerp(lerp(lerp(v(0, 0, 0), v(1, 0, 0), f[0]), lerp(v(0, 1, 0), v(1, 1, 0), f[0]), f[1]), lerp(lerp(v(0, 0, 1), v(1, 0, 1), f[0]), lerp(v(0, 1, 1), v(1, 1, 1), f[0]), f[1]), f[2]); }, h = lato / G;
  const pos = new Float32Array(n * 3), nor = new Float32Array(n * 3), C = new Uint8Array(n * 4), S = new Float32Array(n * 6), k2 = k * k, N = V(), A = V();
  T.forEach((j, m) => {
    const i = I[j], q = Q[j]; q.forEach((v, e) => (pos[m * 3 + e] = (v - c0[e]) * k)); C.set(L.C.subarray(i * 4, i * 4 + 4), m * 4);
    const s = L.S.subarray(i * 6, i * 6 + 6), xx = s[0] * ca * ca + 2 * s[2] * ca * sa + s[5] * sa * sa, zz = s[5] * ca * ca - 2 * s[2] * ca * sa + s[0] * sa * sa, xz = (s[5] - s[0]) * ca * sa + s[2] * (ca * ca - sa * sa); S.set([xx * k2, (s[1] * ca + s[4] * sa) * k2, xz * k2, s[3] * k2, (s[4] * ca - s[1] * sa) * k2, zz * k2], m * 6);
    N.set(...[0, 1, 2].map((e) => { const a = [...q], b = [...q]; a[e] -= h; b[e] += h; return leggi(a) - leggi(b); })); if (N.lengthSq() < 1e-6) N.set(q[0] - c0[0], q[1] - c0[1], q[2] - c0[2]); N.normalize(); const ax = L.A[i * 3], az2 = L.A[i * 3 + 2]; A.set(ax * ca + az2 * sa, L.A[i * 3 + 1], az2 * ca - ax * sa); if (A.dot(N) < 0) A.negate(); N.addScaledVector(A, 1.1 * L.piu[i] * clamp01(A.dot(N) * 2)).normalize(); nor.set([N.x, N.y, N.z], m * 3);
  });
  return { n, pos, nor, C, S, dim, tolte: L.n - n, ...esposta(C, n), ombra: impronta(pos, C, n, dim) };
}
/** Quanto schiarire: solo un oggetto quasi tutto scuro, che sul fondo sparirebbe. I colori giusti restano quelli del disegno. */
function esposta(C, n) { const l = []; for (let i = 0; i < n; i++) l.push(0.3 * lin(C[i * 4]) + 0.55 * lin(C[i * 4 + 1]) + 0.15 * lin(C[i * 4 + 2])); const [m, a] = centili(l, 0.5, 0.92); return { luce: Math.min(1.7, Math.max(1, Math.min(0.3 / Math.max(0.02, a), 0.09 / Math.max(0.005, m)))) }; }
const lin = (b) => { const c = b / 255; return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4; };
/** L'ombra per terra: chi tocca il piano la fa scura e netta, chi sta in alto larga e leggera. */
const LO = 96, LARGA = 1.9; function impronta(pos, C, n, dim) {
  const L = Math.max(dim.x, dim.z) * LARGA, P = 6, F = Array.from({ length: P }, () => new Float32Array(LO * LO)); for (let i = 0; i < n; i++) { if (C[i * 4 + 3] < 90) continue; const y = clamp01(pos[i * 3 + 1] / dim.y + 0.5), x = Math.floor((pos[i * 3] / L + 0.5) * LO), z = Math.floor((pos[i * 3 + 2] / L + 0.5) * LO); if (x >= 0 && z >= 0 && x < LO && z < LO) F[Math.min(P - 1, Math.floor(y ** 0.6 * P))][z * LO + x] = 1; }
  const O = new Float32Array(LO * LO).fill(1); F.forEach((A, p) => { for (let g = 0; g < 3; g++) for (const passo of [1, LO]) { const R = 3 + 2 * p, B = new Float32Array(A.length), giu = passo === 1; for (let j = 0; j < LO; j++) { let s = 0; for (let i = -R; i < LO; i++) { const a = i + R, b = i - R - 1, at = (e) => (giu ? j * LO + e : e * LO + j); if (a < LO) s += A[at(a)]; if (b >= 0) s -= A[at(b)]; if (i >= 0) B[at(i)] = s / (2 * R + 1); } } A = B; } const f = 0.95 * 0.74 ** p; for (let i = 0; i < O.length; i++) O[i] *= 1 - f * Math.min(1, A[i] * 1.25); });
  const o = new Uint8Array(LO * LO); for (let i = 0; i < o.length; i++) { const r = Math.hypot((i % LO) / LO - 0.5, ((i / LO) | 0) / LO - 0.5) * 2; o[i] = Math.round(255 * (1 - O[i]) * smoothstep(1, 0.72, r)); } return { L, o };
}
/** Dove sta ogni parte: `zone` a 6 numeri = scatola (0...1 nelle tre misure dell'oggetto: x verso destra, y in su, z in avanti); a 4 = riquadro sul disegno, stretto attorno all'oggetto, dall'alto a sinistra. */
function parti(T, zone, vista) {
  const Z = {}, mezza = T.dim.clone().multiplyScalar(0.5), dentro = (b, i) => [0, 1, 2].every((k) => T.pos[i * 3 + k] >= b.min.getComponent(k) && T.pos[i * 3 + k] <= b.max.getComponent(k)); let piano = null;
  for (const [id, z] of Object.entries(zone || {})) {
    let b; if (z.length === 6) b = new THREE.Box3(V(...[0, 1, 2].map((k) => (z[k] * 2 - 1) * mezza.getComponent(k))), V(...[0, 1, 2].map((k) => (z[k + 3] * 2 - 1) * mezza.getComponent(k))));
    else { // si guarda da dove guardava il disegno: valgono solo le macchie davanti
      piano ||= daVista(T, vista); const D = [[], [], []]; for (let i = 0; i < T.n; i++) { const u = piano.u[i], v = piano.v[i]; if (u < z[0] || u > z[2] || v < z[1] || v > z[3] || !piano.davanti[i]) continue; for (let k = 0; k < 3; k++) D[k].push(T.pos[i * 3 + k]); }
      if (D[0].length < 12) b = new THREE.Box3(mezza.clone().negate(), mezza.clone()); else { const q = D.map((a) => centili(a, 0.05, 0.95)); b = new THREE.Box3(V(...q.map((x) => x[0])), V(...q.map((x) => x[1]))).expandByScalar(0.06); }
    }
    const c = b.getCenter(V()), N = V(), P = V(), bC = V(0, 0, mezza.z); let best = -1e9, m = 0; for (let i = 0; i < T.n; i++) if (T.C[i * 4 + 3] > 120 && dentro(b, i)) { N.x += T.nor[i * 3]; N.y += T.nor[i * 3 + 1]; N.z += T.nor[i * 3 + 2]; m++; }
    if (m) N.divideScalar(m); const verso = N.clone().addScaledVector(c, 0.35 / Math.max(0.3, mezza.length())); if (verso.lengthSq() < 1e-4) verso.set(0, 0, 1); verso.normalize(); // da che parte si vede meglio
    for (let i = 0; i < T.n; i++) if (T.C[i * 4 + 3] > 120 && dentro(b, i)) { P.set(T.pos[i * 3], T.pos[i * 3 + 1], T.pos[i * 3 + 2]); const g = P.clone().sub(c), a = g.dot(verso), s = 0.6 * a - Math.sqrt(Math.max(0, g.lengthSq() - a * a)); if (s > best) { best = s; bC.copy(P); } }
    Z[id] = { b, c, m: b.getSize(V()).multiplyScalar(0.5).max(V(0.08, 0.08, 0.08)), verso, punto: m ? bC : c.clone(), az: Math.atan2(verso.x, verso.z) * 57.29578, giu: verso.y };
  } return Z;
}
function daVista(T, { az, el }) {
  const a = az / 57.29578, e = el / 57.29578, r = [Math.cos(a), 0, -Math.sin(a)], s = [-Math.sin(a) * Math.sin(e), Math.cos(e), -Math.cos(a) * Math.sin(e)], f = [Math.sin(a) * Math.cos(e), Math.sin(e), Math.cos(a) * Math.cos(e)], x = new Float32Array(T.n), y = new Float32Array(T.n), z = new Float32Array(T.n), per = (q, i) => T.pos[i * 3] * q[0] + T.pos[i * 3 + 1] * q[1] + T.pos[i * 3 + 2] * q[2];
  for (let i = 0; i < T.n; i++) { x[i] = per(r, i); y[i] = per(s, i); z[i] = per(f, i); } const [x0, x1] = centili(x, 0.001, 0.999), [y0, y1] = centili(y, 0.001, 0.999), u = x.map((v) => (v - x0) / (x1 - x0 || 1)), v = y.map((q) => (y1 - q) / (y1 - y0 || 1)), M = 72, D = new Float32Array(M * M).fill(-1e9), at = (i) => Math.min(M - 1, Math.max(0, Math.floor(v[i] * M))) * M + Math.min(M - 1, Math.max(0, Math.floor(u[i] * M)));
  for (let i = 0; i < T.n; i++) if (T.C[i * 4 + 3] > 120) D[at(i)] = Math.max(D[at(i)], z[i]); const s2 = T.dim.length() * 0.035; return { u, v, davanti: Array.from(z, (q, i) => T.C[i * 4 + 3] > 120 && q > D[at(i)] - s2) };
}
/** Da dove guardava il disegno: `camera` = [giro, altezza] in radianti, come `Statua` di ScultoreMacchie.swift (giro 0 = davanti, verso destra; altezza sopra l'orizzonte). */
const vistaDi = ({ camera: c }) => (c ? { az: c[0] * 57.29578, el: Math.max(-60, Math.min(75, c[1] * 57.29578)) } : { az: 0, el: 0 });
export async function caricaMacchie(c) {
  const L = leggiSplat(byte(c.macchie.dati)); if (typeof L === 'string') throw new Error('macchie: ' + L); const v = vistaDi(c.macchie), T = prepara(L, c.macchie.camera ? (20 - v.az) / 57.29578 : 0); // il lato del disegno, il meglio riuscito, finisce quasi davanti
  return Object.assign(T, { zone: parti(T, c.macchie.zone, { az: c.macchie.camera ? 20 : 0, el: v.el }) });
}

// ---------------------------------------------------------------- scheda ed eventi
/** Le stesse cose delle foto, piu' quelle che una foto non puo' fare: tremare, girare su se stesso, comparire, svanire. Stesso elenco in Creato.swift. */
export const EVENTI_MACCHIE = { insieme: ['propaga', 'libera', 'assorbe', 'ricopre', 'scalda', 'raffredda', 'batte', 'forma', 'evapora', ...FLUSSI.insieme], parte: ['accende', 'scalda', 'raffredda', 'gonfia', 'batte', 'libera', 'assorbe', 'propaga', 'ricopre', ...FLUSSI.parte] };
export function schedaMacchie(c) {
  const ev = (L) => ({ ...CAMERA, ...Object.fromEntries(L.map((e) => [e, {}])) }), P = { insieme: { dice: c.dice, eventi: ev(EVENTI_MACCHIE.insieme) } }; for (const p of c.parti) P[p.id] = { dice: p.dice, eventi: ev(EVENTI_MACCHIE.parte), parole: p.parole };
  return scheda({ dice: c.dice, parole: c.parole, tinta_su: 'la parte nominata', parti: P, piani: ['intero', 'medio', 'macro'], ambienti: { vuoto: STUDI }, non_sa: ['persone'], scheda_visiva: { semplificato: [c.macchie?.generata === true ? "oggetto 3D inventato dall'AI: anche i lati che nessuna immagine mostrava" : "oggetto 3D ricavato da una foto: i lati che la foto non mostra li ha immaginati l'AI"], fonti: [], controllata: null } });
}
/** Gli eventi restano in ordine di tempo, accendere compreso: cosi' una parte accesa dopo che tutto si e' scaldato si vede, e vince sempre l'ultimo dato. */
export const segna = (S, p, e, k) => { delete S.pr[p + ' ' + e]; S.pr[p + ' ' + e] = k; };
/** L'ultimo colore dato, come [parte evento, quanto]. Se ce n'era gia' un altro, prima quello se ne va (terzo numero: quant'era da intero) e poi arriva il nuovo: mai uno scatto. */
export const tintura = (pr, re) => { const T = Object.entries(pr).filter(([q, k]) => re.test(q) && k > 0.001), a = T.at(-1), b = T.at(-2); return !b ? a : a[1] < 0.35 ? [b[0], b[1] * (1 - a[1] / 0.35), b[1]] : [a[0], (a[1] - 0.35) / 0.65]; };
export const EV_MACCHIE = { accende: (S, k, a, p) => { S.acceso = p; S.forza = k; segna(S, p, 'accende', k); } }; for (const e of new Set([...EVENTI_MACCHIE.insieme, ...EVENTI_MACCHIE.parte])) if (e !== 'accende') EV_MACCHIE[e] = (S, k, a, p) => { segna(S, p, e, k); for (const x of { scalda: ['raffredda'], raffredda: ['scalda'], forma: ['evapora'], evapora: ['forma'], riempie: ['svuota'], svuota: k > 0.001 ? ['riempie'] : [] }[e] || []) delete S.pr[p + ' ' + x]; };

// ---------------------------------------------------------------- disegno
/** Lo stesso spostamento per il disegno e per l'ombra: comparire, svanire, gonfiarsi, tremare. */
const MUOVI = `uniform highp sampler2D tP;uniform vec3 uC1,uM1;uniform float uGo,uBa,uFo,uEv,uAl;
float quanto(vec3 p,vec3 c,vec3 m){vec3 q=abs(p-c)/m;q*=q;q*=q;return 1.-smoothstep(.8,1.25,pow(q.x+q.y+q.z,.25));}
void leggi(int i,out vec3 p,out mat3 S,out float ca,out float al,out float w){ivec2 a=ivec2((i&255)*3,i>>8);vec4 A=texelFetch(tP,a,0),B=texelFetch(tP,a+ivec2(1,0),0),C=texelFetch(tP,a+ivec2(2,0),0);
p=A.xyz;ca=A.w;S=mat3(B.x,B.y,B.z,B.y,B.w,C.x,B.z,C.x,C.y);al=1.;w=quanto(p,uC1,uM1);float s=1.;
if(uGo>0.){s=1.+uGo*w;p=mix(p,uC1+(p-uC1)*(1.+uGo),w);}
if(uBa!=0.)p=mix(p,uC1+(p-uC1)*(1.+uBa),w);
float y=clamp(p.y/uAl+.5,0.,1.);vec3 d=vec3(sin(ca*91.7),.4+.6*cos(ca*37.3),cos(ca*61.1));
if(uFo<1.){float u=clamp((uFo*1.3-y*.62-ca*.3)/.38,0.,1.),v=1.-u;p+=d*(v*v*1.5);p.xz+=vec2(-p.z,p.x)*v*v*.7;s*=mix(.45,1.,u);al=smoothstep(0.,.4,u);}
if(uEv>0.){float u=clamp((uEv*1.3-(1.-y)*.62-ca*.3)/.38,0.,1.),via=step(.4,fract(ca*7.3));p+=(d*.55+vec3(0.,1.1,0.))*u*u*via;s*=1.-.5*u;al*=mix(1.-.72*u,1.-smoothstep(.15,1.,u),via);}/* svanendo resta il suo velo, fermo al posto suo */
S*=s*s;}
/* la macchia sullo schermo: due semiassi in punti, larghi 3 volte la sfumatura */
bool ellisse(mat3 S,vec3 v,mat3 M,mat4 P,vec2 vp,float orto,out vec2 e1,out vec2 e2){mat3 T=M*S*transpose(M);float z=orto>.5?1.:-v.z;if(z<=0.)return false;float fx=P[0][0]*vp.x*.5,fy=P[1][1]*vp.y*.5;vec3 j=vec3(fx/z,0.,orto>.5?0.:fx*v.x/(z*z)),g=vec3(0.,fy/z,orto>.5?0.:fy*v.y/(z*z));
float a=dot(j,T*j)+.1,b=dot(j,T*g),d=dot(g,T*g)+.1,m=.5*(a+d),r=length(vec2(.5*(a-d),b));float l1=m+r,l2=max(m-r,.05);vec2 e=abs(b)<1e-5*m?(a>=d?vec2(1.,0.):vec2(0.,1.)):normalize(vec2(b,l1-a));e1=3.*min(sqrt(l1),512.)*e;e2=3.*min(sqrt(l2),512.)*vec2(-e.y,e.x);return true;}`;
const VERT = `precision highp float;precision highp int;uniform mat4 uMV;uniform vec2 uVp;uniform sampler2D tC,tN;uniform vec3 uC0,uM0,uTi,uL,uLc;uniform vec4 uOp;uniform vec2 uZz;uniform float uLu,uTu,uRi,uLi;in uint aI;out vec2 q;out vec4 c;out float d;
${RUMORE}${MUOVI}
vec3 lineare(vec3 x){return mix(x/12.92,pow((x+.055)/1.055,vec3(2.4)),step(.04045,x));}
vec3 schermo(vec3 x){return mix(x*12.92,1.055*pow(max(x,vec3(1e-6)),vec3(1./2.4))-.055,step(.0031308,x));}
void main(){int i=int(aI);vec3 p;mat3 S;float ca,al,w1;leggi(i,p,S,ca,al,w1);ivec2 t=ivec2(i&255,i>>8);vec4 k=texelFetch(tC,t,0);vec3 n=normalize(texelFetch(tN,t,0).xyz*2.-1.);vec3 p0=texelFetch(tP,ivec2(t.x*3,t.y),0).xyz;
al*=k.a;mat3 M=mat3(uMV);vec4 v=uMV*vec4(p,1.);vec2 e1,e2;gl_Position=vec4(2.,2.,2.,1.);if(al<.004||!ellisse(S,v.xyz,M,projectionMatrix,uVp,0.,e1,e2))return;
vec3 f=lineare(k.rgb)*uLu;
/* la luce della scena: una carezza chiara dal suo lato, con la sua tinta appena. La media resta 1, cosi' i colori del disegno non cambiano */
vec3 N=normalize(M*n);float g=.5+.5*dot(N,uL);f*=mix(vec3(1.),(.8+.42*g*g)*mix(vec3(1.),uLc,.45*g),uRi);
float l=dot(f,vec3(.3,.55,.15)),z=mix(quanto(p0,uC0,uM0),1.,uTu),h=0.;
/* uOp: x = quanto, y = 1 scalda, -1 accende (colori veri, attorno piu' scuro), -2 si riempie (resta la figura, sotto il liquido), 2 ricopre dal basso, 3 raffredda; z w = da dove a dove, in altezza */
if(uOp.y>1.5&&uOp.y<2.5){float li=mix(uOp.z,uOp.w,uOp.x)+.10*(vn(p0*3.5)-.5);h=z*smoothstep(li+.03,li-.03,p0.y);f=mix(f,uTi*(.10+1.1*l)+.10*l*l,h*.86*uLi);}
else if(uOp.y>2.5){float br=smoothstep(.15,.75,n.y*.5+.5*vn(p0*9.)+.35*vn(p0*30.));h=z*uOp.x;f=mix(f,vec3(.50,.74,.95)*(.10+.95*l)+vec3(.55,.68,.78)*br*.55,h*.82);}
else if(uOp.y<0.){if(uOp.y<-1.5){float li=mix(uOp.z,uOp.w,uOp.x)+.05*(vn(p0*3.5)-.5);h=z*smoothstep(li+.03,li-.03,p0.y);f=mix(f,uTi*(.30+.80*l),h*.64);}else{float an=smoothstep(0.,.45,z)*smoothstep(1.,.55,z);f=mix(f,f*mix(.36,1.2,z)+uTi*an*(1.-uTu)*.7,uOp.x);}}
else if(uOp.x>0.){h=z*uOp.x;f=mix(f*(1.-.5*uOp.x),uTi*(.12+1.25*l)+.12*l*l,h*.84);}
c=vec4(schermo(f),al);d=(-v.z-uZz.x)/uZz.y;q=position.xy*3.;vec4 o=projectionMatrix*v;gl_Position=vec4(o.xy/o.w+(position.x*e1+position.y*e2)*2./uVp,0.,1.);}`;
const FRAG = `precision highp float;in vec2 q;in vec4 c;in float d;layout(location=0) out vec4 o0;layout(location=1) out vec4 o1;void main(){float r=dot(q,q);if(r>9.)discard;float a=c.a*exp(-.5*r);o0=vec4(c.rgb*a,a);o1=vec4(d*a,0.,0.,a);}`;
// la lastra: rimette i colori in luce, scioglie in anticipo la curva finale (Neutral) perche' escano come nel disegno, e scrive la profondita' vera
const LASTRA_V = 'uniform vec4 uR;void main(){gl_Position=vec4(mix(uR.xy,uR.zw,position.xy*.5+.5),0.,1.);}';
const LASTRA_F = `uniform sampler2D tA,tB;uniform vec2 uZz,uPz;
vec3 lineare(vec3 x){return mix(x/12.92,pow((x+.055)/1.055,vec3(2.4)),step(.04045,x));}
void main(){ivec2 t=ivec2(gl_FragCoord.xy);vec4 a=texelFetch(tA,t,0);if(a.a<.006)discard;vec3 y=lineare(max(vec3(0.),a.rgb/a.a));
float p=max(y.r,max(y.g,y.b)),s=.76;y=min(y,vec3(1.6));if(p>s){float w=min(p,.925);y*=(.0576/(1.-w)+s-.24)/p;}float m=min(y.r,min(y.g,y.b));y+=m<.04?sqrt(max(m,0.)*.16)-m:.04;
float z=uZz.x+uZz.y*texelFetch(tB,t,0).r/a.a;gl_FragDepth=clamp(.5+.5*(uPz.x*-z+uPz.y)/z,0.,1.);gl_FragColor=vec4(y*a.a,a.a);}`;

const RGBA = (d, w, h, tipo = THREE.UnsignedByteType, f = THREE.RGBAFormat) => { const t = new THREE.DataTexture(d, w, h, f, tipo); t.needsUpdate = true; t.userData.condivisa = true; return t; };
function schede(T) {
  const r = Math.max(1, Math.ceil(T.n / 256)), P = new Float32Array(768 * r * 4), C = new Uint8Array(256 * r * 4), N = new Uint8Array(256 * r * 4); C.set(T.C);
  for (let i = 0; i < T.n; i++) { const caso = ((Math.imul(i + 1, 2654435761) >>> 0) % 65521) / 65521, s = i * 6; P.set([T.pos[i * 3], T.pos[i * 3 + 1], T.pos[i * 3 + 2], caso, T.S[s], T.S[s + 1], T.S[s + 2], T.S[s + 3], T.S[s + 4], T.S[s + 5], 0, 0], i * 12); for (let k = 0; k < 3; k++) N[i * 4 + k] = Math.round((T.nor[i * 3 + k] * 0.5 + 0.5) * 255); }
  return { tP: { value: RGBA(P, 768, r, THREE.FloatType) }, tC: { value: RGBA(C, 256, r) }, tN: { value: RGBA(N, 256, r) } };
}
/** Ordine dal fondo: conto per caselle, una passata per contare e una per mettere. 65 mila macchie in un paio di millesimi, sempre nello stesso modo. */
export function ordinatore(pos, n) {
  const K = 65536, conta = new Uint32Array(K + 1), z = new Uint16Array(n), fuori = new Uint16Array(n), prima = [NaN, NaN, NaN];
  return { fuori, ordina(a, b, c) { if (a === prima[0] && b === prima[1] && c === prima[2]) return false; prima[0] = a; prima[1] = b; prima[2] = c; let lo = Infinity, hi = -Infinity; for (let i = 0, j = 0; i < n; i++, j += 3) { const v = a * pos[j] + b * pos[j + 1] + c * pos[j + 2]; if (v < lo) lo = v; if (v > hi) hi = v; } const k = (K - 1) / (hi - lo || 1); conta.fill(0); for (let i = 0, j = 0; i < n; i++, j += 3) conta[(z[i] = ((a * pos[j] + b * pos[j + 1] + c * pos[j + 2] - lo) * k) | 0) + 1]++; for (let i = 1; i < K; i++) conta[i] += conta[i - 1]; for (let i = 0; i < n; i++) fuori[conta[z[i]]++] = i; return true; } };
}
const quadretto = () => { const g = new THREE.InstancedBufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(new Float32Array([-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, 1, 0]), 3)); g.setIndex([0, 1, 2, 0, 2, 3]); return g; };

/** `processi` = particelle e onde di cs-creato.js, le stesse delle altre strade. */
export function macchiato(ctx, c, T, processi) {
  const { E } = ctx, g = new THREE.Group(), gira = new THREE.Group(), dim = T.dim, R = dim.length() * 0.5, U = { ...schede(T), uC1: { value: V() }, uM1: { value: V(1e3, 1e3, 1e3) }, uGo: { value: 0 }, uBa: { value: 0 }, uFo: { value: 1 }, uEv: { value: 0 }, uAl: { value: dim.y } }, tutto = V(1e3, 1e3, 1e3), zero = V(); g.add(gira);
  // 1. le macchie, in una scena loro
  const geo = quadretto(), O = ordinatore(T.pos, T.n), aI = new THREE.InstancedBufferAttribute(O.fuori, 1); aI.setUsage(THREE.DynamicDrawUsage); aI.gpuType = THREE.IntType; // intero anche nel programma
  geo.setAttribute('aI', aI); geo.instanceCount = T.n;
  const u = { ...U, uMV: { value: new THREE.Matrix4() }, uVp: { value: new THREE.Vector2(1, 1) }, uC0: { value: V() }, uM0: { value: tutto.clone() }, uTi: { value: ctx.tinta }, uL: { value: V(0, 0, 1) }, uLc: { value: V(1, 1, 1) }, uOp: { value: new THREE.Vector4() }, uZz: { value: new THREE.Vector2(0, 1) }, uLu: { value: T.luce }, uTu: { value: 1 }, uLi: { value: 1 }, uRi: { value: 1 } };
  const somma = { transparent: true, depthTest: false, depthWrite: false, blending: THREE.CustomBlending, blendEquation: THREE.AddEquation, blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor };
  const mat = new THREE.ShaderMaterial({ glslVersion: THREE.GLSL3, uniforms: u, vertexShader: VERT, fragmentShader: FRAG, ...somma }), nube = new THREE.Mesh(geo, mat), palco = new THREE.Scene(); nube.frustumCulled = false; nube.matrixAutoUpdate = palco.matrixWorldAutoUpdate = false; palco.add(nube);
  let rt = null; const riquadro = (w, h) => { if (rt && rt.width >= w && rt.height >= h) return rt; const a = Math.max(w, rt?.width || 0), b = Math.max(h, rt?.height || 0); rt?.dispose(); rt = new THREE.WebGLRenderTarget(a, b, { count: 2, type: THREE.HalfFloatType, depthBuffer: false, minFilter: THREE.NearestFilter, magFilter: THREE.NearestFilter, generateMipmaps: false }); rt.textures[1].format = THREE.RedFormat; return rt; };
  // 2. la lastra che le porta in scena
  const uL = { tA: { value: null }, tB: { value: null }, uZz: u.uZz, uPz: { value: new THREE.Vector2() }, uR: { value: new THREE.Vector4(-1, -1, 1, 1) } }, lamina = () => Object.assign(new THREE.ShaderMaterial({ uniforms: uL, vertexShader: LASTRA_V, fragmentShader: LASTRA_F, ...somma, depthTest: true, depthWrite: true, toneMapped: false }), { clone: lamina }), lastra = new THREE.Mesh(new THREE.BufferGeometry().setAttribute('position', new THREE.BufferAttribute(new Float32Array([-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, -1, 0, 1, 1, 0, -1, 1, 0]), 3)), lamina());
  lastra.frustumCulled = false; lastra.userData.tinta = 'macchie'; gira.add(lastra); const mis = new THREE.Vector2(), m4 = new THREE.Matrix4(), v3 = V(), colore = new THREE.Color(), vecchio = new THREE.Color();
  lastra.onBeforeRender = (r, s, cam) => {
    const qui = r.getRenderTarget(); if (qui) mis.set(qui.width, qui.height); else r.getDrawingBufferSize(mis); const [w, h] = [mis.x, mis.y], t = riquadro(w, h); m4.multiplyMatrices(cam.matrixWorldInverse, lastra.matrixWorld); u.uMV.value.copy(m4); u.uVp.value.set(w, h); const e = m4.elements; if (O.ordina(e[2], e[6], e[10])) aI.needsUpdate = true;
    const dist = -e[14], ra = R * m4.getMaxScaleOnAxis() * 1.6; u.uZz.value.set(dist - ra, 2 * ra); const p = cam.projectionMatrix.elements; uL.uPz.value.set(p[10], p[14]); u.uL.value.copy(E.Luce.dir).transformDirection(cam.matrixWorldInverse); colore.copy(E.chiave.color); const l = 0.3 * colore.r + 0.55 * colore.g + 0.15 * colore.b || 1; u.uLc.value.set(colore.r / l, colore.g / l, colore.b / l);
    // solo il rettangolo dove puo' stare l'oggetto
    let x0 = 1, y0 = 1, x1 = -1, y1 = -1; const largo = 1.12 + Math.max(0, u.uGo.value) * 1.2, via = u.uFo.value < 1 ? 2.2 : u.uEv.value > 0 ? 1.7 : 0 /* chi compare o svanisce vola lontano: in un oggetto stretto si vedeva il taglio */, dietro = dist <= ra; for (let i = 0; i < 8; i++) { v3.set((i & 1 ? 1 : -1) * (dim.x * largo / 2 + via), (i & 2 ? 1 : -1) * (dim.y * largo / 2 + via), (i & 4 ? 1 : -1) * (dim.z * largo / 2 + via)).applyMatrix4(m4).applyMatrix4(cam.projectionMatrix); x0 = Math.min(x0, v3.x); x1 = Math.max(x1, v3.x); y0 = Math.min(y0, v3.y); y1 = Math.max(y1, v3.y); } if (dietro) { x0 = y0 = -1; x1 = y1 = 1; } x0 = Math.max(-1, x0 - 0.02); y0 = Math.max(-1, y0 - 0.02); x1 = Math.min(1, x1 + 0.02); y1 = Math.min(1, y1 + 0.02); uL.uR.value.set(x0, y0, x1, y1); const a = Math.floor((x0 + 1) / 2 * w), b = Math.floor((y0 + 1) / 2 * h);
    const auto = r.shadowMap.autoUpdate, pulisci = r.autoClear, alfa = r.getClearAlpha(); r.getClearColor(vecchio); t.viewport.set(0, 0, w, h); t.scissor.set(a, b, Math.max(1, Math.ceil((x1 + 1) / 2 * w) - a), Math.max(1, Math.ceil((y1 + 1) / 2 * h) - b)); t.scissorTest = true; r.shadowMap.autoUpdate = false; r.autoClear = false; r.setRenderTarget(t); r.setClearColor(0, 0); r.clear(true, false, false); if (x1 > x0 && y1 > y0) r.render(palco, cam); r.setRenderTarget(qui); r.setClearColor(vecchio, alfa); r.shadowMap.autoUpdate = auto; r.autoClear = pulisci; uL.tA.value = t.textures[0]; uL.tB.value = t.textures[1];
  };
  // 3. chi fa ombra sulle altre cose: le macchie piu' grandi, viste dalla luce. Fuori dal giro delle ombre non si disegna
  const gO = quadretto(), nO = Math.min(T.n, OMBRE), uO = { ...U, uInf: { value: 1 + 0.35 * (1 - nO / T.n) } }, om = new THREE.Mesh(gO, new THREE.MeshBasicMaterial({ colorWrite: false, depthWrite: false, side: THREE.DoubleSide })); gO.instanceCount = 0; om.frustumCulled = false; om.castShadow = true; om.userData.fondo = 1;
  om.customDepthMaterial = new THREE.ShaderMaterial({ uniforms: uO, vertexShader: `precision highp int;uniform float uInf;varying vec2 vQ;varying float vAl;${MUOVI}void main(){vec3 p;mat3 S;float ca,al,w;leggi(gl_InstanceID,p,S,ca,al,w);vec4 v=modelViewMatrix*vec4(p,1.);vec2 a,b;ellisse(S*uInf*uInf,v.xyz,mat3(modelViewMatrix),projectionMatrix,vec2(1024.),1.,a,b);vec4 o=projectionMatrix*v;o.xy+=(position.x*a+position.y*b)*2./1024.*.75;vQ=position.xy;vAl=al;gl_Position=o;}`, fragmentShader: '#include <packing>\nvarying vec2 vQ;varying float vAl;void main(){if(dot(vQ,vQ)>1.||vAl<.5)discard;gl_FragColor=packDepthToRGBA(gl_FragCoord.z);}' });
  om.onBeforeShadow = () => { gO.instanceCount = nO; }; om.onAfterShadow = () => { gO.instanceCount = 0; }; gira.add(om);
  // 4. l'ombra morbida per terra (non per chi sta in aria: `aria: true`)
  const tO = RGBA(T.ombra.o, LO, LO, THREE.UnsignedByteType, THREE.RedFormat); tO.minFilter = tO.magFilter = THREE.LinearFilter; const uT = { value: 0.8 }, terra = new THREE.Mesh(new THREE.PlaneGeometry(T.ombra.L, T.ombra.L).rotateX(-Math.PI / 2), new THREE.ShaderMaterial({ transparent: true, depthWrite: false, uniforms: { tO: { value: tO }, uT }, vertexShader: 'varying vec2 w;void main(){w=vec2(uv.x,1.-uv.y);gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}', fragmentShader: 'uniform sampler2D tO;uniform float uT;varying vec2 w;void main(){gl_FragColor=vec4(0.,0.,0.,texture2D(tO,w).r*uT);}' })); terra.position.y = -dim.y / 2; terra.renderOrder = -700; terra.userData.fondo = 1; if (c.macchie.aria !== true) g.add(terra);
  const FUORI = V(0, 0.35, 0.94).normalize(), Z = T.zone, intera = new THREE.Box3().setFromCenterAndSize(zero, dim), sbuffo = new THREE.Group(), liquido = ctx.tinta.clone(), passo = processi(ctx, sbuffo), giro = (v) => v.applyMatrix4(gira.matrix), box = (q) => { gira.updateMatrix(); return (Z[q] ? Z[q].b : intera).clone().applyMatrix4(gira.matrix); };
  g.add(sbuffo); return {
    gruppo: g, triangoli: T.n * 2, note: { macchie: T.n, tolte: T.tolte }, tinte: Object.fromEntries(['insieme', ...c.parti.map((q) => q.id)].map((q) => [q, ['macchie']])),
    posa(S, t, v) {
      const pr = (p, e) => S.pr[p + ' ' + e] ?? 0, attesa = (e) => v.eventi.some((x, i) => x === e && v.parti[i] === 'insieme') && !('insieme ' + e in S.pr), ult = (re) => Object.entries(S.pr).filter(([q, k]) => re.test(q) && k > 0.001).at(-1);
      // girare e tremare: tutto l'oggetto
      const b = pr('insieme', 'batte'), forza = smoothstep(0, 0.12, b), ga = 1 + 0.25 * pr('insieme', 'gonfia') + 0.05 * forza * Math.sin(b * 6.2832 * 5.25), tr = forza * smoothstep(1, 0.8, b); gira.rotation.set(0.012 * tr * Math.sin(b * 151), pr('insieme', 'orbita') * 5.6, 0.014 * tr * Math.sin(b * 173 + 1)); gira.position.set(0.016 * tr * Math.sin(b * 197), (dim.y / 2) * (ga - 1), 0); const mu = sposta(S, t, dim.y, v, (v?.fl || {})['insieme allinea']); gira.position.y += mu.y; gira.position.x += mu.x || 0; if (mu.scala && !pr('insieme', 'gonfia')) gira.userData.k = mu.scala; else gira.userData.k = 1; gira.rotation.z += mu.gira; const alto = Math.max(0, mu.y) + (mu.y ? 0.4 : 0); gira.scale.setScalar(ga * gira.userData.k); terra.rotation.y = gira.rotation.y; terra.scale.setScalar(ga);
      // comparire e svanire
      const fo = 'insieme forma' in S.pr ? S.pr['insieme forma'] : attesa('forma') ? 0 : 1, ev = pr('insieme', 'evapora'); U.uFo.value = fo; U.uEv.value = ev; uT.value = 0.8 * Math.max(0, 1 - alto * 1.1) * smoothstep(0.1, 0.9, fo) * (1 - smoothstep(0.1, 0.8, ev));
      // una parte che si gonfia o batte
      const m = ult(/^(?!insieme ).*(gonfia|batte)$/), z1 = m && Z[m[0].split(' ')[0]]; U.uGo.value = z1 && m[0].endsWith('gonfia') ? 0.35 * m[1] : 0; U.uBa.value = z1 && m[0].endsWith('batte') ? 0.12 * smoothstep(0, 0.12, m[1]) * Math.sin(m[1] * 6.2832 * 5.25) : 0; if (z1) { U.uC1.value.copy(z1.c); U.uM1.value.copy(z1.m); } else { U.uC1.value.copy(zero); U.uM1.value.copy(tutto); }
      // colore: la parte accesa, o cio' che la scalda, la gela, la ricopre
      const co = tintura(S.pr, /(scalda|ricopre|raffredda|accende|assorbe|riempie|svuota)$/), empie = co && /(riempie|svuota)$/.exec(co[0])?.[1], livello = ctx.fluido?.(co?.[0]) ? empie : null, lume = empie && !livello, /* come in cs-creato.js: non un liquido, si accende finche' se ne parla */ id = co ? co[0].split(' ')[0] : S.acceso, z = Z[id], tu = id === 'insieme' || !z, bb = z ? z.b : intera;  u.uTu.value = tu ? 1 : 0; { const ric = co?.[0].endsWith('ricopre'), fl = (livello || ric) && ctx.fluido?.(co[0]); u.uLi.value = ric && !fl ? 0.35 : 1; u.uTi.value = fl || ric ? liquido.set(fl || '#ffffff') : ctx.tinta; } u.uC0.value.copy(z ? z.c : zero); u.uM0.value.copy(z ? z.m : tutto); u.uOp.value.set(livello ? pieno(livello, co[2] ? 1 : co[1]) * (co[2] ? co[1] / co[2] : 1) : lume && !v?.eventi?.includes(empie) ? 0 : co ? co[1] * (co[0].endsWith('assorbe') ? 0.4 : 1) : /* chi assorbe si colora un poco: resta il segno */ id ? S.forza : 0, livello ? -2 : !co || lume || co[0].endsWith('accende') ? -1 : co[0].endsWith('ricopre') ? 2 : co[0].endsWith('raffredda') ? 3 : 1, bb.min.y - 0.12, bb.max.y + 0.12);
      // cio' che esce o entra parte dalla superficie, verso fuori: dal centro di un oggetto pieno non si vedrebbe niente
      const ul = ult(/(libera|assorbe|solleva|cade|galleggia|spinge|scorre|riempie|svuota)$/), pa = /(libera|assorbe)$/.test(ul?.[0]) ? ul : undefined, q = pa && Z[pa[0].split(' ')[0]], onda = ult(/propaga$/); sbuffo.position.set(0, 0, 0); sbuffo.quaternion.identity(); sbuffo.scale.setScalar(1); let da = box, corsa = 1.9; if (pa && !onda && !q) { sbuffo.scale.setScalar(2.6); corsa = 0.68; da = () => new THREE.Box3().setFromCenterAndSize(zero, dim.clone().multiplyScalar(0.4)); } /* tutto l'oggetto: grani piu' grossi */ if (pa && !onda && q) { gira.updateMatrix(); sbuffo.position.copy(giro(q.punto.clone())); sbuffo.quaternion.setFromUnitVectors(FUORI, v3.copy(q.verso).applyQuaternion(gira.quaternion)); sbuffo.scale.setScalar(1.6); corsa = Math.min(1.5, Math.max(0.4, 0.62 * q.m.length())) / 1.6; da = () => new THREE.Box3().setFromCenterAndSize(zero, q.m.clone().divideScalar(1.6)); }
      passo(S, da, t, ((v.lato && LATI[v.lato]) || LATI.tre_quarti)[0], corsa, false, v, (dim.y / 2) * (ga - 1));
    },
    scatola: (q) => { const b = box(q); if (!Z[q]) return b; const s = b.getSize(V()); return new THREE.Box3().setFromCenterAndSize(b.getCenter(V()), V(Math.max(s.x, 0.7), Math.max(s.y, 0.7), Math.max(s.z, 0.3))); }, centraSu: (q) => (q === 'insieme' ? null : undefined),
    ancora(q) { gira.updateMatrix(); return giro((Z[q]?.punto || (q === 'insieme' ? V(0, dim.y * 0.42, dim.z * 0.2) : V(0, -dim.y * 0.05, dim.z * 0.4))).clone()); }, lontano: 1.34,
    /** Una parte che sta dietro o di fianco si va a guardare da li': la camera e' libera su tutto il giro. */
    vista({ parte, piano, lato, evento }) { let [az, el] = LATI[lato], almeno; const z = Z[parte]; if (z && lato !== 'dietro') { const d = ((z.az - az + 540) % 360) - 180, f = Math.hypot(z.verso.x, z.verso.z); if (f > 0.35 && Math.abs(d) > 55) az += Math.sign(d) * (Math.abs(d) - 40); if (z.verso.y > 0.75) el = almeno = Math.max(el, 34); } const r = z ? diParte(2 * Math.max(z.m.x, z.m.z) / Math.max(dim.x, dim.z), 2 * z.m.y / dim.y, piano, evento) : { intero: [0.92, 0.72], medio: [1.05, 0.84] }[piano]; if (!z && ['solleva', 'cade', 'galleggia', 'spinge', 'allinea', 'scorre', 'stringe'].includes(evento)) return { az, el, almeno, riempie: evento === 'spinge' ? [0.72, 0.56] : evento === 'scorre' ? [0.78, 0.48] : [0.86, 0.5] }; const w = Math.hypot(dim.x, dim.z), tonda = evento === 'orbita' && { scatola: new THREE.Box3().setFromCenterAndSize(zero, V(w, dim.y, w * 0.7)) }; /* gira su se stesso: deve starci di ogni lato */ return { az, el, almeno, ...(r ? { riempie: r } : {}), ...(tonda || {}) }; },
    luci: { k: 1, env: 1 }, libera() { rt?.dispose(); rt = null; geo.dispose(); mat.dispose(); tO.dispose(); om.customDepthMaterial.dispose(); for (const k of ['tP', 'tC', 'tN']) U[k].value.dispose(); },
  };
}

// ---------------------------------------------------------------- controllo
const num = (x, a, b) => typeof x === 'number' && x >= a && x <= b;
/** Dati storti: elenco di frasi, [] = va bene. Si guarda ogni macchia, non solo la misura del file. */
export function guastiMacchie(c) {
  const m = c.macchie, E = []; if (!m || typeof m !== 'object' || Array.isArray(m)) return ['mancano le macchie']; for (const k in m) if (!['dati', 'zone', 'camera', 'aria', 'generata', 'propria', 'inglese', 'credito'].includes(k)) E.push('campo di troppo nelle macchie');
  const b = byte(m.dati), L = b ? leggiSplat(b) : 'dati illeggibili'; if (typeof L === 'string') E.push('macchie non valide: ' + L);
  if (m.camera !== undefined && !(Array.isArray(m.camera) && m.camera.length === 2 && num(m.camera[0], -3.15, 3.15) && num(m.camera[1], -1.58, 1.58))) E.push('camera non valida'); for (const k of ['aria', 'generata', 'propria']) if (m[k] !== undefined && typeof m[k] !== 'boolean') E.push(k + ' non valida'); if (!m.credito && m.propria !== true && m.generata !== true) E.push('oggetto senza provenienza');
  const Z = m.zone; if (Z !== undefined) { if (!Z || typeof Z !== 'object' || Array.isArray(Z)) return [...E, 'zone non valide']; for (const [k, z] of Object.entries(Z)) { const h = z?.length / 2; if (!c.parti.some((p) => p.id === k) || !Array.isArray(z) || ![4, 6].includes(z.length) || z.some((x) => !num(x, 0, 1)) || z.slice(0, h).some((x, i) => z[i + h] <= x)) E.push('zona non valida'); } }
  return E;
}
