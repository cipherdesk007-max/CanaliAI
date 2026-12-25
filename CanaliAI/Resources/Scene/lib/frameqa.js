// Controllo qualita' dei fotogrammi: solo misure sui pixel e sui riquadri dei testi, nessuna AI.
//   window.__qa.frame(t)      -> misure del fotogramma appena disegnato (chiamare dopo seek(t))
//   window.__qa.report(list)  -> verdetto per shot
//   await window.__qa.preflight({hz, repair}) -> passata veloce su tutto il video, con riparazione automatica (deterministica)
//   window.__qa.sample(t) durante il rendering, poi window.__qa.verdict() -> difetti NUOVI rispetto alla passata veloce, gia' corretti nella pagina
// Legge il canvas WebGL (senza testi) a 90x160 e i riquadri dei testi dal DOM.
const LIN = new Float32Array(256); for (let i = 0; i < 256; i++) { const c = i / 255; LIN[i] = c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4); }
const relLum = (r, g, b) => 0.2126 * LIN[Math.round(r)] + 0.7152 * LIN[Math.round(g)] + 0.0722 * LIN[Math.round(b)];
const contrast = (a, b) => (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
const rgba = (s) => { const m = String(s).match(/[\d.]+/g) || [255, 255, 255]; return [+m[0], +m[1], +m[2], m.length > 3 ? +m[3] : 1]; };

// zone coperte dall'interfaccia di Shorts (frazioni del fotogramma)
const ZONES = {
  vertical: { top: 0.10, bottom: 0.15, side: 0.045, rightColX: 0.84, rightColY0: 0.45, rightColY1: 0.88 },
  horizontal: { top: 0.05, bottom: 0.05, side: 0.04, rightColX: 1.01, rightColY0: 1, rightColY1: 1 },
};
const DEF = { black: 10, blankSd: 3, lowContrastSd: 14, darkShare: 0.92, clipShare: 0.12, emptyGrad: 1.2, flickerJump: 14, washedP50: 150, freezeDiff: 0.25, freezeSec: 0.8, cutGuard: 0.45, fps: 30 };

export function installQA({ canvas, shots, look, setSamples, seek, changed, subjectSize }) {
  const land = innerWidth > innerHeight, w = land ? 160 : 90, h = land ? 90 : 160, cv = document.createElement('canvas'); cv.width = w; cv.height = h;
  const cx = cv.getContext('2d', { willReadFrequently: true });
  // i look chiari hanno per natura uno sfondo alto e poco contrasto di luma: soglie diverse, non allarmi finti
  const base = { ...DEF, ...(look.dark ? {} : { washedP50: 256, lowContrastSd: 7, clipShare: 0.3 }), ...(look.name === 'blueprint' ? { lowContrastSd: 6, washedP50: 256, clipShare: 0.3 } : {}) };

  const texts = (lumY) => {
    const out = [], Z = ZONES[land ? 'horizontal' : 'vertical'], scrim = document.getElementById('scrim'), so = Number(getComputedStyle(scrim).opacity) * (getComputedStyle(scrim).display === 'none' || getComputedStyle(scrim).backgroundImage === 'none' ? 0 : 0.45);
    for (const id of ['title', 'big', 'caption']) {
      const el = document.getElementById(id); if (!el || !el.textContent.trim() || Number(getComputedStyle(el).opacity) < 0.3) continue;
      const parts = id === 'caption' ? [...el.querySelectorAll('.w')].filter((x) => x.style.display !== 'none') : id === 'title' ? [...el.querySelectorAll('.wd')] : [...el.querySelectorAll('b,i,li')]; if (!parts.length) continue;
      const rects = parts.map((p) => { if (p.tagName !== 'B' && p.tagName !== 'I') return p.getBoundingClientRect(); const r = document.createRange(); r.selectNodeContents(p); return r.getBoundingClientRect(); }).filter((q) => q.width > 0); if (!rects.length) continue;
      const x0 = Math.min(...rects.map((q) => q.left)) / innerWidth, x1 = Math.max(...rects.map((q) => q.right)) / innerWidth, y0 = Math.min(...rects.map((q) => q.top)) / innerHeight, y1 = Math.max(...rects.map((q) => q.bottom)) / innerHeight;
      const cs = getComputedStyle(parts[0]), size = parseFloat(cs.fontSize), ys = rects.map((q) => (q.top + q.bottom) / 2).sort((a, b) => a - b); let lines = 1; for (let i = 1; i < ys.length; i++) if (ys[i] - ys[i - 1] > size * 0.6) lines++;
      const vals = []; for (let y = Math.max(0, Math.floor(y0 * h)); y < Math.min(h, Math.ceil(y1 * h)); y++) for (let x = Math.max(0, Math.floor(x0 * w)); x < Math.min(w, Math.ceil(x1 * w)); x++) vals.push(lumY[y * w + x]);
      if (!vals.length) continue; vals.sort((a, b) => a - b); const mean = vals.reduce((a, b) => a + b, 0) / vals.length, sd = Math.sqrt(vals.reduce((a, b) => a + (b - mean) ** 2, 0) / vals.length);
      const host = id === 'caption' ? el.querySelector('.plate') : id === 'big' ? parts[0] : el.querySelector('.t') || el, pl = rgba(getComputedStyle(host).backgroundColor), sc = id === 'caption' ? 0 : so;
      const halo = getComputedStyle(host).filter !== 'none' ? 0.6 : 0, under = (v) => { const w0 = v * (1 - sc), u = w0 + (255 - w0) * halo; return relLum(...[0, 1, 2].map((i) => u * (1 - pl[3]) + pl[i] * pl[3])); };
      const shadow = getComputedStyle(el).textShadow !== 'none' && pl[3] < 0.5, bgs = [under(vals[Math.floor(vals.length * 0.1)]), under(vals[Math.floor(vals.length * 0.9)])];
      const c = Math.min(...parts.flatMap((p) => { const f = rgba(getComputedStyle(p).color); return bgs.map((b) => contrast(relLum(f[0], f[1], f[2]), b)); }));
      const issues = [], need = shadow ? 2 : 3;
      if (x0 < 0 || x1 > 1 || y0 < 0 || y1 > 1) issues.push('off-frame'); if (y0 < Z.top) issues.push('top-ui'); if (y1 > 1 - Z.bottom) issues.push('bottom-ui'); if (x0 < Z.side || x1 > 1 - Z.side) issues.push('side-margin');
      if (x1 > Z.rightColX && y1 > Z.rightColY0 && y0 < Z.rightColY1) issues.push('right-buttons'); if (id === 'caption' && lines > 2) issues.push('lines'); if (c < need) issues.push('contrast'); if (pl[3] < 0.5 && sd * (1 - sc) > 55) issues.push('busy-bg');
      out.push({ id, box: [x0, y0, x1, y1].map((v) => +v.toFixed(3)), lines, contrast: +c.toFixed(2), bgSd: +sd.toFixed(1), issues });
    }
    return out;
  };

  function frame(t) {
    cx.drawImage(canvas, 0, 0, w, h); const px = cx.getImageData(0, 0, w, h).data, n = w * h, lumY = new Float32Array(n); let sum = 0, sum2 = 0, dark = 0, clip = 0;
    for (let i = 0, j = 0; i < n; i++, j += 4) { const y = 0.2126 * px[j] + 0.7152 * px[j + 1] + 0.0722 * px[j + 2]; lumY[i] = y; sum += y; sum2 += y * y; if (y < 16) dark++; if (y > 250) clip++; }
    const mean = sum / n, sd = Math.sqrt(Math.max(0, sum2 / n - mean * mean)), p50 = Float32Array.from(lumY).sort()[n >> 1]; let gradC = 0, nc = 0;
    for (let y = Math.floor(h * 0.25); y < h * 0.7; y++) for (let x = Math.floor(w * 0.2); x < w * 0.8; x++) { const i = y * w + x; gradC += Math.abs(lumY[i + 1] - lumY[i - 1]) + Math.abs(lumY[i + w] - lumY[i - w]); nc++; }
    const tw = land ? 16 : 9, th = land ? 9 : 16, thumb = new Array(tw * th).fill(0), cell = (w / tw) * (h / th); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) thumb[Math.floor((y * th) / h) * tw + Math.floor((x * tw) / w)] += lumY[y * w + x]; for (let i = 0; i < thumb.length; i++) thumb[i] = +(thumb[i] / cell).toFixed(1);
    return { t, mean: +mean.toFixed(1), sd: +sd.toFixed(1), dark: +(dark / n).toFixed(3), clip: +(clip / n).toFixed(3), p50: +p50.toFixed(1), gradC: +(gradC / nc).toFixed(2), thumb, texts: texts(lumY) };
  }

  const shotAt = (t) => { const i = shots.findIndex((s) => t < s.end); return i < 0 ? shots.length - 1 : i; };
  function report(frames, cfg = {}) {
    const C = { ...base, ...cfg }, issues = [], add = (check, f, detail) => issues.push({ check, t: f.t, shot: shotAt(f.t), detail }), nearCut = (t) => shots.some((s) => s.start > 0 && t >= s.start - 1 / C.fps && t < s.start + C.cutGuard);
    const dt = frames.length > 1 ? frames[1].t - frames[0].t : 1;
    frames.forEach((f, k) => {
      if (!nearCut(f.t)) {
        if (f.mean < C.black && f.sd < C.blankSd) add('black', f, `media ${f.mean}`); else if (f.sd < C.blankSd) add('blank', f, `sd ${f.sd}`); else if (f.sd < C.lowContrastSd) add('low-contrast', f, `sd ${f.sd}`);
        if (f.dark > C.darkShare) add('too-dark', f, `${Math.round(f.dark * 100)}% nero`); if (f.clip > C.clipShare) add('blown-out', f, `${Math.round(f.clip * 100)}% bianco`); if (f.p50 > C.washedP50) add('washed-out', f, `mediana ${f.p50}`); if (f.gradC < C.emptyGrad) add('empty-center', f, `gradiente ${f.gradC}`);
        for (const x of f.texts) for (const i of x.issues) add('text:' + i, f, `${x.id} contrasto ${x.contrast} box ${x.box}`);
      }
      if (dt < 0.05 && k > 0 && k < frames.length - 1 && !nearCut(f.t)) { const a = frames[k - 1].mean, b = f.mean, c = frames[k + 1].mean; if (Math.abs(b - a) > C.flickerJump && Math.abs(b - c) > C.flickerJump && Math.abs(a - c) < C.flickerJump / 2) add('flicker', f, `${a}->${b}->${c}`); }
    });
    let t0 = null; const flush = (t) => { if (t0 !== null && t - t0 > C.freezeSec) issues.push({ check: 'frozen', t: t0, shot: shotAt(t0), detail: `${(t - t0).toFixed(2)} s` }); t0 = null; };
    for (let k = 1; k < frames.length; k++) { const A = frames[k - 1].thumb, B = frames[k].thumb, d = A.reduce((s, v, i) => s + Math.abs(v - B[i]), 0) / A.length; if (d < C.freezeDiff * Math.min(1, dt * 10)) { if (t0 === null) t0 = frames[k - 1].t; } else flush(frames[k - 1].t); } if (frames.length) flush(frames.at(-1).t);
    const by = {}; for (const i of issues) (by[i.check + '@' + i.shot] ||= { ...i, frames: 0 }).frames++;
    const perShot = shots.map((s, i) => { const fs = frames.filter((f) => shotAt(f.t) === i), all = Object.values(by).filter((x) => x.shot === i), bad = all.filter((x) => x.frames / Math.max(1, fs.length) > 0.15 || ['black', 'flicker', 'frozen'].includes(x.check)); return { shot: i, frames: fs.length, meanLuma: +(fs.reduce((a, f) => a + f.mean, 0) / Math.max(1, fs.length)).toFixed(1), minTextContrast: Math.min(99, ...fs.filter((f) => !nearCut(f.t)).flatMap((f) => f.texts.map((x) => x.contrast))), failing: bad.map((x) => x.check), detail: bad.map((x) => x.detail) }; });
    return { ok: perShot.every((s) => !s.failing.length), perShot, issues: Object.values(by) };
  }

  /** Riparazioni deterministiche: cambiano solo i campi facoltativi dello shot. Restituisce cosa ha cambiato. */
  function fix(s, failing, detail = []) {
    const has = (c) => failing.includes(c), f = {};
    // testo fuori dal fotogramma o oltre i margini: si rimpicciolisce quello (detail comincia con il nome del testo)
    failing.forEach((c, i) => { if (!['text:off-frame', 'text:side-margin', 'text:lines'].includes(c)) return; const id = String(detail[i] || '').split(' ')[0]; if (id === 'big') f.bigScale = Math.max(0.3, (s.bigScale || 1) * 0.8); if (id === 'title') f.titleScale = Math.max(0.4, (s.titleScale || 1) * 0.85); });
    if (has('no-subject')) f.enterFast = true;
    if (has('blown-out') || has('washed-out')) { f.exposure = Math.max(0.45, (s.exposure || 1) * 0.8); f.bloom = (s.bloom ?? 1) * 0.5; }
    else if (has('too-dark') || has('black')) f.exposure = Math.min(1.9, (s.exposure || 1) * 1.3);
    if (has('text:contrast') || has('text:busy-bg')) { f.captionPlate = true; f.titlePlate = true; }
    Object.assign(s, f); if (changed) changed(); return f;
  }
  const keys = (rep) => rep.perShot.flatMap((s) => s.failing.map((f) => `${s.shot}:${f}`));
  const repairAll = (rep, fixes, only) => { let n = 0; for (const s of rep.perShot) { const bad = only ? s.failing.filter((f) => only(`${s.shot}:${f}`)) : s.failing; if (!bad.length) continue; const f = fix(shots[s.shot], bad, bad.map((c) => s.detail[s.failing.indexOf(c)])); if (Object.keys(f).length) { n++; fixes[s.shot] = { ...fixes[s.shot], ...f }; } } return n; };
  let known = new Set(), seen = [];
  /** Fotogrammi veri del rendering (tutti i campioni): si misurano subito dopo seek(t). */
  const sample = (t) => { seen.push(frame(t)); return seen.length; };
  /** Fine rendering: `fresh` = difetti che la passata veloce non aveva visto; `fixes` = correzioni gia' applicate per rifarlo. */
  function verdict({ repair = true } = {}) {
    if (!seen.length) return { ok: true, passes: 0, fresh: [], perShot: [], fixes: {} };
    const rep = report(seen), fresh = keys(rep).filter((k) => !known.has(k)), fixes = {}; seen = [];
    if (repair && fresh.length) repairAll(rep, fixes, (k) => fresh.includes(k));
    known = new Set([...known, ...fresh]);
    return { ok: rep.ok, passes: 1, fresh, perShot: rep.perShot, fixes };
  }
  /** Subito dopo ogni stacco (che `report` salta) il soggetto deve gia' vedersi: almeno il 7% dell'altezza. */
  function subjects(rep) {
    if (!subjectSize) return;
    for (const s of rep.perShot) { seek(shots[s.shot].start + 0.12); const q = subjectSize(s.shot); if (q !== null && q < 0.07) { s.failing.push('no-subject'); s.detail.push(`soggetto ${Math.round(q * 100)}% dell'altezza dopo lo stacco`); rep.ok = false; } }
  }
  async function preflight({ hz = 3, repair = true, passes = 4 } = {}) {
    const prev = setSamples(1), fixes = {}; let rep = null; const T = shots.at(-1).end;
    try { for (let p = 0; p < passes; p++) { const list = []; for (let t = 0.5 / hz; t < T; t += 1 / hz) { seek(t); list.push(frame(t)); if (list.length % 8 === 0) await new Promise((r) => setTimeout(r, 0)); } rep = report(list); subjects(rep); rep.passes = p + 1; if (rep.ok || !repair || p === passes - 1 || !repairAll(rep, fixes)) break; } }
    finally { setSamples(prev); seek(0); }
    known = new Set(keys(rep)); seen = [];
    return { ok: rep.ok, passes: rep.passes, perShot: rep.perShot, fixes };
  }
  window.__qa = { frame, report, preflight, sample, verdict, ZONES, DEF: base };
}
