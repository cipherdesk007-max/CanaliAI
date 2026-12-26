// L'immagine che si sta guardando nel browser: la piu' grande fra quelle visibili, con quello che la pagina dichiara SU DI LEI.
// Corpo di funzione eseguito da AgentBrowser.immagineVista nel mondo isolato (come browser-agent.js). Legge soltanto: non clicca, non carica, non manda.
// Qui non si decide niente: tutto cio' che esce e' un dato non fidato, la licenza la giudica ImmagineDalWeb.swift.
const corto = (s, n) => String(s == null ? '' : typeof s === 'object' ? s.name || s['@id'] || s.url || '' : s).replace(/\s+/g, ' ').trim().slice(0, n);
const intero = (u) => { try { return u ? new URL(corto(u, 2000), document.baseURI).href : ''; } catch (_) { return ''; } };
const vista = (e) => {
  const r = e.getBoundingClientRect(), w = Math.min(r.right, innerWidth) - Math.max(r.left, 0), h = Math.min(r.bottom, innerHeight) - Math.max(r.top, 0);
  if (w < 80 || h < 80 || e.naturalWidth < 200 || e.naturalHeight < 200) return 0;
  if (getComputedStyle(e).visibility !== 'visible' || (e.checkVisibility && !e.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true }))) return 0;
  return w * h;
};
let img = null, piu = 0;
for (const e of [...document.images].slice(0, 3000)) { const v = vista(e); if (v > piu) { piu = v; img = e; } }
if (!img) return null;

// licenza scritta accanto: solo dentro al riquadro di questa immagine, e solo se il riquadro ne contiene una sola
const riquadro = img.closest('figure,[itemtype*="ImageObject"]'), suo = riquadro && riquadro.querySelectorAll('img').length === 1 ? riquadro : null;
const licenze = suo ? [...suo.querySelectorAll('a[rel~="license"],link[rel~="license"],[itemprop="license"],a[href*="creativecommons.org/"]')].slice(0, 6).map((a) => intero(a.href || a.getAttribute('content') || a.textContent)) : [];

// schede ImageObject (schema.org) con una licenza
const schede = [];
let nodi = 0;
const gira = (x, giu) => {
  if (!x || typeof x !== 'object' || giu > 8 || ++nodi > 4000 || schede.length >= 40) return;
  if (Array.isArray(x)) { for (const y of x) gira(y, giu + 1); return; }
  const tipi = [].concat(x['@type'] || []).map(String);
  if (tipi.some((t) => /(ImageObject|Photograph)$/.test(t)) && x.license) {
    const chi = [].concat(x.creator || x.author || [])[0];
    for (const f of [x.contentUrl, x.url, x.thumbnailUrl].flat().filter((f) => typeof f === 'string').slice(0, 4)) {
      schede.push({ file: intero(f), licenza: intero([].concat(x.license).map((l) => corto(l, 400))[0]), autore: corto(chi, 120), titolo: corto(x.name || x.caption, 160), nota: corto([corto(x.creditText, 200), corto(x.copyrightNotice, 200)].join(' '), 400) });
    }
  }
  for (const k of Object.keys(x).slice(0, 200)) gira(x[k], giu + 1);
};
for (const s of [...document.querySelectorAll('script[type="application/ld+json"]')].slice(0, 20)) {
  if (s.textContent.length > 400000) continue;
  try { gira(JSON.parse(s.textContent), 0); } catch (_) {}
}
const link = img.closest('a[href]');
return JSON.stringify({
  pagina: location.href.slice(0, 2000), titolo: corto(document.title, 200), src: intero(img.currentSrc || img.src), alt: corto(img.alt, 200),
  didascalia: corto(suo && suo.textContent, 400), collegamento: link ? intero(link.href) : '', larga: img.naturalWidth, alta: img.naturalHeight, licenze, schede,
});
