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
    ['A cosa serve? Forse a tenere meglio, ma gli studi non sono tutti d\'accordo.', [m('serve', 'dito.forza', 'carica', 'intero')], ['A cosa serve?', '*Forse* a tenere meglio,', 'ma gli studi non sono', "tutti d'accordo."]],
    ['Uno studio ha misurato che basta meno forza sul bagnato.', [m('meno', 'dito.forza', 'scarica', 'intero', 'gira', { et: [['dito.forza', 'forza']] })], ['Uno studio ha misurato', 'che basta *meno forza*', 'sul bagnato.']]] },
  { causa: 'non entra acqua: sei tu che stringi i vasi', continua: false, stato: { dito: { pieghe: 1 } }, frasi: [
    ["Quindi non è l'acqua che ti gonfia le dita: sei tu che stringi.", [m('Quindi', 'dito.pelle', 'avvicina', 'macro', 'entra'), m('stringi', 'dito.pelle', 'spiana', 'macro', 'gira', { taglio: 'no' })], ["Quindi non è l'acqua", 'che ti gonfia le dita:', 'sei *tu* che *stringi*.']]] }] };
module.exports = S;
if (require.main === module) for (const [n, b] of Object.entries(S)) { const r = bozza(b, P.impronta()); for (const k of ['scena', 'tempi']) fs.writeFileSync(path.join(__dirname, `${n}.${k}.json`), JSON.stringify(r[k], null, 1) + '\n'); console.log(n, r.tempi.durata); }
