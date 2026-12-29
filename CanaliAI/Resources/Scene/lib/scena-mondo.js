// I colori di un video: uno per atto, scelti dal seme. Servono alla parola forte dei sottotitoli e alla stanza dei progetti che non hanno `posti`. Il posto vero sta in scena-posti.js.
// a = scuro, b = pieno, f = chiaro, s = la parola forte dei sottotitoli.
export const MONDI = {
  viola: { a: '#23106b', b: '#7a3df0', f: '#8d55ff', s: '#ffd21f' }, blu: { a: '#06226e', b: '#1f74f2', f: '#3d8dff', s: '#ffd21f' }, corallo: { a: '#7d1430', b: '#f2503f', f: '#ff6d58', s: '#ffe45c' },
  verde: { a: '#02453f', b: '#0fa37d', f: '#22bd94', s: '#ffe45c' }, magenta: { a: '#560b58', b: '#d930a0', f: '#ee4cb8', s: '#ffe45c' }, ambra: { a: '#7a2c05', b: '#e87f12', f: '#f79a34', s: '#fff27a' }, petrolio: { a: '#04304a', b: '#0b8fae', f: '#21abc9', s: '#ffd21f' },
};
/** Il soggetto acceso ha la tinta del video: il fondo sta sempre dall'altra parte dei colori. */
const PER_TINTA = { arancio: ['blu', 'viola', 'petrolio', 'verde'], rosso: ['petrolio', 'blu', 'viola', 'verde'], giallo: ['viola', 'blu', 'magenta', 'petrolio'], verde: ['viola', 'blu', 'magenta', 'corallo'], ciano: ['magenta', 'viola', 'corallo', 'ambra'], viola: ['verde', 'ambra', 'petrolio', 'corallo'] };
export function mondoDi(tinta, seme, atto) { const L = PER_TINTA[tinta] || PER_TINTA.arancio, i = (seme >>> 3) % L.length; return MONDI[L[(i + atto) % L.length]]; }

