// Il mini pc del laboratorio, dentro il Worker. Prima toglie tutto quello che serve a uscire (rete, file, messaggi, altri Worker),
// poi mette le nostre funzioni. Il programmino viene attaccato qui sotto, chiuso in programmino(() => {...}), e definisce fai(d) oppure disegna(p, t, d).
(() => {
  'use strict';
  const G = globalThis, manda = G.postMessage.bind(G), ascolta = G.addEventListener.bind(G), Lettore = G.FileReaderSync, Tela = G.OffscreenCanvas;
  const { stringify, parse } = JSON, ora0 = Date;
  const log = [], RAM = 128 * 1048576; let spesa = 0, seme = 7;

  // ---- 1. quello che resta: il linguaggio e basta. Tutto il resto sparisce, anche i nomi che inventeranno domani.
  const RESTA = new Set(('globalThis self Object Function Array Number String Boolean Symbol BigInt Math JSON Date RegExp Map Set WeakMap WeakSet WeakRef Promise Proxy Reflect Iterator Intl Error AggregateError EvalError RangeError ReferenceError SyntaxError TypeError URIError SuppressedError DisposableStack AsyncDisposableStack ' +
    'ArrayBuffer DataView Int8Array Uint8Array Uint8ClampedArray Int16Array Uint16Array Int32Array Uint32Array Float16Array Float32Array Float64Array BigInt64Array BigUint64Array NaN Infinity undefined parseInt parseFloat isNaN isFinite encodeURI encodeURIComponent decodeURI decodeURIComponent escape unescape eval ' +
    'Path2D TextEncoder TextDecoder atob btoa structuredClone constructor toString toLocaleString valueOf hasOwnProperty isPrototypeOf propertyIsEnumerable console __proto__ __defineGetter__ __defineSetter__ __lookupGetter__ __lookupSetter__').split(' '));
  for (let o = G; o && o !== Object.prototype; o = Object.getPrototypeOf(o)) for (const k of Object.getOwnPropertyNames(o)) if (!RESTA.has(k)) {
    try { Object.defineProperty(o, k, { value: undefined, writable: false, configurable: false }); } catch { try { o[k] = undefined; } catch { /* costante del sistema */ } }
  }
  const metti = (nome, valore) => { try { Object.defineProperty(G, nome, { value: valore, writable: true, configurable: true }); } catch { /* resta quello di prima */ } };

  // ---- 2. memoria contata per gli array grandi: un errore chiaro prima che il telefono chiuda la pagina
  const conta = (byte) => { spesa += byte; if (spesa > RAM || !(byte >= 0)) { const e = new RangeError('troppa memoria: massimo 128 MB'); e.memoria = true; throw e; } };
  const lungo = (a, passo) => (typeof a[0] === 'number' ? a[0] * passo : a[0] && Number.isFinite(a[0].length) ? a[0].length * passo : 0);
  for (const k of ['ArrayBuffer', 'Int8Array', 'Uint8Array', 'Uint8ClampedArray', 'Int16Array', 'Uint16Array', 'Int32Array', 'Uint32Array', 'Float16Array', 'Float32Array', 'Float64Array', 'BigInt64Array', 'BigUint64Array']) {
    const V = G[k]; if (V) G[k] = new Proxy(V, { construct(v, a, n) { conta(lungo(a, v.BYTES_PER_ELEMENT || 1)); return Reflect.construct(v, a, n); } });
  }
  { const V = Array, c = (a) => { if (a.length === 1 && typeof a[0] === 'number') conta(a[0] * 8); }; G.Array = new Proxy(V, { construct(v, a, n) { c(a); return Reflect.construct(v, a, n); }, apply(v, t, a) { c(a); return Reflect.apply(v, t, a); } }); }
  { const r = String.prototype.repeat; String.prototype.repeat = function (n) { conta(String(this).length * n * 2); return r.call(this, n); }; }

  // ---- 3. niente caso e niente orologio: stessi dati, stesso risultato
  let adesso = 0;
  Math.random = () => { seme = (seme * 1664525 + 1013904223) >>> 0; return seme / 4294967296; };
  G.Date = new Proxy(ora0, { construct(v, a, n) { return Reflect.construct(v, a.length ? a : [adesso], n); }, apply() { return new ora0(adesso).toString(); } });
  ora0.now = () => adesso;
  metti('console', Object.fromEntries(['log', 'info', 'warn', 'error', 'debug'].map((k) => [k, (...a) => { if (log.length < 20) log.push(a.map((x) => { try { return typeof x === 'string' ? x : stringify(x); } catch { return String(x); } }).join(' ').slice(0, 200)); }])));

  // ---- 4. la libreria
  const N = (x) => (typeof x === 'number' ? x : numero(x)), lista = (l) => { if (!Array.isArray(l)) throw new TypeError('serve una lista, e invece e\' ' + (l === undefined ? 'vuoto (undefined): controlla i nomi dei campi di d' : typeof l)); return l; };
  const L = {
    // numeri
    numero, somma: (l) => lista(l).reduce((a, b) => a + N(b), 0),
    media: (l) => (lista(l).length ? L.somma(l) / l.length : 0),
    mediana: (l) => { const o = lista(l).map(N).sort((a, b) => a - b), m = o.length >> 1; return !o.length ? 0 : o.length % 2 ? o[m] : (o[m - 1] + o[m]) / 2; },
    minimo: (l) => lista(l).reduce((a, b) => Math.min(a, N(b)), Infinity), massimo: (l) => lista(l).reduce((a, b) => Math.max(a, N(b)), -Infinity),
    arrotonda: (x, cifre = 0) => { const s = N(x), e = 10 ** cifre; return Math.sign(s) * Math.round(Math.abs(s) * e + 1e-9) / e; },
    percento: (parte, totale) => (N(totale) ? (N(parte) / N(totale)) * 100 : 0),
    formatta: (x, cifre) => { const v = L.arrotonda(x, cifre ?? 2), [i, d] = (cifre === undefined ? String(Math.abs(v)) : Math.abs(v).toFixed(cifre)).split('.'); return (v < 0 ? '-' : '') + i.replace(/\B(?=(\d{3})+(?!\d))/g, '.') + (d ? ',' + d : ''); },
    limita: (x, a, b) => Math.min(b, Math.max(a, x)), porta: (x, a, b, c, d) => c + ((x - a) / (b - a || 1)) * (d - c),
    // testo
    pulisci: (t) => String(t).replace(/\s+/g, ' ').trim(), parole: (t) => String(t).match(/[\p{L}\p{N}]+/gu) || [],
    frasi: (t) => L.pulisci(t).match(/[^.!?]+(?:[.!?]+(?=\s|$)|[.!?]+(?=\S)[^.!?]*)*[.!?]*/g)?.map((x) => x.trim()).filter(Boolean) || [],
    righe: (t) => String(t).split(/\r?\n/).map((x) => x.trim()).filter(Boolean), maiuscola: (t) => String(t).charAt(0).toUpperCase() + String(t).slice(1),
    aCapo: (t, n) => { const o = []; let r = ''; for (const w of L.pulisci(t).split(' ')) { if (r && (r + ' ' + w).length > n) { o.push(r); r = w; } else r = r ? r + ' ' + w : w; } if (r) o.push(r); return o; },
    quante: (l) => { const o = {}; for (const x of lista(l)) o[x] = (Object.hasOwn(o, x) ? o[x] : 0) + 1; return o; }, unici: (l) => [...new Set(lista(l))],
    // tabelle: liste di oggetti
    // un campo fra virgolette puo' contenere il separatore e anche andare a capo
    leggiTabella: (t) => {
      const x = String(t).replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n').replace(/^\s*\n/, ''), testa = x.split('\n')[0].replace(/"[^"]*"/g, ''), s = [';', '\t', ','].find((c) => testa.includes(c)) || ';', r = []; let v = '', q = false, o = [];
      const campo = () => { o.push(v.trim()); v = ''; }, fine = () => { campo(); if (o.some(Boolean)) r.push(o); o = []; };
      for (let i = 0; i < x.length; i++) { const c = x[i]; if (c === '"' && (q || !v.trim())) { if (q && x[i + 1] === '"') { v += '"'; i++; } else q = !q; } else if (c === s && !q) campo(); else if (c === '\n' && !q) fine(); else v += c; } fine();
      const h = r[0] || []; return r.slice(1).map((g) => Object.fromEntries(h.map((k, i) => [k, g[i] ?? ''])));
    },
    scriviTabella: (l, s = ';') => { const h = [...new Set(lista(l).flatMap((r) => Object.keys(r || {})))], v = (x) => { const y = String(x ?? ''); return y.includes(s) || /["\n]/.test(y) ? '"' + y.replace(/"/g, '""') + '"' : y; }; return [h, ...l.map((r) => h.map((k) => r[k]))].map((r) => r.map(v).join(s)).join('\n'); },
    ordina: (l, chiave, alContrario = false) => { const f = (r) => (chiave == null ? r : typeof chiave === 'function' ? chiave(r) : r[chiave]), n = (x) => (typeof x === 'number' ? x : /^\s*-?\d[\d.,]*\s*$/.test(x) ? numero(x) : NaN); return [...lista(l)].sort((a, b) => { const x = f(a), y = f(b), i = n(x), j = n(y), r = Number.isFinite(i) && Number.isFinite(j) ? i - j : String(x).localeCompare(String(y), 'it'); return alContrario ? -r : r; }); },
    raggruppa: (l, chiave) => { const o = {}; for (const r of lista(l)) { const k = typeof chiave === 'function' ? chiave(r) : r[chiave]; (Object.hasOwn(o, k) ? o[k] : (o[k] = [])).push(r); } return o; }, colonna: (l, chiave) => lista(l).map((r) => r[chiave]),
    // movimento: t va da 0 a 1
    sali: (t, da = 0, a = 1) => { const k = L.limita((t - da) / (a - da || 1e-9), 0, 1); return k * k * (3 - 2 * k); }, vai: (t, da, a) => da + (a - da) * L.limita(t, 0, 1),
    onda: (t, giri = 1) => Math.sin(t * giri * Math.PI * 2), rimbalza: (t) => Math.abs(Math.sin(t * Math.PI * 3)) * (1 - L.limita(t, 0, 1)),
    caso: (n) => { const x = Math.sin((n + 1) * 127.1) * 43758.5453; return x - Math.floor(x); },
    // sottotitoli: [{da, a, testo}] in secondi
    sottotitoli: (t, durata, massimo = 6) => { const p = L.pulisci(t).split(' ').filter(Boolean), g = []; let r = []; for (const w of p) { r.push(w); if (r.length >= massimo || /[.!?;:]$/.test(w)) { g.push(r.join(' ')); r = []; } } if (r.length) g.push(r.join(' ')); const tot = g.reduce((a, x) => a + x.length, 0) || 1; let s = 0; return g.map((x) => { const da = s; s += (x.length / tot) * durata; return { da: L.arrotonda(da, 2), a: L.arrotonda(s, 2), testo: x }; }); },
    scriviSrt: (l) => lista(l).map((r, i) => `${i + 1}\n${srt(r.da)} --> ${srt(r.a)}\n${r.testo}\n`).join('\n'),
    leggiSrt: (t) => String(t).replace(/\r/g, '').split(/\n{2,}/).map((b) => { const m = b.match(/(\d+):(\d+):(\d+)[,.](\d+)\s*-->\s*(\d+):(\d+):(\d+)[,.](\d+)[^\n]*\n([\s\S]*)/); if (!m) return null; const s = (i) => +m[i] * 3600 + +m[i + 1] * 60 + +m[i + 2] + +('0.' + m[i + 3]); return { da: s(1), a: s(5), testo: L.pulisci(m[9]) }; }).filter(Boolean),
    sposta: (l, secondi) => lista(l).map((r) => ({ ...r, da: Math.max(0, L.arrotonda(r.da + secondi, 3)), a: Math.max(0, L.arrotonda(r.a + secondi, 3)) })),
    tempo: (s) => { const v = Math.max(0, Math.round(N(s))), h = Math.floor(v / 3600), m = Math.floor(v / 60) % 60, d = (x) => String(x).padStart(2, '0'); return h ? `${h}:${d(m)}:${d(v % 60)}` : `${m}:${d(v % 60)}`; },
  };
  function numero(x) { if (typeof x === 'number') return x; let s = String(x).replace(/\u2212/g, '-').replace(/[^\d.,-]/g, ''); const v = s.lastIndexOf(','), p = s.lastIndexOf('.'); if (v >= 0 && p >= 0) s = v > p ? s.replace(/\./g, '').replace(',', '.') : s.replace(/,/g, ''); else if (v >= 0) s = s.indexOf(',') === v ? s.replace(',', '.') : s.replace(/,/g, ''); else if (/^-?[1-9]\d{0,2}(\.\d{3})+$/.test(s)) s = s.replace(/\./g, ''); const n = parseFloat(s); if (!Number.isFinite(n)) throw new TypeError('"' + String(x).slice(0, 40) + '" non e\' un numero'); return n; }
  function srt(s) { const m = Math.max(0, Math.round(s * 1000)), d = (x, n = 2) => String(x).padStart(n, '0'); return `${d(Math.floor(m / 3600000))}:${d(Math.floor(m / 60000) % 60)}:${d(Math.floor(m / 1000) % 60)},${d(m % 1000, 3)}`; }
  for (const k in L) metti(k, L[k]);

  // ---- 5. il pennello: coordinate sempre 1080 di larghezza (1920 di altezza in verticale), le scritte non escono mai di lato
  const COLORI = ['#4cc9f0', '#f72585', '#ffd166', '#06d6a0', '#b388ff', '#ff9f1c', '#8ecae6', '#ef476f'];
  function pennello(x, W, H, nota) {
    const testo = (s) => `700 ${s}px -apple-system, "Helvetica Neue", Arial, sans-serif`, n = (v, chi) => { if (!Number.isFinite(v)) throw new TypeError(`${chi}: una misura non e' un numero (${v})`); return v; };
    const scatola = (o) => ({ x: o.x ?? 90, y: o.y ?? H * 0.3, l: o.larghezza ?? W - 180, a: o.altezza ?? H * 0.4, k: L.limita(o.cresce ?? 1, 0, 1), col: o.colore, nomi: o.nomi || [] });
    const p = {
      ctx: x, larghezza: W, altezza: H, colori: COLORI,
      sfondo(a = '#0b1020', b) { let f = a; if (b) { f = x.createLinearGradient(0, 0, 0, H); f.addColorStop(0, a); f.addColorStop(1, b); } x.save(); x.fillStyle = f; x.fillRect(0, 0, W, H); x.restore(); },
      cerchio(cx, cy, r, col = COLORI[0]) { x.save(); x.beginPath(); x.arc(n(cx, 'cerchio'), n(cy, 'cerchio'), Math.max(0, n(r, 'cerchio')), 0, Math.PI * 2); x.fillStyle = col; x.fill(); x.restore(); },
      rettangolo(rx, ry, l, a, col = COLORI[0], tondo = 0) { x.save(); x.beginPath(); x.roundRect(n(rx, 'rettangolo'), n(ry, 'rettangolo'), n(l, 'rettangolo'), n(a, 'rettangolo'), Math.min(tondo, Math.abs(l) / 2, Math.abs(a) / 2)); x.fillStyle = col; x.fill(); x.restore(); },
      linea(punti, col = COLORI[0], spessore = 8, piena = false) { x.save(); x.beginPath(); lista(punti).forEach((q, i) => { const [a, b] = Array.isArray(q) ? q : [q.x, q.y]; x[i ? 'lineTo' : 'moveTo'](n(a, 'linea'), n(b, 'linea')); }); x.lineJoin = x.lineCap = 'round'; x.lineWidth = spessore; if (piena) { x.closePath(); x.fillStyle = col; x.fill(); } else { x.strokeStyle = col; x.stroke(); } x.restore(); },
      scritta(t, tx = W / 2, ty = H / 2, grandezza = 72, col = '#ffffff', lato = 'centro') {
        const s = String(t ?? ''); if (!s.trim()) return; n(tx, 'scritta'); n(ty, 'scritta'); let g = Math.max(24, grandezza), r = [s]; const posto = Math.max(200, (lato === 'centro' ? 2 * Math.min(tx, W - tx) : lato === 'destra' ? tx : W - tx) - 80);
        x.save(); x.font = testo(g); if (x.measureText(s).width > posto) { while (g > Math.max(36, grandezza * 0.6) && x.measureText(s).width > posto) { g -= 2; x.font = testo(g); } r = []; let v = ''; for (const w of s.split(/\s+/)) { if (v && x.measureText(v + ' ' + w).width > posto) { r.push(v); v = w; } else v = v ? v + ' ' + w : w; } r.push(v); while (g > 24 && r.some((q) => x.measureText(q).width > posto)) { g -= 2; x.font = testo(g); } }
        x.textAlign = lato === 'centro' ? 'center' : lato === 'destra' ? 'right' : 'left'; x.textBaseline = 'middle'; x.fillStyle = col; const y0 = ty - ((r.length - 1) * g * 1.15) / 2; r.forEach((q, i) => x.fillText(q, tx, y0 + i * g * 1.15));
        nota(s, x.globalAlpha > 0.05 && y0 - g / 2 >= 0 && y0 + (r.length - 0.5) * g * 1.15 <= H && r.every((q) => { const m = x.measureText(q).width, a = lato === 'centro' ? tx - m / 2 : lato === 'destra' ? tx - m : tx; return a >= -2 && a + m <= W + 2; })); x.restore();
      },
      barre(valori, o = {}) { const b = scatola(o), v = lista(valori).map(N), m = Math.max(1e-9, ...v), q = b.l / v.length; v.forEach((k, i) => { const h = (Math.max(0, k) / m) * b.a * b.k; p.rettangolo(b.x + q * (i + 0.14), b.y + b.a - h, q * 0.72, h, b.col || COLORI[i % 8], 14); p.scritta(L.formatta(k), b.x + q * (i + 0.5), b.y + b.a - h - 40, Math.min(56, q * 0.4)); if (b.nomi[i] != null) p.scritta(b.nomi[i], b.x + q * (i + 0.5), b.y + b.a + 50, Math.min(48, q * 0.32)); }); },
      linee(valori, o = {}) { const b = scatola(o), v = lista(valori).map(N), m = Math.max(...v), z = Math.min(0, ...v), q = b.l / Math.max(1, v.length - 1), P = v.map((k, i) => [b.x + q * i, b.y + b.a - ((k - z) / (m - z || 1)) * b.a]), f = b.k * (v.length - 1), i = Math.floor(f), c = P.slice(0, i + 1); if (P[i + 1]) c.push([L.vai(f - i, P[i][0], P[i + 1][0]), L.vai(f - i, P[i][1], P[i + 1][1])]); p.linea([[b.x, b.y + b.a], [b.x + b.l, b.y + b.a]], '#5b6478', 4); p.linea(c, b.col || COLORI[0], 12); const e = c[c.length - 1]; p.cerchio(e[0], e[1], 18, '#ffffff'); v.forEach((k, j) => { if (j <= f) p.scritta(L.formatta(k), P[j][0], P[j][1] - 55, Math.min(48, q * 0.4)); }); b.nomi.forEach((k, j) => p.scritta(k, b.x + q * j, b.y + b.a + 50, Math.min(44, q * 0.4))); },
      torta(valori, o = {}) { const b = scatola(o), v = lista(valori).map(N), s = L.somma(v) || 1, r = Math.min(b.l, b.a) / 2, cx = b.x + b.l / 2, cy = b.y + b.a / 2; let a = -Math.PI / 2; v.forEach((k, i) => { const w = (k / s) * Math.PI * 2 * b.k; x.save(); x.beginPath(); x.moveTo(cx, cy); x.arc(cx, cy, r, a, a + w); x.closePath(); x.fillStyle = COLORI[i % 8]; x.fill(); x.restore(); if (k / s > 0.04) p.scritta(b.nomi[i] ?? L.formatta((k / s) * 100, 0) + '%', cx + Math.cos(a + w / 2) * r * 0.62, cy + Math.sin(a + w / 2) * r * 0.62, 44); a += w; }); },
    };
    return p;
  }

  // ---- 6. il giro: arriva UNA richiesta, parte UNA risposta
  const riga = (e, righe) => { for (const m of String((e && e.stack) || '').matchAll(/:(\d+):\d+\)?\s*$/gm)) if (+m[1] > righe) return +m[1] - righe; return 0; };
  function sano(v, dove = 'risultato', giri = { n: 0 }) { // niente NaN, funzioni o vuoti nascosti: JSON li trasformerebbe in null senza dirlo
    if (++giri.n > 100000) throw Object.assign(new RangeError('risultato troppo grande'), { grande: true });
    if (typeof v === 'number' && !Number.isFinite(v)) throw new TypeError(`${dove} vale ${v}: c'e' un conto senza numero (campo che manca, o divisione per zero)`);
    if (v === undefined) throw new TypeError(`${dove} e' vuoto (undefined): manca un return, o il nome di un campo e' sbagliato`);
    if (typeof v === 'function' || typeof v === 'symbol' || typeof v === 'bigint') throw new TypeError(`${dove} non e' un dato: usa numeri, testo, liste o oggetti`);
    if (v && typeof v === 'object') { if (typeof v.then === 'function') throw new TypeError(`${dove}: niente Promise`); for (const k of Object.keys(v)) sano(v[k], dove === 'risultato' ? 'risultato.' + k : dove + '.' + k, giri); }
  }
  let programma = null; metti('programmino', (f) => { if (!programma) programma = f; });
  ascolta('message', async (ev) => {
    const q = ev.data; adesso = q.ora;
    const rotto = (e) => manda(stringify({ ok: false, tipo: e && e.memoria ? 'memoria' : e && e.grande ? 'grande' : e && e.manca ? 'manca' : 'errore', errore: String((e && e.name && e.name !== 'Error' ? e.name + ': ' : '') + ((e && e.message) || e)).slice(0, 400), riga: riga(e, q.righe), log }));
    const manca = (c) => Object.assign(new Error(c), { manca: true });
    try {
      const scritto = programma();
      if (!q.disegno) {
        const { fai: f } = scritto; if (!f) throw manca('manca la funzione: scrivi function fai(d) { ... return ... }');
        const v = await f(parse(q.dati)); sano(v); const s = stringify(v);
        if (s.length > 200000) throw Object.assign(new RangeError('risultato troppo grande: ' + s.length + ' caratteri, massimo 200000'), { grande: true });
        return manda(stringify({ ok: true, valore: s, log }));
      }
      const { disegna: f } = scritto; if (!f) throw manca('manca la funzione: scrivi function disegna(p, t, d) { ... }');
      const W = q.larghezza, H = q.altezza, w = Math.round(W * q.scala), h = Math.round(H * q.scala), dentro = new Map(), immagini = [], segni = []; let vuote = 0;
      const uno = async (t, tieni) => {
        const c = new Tela(w, h), x = c.getContext('2d', { willReadFrequently: true }); if (!q.trasparente) { x.fillStyle = '#0b1020'; x.fillRect(0, 0, w, h); } x.scale(q.scala, q.scala); seme = 7; spesa = 0;
        await f(pennello(x, W, H, (s, ok) => { if (dentro.size < 60 || dentro.has(s)) dentro.set(s, dentro.get(s) || ok); }), t, parse(q.dati));
        const d = new Uint32Array(x.getImageData(0, 0, w, h).data.buffer); let s = 2166136261, piatta = true; for (let i = 0; i < d.length; i++) { if (d[i] !== d[0]) piatta = false; s = Math.imul(s ^ d[i], 16777619); }
        if (tieni) { if (piatta) vuote++; segni.push(s); immagini.push(new Lettore().readAsDataURL(await c.convertToBlob(q.trasparente ? { type: 'image/png' } : { type: 'image/jpeg', quality: 0.9 }))); }
        c.width = c.height = 1; return s;
      };
      for (const t of q.tempi) await uno(t, true);
      // lo stesso istante, chiesto all'indietro, deve dare la stessa immagine: il movimento dipende solo da t
      let stabile = true; for (const i of q.tempi.length > 1 ? [q.tempi.length - 1, q.tempi.length >> 1, 0] : [0]) if ((await uno(q.tempi[i], false)) !== segni[i]) stabile = false;
      manda(stringify({ ok: true, immagini, log, misure: { vuote, diverse: new Set(segni).size, stabile, scritte: [...dentro.keys()], fuori: [...dentro].filter((e) => !e[1]).map((e) => e[0]) } }));
    } catch (e) { rotto(e); }
  });
})();
