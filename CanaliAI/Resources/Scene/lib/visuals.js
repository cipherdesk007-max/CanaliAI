// Visuali di dati: numero gigante, barre, percentuale, andamento, confronto, elenco. Dichiarate in shot.data o dedotte dalla frase.
import { THREE, ease, seg, clamp01, lerp } from './stage.js';

const TYPES = ['number', 'percent', 'bars', 'line', 'compare', 'list'];
const SP = '[ \\u00a0\\u2009\\u202f]';
// un numero intero, mai la coda di un altro: migliaia con punto o spazio, decimali con virgola o punto ("3.5" si', "3.500" = tremilacinquecento)
const NUM = `(?<![\\d.,])(?<!\\d[-–−]${SP}?)((?:(?<![\\p{L}\\d])[-−]|\\bmeno )?)(\\d{1,3}(?:\\.\\d{3})+(?:,\\d+)?|\\d{1,3}(?:${SP}\\d{3})+(?:,\\d+)?|\\d+(?:[.,]\\d+)?)(?!\\d|[.,]\\d)`;
const parse = (x) => { const q = x.replace(new RegExp(SP, 'g'), ''); return Number(/^\d{1,3}(\.\d{3})+(,\d+)?$/.test(q) ? q.replace(/\./g, '').replace(',', '.') : q.replace(',', '.')); };
const num = (x) => { if (typeof x === 'number') return isFinite(x) ? x : null; const m = typeof x === 'string' ? new RegExp(`^\\s*${NUM}\\s*$`, 'u').exec(x) : null; return m ? (m[1] ? -1 : 1) * parse(m[2]) : null; };
/** 1234567.5 -> "1.234.567,5" (formato italiano, senza dipendere da Intl) */
export function fmt(v, dec = 0, plain = false) {
  const [i, d] = Math.abs(v).toFixed(dec).split('.');
  return (v < 0 ? '-' : '') + (plain ? i : i.replace(/\B(?=(\d{3})+(?!\d))/g, '.')) + (d ? ',' + d : '');
}
const decimals = (v) => (Number.isInteger(v) ? 0 : Math.min(2, (String(v).split('.')[1] || '').length));

/** Controlla e ripulisce shot.data: un dato incompleto o inventato male viene ignorato, mai mostrato a meta'. */
export function cleanData(d) {
  if (!d || typeof d !== 'object' || !TYPES.includes(d.type)) return null;
  const label = clip(d.label, 40), unit = clip(d.unit, 26);
  if (d.type === 'number') { const v = num(d.value); return v === null ? null : { type: 'number', value: v, unit, label, prefix: String(d.prefix || '').slice(0, 3), year: d.year === true, compact: d.compact }; }
  if (d.type === 'percent') { const v = num(d.value); return v === null || v < 0 || v > 100 ? null : { type: 'percent', value: v, label }; }
  const items = (Array.isArray(d.items) ? d.items : []).slice(0, 5);
  if (d.type === 'list') { const l = items.map((x) => clip((x && x.label) || (typeof x === 'string' ? x : ''), 34)).filter(Boolean); return l.length ? { type: 'list', items: l, label } : null; }
  const q = items.map((x) => ({ label: clip(x && x.label, 26), value: num(x && x.value) })).filter((x) => x.value !== null && x.value >= 0);
  if (q.length < 2 || !q.some((x) => x.value > 0)) return null;
  return { type: d.type, items: d.type === 'compare' ? q.slice(0, 2) : q, unit, label };
}

const UNITS = 'milioni|miliardi|mila|euro|dollari|anni|secoli|gradi|chilometri|km|metri|centimetri|millimetri|chili|chilogrammi|kg|grammi|tonnellate|litri|ore|minuti|secondi|giorni|volte|persone|neuroni|specie|watt|calorie|abitanti|parole|passi|satelliti|stelle|pianeti|lingue|paesi';
/** Se la frase contiene un numero scritto in cifre, lo mostra: mai numeri che la voce non dice. */
export function dataFromText(text) {
  const s = String(text || ''), find = (tail, flags = 'iu') => new RegExp(NUM + tail, flags).exec(s);
  let m = find('\\s*(?:%|per ?cento)');
  if (m) { const v = parse(m[2]); if (!m[1] && v <= 100) return { type: 'percent', value: v, label: '' }; }
  m = find(`\\s+(${UNITS})(?![\\p{L}\\d])(?:\\s+di\\s+(\\p{L}+))?`);
  if (m) {
    // "meno" davanti ai gradi e "sotto zero" dopo sono il segno del numero
    const deg = /^gradi$/i.test(m[3]), neg = m[1] && (!/meno/i.test(m[1]) || deg) ? true : deg && /^\s*(?:celsius\s+)?sotto (?:lo )?zero/i.test(s.slice(m.index + m[0].length));
    return { type: 'number', value: (neg ? -1 : 1) * parse(m[2]), unit: m[3] + (m[4] ? ' di ' + m[4] : ''), label: '', prefix: '', year: false, compact: true };
  }
  m = /(?<![\d.,\-–−])(1[0-9]{3}|20[0-4][0-9])(?!\d|[.,]\d)/.exec(s);
  if (m) return { type: 'number', value: Number(m[1]), unit: '', label: '', prefix: '', year: true };
  m = new RegExp(NUM.replace('|\\d+(?:[.,]\\d+)?', ''), 'u').exec(s);   // solo numeri con le migliaia
  return m && !m[1] ? { type: 'number', value: parse(m[2]), unit: '', label: '', prefix: '', year: false, compact: /^ di /.test(s.slice(m.index + m[0].length)) } : null;
}
/** 1.250.000 -> ["1,25", "milioni"]: solo se resta lo stesso numero (massimo 2 decimali), altrimenti null e si mostra intero. */
export function compactNumber(v) {
  const a = Math.abs(v), q = a >= 1e9 ? 1e9 : a >= 1e6 ? 1e6 : 0; if (!q) return null;
  const c = Math.round((v / q) * 100) / 100; if (Math.abs(c * q - v) > 1e-6 * a || Math.abs(c) >= 1e4) return null;
  return { value: c, div: q, word: q === 1e9 ? (Math.abs(c) === 1 ? 'miliardo' : 'miliardi') : Math.abs(c) === 1 ? 'milione' : 'milioni' };
}
const shortVal = (v) => { const c = compactNumber(v); return c ? `${fmt(c.value, decimals(c.value))} ${c.div === 1e9 ? 'mld' : 'mln'}` : fmt(v, decimals(v)); };
/** Etichetta mai tagliata a meta' parola. */
export const clip = (x, n) => { const t = String(x || '').trim(); if (t.length <= n) return t; const c = t.slice(0, n + 1), k = c.lastIndexOf(' '); return k > 2 ? c.slice(0, k).replace(/[\s,;:]+$/, '') : t.slice(0, n - 1) + '…'; };

/** Il numero grande: cifra, unita', etichetta. k = 0..1 (conteggio); k = 1 e' il valore finale, usato anche per misurare lo spazio. */
export function numberHTML(d, esc, k = 1) {
  const c = d.compact !== false && !d.year ? compactNumber(d.value) : null, end = c ? c.value : d.value, dec = decimals(end), v = d.year ? lerp(end - 40, end, k) : end * k;
  const unit = c ? c.word + (d.unit ? (/^[a-z]/i.test(d.unit) ? ' di ' : ' ') + d.unit : '') : d.unit;
  return `<b>${esc(d.prefix || '')}${fmt(k >= 1 ? end : v, k >= 1 ? dec : Math.min(dec, 1), d.year)}</b>${unit ? `<i>${esc(unit)}</i>` : ''}${d.label ? `<u>${esc(d.label)}</u>` : ''}`;
}
export const listHTML = (d, esc, lt = 99, first = true) => `<ol>${d.items.map((x, i) => { const k = first && i === 0 ? 1 : seg(lt, 0.15 + i * 0.35, 0.35, ease.outCubic); return `<li style="opacity:${k.toFixed(3)};transform:translateX(${((1 - k) * 4).toFixed(2)}vmin)"><em>${i + 1}</em>${esc(x)}</li>`; }).join('')}</ol>`;

/** Colore del dato: deve staccare sempre, anche nei look tutti metallo o tutti neri. */
function accentMat(L, mat) {
  const P = L.P;
  if (L.name === 'blueprint') return new THREE.MeshBasicMaterial({ color: P.a });
  if (L.name === 'neon') return mat.glow(P.a, 1.5);
  if (L.name === 'synthwave') return mat.glow(P.b, 1.15);
  if (L.name === 'luxury') return new THREE.MeshStandardMaterial({ color: P.a, metalness: 0.9, roughness: 0.25, emissive: P.a, emissiveIntensity: 0.22 });
  return new THREE.MeshPhysicalMaterial({ color: P.a, roughness: 0.4, clearcoat: 0.5 });
}

/** Costruisce la parte 3D/DOM del dato. ctx: { L, mat, top, builder(), label(cls) }. Restituisce update(lt) e se vuole anche l'oggetto. */
export function buildVisual(d, ctx, group) {
  const { L, mat, top, builder, label, big } = ctx, P = L.P, accent = accentMat(L, mat), neutral = L.name === 'pastel' ? '#ffffff' : L.name === 'luxury' ? '#111111' : L.name === 'documentary' ? '#a9b0b8' : '#8f98a6';
  if (d.type === 'number') {
    return { object: true, update(lt, first) {
      const k = first ? 0.35 + 0.65 * seg(lt, 0, 0.8, ease.outCubic) : seg(lt, 0.15, 1.0, ease.outCubic);
      big(numberHTML(d, ctx.esc, k), first ? 1 : seg(lt, 0.1, 0.25, ease.outCubic), 0.86 + 0.14 * seg(lt, first ? -0.2 : 0.1, 0.5, ease.outBack));
    } };
  }
  if (d.type === 'percent') {
    const R = 1.12, y = top + R + 0.32, circle = (r) => new THREE.CatmullRomCurve3(Array.from({ length: 65 }, (_, i) => { const a = Math.PI / 2 - (i / 64) * Math.PI * 2; return new THREE.Vector3(Math.cos(a) * r, Math.sin(a) * r, 0); }));
    const SEG = 200, RAD = 20, g = new THREE.TubeGeometry(circle(R), SEG, 0.19, RAD, false), full = g.index.count, w = new THREE.Group();
    const fillM = new THREE.Mesh(g, accent), cap = new THREE.Mesh(new THREE.SphereGeometry(0.19, 24, 16), accent), start = cap.clone(); start.position.set(0, R, 0);
    const track = new THREE.Mesh(new THREE.TorusGeometry(R, 0.12, 20, 128), mat('matte', neutral)); for (const m of [fillM, cap, track, start]) { m.castShadow = true; w.add(m); }
    w.position.y = y; group.add(w); const lab = label('big');
    const vis = { object: false, center: y, half: R + 0.3, width: 2 * R + 0.5, k: 1, update(lt, first) {
      const k = (first ? 0.3 + 0.7 * seg(lt, 0, 0.9, ease.outCubic) : seg(lt, 0.2, 1.1, ease.inOutCubic)) * (d.value / 100), a = Math.PI / 2 - k * Math.PI * 2;
      g.setDrawRange(0, Math.floor((k * full) / (RAD * 6)) * RAD * 6); cap.position.set(Math.cos(a) * R, Math.sin(a) * R, 0); w.rotation.y = Math.sin(lt * 0.6) * 0.22;
      lab(`<b style="font-size:${((innerWidth > innerHeight ? 13 : 15.5) * vis.k * (d.value % 1 ? 0.8 : 1)).toFixed(2)}vmin">${fmt(k * 100, decimals(d.value))}%</b>${d.label ? `<u>${ctx.esc(d.label)}</u>` : ''}`, new THREE.Vector3(0, y, 0), clamp01(lt * 5 + (first ? 1 : 0)));
    } }; return vis;
  }
  if (d.type === 'bars' || d.type === 'compare' || d.type === 'line') {
    const it = d.items, n = it.length, max = Math.max(...it.map((x) => x.value)), hi = it.findIndex((x) => x.value === max), W = innerWidth > innerHeight ? 3.3 : 2.25, step = W / n, H = 1.62, w = Math.min(0.85, step * 0.68);
    // ogni etichetta sta nella sua colonna: va a capo tra le parole e, se una parola e' piu' larga, si riduce il corpo (vmin)
    const vis = { object: false, center: top + H / 2 + (d.type === 'line' ? 0.08 : -0.04), half: H / 2 + (d.type === 'line' ? 0.58 : 0.46), width: W + 0.3, step: d.type === 'line' ? W / (n - 1) : step, col: 14 }, fit = (t, base, min, wrap) => { const l = Math.max(1, ...(wrap ? t.split(/\s+/) : [t]).map((q) => q.length)); return Math.max(min, Math.min(base, vis.col / (l * 0.56))).toFixed(2); };
    const axis = (t) => `<span style="display:block;width:${vis.col.toFixed(1)}vmin;font-size:${fit(t, innerWidth > innerHeight ? 3.5 : 4.2, 2.3, true)}vmin">${ctx.esc(t)}</span>`;
    const u = d.unit ? ' ' + d.unit : '', many = n > 2 && u.length > 4, valOf = (x) => shortVal(x) + (many ? '' : u), /* tante colonne: l'unita' si scrive una volta, sopra la piu' alta */ val = (x, shown) => `<span style="font-size:${fit(valOf(x), innerWidth > innerHeight ? 4.3 : 5.4, 2.8, false)}vmin">${ctx.esc(shown)}${many && x === max ? `<small style="font-size:.7em">${ctx.esc(u)}</small>` : ''}</span>`;
    if (d.type === 'line') {
      const pts = it.map((x, i) => new THREE.Vector3(-W / 2 + (i / (n - 1)) * W, top + 0.35 + (x.value / max) * (H - 0.2), 0.15)), c = new THREE.CatmullRomCurve3(pts, false, 'centripetal'), S = 160, g = new THREE.TubeGeometry(c, S, 0.07, 14, false), full = g.index.count;
      const m = new THREE.Mesh(g, accent); m.castShadow = true; group.add(m);
      const dots = pts.map((p, i) => { const b = builder(); b.cyl(0.03, 0.03, p.y - top, 'matte', neutral, 12).at(p.x, top + (p.y - top) / 2, 0); b.sph(0.12, 'plastic', i === n - 1 ? P.a : neutral).at(p.x, p.y, 0.15); group.add(b.group); return b.group; });
      const labs = it.map(() => [label('axis'), label('val')]);
      return Object.assign(vis, { update(lt, first) { const k = first ? 0.4 + 0.6 * seg(lt, 0, 1, ease.outCubic) : seg(lt, 0.2, 1.4, ease.inOutCubic); g.setDrawRange(0, Math.floor((k * full) / 84) * 84);
        it.forEach((x, i) => { const q = clamp01((k - i / (n - 1)) * 8 + 1); dots[i].visible = q > 0.02; labs[i][0](axis(x.label), new THREE.Vector3(pts[i].x, top - 0.12, 0.5), 1); labs[i][1](i === 0 || i === n - 1 || i === hi ? val(x.value, valOf(x.value)) : '', new THREE.Vector3(pts[i].x, pts[i].y + 0.32, 0.15), q); }); } });
    }
    const bars = it.map((x, i) => { const b = builder(), h = Math.max(0.06, (x.value / max) * H); b.box(w, h, 0.62, L.name === 'luxury' ? (i === hi ? 'gold' : 'plastic') : 'plastic', i === hi ? P.a : d.type === 'compare' ? P.b : neutral, 0.045).at(0, h / 2, 0); if (i === hi && L.name !== 'neon' && L.name !== 'blueprint') b.group.children[0].material = accent; const g = b.group; g.position.set(-W / 2 + step * (i + 0.5), top, 0.1); group.add(g); return { g, h, lx: label('axis'), lv: label('val') }; });
    return Object.assign(vis, { update(lt, first) { bars.forEach((b, i) => { const k = first ? 0.45 + 0.55 * seg(lt, 0, 0.7, ease.outCubic) : Math.max(0.001, seg(lt, 0.12 + i * 0.12, 0.8, L.enter === 'bounce' ? ease.outBack : ease.outCubic)); b.g.scale.y = k; const x = it[i];
      b.lx(axis(x.label), new THREE.Vector3(b.g.position.x, top - 0.14, 0.75), 1); b.lv(val(x.value, k >= 1 || x.value >= 1e6 ? valOf(x.value) : fmt(x.value * Math.min(1, k), 0) + (many ? '' : u)), new THREE.Vector3(b.g.position.x, top + b.h * k + 0.2, 0.3), clamp01(k * 3), i === hi); }); } });
  }
  // elenco
  return { object: true, list: true, update(lt, first) { big(listHTML(d, ctx.esc, lt, first), 1, 1); } };
}
