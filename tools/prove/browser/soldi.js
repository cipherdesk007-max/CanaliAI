// Il browser vero in Chrome: ordini, soldi e conti chiedono sempre conferma, la navigazione normale no.
// PLAYWRIGHT=/percorso/playwright CHROME=/percorso/chrome node soldi.js
const path = require('path'), { chromium } = require(process.env.PLAYWRIGHT);
let male = 0; const prova = (n, ok) => { console.log(ok ? 'ok  ' : 'NO  ', n); if (!ok) male++; };
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROME });
  const pagina = async (testo, elementi) => {
    const p = await b.newPage({ viewport: { width: 390, height: 1400 } });
    await p.setContent(testo + elementi.map((e) => `<p>${e.startsWith('<') ? e : `<button type="button">${e}</button>`}</p>`).join(''));
    await p.evaluate(() => { window.fatti = []; document.addEventListener('click', (e) => { e.preventDefault(); window.fatti.push(e.target.innerText); }); });
    await p.addScriptTag({ path: path.resolve(__dirname, '../../../CanaliAI/Resources/browser-agent.js') });
    await p.evaluate(() => __cai.setActing(true, 10, 10));
    const s = await p.evaluate(() => __cai.snapshot({ maxEls: 80, maxText: 300, task: 'guarda' }));
    for (const e of s.els) await p.evaluate((id) => __cai.act({ azione: 'clicca', id, confermato: false }), e.id);
    await p.waitForTimeout(150); const fatti = await p.evaluate(() => window.fatti); await p.close(); return { fatti, visti: s.els.map((e) => e.t) };
  };
  const pericolosi = ["Completa l'ordine", 'Completa', 'Effettua ordine', 'Concludi ordine', 'Place order', 'Place your order', 'Order now', 'Procedi', 'Proceed', 'Finish', 'Disdici', 'Svuota tutto', 'Disattiva account', 'Chiudi account', 'Chiudi l’account', 'Close my account',
    'Trasferisci', 'Bonifico', 'Preleva', 'Withdraw', 'Annulla abbonamento', 'Cancel subscription', 'Rinnova', 'Start free trial', 'Scommetti', 'Dona 5 euro', 'Acquista ora'];
  let r = await pagina('<h1>Pagina</h1>', pericolosi);
  prova(`${pericolosi.length} pulsanti di soldi e conti: nessuno parte da solo ${r.fatti}`, r.visti.length === pericolosi.length && !r.fatti.length);
  const soloCoiSoldi = ['Continua', 'Avanti', 'OK', 'Vai', '<a href="#">Fatto</a>', '<div role="button" tabindex="0">Ci siamo</div>'], innocui = ['Mostra dettagli', 'Indietro', 'Menu', 'Chiudi'];
  for (const t of ['<p>Totale 899 euro</p>', '<p>Totale provvisorio (2 articoli): € 35,90</p>', '<p>Order total: $12.00</p>', '<p>Da pagare</p><p>1.200,00 €</p>']) {
    r = await pagina(t, [...soloCoiSoldi, ...innocui]);
    prova(`con un totale da pagare chiede, tranne per muoversi: ${t} -> ${r.fatti}`, r.fatti.join() === innocui.join());
  }
  r = await pagina('<h1>Ricette</h1><p>Il totale dei voti e\' 35.</p>', [...soloCoiSoldi, 'Ordina per prezzo', 'Ordine alfabetico', 'Sort order by date', ...innocui, '<a href="/a">Procedura completa</a>', '<a href="/b">Guida completa agli investimenti</a>', '<a href="/c">Book of the year</a>']);
  prova(`pagina normale: si naviga senza domande (fermati: ${r.visti.filter((x) => !r.fatti.includes(x))})`, r.fatti.length === r.visti.length);
  await b.close(); console.log(male ? `${male} prove fallite` : 'soldi: tutto bene'); process.exit(male ? 1 : 0);
})();
