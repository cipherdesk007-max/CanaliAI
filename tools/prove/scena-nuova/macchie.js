// Gli oggetti a macchie (cs-macchie.js) disegnati dalla pagina vera. node macchie.js guarda uscita file.splat ..  -> un foglio con 8 lati e 4 punti di vista per file | node macchie.js scena uscita [file.splat] -> fotogrammi 1080x1920 con sottotitoli | node macchie.js tempi - -> quanto costa un fotogramma
// node macchie.js prova -> le prove (lettura, dati rotti, stesso fotogramma sempre uguale, chi sta davanti, parti, eventi, memoria, tempi)
const P = require('./pagina.js'), C = require('./creati.js'), O = require('./oggetti-macchie.js'), { bozza } = require('./bozza.js'), fs = require('fs'), path = require('path');
const leggi = (f) => (O.oggetti.includes(f) ? O.splat(f) : fs.readFileSync(f)), nomeDi = (f) => path.basename(f).replace(/\.splat$/, '').replace(/[^a-z0-9]/gi, ' ');
const apri = async (c, E, o = {}) => { const z = C.scena(c, E, o.tinta || 'arancio', 'macchie'); if (o.testo) z.scena.domanda = o.testo; const M = await P.apri({ ...z, w: 360, h: 640, ...o }), e = await M.video('esito'); if (!e.ok) { console.log(JSON.stringify(e).slice(0, 900), M.log.slice(0, 3)); process.exit(1); } return { M, L: await M.video('linea') }; };
exports.guarda = async (D, file) => {
  const c = O.creato(nomeDi(file), leggi(file)), { M, L } = await apri(c, [['insieme', 'orbita', 'intero', 'davanti', 'ferma'], ['insieme', 'avvicina', 'intero', 'davanti', 'ferma'], ['insieme', 'avvicina', 'intero', 'dietro', 'ferma'], ['insieme', 'avvicina', 'intero', 'alto', 'ferma'], ['insieme', 'avvicina', 'medio', 'basso', 'ferma']], { w: 384, h: 683 }), F = [], I = L.immagini;
  for (let i = 0; i < 8; i++) { const f = `${D}/m${i}.jpg`; const r = await M.foto(I[0].da + 0.02 + (I[0].fine - I[0].da) * (0.02 + 0.96 * i / 7), f, { campioni: 8, testo: false }); F.push(f); if (!i) console.log(nomeDi(file), r.ms, 'ms'); }
  for (let i = 1; i < 5; i++) { const f = `${D}/m${7 + i}.jpg`; await M.foto(I[i].istante, f, { campioni: 8, testo: false }); F.push(f); } if (M.log.length) console.log(M.log.slice(0, 4).join('\n').slice(0, 2500)); await M.chiudi(); return F;
};
/** Il motore di prova con le sue parti: una indicata sul disegno (4 numeri), due con la scatola nell'oggetto (6). */
exports.motore = (file = O.splat('motore'), altro = {}) => O.creato('motore', file, { zone: { targa: [0.34, 0.15, 0.57, 0.26], ventola: [0.72, 0.18, 0.2, 1, 0.55, 0.8], tappo: [0.4, 0.9, 0.35, 0.6, 1, 0.65] }, ...altro }, [['targa', 'targa'], ['ventola', 'ventola'], ['tappo', 'tappo rosso']]);
/** Una scena vera, come la scriverebbe l'app: piani, camera, etichette, sottotitoli, eventi. */
exports.scena = (c = exports.motore()) => {
  const b = bozza({ id: 'macchie', tinta: 'arancio', luce: 'studio_nero', domanda: 'Come lavora un motore?', risposta: 'Aria, scintilla e rotazione', struttura: 'smontaggio', soggetti: { s: { costruttore: 'creato_motore', parametri: {} } }, atti: [
    { continua: false, frasi: [['Questo motore nasce pezzo per pezzo davanti ai tuoi occhi.', [{ su: 'nasce', parte: 's.insieme', ev: 'forma', piano: 'intero' }], ['Questo motore *nasce*', 'pezzo per pezzo', 'davanti ai tuoi occhi.']]] },
    { continua: false, frasi: [['La ventola soffia aria fresca sui cilindri caldi.', [{ su: 'ventola', parte: 's.ventola', ev: 'accende', piano: 'medio', et: [['s.ventola', 'ventola']] }], ['La *ventola* soffia', 'aria fresca', 'sui cilindri caldi.']], ['Poi libera il calore da dietro.', [{ su: 'libera', parte: 's.ventola', ev: 'libera', piano: 'medio', lato: 'fianco' }]]] },
    { continua: false, frasi: [['Il tappo rosso chiude il serbatoio.', [{ su: 'tappo', parte: 's.tappo', ev: 'gonfia', piano: 'macro', lato: 'alto', et: [['s.tappo', 'tappo']] }]], ['Quando gira tutto il motore si scalda.', [{ su: 'gira', parte: 's.insieme', ev: 'orbita', piano: 'intero' }, { su: 'scalda', parte: 's.insieme', ev: 'scalda', piano: 'intero', lato: 'dietro' }]]] },
    { continua: false, frasi: [['Alla fine la targa dice chi lo ha costruito.', [{ su: 'targa', parte: 's.targa', ev: 'accende', piano: 'medio', lato: 'davanti', et: [['s.targa', 'targa']] }]]] },
    { continua: false, frasi: [['E poi svanisce nel nulla, come niente fosse.', [{ su: 'svanisce', parte: 's.insieme', ev: 'evapora', piano: 'intero' }]]] }] }, P.impronta()); b.scena.creati = { creato_motore: c }; return b;
};
if (require.main === module) { P.schermo(); (async () => {
  const [q, D, ...f] = process.argv.slice(2); if (q !== 'prova' && q !== 'tempi') fs.mkdirSync(D, { recursive: true });
  if (q === 'scena') {
    const M = await P.apri({ ...exports.scena(f[0] ? exports.motore(leggi(f[0])) : undefined), w: 540, h: 960, dpr: 2 }), e = await M.video('esito'); if (!e.ok) { console.log(JSON.stringify(e).slice(0, 1500)); process.exit(1); } const L = await M.video('linea'), T = L.immagini.flatMap((I) => [I.da + 0.35 * (I.fine - I.da), I.istante]), F = []; for (const [i, t] of T.entries()) { const a = Date.now(), x = `${D}/s${String(i).padStart(2, '0')}.jpg`; await M.foto(t, x, { campioni: 8 }); F.push(x); console.log(L.immagini[i >> 1].id, t.toFixed(2), Date.now() - a, 'ms'); }
    require('child_process').execFileSync('python3', [__dirname + '/foglio.py', `${D}/scena.jpg`, '6', '300', ...F]); const k = await M.video('conti', null); for (const x of k.immagini) console.log(x.ok ? 'ok' : 'NO', JSON.stringify(x)); console.log(JSON.stringify(k.avvisi), JSON.stringify(k.testi), M.log.slice(0, 3)); await M.chiudi();
  }
  if (q === 'prova') process.exit((await require('./macchie-prova.js').prova(exports.motore, exports.scena)) ? 1 : 0);
  if (q === 'tempi') { // quanto costa un fotogramma 1080x1920 a 8 campioni, contro gli altri modi di fare un soggetto
    const E = JSON.parse(fs.readFileSync(__dirname + '/../giro/contratto/creati.esempio.json')), G = [['scultura', C.scena(E[0].creato, [['insieme', 'sorvola']])], ['macchie', C.scena(exports.motore(f[0] && leggi(f[0])), [['insieme', 'sorvola']])]]; for (const [n, z] of G) { const M = await P.apri({ ...z, w: 540, h: 960, dpr: 2 }); console.log(n, JSON.stringify(await M.p.evaluate(() => window.__bench(3)))); await M.chiudi(); }
  }
  if (q === 'guarda') for (const x of f) { const F = await exports.guarda(D, x); require('child_process').execFileSync('python3', [__dirname + '/foglio.py', `${D}/${nomeDi(x).replace(/ /g, '-')}.jpg`, '6', '300', ...F]); F.forEach((y) => fs.unlinkSync(y)); }
})().catch((e) => { console.error(String(e.stack || e).slice(0, 1500)); process.exit(2); }); }
