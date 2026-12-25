// Scene d'azione in Chrome: stesso fotogramma a ogni passaggio, HUD e titoli dentro i margini, immagini dell'utente, controlli della scena, tempo per fotogramma.
const path = require('path'), { chromium } = require(process.env.PLAYWRIGHT);
const PAGE = 'file://' + path.resolve(__dirname, '../../../CanaliAI/Resources/Scene/index.html');
let err = 0, n = 0; const check = (ok, what) => { n++; if (!ok) { err++; console.log('KO', what); } };
const EROI = ['zefira', 'basalto', 'lumen', 'ottone', 'marea', 'felce', 'cenere', 'notturna'], ARENE = ['tempio', 'canyon', 'tetto', 'foresta'], LOOKS = ['cinematic', 'neon', 'synthwave', 'nature'];
const c = (chi, mossa, esito = 'colpo', danno = 0.2, forte = false) => ({ chi, mossa, esito, danno, forte });
const spec = (i) => { const d = (mode, more) => ({ mode, a: EROI[i], b: EROI[(i + 3) % 8], arena: ARENE[i % 4], hpA: 1, hpB: 1, ...more }), s = (duel, caption, title = '') => ({ style: 'reveal', duration: 4, title, caption, duel });
  return { look: LOOKS[(i + (i >> 2)) % 4], seed: i + 1, samples: 1, shots: [s(d('vs'), 'Chi vincera\' questa sfida impossibile?', 'La grande sfida del tempio'), s(d('azione', { beats: [c('a', 'pugno', 'parata', 0.05), c('b', 'energia', 'colpo', 0.3, true)] }), 'Il primo attacca, ma l\'altro para e risponde.'),
    s(d('azione', { hpA: 0.7, beats: [c('b', 'giravolta', 'schiva', 0), c('a', 'picchiata', 'ko', 1, true)] }), 'Poi arriva dall\'alto il colpo decisivo.'), s(d('vittoria', { hpA: 0.7, hpB: 0, vince: 'a' }), 'Vince chi ha saputo aspettare.'), s(d('corsa'), 'Corre verso la meta.'), s(d('dialogo'), 'I due si parlano.')] }; };
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROME, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const open = async (s, w, h) => { const p = await b.newPage({ viewport: { width: w, height: h } }); p.errs = []; p.on('pageerror', (e) => p.errs.push(e.message)); await p.addInitScript((x) => { window.__spec = x; }, s); await p.goto(PAGE, { waitUntil: 'commit' }); await p.waitForFunction('window.__ready===true', null, { timeout: 240000 }); return p; };
  for (let i = 0; i < 8; i++) for (const [w, h] of [[270, 480], [480, 270]]) {
    const at = (x) => `${EROI[i]} ${w > h ? '16:9' : '9:16'} ${x}`, p = await open(spec(i), w, h);
    const r = await p.evaluate(() => {
      const px = (t) => { seek(t); const k = document.createElement('canvas'), x = k.getContext('2d'); k.width = k.height = 96; x.drawImage(document.querySelector('canvas'), 0, 0, 96, 96); return x.getImageData(0, 0, 96, 96).data; };
      const T = [0.5, 2, 5, 5.7, 7, 9.4, 11, 11.8, 14, 17, 22], a = T.map(px), z = [...T].reverse().map(px).reverse(), diff = a.map((x, i) => { let m = 0; for (let j = 0; j < x.length; j++) m = Math.max(m, Math.abs(x[j] - z[i][j])); return m; });
      const luce = a.map((x) => { let s = 0; for (let j = 0; j < x.length; j += 4) s += x[j] * 0.21 + x[j + 1] * 0.72 + x[j + 2] * 0.07; return s / 9216; });
      const fuori = []; for (const t of T) { seek(t); for (const e of document.querySelectorAll('.hud *, #title')) { const q = e.getBoundingClientRect(); if (e.textContent && q.width && Number(getComputedStyle(e).opacity) > 0.3 && (q.left < -1 || q.right > innerWidth + 1 || q.top < 0)) fuori.push(`${t}: ${e.textContent}`); }
        const ti = document.querySelector('#title').getBoundingClientRect(), cap = document.querySelector('#caption, .caption, #cap'); if (cap && ti.height > 4 && t < 4 && ti.bottom > cap.getBoundingClientRect().top + 1) fuori.push(`titolo sui sottotitoli ${t}`); }
      const q0 = performance.now(); for (let k = 0; k < 20; k++) seek(5 + k / 30); const ms = (performance.now() - q0) / 20;
      return { diff, luce, fuori, ms };
    });
    check(!p.errs.length, at('errori ' + p.errs)); check(Math.max(...r.diff) <= 2, at('fotogrammi diversi ' + r.diff)); check(Math.min(...r.luce) > 12 && Math.max(...r.luce) < 215, at('luce ' + r.luce.map((x) => x.toFixed(0)))); check(!r.fuori.length, at('fuori: ' + r.fuori));
    if (process.env.TEMPI) console.log(at(`${r.ms.toFixed(0)} ms a fotogramma, luce ${r.luce.map((x) => x.toFixed(0))}`));
    await p.close();
  }
  // spec sbagliati: mai una pagina ferma
  const male = await open({ look: 'neon', seed: 1, samples: 1, shots: [{ style: 'reveal', duration: 3, caption: 'x', duel: { mode: 'boh', a: 'pippo', b: null, beats: [{ chi: 'z', mossa: 'laser' }, null] } }, { style: 'city', duration: 3, caption: 'y', media: ['https://esempio.it/a.jpg', 'data:text/html;base64,AAAA'] }] }, 270, 480);
  await male.evaluate(() => { seek(1); seek(4); }); check(!male.errs.length, 'spec sbagliato: ' + male.errs); await male.close();
  // un'immagine dell'utente si vede davvero
  const foto = await (async () => { const p = await b.newPage(); const u = await p.evaluate(() => { const k = document.createElement('canvas'); k.width = 400; k.height = 300; const x = k.getContext('2d'); x.fillStyle = '#e02020'; x.fillRect(0, 0, 400, 300); return k.toDataURL('image/jpeg'); }); await p.close(); return u; })();
  for (const [w, h] of [[270, 480], [480, 270]]) { const p = await open({ look: 'cinematic', seed: 1, samples: 1, shots: [{ style: 'reveal', duration: 3, caption: 'La mia foto.', media: [foto] }] }, w, h);
    const rosso = await p.evaluate(() => { seek(1.5); const k = document.createElement('canvas'), x = k.getContext('2d'); k.width = k.height = 60; x.drawImage(document.querySelector('canvas'), 0, 0, 60, 60); const d = x.getImageData(0, 0, 60, 60).data; let m = 0; for (let i = 0; i < d.length; i += 4) if (d[i] > 90 && d[i] > 2 * d[i + 1]) m++; return m / 3600; });
    check(rosso > 0.15, `foto dell'utente poco visibile ${w}x${h}: ${(rosso * 100).toFixed(0)}%`); await p.close(); }
  await b.close(); console.log(`scene d'azione: ${n} controlli, ${err} errori`); process.exit(err ? 1 : 0);
})();
