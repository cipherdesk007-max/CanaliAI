// Copertine vere in Chrome, senza telefono: PLAYWRIGHT=/percorso/playwright CHROME=/percorso/chrome FUORI=/cartella node immagini.js
// Prova ogni aspetto e stile, orizzontale e verticale: misure a posto, stessa immagine due volte, nessun errore nella pagina.
const path = require('path'), fs = require('fs'), { chromium } = require(process.env.PLAYWRIGHT);
const SCENA = path.resolve(__dirname, '../../../CanaliAI/Resources/Scene'), FUORI = process.env.FUORI;
const LOOKS = (process.env.LOOKS || 'documentary,cinematic,neon,pastel,synthwave,nature,blueprint,luxury').split(',');
const FORMATI = { largo: [[640, 360], [1280, 720]], alto: [[360, 640], [1080, 1920]] };
const righe = ['Il primo controller aveva un solo pulsante.', 'Il cervello decide in 200 millisecondi.', 'Un razzo parte verso la Luna.', 'Il castello nasconde 120 stelle.', 'Il trofeo vale un milione di euro.'];
const TESTI = [['Un solo pulsante', 0], ['200 millisecondi', 1], ['120 stelle nascoste', 3], ['Verso la Luna', 2]];
let err = 0, n = 0; const check = (ok, che) => { n++; if (!ok) { err++; console.log('KO', che); } };
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROME, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const lavori = []; for (const l of LOOKS) for (const f of Object.keys(FORMATI)) lavori.push([l, f]);
  const uno = async ([look, f]) => {
    const [[w, h], [W, H]] = FORMATI[f], p = await b.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: Number(process.env.SCALA || 2) }), errori = []; p.on('pageerror', (e) => errori.push(e.message));
    await p.addInitScript((s) => { window.__spec = s; }, { seed: 5, look, variant: LOOKS.indexOf(look), topic: 'videogiochi', samples: 4, shots: righe.map((caption, i) => ({ style: ['reveal', 'turntable', 'orbs', 'city', 'flythrough'][i], hero: 'cube', duration: 3, title: '', caption, data: { type: 'none' } })) });
    await p.goto('file://' + SCENA + '/index.html', { timeout: 120000 }); await p.waitForFunction('window.__ready === true', null, { timeout: 90000 }); await p.addScriptTag({ path: SCENA + '/copertina.js' });
    const voti = [];
    for (const [i, stile] of ['fianco', 'adesivo', 'targa'].entries()) {
      const [t, scena] = TESTI[(i + LOOKS.indexOf(look)) % TESTI.length], q = { righe: [t], stile, scena, larghezza: W, altezza: H, seme: 5, campioni: 4 };
      const r = await p.evaluate((x) => window.__copertina.fai(x), q); voti.push(r.punti);
      if (FUORI) fs.writeFileSync(path.join(FUORI, `${look}-${f}-${stile}.jpg`), Buffer.from(r.jpg.split(',')[1], 'base64'));
      console.log(`${look} ${f} ${stile} "${t}" ${r.punti} ${JSON.stringify(r.misure)} ${r.difetti.join(', ')}`);
      check(!r.difetti.length, `${look} ${f} ${stile}: ${r.difetti}`); check(r.jpg.length * 0.75 < 2 * 1024 * 1024, 'oltre 2 MB');
      if (stile === 'adesivo') check(r.jpg === (await p.evaluate((x) => window.__copertina.fai(x).jpg, q)), `${look} ${f}: cambia a ogni passaggio`);
    }
    if (f === 'largo') { // il voto deve punire i difetti veri
      const lungo = await p.evaluate(() => window.__copertina.fai({ righe: ['Straordinariamente incomprensibilmente precipitevolissimevolmente'], stile: 'fianco', scena: 0 })); check(lungo.punti < Math.max(...voti), `${look}: il testo minuscolo vince`);
      const muto = await p.evaluate(() => window.__copertina.fai({ righe: [], stile: 'fianco', scena: 0 })); check(muto.difetti.includes('manca il testo'), 'testo vuoto accettato');
    }
    check(!errori.length, look + ' errori ' + errori); await p.close();
  };
  // storie e immagini dell'utente: la copertina si fa anche li'
  for (const [f, [[w, h], [W, H]]] of Object.entries(FORMATI)) {
    const p = await b.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: 2 }), errori = []; p.on('pageerror', (e) => errori.push(e.message));
    const foto = await p.evaluate(() => { const k = document.createElement('canvas'); k.width = 400; k.height = 300; const x = k.getContext('2d'); x.fillStyle = '#2060c0'; x.fillRect(0, 0, 400, 300); return k.toDataURL('image/jpeg'); });
    const d = (mode, more) => ({ mode, a: 'zefira', b: 'basalto', arena: 'tempio', hpA: 1, hpB: 1, ...more });
    await p.addInitScript((s) => { window.__spec = s; }, { seed: 5, look: 'cinematic', samples: 4, shots: [{ style: 'reveal', duration: 3, title: '', caption: 'Chi vince?', duel: d('vs') }, { style: 'reveal', duration: 3, title: '', caption: 'Un colpo.', duel: d('azione', { beats: [{ chi: 'a', mossa: 'pugno', esito: 'colpo', danno: 0.2 }] }) }, { style: 'reveal', duration: 3, title: '', caption: 'Vince lui.', duel: d('vittoria', { hpA: 0, vince: 'b' }) }, { style: 'reveal', duration: 3, title: '', caption: 'La mia foto.', media: [foto] }] });
    await p.goto('file://' + SCENA + '/index.html', { timeout: 120000 }); await p.waitForFunction('window.__ready === true', null, { timeout: 90000 }); await p.addScriptTag({ path: SCENA + '/copertina.js' });
    for (const [scena, stile] of [[0, 'fianco'], [1, 'adesivo'], [2, 'targa'], [3, 'fianco'], [3, 'adesivo']]) {
      const r = await p.evaluate((x) => window.__copertina.fai(x), { righe: ['Chi vince?'], stile, scena, larghezza: W, altezza: H, seme: 5, campioni: 4 });
      if (FUORI) fs.writeFileSync(path.join(FUORI, `storia-${f}-${scena}-${stile}.jpg`), Buffer.from(r.jpg.split(',')[1], 'base64'));
      console.log(`storia ${f} scena ${scena} ${stile} ${r.punti} ${JSON.stringify(r.misure)} ${r.difetti.join(', ')}`); check(r.punti > 0 && r.jpg.length > 20000, `storia ${f} ${scena} ${stile}: ${r.punti}`);
      if (scena < 3) check(!r.difetti.length, `storia ${f} ${scena} ${stile}: ${r.difetti}`);
    }
    check(!errori.length, 'storia errori ' + errori); await p.close();
  }
  await Promise.all([0, 1].map(async () => { while (lavori.length) await uno(lavori.shift()); }));
  await b.close(); console.log(`copertine: ${n} prove, errori: ${err}`); process.exit(err ? 1 : 0);
})();
