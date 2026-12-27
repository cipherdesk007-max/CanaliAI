// Legge la pagina di un video YouTube cosi' come si vede (SapereBrowser.swift). Non clicca, non scarica, non chiama altri indirizzi: restituisce solo testo.
// E' il corpo di una funzione: il risultato e' un VideoGrezzo in JSON (Agents/CapireVideo.swift). Prove in tools/prove/sapere/pagina.js.
const pulito = s => (s || '').replace(/\s+/g, ' ').trim();
const vede = e => !!e && e.getClientRects().length > 0;
const secondi = s => { const p = (s || '').trim().split(':').map(Number); return p.length > 1 && p.length < 4 && p.every(n => Number.isFinite(n)) ? p.reduce((a, b) => a * 60 + b, 0) : null; };
const uno = (...q) => { for (const x of q) for (const e of document.querySelectorAll(x)) { const t = pulito(e.innerText || e.content); if (t) return t; } return ''; };
const v = { stato: 'ok', titolo: '', canale: '', descrizione: '', righe: [], capitoli: [], pulsante: false };
const corpo = pulito(document.body ? document.body.innerText : '').slice(0, 4000), casa = location.hostname;
if (/(^|\.)google\.[a-z.]+$/.test(casa) && /\/sorry\//.test(location.pathname) || document.querySelector('iframe[src*="recaptcha"],form#captcha-form') || /non sei un (robot|bot)|not a (robot|bot)/i.test(corpo)) v.stato = 'robot';
else if (casa.startsWith('consent.') || [...document.querySelectorAll('ytd-consent-bump-v2-lightbox, tp-yt-paper-dialog, [role=dialog]')].some(e => vede(e) && /cookie/i.test(e.innerText))) v.stato = 'consenso';
else if (casa.startsWith('accounts.')) v.stato = 'accesso';
else {
  v.titolo = uno('ytd-watch-metadata h1', '#title h1', 'h1.title', 'h1', 'meta[property="og:title"]').slice(0, 200);
  v.canale = uno('ytd-watch-metadata ytd-channel-name a', '#owner ytd-channel-name a', '#upload-info a', 'ytm-slim-owner-renderer .slim-owner-channel-name').slice(0, 100);
  // la descrizione tiene gli a capo: servono per i capitoli
  for (const q of ['ytd-text-inline-expander #expanded', 'ytd-text-inline-expander', '#description-inline-expander', '#description', 'ytm-expandable-video-description-body-renderer', 'meta[name=description]']) {
    const e = document.querySelector(q), t = e ? (e.innerText || e.content || '').trim() : '';
    if (t.length > v.descrizione.length) v.descrizione = t.slice(0, 6000);
  }
  const f = document.querySelector('video');
  if (f && Number.isFinite(f.duration) && f.duration > 0) v.durata = f.duration;
  else { const t = secondi(uno('.ytp-time-duration')); if (t) v.durata = t; }
  if (f && !f.paused) f.pause();                          // si legge, non si guarda
  for (const e of document.querySelectorAll('ytd-macro-markers-list-item-renderer')) {
    const s = secondi(pulito((e.querySelector('#time') || {}).innerText)), t = pulito((e.querySelector('h4') || {}).innerText);
    if (s !== null && t && !v.capitoli.some(x => x.s === s)) v.capitoli.push({ s, t: t.slice(0, 100) });
  }
  const riga = (s, t) => { t = pulito(t); if (s !== null && t && v.righe.length < 6000) v.righe.push({ s, t: t.slice(0, 400) }); };
  for (const e of document.querySelectorAll('ytd-transcript-segment-renderer')) riga(secondi((e.querySelector('.segment-timestamp') || {}).innerText), (e.querySelector('.segment-text, yt-formatted-string') || {}).innerText);
  if (!v.righe.length) for (const e of document.querySelectorAll('transcript-segment-view-model')) {
    // il pannello nuovo: la prima riga e' il minuto, il resto il testo
    const r = (e.innerText || '').split('\n').map(pulito).filter(Boolean), i = r.findIndex(x => secondi(x) !== null);
    if (i >= 0) riga(secondi(r[i]), r.slice(i + 1).join(' '));
  }
  v.pulsante = [...document.querySelectorAll('button, [role=button]')].some(e => vede(e) && /^(mostra trascrizione|show transcript)$/i.test(pulito(e.innerText || e.getAttribute('aria-label'))));
  if (/accedi per confermare|sign in to confirm/i.test(corpo)) v.stato = /robot|bot/i.test(corpo) ? 'robot' : 'accesso';
  else if (/(video (non (e['’]|è) (piu['’]?|più)? ?disponibile|unavailable|isn['’]t available)|video privato|private video|(e['’]|è) stato rimosso)/i.test(corpo) && !v.righe.length && !f) v.stato = 'assente';
  else if (!v.titolo) v.stato = 'vuota';
}
return JSON.stringify(v);
