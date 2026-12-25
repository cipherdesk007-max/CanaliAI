// Fotogrammi veri in Chrome: testi dentro i margini, niente sovrapposizioni, soggetto subito dopo gli stacchi, luce costante, stessa immagine a ogni passaggio.
const path = require('path'), { chromium } = require(process.env.PLAYWRIGHT);
const PAGE = 'file://' + path.resolve(__dirname, '../../../CanaliAI/Resources/Scene/index.html');
const LOOKS = (process.env.LOOKS || 'documentary,cinematic,neon,pastel,synthwave,nature,blueprint,luxury').split(','), DAR = [[270, 480], [480, 270]];
let err = 0, n = 0; const check = (ok, what) => { n++; if (!ok) { err++; console.log('KO', what); } };
const cap = (caption, title = '', more = {}) => ({ style: 'reveal', duration: 3, title, caption, ...more });
const NUMBERS = [cap('Vale 1.250.000 euro in tutto.', 'Il prezzo di una casa'), cap('Sono 86.000.000.000 di neuroni.', 'Quanti neuroni abbiamo'), cap('Dista 384.400 chilometri da noi.', 'La Luna'), cap('Ci vivono 1.234.567 abitanti.', 'Una grande metropoli moderna'), cap('La temperatura scende a -40 gradi', 'Il peso')];
const DATA = [cap('Il 73 per cento dorme poco e male.', 'Quante persone dormono davvero poco'), cap('Ecco le tre regole da ricordare.', 'Tre regole semplici per dormire molto meglio ogni notte', { data: { type: 'list', items: ['Dormi almeno otto ore a notte', 'Bevi acqua prima di dormire', 'Cammina ogni giorno al sole'] } }),
  cap('Due mondi a confronto.', 'Dove vive la gente', { data: { type: 'compare', unit: 'abitanti', items: [{ label: 'Europa occidentale', value: 2e9 }, { label: 'Asia meridionale', value: 1.25e9 }] } }),
  cap('Ecco la classifica.', 'La classifica', { data: { type: 'bars', unit: 'abitanti', items: [{ label: 'Europa occidentale', value: 196e6 }, { label: 'Asia meridionale', value: 2e9 }, { label: 'Africa', value: 1.4e9 }, { label: 'Oceania', value: 45e6 }] } }),
  cap('Il prezzo sale.', 'La crescita', { data: { type: 'line', unit: 'euro', items: [{ label: '2021', value: 30 }, { label: '2022', value: 42 }, { label: '2025', value: 1.5e6 }] } })];
const CUTS = ['reveal', 'flythrough', 'turntable', 'city', 'orbs', 'flythrough', 'reveal'].map((style, i) => ({ style, duration: 2.5, title: i === 3 ? '' : 'Il titolo', caption: ['Il mare si muove.', 'La montagna cresce.', 'Il sole scalda.', 'Un albero cresce.', 'La nave parte.', 'Il razzo parte.', 'Il cuore batte.'][i] }));
const measure = (times) => times.map((t) => { seek(t);
  const box = (el) => { const r = document.createRange(); r.selectNodeContents(el); const q = r.getBoundingClientRect(); return [q.left / innerWidth, q.top / innerHeight, q.right / innerWidth, q.bottom / innerHeight]; };
  const vis = (el) => el.style.display !== 'none' && !el.closest('[style*="display: none"]') && Number(getComputedStyle(el).opacity) > 0.3;
  return { t, big: [...document.querySelectorAll('#big b,#big i,#big li')].map((e) => ({ tag: e.tagName, box: box(e) })), labs: [...document.querySelectorAll('.lab')].filter(vis).filter((e) => e.textContent).map((e) => ({ cls: e.className, text: e.textContent, box: box(e) })), over: document.querySelector('#caption .plate').scrollWidth - document.querySelector('#caption .plate').clientWidth, title: document.querySelector('#title .t') && box(document.querySelector('#title .t')), cap: (() => { const q = document.querySelector('#caption .plate').getBoundingClientRect(); return [q.left / innerWidth, q.top / innerHeight, q.right / innerWidth, q.bottom / innerHeight]; })() }; });
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROME, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const open = async (spec, w, h) => { const p = await b.newPage({ viewport: { width: w, height: h } }); p.errs = []; p.on('pageerror', (e) => p.errs.push(e.message)); await p.addInitScript((s) => { window.__spec = s; }, spec); await p.goto(PAGE, { waitUntil: 'commit' }); await p.waitForFunction('window.__ready===true', null, { timeout: 300000 }); return p; };
  const jobs = []; for (const l of LOOKS) for (const d of DAR) jobs.push([l, d]);
  const work = async () => { while (jobs.length) { const [l, [w, h]] = jobs.shift(), at = (x) => `${l} ${w > h ? '16:9' : '9:16'} ${x}`, side = 0.03;
    // la scena mostra al massimo un dato ogni due frasi: qui servono tutti
    let p = await open({ look: l, seed: 2, samples: 1, shots: NUMBERS.map((s, i) => ({ ...s, data: [{ type: 'number', value: 1250000, unit: 'euro' }, { type: 'number', value: 86e9, unit: 'neuroni' }, { type: 'number', value: 384400, unit: 'chilometri' }, { type: 'number', value: 1234567, unit: 'abitanti' }, { type: 'number', value: 5, unit: 'milioni di tonnellate' }][i] })) }, w, h);
    for (const [i, m] of (await p.evaluate(measure, NUMBERS.map((_, i) => i * 3 + 2))).entries()) {
      check(m.big.length === 2, at(`numero ${i} mancante`)); check(m.over <= 1, at(`sottotitolo oltre la piastra di ${m.over} px`)); for (const x of m.big) check(x.box[0] >= side && x.box[2] <= (w > h ? 0.56 : 1 - side) && x.box[3] < m.cap[1], at(`numero ${i} ${x.tag} fuori: ${x.box.map((v) => v.toFixed(2))}`));
    }
    check(!p.errs.length, at('errori ' + p.errs)); await p.close();
    p = await open({ look: l, seed: 2, samples: 1, shots: DATA }, w, h);
    // il primo fotogramma di una scena deve essere uguale a quello ridisegnato: niente misure in ritardo di un giro
    const twice = await p.evaluate(measure, DATA.flatMap((_, i) => [i * 3 + 2.3, i * 3 + 2.3])); for (let k = 0; k < twice.length; k += 2) check(JSON.stringify(twice[k]) === JSON.stringify(twice[k + 1]), at(`dato ${k / 2}: il secondo disegno e' diverso dal primo`));
    for (const [i, m] of (await p.evaluate(measure, DATA.map((_, i) => i * 3 + 2.3))).entries()) {
      for (const x of m.big) check(x.box[3] <= m.cap[1] + 0.005 && x.box[1] >= m.title[3] - 0.01, at(`elenco: ${x.box.map((v) => v.toFixed(2))} titolo ${m.title[3].toFixed(2)} sottotitoli ${m.cap[1].toFixed(2)}`));
      for (const x of m.labs) check(x.box[0] >= 0 && x.box[2] <= 1 && x.box[3] <= m.cap[1] + 0.01 && (w > h || x.box[1] >= m.title[3] - 0.015 || x.box[0] >= m.title[2]), at(`dato ${i} etichetta ${x.text}: ${x.box.map((v) => v.toFixed(2))} sottotitoli ${m.cap[1].toFixed(2)}`));
      const ax = m.labs.filter((x) => x.cls.includes('axis')).sort((a, c) => a.box[0] - c.box[0]); for (let k = 1; k < ax.length; k++) check(ax[k].box[0] >= ax[k - 1].box[2] - 0.004, at(`dato ${i}: etichette sovrapposte`));
    }
    await p.close();
    p = await open({ look: l, seed: 5, samples: 1, shots: CUTS }, w, h);
    const r = await p.evaluate(async () => {
      const jumps = [], D = window.__duration, hash = () => { const c = document.createElement('canvas'), x = c.getContext('2d'); c.width = c.height = 120; x.drawImage(document.querySelector('canvas'), 0, 0, 120, 120); let k = 0; for (const q of x.getImageData(0, 0, 120, 120).data) k = (k * 31 + q) | 0; return k; };
      for (let c = 2.5; c < D - 0.1; c += 2.5) { const row = []; for (const t of [c - 1 / 30, c + 0.001, c + 0.4]) { seek(t); row.push(__qa.frame(t).mean, Number(getComputedStyle(document.getElementById('scrim')).opacity)); } jumps.push(row); }
      seek(6); const a = hash(); seek(14); seek(1); seek(6); const same = a === hash(), pre = await __qa.preflight({ hz: 1.5, repair: false });
      return { jumps, same, sub: pre.perShot.filter((s) => s.failing.length).map((s) => s.shot + ':' + s.failing + ' ' + s.detail) };
    });
    check(r.same, at('non deterministico')); check(!r.sub.some((s) => s.includes('no-subject')), at('soggetto assente ' + r.sub)); if (r.sub.length) console.log('  nota', at(r.sub.join(' | ')));
    if (process.env.VERBOSE) console.log(at('luce prima/dopo lo stacco ' + r.jumps.map((j) => `${j[0]}>${j[2]}>${j[4]} (ombra ${j[1].toFixed(1)}>${j[3].toFixed(1)}>${j[5].toFixed(1)})`).join('  ')));
    // l'ombra dietro ai testi non cambia nel fotogramma dello stacco
    for (const j of r.jumps) check(Math.abs(j[1] - j[3]) < 0.1, at(`ombra ${j[1]} -> ${j[3]}`));
    check(!p.errs.length, at('errori ' + p.errs)); await p.close();
    // frasi che non nominano niente: si vede il luogo, mai una forma astratta (nemmeno se un video vecchio la chiede)
    p = await open({ look: l, seed: 5, samples: 1, shots: ['Eppure resta così.', 'Succede ancora oggi.', 'Così è fatta davvero.', 'Non sempre va bene.'].map((caption, i) => ({ caption, duration: 2.5, title: i ? '' : 'Davvero', style: ['reveal', 'orbs', 'turntable', 'city'][i], hero: ['knot', 'sphere', 'torus', 'cube'][i] })) }, w, h);
    const v = await p.evaluate(async () => { const pre = await __qa.preflight({ hz: 1, repair: false }); return { o: __look.objects, luce: [1, 3.5, 6, 8.5].map((t) => { seek(t); return __qa.frame(t).mean; }), male: pre.perShot.filter((s) => s.failing.includes('no-subject')).length }; });
    check(v.o.every((x) => !x) && !v.male, at('forma astratta di ripiego ' + v.o)); check(v.luce.every((x) => x > 0.01), at('scena vuota nera ' + v.luce)); check(!p.errs.length, at('errori ' + p.errs)); if (process.env.FOTO) await p.screenshot({ path: `${process.env.FOTO}/${l}-${w}.png` });
    await p.close();
  } };
  await Promise.all([work(), work(), work()]);
  const p = await open({ look: 'nature', seed: 1, frameBudgetMs: 60, shots: CUTS.slice(0, 5) }, 270, 480); const pace = await p.evaluate('window.__pace'); check(pace && pace.budget === 60 && pace.samples <= 2, 'tempo per fotogramma ' + JSON.stringify(pace)); await p.close();
  await b.close(); console.log(`fotogrammi: ${n} prove, errori: ${err}`); process.exit(err ? 1 : 0);
})();
