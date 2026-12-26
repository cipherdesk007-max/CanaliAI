// La freccia dell'AI si vede davvero? Chromium col browser-agent.js dell'app, su una pagina per telefono e su una fatta per il computer (980 punti, rimpicciolita).
const { chromium } = require('playwright'), fs = require('fs'), path = require('path');
const SRC = fs.readFileSync(process.env.AGENTE || path.join(__dirname, '../../../CanaliAI/Resources/browser-agent.js'), 'utf8');
let male = 0, fatte = 0; const prova = (ok, n) => { fatte++; if (!ok) { male++; console.log('NO ', n); } };
const righe = Array.from({ length: 80 }, (_, i) => `<p>Riga ${i} di una pagina lunga che si scorre.</p>`).join('');
(async () => {
  const b = await chromium.launch();
  for (const [nome, meta] of [['telefono', '<meta name=viewport content="width=device-width">'], ['computer', '']]) {
    const c = await b.newContext({ viewport: { width: 430, height: 560 }, screen: { width: 430, height: 932 }, isMobile: true, hasTouch: true }), p = await c.newPage();
    await p.route('**/*', r => r.fulfill({ contentType: 'text/html', body: `<!doctype html><html><head>${meta}<title>x</title></head><body style="background:#fff">${righe}<button onclick="document.title='toccato'">Mostra altro</button></body></html>` }));
    await p.goto('https://prova.test/');
    await p.evaluate(`window.webkit={messageHandlers:{cai:{postMessage(){}}}}`);
    // la radice d'ombra e' chiusa: qui si apre, solo per misurare
    await p.evaluate(`const a = Element.prototype.attachShadow; Element.prototype.attachShadow = function (o) { return window.__r = a.call(this, { ...o, mode: 'open' }); }`);
    await p.evaluate(SRC + `;__cai.dico && __cai.dico('leggo la pagina'); __cai.setActing(true, 40, 60)`);
    const largo = await p.evaluate(() => innerWidth), k = 430 / largo;      // da punti della pagina a punti dello schermo
    const misura = () => p.evaluate(() => { const r = __r.querySelector('svg').getBoundingClientRect(); return { x: r.x, y: r.y, l: r.width, a: r.height }; });
    const m = await misura();
    prova(m.a * k >= 22, `${nome}: freccia alta ${(m.a * k).toFixed(1)} punti sullo schermo`);
    prova((await p.evaluate(() => __r.textContent)).includes('leggo la pagina'), `${nome}: la riga "sto facendo" e' sulla pagina`);
    const posti = [], segni = []; let vai = true;
    const spia = (async () => { while (vai) { const q = await misura(); posti.push(q); segni.push(await p.evaluate(() => __r.textContent.includes('▼'))); await p.waitForTimeout(40); } })();
    const r = await p.evaluate(() => __cai.act({ azione: 'scorri', dir: 'giu' })); vai = false; await spia;
    const diversi = new Set(posti.map(q => Math.round(q.x) + ',' + Math.round(q.y))).size, via = Math.hypot(posti.at(-1).x - m.x, posti.at(-1).y - m.y) * k;
    prova(r.ok && diversi >= 4 && via > 60, `${nome}: si muove a vista (${diversi} posti, ${via.toFixed(0)} punti)`);
    prova(segni.some(Boolean), `${nome}: le punte dello scorrimento si vedono`);
    prova(await p.evaluate(() => scrollY) > 100, `${nome}: la pagina scorre`);
    const d = await p.evaluate(() => { const m = e => { const r = e.getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; }, c = [...__r.querySelectorAll('div')].find(e => e.style.borderRadius === '50%' && e.style.width === '44px'), q = __r.querySelector('svg').getBoundingClientRect(), o = c ? m(c) : [1e4, 1e4]; return Math.hypot(o[0] - q.x, o[1] - q.y); });
    prova(d * k < 12, `${nome}: il cerchio batte attorno alla punta (${(d * k).toFixed(0)} punti)`);
    if (process.env.FOTO) await p.screenshot({ path: `${process.env.FOTO}-${nome}.png` });
    await p.evaluate(() => scrollTo(0, 1e6)); await p.waitForTimeout(100);
    const e = (await p.evaluate(() => __cai.snapshot({ task: '' }))).els.find(x => x.t.includes('Mostra altro'));
    if (e) { const t = await p.evaluate(id => __cai.act({ azione: 'clicca', id }), e.id); await p.waitForTimeout(700); prova(await p.title() === 'toccato', `${nome}: il tocco arriva ${JSON.stringify(t)}`); } else prova(false, `${nome}: bottone non visto`);
    await p.evaluate(() => { __cai.stop(); __cai.setActing(false); });
    prova(await p.evaluate(() => getComputedStyle(document.querySelector('[data-canaliai]')).display) === 'none', `${nome}: finito, la freccia sparisce`);
    await c.close();
  }
  await b.close();
  console.log(male ? `freccia: ${male} male su ${fatte}` : `freccia: tutte e ${fatte} le prove riuscite`); process.exit(male ? 1 : 0);
})();
