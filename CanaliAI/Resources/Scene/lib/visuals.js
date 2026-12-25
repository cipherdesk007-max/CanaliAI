// Visuali di dati: numero gigante, barre, percentuale, andamento, confronto, elenco. Dichiarate in shot.data o dedotte dalla frase.
import { THREE, ease, seg, clamp01, lerp } from './stage.js';

const TYPES = ['number', 'percent', 'bars', 'line', 'compare', 'list'];
const num = (x) => (typeof x === 'number' && isFinite(x) ? x : typeof x === 'string' && x.trim() && isFinite(Number(x.replace(/\./g, '').replace(',', '.'))) ? Number(x.replace(/\./g, '').replace(',', '.')) : null);
/** 1234567.5 -> "1.234.567,5" (formato italiano, senza dipendere da Intl) */
export function fmt(v, dec = 0, plain = false) {
  const [i, d] = Math.abs(v).toFixed(dec).split('.');
  return (v < 0 ? '-' : '') + (plain ? i : i.replace(/\B(?=(\d{3})+(?!\d))/g, '.')) + (d ? ',' + d : '');
}
const decimals = (v) => (Number.isInteger(v) ? 0 : Math.min(2, (String(v).split('.')[1] || '').length));

/** Controlla e ripulisce shot.data: un dato incompleto o inventato male viene ignorato, mai mostrato a meta'. */
export function cleanData(d) {
  if (!d || typeof d !== 'object' || !TYPES.includes(d.type)) return null;
  const label = String(d.label || '').slice(0, 40), unit = String(d.unit || '').slice(0, 26);
  if (d.type === 'number') { const v = num(d.value); return v === null ? null : { type: 'number', value: v, unit, label, prefix: String(d.prefix || '').slice(0, 3), year: d.year === true }; }
  if (d.type === 'percent') { const v = num(d.value); return v === null || v < 0 || v > 100 ? null : { type: 'percent', value: v, label }; }
  const items = (Array.isArray(d.items) ? d.items : []).slice(0, 5);
  if (d.type === 'list') { const l = items.map((x) => String((x && x.label) || x || '').slice(0, 34)).filter(Boolean); return l.length ? { type: 'list', items: l, label } : null; }
  const q = items.map((x) => ({ label: String((x && x.label) || '').slice(0, 14), value: num(x && x.value) })).filter((x) => x.value !== null && x.value >= 0);
  if (q.length < 2 || !q.some((x) => x.value > 0)) return null;
  return { type: d.type, items: d.type === 'compare' ? q.slice(0, 2) : q, unit, label };
}

const UNITS = 'milioni|miliardi|mila|euro|dollari|anni|secoli|gradi|chilometri|km|metri|chili|kg|tonnellate|litri|ore|minuti|secondi|giorni|volte|persone|neuroni|specie|watt|calorie|abitanti|parole|passi|satelliti|stelle|pianeti|lingue|paesi';
/** Se la frase contiene un numero scritto in cifre, lo mostra: mai numeri che la voce non dice. */
export function dataFromText(text) {
  const s = String(text || '');
  let m = /(\d+(?:[.,]\d+)?)\s*(?:%|per ?cento)/i.exec(s);
  if (m) { const v = Number(m[1].replace(',', '.')); if (v <= 100) return { type: 'percent', value: v, label: '' }; }
  m = new RegExp(`(\\d{1,3}(?:\\.\\d{3})+|\\d+(?:,\\d+)?)\\s+(${UNITS})\\b(?:\\s+di\\s+([a-zà-ù]+))?`, 'i').exec(s);
  if (m) return { type: 'number', value: Number(m[1].replace(/\./g, '').replace(',', '.')), unit: m[2] + (m[3] ? ' di ' + m[3] : ''), label: '', prefix: '', year: false };
  m = /\b(1[0-9]{3}|20[0-4][0-9])\b/.exec(s);
  if (m) return { type: 'number', value: Number(m[1]), unit: '', label: '', prefix: '', year: true };
  m = /(\d{1,3}(?:\.\d{3})+)/.exec(s);
  return m ? { type: 'number', value: Number(m[1].replace(/\./g, '')), unit: '', label: '', prefix: '', year: false } : null;
}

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
    const dec = decimals(d.value);
    return { object: true, update(lt, first) {
      const k = first ? 0.35 + 0.65 * seg(lt, 0, 0.8, ease.outCubic) : seg(lt, 0.15, 1.0, ease.outCubic), v = d.year ? lerp(d.value - 40, d.value, k) : d.value * k;
      big(`<b>${d.prefix || ''}${fmt(k >= 1 ? d.value : v, k >= 1 ? dec : Math.min(dec, 1), d.year)}</b>${d.unit ? `<i>${ctx.esc(d.unit)}</i>` : ''}${d.label ? `<u>${ctx.esc(d.label)}</u>` : ''}`, first ? 1 : seg(lt, 0.1, 0.25, ease.outCubic), 0.86 + 0.14 * seg(lt, first ? -0.2 : 0.1, 0.5, ease.outBack));
    } };
  }
  if (d.type === 'percent') {
    const R = 1.12, y = top + R + 0.32, circle = (r) => new THREE.CatmullRomCurve3(Array.from({ length: 65 }, (_, i) => { const a = Math.PI / 2 - (i / 64) * Math.PI * 2; return new THREE.Vector3(Math.cos(a) * r, Math.sin(a) * r, 0); }));
    const SEG = 200, RAD = 20, g = new THREE.TubeGeometry(circle(R), SEG, 0.19, RAD, false), full = g.index.count, w = new THREE.Group();
    const fillM = new THREE.Mesh(g, accent), cap = new THREE.Mesh(new THREE.SphereGeometry(0.19, 24, 16), accent), start = cap.clone(); start.position.set(0, R, 0);
    const track = new THREE.Mesh(new THREE.TorusGeometry(R, 0.12, 20, 128), mat('matte', neutral)); for (const m of [fillM, cap, track, start]) { m.castShadow = true; w.add(m); }
    w.position.y = y; group.add(w); const lab = label('big');
    return { object: false, center: y, half: R + 0.3, update(lt, first) {
      const k = (first ? 0.3 + 0.7 * seg(lt, 0, 0.9, ease.outCubic) : seg(lt, 0.2, 1.1, ease.inOutCubic)) * (d.value / 100), a = Math.PI / 2 - k * Math.PI * 2;
      g.setDrawRange(0, Math.floor((k * full) / (RAD * 6)) * RAD * 6); cap.position.set(Math.cos(a) * R, Math.sin(a) * R, 0); w.rotation.y = Math.sin(lt * 0.6) * 0.22;
      lab(`<b>${fmt(k * 100, decimals(d.value))}%</b>${d.label ? `<u>${ctx.esc(d.label)}</u>` : ''}`, new THREE.Vector3(0, y, 0), clamp01(lt * 5 + (first ? 1 : 0)));
    } };
  }
  if (d.type === 'bars' || d.type === 'compare' || d.type === 'line') {
    const it = d.items, n = it.length, max = Math.max(...it.map((x) => x.value)), hi = it.findIndex((x) => x.value === max), W = 2.25, step = W / n, H = 1.62, w = Math.min(0.85, step * 0.68);
    if (d.type === 'line') {
      const pts = it.map((x, i) => new THREE.Vector3(-W / 2 + (i / (n - 1)) * W, top + 0.35 + (x.value / max) * (H - 0.2), 0.15)), c = new THREE.CatmullRomCurve3(pts, false, 'centripetal'), S = 160, g = new THREE.TubeGeometry(c, S, 0.07, 14, false), full = g.index.count;
      const m = new THREE.Mesh(g, accent); m.castShadow = true; group.add(m);
      const dots = pts.map((p, i) => { const b = builder(); b.cyl(0.03, 0.03, p.y - top, 'matte', neutral, 12).at(p.x, top + (p.y - top) / 2, 0); b.sph(0.12, 'plastic', i === n - 1 ? P.a : neutral).at(p.x, p.y, 0.15); group.add(b.group); return b.group; });
      const labs = it.map(() => [label('axis'), label('val')]);
      return { object: false, center: top + H / 2, half: H / 2 + 0.3, update(lt, first) { const k = first ? 0.4 + 0.6 * seg(lt, 0, 1, ease.outCubic) : seg(lt, 0.2, 1.4, ease.inOutCubic); g.setDrawRange(0, Math.floor((k * full) / 84) * 84);
        it.forEach((x, i) => { const q = clamp01((k - i / (n - 1)) * 8 + 1); dots[i].visible = q > 0.02; labs[i][0](ctx.esc(x.label), new THREE.Vector3(pts[i].x, top - 0.12, 0.5), 1); labs[i][1](i === 0 || i === n - 1 || i === hi ? `${fmt(x.value, decimals(x.value))}${d.unit ? ' ' + ctx.esc(d.unit) : ''}` : '', new THREE.Vector3(pts[i].x, pts[i].y + 0.32, 0.15), q); }); } };
    }
    const bars = it.map((x, i) => { const b = builder(), h = Math.max(0.06, (x.value / max) * H); b.box(w, h, 0.62, L.name === 'luxury' ? (i === hi ? 'gold' : 'plastic') : 'plastic', i === hi ? P.a : d.type === 'compare' ? P.b : neutral, 0.045).at(0, h / 2, 0); if (i === hi && L.name !== 'neon' && L.name !== 'blueprint') b.group.children[0].material = accent; const g = b.group; g.position.set(-W / 2 + step * (i + 0.5), top, 0.1); group.add(g); return { g, h, lx: label('axis'), lv: label('val') }; });
    return { object: false, center: top + H / 2, half: H / 2 + 0.3, update(lt, first) { bars.forEach((b, i) => { const k = first ? 0.45 + 0.55 * seg(lt, 0, 0.7, ease.outCubic) : Math.max(0.001, seg(lt, 0.12 + i * 0.12, 0.8, L.enter === 'bounce' ? ease.outBack : ease.outCubic)); b.g.scale.y = k; const x = it[i];
      b.lx(ctx.esc(x.label), new THREE.Vector3(b.g.position.x, top - 0.14, 0.75), 1); b.lv(`${fmt(x.value * Math.min(1, k), k >= 1 ? decimals(x.value) : 0)}${d.unit ? ' ' + ctx.esc(d.unit) : ''}`, new THREE.Vector3(b.g.position.x, top + b.h * k + 0.2, 0.3), clamp01(k * 3), i === hi); }); } };
  }
  // elenco
  return { object: true, list: true, update(lt, first) { const row = (x, i) => { const k = first && i === 0 ? 1 : seg(lt, 0.15 + i * 0.35, 0.35, ease.outCubic); return `<li style="opacity:${k.toFixed(3)};transform:translateX(${((1 - k) * 4).toFixed(2)}vmin)"><em>${i + 1}</em>${ctx.esc(x)}</li>`; }; big(`<ol>${d.items.map(row).join('')}</ol>`, 1, 1); } };
}
