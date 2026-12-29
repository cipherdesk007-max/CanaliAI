// Una cosa poggiata su un'altra la tocca davvero. Conti sulle sagome, senza disegnare: provati da soli in tools/prove/scena-nuova/appoggio.js.
// Una cosa e' { w, h, profilo }; il profilo dice, colonna per colonna, dove comincia sotto (giu) e dove finisce sopra (su): 0 = in fondo alla sua scatola, 1 = in cima, null = li' non c'e' niente. Senza profilo (un oggetto pronto) vale la scatola.
const N = 60;
const giu = (B, i) => (B.profilo ? B.profilo.giu[i] : 0), su = (C, x) => { const i = Math.floor(x * N); return i < 0 || i >= N ? null : C.profilo ? C.profilo.su[i] : 1; };
/** Il vuoto fra le due sagome, colonna per colonna, quando le due scatole si toccano. `dx`: di quanto B sta di lato. */
export function vuoti(C, B, dx = 0) { const V = []; for (let i = 0; i < N; i++) { const g = giu(B, i), u = su(C, (((i + 0.5) / N - 0.5) * B.w + dx) / C.w + 0.5); if (g !== null && u !== null) V.push(g * B.h + (1 - u) * C.h); } return V.sort((a, b) => a - b); }
/** Di quanto deve scendere B: fino a poggiare su un decimo della sua larghezza, non su una punta sola; ma una punta non affonda per piu' di un ottavo dell'altezza di B. */
export function cala(C, B, dx = 0) { const V = vuoti(C, B, dx); return V.length ? Math.max(0, Math.min(V[Math.floor(V.length * 0.1)], V[0] + B.h / 8)) : 0; }
/** L'altezza (0..1) della salita a quel punto della larghezza: la sagoma, senza lo scalino di ogni mattone. nil di sagoma = la diagonale. */
export function salita(C, x, verso = 1) { const L = []; if (C.profilo) for (let i = -5; i <= 5; i++) { const u = su(C, x + i / N); if (u !== null) L.push(u); } return L.length ? L.reduce((a, b) => a + b, 0) / L.length : verso > 0 ? x : 1 - x; }
