// Inquadrature sulle immagini vere: ritaglio sul soggetto, movimento lento e tagli a tempo di musica. Solo conti, senza Three.js.
// Coordinate dell'immagine: 0..1, y verso il basso. Il risultato e' sempre dentro all'immagine: mai bordi neri.
import { clamp, clamp01, lerp } from './math.js';

/** Margine attorno al ritaglio (frazione del ritaglio) per spostamento degli strati, rotazione e colpi di camera. */
export const MARGINE = 0.045;
const MIN_ZOOM = 1 / (1 - 2 * MARGINE);

/**
 * m: { w, h, box:[x0,y0,x1,y1], punto?:[x,y] } immagine, riquadro del soggetto e punto che attira l'occhio (il muso, non la coda); ar = larghezza/altezza dello schermo; outH = pixel in altezza del video.
 * Restituisce { cw, ch, a:{x,y,z}, b:{x,y,z}, modo }: ritaglio a zoom 1, inizio e fine del movimento.
 */
export function inquadra(m, { ar, outH = 1920, durata = 3, modo = 'avvicina', verso = 1, dettaglio = false, apertura = false, tx = 0.5, ty = 0.44 } = {}) {
  const ia = m.w / m.h, cw = ia > ar ? ar / ia : 1, ch = ia > ar ? 1 : ia / ar;
  const b = m.box, bw = Math.max(0.02, b[2] - b[0]), bh = Math.max(0.02, b[3] - b[1]), pt = m.punto || [(b[0] + b[2]) / 2, (b[1] + b[3]) / 2], largo = bw > cw * 1.02 && !dettaglio, alto = bh > ch * 1.1 && ch < 1;
  // nel dettaglio e quando il soggetto non ci sta tutto comanda il punto d'interesse
  const cx = dettaglio || largo ? lerp((b[0] + b[2]) / 2, pt[0], 0.85) : (b[0] + b[2]) / 2, cy = dettaglio || alto ? lerp((b[1] + b[3]) / 2, pt[1], 0.85) : (b[1] + b[3]) / 2;
  // quanto si puo' stringere senza sgranare: al massimo 1,7 pixel di video per pixel di foto
  const nitido = Math.max(MIN_ZOOM, (m.h * ch) / (outH / 1.7)), tetto = Math.min(dettaglio ? 2.6 : 1.9, nitido);
  const adatto = Math.min((0.62 * ch) / bh, (0.96 * cw) / bw) * (dettaglio ? 1.6 : 1), z = clamp(adatto, Math.min(MIN_ZOOM * 1.02, tetto), tetto);
  const passo = Math.min(1, durata / 3.2);
  if (largo) modo = 'scorre'; else if (alto) modo = 'sale';
  const metti = (x, y, k) => { const q = clamp(k, MIN_ZOOM, Math.max(MIN_ZOOM, tetto * 1.12)), hw = cw / q / 2 / (1 - 2 * MARGINE), hh = ch / q / 2 / (1 - 2 * MARGINE); return { x: clamp(x, hw, 1 - hw), y: clamp(y, hh, 1 - hh), z: q }; };
  const su = (k) => cy - (ty - 0.5) * (ch / k), la = (k) => cx - (tx - 0.5) * (cw / k); let A, B;
  if (modo === 'allontana') { const k1 = z * (1 + 0.16 * passo); A = metti(la(k1), su(k1), k1); B = metti(la(z), su(z), z); }
  else if (modo === 'scorre') { // un soggetto largo si scopre andando VERSO il punto d'interesse; in apertura si parte gia' da li'
    const s = clamp(largo ? bw - cw * 0.8 : cw * 0.24, 0, (cw * (apertura ? 0.4 : 0.62)) / z) * passo, d = largo ? (pt[0] >= (b[0] + b[2]) / 2 ? 1 : -1) : verso, i = apertura ? 0.12 : largo ? 0.88 : 0.5, X = la(z);
    A = metti(X - d * s * i, su(z), z); B = metti(X + d * s * (1 - i), su(z), z * 1.04); if (apertura && largo) B = metti(X - d * s, su(z), z * 1.04); }
  else if (modo === 'sale') { const s = clamp(alto ? bh - ch * 0.8 : ch * 0.14, 0, (ch * 0.5) / z) * passo; A = metti(la(z), su(z) + (verso * s) / 2, z); B = metti(la(z), su(z) - (verso * s) / 2, z * 1.03); }
  else { const k0 = z / (1 + 0.17 * passo); A = metti(la(k0) + clamp(0.5 - la(k0), -0.12, 0.12) * cw * passo, su(k0), k0); B = metti(la(z), su(z), z); }
  // immagine piccola o gia' tutta usata: almeno un filo di zoom, una foto non resta mai ferma
  if (Math.abs(A.z / B.z - 1) < 0.03 && Math.abs(A.x - B.x) < 0.02 * cw && Math.abs(A.y - B.y) < 0.02 * ch) B = metti(B.x, B.y, Math.max(A.z, B.z) * 1.07), A = metti(A.x, A.y, Math.min(A.z, B.z / 1.07));
  return { cw, ch, a: A, b: B, modo };
}

/** Ritaglio al punto k (0..1) del movimento: { x, y, w, h } in frazioni dell'immagine (centro e misure). Lo zoom va in scala logaritmica: velocita' costante all'occhio. */
export function ritaglio(p, k, colpo = 1) {
  const q = lerp(k, k * k * (3 - 2 * k), 0.35), z = p.a.z * Math.pow(p.b.z / p.a.z, q) * colpo;
  return { x: lerp(p.a.x, p.b.x, q), y: lerp(p.a.y, p.b.y, q), w: p.cw / z, h: p.ch / z };
}

/** Parte dell'immagine che serve davvero (movimento compreso): il resto non si carica nella memoria grafica. */
export function zona(p) {
  const r = [p.a, p.b].map((q) => { const hw = p.cw / q.z / 2 / (1 - 2 * MARGINE), hh = p.ch / q.z / 2 / (1 - 2 * MARGINE); return [q.x - hw, q.y - hh, q.x + hw, q.y + hh]; });
  return [0, 1].map((i) => clamp01(Math.min(r[0][i], r[1][i]))).concat([2, 3].map((i) => clamp01(Math.max(r[0][i], r[1][i]))));
}

/** Inizio di ogni immagine dentro alla scena (secondi): parti uguali, spostate sulla battuta piu' vicina se non le accorcia troppo. */
export function tagli(n, durata, inizio = 0, battute = []) {
  const t = [0], min = Math.min(1.1, (durata / n) * 0.7);
  for (let i = 1; i < n; i++) {
    const v = (i * durata) / n, b = battute.map((x) => x - inizio).filter((x) => Math.abs(x - v) < 0.42 && x - t[i - 1] >= min && durata - x >= min * (n - i)).sort((x, y) => Math.abs(x - v) - Math.abs(y - v))[0];
    t.push(b === undefined ? v : b);
  }
  return t;
}

/** Dove guarda l'occhio, se il telefono non l'ha detto: differenza dal bordo, dettaglio, colore. px = RGBA w*h (piccola, circa 64 di lato). */
export function fuoco(px, w, h) {
  const n = w * h, Y = new Float32Array(n), S = new Float32Array(n), bordo = [0, 0, 0]; let nb = 0;
  for (let i = 0; i < n; i++) { Y[i] = 0.3 * px[i * 4] + 0.59 * px[i * 4 + 1] + 0.11 * px[i * 4 + 2]; const x = i % w, y = (i / w) | 0; if (x < 2 || y < 2 || x >= w - 2 || y >= h - 2) { nb++; for (let c = 0; c < 3; c++) bordo[c] += px[i * 4 + c]; } }
  for (let c = 0; c < 3; c++) bordo[c] /= nb;
  for (let y = 1; y < h - 1; y++) for (let x = 1; x < w - 1; x++) {
    const i = y * w + x, e = Math.abs(Y[i + 1] - Y[i - 1]) + Math.abs(Y[i + w] - Y[i - w]), d = Math.hypot(px[i * 4] - bordo[0], px[i * 4 + 1] - bordo[1], px[i * 4 + 2] - bordo[2]);
    const u = (x + 0.5) / w - 0.5, v = (y + 0.5) / h - 0.48; S[i] = (e * 0.8 + d * 0.6) * Math.exp(-(u * u + v * v) * 3.2);
  }
  // sfocatura: contano le zone, non i puntini
  const r = Math.max(2, Math.round(Math.min(w, h) / 10)), B = sfuma(sfuma(S, w, h, r), w, h, r); let max = 0, im = 0; B.forEach((v, i) => { if (v > max) { max = v; im = i; } }); if (!(max > 0)) return { box: [0.25, 0.25, 0.75, 0.75], punto: [0.5, 0.5], mappa: B };
  for (let i = 0; i < n; i++) B[i] /= max;
  let x0 = w, y0 = h, x1 = 0, y1 = 0; for (let i = 0; i < n; i++) if (B[i] > 0.62) { const x = i % w, y = (i / w) | 0; x0 = Math.min(x0, x); x1 = Math.max(x1, x + 1); y0 = Math.min(y0, y); y1 = Math.max(y1, y + 1); }
  return { box: [x0 / w, y0 / h, x1 / w, y1 / h], punto: [((im % w) + 0.5) / w, (((im / w) | 0) + 0.5) / h], mappa: B };
}

/** Media su un quadrato, in due passate. */
export function sfuma(S, w, h, r) {
  const A = new Float32Array(w * h), B = new Float32Array(w * h);
  for (let y = 0; y < h; y++) { let s = 0; for (let x = -r; x <= r; x++) s += S[y * w + clamp(x, 0, w - 1)]; for (let x = 0; x < w; x++) { A[y * w + x] = s / (2 * r + 1); s += S[y * w + Math.min(w - 1, x + r + 1)] - S[y * w + Math.max(0, x - r)]; } }
  for (let x = 0; x < w; x++) { let s = 0; for (let y = -r; y <= r; y++) s += A[clamp(y, 0, h - 1) * w + x]; for (let y = 0; y < h; y++) { B[y * w + x] = s / (2 * r + 1); s += A[Math.min(h - 1, y + r + 1) * w + x] - A[Math.max(0, y - r) * w + x]; } }
  return B;
}

/** Sviluppo comune: ogni foto arriva con luce e colori suoi, qui si portano verso la stessa resa. px RGBA -> { lo, hi, gamma, wb[3], sat }. */
export function sviluppo(px) {
  const n = px.length / 4, Y = new Float32Array(n), m = [0, 0, 0]; let sat = 0;
  for (let i = 0; i < n; i++) { const r = px[i * 4] / 255, g = px[i * 4 + 1] / 255, b = px[i * 4 + 2] / 255; m[0] += r; m[1] += g; m[2] += b; Y[i] = 0.2126 * r + 0.7152 * g + 0.0722 * b; const M = Math.max(r, g, b); sat += M > 0.02 ? (M - Math.min(r, g, b)) / M : 0; }
  const s = Y.slice().sort(), q = (k) => s[Math.min(n - 1, Math.floor(k * n))], lo = Math.min(0.14, q(0.01)), hi = clamp(q(0.997) * 1.02, 0.78, 1);
  const med = clamp((q(0.5) - lo) / (hi - lo), 0.02, 0.98), g = clamp(Math.log(lerp(med, 0.38, 0.4)) / Math.log(med), 0.74, 1.3); // mezzi toni verso 0,38, solo a meta' strada: la notte resta notte
  const M = (m[0] + m[1] + m[2]) / 3 || 1, wb = m.map((x) => clamp(Math.pow(M / Math.max(1e-3, x), 0.22), 0.88, 1.14)); // dominante corretta di poco: il mare resta blu
  sat /= n; return { lo, hi, gamma: g, wb, sat: clamp(lerp(1, 0.42 / Math.max(0.08, sat), 0.35), 0.84, 1.18) };
}
