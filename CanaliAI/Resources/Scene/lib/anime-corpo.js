// Combattenti a cartone di CanaliAI: corpo umano proporzionato, vestiti, capelli, volto, tutto in una maglia sola con le ossa.
// Personaggi ORIGINALI: stessi nomi, colori ed elementi dei campioni di fighters.js, ridisegnati come persone.
import { THREE, clamp01, lerp, rng, smoothstep } from './stage.js';
import { V, TAU, rgb, css, mesci, scala, ombraDi, toon, contorno, Maglia, tela, MONDO } from './anime-toon.js';
import { volto, tratto, VOLTI, RIQ } from './anime-volto.js';

/** h altezza, w corporatura, donna; stile capelli: frangia, lati, dietro, corona, su, verso, spettinato, coda, treccia, calotta. */
export const EROI = {
  cenere: { nome: 'Cenere', el: 'fuoco', h: 1.02, w: 1.0, pelle: '#e9b793', occhi: '#f08a24', energia: '#ff7a2a', capelli: '#e4e0e2', capelli2: '#ff7b3d', veste: '#3a333d', veste2: '#a8323a', calzoni: '#2f2c38', stivali: '#4a3a38', cinta: '#d9a15a', accento: '#ff7b3d', manto: '#3a333d', fodera: '#b63a35', panno: 'falde', maniche: 'lunghe', collo: 'alto', disegno: 'giacca', segno: 'zigomo', stile: { frangia: 0.3, lati: 0.12, dietro: 0.12, corona: 0.42, su: 0.72, verso: 0.5, caos: 0.4 } },
  zefira: { nome: 'Zefira', el: 'vento', donna: true, h: 0.96, w: 0.84, pelle: '#f6cfb0', occhi: '#2fae8f', energia: '#5fe8c8', capelli: '#2c7f86', veste: '#f3f1e8', veste2: '#1f5f63', calzoni: '#24586a', stivali: '#f3efe4', cinta: '#f2795c', accento: '#f2795c', manto: '#f2795c', fodera: '#d4553f', panno: 'sciarpa', maniche: 'corte', collo: 'sciarpa', disegno: 'incrocio', stile: { frangia: 0.2, lati: 0.6, dietro: 0.12, corona: 0.35, su: 0.15, verso: -0.35, caos: 0.16, coda: 0.62 } },
  basalto: { nome: 'Basalto', el: 'pietra', h: 1.13, w: 1.34, pelle: '#9a6444', occhi: '#ffb13a', energia: '#ffa03a', capelli: '#2a2628', veste: '#6a6f7a', veste2: '#3a3e48', calzoni: '#4b4338', stivali: '#33302f', cinta: '#c98d3a', accento: '#8d94a0', panno: '', maniche: 'nude', collo: '', disegno: 'corazza', barba: true, spalle: 'pietra', stile: { frangia: 0, lati: 0, dietro: 0.1, corona: 0.42, su: 1, verso: 0, caos: 0.1, cresta: true, calotta: 0.5 } },
  lumen: { nome: 'Lumen', el: 'luce', h: 1.07, w: 0.92, pelle: '#c98d63', occhi: '#e8c03a', energia: '#ffe07a', capelli: '#f4efe0', veste: '#f1e7cf', veste2: '#39407a', calzoni: '#39407a', stivali: '#c9a25a', cinta: '#c9a25a', accento: '#c9a25a', manto: '#f4ecd8', fodera: '#39407a', panno: 'mantello', maniche: 'lunghe', collo: 'alto', disegno: 'incrocio', segno: 'fronte', stile: { frangia: 0.25, lati: 0.9, dietro: 1.0, corona: 0.2, su: 0.1, verso: 0.2, caos: 0.08 } },
  ottone: { nome: 'Ottone', el: 'ingranaggi', h: 0.95, w: 1.16, pelle: '#efc09a', occhi: '#4f8f6f', energia: '#8ff0d0', capelli: '#9a5230', veste: '#7a5638', veste2: '#e8d9b8', calzoni: '#4a5a52', stivali: '#4a3323', cinta: '#c68a3e', accento: '#d79a45', panno: '', maniche: 'corte', collo: '', disegno: 'cinghie', braccio: 'metallo', occhiali: true, stile: { frangia: 0.22, lati: 0.25, dietro: 0.15, corona: 0.35, su: 0.55, verso: 0.1, caos: 0.6 } },
  marea: { nome: 'Marea', el: 'acqua', donna: true, h: 1.0, w: 0.88, pelle: '#d9a37e', occhi: '#3f8fe0', energia: '#66e6ff', capelli: '#2b3f8f', veste: '#3a7bd0', veste2: '#e9eef8', calzoni: '#e9eef8', stivali: '#1b2f66', cinta: '#c6a3f2', accento: '#c6a3f2', manto: '#3a7bd0', fodera: '#1b2f66', panno: 'falde', maniche: 'lunghe', collo: '', disegno: 'onda', stile: { frangia: 0.24, lati: 0.95, dietro: 1.25, corona: 0.2, su: 0.05, verso: 0.55, caos: 0.12 } },
  felce: { nome: 'Felce', el: 'foglie', h: 1.03, w: 0.98, pelle: '#7a4e34', occhi: '#a8d83a', energia: '#c9f56a', capelli: '#3f6f36', veste: '#8a6a45', veste2: '#e3d6a8', calzoni: '#56683c', stivali: '#4a3827', cinta: '#58a848', accento: '#58a848', manto: '#4f8f3f', fodera: '#2f5a2c', panno: 'mantello', maniche: 'corte', collo: 'sciarpa', disegno: 'incrocio', segno: 'strisce', stile: { frangia: 0.25, lati: 0.45, dietro: 0.35, corona: 0.4, su: 0.4, verso: -0.2, caos: 0.5 } },
  notturna: { nome: 'Notturna', el: 'ombra', donna: true, h: 1.02, w: 0.86, pelle: '#eadcf0', occhi: '#a45cf0', energia: '#b86bff', capelli: '#241a33', veste: '#4d3a86', veste2: '#251c44', calzoni: '#251c44', stivali: '#17122b', cinta: '#d8d2ea', accento: '#d8d2ea', manto: '#33265f', fodera: '#8a5fd0', panno: 'mantello', maniche: 'lunghe', collo: 'alto', disegno: 'luna', pupilla: 'fessura', stile: { frangia: 0.26, lati: 1.05, dietro: 1.3, corona: 0.05, su: 0, verso: 0, caos: 0.05 } },
};

// ---------------------------------------------------------------- scheletro
export const OSSA = ['bacino', 'vita', 'petto', 'collo', 'testa', 'brL', 'avL', 'puL', 'apL', 'brR', 'avR', 'puR', 'apR', 'coL', 'gaL', 'piL', 'coR', 'gaR', 'piR'];
const N = Object.fromEntries(OSSA.map((k, i) => [k, i])), A0 = 0.75;
export const MIS = { bacino: 0.94, anca: 0.09, ancaY: -0.04, coscia: 0.42, gamba: 0.405, vita: 0.1, petto: 0.14, collo: 0.28, testa: 0.085, spalla: 0.165, spallaY: 0.215, braccio: 0.28, avambraccio: 0.25 };

function ossa(F) {
  const B = {}, mk = (n, p, x, y, z) => { const b = new THREE.Bone(); b.name = n; b.position.set(x, y, z); if (p) B[p].add(b); B[n] = b; return b; }, sw = F.donna ? 0.94 : 1 + (F.w - 1) * 0.55, M = MIS;
  mk('bacino', null, 0, M.bacino, 0); mk('vita', 'bacino', 0, M.vita, 0); mk('petto', 'vita', 0, M.petto, 0); mk('collo', 'petto', 0, M.collo, -0.01); mk('testa', 'collo', 0, M.testa, 0.012);
  for (const [k, s] of [['L', 1], ['R', -1]]) { mk('br' + k, 'petto', s * M.spalla * sw, M.spallaY, -0.01).rotation.z = s * A0; mk('av' + k, 'br' + k, 0, -M.braccio, 0); mk('pu' + k, 'av' + k, 0, -M.avambraccio, 0); mk('ap' + k, 'av' + k, 0, -M.avambraccio, 0); mk('co' + k, 'bacino', s * M.anca * (F.donna ? 0.98 : 1 + (F.w - 1) * 0.5), M.ancaY, 0); mk('ga' + k, 'co' + k, 0, -M.coscia, 0); mk('pi' + k, 'ga' + k, 0, -M.gamba, 0); }
  return B;
}

// ---------------------------------------------------------------- testa (unita' = frazione dell'altezza del cranio)
const HT = 0.262, tab = (t, v) => { let i = 0; while (i < t.length - 2 && v > t[i + 1][0]) i++; const [a, b] = [t[i], t[i + 1]], k = clamp01((v - a[0]) / (b[0] - a[0])), m = (j) => { const p = t[Math.max(0, j - 1)], q = t[Math.min(t.length - 1, j + 1)]; return (q[1] - p[1]) / (q[0] - p[0] || 1); }, d = b[0] - a[0], k2 = k * k, k3 = k2 * k; return (2 * k3 - 3 * k2 + 1) * a[1] + (k3 - 2 * k2 + k) * d * m(i) + (-2 * k3 + 3 * k2) * b[1] + (k3 - k2) * d * m(i + 1); };
const LARGO = [[0, 0.075], [0.05, 0.135], [0.13, 0.205], [0.22, 0.268], [0.33, 0.315], [0.45, 0.338], [0.58, 0.35], [0.7, 0.342], [0.82, 0.29], [0.92, 0.19], [1, 0.02]], AVANTI = [[0, 0.3], [0.05, 0.345], [0.14, 0.352], [0.25, 0.36], [0.36, 0.362], [0.46, 0.35], [0.58, 0.366], [0.7, 0.36], [0.82, 0.31], [0.92, 0.205], [1, 0.02]], DIETRO = [[0, 0.14], [0.05, 0.08], [0.13, -0.03], [0.22, -0.17], [0.33, -0.29], [0.45, -0.37], [0.58, -0.415], [0.7, -0.405], [0.82, -0.34], [0.92, -0.22], [1, -0.02]];
/** Punto del cranio: a = giro (0 davanti, + a sinistra del personaggio), v = altezza 0..1, g = quanto sta fuori. */
function cranio(a, v, g = 0, F = {}) { const w = tab(LARGO, v) * (F.donna ? 0.95 : 1 + ((F.w || 1) - 1) * 0.18 * (1 - v)), f = tab(AVANTI, v), b = tab(DIETRO, v), c = (f + b) / 2 + 0.05 * (1 - v), s = Math.sin(a), k = Math.cos(a), e = k > 0 ? 0.86 : 1, x = Math.sign(s) * Math.pow(Math.abs(s), e) * (w + g), z = k >= 0 ? c + Math.pow(k, 0.9) * (f - c + g) : c + k * (c - b + g); return V(x * HT, (v - 0.09) * HT + (v > 0.9 ? g * HT * (v - 0.9) * 8 : 0), (z - 0.03) * HT); }

/** Ciocca a punta: radice p, direzione d, incurvatura c, larga r; `su` = verso fuori dal cranio. */
function ciocca(M, p, d, c, len, r, fuori, col, omb, seme, o = {}) {
  const st = [], n = o.n || 6, z = V(), x = V(), t = V(); let q = p.clone();
  for (let i = 0; i <= n; i++) {
    const k = i / n; q = p.clone().addScaledVector(d, len * k).addScaledVector(c, len * k * k); t.copy(d).addScaledVector(c, 2 * k).normalize(); z.copy(fuori).addScaledVector(t, -fuori.dot(t)).normalize(); x.crossVectors(t, z);
    const s = i === n ? 0.02 : Math.pow(Math.sin(Math.PI * (0.32 + 0.68 * (1 - k))) * 0.5 + 0.5, 0.8) * Math.pow(1 - k, 0.62) * 1.25, cc = o.punta && k > 0.62 ? o.punta : [col, omb];
    st.push({ c: q, x: x.clone(), z: z.clone(), a: r * s, b: r * s * (o.spesso || 0.5), n: 1.7, col: cc[0], omb: cc[1], w: [[N.testa, 1]], q: [0.04, o.linea ?? 0.9, seme, (o.flex ?? 1) * k * k] });
  }
  M.tubo(st, 8, { tipo: 2 });
}
function capelli(M, F, conv) {
  const S = F.stile, r = rng(F.nome.length * 97 + F.nome.charCodeAt(1)), col = rgb(F.capelli), omb = ombraDi(F.capelli), punta = F.capelli2 ? [rgb(F.capelli2), ombraDi(F.capelli2)] : null, giu = V(0, -1, 0);
  // calotta: segue il cranio sopra l'attaccatura
  const attac = (a) => { const q = Math.abs(a) / Math.PI, f = S.calotta ?? 0; return q < 0.3 ? 0.77 : q < 0.5 ? lerp(0.77, f ? 0.62 : 0.42, (q - 0.3) / 0.2) : lerp(f ? 0.62 : 0.42, 0.14, clamp01((q - 0.5) / 0.22)); }, righe = 9, giro = 30;
  const st = []; for (let i = 0; i <= righe; i++) st.push({ c: V(), x: V(1), z: V(0, 0, 1), a: 1, b: 1, col, omb, w: [[N.testa, 1]], q: [0, 1, 0.5, 0] });
  M.tubo(st, giro, { tipo: 2, piega: (p, i, u) => { const a = (u * 2 - 1) * Math.PI, v0 = attac(a), k = i / righe, v = lerp(v0, 0.998, k); p.copy(conv(cranio(a, v, S.cresta ? 0.012 : 0.03 * smoothstep(0, 0.12, k) + 0.012, F))); } });
  const fila = (n, a0, a1, v0, fn) => { for (let i = 0; i < n; i++) { const q = n > 1 ? i / (n - 1) : 0.5, a = lerp(a0, a1, q) + (r() - 0.5) * 0.12, v = v0 + (r() - 0.5) * 0.05, p = cranio(a, v, 0.0, F), f = cranio(a, v, 0.2, F).sub(p).normalize(); fn(conv(p), f, a, q, (r() - 0.5) * 2); } }, K = HT, C = S.caos;
  if (S.cresta) { for (let i = 0; i < 11; i++) { const q = i / 10, a = q < 0.45 ? 0 : Math.PI, v = q < 0.45 ? lerp(0.74, 0.995, q / 0.45) : lerp(0.995, 0.42, (q - 0.45) / 0.55), p = cranio(a, v, -0.02, F), f = cranio(a, v, 0.2, F).sub(p).normalize(), d = f.clone().add(V(0, 0.35, -0.55)).normalize(); for (const l of [-1, 0, 1]) ciocca(M, conv(p.clone()).add(V(l * 0.018, 0, 0)), d.clone().add(V(l * 0.18, 0, 0)).normalize(), V(0, 0.05, -0.35), K * S.corona * (0.8 + 0.3 * r()), 0.024, V(l * 0.6 + 0.01, 0.3, 1).normalize(), col, omb, r(), { flex: 0.5, n: 5 }); } return; }
  // dietro: strati lunghi che scendono sulla nuca
  if (S.dietro > 0.05) for (const [n, v, k] of [[7, 0.5, 1], [7, 0.68, 0.9], [5, 0.82, 0.8]]) fila(n, 1.75, TAU - 1.75, v, (p, f, a, q, e) => { const su = S.su * 0.75, d = f.clone().multiplyScalar(0.35 + su * 0.75).add(V(0, -0.8 + su * 0.75, -0.1)).add(V(e * C * 0.5, e * C * 0.25, 0)).normalize(); ciocca(M, p, d, V(e * 0.12, -0.35 + su * 0.15, -0.06), K * (0.45 + 1.25 * S.dietro) * k * (1 + e * 0.16 * (0.4 + C)), 0.05, f, col, omb, r(), { punta: S.su > 0.5 && r() < 0.6 ? punta : null, flex: 0.6 + S.dietro * 0.6, spesso: 0.4 }); });
  // corona: volume in alto
  if (S.corona > 0.08) for (const [n, v, k] of [[7, 0.8, 0.85], [6, 0.9, 1], [4, 0.965, 1.05]]) fila(n, S.su > 0.5 ? 0.55 : 1.0, TAU - (S.su > 0.5 ? 0.55 : 1.0), v, (p, f, a, q, e) => { const d = f.clone().multiplyScalar(0.55).add(V((S.verso || 0) * 0.25 + e * C * 0.5, S.su * 1.05 - 0.15, -0.62 + 0.3 * S.su)).normalize(); ciocca(M, p, d, V(e * 0.15, -0.45 + 0.4 * S.su, -0.3), K * (0.35 + 0.75 * S.corona) * k * (1 + e * 0.22), 0.052, f, col, omb, r(), { punta, flex: 0.55 }); });
  // lati davanti alle orecchie
  if (S.lati > 0.05) for (const l of [1, -1]) for (const [a, v, k] of [[1.12, 0.74, 1], [1.38, 0.7, 0.92], [1.62, 0.66, 0.85]]) { const p = cranio(l * a, v, 0.01, F), f = cranio(l * a, v, 0.2, F).sub(p).normalize(), e = (r() - 0.5) * 2; ciocca(M, conv(p), f.clone().multiplyScalar(0.3).add(V(0, -1, 0.08 + e * 0.1 * C)).normalize(), V(-l * 0.16, -0.05, 0.03 + e * 0.1), K * (0.4 + 1.0 * S.lati) * k, 0.03, f, col, omb, r(), { flex: 0.5 + S.lati * 0.5, spesso: 0.42 }); }
  // frangia
  if (S.frangia > 0.02) { const n = 7; fila(n, 1.0, -1.0, 0.83, (p, f, a, q, e) => { const lato = q * 2 - 1, d = f.clone().multiplyScalar(0.62 + 0.55 * S.su).add(V(Math.sign(Math.sin(a)) * 0.0 + (a > 0 ? 1 : -1) * 0.22 * Math.min(1, Math.abs(lato) * 2) + S.verso * 0.5, -0.62 + 1.0 * S.su * 0.6, 0.12)).add(V(e * C * 0.35, 0, 0)).normalize(); ciocca(M, p, d, V(S.verso * 0.25 - lato * 0.05, -0.75, -0.16), K * (0.17 + 0.42 * S.frangia) * (1 + e * 0.16) * (1 + 0.95 * lato * lato), 0.038, f, col, omb, r(), { flex: 0.45, spesso: 0.36, punta: S.su > 0.6 && r() < 0.3 ? punta : null }); }); }
}

// ---------------------------------------------------------------- corpo e vestiti
function disegnoVeste(c, F, x, y, w, h) {
  // tela del busto: u 0..1 intorno (0.5 davanti), v dal basso (0 = fianchi, 1 = collo)
  c.save(); c.translate(x, y + h); c.scale(w, -h); c.beginPath(); c.rect(0, 0, 1, 1); c.clip(); const L = css(scala(ombraDi(F.veste), 0.42)), t = (p, col) => tratto(c, p.map(([a, b, s]) => [a * 1000, b * 1000, s]), col), P = (p, col) => { c.beginPath(); p.forEach((q, i) => c[i ? 'lineTo' : 'moveTo'](q[0] * 1000, q[1] * 1000)); c.closePath(); c.fillStyle = col; c.fill(); }; c.scale(0.001, 0.001);
  const cint = () => { P([[0, 0.23], [1, 0.23], [1, 0.33], [0, 0.33]], css(F.cinta)); t([[0, 0.23, 7], [0.5, 0.225, 7], [1, 0.23, 7]], L); t([[0, 0.33, 7], [0.5, 0.335, 7], [1, 0.33, 7]], L); };
  if (F.disegno === 'giacca') { P([[0.40, 1], [0.60, 1], [0.545, 0.62], [0.53, 0], [0.47, 0], [0.455, 0.62]], css(F.veste2)); for (const s of [1, -1]) { const X = (v) => 0.5 + s * v; P([[X(0.10), 1], [X(0.045), 0.62], [X(0.03), 0], [X(0.044), 0], [X(0.06), 0.61], [X(0.135), 0.95], [X(0.135), 1]], css(F.accento)); t([[X(0.045), 0.62, 6], [X(0.03), 0, 6]], L); t([[X(0.13), 1, 5], [X(0.062), 0.62, 5], [X(0.045), 0, 5]], L); t([[X(0.13), 0.55, 0], [X(0.17), 0.52, 5], [X(0.2), 0.53, 0]], L); } t([[0.5, 0.95, 3], [0.5, 0.3, 4]], css(scala(ombraDi(F.veste2), 0.6))); cint(); P([[0.475, 0.215], [0.525, 0.215], [0.525, 0.345], [0.475, 0.345]], css(mesci(F.cinta, '#fff4d8', 0.5))); }
  else if (F.disegno === 'incrocio') { P([[0.43, 1], [0.575, 1], [0.52, 0.78]], css(F.veste2)); P([[0.60, 1], [0.555, 1], [0.36, 0.42], [0.32, 0.3], [0.36, 0.3], [0.40, 0.42]], css(F.veste2)); P([[0.40, 1], [0.44, 1], [0.515, 0.8], [0.495, 0.72]], css(F.veste2)); t([[0.6, 1, 6], [0.40, 0.42, 6], [0.35, 0.3, 6]], L); t([[0.555, 1, 5], [0.36, 0.42, 5], [0.32, 0.3, 5]], L); cint(); t([[0.62, 0.34, 0], [0.6, 0.1, 9], [0.62, 0, 9]], css(scala(F.cinta, 0.6))); }
  else if (F.disegno === 'corazza') { for (const s of [1, -1]) { const X = (v) => 0.5 + s * v; P([[X(0.01), 0.93], [X(0.15), 0.93], [X(0.18), 0.72], [X(0.1), 0.6], [X(0.01), 0.63]], css(mesci(F.veste, '#ffffff', 0.12))); t([[X(0.01), 0.62, 6], [X(0.1), 0.595, 8], [X(0.18), 0.72, 6], [X(0.155), 0.95, 3]], L); t([[X(0.02), 0.5, 0], [X(0.07), 0.49, 5], [X(0.11), 0.52, 0]], L); } t([[0.5, 0.95, 4], [0.5, 0.36, 6]], L); P([[0.5, 0.86], [0.53, 0.77], [0.5, 0.68], [0.47, 0.77]], css(F.energia)); cint(); }
  else if (F.disegno === 'cinghie') { P([[0.38, 1], [0.62, 1], [0.56, 0.34], [0.44, 0.34]], css(F.veste2)); for (const s of [1, -1]) { const X = (v) => 0.5 + s * v; P([[X(0.12), 1], [X(0.155), 1], [X(0.095), 0.3], [X(0.06), 0.3]], css(F.accento)); t([[X(0.12), 1, 5], [X(0.06), 0.3, 5]], L); t([[X(0.155), 1, 5], [X(0.095), 0.3, 5]], L); } P([[0.40, 0.66], [0.60, 0.66], [0.60, 0.6], [0.40, 0.6]], css(F.accento)); cint(); P([[0.46, 0.2], [0.54, 0.2], [0.54, 0.36], [0.46, 0.36]], css(mesci(F.cinta, '#ffffff', 0.35))); }
  else if (F.disegno === 'onda') { P([[0.42, 1], [0.58, 1], [0.5, 0.8]], css(F.veste2)); const o = []; for (let i = 0; i <= 40; i++) o.push([i / 40, 0.55 + 0.05 * Math.sin(i * 0.95)]); for (let i = 40; i >= 0; i--) o.push([i / 40, 0.47 + 0.05 * Math.sin(i * 0.95 + 0.5)]); P(o, css(F.accento)); t([[0.42, 1, 5], [0.5, 0.8, 6], [0.58, 1, 5]], L); cint(); }
  else { P([[0.44, 1], [0.56, 1], [0.53, 0.86], [0.47, 0.86]], css(F.pelle)); t([[0.44, 1, 5], [0.47, 0.86, 6], [0.53, 0.86, 6], [0.56, 1, 5]], L); c.beginPath(); c.ellipse(500, 690, 34, 74, 0, 0.6, 5.2); c.ellipse(512, 690, 26, 58, 0, 5.2, 0.6, true); c.closePath(); c.fillStyle = css(F.accento); c.fill(); t([[0.5, 0.6, 3], [0.5, 0.34, 5]], L); cint(); }
  c.restore();
}

function costruisci(F, B) {
  const M = new Maglia(), w = F.w, m = {}, f = F.donna; for (const k in B) m[k] = V().setFromMatrixPosition(B[k].matrixWorld);
  const c2 = (h, p) => ({ col: rgb(h), omb: ombraDi(h, p) }), PEL = c2(F.pelle, true), VES = c2(F.veste), VE2 = c2(F.veste2), CAL = c2(F.calzoni), STI = c2(F.stivali), ACC = c2(F.accento), CIN = c2(F.cinta), X = V(1), Y = V(0, 1, 0), Z = V(0, 0, 1);
  const st = (c, a, b, q, C, W, o = {}) => ({ c, x: q[0], z: q[1], a, b, n: o.n || 2, ...C, w: W, q: [o.luce || 0, o.linea ?? 1, o.pieghe ?? 0, 0], v: o.v });
  // ---- busto
  const busto = f ? [[0.86, .12, .1], [0.9, .15, .112], [0.95, .152, .108], [1.0, .13, .092], [1.06, .108, .08], [1.12, .11, .083], [1.19, .134, .1], [1.26, .15, .112], [1.32, .158, .102], [1.37, .155, .088], [1.41, .12, .074], [1.445, .062, .055]] : [[0.86, .125, .1], [0.9, .145, .11], [0.95, .15, .106], [1.0, .14, .096], [1.06, .13, .09], [1.12, .136, .094], [1.19, .158, .108], [1.26, .178, .118], [1.32, .184, .114], [1.37, .176, .098], [1.41, .135, .08], [1.445, .068, .06]];
  const pesoB = (y) => { const a = smoothstep(0.98, 1.1, y), b = smoothstep(1.12, 1.24, y); return [[N.bacino, 1 - a], [N.vita, a * (1 - b)], [N.petto, a * b]]; };
  const larg = (y) => 1 + (w - 1) * (0.9 + 0.25 * smoothstep(1.05, 1.3, y));
  M.tubo(busto.map(([y, a, b], i) => st(V(0, y, i > 8 ? -0.012 : 0), a * larg(y), b * (1 + (w - 1) * 0.8), [X, Z], y < 0.93 ? CAL : VES, pesoB(y), { n: 2.4, pieghe: 0.3, v: clamp01((y - 0.93) / 0.515) })), 32, { tipo: 1, v: 2, mappa: (u, v) => [u, (1 - RIQ.h / 1536) * v * 0.98 + 0.004] });
  // collo
  M.tubo([[1.42, .058], [1.46, .05], [1.51, .048], [1.55, .05]].map(([y, a]) => st(V(0, y, -0.008 + (y - 1.42) * 0.1), a * lerp(1, w, 0.8), a * lerp(1, w, 0.8), [X, Z], PEL, [[N.petto, 1 - smoothstep(1.42, 1.47, y)], [N.collo, smoothstep(1.42, 1.47, y)]], { luce: -0.35 })), 16);
  // ---- gambe
  for (const [k, s] of [['L', 1], ['R', -1]]) {
    const co = m['co' + k], gi = m['ga' + k], pi = m['pi' + k], x0 = co.x, lar = 1 + (w - 1) * 0.8, W = (y) => { const a = smoothstep(0.92, 0.8, y), b = smoothstep(gi.y + 0.05, gi.y - 0.05, y), c = smoothstep(pi.y + 0.04, pi.y - 0.005, y); return [[N.bacino, 1 - a], [N['co' + k], a * (1 - b)], [N['ga' + k], a * b * (1 - c)], [N['pi' + k], a * b * c]]; };
    const largo = F.gambe === 'dritti' ? 0 : 1, T = [[0.93, .07, .085, -.02], [0.87, .092, .1, -.004], [0.8, .092, .1, .0], [0.7, .082 + .012 * largo, .09 + .012 * largo, 0], [0.6, .072 + .02 * largo, .078 + .02 * largo, .002], [0.52, .062 + .024 * largo, .068 + .022 * largo, .008], [0.46, .06 + .026 * largo, .066 + .022 * largo, .008], [0.4, .06 + .026 * largo, .068 + .024 * largo, -.004], [0.34, .056 + .014 * largo, .062 + .014 * largo, -.008], [0.3, .05, .056, -.006]];
    M.tubo(T.map(([y, a, b, z]) => st(V(x0 + s * (y > 0.9 ? -0.012 : 0), y, z), a * lar, b * lar, [X, Z], CAL, W(y), { n: 2.1, pieghe: 0.62 })).reverse(), 20, { tipo: 1, v: 2 });
    // stivale: gambale con risvolto, poi il piede da tacco a punta
    const G = [[0.36, .064, .07, -.006, ACC], [0.325, .066, .072, -.006, ACC], [0.325, .06, .066, -.006, STI], [0.24, .053, .06, -.008, STI], [0.15, .044, .05, -.002, STI], [0.09, .043, .052, .004, STI], [0.05, .04, .055, .008, STI]];
    M.tubo(G.map(([y, a, b, z, C]) => st(V(x0, y, z), a * lar, b * lar, [X, Z], C, W(y), { pieghe: 0.25 })).reverse(), 18, { tipo: 1, v: 2 });
    const Pd = [[-.076, .042, .002, .002], [-.074, .042, .016, .014], [-.07, .042, .026, .022], [-.062, .046, .034, .036], [-.02, .05, .042, .044], [.03, .046, .046, .046], [.08, .038, .049, .036], [.125, .032, .048, .029], [.16, .027, .04, .024], [.182, .022, .02, .016], [.187, .02, .002, .002]];
    M.tubo(Pd.map(([z, y, a, b]) => st(V(x0 + s * Math.max(0, z) * 0.08, y - 0.0, z), a * lerp(1, w, 0.6), b, [V(1), V(0, 1, 0)], STI, [[N['pi' + k], 1]], { n: 2.6 })).map((q) => ({ ...q, x: V(-1), z: V(0, 1, 0) })), 16, { tipo: 1 });
    // suola
    M.tubo([[-.083, .002], [-.08, .028], [-.05, .038], [.0, .04], [.08, .052], [.14, .05], [.18, .032], [.192, .004]].map(([z, a]) => ({ ...st(V(x0 + s * Math.max(0, z) * 0.08, 0.009, z), a * lerp(1, w, 0.6), 0.013, [V(-1), V(0, 1, 0)], c2(css2hex(scala(F.stivali, 0.55))), [[N['pi' + k], 1]], { n: 5, linea: 0.5 }) })), 14);
  }
  // cinta con capi annodati e falda del vestito
  const falda = F.disegno === 'corazza' || F.disegno === 'cinghie' ? 0.06 : 0.17; M.tubo([[1.045, .134, .097], [1.0, .15, .108], [0.95, .166, .125], [0.95 - falda * 0.5, .182, .146], [0.95 - falda, .196, .162], [0.95 - falda, .19, .156], [0.95 - falda * 0.5, .174, .138]].map(([y, a, b]) => st(V(0, y, 0), a * larg(1) * (f ? 0.98 : 1), b * larg(1), [X, Z], VES, y > 1 ? pesoB(y) : [[N.bacino, 1]], { n: 2.3, pieghe: 0.7, v: clamp01((y - 0.93) / 0.515) })).reverse(), 32, { tipo: 1, v: 2, mappa: (u, v) => (v > 0 ? [u, (1 - RIQ.h / 1536) * v * 0.98 + 0.004] : [u, 0.002]), piega: (p, i) => { if (i < 5 && i > 0) p.y += 0; } });
  // ---- braccia: stessa costruzione, lungo la direzione di riposo
  for (const [k, s] of [['L', 1], ['R', -1]]) {
    const S0 = m['br' + k], D = V(s * Math.sin(A0), -Math.cos(A0), 0), za = Z.clone(), xa = V().crossVectors(D, za), g = Math.pow(w, 1.15) * (f ? 0.86 : 1), at = (t) => S0.clone().addScaledVector(D, t), E = MIS.braccio, U = E + MIS.avambraccio;
    const W = (t) => { const a = smoothstep(-0.05, 0.055, t), b = smoothstep(E - 0.045, E + 0.045, t); return [[N.petto, 1 - a], [N['br' + k], a * (1 - b)], [N['av' + k], a * b]]; };
    const nudo = [[-.075, .05, .058], [-.03, .062, .066], [.02, .064, .066], [.07, .058, .06], [.13, .05, .053], [.19, .047, .05], [.245, .042, .043], [E, .04, .041], [E + .05, .046, .045], [E + .1, .044, .042], [E + .17, .035, .034], [U - .02, .028, .031], [U + .01, .027, .031]];
    const larga = F.maniche === 'lunghe', corta = F.maniche === 'corte', pelleDa = larga ? 9 : corta ? 0.16 : F.maniche === 'nude' ? -1 : 9;
    M.tubo(nudo.map(([t, a, b]) => { const z = t < pelleDa || larga; return st(at(t), a * g + (larga ? 0.007 + 0.006 * smoothstep(0.1, 0.25, t) : 0), b * g + (larga ? 0.007 : 0), [xa, za], F.maniche === 'nude' && t < 0 ? PEL : larga ? VES : PEL, W(t), { pieghe: larga ? 0.62 : 0.0 }); }), 18, { tipo: larga ? 1 : 0, v: 2 });
    if (corta) M.tubo([[-.08, .058, .066], [-.03, .073, .077], [.03, .078, .08], [.09, .076, .079], [.145, .079, .082], [.145, .07, .073], [.1, .066, .07]].map(([t, a, b]) => st(at(t), a * g, b * g, [xa, za], VES, W(t), { pieghe: 0.5 })), 20, { tipo: 1, v: 2 });
    // avambraccio: bende, polsino o bracciale di metallo
    const met = F.braccio === 'metallo' && k === 'R'; if (met) M.tubo([[E + .03, .054, .054], [E + .05, .062, .062], [E + .1, .062, .06], [E + .1, .056, .054], [E + .12, .056, .054], [E + .12, .06, .058], [E + .19, .052, .05], [U - .015, .046, .046], [U - .01, .036, .036]].map(([t, a, b]) => st(at(t), a * g, b * g, [xa, za], ACC, W(t))), 20, { tipo: 3 });
    else if (larga) M.tubo([[U - .075, .041, .044], [U - .07, .049, .051], [U - .02, .05, .052], [U - .015, .036, .038]].map(([t, a, b]) => st(at(t), a * g, b * g, [xa, za], ACC, W(t), { pieghe: 0.2 })), 18, { tipo: 1 });
    else { const q = []; for (let i = 0; i < 7; i++) { const t = E + 0.055 + i * 0.026, a = lerp(.047, .033, i / 6); q.push([t, a], [t + 0.02, a + 0.002], [t + 0.024, a - 0.003]); } M.tubo(q.map(([t, a]) => st(at(t), a * g + 0.003, a * g + 0.004, [xa, za], c2(F.bende || F.veste2), W(t))), 18, { tipo: 1 }); }
    if (F.spalle === 'pietra') { M.geo(new THREE.DodecahedronGeometry(0.115, 0), new THREE.Matrix4().compose(at(0.0).add(V(s * 0.012, 0.03, 0)), new THREE.Quaternion().setFromEuler(new THREE.Euler(0.3, s * 0.5, s * 0.6)), V(1.05, 0.8, 1.1)), ACC.col, ACC.omb, [[N['br' + k], 0.6], [N.petto, 0.4]]); M.geo(new THREE.DodecahedronGeometry(0.075, 0), new THREE.Matrix4().compose(at(0.1).add(V(s * 0.02, 0.005, 0)), new THREE.Quaternion().setFromEuler(new THREE.Euler(0.8, s, 0.2)), V(1.1, 0.8, 1.2)), ACC.col, ACC.omb, [[N['br' + k], 1]]); }
    // ---- mani: pugno su un osso, mano aperta sull'altro (se ne vede una alla volta)
    const mano = met ? ACC : F.guanti ? c2(F.guanti) : PEL, tm = met ? 3 : 0, gg = lerp(1, w, 0.7) * (f ? 0.88 : 1), P = (t, x, z) => at(U + t * gg).addScaledVector(xa, x * gg).addScaledVector(za, z * gg);
    const capsula = (pts, r, osso, linea = 0.75) => { const q = pts.map((p) => P(...p)); M.tubo(q.map((p, i) => { const d = q[Math.min(q.length - 1, i + 1)].clone().sub(q[Math.max(0, i - 1)]).normalize(), zz = za.clone().addScaledVector(d, -za.dot(d)); if (zz.length() < 0.2) zz.copy(xa).addScaledVector(d, -xa.dot(d)); zz.normalize(); const e = i === 0 || i === q.length - 1 ? 0.62 : 1; return st(p, r * e * gg, r * e * gg, [V().crossVectors(d, zz), zz], mano, [[osso, 1]], { linea }); }), 8, { tipo: tm }); const a = q[0], b = q.at(-1); return [a, b]; };
    const pu = N['pu' + k], ap = N['ap' + k], pal = -s; // il palmo guarda verso il corpo
    M.tubo([[-.012, .026, .03], [.012, .028, .037], [.045, .03, .043], [.078, .029, .042], [.09, .02, .036]].map(([t, a, b]) => st(P(t, 0, 0), a * gg, b * gg, [xa, za], mano, [[pu, 1]], { n: 2.8 })), 14, { tipo: tm });
    for (let i = 0; i < 4; i++) { const z = 0.031 - i * 0.0205; capsula([[.072, 0.004 * s, z], [.09, pal * 0.004, z], [.092, pal * 0.022, z], [.076, pal * 0.036, z], [.05, pal * 0.036, z]], 0.0125, pu, 0.6); }
    capsula([[.018, pal * 0.014, .034], [.045, pal * 0.03, .043], [.07, pal * 0.046, .03], [.078, pal * 0.048, .004]], 0.0125, pu, 0.7);
    M.tubo([[-.012, .022, .028], [.02, .02, .036], [.06, .018, .042], [.088, .014, .042], [.094, .008, .038]].map(([t, a, b]) => st(P(t, 0, 0), a * gg, b * gg, [xa, za], mano, [[ap, 1]], { n: 2.6 })), 12, { tipo: tm });
    for (let i = 0; i < 4; i++) { const z = 0.031 - i * 0.0205, l = [0.07, 0.08, 0.074, 0.058][i], sp = (1.5 - i) * 0.007; capsula([[.082, 0, z], [.082 + l * 0.5, pal * 0.004, z + sp], [.082 + l * 0.95, pal * 0.014, z + sp * 1.7]], 0.0102, ap, 0.6); }
    capsula([[.015, pal * 0.008, .03], [.045, pal * 0.018, .058], [.075, pal * 0.026, .072]], 0.0118, ap, 0.6);
  }
  // ---- colletto o sciarpa
  if (F.collo === 'alto') M.tubo([[1.385, .115, .085], [1.42, .1, .082], [1.47, .092, .086], [1.515, .1, .098], [1.515, .09, .088], [1.46, .078, .072]].map(([y, a, b]) => st(V(0, y, -0.008 + (y - 1.4) * 0.12), a * lerp(1, w, 0.8), b * lerp(1, w, 0.8), [X, Z], VES, [[N.petto, 0.75], [N.collo, 0.25]], { n: 2.2, pieghe: 0.2 })), 28, { tipo: 1, piega: (p, i, u) => { const d = Math.abs(u - 0.5) * 2, g = smoothstep(0.26, 0.05, d); if (i > 1) { p.y -= g * 0.07; p.z += g * 0.01; } } });
  else if (F.collo === 'sciarpa') M.tubo([[1.375, .1, .085], [1.39, .125, .115], [1.42, .13, .125], [1.45, .118, .115], [1.462, .092, .09], [1.452, .098, .098], [1.468, .11, .108], [1.495, .102, .102], [1.505, .078, .078], [1.49, .062, .062]].map(([y, a, b]) => st(V(0, y, -0.002), a * lerp(1, w, 0.8), b * lerp(1, w, 0.8), [X, Z], c2(F.manto || F.accento), [[N.petto, 0.7], [N.collo, 0.3]], { pieghe: 0.5 })), 28, { tipo: 1, v: 3, piega: (p, i, u) => { p.y += Math.sin(u * TAU + 0.6) * 0.012 - Math.max(0, Math.cos((u - 0.5) * TAU)) * 0.016; } });
  // ---- testa
  const T = m.testa, conv = (p) => p.add(T), righe = 34, giro = 40, wT = [[N.testa, 1]], ste = []; for (let i = 0; i <= righe; i++) ste.push({ c: V(), x: X, z: Z, a: 1, b: 1, ...PEL, w: wT, q: [0.2, 1, 0, 0], v: i / righe });
  M.tubo(ste, giro, { mappa: (u, v, p) => { const x = (p.x - T.x) / HT * 1000, y = ((p.y - T.y) / HT + 0.09) * 1000, dav = Math.abs(u - 0.5) < 0.3; return dav ? [clamp01((x - RIQ.x0) / (RIQ.x1 - RIQ.x0)), 1 - RIQ.h / 1536 + (RIQ.h / 1536) * clamp01((y - RIQ.y0) / (RIQ.y1 - RIQ.y0))] : [x > 0 ? 0.998 : 0.002, 0.998]; }, piega: (p, i, u) => {
    const a = (u * 2 - 1) * Math.PI, k = i / righe, v = lerp(-0.0, 1, k), q = cranio(a, v, 0, F), da = Math.exp(-((a / 0.13) ** 2)), nz = Math.exp(-(((v - 0.275) / 0.045) ** 2)) * 0.05 + Math.exp(-(((v - 0.36) / 0.08) ** 2)) * 0.018, orb = Math.exp(-(((Math.abs(a) - 0.45) / 0.22) ** 2) - ((v - 0.45) / 0.07) ** 2) * 0.014, bo = Math.exp(-((a / 0.3) ** 2) - ((v - 0.165) / 0.05) ** 2) * 0.008; q.z += (da * nz - orb + bo) * HT; if (i === 0) { q.x *= 0.55; q.z = lerp(q.z, 0.2 * HT, 0.35); q.y += 0.004; } p.copy(conv(q)); } });
  for (const s of [1, -1]) M.tubo([[0, .004, .006], [.006, .018, .03], [.016, .021, .034], [.02, .017, .03], [.014, .012, .023]].map(([t, a, b]) => st(conv(V(s * (0.33 * HT * (f ? 0.95 : 1) + t), 0.36 * HT, -0.02 * HT - t * 0.5)), a, b, s > 0 ? [Z, Y] : [V(0, 0, -1), Y], PEL, wT, { luce: 0 })).map((q) => ({ ...q, x: s > 0 ? V(0, 0, -1) : V(0, 0, 1) })), 12);
  capelli(M, F, conv);
  if (F.occhiali) for (const s of [1, -1]) { M.geo(new THREE.TorusGeometry(0.026, 0.009, 8, 20), new THREE.Matrix4().compose(conv(cranio(s * 0.42, 0.79, 0.06, F)), new THREE.Quaternion().setFromEuler(new THREE.Euler(-0.55, s * 0.42, 0)), V(1, 1, 1)), ACC.col, ACC.omb, wT, [0, 1, 0, 0], 3); M.geo(new THREE.CylinderGeometry(0.024, 0.024, 0.008, 18), new THREE.Matrix4().compose(conv(cranio(s * 0.42, 0.79, 0.06, F)), new THREE.Quaternion().setFromEuler(new THREE.Euler(-0.55 + Math.PI / 2, 0, -s * 0.42)), V(1, 1, 1)), rgb('#8fd8d0'), rgb('#3f8a88'), wT, [0, 0.6, 0, 0], 3); }
  return M.fine(true);
}
function css2hex(c) { return '#' + rgb(c).map((x) => Math.round(clamp01(x) * 255).toString(16).padStart(2, '0')).join(''); }

// ---------------------------------------------------------------- stoffa: strisce calcolate come funzione pura (nessuna simulazione)
/** Guscio di stoffa nr x nc; aggiorna(punti) riceve la griglia gia' calcolata. */
function stoffa(nr, nc, col, col2, mat, matL, spess = 0.007) {
  const n = (nr + 1) * (nc + 1), g = new THREE.BufferGeometry(), pos = new Float32Array(n * 6), nor = new Float32Array(n * 6), F = (a, k) => new THREE.BufferAttribute(a, k), t = new Float32Array(n * 6), o = new Float32Array(n * 6), q = new Float32Array(n * 8), uv = new Float32Array(n * 4), m = new Float32Array(n * 6), idx = [], W = nc + 1;
  for (let l = 0; l < 2; l++) for (let i = 0; i < n; i++) { const c = l ? col2 : col; t.set(rgb(c), (l * n + i) * 3); o.set(ombraDi(c), (l * n + i) * 3); q.set([0, 1, 0.75, 0], (l * n + i) * 4); m.set([-1, -1, 1], (l * n + i) * 3); uv.set([(i % W) / nc * 0.9, Math.floor(i / W) / nr * 1.4], (l * n + i) * 2); }
  for (let i = 0; i < nr; i++) for (let j = 0; j < nc; j++) { const a = i * W + j, b = a + 1, c = a + W, d = c + 1; idx.push(a, c, b, b, c, d, n + a, n + b, n + c, n + b, n + d, n + c); }
  const lato = (a, b) => idx.push(a, b, n + a, b, n + b, n + a); for (let i = 0; i < nr; i++) { lato((i + 1) * W, i * W); lato(i * W + nc, (i + 1) * W + nc); } for (let j = 0; j < nc; j++) { lato(j, j + 1); lato(nr * W + j + 1, nr * W + j); }
  const P = F(pos, 3), Q = F(nor, 3); P.setUsage(THREE.DynamicDrawUsage); Q.setUsage(THREE.DynamicDrawUsage); g.setAttribute('position', P); g.setAttribute('normal', Q); g.setAttribute('tinta', F(t, 3)); g.setAttribute('ombra', F(o, 3)); g.setAttribute('par', F(q, 4)); g.setAttribute('mappa', F(m, 3)); g.setAttribute('uv', F(uv, 2)); g.setIndex(idx);
  const mesh = new THREE.Mesh(g, mat), lin = new THREE.Mesh(g, matL), G = Array.from({ length: n }, () => V()); mesh.castShadow = true; mesh.receiveShadow = true; mesh.frustumCulled = lin.frustumCulled = false; const a = V(), b = V(), c = V();
  return { mesh, lin, G, nr, nc, chiudi() { for (let i = 0; i <= nr; i++) for (let j = 0; j < W; j++) { const k = i * W + j; a.copy(G[i * W + Math.min(nc, j + 1)]).sub(G[i * W + Math.max(0, j - 1)]); b.copy(G[Math.min(nr, i + 1) * W + j]).sub(G[Math.max(0, i - 1) * W + j]); c.crossVectors(b, a).normalize(); const p = G[k]; pos.set([p.x + c.x * spess, p.y + c.y * spess, p.z + c.z * spess], k * 3); nor.set([c.x, c.y, c.z], k * 3); pos.set([p.x - c.x * spess, p.y - c.y * spess, p.z - c.z * spess], (n + k) * 3); nor.set([-c.x, -c.y, -c.z], (n + k) * 3); } P.needsUpdate = Q.needsUpdate = true; } };
}

// ---------------------------------------------------------------- il combattente
const q1 = new THREE.Quaternion(), q2 = new THREE.Quaternion(), qp = new THREE.Quaternion(), mt = new THREE.Matrix4(), v1 = V(), v2 = V(), v3 = V(), v4 = V(), v5 = V(), eu = new THREE.Euler();
const inv = (o, q) => o.getWorldQuaternion(q).invert();
/** Due ossa verso un bersaglio (mondo). verso = dove punta il gomito/ginocchio; zGiu: per le gambe la rotula guarda il polo. */
function piega(sup, inf, L1, L2, meta, polo, avanti) {
  sup.getWorldPosition(v1); v2.copy(meta).sub(v1); const d = Math.min(Math.max(v2.length(), Math.abs(L1 - L2) + 0.02), (L1 + L2) * 0.9995); v2.normalize(); const a = Math.acos(Math.min(1, Math.max(-1, (L1 * L1 + d * d - L2 * L2) / (2 * L1 * d)))); v3.copy(polo).addScaledVector(v2, -polo.dot(v2)); if (v3.lengthSq() < 1e-6) v3.set(0, 0, 1).addScaledVector(v2, -v2.z); v3.normalize();
  const lungo = (o, dir, z) => { v4.copy(dir).negate(); mt.makeBasis(v5.crossVectors(v4, z).normalize(), v4, z.clone().addScaledVector(v4, -z.dot(v4)).normalize()); o.quaternion.setFromRotationMatrix(mt).premultiply(inv(o.parent, qp)); o.updateMatrixWorld(true); };
  const s = avanti ? 1 : -1, d1 = v2.clone().multiplyScalar(Math.cos(a)).addScaledVector(v3, Math.sin(a)).normalize(), gom = v1.clone().addScaledVector(d1, L1), d2 = v1.clone().addScaledVector(v2, d).sub(gom).normalize(), z = v3.clone().multiplyScalar(s); // asse comune: il giunto si piega senza torcersi
  lungo(sup, d1, z.clone()); lungo(inf, d2, z.clone());
}
/** Crea il combattente. stato = { pos: V, giro (yaw), posa, volto, vento }, storia(dt) = velocita' del petto dt secondi fa. */
export function eroe(id, dati = null) {
  const F = dati || EROI[id] || EROI.cenere, radice = new THREE.Group(), corpo = new THREE.Group(), B = ossa(F); radice.add(corpo); corpo.add(B.bacino); radice.scale.setScalar(F.h); corpo.updateMatrixWorld(true); radice.updateMatrixWorld(true);
  // geometria in misura 1: le inverse delle ossa si calcolano senza la scala
  radice.scale.setScalar(1); radice.updateMatrixWorld(true); const geo = costruisci(F, B), ossaL = OSSA.map((k) => B[k]), sk = new THREE.Skeleton(ossaL);
  const tex = tela(1024, 1536, (c) => { c.clearRect(0, 0, 1024, 1536); disegnoVeste(c, F, 0, RIQ.h, 1024, 1536 - RIQ.h); volto(c, F, VOLTI.fermo); }, { alfa: true, aniso: 8 });
  const mat = toon({ corpo: tex }), matL = contorno(3.4), pelle = new THREE.SkinnedMesh(geo, mat), linea = new THREE.SkinnedMesh(geo, matL); for (const x of [pelle, linea]) { x.bind(sk, new THREE.Matrix4()); x.frustumCulled = false; radice.add(x); x.bindMode = 'detached'; x.bindMatrix.identity(); x.bindMatrixInverse.identity(); x.matrixAutoUpdate = false; x.matrixWorldAutoUpdate = false; } pelle.castShadow = pelle.receiveShadow = true;
  const gruppo = new THREE.Group(); gruppo.add(radice); radice.scale.setScalar(F.h);
  const aloni = [[34, 0.62], [17, 0.5]].map(([px, die]) => { const m = contorno(0, '#ffffff', die), x = new THREE.SkinnedMesh(geo, m); x.bind(sk, new THREE.Matrix4()); x.bindMode = 'detached'; x.bindMatrix.identity(); x.bindMatrixInverse.identity(); x.frustumCulled = false; x.matrixAutoUpdate = x.matrixWorldAutoUpdate = false; x.visible = false; radice.add(x); return { m, x, px, panni: [] }; });
  const stoffe = [], matS = toon({ corpo: tex }), matSL = contorno(3.4); matS.side = THREE.FrontSide;
  const agg = (nr, nc, a, b, fn) => { const s = stoffa(nr, nc, a, b, matS, matSL); gruppo.add(s.mesh, s.lin); for (const a of aloni) { const x = new THREE.Mesh(s.mesh.geometry, a.m); x.frustumCulled = false; x.visible = false; gruppo.add(x); a.panni.push(x); } stoffe.push({ s, fn }); };
  const yaw = V(), lat = V(), die = V(), dir = V(), A = V();
  /** Catena appesa: ogni passo pende secondo gravita', vento e velocita' di qualche istante fa (il ritardo cresce verso la punta). */
  const scendi = (s, st, anc, lung, o) => {
    const { G, nr, nc } = s, W = nc + 1, ds = lung / nr; for (let j = 0; j <= nc; j++) {
      const u = (j / nc) * 2 - 1, p = anc(u); G[j].copy(p); for (let i = 1; i <= nr; i++) {
        const q = i / nr, v = st.storia(q * o.rit), wx = st.vento; dir.set(wx.x * o.aria - v.x * o.tira, -1 - v.y * o.tira * 0.7, wx.z * o.aria - v.z * o.tira); dir.addScaledVector(die, o.via * (1 - q * 0.5)); dir.normalize();
        const on = Math.sin(st.ora * o.f - q * 5.2 + u * 1.7 + (o.fase || 0)) * o.amp * q + Math.sin(st.ora * o.f * 1.7 - q * 8 + u * 3.1) * o.amp * 0.4 * q; p.addScaledVector(dir, ds).addScaledVector(lat, u * o.largo * ds * (1 - 0.3 * q)); v3.copy(p).addScaledVector(die, on * (0.35 + Math.hypot(wx.x, wx.z) * 0.6)).addScaledVector(lat, on * 0.45); if (o.punte && i === nr) v3.addScaledVector(dir, (j % 2 ? 0.07 : -0.02) * lung);
        if (o.terra !== false && v3.y < 0.03) v3.y = 0.03 + 0.012 * Math.sin(j * 2 + i); G[i * W + j].copy(v3); } }
    // non entra nel corpo: resta dietro al piano della schiena
    if (o.dietro) { B.vita.getWorldPosition(A); for (let k = W; k < G.length; k++) { const e = v4.copy(G[k]).sub(A), z = e.dot(die), x = e.dot(lat), m = (0.125 + 0.05 * Math.min(1, Math.max(0, -e.y))) * F.h * F.w; if (Math.abs(x) < 0.26 * F.h && z < m) G[k].addScaledVector(die, m - z); } }
    s.chiudi(); };
  if (F.panno === 'mantello') agg(14, 10, F.fodera, F.manto, (s, st) => scendi(s, st, (u) => B.petto.localToWorld(V(Math.sin(u * 1.75) * 0.175 * F.w, 0.235 - 0.02 * u * u, -0.03 - Math.cos(u * 1.75) * 0.085 * F.w)), 1.02 * F.h, { rit: 0.42, aria: 0.42, tira: 0.34, via: 0.16, amp: 0.13, f: 5.2, largo: 0.5, dietro: true, punte: true }));
  if (F.panno === 'falde') for (const l of [1, -1]) agg(9, 5, F.fodera, F.manto, (s, st) => scendi(s, st, (u) => { const a = l * (1.95 + u * 0.95 * l); return B.bacino.localToWorld(V(Math.sin(a) * 0.17 * F.w, 0.05, Math.cos(a) * 0.125 * F.w)); }, 0.66 * F.h, { rit: 0.3, aria: 0.36, tira: 0.26, via: 0.2, amp: 0.1, f: 5.8, fase: l, largo: 0.35, dietro: true, punte: true }));
  if (F.panno === 'sciarpa') for (const l of [0, 1]) agg(13, 2, F.manto, F.fodera, (s, st) => scendi(s, st, (u) => B.petto.localToWorld(V((l ? -0.05 : 0.045) + u * 0.035, 0.225 - l * 0.02, -0.1 * F.w)), (l ? 0.95 : 1.15) * F.h, { rit: 0.46, aria: 0.85, tira: 0.42, via: 0.25, amp: 0.2, f: 6.1, fase: l * 1.4, largo: 0.05 }));
  if (F.stile.coda) agg(10, 3, F.capelli, F.capelli, (s, st) => { const W = 4; scendi(s, st, (u) => B.testa.localToWorld(V(u * 0.028, 0.15, -0.105)), F.stile.coda * F.h, { rit: 0.36, aria: 0.5, tira: 0.34, via: 0.5, amp: 0.1, f: 5, largo: 0.0 }); for (let i = 0; i <= 10; i++) { const k = i / 10, r = Math.pow(Math.sin(Math.PI * Math.min(1, 0.22 + 0.78 * k)), 0.7) * 1.9 + 0.05; const c = v5.copy(s.G[i * W]).add(s.G[i * W + 3]).multiplyScalar(0.5); for (let j = 0; j < W; j++) { s.G[i * W + j].sub(c).multiplyScalar(i ? r : 1).add(c); if (j === 1 || j === 2) s.G[i * W + j].addScaledVector(die, 0.016); } } s.chiudi(); });
  let chiave = '';
  const bersaglio = V(), polo = V(), rq = new THREE.Quaternion();
  return {
    F, id, gruppo, radice, B, mat, matL, altezza: 1.78 * F.h,
    /** Mette in scena uno stato (vedi anime-pose.js per la posa). */
    metti(st) {
      const p = st.posa; radice.position.copy(st.pos); radice.rotation.set(0, st.giro, 0); corpo.position.set(0, MIS.bacino, 0); corpo.rotation.set(p.gira[0], p.gira[1], p.gira[2], 'YXZ'); B.bacino.position.set(p.bac[0], p.bac[1] - MIS.bacino, p.bac[2]);
      B.bacino.rotation.set(p.br[0], p.br[1], p.br[2], 'YXZ'); B.vita.rotation.set(p.to[0] * 0.45, p.to[1] * 0.45, p.to[2] * 0.45, 'YXZ'); B.petto.rotation.set(p.to[0] * 0.55, p.to[1] * 0.55, p.to[2] * 0.55, 'YXZ'); B.collo.rotation.set(p.te[0] * 0.4, p.te[1] * 0.4, p.te[2] * 0.4, 'YXZ'); B.testa.rotation.set(p.te[0] * 0.6, p.te[1] * 0.6, p.te[2] * 0.6, 'YXZ'); radice.updateMatrixWorld(true); corpo.getWorldQuaternion(rq);
      const mondo = (a) => corpo.localToWorld(bersaglio.set(a[0], a[1] - MIS.bacino, a[2])), s = F.h;
      for (const [k, l] of [['L', 1], ['R', -1]]) {
        const m = p['m' + k], g = p['g' + k], f = p['p' + k], ky = p['k' + k]; polo.set(g[0], g[1], g[2]).normalize().applyQuaternion(rq); piega(B['br' + k], B['av' + k], MIS.braccio * s, MIS.avambraccio * s, mondo(m).clone(), polo, false);
        const ap = p['a' + k] > 0.5; for (const [o, on] of [['pu', !ap], ['ap', ap]]) { B[o + k].scale.setScalar(on ? 1 : 0.0001); B[o + k].rotation.set(0, 0, 0); } if (ap) B['ap' + k].rotation.set(p['w' + k] || 0, 0, 0, 'YXZ');
        polo.set(ky[0], ky[1], ky[2]).normalize().applyQuaternion(rq); piega(B['co' + k], B['ga' + k], MIS.coscia * s, MIS.gamba * s, mondo(f).clone(), polo, true);
        eu.set(f[3] || 0, f[4] || 0, 0, 'YXZ'); B['pi' + k].quaternion.copy(inv(B['pi' + k].parent, qp)).multiply(rq).multiply(q1.setFromEuler(eu)); }
      radice.updateMatrixWorld(true);
      B.petto.getWorldQuaternion(q2); yaw.set(0, 0, 1).applyQuaternion(q2); yaw.y = 0; if (yaw.lengthSq() < 0.04) yaw.set(Math.sin(st.giro), 0, Math.cos(st.giro)); yaw.normalize(); die.copy(yaw).negate(); lat.crossVectors(V(0, 1, 0), yaw);
      // capelli: spinta nello spazio della testa
      const v = st.storia(0.07); dir.set(st.vento.x * 0.05 - v.x * 0.03, -v.y * 0.03, st.vento.z * 0.05 - v.z * 0.03); if (dir.length() > 0.11) dir.setLength(0.11); B.testa.getWorldQuaternion(q2).invert(); // la maglia e' in posa di riposo: la testa li' non e' ruotata
      dir.applyQuaternion(q2); for (const a of aloni) a.m.uniforms.uCiocca.value.copy(dir); mat.uniforms.uCiocca.value.copy(dir); matL.uniforms.uCiocca.value.copy(dir);
      for (const x of stoffe) x.fn(x.s, st);
      const e = st.volto, c = [e.ira, e.apri, e.gx, e.gy, e.luce].map((x) => x.toFixed(2)).join() + e.bocca; if (c !== chiave) { chiave = c; volto(tex.userData.ctx, F, e); tex.needsUpdate = true; }
    },
    lampo(k, col = '#ffffff') { for (const m of [mat, matS]) { m.uniforms.uLampo.value = k; m.uniforms.uLampoCol.value.set(...rgb(col)); } },
    /** Aura attorno alla sagoma: k 0..1. */
    aura(k, col = F.energia) { aloni.forEach((a, i) => { a.x.visible = k > 0.02; for (const p of a.panni) p.visible = a.x.visible; a.m.uniforms.uFiamma.value = a.px * k; a.m.uniforms.uLinea.value.set(...(i ? mesci(col, '#ffffff', 0.62) : rgb(col))); }); },
    osso: (n, out) => out.setFromMatrixPosition(B[n].matrixWorld),
    butta() { gruppo.traverse((o) => { if (o.geometry) o.geometry.dispose(); }); tex.dispose(); for (const m of [mat, matL, matS, matSL, ...aloni.map((a) => a.m)]) m.dispose(); },
  };
}
