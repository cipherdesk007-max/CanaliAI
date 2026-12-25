// Copertine dei video: l'app carica questo file nella pagina della scena (scene.bundle.js) quando l'AI e' gia' uscita dalla memoria.
//   window.__copertina.fai({ righe: ['NOVE CERVELLI'], stile: 'fianco', scena: 0, larghezza: 1280, altezza: 720, seme: 3 })
//     -> { jpg: 'data:image/jpeg;base64,...', punti: 0...100, misure: {...}, difetti: [...] }
// Il soggetto e' quello 3D della scena, disegnato di nuovo e inquadrato da vicino; il resto e' un canvas 2D. Tutto e' misurato sui
// pixel veri: niente AI e niente caso, stesso ingresso = stessa immagine.
// Idea della misura sui pixel (saturazione, bordi, zona del soggetto): smartcrop.js di Jonas Wagner, MIT. Codice scritto da capo.
(() => {
  const S = window.__studio; if (!S) { window.__copertina = null; return; }
  const { THREE, renderer, scene, camera, stage, shots, look: L } = S, P = L.P;

  // ---------------------------------------------------------------- colori
  const lin = (v) => { v /= 255; return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; };
  const lum = (r, g, b) => 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b), ratio = (a, b) => (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
  const rgb = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16)), lumHex = (h) => lum(...rgb(h));
  const mix = (a, b, k) => '#' + rgb(a).map((v, i) => Math.round(v + (rgb(b)[i] - v) * k).toString(16).padStart(2, '0')).join('');
  const hue = (h) => { const [r, g, b] = rgb(h).map((v) => v / 255), M = Math.max(r, g, b), d = M - Math.min(r, g, b); if (!d) return 0; return ((M === r ? ((g - b) / d + 6) % 6 : M === g ? (b - r) / d + 2 : (r - g) / d + 4) * 60); };
  const vivid = (h, s = 0.92, l = 0.5) => { const H = hue(h), f = (n) => { const k = (n + H / 30) % 12; return Math.round(255 * (l - s * Math.min(l, 1 - l) * Math.max(-1, Math.min(k - 3, 9 - k, 1)))).toString(16).padStart(2, '0'); }; return '#' + f(0) + f(8) + f(4); };
  const INK = '#0b0d14', PAPER = '#ffffff';
  /** L'accento che stacca di piu' da un colore; se nessuno basta, giallo o bianco. */
  const accentOn = (bg, min = 4.5) => [vivid(P.a, 0.95, 0.56), vivid(P.b, 0.95, 0.56), P.a, P.b, '#ffd21f', PAPER, INK].find((c) => ratio(lumHex(c), lumHex(bg)) >= min) || PAPER;

  // caratteri grossi gia' presenti su iOS (nomi PostScript); fuori dall'iPhone vale il primo che c'e'
  const HEAVY = '"HelveticaNeue-CondensedBlack", "AvenirNextCondensed-Heavy", Anton, "Archivo Black", "Inter Display Black", Inter, "Helvetica Neue", Arial, sans-serif';
  const FONT = { pastel: 'ui-rounded, "SFRounded-Black", "ArialRoundedMTBold", ' + HEAVY, synthwave: '"Futura-CondensedExtraBold", ' + HEAVY, luxury: '"Georgia-Bold", Georgia, "DejaVu Serif", serif', blueprint: '"AvenirNextCondensed-Heavy", ' + HEAVY, cinematic: '"AvenirNextCondensed-Heavy", ' + HEAVY, nature: '"AvenirNext-Heavy", ' + HEAVY }[L.name] || HEAVY;
  let carattere = FONT;   // le parole lunghissime usano sempre quello stretto: con le grazie in piccolo non si leggono

  const tela = (w, h) => { const c = document.createElement('canvas'); c.width = w; c.height = h; return c; };
  const penna = (c) => c.getContext('2d', { willReadFrequently: true });

  // ---------------------------------------------------------------- la scena 3D, da vicino
  const istante = (s) => s.start + s.duration * (s.istante || (s.style === 'flythrough' ? 0.82 : 0.6));
  /** Sagoma del soggetto: bianco su nero, stessa inquadratura dell'ultimo seek. */
  function sagoma(eroe) {
    const bg = scene.background, tm = renderer.toneMapping, ov = scene.overrideMaterial, sh = renderer.shadowMap.autoUpdate, fog = scene.fog, linee = [];
    eroe.traverse((o) => { o.layers.enable(1); if ((o.isLine || o.isLineSegments2 || o.isLineSegments || (o.material && o.material.blending === THREE.AdditiveBlending)) && o.visible) { linee.push(o); o.visible = false; } });
    const m = new THREE.MeshBasicMaterial({ color: 0xffffff, side: THREE.DoubleSide, fog: false });
    scene.background = null; scene.fog = null; scene.overrideMaterial = m; renderer.toneMapping = THREE.NoToneMapping; renderer.shadowMap.autoUpdate = false; camera.layers.set(1);
    renderer.setRenderTarget(null); renderer.setClearColor(0x000000, 1); renderer.clear(); renderer.render(scene, camera);
    const c = tela(renderer.domElement.width >> 1, renderer.domElement.height >> 1); penna(c).drawImage(renderer.domElement, 0, 0, c.width, c.height);
    scene.background = bg; scene.fog = fog; scene.overrideMaterial = ov; renderer.toneMapping = tm; renderer.shadowMap.autoUpdate = sh; camera.layers.set(0); m.dispose();
    linee.forEach((o) => { o.visible = true; }); eroe.traverse((o) => o.layers.disable(1));
    return c;
  }
  function riquadro(c) {
    const w = 192, h = Math.round((192 * c.height) / c.width), t = tela(w, h), x = penna(t); x.drawImage(c, 0, 0, w, h);
    const d = x.getImageData(0, 0, w, h).data; let x0 = w, y0 = h, x1 = -1, y1 = -1, n = 0;
    for (let i = 0, j = 0; j < h; j++) for (let k = 0; k < w; k++, i += 4) if (d[i] > 90) { n++; if (k < x0) x0 = k; if (k > x1) x1 = k; if (j < y0) y0 = j; if (j > y1) y1 = j; }
    return n < 12 ? null : { x: x0 / w, y: y0 / h, w: (x1 - x0 + 1) / w, h: (y1 - y0 + 1) / h };
  }
  /** Mette il soggetto dove vuole l'impaginazione: `dove` = centro e ingombro massimo, in frazioni dell'immagine. */
  function inquadra(s, dove) {
    const t = istante(s); window.__taglio = { x: 0, y: 0, w: 1, h: 1 }; window.seek(t);
    if (!s.eroe) { window.__taglio = null; window.seek(t); return null; }
    let b = riquadro(sagoma(s.eroe));
    // soggetto tagliato dal bordo: si guarda piu' largo e si rimisura
    if (b && (b.x < 0.01 || b.y < 0.01 || b.x + b.w > 0.99 || b.y + b.h > 0.99)) { const z = 2.2; window.__taglio = { x: 0.5 - z / 2, y: 0.5 - z / 2, w: z, h: z }; window.seek(t); const q = riquadro(sagoma(s.eroe)); if (q) b = { x: 0.5 - z / 2 + q.x * z, y: 0.5 - z / 2 + q.y * z, w: q.w * z, h: q.h * z }; }
    if (!b) { window.__taglio = null; window.seek(t); return null; }
    const k = Math.max(b.w / dove.w, b.h / dove.h); window.__taglio = { x: b.x + b.w / 2 - dove.x * k, y: b.y + b.h / 2 - dove.y * k, w: k, h: k };
    window.seek(t); return s.eroe;
  }
  const foto = () => { const c = tela(renderer.domElement.width, renderer.domElement.height); c.getContext('2d').drawImage(renderer.domElement, 0, 0); return c; };
  /** Bianco -> opaco: la sagoma diventa una maschera da usare per ritagliare. */
  function maschera(c, w, h) {
    const m = tela(w, h), x = penna(m); x.imageSmoothingQuality = 'high'; x.drawImage(c, 0, 0, w, h);
    const im = x.getImageData(0, 0, w, h), d = im.data; for (let i = 0; i < d.length; i += 4) { d[i + 3] = d[i]; d[i] = d[i + 1] = d[i + 2] = 255; } x.putImageData(im, 0, 0); return m;
  }
  const tinta = (m, col) => { const c = tela(m.width, m.height), x = c.getContext('2d'); x.drawImage(m, 0, 0); x.globalCompositeOperation = 'source-in'; x.fillStyle = col; x.fillRect(0, 0, c.width, c.height); return c; };

  // ---------------------------------------------------------------- parole
  /** Tutti i modi di andare a capo: ogni riga prende la grandezza che riempie il riquadro (un numero corto diventa enorme), senza
      sproporzioni; vince quello in cui la riga piu' piccola resta piu' leggibile. */
  function impagina(x, parole, w, h, inter, maxCorpo) {
    carattere = L.name === 'luxury' && parole.some((w) => w.length > 11) ? HEAVY : FONT;
    let best = null; const n = parole.length; x.font = `900 100px ${carattere}`;
    for (let m = 0; m < 1 << (n - 1); m++) {
      const righe = [[parole[0]]]; for (let i = 1; i < n; i++) (m >> (i - 1)) & 1 ? righe.push([parole[i]]) : righe.at(-1).push(parole[i]);
      let corpi = righe.map((r) => Math.min(maxCorpo, (w / x.measureText(r.join(' ')).width) * 100)); const min = Math.min(...corpi); corpi = corpi.map((c) => Math.min(c, min * 1.9));
      const k = Math.min(1, h / (corpi.reduce((a, c) => a + c, 0) * inter)); corpi = corpi.map((c) => c * k);
      // un articolo o una preposizione da soli su una riga sono brutti
      const soli = righe.filter((r) => r.length === 1 && FERME.has(r[0].toLowerCase())).length, v = Math.min(...corpi) * 1.4 + corpi.reduce((a, c) => a + c, 0) / corpi.length - soli * maxCorpo * 0.25;
      if (!best || v > best.v + 0.5) best = { righe, corpi, v };
    }
    return best;
  }
  const FERME = new Set('il lo la i gli le un uno una di a da in con su per tra fra del dello della dei degli delle al alla ai dal nel nella verso sopra sotto dentro e o ma se che non the of and to is in on el los las de y le les des et der die das und o os as'.split(' '));
  /** La parola da colorare: il numero, altrimenti la piu' lunga che dice qualcosa. */
  const forte = (p) => { let k = p.findIndex((w) => /\d/.test(w)); if (k < 0) p.forEach((w, i) => { if (!FERME.has(w.toLowerCase()) && (k < 0 || w.length >= p[k].length)) k = i; }); return Math.max(0, k); };

  function scrivi(x, T, parole, o) {
    const { corpi, righe } = T, alto = corpi.reduce((a, c) => a + c, 0) * o.inter, evid = forte(parole), boxes = []; x.textBaseline = 'alphabetic'; x.lineJoin = 'round'; let k = 0, cima = o.y + (o.h - alto) * o.vert, capMin = Infinity;
    for (const [ri, r] of righe.entries()) {
      const corpo = corpi[ri], passo = corpo * o.inter; x.font = `900 ${corpo}px ${carattere}`; const cap = x.measureText('H').actualBoundingBoxAscent || corpo * 0.72, y = cima + (passo + cap) / 2; capMin = Math.min(capMin, cap);
      const w = x.measureText(r.join(' ')).width, x0 = o.al === 'center' ? o.x + (o.w - w) / 2 : o.x, pad = corpo * 0.13;
      if (o.targa) { x.fillStyle = k <= evid && evid < k + r.length ? o.targa[1] : o.targa[0]; x.fillRect(x0 - pad, y - cap - pad, w + pad * 2, cap + pad * 2); }
      const qui = k <= evid && evid < k + r.length; let xx = x0; for (const p of r) {
        const col = (o.targa ? qui : k === evid) ? o.testo[1] : o.testo[0];
        if (o.bordo) { x.save(); x.shadowColor = 'rgba(0,0,0,.55)'; x.shadowBlur = corpo * 0.12; x.shadowOffsetY = corpo * 0.05; x.strokeStyle = o.bordo; x.lineWidth = corpo * 0.17; x.strokeText(p, xx, y); x.restore(); }
        x.fillStyle = col; x.fillText(p, xx, y); boxes.push({ p, col, x: xx, y: y - cap, w: x.measureText(p).width, h: cap, base: y }); xx += x.measureText(p + ' ').width; k++;
      }
      cima += passo;
    }
    return { boxes, cap: capMin };
  }

  // ---------------------------------------------------------------- tre stili
  const RAGGI = (x, w, h, cx, cy, a, seme) => { x.save(); x.translate(cx, cy); x.fillStyle = a; const n = 16, R = Math.hypot(w, h); for (let i = 0; i < n; i++) { const q = ((i + (seme % 7) / 7) / n) * Math.PI * 2; x.beginPath(); x.moveTo(0, 0); x.lineTo(Math.cos(q) * R, Math.sin(q) * R); x.lineTo(Math.cos(q + Math.PI / n) * R, Math.sin(q + Math.PI / n) * R); x.fill(); } x.restore(); };
  const POSTI = { // soggetto e testo, in frazioni; in basso a destra YouTube scrive la durata, negli Short in basso c'e' il titolo
    largo: { fianco: { s: { x: 0.78, y: 0.52, w: 0.4, h: 0.86 }, t: { x: 0.045, y: 0.07, w: 0.54, h: 0.86 }, vert: 0.5 }, adesivo: { s: { x: 0.775, y: 0.5, w: 0.4, h: 0.82 }, t: { x: 0.045, y: 0.08, w: 0.53, h: 0.84 }, vert: 0.5 }, targa: { s: { x: 0.74, y: 0.45, w: 0.5, h: 0.84 }, t: { x: 0.065, y: 0.09, w: 0.55, h: 0.8 }, vert: 1 } },
    alto: { fianco: { s: { x: 0.5, y: 0.65, w: 0.88, h: 0.38 }, t: { x: 0.07, y: 0.1, w: 0.86, h: 0.32 }, vert: 0.6, al: 'center' }, adesivo: { s: { x: 0.5, y: 0.65, w: 0.84, h: 0.38 }, t: { x: 0.07, y: 0.1, w: 0.86, h: 0.32 }, vert: 0.6, al: 'center' }, targa: { s: { x: 0.5, y: 0.38, w: 0.92, h: 0.44 }, t: { x: 0.09, y: 0.6, w: 0.82, h: 0.2 }, vert: 1 } },
  };

  function componi(q) {
    const W = q.larghezza || 1280, H = q.altezza || 720, land = W > H, stile = POSTI.largo[q.stile] ? q.stile : 'fianco', pos = POSTI[land ? 'largo' : 'alto'][stile], seme = q.seme || 0;
    const s = shots[Math.max(0, Math.min(shots.length - 1, q.scena || 0))], parole = String((q.righe || []).join(' ')).split(/\s+/).filter(Boolean).map((p) => p.toLocaleUpperCase(q.lingua || 'it'));
    stage.accum.setSamples(q.campioni || 8); const sh = stage.accum.shutter, fin = stage.finish.u, bande = fin.bars && fin.bars.value; stage.accum.shutter = 0; if (fin.bars) fin.bars.value = 0; // niente scia: la copertina e' una foto
    const eroe = inquadra(s, pos.s), f = foto(), nudo = eroe ? sagoma(eroe) : null, M = nudo ? maschera(nudo, W, H) : null; window.__taglio = null; stage.accum.shutter = sh; if (fin.bars) fin.bars.value = bande;
    const c = tela(W, H), x = penna(c); x.imageSmoothingQuality = 'high';
    const box = { x: pos.t.x * W, y: pos.t.y * H, w: pos.t.w * W, h: pos.t.h * H }, inter = stile === 'targa' ? 1.1 : L.name === 'luxury' ? 1.05 : 0.98, T = parole.length ? impagina(x, parole, box.w, box.h, inter, (land ? 0.42 : 0.17) * H) : null;
    const scuro = L.dark || L.name === 'nature'; let testo, bordo = null, targa = null;
    if (stile === 'adesivo' && M) {
      // fondo pieno e raggi, soggetto ritagliato con il contorno bianco
      const base = vivid(seme % 2 ? P.b : P.a, 0.86, 0.42), g = x.createRadialGradient(pos.s.x * W, pos.s.y * H, 0, pos.s.x * W, pos.s.y * H, Math.max(W, H) * 0.75);
      g.addColorStop(0, mix(base, PAPER, 0.35)); g.addColorStop(0.5, base); g.addColorStop(1, mix(base, INK, 0.62)); x.fillStyle = g; x.fillRect(0, 0, W, H); RAGGI(x, W, H, pos.s.x * W, pos.s.y * H, 'rgba(255,255,255,.10)', seme);
      const bianco = tinta(M, PAPER), r = Math.round(Math.min(W, H) * 0.014), cut = tela(W, H), y = cut.getContext('2d'); y.imageSmoothingQuality = 'high'; y.drawImage(f, 0, 0, W, H); y.globalCompositeOperation = 'destination-in'; y.drawImage(M, 0, 0);
      const orlo = tela(W, H), o = orlo.getContext('2d'); for (let i = 0; i < 24; i++) o.drawImage(bianco, Math.cos((i / 24) * 6.2832) * r, Math.sin((i / 24) * 6.2832) * r);
      x.save(); x.shadowColor = 'rgba(0,0,0,.5)'; x.shadowBlur = r * 3; x.shadowOffsetY = r; x.drawImage(orlo, 0, 0); x.restore(); x.drawImage(cut, 0, 0);
      bordo = INK; testo = [PAPER, accentOn(INK, 7) === PAPER || ratio(lumHex(accentOn(INK, 7)), lumHex(base)) < 1.3 ? '#ffd21f' : accentOn(INK, 7)];
    } else {
      x.filter = 'none'; x.drawImage(f, 0, 0, W, H);
      const A = pos.t, col = scuro ? '6,8,16' : '255,255,255', forza = stile === 'targa' ? 0.25 : scuro ? 0.72 : 0.8;
      const g = land ? x.createLinearGradient(0, 0, (A.x + A.w + 0.12) * W, 0) : stile === 'targa' ? x.createLinearGradient(0, H, 0, H * 0.5) : x.createLinearGradient(0, 0, 0, (A.y + A.h + 0.12) * H);
      g.addColorStop(0, `rgba(${col},${forza})`); g.addColorStop(0.62, `rgba(${col},${forza * 0.72})`); g.addColorStop(1, `rgba(${col},0)`); x.fillStyle = g; x.fillRect(0, 0, W, H);
      if (stile === 'targa') { const a = accentOn(INK, 7), b = seme % 2 ? INK : PAPER; targa = [b === INK ? INK : PAPER, a === PAPER ? '#ffd21f' : a]; testo = [b === INK ? PAPER : INK, INK]; }
      else if (scuro) { bordo = INK; testo = [PAPER, accentOn(INK, 7) === PAPER ? '#ffd21f' : accentOn(INK, 7)]; }
      else { bordo = PAPER; const a = [mix(P.a, INK, 0.05), mix(P.b, INK, 0.05), mix(P.a, INK, 0.35), mix(P.b, INK, 0.35), INK].find((h) => ratio(lumHex(h), 1) >= 4.5); testo = [INK, a]; }
    }
    const pulita = tela(W, H); penna(pulita).drawImage(c, 0, 0);
    const scritto = T ? scrivi(x, T, parole, { ...box, al: pos.al, vert: pos.vert, inter, testo, bordo, targa }) : null;
    if (L.name !== 'luxury' && stile !== 'adesivo' && !targa && T && land) { x.fillStyle = testo[1]; x.fillRect(0, 0, W * 0.014, H); } // filo di colore: riconoscibile in un elenco
    return { c, pulita, M, scritto, T, parole, W, H, land, pos };
  }

  // ---------------------------------------------------------------- voto, sui pixel a 160 di larghezza
  const piu = (v, a, b) => Math.max(0, Math.min(1, (v - a) / (b - a)));
  function piccola(c, w, h) { let k = c; while (k.width > w * 2) { const m = tela(Math.max(w, k.width >> 1), Math.max(h, k.height >> 1)), y = m.getContext('2d'); y.imageSmoothingQuality = 'high'; y.drawImage(k, 0, 0, m.width, m.height); k = m; } const o = tela(w, h), x = penna(o); x.imageSmoothingQuality = 'high'; x.drawImage(k, 0, 0, w, h); return x.getImageData(0, 0, w, h).data; }
  function vota(R) {
    const { c, M, scritto, W, H, land, pos } = R, w = 160, h = Math.round((160 * H) / W), d = piccola(c, w, h), difetti = [], m = M ? piccola(M, w, h) : null;
    // 1) le lettere si leggono? dentro ogni parola si confrontano i pixel piu' chiari e piu' scuri rimasti dopo la riduzione
    const cap = scritto ? (scritto.cap * 160) / W : 0; let contrasto = scritto ? 99 : 0;
    for (const b of scritto ? scritto.boxes : []) {
      const v = []; for (let y = Math.max(0, Math.floor((b.y / H) * h)); y < Math.min(h, Math.ceil(((b.y + b.h) / H) * h)); y++) for (let k = Math.max(0, Math.floor((b.x / W) * w)); k < Math.min(w, Math.ceil(((b.x + b.w) / W) * w)); k++) { const i = (y * w + k) * 4; v.push(lum(d[i], d[i + 1], d[i + 2])); }
      v.sort((a, z) => a - z); if (v.length) contrasto = Math.min(contrasto, ratio(v[Math.floor(v.length * 0.12)], v[Math.floor(v.length * 0.88)]));
    }
    // 2) margini, e niente sotto la durata del video (in basso a destra) o sotto il titolo degli Short
    const lato = 0.03; let fuori = false, durata = false;
    for (const b of scritto ? scritto.boxes : []) { const x0 = b.x / W, x1 = (b.x + b.w) / W, y0 = b.y / H, y1 = (b.y + b.h) / H; if (x0 < lato || x1 > 1 - lato || y0 < lato || y1 > 1 - lato) fuori = true; if (land ? x1 > 0.84 && y1 > 0.86 : y1 > 0.82 || y0 < 0.08) durata = true; }
    // 3) il soggetto: grande, non coperto dalle parole, staccato dallo sfondo
    let area = 0, coperto = 0, dentro = [0, 0, 0], bordo = [0, 0, 0], nd = 0, nb = 0, vivo = 0;
    for (let y = 0; y < h; y++) for (let k = 0; k < w; k++) {
      const i = (y * w + k) * 4, M0 = Math.max(d[i], d[i + 1], d[i + 2]), m0 = Math.min(d[i], d[i + 1], d[i + 2]); vivo += M0 - m0; if (!m) continue;
      const on = m[i + 3] > 128, px = (k / w) * W, py = (y / h) * H, sotto = scritto && scritto.boxes.some((b) => px >= b.x && px <= b.x + b.w && py >= b.y && py <= b.y + b.h);
      if (on) { area++; if (sotto) coperto++; else { nd++; for (let j = 0; j < 3; j++) dentro[j] += d[i + j]; } }
      else if (!sotto) { let near = false; for (const [a, z] of [[5, 0], [-5, 0], [0, 5], [0, -5]]) { const u = k + a, t = y + z; if (u >= 0 && t >= 0 && u < w && t < h && m[(t * w + u) * 4 + 3] > 128) near = true; } if (near) { nb++; for (let j = 0; j < 3; j++) bordo[j] += d[i + j]; } }
    }
    const n = w * h, stacco = nd && nb ? Math.hypot(...[0, 1, 2].map((j) => dentro[j] / nd - bordo[j] / nb)) : 0, tappo = area ? coperto / area : 0; area /= n; vivo /= n * 255;
    if (!scritto) difetti.push('manca il testo'); else { if (cap < 8) difetti.push('testo troppo piccolo'); if (contrasto < 3) difetti.push('testo poco leggibile'); if (fuori) difetti.push('testo fuori dai margini'); if (durata) difetti.push('testo coperto da YouTube'); }
    if (!M) difetti.push('manca il soggetto'); else if (area < 0.04) difetti.push('soggetto troppo piccolo'); if (tappo > 0.35) difetti.push('le parole coprono il soggetto');
    const punti = 28 * piu(contrasto, 2, 7) + 27 * piu(cap, 6, land ? 20 : 22) + 14 * piu(area, 0.04, 0.2) + 13 * (1 - piu(tappo, 0.08, 0.4)) + 12 * piu(stacco, 10, 90) + 6 * piu(vivo, 0.08, 0.4);
    return { punti: Math.max(0, Math.round((punti - 18 * difetti.length) * 10) / 10), difetti, misure: { contrasto: +contrasto.toFixed(2), lettere160: +cap.toFixed(1), soggetto: +area.toFixed(3), coperto: +tappo.toFixed(3), stacco: Math.round(stacco), vivacita: +vivo.toFixed(3) } };
  }

  window.__copertina = {
    stili: ['fianco', 'adesivo', 'targa'],
    fai(q) { const R = componi(q); return { jpg: R.c.toDataURL('image/jpeg', q.qualita || 0.9), ...vota(R) }; },
  };
})();
