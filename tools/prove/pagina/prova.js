// La pagina dei video della strada di prima (window.__spec) si apre con ogni look e disegna? Una variabile persa in un'unione qui si vede subito.
const P = require('../scena-nuova/pagina.js'); P.schermo?.();
const LOOK = ['documentary', 'cinematic', 'blueprint', 'nature', 'luxury', 'pastel', 'retro', 'synthwave'];
const shots = [
  { style: 'reveal', duration: 2, title: 'Il cervello', caption: 'Il tuo cervello lavora anche quando dormi.' },
  { style: 'city', duration: 2, title: '', caption: 'E come una citta con le luci sempre accese.' },
  { style: 'turntable', duration: 2, title: 'Fine', caption: 'Ecco perche il pianeta Terra gira.' }];
(async () => {
  let male = 0;
  for (const look of LOOK) {
    const g = await P.apri({ spec: { seed: 7, look, shots }, w: 180, h: 320 });
    const r = await g.p.evaluate(async () => {
      for (let i = 0; i < 300 && !(window.__errors || []).length && !(window.seek && window.__ready !== false); i++) await new Promise((k) => setTimeout(k, 100));
      const e = { errori: (window.__errors || []).map(String), seek: typeof window.seek };
      if (e.seek !== 'function') return e;
      const c = document.querySelector('canvas'); e.f = [0.8, 2.9, 5].map((t) => { window.seek(t); return c.toDataURL('image/png').length; });
      return e;
    }).catch((x) => ({ errori: [String(x)] }));
    await g.chiudi();
    const ok = r.seek === 'function' && !r.errori.length && new Set(r.f).size === 3 && Math.min(...r.f) > 3000 && !g.log.some((x) => /Error/.test(String(x)));
    if (!ok) male++; console.log(ok ? '  ok ' : ' NO  ', look, ok ? '' : JSON.stringify({ ...r, log: g.log }).slice(0, 400));
  }
  console.log(male ? `pagina: ${male} look non partono` : `pagina: tutti e ${LOOK.length} i look si aprono e disegnano`); process.exit(male ? 1 : 0);
})();
