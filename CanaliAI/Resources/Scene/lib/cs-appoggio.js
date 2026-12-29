// Una cosa poggiata su un'altra la tocca davvero. Conti sulle sagome, senza disegnare: provati da soli in tools/prove/scena-nuova/appoggio.js.
// Una cosa e' { w, h, profilo }; il profilo dice, colonna per colonna, dove comincia sotto (giu) e dove finisce sopra (su): 0 = in fondo alla sua scatola, 1 = in cima, null = li' non c'e' niente. Senza profilo (un oggetto pronto) vale la scatola.
const N = 60;
const giu = (B, i) => (B.profilo ? B.profilo.giu[i] : 0), su = (C, x) => { const i = Math.floor(x * N); return i < 0 || i >= N ? null : C.profilo ? C.profilo.su[i] : 1; };
/** Il vuoto fra le due sagome, colonna per colonna, quando le due scatole si toccano. `dx`: di quanto B sta di lato. */
export function vuoti(C, B, dx = 0) { const V = []; for (let i = 0; i < N; i++) { const g = giu(B, i), u = su(C, (((i + 0.5) / N - 0.5) * B.w + dx) / C.w + 0.5); if (g !== null && u !== null) V.push(g * B.h + (1 - u) * C.h); } return V.sort((a, b) => a - b); }
/** Di quanto deve scendere B: fino a poggiare su un decimo della sua larghezza, non su una punta sola; ma una punta non affonda per piu' di un ottavo dell'altezza di B. Un carico visto di tre quarti ha lo spigolo davanti sopra il piano, non sul suo bordo di dietro: per lui `quota` e `tetto` sono piu' grandi. */
export function cala(C, B, dx = 0, quota = 0.1, tetto = 1 / 8) { const V = vuoti(C, B, dx); return V.length ? Math.max(V[0] < 0 ? V[0] : 0, Math.min(V[Math.floor(V.length * quota)], V[0] + B.h * tetto)) : 0; }
/** L'altezza (0..1) della salita a quel punto della larghezza: la sagoma, senza lo scalino di ogni mattone. nil di sagoma = la diagonale. */
export function salita(C, x, verso = 1) { const L = []; if (C.profilo) for (let i = -5; i <= 5; i++) { const u = su(C, x + i / N); if (u !== null) L.push(u); } return L.length ? L.reduce((a, b) => a + b, 0) / L.length : verso > 0 ? x : 1 - x; }
/** Un attrezzo a T disegnato con la testa in alto (martello, zappa, scopa, rastrello) lavora con la testa: in cima e' molto piu' largo, per poco, e sotto e' un manico sottile. Un cacciavite ha il manico largo e lungo: resta com'e'. */
export function testaSu(p) {
  if (!p) return false; const R = Array.from({ length: N }, (_, j) => p.su.filter((s, i) => s !== null && p.giu[i] <= (j + 0.5) / N && s > (j + 0.5) / N).length), M = Math.max(...R), manico = R.slice(0, Math.round(N * 0.55)), largo = R.filter((r) => r > M * 0.6).length;
  return R.findIndex((r) => r > M * 0.6) > N * 0.55 && largo <= N * 0.4 && Math.max(...manico) < M * 0.55 && Math.min(...manico) > 0;
}
/** La stessa sagoma girata di mezzo giro. */
export const capovolto = (p) => ({ su: p.giu.map((_, i) => (p.giu[N - 1 - i] === null ? null : 1 - p.giu[N - 1 - i])), giu: p.su.map((_, i) => (p.su[N - 1 - i] === null ? null : 1 - p.su[N - 1 - i])) });
/** Quanto pende il piano di C sotto B, in radianti: chi ci sta sopra pende con lui, se no lo tocca in un punto solo. Senza sagoma e' piatto. */
export function pende(C, B, dx = 0) {
  if (!C.profilo) return 0; const X = [], Y = []; for (let i = 0; i < N; i++) { const x = ((i + 0.5) / N - 0.5) * B.w, u = su(C, (x + dx) / C.w + 0.5); if (u !== null) { X.push(x); Y.push(u * C.h); } } if (X.length < N / 4) return 0;
  const m = (L) => L.reduce((a, b) => a + b, 0) / L.length, mx = m(X), my = m(Y), k = X.reduce((a, x, i) => a + (x - mx) * (Y[i] - my), 0) / X.reduce((a, x) => a + (x - mx) ** 2, 0); return Math.max(-0.35, Math.min(0.35, Math.atan(k)));
}
/** B girata di poco: ogni colonna sale o scende con l'inclinazione. */
export const inclinata = (B, a) => { const P = B.profilo || { su: Array(N).fill(1), giu: Array(N).fill(0) }, s = (L) => L.map((v, i) => (v === null ? null : v + Math.tan(a) * ((i + 0.5) / N - 0.5) * B.w / B.h)); return { ...B, profilo: { su: s(P.su), giu: s(P.giu) } }; };
