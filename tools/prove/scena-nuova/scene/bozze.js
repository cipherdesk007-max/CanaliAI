// Copioni corti scritti a mano (da progetto/copioni.json) -> scena.json + tempi.json stimati. node bozze.js   Nessun codice di disegno: solo parole, parti ed eventi del catalogo.
const { bozza } = require('../bozza.js'), P = require('../pagina.js'), fs = require('fs'), path = require('path');
const V = { amb: 'vuoto' }, m = (su, parte, ev, piano, mossa = 'entra', o = {}) => ({ su, parte, ev, piano, mossa, ...V, ...o });
const S = {};
S.dita = { id: 'dita-001', seme: 11, domanda: 'Perché le dita si raggrinziscono in acqua?', risposta: 'I nervi stringono i vasi e la polpa cala', struttura: 'credenza_ribaltata', tinta: 'giallo', luce: 'studio_nero', soggetti: { dito: { costruttore: 'superficie_che_si_increspa', parametri: {} }, due: { costruttore: 'superficie_che_si_increspa', parametri: { coppia: true } } }, atti: [
  { causa: "in acqua la polpa cala e la pelle si piega, non si gonfia", frasi: [
    ['In acqua, le tue dita non si gonfiano: si restringono.', [m('In', 'dito.acqua', 'immerge', 'intero'), m('restringono', 'dito.pelle', 'increspa', 'macro')], ['In acqua, le tue dita', 'non si gonfiano:', 'si *restringono*.']],
    ['Sembra pelle che si inzuppa, come una spugna.', [m('pelle', 'dito.acqua', 'spinge', 'sezione', 'gira')], ['Sembra pelle', 'che si *inzuppa*,', 'come una spugna.']]] },
  { causa: 'il comando arriva dal nervo', continua: false, stato: { dito: { trasparente: 1 } }, frasi: [
    ['Ma se il nervo del dito è tagliato, le pieghe non arrivano.', [m('nervo', 'dito.nervo', 'accende', 'medio', 'entra', { et: [['dito.nervo', 'nervo']] }), m('tagliato', 'dito.nervo', 'cede', 'macro', 'entra', { taglio: 'no' }), m('pieghe', 'due.pelle', 'increspa', 'intero')], ['Ma se il *nervo* del dito', 'è *tagliato*,', 'le pieghe *non arrivano*.']]] },
  { causa: 'i nervi fanno stringere i vasi', continua: false, stato: { dito: { trasparente: 1 } }, frasi: [
    ['Il comando parte dai nervi: i vasi sanguigni si stringono.', [m('comando', 'dito.nervo', 'batte', 'medio', 'gira'), m('vasi', 'dito.vasi', 'stringe', 'sezione', 'entra', { nasc: ['dito.nervo'], et: [['dito.vasi', 'vasi']] })], ['Il comando parte', 'dai *nervi*:', 'i vasi sanguigni', 'si *stringono*.']],
    ['La polpa perde volume, la pelle sopra no, e si piega.', [m('polpa', 'dito.polpa', 'svuota', 'sezione', 'entra', { nasc: ['dito.nervo'], et: [['dito.polpa', 'polpa']] }), m('pelle', 'dito.pelle', 'increspa', 'sezione', 'gira', { nasc: ['dito.nervo'], et: [['dito.pelle', 'pelle']] })], ['La *polpa*', 'perde volume,', 'la *pelle* sopra no,', 'e si piega.']]] },
  { causa: 'forse le pieghe aiutano a tenere le cose bagnate', continua: false, stato: { dito: { pieghe: 1, polpa: 0.2 } }, frasi: [
    ['A cosa serve? Forse a tenere meglio, ma gli studi non sono tutti d\'accordo.', [m('serve', 'dito.forza', 'carica', 'intero'), m('tenere', 'dito.pelle', 'avvicina', 'macro', 'gira'), m('accordo', 'due.pelle', 'increspa', 'intero')], ['A cosa serve?', '*Forse* a tenere meglio,', 'ma gli studi non sono', "tutti d'accordo."]],
    ['Uno studio ha misurato che basta meno forza sul bagnato.', [m('meno', 'dito.forza', 'scarica', 'intero', 'gira', { et: [['dito.forza', 'forza']] })], ['Uno studio ha misurato', 'che basta *meno forza*', 'sul bagnato.']]] },
  { causa: 'non entra acqua: sei tu che stringi i vasi', continua: false, stato: { dito: { pieghe: 1 } }, frasi: [
    ["Quindi non è l'acqua che ti gonfia le dita: sei tu che stringi.", [m('Quindi', 'dito.pelle', 'avvicina', 'macro', 'entra'), m('stringi', 'dito.pelle', 'spiana', 'macro', 'gira', { taglio: 'no' })], ["Quindi non è l'acqua", 'che ti gonfia le dita:', 'sei *tu* che *stringi*.']]] }] };

// Fonti (progetto/copioni.json). dita: F1 F4 F8 mus.10323; F3 scielo anp hdzv9mY7G9wPkyCvCHwcv9q; F5 PMC3639753; F6 24416318 e PMC3885627 (in disaccordo); F7 PMC8294484.
// rialto: F1 F4 F8 F9 F10 S1296207418303868; F2 visit.venice.it how-was-venice-built; F3 F5 visit.venice.it rialto-bridge; F7 factsmate venice-built-on-millions-of-wooden-piles.
const L = (su, parte, ev, piano, mossa = 'entra', o = {}) => ({ su, parte, ev, piano, mossa, amb: 'luogo', ...o });
S.rialto = { id: 'rialto-001', seme: 5, domanda: 'Su cosa poggia davvero il ponte di Rialto?', risposta: 'Su migliaia di pali di legno nel fango', struttura: 'viaggio', tinta: 'arancio', luce: 'luogo_giorno', soggetti: { ponte: { costruttore: 'terreno_a_strati_con_pali', parametri: { modello: 'ponte_di_rialto' } }, tronco: { costruttore: 'legno', parametri: { specie: 'ontano' } }, coppia: { costruttore: 'legno', parametri: { specie: 'ontano', altra: 'larice' } } }, atti: [
  { causa: 'il ponte di pietra poggia su pali di legno', frasi: [
    ['Questo ponte di pietra poggia sul legno.', [L('Questo', 'ponte.opera', 'avvicina', 'panorama'), L('poggia', 'ponte.pali', 'accende', 'intero')], ['Questo ponte di pietra', 'poggia sul *legno*.']],
    ["Sotto Venezia c'è acqua, e poi fango molle.", [L('Sotto', 'ponte.acqua', 'accende', 'sezione', 'entra', { et: [['ponte.acqua', 'acqua']] }), L('fango', 'ponte.blocco', 'immerge', 'sezione', 'entra', { et: [['ponte.fango', 'fango']] })], ["Sotto Venezia c'è *acqua*,", 'e poi *fango* molle.']]] },
  { causa: 'nel fango la pietra affonda, i pali invece arrivano a uno strato compatto', continua: false, stato: { ponte: { quanti: 0.25 } }, frasi: [
    ['Così, prima della pietra, piantarono migliaia di pali.', [L('Così', 'ponte.palo', 'batte', 'medio'), L('migliaia', 'ponte.pali', 'riempie', 'intero', 'gira', { arg: { livello: 1 }, nasc: ['ponte.opera', 'ponte.acqua', 'ponte.fango'] })], ['Così,', 'prima della pietra,', 'piantarono', '*migliaia di pali*.']],
    ['Soprattutto tronchi di ontano, e qualcuno di larice.', [m('Soprattutto', 'coppia.anelli', 'accende', 'macro', 'gira')], ['Soprattutto tronchi', 'di *ontano*, e qualcuno', 'di *larice*.']],
    ["Attraversano il fango e puntano all'argilla più compatta.", [L('Attraversano', 'ponte.pali', 'attraversa', 'sezione', 'entra', { et: [['ponte.argilla', 'argilla']] })], ['Attraversano il fango', "e puntano all'*argilla*", 'più compatta.']]] },
  { causa: 'i funghi marciscono il legno solo se hanno ossigeno', continua: false, frasi: [
    ['Ma il legno bagnato non marcisce?', [m('legno', 'tronco.funghi', 'riempie', 'medio', 'entra', { arg: { livello: 1 } })], ['Ma il legno bagnato', 'non *marcisce*?']],
    ["Ai funghi serve ossigeno, e lì sotto quasi non ce n'è.", [m('ossigeno', 'tronco.ossigeno', 'scorre', 'intero', 'entra', { et: [['tronco.ossigeno', 'ossigeno']] }), m('sotto', 'tronco.fango', 'riempie', 'intero', 'gira', { arg: { livello: 0.8 } })], ['Ai funghi serve *ossigeno*,', 'e lì sotto', "quasi non ce n'è."]]] },
  { causa: 'chi ha controllato i pali li ha trovati quasi tutti sani', continua: false, frasi: [
    ['I ricercatori hanno esaminato quei pali: in generale stanno bene.', [m('esaminato', 'tronco.prelievo', 'apre', 'medio'), m('generale', 'tronco.fibre', 'accende', 'macro')], ['I ricercatori', 'hanno esaminato quei pali:', 'in generale', 'stanno *bene*.']],
    ['Un campione di ontano, però, era pieno di batteri.', [m('pieno', 'tronco.batteri', 'riempie', 'macro', 'entra', { arg: { livello: 1 }, et: [['tronco.batteri', 'batteri']] })], ['Un campione di ontano,', 'però,', 'era pieno di *batteri*.']]] },
  { causa: 'sopra si vede la pietra, sotto regge il legno', continua: false, frasi: [
    ['Tu fotografi la pietra del ponte: il lavoro lo fa il legno.', [L('fotografi', 'ponte.opera', 'allontana', 'panorama', 'esce'), L('lavoro', 'ponte.pali', 'accende', 'sezione', 'esce')], ['Tu fotografi la pietra', 'del ponte:', 'il lavoro', 'lo fa il *legno*.']]] }] };
module.exports = S;
if (require.main === module) for (const [n, b] of Object.entries(S)) { const r = bozza(b, P.impronta()); for (const k of ['scena', 'tempi']) fs.writeFileSync(path.join(__dirname, `${n}.${k}.json`), JSON.stringify(r[k], null, 1) + '\n'); console.log(n, r.tempi.durata); }
