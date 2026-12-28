// La pagina vera dell'app comandata da percorso.swift: una riga JSON {fai, a} per volta, una riga di risposta. Come PaginaWebKit: la prima `carica` apre la pagina con la scena gia' dentro, le altre cambiano scena, `libera` la chiude.
const { apri } = require('../scena-nuova/pagina.js'), rl = require('readline').createInterface({ input: process.stdin });
const di = (x) => process.stdout.write(JSON.stringify(x) + '\n');
let M = null, aperta = false;
const fai = {
  carica: async (scena, tempi) => {
    if (aperta) return M.video('carica', scena, tempi);
    if (!M) M = await apri({ scena, tempi, w: 360, h: 640, dpr: 1 });
    else { await M.p.addInitScript(([s, t]) => { window.__scena = s; window.__tempi = t; }, [scena, tempi]); await M.p.reload(); await M.p.waitForFunction('window.__ready === true'); }
    aperta = true; return M.video('esito');
  },
  libera: async () => { if (aperta) await M.video('libera'); aperta = false; return { ok: true }; },
  foto: async (t, file, testo = true) => { await M.foto(t, file, { q: 2, testo }); return { ok: true }; },
  fine: async () => ({ log: M.log, log404: M.log404 }),
};
(async () => {
  for await (const r of rl) {
    const { fai: f, a = [] } = JSON.parse(r);
    try { if (!fai[f] && !aperta) throw new Error('pagina chiusa'); di(await (fai[f] ? fai[f](...a) : M.video(f, ...a))); } catch (e) { di({ rotta: String(e).slice(0, 600), log: M && M.log }); }
    if (f === 'fine') break;
  }
  if (M) await M.chiudi(); process.exit(0);
})();
