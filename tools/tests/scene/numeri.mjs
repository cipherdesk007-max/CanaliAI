// Prove dei numeri mostrati in grande e degli oggetti scelti dalle frasi: bash tools/tests/scene/run.sh
import { dataFromText, cleanData, numberHTML, clip } from '../../../CanaliAI/Resources/Scene/lib/visuals.js';
import { findObject, scoreObjects, NAMED } from '../../../CanaliAI/Resources/Scene/lib/objects.js';
let err = 0, n = 0;
const check = (what, got, want) => { n++; if (got !== want) { err++; console.log('KO', what, '->', got, '| atteso', want); } };
const show = (t) => { const d = cleanData(dataFromText(t)); return d ? (d.type === 'percent' ? d.value + '%' : numberHTML(d, (x) => x).replace(/<\/?[a-z]>/g, ' ').replace(/ +/g, ' ').trim()) : null; };
for (const [t, w] of [
  ['Sono circa 3.5 milioni di anni', '3,5 milioni di anni'], ['Sono circa 3,5 milioni di anni', '3,5 milioni di anni'], ['Costa 2.5 miliardi di euro', '2,5 miliardi di euro'],
  ['La temperatura scende a -60 gradi', '-60 gradi'], ['La temperatura scende a −60 gradi', '-60 gradi'], ['Si arriva a meno 60 gradi', '-60 gradi'], ['Ci sono 60 gradi sotto zero', '-60 gradi'],
  ['Dura meno di 60 secondi', '60 secondi'], ['Sono 1 500 chilometri', '1.500 chilometri'], ['Sono 1\u202f500 chilometri', '1.500 chilometri'], ['Sono 1.500 chilometri', '1.500 chilometri'], ['Sono 1500 chilometri', '1.500 chilometri'],
  ['Fa tra 10-60 gradi', null], ['Vale 1.250.000 euro', '1,25 milioni di euro'], ['Ha 86.000.000.000 di neuroni', '86 miliardi'], ['Sono 1.234.567 abitanti', '1.234.567 abitanti'], ['Dista 384.400 chilometri', '384.400 chilometri'],
  ['Pesa 1.500,5 chili', '1.500,5 chili'], ['Il 12.5% dorme', '12.5%'], ['Il 12,5 per cento dorme', '12.5%'], ['Un calo del -20%', null], ['Cresce del 150%', null], ['Nel 1969 siamo andati sulla Luna.', '1969'], ['Il 12.5.2024 pioveva', null], ['Il codice 3.1969', null],
  ['Nel 1969 500 milioni di persone guardavano', '500 milioni di persone'], ['Circa 35 grammi di sale.', '35 grammi di sale'], ['Vale 1,250,000 euro', null], ['Nessun numero qui', null], ['Sono 1.000.000 di stelle', '1 milione'],
]) check(t, show(t), w);
check('valore testo 3.5', cleanData({ type: 'number', value: '3.5' }).value, 3.5); check('valore testo 1.250', cleanData({ type: 'number', value: '1.250' }).value, 1250);
check('valore rotto', cleanData({ type: 'number', value: '12 cose' }), null);
check('parole intere', clip('Europa occidentale e altri paesi vicini', 26), 'Europa occidentale e altri'); check('parola lunga', clip('Straordinariamenteincomprensibile', 14), 'Straordinaria…');
const obj = (a, b) => { const s = scoreObjects(a, b).filter(([, q]) => q >= NAMED); return s.length ? s[0][0] : null; };
for (const [a, b, w] of [
  ['Un viaggio lungo secoli', "La nave attraversa l'oceano in silenzio", 'ship'], ['Il freddo polare', 'La temperatura scende a -40 gradi', 'thermometer'], ['', 'Le api comunicano danzando', 'bee'], ['', "I dinosauri sparirono per un asteroide", 'skull'],
  ['', 'Un asteroide passa vicino', 'asteroid'], ['', 'Il freddo conserva il cibo', 'snowflake'], ['', 'Funziona anche per te, ora più che mai', null], ['', 'Le proteine sono fatte così', null], ['', 'La metà di loro è più forte', null],
  ['', "L'aereo parte", 'plane'], ['Iscriviti', 'Iscriviti per altri video.', 'camera'], ['', 'Il cuore batte forte', 'heart'], ['', "I fiumi sembrano dolci", 'drop'],
]) check(`${a} / ${b}`, obj(a, b), w);
check('argomento', findObject("Perché il mare è salato")[0], 'drop');
console.log(`numeri e oggetti: ${n} prove, errori: ${err}`); process.exit(err ? 1 : 0);
