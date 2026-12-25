// Duelli veri in Chrome, in verticale: il titolo non copre mai la testa dei campioni e la camera non salta.
// PLAYWRIGHT=/percorso/playwright CHROME=/percorso/chrome [FUORI=/cartella per le immagini] [SCENA=/cartella della scena] [LOOKS=a,b] node titoli.js
const path = require('path'), { chromium } = require(process.env.PLAYWRIGHT);
const SCENA = process.env.SCENA || path.resolve(__dirname, '../../../CanaliAI/Resources/Scene'), FUORI = process.env.FUORI;
const COPPIE = [['ottone', 'cenere', 'tempio'], ['zefira', 'basalto', 'canyon'], ['lumen', 'notturna', 'tetto'], ['marea', 'felce', 'foresta']];
const LOOKS = (process.env.LOOKS || 'cinematic,neon,synthwave,nature').split(','), c = (chi, mossa, esito, danno, forte) => ({ chi, mossa, esito, danno, forte });
let male = 0, n = 0;
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROME, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  for (const [i, look] of LOOKS.entries()) for (const [j, [a, bb, arena]] of COPPIE.entries()) {
    if (process.env.POCHE && i % 4 !== j) continue;
    const d = (mode, m) => ({ mode, a, b: bb, arena, hpA: 0.7, hpB: 0.5, ...m }), s = (duel, title, subtitle = '') => ({ style: 'reveal', duration: 4, title, subtitle, caption: 'Poi arriva il colpo decisivo.', duel });
    const shots = [s(d('vs'), 'Chi vincerebbe?', `in scena: ${a} e ${bb}`), s(d('azione', { beats: [c('b', 'giravolta', 'schiva', 0), c('a', 'picchiata', 'ko', 0.5, true)] }), 'La nostra ipotesi'),
      s(d('azione', { beats: [c('a', 'montante', 'colpo', 0.2, true), c('b', 'picchiata', 'colpo', 0.2, true)] }), 'La nostra ipotesi'), s(d('vittoria', { vince: 'pari' }), 'La nostra ipotesi')];
    const p = await b.newPage({ viewport: { width: 360, height: 640 } }), errori = []; p.on('pageerror', (e) => errori.push(e.message));
    await p.addInitScript((x) => { window.__spec = x; }, { look, seed: 7, samples: 1, shots });
    await p.goto('file://' + SCENA + '/index.html'); await p.waitForFunction('window.__ready === true', null, { timeout: 240000 });
    const misura = () => p.evaluate(() => {
      const { THREE, scene, camera } = window.__studio, r = document.querySelector('#title'), teste = []; camera.updateMatrixWorld();
      scene.traverseVisible((o) => { if (o.name === 'testa') { const v = new THREE.Vector3(); o.getWorldPosition(v); const k = o.getWorldScale(new THREE.Vector3()).y; v.y += 0.3 * k; v.project(camera); teste.push([(v.x + 1) / 2, (1 - v.y) / 2]); } });
      const q = r.querySelector('small') || r.querySelector('.t'), w = q.getBoundingClientRect(); return { teste, sotto: (r.offsetTop + r.offsetHeight) / innerHeight, op: Number(r.style.opacity), y: camera.position.toArray(), scritta: w.bottom / innerHeight };
    });
    let peggio = 1, salto = 0, prima = null, quando = 0;
    for (let k = 0; k < 160; k++) {
      const t = k / 10 + 0.02;
      await p.evaluate((x) => window.seek(x), t); const m = await misura();
      for (const [x, y] of m.teste) if (x > 0 && x < 1 && m.op > 0.3 && y - m.sotto < peggio) { peggio = y - m.sotto; quando = t; }
      if (prima && k % 40) salto = Math.max(salto, Math.hypot(...m.y.map((v, i) => v - prima[i])));
      prima = m.y;
    }
    const ok = peggio < 1 && peggio > -0.005 && !errori.length; n++; if (!ok) male++;
    console.log(ok ? 'ok  ' : 'NO  ', look, a, bb, `testa piu' vicina al titolo: ${(peggio * 100).toFixed(1)}% dello schermo a ${quando.toFixed(1)} s; camera al massimo ${salto.toFixed(2)} m in 0,1 s`, errori.join(' '));
    if (FUORI) for (const t of [0.6, 2, 3.4, 5.4, 6.6, 6.9, 7.2, 10.4, 11, 13.5]) { await p.evaluate((x) => window.seek(x), t); await p.screenshot({ path: `${FUORI}/${look}-${a}-${String(t).padStart(4, '0')}.png` }); }
    await p.close();
  }
  await b.close(); console.log(male ? `${male} su ${n} fallite` : `duelli: ${n} prove, tutto bene`); process.exit(male ? 1 : 0);
})();
