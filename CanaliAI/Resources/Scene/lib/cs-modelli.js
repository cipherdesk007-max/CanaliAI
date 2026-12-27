// I modelli 3D liberi negli schemi: arrivano gia' ridotti a sola forma da Modello3D.swift (punti, triangoli, una delle nostre materie). Qui si ricontrolla ogni numero e si disegna; nessun file, immagine o indirizzo.
import { THREE } from './scienza-mat.js';
import { toCreasedNormals } from 'three/addons/utils/BufferGeometryUtils.js';
export const MATERIE_MODELLO = { grigio: 'c', scuro: 's', metallo: 'm', bianco: 'b', nero: 'd', colore: 'v' };
export const TETTI_MODELLO = { triangoli: 12000, punti: 12000, gruppi: 6 };
const LICENZE = ['CC0', 'CC BY 4.0'];
const apri = (s) => { if (typeof s !== 'string' || s.length > 1e5 || !/^[A-Za-z0-9+/]+=*$/.test(s)) return null; try { const b = atob(s), u = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) u[i] = b.charCodeAt(i); return u.length % 6 ? null : new DataView(u.buffer); } catch { return null; } };
/** [] = si puo' disegnare. Non si ferma mai con un errore. */
export function guastiModello(m) {
  const P = apri(m?.punti), F = apri(m?.facce), T = TETTI_MODELLO; if (!P || !F) return ['modello illeggibile'];
  const n = P.byteLength / 6, t = F.byteLength / 6; if (n < 4 || n > T.punti || t < 4 || t > T.triangoli) return ['modello: numero di punti o triangoli'];
  const G = m.gruppi; if (!Array.isArray(G) || !G.length || G.length > T.gruppi || !G.every((g) => g && Object.hasOwn(MATERIE_MODELLO, g.materia) && Number.isInteger(g.triangoli) && g.triangoli > 0) || G.reduce((s, g) => s + g.triangoli, 0) !== t) return ['modello: gruppi'];
  for (let i = 0; i < t * 3; i++) if (F.getUint16(i * 2, true) >= n) return ['modello: triangolo senza punto'];
  const c = m.credito; return c && typeof c.autore === 'string' && c.autore && LICENZE.includes(c.licenza) && String(c.pagina).startsWith('https://') ? [] : ['modello senza provenienza'];
}
/** Nello stesso formato degli oggetti pronti: (B) => pezzi. Gli spigoli vivi restano vivi, le curve lisce. */
export const daModello = (m) => (B) => {
  const P = apri(m.punti), F = apri(m.facce); let k = 0;
  for (const { materia, triangoli } of m.gruppi) {
    const a = new Float32Array(triangoli * 9); for (let i = 0; i < triangoli * 3; i++, k++) { const v = F.getUint16(k * 2, true) * 6; for (let j = 0; j < 3; j++) a[i * 3 + j] = P.getInt16(v + j * 2, true) / 32767 * 1.12; }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(a, 3)); B.p(MATERIE_MODELLO[materia], toCreasedNormals(g, 0.7));
  }
  return { gira: [-0.42, 0.14], lati: 2, /* tutto di un colore pieno perderebbe i particolari */ tinta: 0.6 };
};
