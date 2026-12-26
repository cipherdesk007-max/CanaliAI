// La stessa pagina chiusa e la stessa libreria dell'app, dentro Chromium. Ogni prova: pagina nuova, senza dati salvati, poi si chiude.
// L'app lo fa con WKWebView (LaboratorioBanco.swift); qui si prova tutto quello che non e' Swift.
const fs = require('fs'), path = require('path'), http = require('http');
const RIS = path.resolve(__dirname, '../../../CanaliAI/Resources');
const lib = fs.readFileSync(RIS + '/laboratorio-lib.js', 'utf8'), html = fs.readFileSync(RIS + '/laboratorio.html', 'utf8');
const trova = () => { for (const p of [process.env.PLAYWRIGHT, 'playwright', '/opt/node22/lib/node_modules/playwright']) try { if (p) return require(p); } catch { /* il prossimo */ } return null; };
exports.apri = async () => {
  const pw = trova(); if (!pw) return null;
  const visite = [], casa = http.createServer((q, r) => { visite.push(q.method + ' ' + q.url); r.setHeader('Access-Control-Allow-Origin', '*'); if (q.url === '/') { r.setHeader('Content-Type', 'text/html'); r.setHeader('Set-Cookie', 'segreto=chiave-di-prova'); r.end(html); } else r.end('ciao'); });
  await new Promise((f) => casa.listen(0, '127.0.0.1', f)); const u = `http://127.0.0.1:${casa.address().port}/`;
  // memoria stretta apposta: un programmino goloso deve chiudere la SUA pagina, non la macchina
  const b = await pw.chromium.launch({ executablePath: process.env.CHROME || undefined, args: ['--js-flags=--max-old-space-size=300', '--disable-dev-shm-usage', '--disable-background-networking', '--disable-component-update'] }).catch((e) => { console.log(String(e).split('\n')[0]); return null; });
  if (!b) { casa.close(); return null; }
  const prova = async (q) => {
    const c = await b.newContext(), p = await c.newPage(); let via; const morta = new Promise((f) => { p.on('crash', () => f(JSON.stringify({ ok: false, tipo: 'memoria', errore: 'La pagina si e\' chiusa: troppa memoria.' }))); });
    const cambi = []; p.on('framenavigated', (f) => cambi.push(f.url())); c.on('page', (x) => x !== p && cambi.push('finestra'));
    try {
      await p.goto(u); const prima = visite.length, r = { lib, secondi: 3, dati: 'null', tempi: [0], larghezza: 1080, altezza: 1920, scala: 0.25, ora: 1766700000000, ...q };
      const fuori = new Promise((f) => { via = setTimeout(() => f(JSON.stringify({ ok: false, tipo: 'tempo', errore: 'Spento da fuori.', daFuori: true })), (r.secondi + 3) * 1000); });
      const s = await Promise.race([p.evaluate((x) => window.laboratorio(x), JSON.stringify(r)).catch(() => morta), fuori, morta]);
      return { testo: s, esito: JSON.parse(s), visite: visite.slice(prima), cambi: cambi.slice(1) };
    } finally { clearTimeout(via); await Promise.race([c.close().catch(() => {}), new Promise((f) => setTimeout(f, 4000))]); }
  };
  return { prova, url: u, chiudi: async () => { await b.close(); casa.close(); } };
};
// node banco.js servi FILE: per la prova in Swift, che parla con questo banco come l'app parla con WebKit
if (require.main === module && process.argv[2] === 'servi') (async () => {
  // PIGRO: col modello vero fra una prova e l'altra passano minuti, quindi Chromium si apre solo quando serve
  const banco = process.env.PIGRO ? { prova: async (q) => { const b = await exports.apri(); try { return await b.prova(q); } finally { await b.chiudi(); } }, chiudi: async () => {} } : await exports.apri(); if (!banco) process.exit(3);
  const s = http.createServer((q, r) => { let t = ''; q.on('data', (d) => (t += d)); q.on('end', async () => { try { r.end((await banco.prova(JSON.parse(t))).testo); } catch (e) { r.statusCode = 500; r.end(String(e)); } }); });
  s.listen(0, '127.0.0.1', () => { fs.writeFileSync(process.argv[3] + '.tmp', String(s.address().port)); fs.renameSync(process.argv[3] + '.tmp', process.argv[3]); });
  process.on('SIGTERM', async () => { await banco.chiudi(); process.exit(0); });
})();
