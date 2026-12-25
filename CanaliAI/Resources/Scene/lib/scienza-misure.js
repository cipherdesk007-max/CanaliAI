// "Scienza spiegata", parte 2: numeri e unita' in italiano, linee di misura, richiami, grafico minimo. Tutto in SVG sopra la scena, agganciato ai punti 3D.
import { clamp01, ease, seg } from './math.js';
export const METRI = { fm: 1e-15, pm: 1e-12, 'Å': 1e-10, nm: 1e-9, 'µm': 1e-6, mm: 1e-3, cm: 1e-2, m: 1, km: 1e3, 'milioni di km': 1e9, 'miliardi di km': 1e12, UA: 1.495978707e11, 'anni luce': 9.4607e15 };
const ALIAS = { um: 'µm', 'μm': 'µm', micron: 'µm', micrometri: 'µm', micrometro: 'µm', nanometri: 'nm', nanometro: 'nm', picometri: 'pm', femtometri: 'fm', millimetri: 'mm', millimetro: 'mm', centimetri: 'cm', centimetro: 'cm', metri: 'm', metro: 'm', chilometri: 'km', chilometro: 'km', angstrom: 'Å', 'anno luce': 'anni luce', al: 'anni luce', au: 'UA' };
export const unita = (u) => { const x = String(u || '').trim(); return METRI[x] ? x : ALIAS[x.toLowerCase()] || x; };
export const inMetri = (v, u) => (METRI[unita(u)] ? v * METRI[unita(u)] : null);
/** Numero all'italiana: 1234.5 -> 1.234,5 (scritto a mano: il risultato non dipende dal telefono). */
export function numero(v, dec) {
  if (!isFinite(v)) return ''; const a = Math.abs(v), d = dec ?? (a >= 100 || a === 0 ? 0 : a >= 10 ? 1 : a >= 1 ? 2 : Math.min(6, 1 - Math.floor(Math.log10(a)))), [i, f] = a.toFixed(d).split('.');
  return (v < 0 && Number(a.toFixed(d)) ? '−' : '') + (i.length > 4 || (i.length === 4 && a >= 10000) ? i.replace(/\B(?=(\d{3})+$)/g, '.') : i) + (f ? ',' + f : '');
}
const decimali = (v) => { const s = String(v); return /e/.test(s) ? undefined : Math.min(4, (s.split('.')[1] || '').length); };
/** Una lunghezza in metri scritta nell'unita' piu' leggibile. */
export function lunghezza(m) { const L = ['fm', 'pm', 'nm', 'µm', 'mm', 'cm', 'm', 'km', 'milioni di km', 'miliardi di km', 'anni luce']; let u = 'fm'; for (const x of L) if (m >= METRI[x] * (x === 'cm' ? 1 : x === 'milioni di km' ? 1 : x === 'anni luce' ? 0.1 : 1)) u = x; const v = m / METRI[u]; return [numero(v, v >= 100 ? 0 : v >= 10 ? 1 : 2), u]; }
/** Misura animata: da/a nella stessa unita' oppure in unita' diverse (allora il passaggio e' logaritmico, come un salto di scala). */
export function preparaMisura(q) {
  if (!q || typeof q !== 'object') return null; const n = (x) => (typeof x === 'number' && isFinite(x) ? x : null), v = n(q.valore), da = n(q.da) ?? v, a = n(q.a) ?? v ?? da; if (da === null) return null;
  const u0 = unita(q.unita), u1 = unita(q.unitaA || q.unita), max = Math.max(Math.abs(da), Math.abs(a)) || 1, dec = Math.max(decimali(da) ?? 2, decimali(a) ?? 2), M0 = inMetri(da, u0), M1 = inMetri(a, u1), salto = u0 !== u1 && M0 > 0 && M1 > 0, muove = da !== a || salto;
  return { muove, testo: q.testo ? String(q.testo).slice(0, 40) : '', dove: q.dove || '', inizio: n(q.inizio), fine: n(q.fine),
    a: (k) => { if (salto) return { v: 0, k: 1, s: k <= 0 ? [numero(da, decimali(da)), u0] : k >= 1 ? [numero(a, decimali(a)), u1] : lunghezza(Math.exp(Math.log(M0) + (Math.log(M1) - Math.log(M0)) * k)) }; const x = da + (a - da) * k; return { k: Math.abs(x) / max, s: [numero(x, dec), u0] }; } };
}

const NS = 'http://www.w3.org/2000/svg';
export class Sopra {
  constructor(host) { const s = document.createElementNS(NS, 'svg'); s.setAttribute('class', 'scsvg'); host.appendChild(s); this.s = s; this.pool = []; this.n = 0; const c = document.createElement('canvas').getContext('2d'); this.c = c; }
  inizia() { this.n = 0; this.sotto = 0; this.W = innerWidth; this.H = innerHeight; this.v = Math.min(this.W, this.H) / 100; }
  finisci() { for (let i = this.n; i < this.pool.length; i++) this.pool[i].style.display = 'none'; }
  el(tag, at, testo) { let e = this.pool[this.n]; if (!e || e.tagName !== tag) { const x = document.createElementNS(NS, tag); if (e) this.s.replaceChild(x, e); else this.s.appendChild(x); this.pool[this.n] = e = x; } this.n++; e.style.display = ''; for (const a of [...e.attributes]) if (a.name !== 'style' && !(a.name in at)) e.removeAttribute(a.name); for (const k in at) { const w = typeof at[k] === 'number' ? at[k].toFixed(2) : at[k]; if (e.getAttribute(k) !== w) e.setAttribute(k, w); } if (testo !== undefined && e.innerHTML !== testo) e.innerHTML = testo; return e; }
  linea(x1, y1, x2, y2, o = 1, w = 0.32, c = '#fff') { this.el('line', { x1, y1, x2, y2, stroke: c, 'stroke-width': w * this.v, 'stroke-opacity': o, 'stroke-linecap': 'round' }); }
  via(d, o = 1, w = 0.4, c = '#fff', pieno = 'none') { this.el('path', { d, stroke: c, 'stroke-width': w * this.v, 'stroke-opacity': o, fill: pieno, 'fill-opacity': pieno === 'none' ? 0 : o, 'stroke-linejoin': 'round', 'stroke-linecap': 'round' }); }
  punto(x, y, r, o = 1, c = '#fff') { this.el('circle', { cx: x, cy: y, r: r * this.v, fill: c, 'fill-opacity': o }); }
  largo(t, size, peso = 700) { this.c.font = `${peso} ${size * this.v}px -apple-system, "SF Pro Display", Helvetica, Arial, sans-serif`; return this.c.measureText(t).width; }
  /** Testo sempre dentro ai margini. `parti` = [[testo, forte], ...] */
  testo(parti, x, y, { size = 4.6, anc = 'start', o = 1, c = '#fff' } = {}) {
    const m = 4.5 * this.v; let w = 0; for (const [t, f] of parti) w += this.largo(t, size, f ? 700 : 400) + size * this.v * 0.26; const max = this.W - 2 * m; if (w > max) { size *= max / w; w = max; }
    let x0 = anc === 'middle' ? x - w / 2 : anc === 'end' ? x - w : x; x0 = Math.max(m, Math.min(this.W - m - w, x0));
    const e = (t) => t.replace(/[&<>]/g, (q) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;' }[q]));
    this.el('text', { x: x0, y, fill: c, 'fill-opacity': o, 'font-size': size * this.v, 'dominant-baseline': 'central' }, parti.map(([t, f], i) => `<tspan font-weight="${f ? 700 : 400}"${i ? ` dx="${(size * this.v * 0.26).toFixed(1)}"` : ''}>${e(t)}</tspan>`).join('')); return [x0, w];
  }
  /** Linea di misura tra due punti dello schermo: aste alle estremita', valore accanto (mai sopra la linea). */
  misura(a, b, g, o, [val, un], nome, lato = 1) {
    { const X = Math.abs(a[0] - b[0]), Y = Math.abs(a[1] - b[1]); if (Y < X * 0.16) { const y = (a[1] + b[1]) / 2; a = [a[0], y]; b = [b[0], y]; if (lato > 0) this.sotto = Math.max(this.sotto, y + (nome ? 12 : 7) * this.v); } else if (X < Y * 0.16) { const x = (a[0] + b[0]) / 2; a = [x, a[1]]; b = [x, b[1]]; } }
    const mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2, A = [mx + (a[0] - mx) * g, my + (a[1] - my) * g], B = [mx + (b[0] - mx) * g, my + (b[1] - my) * g], dx = B[0] - A[0], dy = B[1] - A[1], l = Math.hypot(dx, dy) || 1, nx = -dy / l, ny = dx / l, t = 1.5 * this.v;
    this.linea(A[0], A[1], B[0], B[1], o); this.linea(A[0] - nx * t, A[1] - ny * t, A[0] + nx * t, A[1] + ny * t, o); this.linea(B[0] - nx * t, B[1] - ny * t, B[0] + nx * t, B[1] + ny * t, o);
    const oriz = Math.abs(dx) > Math.abs(dy), P = [[val, 1], [un, 1]]; if (Math.min(Math.abs(dx), Math.abs(dy)) > 0.2 * l) { const s = (ny * (my - this.H / 2) + nx * (mx - this.W / 2)) < 0 ? -1 : 1, X = mx + nx * s * 3.6 * this.v, Y = my + ny * s * 3.6 * this.v; this.testo(P, X, Y, { anc: nx * s > 0 ? 'start' : 'end', o }); } else if (oriz) { this.testo(P, mx, my + lato * 4.6 * this.v, { anc: 'middle', o }); if (nome) this.testo([[nome, 0]], mx, my + lato * 9.4 * this.v, { anc: 'middle', o: o * 0.8, size: 3.7 }); }
    else { const x = mx + lato * 3 * this.v, an = lato > 0 ? 'start' : 'end'; this.testo(P, x, my + (nome ? -2.3 * this.v : 0), { anc: an, o }); if (nome) this.testo([[nome, 0]], x, my + 2.9 * this.v, { anc: an, o: o * 0.8, size: 3.7 }); }
  }
  /** Richiami: punto sul soggetto, linea sottile e nome a lato; i nomi non si accavallano mai. */
  richiami(L, alto, basso) {
    for (const lato of [-1, 1]) {
      const X = L.filter((q) => q.lato === lato).sort((p, q) => p.y - q.y), passo = 7.2 * this.v; X.forEach((q, i) => { q.ty = Math.max(alto, Math.min(basso, q.y), i ? X[i - 1].ty + passo : 0); }); for (let i = X.length - 1; i >= 0; i--) { const lim = i === X.length - 1 ? basso : X[i + 1].ty - passo; if (X[i].ty > lim) X[i].ty = lim; }
      for (const q of X) { const m = 5 * this.v, w = this.largo(q.testo, 4.2, 700) + 1.1 * this.v, tx = lato < 0 ? m : this.W - m, x1 = lato < 0 ? m + w + 1.4 * this.v : this.W - m - w - 1.4 * this.v, g = q.g; this.punto(q.x, q.y, 0.75 * Math.min(1, g * 2), 1);
        const px = q.x + (x1 - q.x) * g, py = q.y + (q.ty - q.y) * g; this.linea(q.x, q.y, px, py, 0.85, 0.28); this.testo([[q.testo, 1]], tx, q.ty, { anc: lato < 0 ? 'start' : 'end', size: 4.2, o: clamp01(g * 2 - 1) }); }
    }
  }
  /** Soggetto largo in verticale: i nomi stanno in righe sopra e sotto, con una linea che scende sul punto. */
  righe(L, su, giu, meta) {
    const m = 5 * this.v, gap = 5 * this.v; for (const lato of [-1, 1]) { const X = L.filter((q) => (q.y < meta || this.sotto > meta ? -1 : 1) === lato).sort((a, b) => a.x - b.x), righe = [[]]; let w = 0; for (const q of X) { q.w = this.largo(q.testo, 4.3, 700) + 1.2 * this.v; if (w + q.w + gap > this.W - 2 * m && w) { righe.push([]); w = 0; } righe.at(-1).push(q); w += q.w + gap; }
      righe.forEach((R, r) => { R.forEach((q, i) => { q.tx = Math.max(q.x, i ? R[i - 1].tx + (R[i - 1].w + q.w) / 2 + gap : m + q.w / 2); }); for (let i = R.length - 1; i >= 0; i--) { const lim = i === R.length - 1 ? this.W - m - R[i].w / 2 : R[i + 1].tx - (R[i + 1].w + R[i].w) / 2 - gap; if (R[i].tx > lim) R[i].tx = lim; }
        for (const q of R) { const y = (lato < 0 ? su : this.sotto > meta ? Math.max(giu, this.sotto) : giu) + lato * (4 + r * 6.6) * this.v, y1 = y - lato * 3.2 * this.v, g = clamp01(q.g); this.punto(q.x, q.y, 0.8 * Math.min(1, g * 2), 1); this.linea(q.x, q.y, q.x + (q.tx - q.x) * g, q.y + (y1 - q.y) * g, 0.9, 0.3); this.testo([[q.testo, 1]], q.tx, y, { anc: 'middle', size: 4.3, o: clamp01(g * 2 - 1) }); } }); }
  }
  /** Grafico minimo: una linea o poche barre, solo i valori del copione. Riquadro in frazioni dello schermo. */
  grafico(G, r, k, o) {
    const [x0, y0, x1, y1] = [r[0] * this.W, r[1] * this.H, r[2] * this.W, r[3] * this.H], v = this.v, c = G.colore || '#ffb55a', P = G.punti, max = Math.max(...P.map((p) => p.y)), min = Math.min(0, ...P.map((p) => p.y)), Y = (y) => y1 - ((y - min) / (max - min || 1)) * (y1 - y0 - 9 * v);
    if (G.titolo) this.testo([[G.titolo, 0]], x0, y0 - 2 * v, { size: 4, o: o * 0.85 });
    this.linea(x0, y1, x0 + (x1 - x0) * seg(k, 0, 0.25, ease.outCubic), y1, o * 0.45, 0.25);
    if (G.tipo === 'barre') { const n = P.length, w = (x1 - x0) / n; P.forEach((p, i) => { const g = seg(k, 0.12 + (i / n) * 0.35, 0.45, ease.outCubic), cx = x0 + w * (i + 0.5), h = Y(0) - Y(p.y * g), bw = Math.min(w * 0.42, 13 * v), forte = i === (G.forte ?? P.findIndex((q) => q.y === max)); const top = Y(0) - h, rr = Math.min(1 * v, Math.abs(h) / 2); this.via(`M${cx - bw / 2} ${Y(0)}V${top + rr}Q${cx - bw / 2} ${top} ${cx - bw / 2 + rr} ${top}H${cx + bw / 2 - rr}Q${cx + bw / 2} ${top} ${cx + bw / 2} ${top + rr}V${Y(0)}Z`, o, 0, 'none', forte ? c : '#c9ccd6'); this.testo([[numero(p.y * g, p.d) , 1], ...(G.unita && n <= 3 ? [[G.unita, 0]] : [])], cx, top - 3.4 * v, { anc: 'middle', o: o * clamp01(g * 3), size: 4.2 }); this.testo([[p.x, 0]], cx, y1 + 4 * v, { anc: 'middle', o: o * 0.85, size: 3.6 }); }); return; }
    const n = P.length, g = seg(k, 0.1, 0.65, ease.inOutSine) * (n - 1), X = (i) => x0 + 2 * v + (i / Math.max(1, n - 1)) * (x1 - x0 - 4 * v); let d = `M${X(0).toFixed(1)} ${Y(P[0].y).toFixed(1)}`, ex = X(0), ey = Y(P[0].y);
    for (let i = 1; i < n; i++) { const f = clamp01(g - i + 1); if (f <= 0) break; ex = X(i - 1) + (X(i) - X(i - 1)) * f; ey = Y(P[i - 1].y + (P[i].y - P[i - 1].y) * f); d += `L${ex.toFixed(1)} ${ey.toFixed(1)}`; }
    this.via(d + `L${ex.toFixed(1)} ${y1}L${X(0).toFixed(1)} ${y1}Z`, o * 0.13, 0, 'none', c); this.via(d, o, 0.75, c); this.punto(ex, ey, 1.25, o, c);
    P.forEach((p, i) => { if (n <= 6 || i === 0 || i === n - 1) this.testo([[p.x, 0]], X(i), y1 + 4 * v, { anc: 'middle', o: o * 0.8, size: 3.5 }); }); const i = Math.round(g), q = P[Math.min(n - 1, i)]; if (Math.abs(g - i) < 0.12 || g >= n - 1) this.testo([[numero(q.y, q.d), 1], ...(G.unita ? [[G.unita, 0]] : [])], ex, ey - 5 * v, { anc: 'middle', o, size: 5 });
  }
}
export const decimaliDi = decimali;
