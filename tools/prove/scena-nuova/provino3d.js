// Il provino con cui l'occhio guarda un oggetto 3D da tre lati (Provino.giroAttorno in Swift): la scena e' quella scritta da Swift, i numeri si cambiano.
// node provino3d.js [cartella [file.splat ..]]   con una cartella ci lascia le viste
const P = require('./pagina.js'), O = require('./oggetti-macchie.js'), fs = require('fs'), crypto = require('crypto');
P.schermo(); (async () => {
  const [D, ...f] = process.argv.slice(2), { scena, tempi } = P.leggi(__dirname + '/../giro/contratto/provino3d'), k = Object.keys(scena.creati)[0]; let male = 0;
  const ok = (n, v, d = '') => { console.log(`  ${v ? 'ok ' : 'NO '} ${n} ${v ? '' : d}`); if (!v) male++; }; if (D) fs.mkdirSync(D, { recursive: true });
  const prove = f.length ? f.map((x) => [x.replace(/^.*\/|\.splat$/g, ''), fs.readFileSync(x)]) : [['motore', O.splat('motore')]]; let M = null;
  for (const [nome, b] of prove) {
    const s = JSON.parse(JSON.stringify(scena)); s.creati[k].macchie.dati = Buffer.from(b).toString('base64');
    let e; if (!M) { M = await P.apri({ scena: s, tempi, w: 360, h: 640 }); e = await M.video('esito'); } else e = await M.video('carica', s, tempi); ok(nome + ': la pagina accetta il provino', e.ok, JSON.stringify(e).slice(0, 600)); if (!e.ok) continue;
    const V = []; for (const i of ['I1', 'I2', 'I3']) { const r = await M.video('ferma', i, { lato: 448, campioni: 16 }); if (r.ok && r.jpeg) V.push(Buffer.from(r.jpeg, 'base64')); if (D && r.jpeg) fs.writeFileSync(`${D}/${nome}-${i}.jpg`, V.at(-1)); }
    ok(nome + ': tre viste, tutte diverse', V.length === 3 && new Set(V.map((x) => crypto.createHash('md5').update(x).digest('hex'))).size === 3 && V.every((x) => x.length > 6000), String(V.map((x) => x.length)));
  }
  if (!f.length) { // il caso piu' pesante che l'app puo' mandare: tre oggetti al massimo, piu' di 8 MB di scena
    const piccolo = O.splat('motore'), n = Math.floor(piccolo.length / 32), grande = Buffer.alloc(65536 * 32); for (let i = 0; i < 65536; i++) piccolo.copy(grande, i * 32, (i % n) * 32, (i % n) * 32 + 32);
    const s = JSON.parse(JSON.stringify(scena)), c = s.creati[k], d = grande.toString('base64'); s.creati = {}; s.soggetti = {}; ['uno', 'due', 'tre'].forEach((x, i) => { s.creati['creato_' + x] = { ...c, nome: x, macchie: { ...c.macchie, dati: d } }; s.soggetti['s' + i] = { costruttore: 'creato_' + x, parametri: {} }; });
    s.atti.forEach((a, i) => { a.frasi[0].immagini[0].parte = `s${i % 3}.insieme`; }); const a = Date.now(), e = await M.video('carica', s, tempi), r = e.ok ? await M.video('ferma', 'I3', { lato: 448, campioni: 4 }) : {}; ok(`tre oggetti da 65536 macchie (${(JSON.stringify(s).length / 1e6).toFixed(1)} MB, ${Date.now() - a} ms)`, e.ok && r.ok, JSON.stringify(e).slice(0, 600));
  }
  ok('nessun errore nella pagina', !M.log.length, M.log.slice(0, 2).join(' ')); await M.chiudi(); process.exit(male ? 1 : 0);
})().catch((e) => { console.error(String(e.stack || e).slice(0, 1500)); process.exit(2); });
