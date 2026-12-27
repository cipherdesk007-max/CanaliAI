// Un componente del laboratorio dentro la pagina 3D: node disegno.js fotogrammi.json uscita-cartella [tinta]   -> d1..d4.jpg e i conti
const P = require('./pagina.js'), C = require('./creati.js'), fs = require('fs'); P.schermo();
(async () => {
  const [, , F, D, tinta = 'arancio'] = process.argv, c = { nome: 'disegno', dice: 'un disegno fatto apposta', parole: ['disegno'], via: 'disegno', parti: [{ id: 'd1', dice: 'un grafico', parole: [] }], disegni: { d1: { genere: 'grafico', fotogrammi: JSON.parse(fs.readFileSync(F)) } } };
  const s = C.scena(c, [['d1', 'forma', 'medio', 'davanti'], ['d1', 'forma', 'medio', 'tre_quarti']], tinta), M = await P.apri({ ...P.leggi('dita'), w: 540, h: 960 }), a = Date.now(), e = await M.video('carica', s.scena, s.tempi);
  if (!e.ok) { console.log('NON PARTE', JSON.stringify(e.errori).slice(0, 900), M.log.slice(-2).join(' ')); process.exit(1); }
  const L = await M.video('linea'); fs.mkdirSync(D, { recursive: true }); for (const [i, [n, t]] of [[0, 0.3], [0, 1.0], [0, 2.4], [1, 2.4]].entries()) await M.foto(L.immagini[n].istante + t, `${D}/d${i + 1}.jpg`, { campioni: 4 });
  const k = await M.video('conti', null); for (const x of k.immagini.slice(0, 2)) console.log(x.ok ? 'ok' : 'NO', JSON.stringify(x).slice(0, 400)); console.log(((Date.now() - a) / 1000).toFixed(1) + ' s', M.log.slice(0, 2).join(" | ").slice(0, 1500)); await M.chiudi();
})().catch((e) => { console.error(String(e.stack || e).slice(0, 900)); process.exit(2); });
