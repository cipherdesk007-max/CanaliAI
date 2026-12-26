// Parole comuni a tutti i costruttori: piani, luci, tinte, eventi. Da qui (e dalle schede dei costruttori) nasce catalogo.json: nessuno lo scrive a mano.
export const PIANI = { intero: { copre: 0.25 }, medio: { copre: 0.25 }, macro: { copre: 0.4 }, sezione: { copre: 0.4 }, esploso: { copre: 0.25 }, panorama: { copre: 0.15 } };
const L = (...evoca) => ({ stato: 'pronto', evoca }), T = (hex, ...evoca) => ({ stato: 'pronto', hex, evoca });
export const LUCI = {
  studio_nero: L('meccanismo', 'materiale', 'forza'), studio_freddo: L('freddo', 'acqua', 'microscopio'), studio_caldo: L('corpo', 'calore', 'cucina'),
  luogo_tramonto: L('volo', 'quota', 'viaggio'), luogo_giorno: L('citta', 'natura'), luogo_notte: { stato: 'da_fare', evoca: ['cielo', 'luci', 'spazio'] },
};
export const TINTE = {
  arancio: T('#ff5a12', 'pressione', 'spinta', 'sforzo'), rosso: T('#e5322d', 'sangue', 'calore', 'pericolo'), giallo: T('#ffc21a', 'luce', 'elettricita', 'nervo'),
  verde: T('#35c46a', 'pianta', 'crescita'), ciano: T('#25c7e8', 'acqua', 'freddo', 'ghiaccio'), viola: T('#9a6bff', 'magnetismo', 'onda', 'chimica'),
};
const cam = (durata, prova, cambia_min = 0.02) => ({ tipo: 'camera', durata, prova, cambia_min, persiste: true, suono: null }), st = (durata, prova, persiste, suono = null, altro = {}) => ({ tipo: 'stato', durata, prova, cambia_min: 0.02, persiste, suono, ...altro });
// persiste: false = vale solo nel suo piano. Cosi' "accende", "carica", "apre" non sporcano le immagini dopo.
export const EVENTI = {
  avvicina: cam([0.4, 0.7, 1.5], 'distanza_cala'), allontana: cam([0.6, 1, 2], 'distanza_cresce'), sorvola: cam([0.6, 1, 2.5], 'camera_si_sposta'), zoom_scala: cam([0.6, 1.4, 3], 'soggetto_cambia', 0.2),
  apre: st([0.8, 1.5, 2.5], 'stato_cambia', false, 'stacco', { parole: ['apr', 'apert'], premette: { aperto: 0 } }), chiude: st([0.6, 1.1, 2], 'stato_cambia', false, 'stacco', { premette: { aperto: 1 } }), seziona: st([0.5, 0.9, 1.8], 'stato_cambia', true),
  attraversa: st([0.7, 1, 2.5], 'stato_cambia', false, 'soffio', { parole: ['attravers', 'passa', 'lascia'], premette: { aria_intercapedine: 0 } }), scorre: st([0.8, 1.5, 3], 'movimento', false, null, { parole: ['scorr', 'fluisc', 'circol', 'traspor', 'linfa'] }),
  riempie: st([0.6, 1.2, 2.5], 'livello_sale', true, 'soffio', { parole: ['riemp', 'compa', 'accumul', 'produc'] }), svuota: st([0.6, 1.2, 2.5], 'livello_scende', true, 'soffio', { parole: ['svuot', 'degrad', 'scompa', 'spari', 'diminui', 'interromp', 'cala', 'riduc', 'perd'] }), conta: st([0.6, 1.25, 2.5], 'numero_cresce', false),
  confronta: st([0.4, 0.6, 1.5], 'stato_cambia', false), trasforma: st([0.8, 1.5, 3], 'stato_cambia', true, null, { cambia_min: 0.05 }), accende: st([0.3, 0.6, 1.2], 'stato_cambia', false),
  spinge: st([0.4, 0.6, 1.2], 'stato_cambia', false, 'spinta', { parole: ['sping', 'spint', 'preme', 'pression'] }), carica: st([0.4, 0.8, 1.5], 'livello_sale', false, 'spinta', { parole: ['regge', 'reggono', 'sopport', 'sforz'] }), scarica: st([0.4, 0.7, 1.5], 'livello_scende', false, null, { premette: { sforzo: 1 } }),
  graffia: st([0.8, 1.4, 2.5], 'stato_cambia', true, 'graffio', { parole: ['graffi'], cambia_min: 0.003 }), incrina: st([0.3, 0.55, 1], 'stato_cambia', true, 'crepa', { parole: ['crep', 'incrin'] }), cede: st([0.5, 0.95, 2], 'stato_cambia', true, 'scoppio', { parole: ['cede', 'cedon', 'romp', 'rott'] }),
  asciuga: st([1, 2.6, 3.5], 'livello_scende', true, null, { parole: ['asciug'], premette: { appannamento: 1 } }), immerge: st([0.7, 1.2, 2.5], 'stato_cambia', true, 'acqua', { parole: ['immer', 'bagn', 'affond'], premette: { immerso: 0 } }),
  colpisce: st([1.2, 1.9, 3], 'stato_cambia', true, 'scoppio', { parole: ['colpi', 'impatt', 'meteor', 'asteroid', 'bombard', 'precipit', 'scava', 'urt', 'collision'], premette: { colpo: 0 }, cambia_min: 0.012 }), rimbalza: st([1.2, 2, 3.2], 'stato_cambia', true, null, { parole: ['rimbalz', 'riflett', 'rifless', 'diffond', 'diffus', 'restitui', 'rimand', 'sparpagli', 'deviat', 'rifra', 'rifratt'], premette: { raggi: 0 }, cambia_min: 0.012 }),
  cade: st([1, 1.8, 3], 'stato_cambia', false, null, { parole: ['cad', 'stacc', 'distacc'] }),
  increspa: st([0.8, 1.6, 3], 'livello_sale', true, null, { parole: ['ond', 'agita', 'increspa'] }), spiana: st([0.6, 1.2, 2.5], 'livello_scende', true), batte: st([0.6, 1.4, 2.6], 'livello_sale', true, 'colpo', { parole: ['batt', 'puls'] }), stringe: st([0.6, 1.3, 2.5], 'livello_sale', true, null, { parole: ['string', 'restring'] }),
};
/** Aiuti per scrivere le schede senza ripetere. */
export const CAMERA = { avvicina: {}, allontana: {}, sorvola: {} };
export const num = (min, max, predefinito, unita = '') => ({ tipo: 'numero', min, max, predefinito, unita }), scelta = (valori, predefinito = valori[0]) => ({ tipo: 'scelta', valori, predefinito }), parte = (dice, eventi = {}) => ({ dice, eventi: { ...CAMERA, ...eventi } });
/** Fa vedere qualcosa che succede? Non basta la camera che si muove o una parte che si illumina. */
export const spiega = (parti) => Object.values(parti).some((p) => Object.keys(p.eventi).some((e) => EVENTI[e]?.tipo === 'stato' && e !== 'accende'));
export const STUDI = ['studio_nero', 'studio_freddo', 'studio_caldo'];
export const scheda = (o) => ({ stato: 'pronto', unita: '', scala_vera: false, tinta_su: '', parametri: {}, modelli: {}, parti: {}, stati: {}, piani: ['intero', 'medio', 'macro', 'sezione'], ambienti: { vuoto: STUDI }, ancore: Object.keys(o.parti || {}), misure: {}, esagera: {}, non_sa: [], ...o, scheda_visiva: { semplificato: [], fonti: [], controllata: null, ...(o.scheda_visiva || {}) } });
