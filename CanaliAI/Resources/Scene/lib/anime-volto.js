// Volto disegnato in codice (vettoriale): la stessa mano fa la tela del modello 3D e il primo piano degli occhi a tutto schermo.
// Unita': millesimi di testa, x = 0 al centro del viso, y = 0 al mento e 1000 in cima al cranio.
import { clamp01, lerp, rng } from './stage.js';
import { css, mesci, scala, ombraDi, rgb } from './anime-toon.js';

/** Espressione neutra. ira: sopracciglia; apri: palpebre; gx, gy: sguardo; bocca: chiusa | denti | urlo | sorriso | soffio */
export const CALMO = { ira: 0.45, apri: 0.85, gx: 0, gy: 0, bocca: 'chiusa', luce: 0 };
export const VOLTI = {
  fermo: CALMO, deciso: { ...CALMO, ira: 0.8, apri: 0.8 }, furia: { ...CALMO, ira: 1, apri: 0.92, bocca: 'urlo' }, sforzo: { ...CALMO, ira: 1, apri: 0.7, bocca: 'denti' },
  sorpresa: { ...CALMO, ira: -0.5, apri: 1.12, bocca: 'soffio' }, colpito: { ...CALMO, ira: 0.9, apri: 0.05, bocca: 'denti' }, sorriso: { ...CALMO, ira: 0.55, apri: 0.78, bocca: 'sorriso' }, stanco: { ...CALMO, ira: 0.2, apri: 0.55, bocca: 'soffio' }, chiusi: { ...CALMO, ira: 0.3, apri: 0.02 },
};

/** Tratto che si assottiglia alle punte: punti [x, y, spessore]. */
export function tratto(c, punti, col) {
  const P = []; for (let i = 0; i < punti.length - 1; i++) { const a = punti[Math.max(0, i - 1)], b = punti[i], d = punti[i + 1], e = punti[Math.min(punti.length - 1, i + 2)]; for (let k = 0; k < 10; k++) { const t = k / 10, h = (j) => 0.5 * (2 * b[j] + (d[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * d[j] - e[j]) * t * t + (3 * b[j] - a[j] - 3 * d[j] + e[j]) * t * t * t); P.push([h(0), h(1), Math.max(0, h(2))]); } } P.push(punti.at(-1));
  const L = [], R = []; P.forEach((p, i) => { const a = P[Math.max(0, i - 1)], b = P[Math.min(P.length - 1, i + 1)], dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy) || 1; L.push([p[0] - (dy / l) * p[2] / 2, p[1] + (dx / l) * p[2] / 2]); R.unshift([p[0] + (dy / l) * p[2] / 2, p[1] - (dx / l) * p[2] / 2]); });
  c.beginPath(); [...L, ...R].forEach((q, i) => c[i ? 'lineTo' : 'moveTo'](q[0], q[1])); c.closePath(); c.fillStyle = col; c.fill();
}
const forma = (c, seg, col) => { c.beginPath(); c.moveTo(...seg[0]); for (const s of seg.slice(1)) s.length === 2 ? c.lineTo(...s) : s.length === 4 ? c.quadraticCurveTo(...s) : c.bezierCurveTo(...s); c.closePath(); if (col) { c.fillStyle = col; c.fill(); } };

/** Un occhio (lato 1 = a destra nel disegno). `ricco`: dettagli da primo piano. */
function occhio(c, F, e, lato, ricco) {
  const f = F.donna ? 1 : 0, ap = e.apri, ira = e.ira, g3 = ricco ? 1 : 1.55, alto = (f ? 72 : 55) * ap * (ricco ? 1 : 1.12), basso = (f ? 46 : 36) * (ricco ? 1 : 1.12) * Math.min(1, 0.3 + 0.7 * ap), cy = 445, x0 = 74, x1 = f ? 238 : 242, xm = 152, linea = css(mesci(F.capelli, '#120a10', 0.86)), pelle2 = css(ombraDi(F.pelle, true));
  c.save(); c.scale(lato, 1);
  const iy = cy - 12 - ira * 9, oy = cy + 10 + ira * 15, su = [[x0, iy], [x0 + 18, cy + alto * 0.95 - ira * 14, xm + 6, cy + alto + 3], [x1 - 26, cy + alto + 3 + ira * 5, x1, oy]], giu = [[x1, oy], [x1 - 14, cy - basso * 0.9, xm + 6, cy - basso], [x0 + 26, cy - basso + 2, x0, iy]];
  if (ap > 0.12) {
    c.save(); forma(c, [...su, ...giu.slice(1)], css(mesci('#fbf8f4', F.occhi, 0.03))); c.clip();
    // ombra della palpebra sul bianco
    c.beginPath(); c.moveTo(...su[0]); for (const s of su.slice(1)) c.quadraticCurveTo(...s); c.lineTo(x1, oy - 16); c.quadraticCurveTo(x1 - 26, cy + alto - 20, xm + 6, cy + alto - 21); c.quadraticCurveTo(x0 + 18, cy + alto * 0.95 - 34, x0, iy - 8); c.closePath(); c.fillStyle = css(mesci('#b9b6cf', ombraDi(F.pelle, true), 0.35)); c.fill();
    const gx = xm - 2 + e.gx * 30 * lato, gy = cy + 6 + e.gy * 20, rx = f ? 46 : 40, ry = f ? 63 : 54, O = F.occhi;
    const el = (x, y, a, b, col) => { c.beginPath(); c.ellipse(x, y, a, b, 0, 0, 7); c.fillStyle = col; c.fill(); };
    el(gx, gy, rx, ry, css(scala(O, 0.3))); el(gx, gy - 1, rx - 5, ry - 5, css(scala(O, 0.82)));
    c.save(); c.beginPath(); c.ellipse(gx, gy, rx - 5, ry - 5, 0, 0, 7); c.clip();
    el(gx, gy - ry * 0.62, rx * 0.95, ry * 0.62, css(mesci(O, '#ffffff', 0.38))); // in basso la luce si raccoglie
    if (ricco) for (let i = 0; i < 26; i++) { const a = (i / 26) * 6.283, r0 = 0.45, r1 = i % 2 ? 0.86 : 0.72; tratto(c, [[gx + Math.cos(a) * rx * r0, gy + Math.sin(a) * ry * r0, 1.5], [gx + Math.cos(a) * rx * r1, gy + Math.sin(a) * ry * r1, 3.2], [gx + Math.cos(a) * rx * 0.95, gy + Math.sin(a) * ry * 0.95, 0]], css(scala(O, i % 2 ? 0.55 : 1.3), 0.75)); }
    c.fillStyle = css(scala(O, 0.34), 0.92); c.beginPath(); c.moveTo(gx - rx, gy + ry); c.lineTo(gx - rx, gy + ry * 0.28); c.quadraticCurveTo(gx, gy + ry * 0.02, gx + rx, gy + ry * 0.28); c.lineTo(gx + rx, gy + ry); c.fill(); c.restore();
    if (F.pupilla === 'fessura') el(gx, gy, rx * 0.14, ry * 0.66, css(scala(O, 0.1))); else el(gx, gy, rx * 0.36, ry * 0.4, css(scala(O, 0.13)));
    if (F.pupilla === 'anello' || ricco) { c.lineWidth = 3; c.strokeStyle = css(mesci(O, '#ffffff', 0.55), 0.8); c.beginPath(); c.ellipse(gx, gy, rx * 0.56, ry * 0.58, 0, 0, 7); c.stroke(); }
    el(gx - 13, gy + ry * 0.3, rx * 0.27, ry * 0.2, '#ffffff'); el(gx + 14, gy - ry * 0.45, rx * 0.12, ry * 0.09, 'rgba(255,255,255,.9)');
    c.restore();
    tratto(c, [[x0 + 60, cy - basso + 1, 0], [xm + 22, cy - basso - 2, 5], [x1 - 22, cy - basso * 0.62, 7], [x1 - 4, oy - 8, 3]], linea);
  }
  // palpebra superiore: il tratto piu' pesante del viso
  const y1 = ap > 0.12 ? cy + alto : cy - 14, sp = (f ? 23 : 19) * g3 * 1.05;
  tratto(c, ap > 0.12 ? [[x0 - 8, iy - 7, 2], [x0 + 12, lerp(iy, y1, 0.55), sp * 0.6], [xm - 14, y1 - 2 - ira * 3, sp * 0.85], [xm + 38, y1 - 3, sp], [x1 - 6, oy + 9, sp * 0.92], [x1 + (f ? 26 : 15), oy + (f ? 9 : 1), 0]] : [[x0 - 4, cy - 4, 2], [xm - 20, cy - 20, sp * 0.7], [xm + 30, cy - 22, sp * 0.85], [x1 + 6, cy + 2, 0]], linea);
  if (f && ap > 0.12) { tratto(c, [[x1 - 14, oy + 16, 9], [x1 + 14, oy + 26, 0]], linea); tratto(c, [[x1 - 40, y1 - 2, 9], [x1 - 8, y1 + 14, 0]], linea); }
  if (ap > 0.3) tratto(c, [[x0 + 24, y1 + 14 - ira * 8, 0], [xm, y1 + 24 - ira * 4, 4], [x1 - 14, oy + 32, 0]], css(ombraDi(F.pelle, true).map((x) => x * 0.8)));
  // sopracciglio
  const bi = 545 - ira * 38, bo = 578 + ira * 14, bs = (F.ciglia || (f ? 15 : 25)) * g3; tratto(c, [[36, bi + 4, 0], [56, bi - 2, bs * 0.7], [98, bi + 12, bs], [165, lerp(bi, bo, 0.62) + 15, bs * 0.8], [262, bo - 4, 0]], css(mesci(F.capelli, '#120a10', F.capelli2 ? 0.72 : 0.62)));
  if (ira > 0.7) { tratto(c, [[26, 520, 0], [31, 495, 5], [22, 462, 0]], pelle2); }
  if (ricco) { tratto(c, [[x0 - 6, iy - 18, 0], [x0 + 26, cy - basso - 22, 5], [xm + 20, cy - basso - 34, 0]], pelle2); }
  c.restore();
}
function bocca(c, F, e) {
  const linea = css(mesci(ombraDi(F.pelle, true), '#2a0c10', 0.72)), y = 168, w = F.donna ? 52 : 66;
  if (e.bocca === 'urlo') { forma(c, [[-w * 0.95, y + 28], [-w * 0.3, y + 38, 0, y + 30], [w * 0.3, y + 38, w * 0.95, y + 28], [w * 1.02, y - 40, w * 0.4, y - 74], [0, y - 88, -w * 0.4, y - 74], [-w * 1.02, y - 40, -w * 0.95, y + 28]], '#5a1620'); c.save(); c.clip(); c.fillStyle = '#c9525a'; c.beginPath(); c.ellipse(0, y - 78, w * 0.62, 32, 0, 0, 7); c.fill(); c.fillStyle = '#fbf6ef'; forma(c, [[-w, y + 40], [w, y + 40], [w * 0.8, y + 15], [0, y + 12, -w * 0.8, y + 15]], '#fbf6ef'); c.restore(); tratto(c, [[-w * 1.02, y + 26, 2], [-w * 0.3, y + 35, 7], [w * 0.3, y + 35, 7], [w * 1.02, y + 26, 2]], linea); tratto(c, [[-w * 0.6, y - 70, 0], [0, y - 90, 7], [w * 0.6, y - 70, 0]], linea); }
  else if (e.bocca === 'denti') { const q = [[-w, y + 6], [-w * 0.4, y + 24, 0, y + 17], [w * 0.4, y + 24, w, y + 6], [w * 0.8, y - 22, 0, y - 24], [-w * 0.8, y - 22, -w, y + 6]]; forma(c, q, '#fbf6ef'); c.lineWidth = 6; c.strokeStyle = linea; c.lineJoin = 'round'; c.stroke(); tratto(c, [[-w * 0.92, y + 2, 1], [0, y - 4, 4], [w * 0.92, y + 2, 1]], linea); for (const x of [-0.45, -0.15, 0.15, 0.45]) tratto(c, [[x * w, y + 16, 2.4], [x * w, y - 18, 1.6]], linea); }
  else if (e.bocca === 'sorriso') { tratto(c, [[-w * 0.75, y - 2, 0], [-w * 0.2, y - 12, 7], [w * 0.45, y + 2, 8], [w * 1.0, y + 26, 0]], linea); tratto(c, [[w * 0.98, y + 38, 0], [w * 1.08, y + 24, 5], [w * 1.0, y + 12, 0]], linea); }
  else if (e.bocca === 'soffio') { forma(c, [[-w * 0.36, y], [0, y + 22, w * 0.36, y], [w * 0.3, y - 26, 0, y - 28], [-w * 0.3, y - 26, -w * 0.36, y]], '#6b1f28'); c.lineWidth = 5; c.strokeStyle = linea; c.stroke(); }
  else tratto(c, [[-w * 0.82, y - 6, 0], [-w * 0.3, y + 3, 7], [w * 0.3, y + 2, 7], [w * 0.82, y - 8, 0]], linea);
  if (e.bocca !== 'urlo') tratto(c, [[-20, y - 46, 0], [0, y - 51, 5], [20, y - 46, 0]], css(ombraDi(F.pelle, true)));
}
/** Disegna i lineamenti (fondo trasparente). Il contesto deve gia' essere nelle unita' del viso, y verso l'alto. */
export function lineamenti(c, F, e, ricco = false) {
  const o = css(ombraDi(F.pelle, true)), s = css(mesci(ombraDi(F.pelle, true), '#2a0c10', 0.6));
  // naso: un'ombra a cuneo e un segno, niente di piu'
  forma(c, [[6, 352], [26, 300, 30, 262], [16, 250, 0, 252], [10, 300, 6, 352]], o); tratto(c, [[-12, 256, 0], [2, 249, 6], [15, 257, 0]], s);
  if (ricco) tratto(c, [[34, 285, 0], [31, 266, 6], [20, 258, 0]], s);
  if (F.segno === 'strisce') for (const l of [1, -1]) tratto(c, [[l * 214, 372, 0], [l * 196, 318, 20], [l * 170, 268, 0]], css(F.energia));
  if (F.segno === 'fronte') { forma(c, [[0, 700], [18, 660, 0, 610], [-18, 660, 0, 700]], css(F.energia)); }
  if (F.segno === 'zigomo') tratto(c, [[-232, 372, 0], [-200, 345, 13], [-150, 336, 0]], css(mesci(F.pelle, '#7a2a24', 0.55)));
  if (F.barba) { c.save(); c.globalAlpha = 0.9; const b = css(F.capelli); forma(c, [[-250, 330], [-190, 150, -92, 78], [-40, 128, 0, 126], [40, 128, 92, 78], [190, 150, 250, 330], [320, 120, 120, -40], [0, -80, -120, -40], [-320, 120, -250, 330]], b); forma(c, [[-86, 214], [0, 238, 86, 214], [60, 186, 0, 192], [-60, 186, -86, 214]], b); c.restore(); }
  if (e.luce > 0) { c.fillStyle = css(F.energia, 0.18 * e.luce); c.fillRect(-370, 20, 740, 740); }
  occhio(c, F, e, 1, ricco); occhio(c, F, e, -1, ricco); bocca(c, F, e);
}
/** Riquadro del viso nella tela del corpo. */
export const RIQ = { x: 0, y: 0, w: 1024, h: 1024, x0: -370, x1: 370, y0: 20, y1: 760 };
export function volto(c, F, e) { c.save(); c.beginPath(); c.rect(RIQ.x, RIQ.y, RIQ.w, RIQ.h); c.clip(); c.clearRect(RIQ.x, RIQ.y, RIQ.w, RIQ.h); const k = RIQ.w / (RIQ.x1 - RIQ.x0); c.translate(RIQ.x + RIQ.w / 2, RIQ.y + RIQ.h); c.scale(k, -k); c.translate(0, -RIQ.y0); lineamenti(c, F, e); c.restore(); }

/** Primo piano a tutto schermo: fondo, pelle con ombra netta, occhi, ciocche davanti. Disegna in w x h; `scalaV` = pixel per unita'. */
export function primoPiano(c, w, h, F, e, o = {}) {
  const { s = 1, cx = 0.5, cy = 0.5, yv = 450, seme = 3, sotto = 0 } = o, P = F.pelle, S = ombraDi(P, true); c.save(); c.translate(w * cx, h * cy); c.scale(s, -s); c.translate(0, -yv);
  const viso = [[-352, 700], [-372, 420, -318, 262], [-280, 120, -120, 18], [-60, -26, 0, -28], [60, -26, 120, 18], [280, 120, 318, 262], [372, 420, 352, 700], [340, 1100, 0, 1120], [-340, 1100, -352, 700]];
  // collo e spalle, piu' scuri
  forma(c, [[-150, 120], [-150, -120, -190, -260], [-520, -330, -700, -520], [700, -520], [520, -330, 190, -260], [150, -120, 150, 120]], css(S.map((x) => x * 0.9)));
  // orecchie
  for (const l of [1, -1]) { forma(c, [[l * 335, 520], [l * 420, 560, l * 412, 440], [l * 400, 330, l * 325, 320]], css(P)); tratto(c, [[l * 340, 528, 4], [l * 408, 540, 10], [l * 408, 420, 10], [l * 335, 318, 3]], css(S.map((x) => x * 0.42))); }
  forma(c, viso, css(P)); c.save(); c.clip();
  // ombra netta: sotto la frangia, lungo una guancia, sotto il naso
  forma(c, [[-420, 1200], [420, 1200], [420, 560], [330, 610, 250, 588], [190, 640, 120, 604], [60, 655, 0, 612], [-70, 660, -130, 606], [-200, 640, -260, 590], [-340, 610, -420, 560]], css(S));
  forma(c, [[420, 700], [255, 560], [300, 430, 232, 330], [262, 210, 150, 90], [90, 20, 60, -60], [420, -60]], css(S)); forma(c, [[-60, 118], [0, 96, 60, 118], [30, 84, 0, 82], [-30, 84, -60, 118]], css(S));
  c.restore(); tratto(c, [[-352, 700, 6], [-352, 420, 10], [-312, 262, 11], [-232, 110, 12], [-120, 18, 13], [0, -28, 15], [120, 18, 13], [232, 110, 12], [312, 262, 11], [352, 420, 10], [352, 700, 6]], css(S.map((x) => x * 0.36)));
  lineamenti(c, F, e, true);
  // capelli davanti: ciocche a punta, ombra e riflesso
  const r = rng(seme * 31 + 7), col = css(F.capelli), om = css(ombraDi(F.capelli)), li = css(scala(ombraDi(F.capelli), 0.36)), ri = css(mesci(F.capelli, '#ffffff', 0.32)), n = 13, f = F.stile || {}, len = (f.frangia ?? 0.5);
  const ciocca = (x, y, lx, ly, g) => { forma(c, [[x - g, y], [x - g * 0.55 + lx * 0.35, y - ly * 0.55, x + lx, y - ly], [x + g * 0.9 + lx * 0.55, y - ly * 0.45, x + g, y]], col); c.lineWidth = 7; c.strokeStyle = li; c.lineJoin = 'round'; c.stroke(); forma(c, [[x + g * 0.35, y], [x + g * 0.35 + lx * 0.5, y - ly * 0.5, x + lx, y - ly], [x + g * 0.9 + lx * 0.55, y - ly * 0.45, x + g, y]], om); };
  for (const l of [1, -1]) for (let i = 0; i < 3; i++) ciocca(l * (372 + i * 34), 820, l * (10 - i * 34) + sotto * 20, 460 + 190 * (f.lati ?? 0.4) + i * 70, 62);
  forma(c, [[-470, 760], [-460, 1300], [460, 1300], [470, 760], [300, 830, 0, 812], [-300, 830, -470, 760]], col);
  for (let i = 0; i < n; i++) { const q = (i + 0.5) / n * 2 - 1, x = q * 400; ciocca(x, 850, q * 70 + (r() - 0.5) * 70 + sotto * 26 + (f.verso || 0) * 60, (150 + 190 * len) * (0.72 + 0.5 * r()) + 70 * q * q, 44 + 16 * r()); }
  c.save(); forma(c, [[-470, 770], [-460, 1300], [460, 1300], [470, 770]]); c.clip(); const z = []; for (let i = 0; i <= 26; i++) z.push([-430 + (860 * i) / 26, 905 + (i % 2 ? 34 : 0) + 40 * Math.sin(i * 0.9) * 0.4]); for (let i = 26; i >= 0; i--) z.push([-430 + (860 * i) / 26, 868 - (i % 2 ? 24 : 0)]); forma(c, z, ri); c.restore();
  c.restore();
}
