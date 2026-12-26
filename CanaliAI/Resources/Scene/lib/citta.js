// Citta' procedurale: isolati a corte, viali con tram e alberi, canale con ponti, strisce, lampioni, auto, passanti. Tutto in metri.
// Il posto al centro (spazio.w x spazio.d) resta libero per l'edificio protagonista; davanti (+z) ci sono viale e acqua, da li' arriva la camera.
import * as THREE from 'three';
import { rng, lerp, clamp01, smoothstep } from './math.js';
import { M, materia } from './citta-materia.js';
import { Cantiere, istanze } from './citta-cantiere.js';
import { creaVeicoli, TINTE_AUTO } from './citta-veicoli.js';
import { creaGente } from './citta-persone.js';
import { acqua } from './citta-acqua.js';

/** Caratteri di citta'. muri: [materia, colore]. */
export const STILI = {
  nordica: { muri: [[2, '#8a4a34'], [2, '#6d4236'], [2, '#a8876a'], [2, '#4a4442'], [2, '#b9a285'], [0, '#d9d0bd'], [1, '#a9a49a'], [2, '#7a5a48']], piani: [4, 7], lotto: [13, 24], falde: 0.18, balconi: 0.5, stile: [0, 0.35], passo: 3.1, tetti: '#5a4037' },
  mediterranea: { muri: [[0, '#e0c79c'], [0, '#d8a878'], [0, '#e6d8bf'], [0, '#cf8f6c'], [0, '#eee3cf'], [0, '#d6b48a'], [5, '#cbb591']], piani: [4, 6], lotto: [12, 20], falde: 0.72, balconi: 0.45, stile: [0, 0], passo: 3.0, tetti: '#b0623e' },
  storica: { muri: [[0, '#e3d3b2'], [5, '#bfae90'], [2, '#94583f'], [0, '#c9a27a'], [5, '#a89880'], [0, '#ded6c6']], piani: [2, 4], lotto: [7, 12], falde: 1, balconi: 0.05, stile: [0, 0], passo: 2.7, tetti: '#96543a' },
  moderna: { muri: [[1, '#c6c6c2'], [0, '#e6e7e6'], [4, '#7f8b95'], [1, '#8d9196'], [12, '#3c454e'], [2, '#a08872'], [0, '#cfd4d6']], piani: [6, 13], lotto: [22, 38], falde: 0, balconi: 0.55, stile: [1, 1], passo: 3.3, tetti: '#777777' },
};
const fuoriDa = (n) => [...Array(n).keys()];

export function creaCitta(U, { seme = 7, stile = 'nordica', spazio = { w: 60, d: 46 }, canale = true, tram = true, viale = true, traffico = 0.7, gente = 0.7, raggio = 1500, alti = 0.5, pavimento = '#a9a59c', dett = 1, aperto = 0 } = {}) {
  const S = STILI[stile] || STILI.nordica, r = rng(seme * 977 + 13), g = new THREE.Group(), C = new Cantiere(U), alberi = [], volumi = [], linee = [], tetti = [], auto = [], persone = [], occl = [];
  const VIA = 13, MAR = 3.2, VIALE = viale ? (tram ? 30 : 23) : VIA, CAN = canale ? 30 : 0; // il canale comprende le due banchine
  // ---- fasce: colonne lungo x, righe lungo z. La cella 0,0 e' il protagonista.
  const fila = (mezzo) => { const o = [[-mezzo, mezzo]]; let a = mezzo; while (a < raggio) { const l = lerp(54, 86, r()); a += VIA; o.push([a, a + l]); a += l; } let b = -mezzo; while (b > -raggio) { const l = lerp(54, 86, r()); b -= VIA; o.unshift([b - l, b]); b -= l; } return o; };
  const X = fila(spazio.w / 2 + 9), z0 = -spazio.d / 2 - 9, z1 = spazio.d / 2 + 9, ZZ = [[z0, z1, 'eroe']]; let a = z1 + VIALE, vialeZ = [z1, a], canZ = null; if (canale) { canZ = [a, a + CAN]; a += CAN; } else a += 0;
  let primo = true; while (a < raggio) { const l = lerp(50, 74, r()); if (!primo || canale) a += VIA; primo = false; ZZ.push([a, a + l]); a += l; } let b = z0; while (b > -raggio) { const l = lerp(50, 74, r()); b -= VIA; ZZ.unshift([b - l, b]); b -= l; }
  // ---- terra: asfalto a strisce attorno al canale
  const terra = (m, c, xa, xb, za, zb, y, s = 0.3, pol = 0) => { const p = new THREE.PlaneGeometry(xb - xa, zb - za).rotateX(-Math.PI / 2); const n = p.attributes.position.count, at = new Float32Array(n * 4); for (let i = 0; i < n; i++) at.set([m, s, 0, 0], i * 4); p.setAttribute('aMat', new THREE.BufferAttribute(at, 4)); const q = new THREE.Mesh(p, materia(U, { mondo: true, colore: c, poligono: pol })); q.position.set((xa + xb) / 2, y, (za + zb) / 2); q.receiveShadow = true; g.add(q); return q; };
  const LON = raggio * 2.6, ASF = '#5a5b5d';
  if (canZ) { terra(M.asfalto, ASF, -LON, LON, -LON, canZ[0], 0); terra(M.asfalto, ASF, -LON, LON, canZ[1], LON, 0); }
  else terra(M.asfalto, ASF, -LON, LON, -LON, LON, 0);
  // ---- canale: banchine di pietra, muri, acqua, ponti sulle strade
  let H2O = null; if (canZ) {
    const [c0, c1] = canZ, q = 6.5, w0 = c0 + q, w1 = c1 - q; H2O = acqua(U, { w: LON * 2, d: w1 - w0 + 0.4, y: -2.3, z: (w0 + w1) / 2, onda: 0.22, colore: '#35605f', fondo: '#16302f' }); g.add(H2O);
    for (const [za, zb, s] of [[c0, w0, 1], [w1, c1, -1]]) { C.box(M.lastre, '#a8a093', 0, -0.5, (za + zb) / 2, LON * 2, 0.62, zb - za, { s: 0.25 }); C.box(M.pietra, '#8c8579', 0, -4, s > 0 ? w0 - 0.35 : w1 + 0.35, LON * 2, 4.1, 0.7); C.box(M.pietra, '#b5ad9f', 0, 0.1, s > 0 ? w0 - 0.3 : w1 + 0.3, LON * 2, 0.22, 0.6); }
    X.forEach(([, xb], i) => { if (i === X.length - 1 || Math.abs(xb) > 700) return; const x = xb + VIA / 2; C.box(M.asfalto, ASF, x, -0.4, (c0 + c1) / 2, VIA, 0.42, c1 - c0 + 0.4); C.box(M.pietra, '#9a9284', x, -1.5, (w0 + w1) / 2, VIA + 1.6, 1.15, w1 - w0); for (const s of [-1, 1]) { C.box(M.lastre, '#b0a99c', x + s * (VIA / 2 - 0.9), 0, (c0 + c1) / 2, 1.8, 0.16, c1 - c0); C.box(M.pietra, '#a89f90', x + s * (VIA / 2 + 0.35), -0.4, (w0 + w1) / 2, 0.5, 1.5, w1 - w0 + 1.6); } });
    for (let x = -620; x < 620; x += 11) for (const [z, s] of [[c0 + 2.6, 0], [c1 - 2.6, 1]]) { const xs = x + s * 5 + (r() - 0.5) * 2; if (X.some(([, xb]) => xs > xb - 2 && xs < xb + VIA + 2)) continue; alberi.push({ x: xs, y: 0.1, z, h: 8 + r() * 3.4, tipo: 'tonda', lod: Math.abs(xs) > 170 ? 1 : 0 }); }
    if (dett) { for (let x = -150; x < 150; x += 1.6) if (!X.some(([, xb]) => x > xb - 1 && x < xb + VIA + 1)) for (const z of [w0 - 0.3, w1 + 0.3]) C.add('cil8', M.metallo, '#2f3336', x, 0.3, z, 0.05, 0.85, 0.05); for (const z of [w0 - 0.3, w1 + 0.3]) X.forEach(([xa, xb]) => { if (Math.abs((xa + xb) / 2) < 260) for (const y of [0.72, 1.12]) C.box(M.metallo, '#2f3336', (xa + xb) / 2, y, z, xb - xa + 1, 0.045, 0.05); });
      fuoriDa(9).forEach((i) => { const x = -170 + i * 41 + r() * 14, s = i % 2; if (X.some(([, xb]) => x > xb - 9 && x < xb + VIA + 9)) return; barca(C, x, -2.3, s ? w0 + 2.3 : w1 - 2.3, 8 + r() * 6, ['#26402f', '#5a2a22', '#22344e', '#d8d2c4'][i % 4], r); }); }
  }
  // ---- viale: corsie, sede del tram con erba, filari
  const [v0, v1] = vialeZ, vm = (v0 + v1) / 2, bin = tram ? 3.6 : 0; const DIST = 520; const riga = (x, z, w, d, c = '#e8e6df') => linee.push({ m: M.linea, c, x, y: 0.012, z, w, h: 0.012, d });
  const incr = X.slice(0, -1).map(([, xb]) => xb + VIA / 2); const suIncrocio = (x, m = 1) => incr.some((c) => Math.abs(c - x) < VIA / 2 + m);
  if (viale) {
    if (tram) { X.forEach(([xa, xb]) => { if (Math.abs((xa + xb) / 2) > 800) return; C.box(M.erba, '#6f8a45', (xa + xb) / 2, 0, vm, xb - xa - 1, 0.12, bin * 2 + 0.6); C.box(M.pietra, '#bdb6a8', (xa + xb) / 2, 0, vm - bin - 0.4, xb - xa - 1, 0.16, 0.24); C.box(M.pietra, '#bdb6a8', (xa + xb) / 2, 0, vm + bin + 0.4, xb - xa - 1, 0.16, 0.24); });
      for (const zt of [-1.75, 1.75]) for (const s of [-0.72, 0.72]) C.box(M.metallo, '#a7a9ab', 0, 0.1, vm + zt + s, 1500, 0.05, 0.07); 
      for (let x = -420; x < 420; x += 34) if (!suIncrocio(x)) { C.add('cil8', M.metallo, '#3a3f43', x, 0, vm, 0.16, 6.4, 0.16); C.box(M.metallo, '#3a3f43', x, 6.0, vm, 0.08, 0.08, 5.4); } for (const zt of [-1.75, 1.75]) C.box(M.vernice, '#1b1d1f', 0, 5.75, vm + zt, 1100, 0.025, 0.025); }
    for (const s of [-1, 1]) { const zc = vm + s * ((VIALE / 2 + bin + 0.5) / 2 - 1.0); for (let x = -DIST; x < DIST; x += 7) if (!suIncrocio(x, 3)) riga(x, zc, 3, 0.14); riga(0, vm + s * (VIALE / 2 - MAR - 1.85), DIST * 2, 0.12); 
      // pista ciclabile rossa
      X.forEach(([xa, xb]) => { if (Math.abs(xa) < DIST) linee.push({ m: M.asfalto, c: '#9c5142', x: (xa + xb) / 2, y: 0.008, z: vm + s * (VIALE / 2 - MAR - 0.95), w: xb - xa, h: 0.01, d: 1.65 }); }); }
    if (!canale) C.box(M.lastre, pavimento, 0, 0, v1 - MAR / 2, 1600, 0.15, MAR); 
  }
  // strisce pedonali e linee di arresto sugli incroci del viale
  for (const cx of incr) { if (Math.abs(cx) > 360) continue; const passi = (x, z, lungoX) => { for (let i = 0; i < 6; i++) { const o = (i - 2.5) * 0.98; if (lungoX) riga(x + (i - 2.5) * 1.5, z, 0.62, 3); else riga(x, z + o, 3, 0.5); } };
    passi(cx, v0 + 1.6 - VIA * 0.0, true); passi(cx, v1 - 1.6, true); for (const sx of [-1, 1]) for (const s of [-1, 1]) for (let i = 0; i < 7; i++) { const zc = vm + s * (bin + 1.1 + i * 1.05); if (Math.abs(zc - vm) < VIALE / 2 - MAR - 0.2) riga(cx + sx * (VIA / 2 + 2.4), zc, 3, 0.55); }
    for (const s of [-1, 1]) riga(cx + s * (VIA / 2 + 5), vm + s * (bin + (VIALE / 2 - MAR - bin) / 2 - 0.6), 0.4, VIALE / 2 - MAR - bin - 2.6);
    if (dett && Math.abs(cx) < 200) for (const s of [-1, 1]) { semaforo(C, cx + s * (VIA / 2 + 1), 0.1, v0 - 0.9, s > 0 ? Math.PI / 2 : -Math.PI / 2); semaforo(C, cx - s * (VIA / 2 + 1), 0.1, v1 + 0.9, s > 0 ? -Math.PI / 2 : Math.PI / 2); } }
  // ---- strade secondarie: mezzeria, auto in sosta
  X.slice(0, -1).forEach(([, xb]) => { const cx = xb + VIA / 2; if (Math.abs(cx) > 380) return; for (const [za, zb] of ZZ) { if (Math.abs((za + zb) / 2) > 380) continue; for (let z = za; z < zb; z += 6) riga(cx, z, 0.12, 2.6); } });
  ZZ.forEach(([, zb], i) => { if (i === ZZ.length - 1 || zb === z1 || Math.abs(zb) > 380) return; const cz = zb + VIA / 2; for (let x = -380; x < 380; x += 6) if (!suIncrocio(x, 0)) riga(x, cz, 2.6, 0.12); });

  // ---- palazzi
  const palazzo = (x, z, w, d, ry, lato, dist) => {
    const gc = Math.round(Math.cos(ry)), gs = Math.round(Math.sin(ry)), loc = (lx, lz) => [x + lx * gc + lz * gs, z - lx * gs + lz * gc], ing = gs ? [d, w] : [w, d];
    const vic = dist < 210, k = S.muri[Math.floor(r() * S.muri.length)], col = new THREE.Color(k[1]).offsetHSL((r() - 0.5) * 0.02, (r() - 0.5) * 0.06, (r() - 0.5) * 0.09), torre = alti > 0 && dist > 260 && r() < 0.05 * alti + 0.16 * alti * smoothstep(500, 1100, dist);
    const pn = Math.round(torre ? lerp(12, 26, r()) : lerp(S.piani[0], S.piani[1] + (dist > 500 ? 1.5 : 0), r())), ph = 2.95 + r() * 0.45, pt = r() < 0.7 ? 4.1 : ph, st = r() < S.stile[1] ? 1 : S.stile[0], h = pt + (pn - 1) * ph + (st || r() < 0.6 ? 0.9 : 0.35), falda = !torre && r() < S.falde, passo = S.passo * (0.9 + r() * 0.35) * (torre ? 1.1 : 1), fw = st ? passo * (0.55 + r() * 0.3) : 1.05 + r() * 0.5, fh = st ? ph * (0.55 + 0.2 * r()) : 1.55 + r() * 0.35, acc = 0.3 + r() * 0.35;
    C.facciata(k[0], col, x, 0.1, z, w, h, d, { ry, piano: ph, passo, fw, fh, stile: torre && r() < 0.6 ? 2 : st, terra: pt, accese: acc }); volumi.push([x, z, ...ing, h + (falda ? 4 : 1)]); occl.push([x, z, ...ing, h]);
    if (dist > 620) return; const T = h + 0.1; 
    if (falda) { const hf = Math.min(4.6, d * 0.34); tetti.push({ m: M.tegole, c: new THREE.Color(S.tetti).offsetHSL((r() - 0.5) * 0.02, 0, (r() - 0.5) * 0.09), x, y: T - 0.05, z, w: w + 0.3, h: hf, d: d + 0.9, ry }); if (dist < 360) for (let i = 0; i < 2; i++) { const [cx, cz] = loc((r() - 0.5) * w * 0.7, d * 0.14); C.box(M.mattoni, '#7a5546', cx, T + hf * 0.35, cz, 0.9, hf * 0.65 + 1, 0.7); } }
    else { const sc = r(); if (sc < 0.45 && w > 11) { const [ax, az] = loc(0, -d * 0.06); C.facciata(r() < 0.5 ? k[0] : 4, r() < 0.5 ? col : '#4c5257', ax, T, az, w - 3, 2.9, d * 0.62, { ry, piano: 2.9, passo: passo, fw: fw * 1.15, fh: 1.8, stile: 1, terra: 0.01, accese: acc }); }
      for (let i = 0, n = dist < 360 ? 1 + Math.floor(r() * 4) : 1; i < n; i++) { const [cx, cz] = loc((r() - 0.5) * w * 0.7, (r() - 0.5) * d * 0.55), q = 1 + r() * 2.2; C.box(r() < 0.5 ? M.metallo : M.intonaco, r() < 0.6 ? '#b8bcbd' : '#8d8f90', cx, T, cz, q, sc < 0.45 ? 3.9 : 0.9 + r() * 1.4, q * (0.6 + r() * 0.6), { ry }); }
      if (vic && r() < 0.35) for (let i = 0; i < 3; i++) for (let j = 0; j < Math.floor(w / 3.2); j++) { const [cx, cz] = loc(-w / 2 + 2 + j * 2.2, -d * 0.3 + i * 2.1); if (sc >= 0.45) C.box(M.vetro, '#16233c', cx, T + 0.5, cz, 1.9, 0.06, 1.2, { rx: 0.35, ry, trasp: false }); } }
    // balconi, solo sul lato strada e da vicino
    if (dist < 300 && r() < S.balconi && !torre) { const n = Math.max(1, Math.floor(w / passo + 0.5)), ce = w / n, modo = Math.floor(r() * 3), vetro = r() < 0.4, lung = modo === 2; for (let f = 1; f < pn; f++) { const y = 0.1 + pt + (f - 1) * ph + 0.05; for (let i = 0; i < n; i++) { if (lung ? i % 3 === 2 : modo ? i % 2 !== f % 2 : i % 3 !== 1) continue; const lx = (i + 0.5) * ce - w / 2, bw = lung ? ce : ce * 0.86, [cx, cz] = loc(lx, d / 2 + 0.68), [fx, fz] = loc(lx, d / 2 + 1.3); C.box(M.cemento, '#b9b6ae', cx, y, cz, bw, 0.17, 1.35, { ry }); if (vetro) { C.box(M.vetro, '#9db4bd', fx, y + 0.2, fz, bw - 0.08, 0.85, 0.03, { ry }); C.box(M.metallo, '#4a4f54', fx, y + 1.05, fz, bw, 0.05, 0.06, { ry }); } else { if (vic) { const nb = Math.floor(bw / 0.24); for (let q = 0; q <= nb; q++) { const [bx2, bz2] = loc(lx - bw / 2 + 0.04 + (q / nb) * (bw - 0.08), d / 2 + 1.3); C.box(M.metallo, '#2b2e31', bx2, y + 0.17, bz2, 0.025, 0.9, 0.025, { ry }); } } else C.box(M.vetro, '#30353a', fx, y + 0.2, fz, bw, 0.8, 0.03, { ry, trasp: false }); C.box(M.metallo, '#2b2e31', fx, y + 1.05, fz, bw, 0.05, 0.06, { ry }); }
          for (const s of [-1, 1]) { const [sx, sz] = loc(lx + s * (bw / 2 - 0.02), d / 2 + 0.68); C.box(vetro ? M.vetro : M.metallo, vetro ? '#9db4bd' : '#2b2e31', sx, vetro ? y + 0.2 : y + 1.05, sz, 0.04, vetro ? 0.85 : 0.05, 1.3, { ry }); } if (vic && r() < 0.4) alberi.push({ x: loc(lx + ce * 0.2, 0)[0] + (ry ? 0 : 0), ...(() => { const [px, pz] = loc(lx + bw * 0.25, d / 2 + 0.95); return { x: px, z: pz }; })(), y: y + 0.2, h: 0.75 + r() * 0.5, tipo: 'cespuglio', lod: 1 }); } } }
    // tende dei negozi
    if (vic && pt > 4 && r() < 0.6) { const ct = ['#7d2b26', '#2f4d3f', '#d8cfbd', '#27405e', '#c98f3a'][Math.floor(r() * 5)], n = Math.max(1, Math.floor(w / 5)); for (let i = 0; i < n; i++) if (r() < 0.7) { const [cx, cz] = loc(-w / 2 + (i + 0.5) * (w / n), d / 2 + 0.75); C.box(M.tessuto, ct, cx, 2.95, cz, w / n - 0.8, 0.05, 1.6, { rx: 0.36, ry }); } }
  };
  const isolato = (xa, xb, za, zb) => {
    const cx = (xa + xb) / 2, cz = (za + zb) / 2, dist = Math.hypot(cx, cz), W = xb - xa, Dd = zb - za; if (dist > raggio) return; const marc = dist < 700;
    if (marc) C.box(M.lastre, pavimento, cx, 0, cz, W, 0.15, Dd, { s: 0.2 }); const m = MAR, D = Math.min(12.5, (Dd - 2 * m) / 2 - 5);
    // piazza alberata ogni tanto, mai di fila
    if (dist > 120 && dist < 900 && r() < 0.07) { C.box(M.erba, '#6d8a44', cx, 0.05, cz, W - 8, 0.16, Dd - 8); for (let i = 0; i < 22; i++) alberi.push({ x: cx + (r() - 0.5) * (W - 14), y: 0.2, z: cz + (r() - 0.5) * (Dd - 14), h: 8 + r() * 6, lod: dist > 200 ? 1 : 0 }); return; }
    if (stile === 'moderna' && dist > 60 && r() < 0.55) { // torri e stecche nel verde
      C.box(M.erba, '#71894a', cx, 0.05, cz, W - 10, 0.14, Dd - 10); const n = 1 + Math.floor(r() * 2); for (let i = 0; i < n; i++) palazzo(cx + (n > 1 ? (i - 0.5) * W * 0.46 : 0), cz + (r() - 0.5) * 8, Math.min(W - 20, 18 + r() * 14), 15 + r() * 6, r() < 0.3 && n > 1 ? Math.PI / 2 : 0, 0, dist); if (dist < 700) for (let i = 0; i < 9; i++) alberi.push({ x: cx + (r() - 0.5) * (W - 12), y: 0.15, z: r() < 0.5 ? za + 7 : zb - 7, h: 7 + r() * 5, lod: dist > 200 ? 1 : 0 }); return; }
    const lati = (lung, f) => { let a0 = 0; const out = []; while (a0 < lung - 1) { let l = lerp(...S.lotto, r()) * (dist > 700 ? 1.7 : 1); if (lung - a0 - l < S.lotto[0] * 0.8) l = lung - a0; out.push([a0 + l / 2, l]); a0 += l; } out.forEach(([c, l]) => f(c, l - 0.02)); };
    lati(W - 2 * m, (c, l) => palazzo(xa + m + c, zb - m - D / 2, l, D, 0, 0, dist)); lati(W - 2 * m, (c, l) => palazzo(xa + m + c, za + m + D / 2, l, D, Math.PI, 0, dist));
    const in0 = za + m + D, in1 = zb - m - D; if (in1 - in0 > 9 && dist < 900) { lati(in1 - in0, (c, l) => palazzo(xb - m - D / 2, in0 + c, l, D, Math.PI / 2, 0, dist)); lati(in1 - in0, (c, l) => palazzo(xa + m + D / 2, in0 + c, l, D, -Math.PI / 2, 0, dist)); }
    if (dist < 420) { C.box(M.erba, '#64803f', cx, 0.06, cz, W - 2 * (m + D) - 2, 0.12, Math.max(2, in1 - in0 - 2)); for (let i = 0; i < 5; i++) alberi.push({ x: cx + (r() - 0.5) * (W - 2 * D - 12), y: 0.15, z: cz + (r() - 0.5) * (in1 - in0 - 6), h: 7 + r() * 5, lod: dist > 150 ? 1 : 0 }); }
    // alberi e lampioni sul marciapiede, auto in sosta
    if (dist < 330) { for (let x = xa + 5; x < xb - 4; x += 10.5) for (const z of [za + 0.9, zb - 0.9]) if (r() < 0.62) alberi.push({ x, y: 0.12, z, h: 6 + r() * 2.6, lod: dist > 150 ? 1 : 0 });
      for (let x = xa + 10; x < xb - 4; x += 24) for (const z of [za + 0.5, zb - 0.5]) lampione(C, x, 0.12, z, z < cz ? Math.PI : 0, dist < 200);
      for (const [z, s] of [[za - 1.05, 1], [zb + 1.05, -1]]) { if (z > v0 - 2 && z < v1 + 2) continue; for (let x = xa + 5; x < xb - 5; x += 5.7) if (r() < 0.55) auto.push({ x: x + (r() - 0.5) * 0.6, z, ry: Math.PI / 2 * s, dist }); } for (const [x, s] of [[xa - 1.05, 0], [xb + 1.05, 2]]) for (let z = za + 5; z < zb - 5; z += 5.7) if (r() < 0.5) auto.push({ x, z: z + (r() - 0.5) * 0.6, ry: Math.PI / 2 * s, dist }); }
  };
  const iE = X.findIndex(([xa, xb]) => xa <= 0 && xb >= 0); ZZ.forEach(([za, zb, eroe]) => X.forEach(([xa, xb], ix) => { if (eroe && ix === iE) return; if (eroe && aperto && ix === iE + aperto) { // lato libero per guardare dentro lo spaccato: prato basso
    C.box(M.lastre, pavimento, (xa + xb) / 2, 0, (za + zb) / 2, xb - xa, 0.15, zb - za, { s: 0.2 }); C.box(M.erba, '#6d8a44', (xa + xb) / 2, 0.05, (za + zb) / 2, xb - xa - 7, 0.16, zb - za - 7); return; } isolato(xa, xb, za, zb); }));
  // piazza del protagonista
  C.box(M.lastre, pavimento, 0, 0, 0, spazio.w + 18, 0.15, spazio.d + 18, { s: 0.9 });
  if (dett) { for (let x = -spazio.w / 2 - 4; x <= spazio.w / 2 + 4; x += 9) { if (viale && Math.abs(x) > 6) alberi.push({ x, y: 0.14, z: z1 - 2.2, h: 7 + r() * 2, tipo: 'tonda' }); } for (let x = -spazio.w / 2; x < spazio.w / 2; x += 22) lampione(C, x, 0.14, z1 - 0.7, 0, true); }

  // ---- traffico sul viale (velocita' uguale per corsia: nessuno si tampona) e tram
  const tipi = ['utilitaria', 'berlina', 'suv', 'familiare', 'utilitaria', 'furgone', 'berlina'], veic = auto.filter((_, i) => i % 1 === 0).map((x, i) => ({ ...x, tipo: tipi[Math.floor(r() * tipi.length)], y: 0, dett: dett && x.dist < 75 })), corsie = [];
  if (viale) { const zc = (VIALE / 2 + bin + 0.5) / 2 - 1.0; [[-1, zc - 1.55, 11.5], [-1, zc + 1.4, 10], [1, zc - 1.55, 12], [1, zc + 1.4, 10.4]].forEach(([s, off, vel], k) => { const z = vm + s * off, dir = s > 0 ? 1 : -1, L = 760; const posti = []; corsie.push({ z, dir, vel, L, posti }); let x = r() * 20; while (x < L - 12) { const p0 = x; if (r() < traffico && posti.push(p0)) veic.push({ tipo: k % 2 && r() < 0.06 ? 'autobus' : tipi[Math.floor(r() * tipi.length)], c: TINTE_AUTO[Math.floor(r() * TINTE_AUTO.length)], dett: Boolean(dett && k < 4 && r() < 0.35), corsia: k, moto: (t) => { const q = (((p0 + vel * t) % L) + L) % L; return { x: dir * (q - L / 2), z, ry: dir * Math.PI / 2, s: vel * t + p0 }; } }); x += 15 + r() * 26; } }); }
  if (tram) for (const [s, p0] of [[-1, 330], [1, 420]]) for (let q = 0; q < 3; q++) veic.push({ tipo: 'tram', c: q === 1 ? '#e8e4da' : '#c8372d', dett: true, moto: (t) => { const L = 900, u = (((p0 + 8.5 * t - q * 10.9) % L) + L) % L; return { x: s * (u - L / 2), y: 0.08, z: vm + s * 1.75, ry: s * Math.PI / 2, s: 8.5 * t }; } });
  // ---- passanti: marciapiedi del protagonista, viale e banchine
  if (gente > 0) { const N = Math.round(120 * gente); for (let i = 0; i < N; i++) { const q = r(), v = 1.05 + r() * 0.5, ll = 30 + r() * 50, xx = (r() - 0.5) * 230; if (q < 0.42) persone.push({ x: (r() - 0.5) * (spazio.w + 10) - ll / 2, y: 0.15, z: z1 - 4.4 - r() * 3, v, via: [1, 0.02 * (r() - 0.5), ll], fase: r() }); else if (q < 0.62 && canZ) persone.push({ x: xx, y: 0.12, z: canZ[r() < 0.5 ? 0 : 1] + (r() - 0.5) * 1.2 + 0, v, via: [1, 0, ll * 0.6], fase: r() }); else if (q < 0.8) persone.push({ x: (r() - 0.5) * spazio.w, y: 0.15, z: z1 - 5 - r() * 3, v: 0, ry: r() * 6.28, tel: r() < 0.4 }); else { const c = X[Math.floor(r() * X.length)]; if (Math.abs(c[0]) < 200) persone.push({ x: c[0] + 4, y: 0.15, z: r() < 0.5 ? z0 - VIA - 1.4 : z1 - 1.4, v, via: [1, 0, c[1] - c[0] - 8], fase: r() }); } } }

  // ---- montaggio
  g.add(C.monta()); if (tetti.length) g.add(istanze('falde', tetti, materia(U, {}), U)); if (linee.length) { const l = istanze('box', linee, materia(U, { poligono: -2 }), U, { ombra: false }); g.add(l); }
  const V = creaVeicoli(U, veic); g.add(V.gruppo); const G = creaGente(U, persone, { seme }); g.add(G.gruppo);
  mappaOcclusione(U, occl, 460);
  return { gruppo: g, alberi, volumi, viale: { z0: v0, z1: v1, zm: vm, corsie }, canale: canZ, piazza: { z0, z1 }, incroci: incr, update(t) { V.update(t); G.update(t); } };
}

/** Quanto e' chiuso ogni punto, visto dall'alto: sagome dei palazzi sfocate. Da' contatto con il suolo senza passate in piu'. */
export function mappaOcclusione(U, rett, mezzo, forza = 0.72) {
  const N = 512, c = document.createElement('canvas'); c.width = c.height = N; const x = c.getContext('2d', { willReadFrequently: true }), k = N / (2 * mezzo); x.fillStyle = '#000'; x.fillRect(0, 0, N, N); for (const [cx, cz, w, d, h] of rett) { const v = Math.round(255 * clamp01(0.35 + h / 26)); x.fillStyle = `rgb(${v},${v},${v})`; x.fillRect((cx - w / 2 + mezzo) * k, (cz - d / 2 + mezzo) * k, w * k, d * k); }
  // sfocatura scritta a mano (Safari non ha ctx.filter): due passate a scatola per asse
  const src = x.getImageData(0, 0, N, N).data; let A = new Float32Array(N * N), B = new Float32Array(N * N); for (let i = 0; i < N * N; i++) A[i] = src[i * 4]; const R = Math.max(2, Math.round(3.2 * k)); for (let p = 0; p < 2; p++) { for (const [s, q] of [[1, N], [N, 1]]) { for (let l = 0; l < N; l++) { let a = 0; const o = l * q; for (let i = -R; i <= R; i++) a += A[o + Math.min(N - 1, Math.max(0, i)) * s]; for (let i = 0; i < N; i++) { B[o + i * s] = a / (2 * R + 1); a += A[o + Math.min(N - 1, i + R + 1) * s] - A[o + Math.max(0, i - R) * s]; } } [A, B] = [B, A]; } }
  const d = new Uint8Array(N * N); for (let i = 0; i < N * N; i++) d[i] = A[i]; const t = new THREE.DataTexture(d, N, N, THREE.RedFormat); t.magFilter = t.minFilter = THREE.LinearFilter; t.unpackAlignment = 1; t.needsUpdate = true; U.uOccl.value = t; U.uOcclBox.value.set(0, 0, 1 / (2 * mezzo), forza); return t;
}
export function lampione(C, x, y, z, ry, dett = true) { C.dentro(x, y, z, ry, (c) => { c.add('quarto', M.vernice, '#2b2f32', 0, 0, 0, 0.2, 0.5, 0.2); c.add('cil8', M.vernice, '#2b2f32', 0, 0, 0, 0.11, 5.6, 0.11); c.box(M.vernice, '#2b2f32', 0, 5.55, 0.6, 0.07, 0.07, 1.3); c.box(M.vernice, '#2b2f32', 0, 5.48, 1.15, 0.26, 0.09, 0.62); if (dett) c.box(M.luce, '#ffd9a0', 0, 5.45, 1.15, 0.2, 0.035, 0.5, { s: 1 }); }); }
function semaforo(C, x, y, z, ry) { C.dentro(x, y, z, ry, (c) => { c.add('cil8', M.vernice, '#25282b', 0, 0, 0, 0.12, 3.4, 0.12); c.box(M.vernice, '#1a1c1e', 0, 2.5, 0.12, 0.3, 0.92, 0.24); c.box(M.luce, '#ff3b2c', 0, 3.12, 0.245, 0.17, 0.17, 0.02, { s: 0.5 }); c.box(M.vernice, '#3b3010', 0, 2.86, 0.245, 0.17, 0.17, 0.02); c.box(M.vernice, '#12301a', 0, 2.6, 0.245, 0.17, 0.17, 0.02); }); }
export function barca(C, x, y, z, l, c, r) { const n = 14, W = 1.5; const pts = []; for (let i = 0; i <= n; i++) { const t = i / n * 2 - 1, w = W * Math.pow(1 - Math.pow(Math.abs(t), 3.2), 0.6); pts.push([t * l / 2, w]); }
  const p = [], v = (...a) => p.push(...a); for (let i = 0; i < n; i++) { const [xa, wa] = pts[i], [xb, wb] = pts[i + 1]; for (const s of [1, -1]) { const A = [xa, 0.85, wa * s], B = [xb, 0.85, wb * s], D = [xa, -0.3, wa * 0.7 * s], E = [xb, -0.3, wb * 0.7 * s]; if (s > 0) v(...D, ...E, ...A, ...E, ...B, ...A); else v(...D, ...A, ...E, ...E, ...A, ...B); } v(xa, 0.7, wa, xb, 0.7, wb, xa, 0.7, -wa, xb, 0.7, wb, xb, 0.7, -wb, xa, 0.7, -wa); }
  C.dentro(x, y, z, 0, (k) => { const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.computeVertexNormals(); k.libera(g, M.vernice, c); k.box(M.assi, '#a9835a', -l * 0.05, 0.7, 0, l * 0.5, 0.95, 1.9); k.box(M.vernice, '#ece8df', -l * 0.05, 1.65, 0, l * 0.53, 0.1, 2.15); for (const s of [-1, 1]) for (let i = -2; i <= 2; i++) k.box(M.vetro, '#141a1f', -l * 0.05 + i * l * 0.09, 1.02, s * 0.955, l * 0.055, 0.42, 0.03, { trasp: false }); }); }
