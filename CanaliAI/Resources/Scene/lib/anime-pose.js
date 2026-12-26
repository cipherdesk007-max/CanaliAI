// Pose per punti: bacino, piedi e mani sono posizioni (metri, corpo alto 1.78, guarda verso +z, sinistra = +x); gomiti e ginocchia li trova il corpo.
// Cosi' i piedi restano piantati a terra e il pugno arriva davvero dove deve arrivare.
import { clamp01, lerp, ease } from './stage.js';

const BASE = { gira: [0, 0, 0], bac: [0, 0.92, 0], br: [0, 0, 0], to: [0, 0, 0], te: [0, 0, 0], mL: [0.27, 0.8, 0.06], mR: [-0.27, 0.8, 0.06], gL: [0.6, -0.2, -1], gR: [-0.6, -0.2, -1], aL: 0, aR: 0, wL: 0, wR: 0, pL: [0.11, 0.075, 0, 0, 0.2], pR: [-0.11, 0.075, 0, 0, -0.2], kL: [0.2, 0, 1], kR: [-0.2, 0, 1] };
export const posa = (o = {}, b = BASE) => ({ ...b, ...o });
export function misto(a, b, k) { if (k <= 0) return a; if (k >= 1) return b; const o = {}; for (const q in BASE) o[q] = Array.isArray(BASE[q]) ? a[q].map((x, i) => lerp(x || 0, b[q][i] || 0, k)) : lerp(a[q], b[q], k); return o; }
/** Scambia destra e sinistra. */
export function specchio(p) { const x = (v) => v.map((q, i) => (i === 0 || i === 4 ? -q : q)), r = (v) => [v[0], -v[1], -v[2]]; return { gira: r(p.gira), bac: [-p.bac[0], p.bac[1], p.bac[2]], br: r(p.br), to: r(p.to), te: r(p.te), mL: x(p.mR), mR: x(p.mL), gL: x(p.gR), gR: x(p.gL), aL: p.aR, aR: p.aL, wL: p.wR, wR: p.wL, pL: x(p.pR), pR: x(p.pL), kL: x(p.kR), kR: x(p.kL) }; }

// piede sinistro avanti, destro dietro: la guardia da cui partono i colpi
const GUARDIA = posa({ bac: [0, 0.82, -0.02], br: [0.08, -0.45, 0], to: [0.16, -0.2, 0], te: [-0.12, 0.6, 0], mL: [0.13, 1.3, 0.4], mR: [-0.12, 1.2, 0.2], gL: [0.7, -1, 0.1], gR: [-0.9, -0.8, -0.2], pL: [0.12, 0.075, 0.3, 0, 0.15], pR: [-0.17, 0.085, -0.34, 0.12, -0.75], kL: [0.25, 0, 1], kR: [-0.7, 0, 0.8] });
const g = (o) => posa(o, GUARDIA);
export const POSE = {
  dritto: posa({ to: [-0.03, 0, 0], pL: [0.13, 0.075, 0.02, 0, 0.3], pR: [-0.13, 0.075, -0.02, 0, -0.3], bac: [0, 0.915, 0] }),
  fiero: posa({ bac: [0, 0.9, 0], br: [0, -0.15, 0.03], to: [-0.06, 0.1, -0.03], te: [0.02, 0.1, 0], mL: [0.33, 0.86, 0.1], mR: [-0.32, 0.84, 0.02], gL: [1, 0.1, -0.7], gR: [-1, 0.1, -0.7], pL: [0.2, 0.075, 0.08, 0, 0.4], pR: [-0.2, 0.075, -0.08, 0, -0.45] }),
  guardia: GUARDIA,
  bassa: g({ bac: [0, 0.66, -0.05], br: [0.25, -0.5, 0], to: [0.3, -0.25, 0], te: [-0.45, 0.7, 0], mL: [0.3, 0.86, 0.5], mR: [-0.42, 0.95, -0.12], aL: 1, gR: [-1, 0.5, -0.6], pL: [0.2, 0.075, 0.42, 0, 0.2], pR: [-0.25, 0.09, -0.42, 0.15, -0.8] }),
  // ---- corsa a testa bassa, braccia indietro distese (due passi opposti)
  scattoA: posa({ bac: [0, 0.74, 0], br: [0.62, -0.18, 0], to: [0.42, 0.1, 0], te: [-0.85, 0.05, 0], mL: [0.34, 0.93, -0.42], mR: [-0.36, 1.0, -0.4], gL: [1, 0.4, -0.4], gR: [-1, 0.4, -0.4], aL: 1, aR: 1, pL: [0.09, 0.3, 0.42, -0.35, 0], pR: [-0.09, 0.2, -0.66, 1.1, 0] }),
  scattoB: posa({ bac: [0, 0.7, 0], br: [0.62, 0.18, 0], to: [0.42, -0.1, 0], te: [-0.85, -0.05, 0], mL: [0.36, 1.0, -0.4], mR: [-0.34, 0.93, -0.42], gL: [1, 0.4, -0.4], gR: [-1, 0.4, -0.4], aL: 1, aR: 1, pL: [0.09, 0.34, -0.5, 1.2, 0], pR: [-0.09, 0.085, 0.12, 0, 0] }),
  frena: g({ bac: [0, 0.62, -0.22], br: [-0.12, -0.6, 0], to: [0.35, -0.3, 0.1], te: [-0.15, 0.85, 0], mL: [0.34, 1.12, 0.42], mR: [-0.5, 0.9, -0.2], aR: 1, aL: 1, pL: [0.18, 0.075, 0.46, -0.1, 0.2], pR: [-0.3, 0.08, -0.38, 0.05, -1.1] }),
  // ---- pugno destro: caricamento, distensione, rientro
  pugno0: g({ bac: [-0.04, 0.76, -0.14], br: [0.05, -0.85, 0], to: [0.1, -0.6, 0.06], te: [-0.1, 1.3, 0], mL: [0.18, 1.32, 0.42], aL: 1, mR: [-0.42, 1.24, -0.32], gR: [-0.7, 0.5, -0.8] }),
  pugno1: g({ bac: [0.06, 0.76, 0.22], br: [0.2, 0.5, 0], to: [0.22, 0.62, -0.05], te: [-0.22, -0.85, 0], mL: [0.26, 1.02, 0.02], gL: [0.8, -0.3, -1], mR: [0.0, 1.36, 0.88], gR: [-1, -0.3, 0], pL: [0.12, 0.075, 0.44, 0, 0.1], pR: [-0.16, 0.13, -0.5, 0.55, -0.3] }),
  // ---- gancio sinistro largo
  gancio0: g({ bac: [0.03, 0.72, -0.05], br: [0.12, 0.35, 0], to: [0.18, 0.75, 0.12], te: [-0.15, -0.9, 0], mL: [0.6, 1.2, -0.1], gL: [0.6, 0.6, -0.8], mR: [-0.12, 1.25, 0.28] }),
  gancio1: g({ bac: [0.02, 0.74, 0.16], br: [0.15, -0.7, 0], to: [0.15, -0.85, -0.08], te: [-0.15, 1.35, 0], mL: [-0.05, 1.4, 0.66], gL: [1, 0.25, 0.4], mR: [-0.3, 1.1, 0.0], pL: [0.14, 0.09, 0.34, 0.15, -0.5] }),
  // ---- montante destro
  montante0: g({ bac: [-0.05, 0.56, 0.0], br: [0.35, -0.6, 0], to: [0.4, -0.5, 0.15], te: [-0.45, 0.95, 0], mL: [0.2, 1.05, 0.4], mR: [-0.36, 0.66, 0.0], gR: [-0.8, 0.2, -1] }),
  montante1: g({ bac: [0.03, 0.95, 0.2], br: [-0.12, 0.4, 0], to: [-0.3, 0.5, 0], te: [-0.35, -0.5, 0], mL: [0.36, 0.95, -0.08], mR: [-0.05, 1.82, 0.42], gR: [-0.5, -0.6, 0.9], pL: [0.12, 0.11, 0.28, 0.45, 0.1], pR: [-0.14, 0.2, -0.24, 0.9, -0.2] }),
  // ---- calcio alto destro, gamba tesa
  calcio0: g({ bac: [0.03, 0.88, -0.02], br: [-0.05, -0.5, 0], to: [0.2, -0.2, 0], te: [-0.05, 0.6, 0], mL: [0.35, 1.25, 0.3], mR: [-0.38, 1.1, 0.1], pL: [0.06, 0.075, 0.08, 0, 0.5], pR: [-0.12, 0.62, 0.22, 0.5, 0], kR: [-0.5, 0.5, 1] }),
  calcio1: g({ bac: [0.05, 0.9, 0.05], br: [-0.35, 0.95, 0.42], to: [0.1, -0.5, 0.35], te: [0.1, -0.35, -0.25], mL: [0.62, 1.3, -0.12], gL: [0.4, -0.6, -0.8], mR: [-0.1, 0.86, -0.32], aL: 1, gR: [-1, 0, -0.5], pL: [0.08, 0.075, 0.0, 0, 1.6], pR: [-0.16, 1.42, 0.8, -1.0, 0.8], kL: [1, 0, 0.6], kR: [-0.4, 0.8, 0.4] }),
  // ---- spazzata bassa
  spazza0: g({ bac: [0.04, 0.45, -0.05], br: [0.4, -0.9, 0], to: [0.35, -0.3, 0], te: [-0.4, 1.1, 0], mL: [0.35, 0.35, 0.25], aL: 1, mR: [-0.45, 0.8, -0.3], pL: [0.12, 0.09, 0.05, 0.3, 0.6], pR: [-0.5, 0.1, -0.35, 0, -0.8] }),
  spazza1: g({ bac: [0.05, 0.42, 0.02], br: [0.3, 0.9, 0.1], to: [0.3, 0.2, 0.2], te: [-0.35, -0.6, 0], mL: [0.45, 0.12, -0.1], aL: 1, gL: [0.6, 0.5, -1], mR: [-0.5, 0.9, -0.2], pL: [0.1, 0.09, -0.02, 0.35, 1.0], pR: [-0.1, 0.11, 0.86, -0.4, 0.9], kL: [0.8, 0, 0.8], kR: [-0.3, 1, 0.3] }),
  // ---- difese
  parata: g({ bac: [0, 0.76, -0.12], br: [0.05, -0.35, 0], to: [0.3, -0.1, 0], te: [0.1, 0.4, 0], mL: [-0.06, 1.42, 0.34], mR: [0.07, 1.36, 0.3], gL: [0.9, -0.7, 0.35], gR: [-0.9, -0.7, 0.35], pR: [-0.2, 0.085, -0.45, 0.1, -0.7] }),
  parataAlta: g({ bac: [0, 0.66, -0.1], br: [0.1, -0.3, 0], to: [0.05, -0.1, 0.06], te: [-0.3, 0.35, 0], mL: [-0.12, 1.55, 0.3], mR: [0.13, 1.52, 0.26], gL: [1, -0.1, 0.4], gR: [-1, -0.1, 0.4], pR: [-0.22, 0.09, -0.46, 0.15, -0.8] }),
  // si abbassa sotto il calcio, una mano a terra
  sotto: g({ bac: [0.02, 0.4, -0.14], br: [0.45, -0.35, 0], to: [0.5, -0.15, 0.12], te: [-0.5, 0.5, 0], mL: [0.32, 0.13, 0.3], aL: 1, gL: [0.9, 0.3, -0.4], mR: [-0.38, 0.62, -0.16], gR: [-1, 0.4, -0.5], pL: [0.16, 0.085, 0.14, 0.1, 0.4], pR: [-0.2, 0.13, -0.42, 0.55, -0.4] }),
  // passo di lato con il busto che ruota: il colpo passa davanti al petto
  scarto: g({ bac: [0.02, 0.76, -0.12], br: [-0.05, -0.95, 0.08], to: [-0.18, -0.35, 0.28], te: [0, 1.15, -0.1], mL: [0.28, 1.0, 0.2], aL: 1, mR: [-0.5, 1.12, -0.3], aR: 1, gR: [-0.6, 0.3, -0.9], pR: [-0.3, 0.09, -0.4, 0.1, -1.1] }),
  // ---- chi incassa
  colpito1: posa({ bac: [0, 0.82, -0.1], br: [-0.25, 0.2, 0], to: [-0.45, 0.45, 0.1], te: [-0.5, 0.6, 0.15], mL: [0.48, 1.12, 0.22], mR: [-0.46, 1.2, 0.3], aL: 1, aR: 1, gL: [0.6, -0.7, -0.6], gR: [-0.6, -0.7, -0.6], pL: [0.14, 0.1, 0.28, -0.25, 0.2], pR: [-0.16, 0.08, -0.26, 0.05, -0.5] }),
  piegato: posa({ bac: [0, 0.8, -0.24], br: [0.5, 0.1, 0], to: [0.75, 0.15, 0], te: [0.15, 0, 0.1], mL: [0.16, 0.95, 0.5], mR: [-0.2, 0.9, 0.46], aL: 1, aR: 1, pL: [0.13, 0.085, 0.02, 0.05, 0.2], pR: [-0.13, 0.12, -0.08, 0.35, -0.2] }),
  // volo all'indietro: corpo ad arco, braccia e gambe che seguono in ritardo
  volo: posa({ gira: [-1.3, 0, 0], bac: [0, 0.95, -0.1], br: [0.1, 0.1, 0], to: [0.42, 0.15, 0.05], te: [0.35, 0.1, 0], mL: [0.38, 1.42, 0.55], mR: [-0.36, 1.32, 0.6], aL: 1, aR: 1, gL: [1, -0.4, 0], gR: [-1, -0.4, 0], pL: [0.17, 0.42, 0.58, 0.2, 0.1], pR: [-0.13, 0.16, 0.3, 0.5, -0.1] }),
  terra: posa({ gira: [-1.42, 0, 0], bac: [0, 0.13, 0], br: [0, 0.12, 0], to: [0.1, 0.1, 0], te: [0.12, 0.5, 0], mL: [0.62, 0.95, -0.12], mR: [-0.55, 1.05, -0.12], aL: 1, aR: 1, pL: [0.18, 0.06, 0.2, 0.5, 0.4], pR: [-0.16, 0.0, 0.02, 0.6, -0.5], kL: [0.3, 0, 1], kR: [-0.3, 0, 1] }),
  scivola: g({ bac: [0, 0.52, -0.3], br: [0.15, -0.5, 0], to: [0.42, -0.2, 0], te: [-0.35, 0.65, 0], mL: [0.38, 0.12, 0.35], aL: 1, gL: [1, 0.3, -0.2], mR: [-0.5, 0.95, -0.25], aR: 1, pL: [0.2, 0.075, 0.4, 0, 0.3], pR: [-0.35, 0.09, -0.52, 0.15, -1.2] }),
  // ---- energia: raccolta al fianco, spinta a due palmi
  carica: g({ bac: [-0.02, 0.7, -0.1], br: [0.12, -1.0, 0], to: [0.12, -0.4, 0.08], te: [-0.12, 1.3, 0], mL: [-0.25, 0.98, 0.08], mR: [-0.36, 0.86, -0.12], aL: 1, aR: 1, wL: -0.5, wR: -0.5, gL: [0.6, -0.6, 0.6], gR: [-0.8, 0.5, -0.8], pL: [0.18, 0.075, 0.42, 0, 0.1], pR: [-0.28, 0.08, -0.42, 0.05, -1.0] }),
  caricaAlta: posa({ bac: [0, 0.8, 0], br: [-0.05, 0, 0], to: [-0.2, 0, 0], te: [-0.05, 0, 0], mL: [0.42, 0.98, 0.12], mR: [-0.42, 0.98, 0.12], gL: [1, 0.1, -0.7], gR: [-1, 0.1, -0.7], pL: [0.28, 0.075, 0.06, 0, 0.5], pR: [-0.28, 0.075, -0.04, 0, -0.5], kL: [0.6, 0, 1], kR: [-0.6, 0, 1] }),
  spinta: g({ bac: [0.03, 0.72, 0.16], br: [0.22, -0.1, 0], to: [0.2, 0.1, 0], te: [-0.35, 0, 0], mL: [0.08, 1.3, 0.76], mR: [-0.07, 1.24, 0.76], aL: 1, aR: 1, wL: -1.3, wR: -1.3, gL: [1, -0.5, 0], gR: [-1, -0.5, 0], pL: [0.16, 0.075, 0.44, 0, 0.1], pR: [-0.2, 0.12, -0.6, 0.45, -0.6] }),
  regge: g({ bac: [0, 0.64, -0.2], br: [0.18, -0.2, 0], to: [0.32, 0, 0], te: [-0.3, 0.2, 0], mL: [0.13, 1.28, 0.52], mR: [-0.13, 1.24, 0.52], aL: 1, aR: 1, wL: -1.3, wR: -1.3, gL: [1, -0.6, 0], gR: [-1, -0.6, 0], pL: [0.16, 0.075, 0.26, 0, 0.1], pR: [-0.22, 0.1, -0.62, 0.3, -0.7] }),
  // ---- aria
  salto: posa({ bac: [0, 0.95, 0], br: [0.1, 0.1, 0], to: [0.25, 0.15, 0], te: [-0.2, -0.1, 0], mL: [0.5, 1.25, -0.1], mR: [-0.5, 1.15, -0.05], aL: 1, aR: 1, gL: [0.4, 0.2, -1], gR: [-0.4, 0.2, -1], pL: [0.13, 0.55, 0.2, 0.5, 0], pR: [-0.13, 0.34, -0.28, 0.9, 0] }),
  raccolto: posa({ bac: [0, 0.95, 0], br: [0.3, 0, 0], to: [0.6, 0, 0], te: [0.35, 0, 0], mL: [0.2, 0.85, 0.38], mR: [-0.2, 0.85, 0.38], gL: [1, 0, 0], gR: [-1, 0, 0], pL: [0.1, 0.62, 0.2, 0.6, 0], pR: [-0.1, 0.6, 0.18, 0.6, 0] }),
  picchiata: posa({ gira: [0.55, 0, 0], bac: [0, 0.95, 0], br: [-0.05, 0.35, 0], to: [-0.05, 0.6, 0], te: [-0.5, -0.8, 0], mL: [0.42, 0.95, -0.25], mR: [-0.02, 1.55, 0.72], gR: [-1, 0, 0.2], gL: [0.8, 0.1, -1], pL: [0.12, 0.5, 0.18, 0.6, 0], pR: [-0.12, 0.2, -0.38, 1.1, 0] }),
  // ---- dopo
  ginocchio: posa({ bac: [0, 0.5, -0.05], br: [0.25, 0, 0], to: [0.5, 0, 0.06], te: [0.05, 0, 0], mL: [0.16, 0.6, 0.38], mR: [-0.26, 0.1, 0.2], aR: 1, gR: [-1, 0.2, -0.4], pL: [0.14, 0.075, 0.26, 0, 0.1], pR: [-0.13, 0.11, -0.42, 1.0, 0], kR: [-0.2, -1, 0.7] }),
  ansima: posa({ bac: [0, 0.82, -0.06], br: [0.28, 0.1, 0], to: [0.42, 0.05, 0], te: [-0.35, 0, 0], mL: [0.22, 0.62, 0.28], mR: [-0.32, 0.72, 0.12], pL: [0.18, 0.075, 0.18, 0, 0.3], pR: [-0.18, 0.075, -0.16, 0, -0.5] }),
  spalle: posa({ bac: [0, 0.915, 0], br: [0, 0.2, 0.03], to: [-0.02, 0.05, -0.03], te: [0.05, 0.55, 0], mL: [0.28, 0.8, 0.02], mR: [-0.27, 0.8, 0.05], pL: [0.16, 0.075, 0.08, 0, 0.45], pR: [-0.15, 0.075, -0.06, 0, -0.35] }),
};
/** Colpi: [secondi dal contatto, posa]. Contatto a 0. `arto` = osso che colpisce; `portata` = distanza fra i due al contatto; `quota` = altezza del contatto. */
export const COLPI = {
  pugno: { arto: 'puR', portata: 1.02, quota: 1.34, tempi: [[-0.42, 'guardia'], [-0.2, 'pugno0'], [-0.09, 'pugno0'], [0, 'pugno1'], [0.16, 'pugno1'], [0.46, 'guardia']] },
  gancio: { arto: 'puL', portata: 0.86, quota: 1.4, tempi: [[-0.42, 'guardia'], [-0.2, 'gancio0'], [-0.09, 'gancio0'], [0, 'gancio1'], [0.16, 'gancio1'], [0.46, 'guardia']] },
  montante: { arto: 'puR', portata: 0.66, quota: 1.5, tempi: [[-0.5, 'guardia'], [-0.24, 'montante0'], [-0.1, 'montante0'], [0, 'montante1'], [0.24, 'montante1'], [0.6, 'guardia']] },
  calcio: { arto: 'piR', portata: 1.0, quota: 1.42, tempi: [[-0.46, 'guardia'], [-0.2, 'calcio0'], [-0.09, 'calcio0'], [0, 'calcio1'], [0.2, 'calcio1'], [0.55, 'guardia']] },
  spazzata: { arto: 'piR', portata: 1.0, quota: 0.25, tempi: [[-0.46, 'guardia'], [-0.2, 'spazza0'], [-0.08, 'spazza0'], [0, 'spazza1'], [0.18, 'spazza1'], [0.55, 'guardia']] },
  picchiata: { arto: 'puR', portata: 0.95, quota: 1.35, vola: 2.1, tempi: [[-0.95, 'bassa'], [-0.72, 'salto'], [-0.3, 'salto'], [-0.18, 'picchiata'], [0, 'picchiata'], [0.14, 'pugno1'], [0.55, 'guardia']] },
};
export const REAZIONI = {
  colpo: { indietro: 0.5, tempi: [[-0.01, 'guardia'], [0.05, 'colpito1'], [0.24, 'colpito1'], [0.55, 'guardia']] },
  parata: { indietro: 0.28, tempi: [[-0.3, 'guardia'], [-0.09, 'parata'], [0.28, 'parata'], [0.55, 'guardia']] },
  parataAlta: { indietro: 0.22, tempi: [[-0.3, 'guardia'], [-0.09, 'parataAlta'], [0.28, 'parataAlta'], [0.55, 'guardia']] },
  sotto: { indietro: 0.1, tempi: [[-0.3, 'guardia'], [-0.07, 'sotto'], [0.24, 'sotto'], [0.58, 'guardia']] },
  schiva: { indietro: 0.22, tempi: [[-0.3, 'guardia'], [-0.05, 'scarto'], [0.24, 'scarto'], [0.56, 'guardia']] },
  piegato: { indietro: 0.6, tempi: [[-0.01, 'guardia'], [0.05, 'piegato'], [0.35, 'piegato'], [0.75, 'guardia']] },
  ko: { indietro: 4.2, su: 0.9, durata: 0.9, tempi: [[-0.01, 'guardia'], [0.05, 'piegato'], [0.2, 'volo'], [0.7, 'volo'], [0.92, 'terra'], [2, 'terra']] },
};
/** Posa in una tabella di tempi: verso il contatto accelera, dopo rientra morbida. */
export function daTempi(tempi, d) {
  if (d <= tempi[0][0]) return POSE[tempi[0][1]]; if (d >= tempi.at(-1)[0]) return POSE[tempi.at(-1)[1]];
  let i = 0; while (d > tempi[i + 1][0]) i++; const [a, p] = tempi[i], [b, q] = tempi[i + 1], k = clamp01((d - a) / (b - a)); return misto(POSE[p], POSE[q], b === 0 ? k * k : ease.inOutSine(k));
}
/** Respiro: nessuno resta immobile (i piedi non si muovono). */
export function respiro(p, t, k = 1) { const s = Math.sin(t * 3.4) * k; return { ...p, bac: [p.bac[0], p.bac[1] + 0.008 * s, p.bac[2]], to: [p.to[0] - 0.022 * s, p.to[1], p.to[2]], mL: [p.mL[0], p.mL[1] + 0.012 * s, p.mL[2]], mR: [p.mR[0], p.mR[1] + 0.012 * Math.sin(t * 3.4 + 0.5) * k, p.mR[2]] }; }
/** Corsa d'assalto: due pose opposte alternate, con un attimo di volo. */
export function corsa(f) { const k = f - Math.floor(f), a = k < 0.5 ? POSE.scattoA : specchio(POSE.scattoA), b = k < 0.5 ? specchio(POSE.scattoB) : POSE.scattoB, q = (k * 2) % 1; return misto(b, a, ease.inOutSine(q < 0.5 ? q * 2 : 2 - q * 2)); }
