// L'unico elenco dei costruttori. build-scene.sh lo legge con Node e scrive catalogo.json; la pagina usa le stesse schede.
import { datiParole } from './cs-parole.js';
import { PIANI, LUCI, TINTE, EVENTI, spiega } from './catalogo-base.js';
import { lastre, aereo } from './cs-lastre.js';
import { scienza } from './cs-scienza.js';
import { superficie_che_si_increspa } from './cs-dito.js';
import { voceCreata } from './cs-creato.js';
import { terreno_a_strati_con_pali, legno } from './cs-terreno.js';

export const VOCI = { lastre, aereo, superficie_che_si_increspa, terreno_a_strati_con_pali, legno, ...scienza };
/** Contenuto senza impronta: l'impronta la calcola e la mette dentro build-scene.sh. */
export const contenuto = () => ({ versione: 1, piani: PIANI, luci: LUCI, tinte: TINTE, eventi: EVENTI, costruttori: Object.fromEntries(Object.entries(VOCI).map(([k, v]) => [k, { ...v.scheda, spiega: spiega(v.scheda.parti) }])), oggetti: datiParole() });
let C = null;
export const catalogo = () => C || (C = JSON.parse(JSON.stringify({ impronta: typeof __IMPRONTA__ === 'undefined' ? '0000000000000000' : __IMPRONTA__, ...contenuto() }))); // eslint-disable-line no-undef
/** Il catalogo piu' i soggetti creati apposta per una scena. Senza creati e' proprio quello di sempre. */
export function conCreati(cr) {
  const cat = catalogo(); if (!cr || !Object.keys(cr).length) return { cat, VOCI }; const V2 = { ...VOCI }, C2 = { ...cat.costruttori };
  for (const [n, c] of Object.entries(cr)) { V2[n] = voceCreata(c); C2[n] = JSON.parse(JSON.stringify({ ...V2[n].scheda, spiega: true })); } return { cat: { ...cat, costruttori: C2 }, VOCI: V2 };
}
/** Errori di scollegamento fra scheda e codice: [] = tutto a posto. */
export function scollegati() {
  const E = []; for (const [n, v] of Object.entries(VOCI)) {
    const D = new Set(); for (const [p, q] of Object.entries(v.scheda.parti)) for (const e of Object.keys(q.eventi)) { if (!EVENTI[e]) E.push(`${n}.${p}: evento ${e} assente dalla tabella`); else if (EVENTI[e].tipo === 'stato') { D.add(e); if (!v.eventi[e]) E.push(`${n}.${p}: ${e} dichiarato ma senza codice`); } }
    for (const e of Object.keys(v.eventi)) if (!D.has(e)) E.push(`${n}: ${e} ha codice ma nessuna parte lo dichiara`);
    for (const a of v.scheda.ancore) if (!v.scheda.parti[a]) E.push(`${n}: ancora ${a} non e' una parte`); for (const m of Object.keys(v.scheda.misure)) if (!v.scheda.scala_vera) E.push(`${n}: misura ${m} con scala_vera falsa`); if (typeof v.crea !== 'function') E.push(`${n}: manca crea`);
    for (const a in v.scheda.ambienti) for (const l of v.scheda.ambienti[a]) if (!LUCI[l]) E.push(`${n}: luce ${l} ignota`);
  } return E;
}
