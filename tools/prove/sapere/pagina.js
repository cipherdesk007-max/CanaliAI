// Resources/capisci.js sulla pagina finta di YouTube: legge titolo, capitoli e trascrizione, riconosce cookie, robot, accesso e video che non c'e'. Non clicca mai niente.
const fs = require('fs'), path = require('path');
const { chromium } = (() => { for (const n of ['playwright', 'playwright-core', '/opt/node22/lib/node_modules/playwright']) try { return require(n); } catch { } console.log('KO: manca playwright'); process.exit(1); })();
const js = fs.readFileSync(path.join(__dirname, '../../../CanaliAI/Resources/capisci.js'), 'utf8');
let male = 0; const prova = (n, ok, x) => { console.log(ok ? 'ok  ' : 'NO  ', n, ok ? '' : JSON.stringify(x)); if (!ok) male++; };
(async () => {
  const b = await chromium.launch(), p = await b.newPage();
  const leggi = () => p.evaluate(c => JSON.parse(new Function(c)()), js);
  await p.goto('file://' + path.join(__dirname, 'pagine/youtube.html'));
  await p.evaluate(() => { window.clic = 0; document.addEventListener('click', () => window.clic++, true); });
  let v = await leggi();
  prova('titolo, canale, descrizione con gli a capo', v.stato === 'ok' && v.titolo === 'Come nascono i vulcani' && v.canale === 'Scienza Finta' && v.descrizione.includes('\n1:10 La lava'), v);
  prova('prima niente trascrizione, e niente clic suoi', !v.righe.length && !v.pulsante && await p.evaluate(() => window.clic) === 0, v);
  await p.click('#altro'); v = await leggi(); prova('trova il pulsante', v.pulsante, v);
  await p.click('#mostra'); v = await leggi(); prova('righe coi minuti', JSON.stringify(v.righe.map(x => x.s)) === '[0,12,70,3723]' && v.righe[2].t === 'Il magma esce', v.righe);
  for (const [html, stato] of [['<div role=dialog>Prima di continuare: usiamo i cookie <button>Rifiuta tutto</button></div>', 'consenso'], ['<p>Accedi per confermare che non sei un bot</p>', 'robot'], ['<p>Video non disponibile. Questo e\' un video privato</p>', 'assente'], ['<p>Accedi per confermare la tua eta\'</p><h1>x</h1>', 'accesso'], ['', 'vuota']]) {
    await p.setContent('<body>' + html + '</body>'); v = await leggi(); prova('stato: ' + stato, v.stato === stato, v);
  }
  await b.close(); console.log(male ? `KO: pagina del video, ${male} no` : 'pagina del video: tutto letto'); process.exit(male ? 1 : 0);
})();
