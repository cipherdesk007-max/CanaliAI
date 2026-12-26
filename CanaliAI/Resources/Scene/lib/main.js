// Scena: tutto il codice della pagina. Va impacchettato in scene.bundle.js (vedi tools/build-scene.sh).
import { THREE, createStage, installTimeline, ease, seg, rng, clamp01, audio, lerp, shake } from './stage.js';
import { resolveLook, makeMaterials } from './looks.js';
import { Builder, OBJECTS, buildObject, findObject, scoreObjects, NAMED, categoryOf } from './objects.js';
import { environment, backdrop, studio, corridor, city, swarm } from './sets.js';
import { cleanData, dataFromText, buildVisual, numberHTML, listHTML } from './visuals.js';
import { installQA } from './frameqa.js';
import { cleanDuel, duelShot } from './duel.js';
import { mediaShot, loadMedia } from './media.js';
import { installaScienza, scienzaPagina, scienzaFine, scienzaShot, haScienza } from './scienza.js';
import { conAnime, animeShot } from './anime.js';
import { installaLuoghi, preparaLuoghi, haLuogo, luogoShot, luogoAttivo } from './citta-luogo.js';
import { realeShot, realeTesti, haReale, conReale, loadReale } from './reale.js';

// ---------------------------------------------------------------------------------------------
// Spec: iniettato dall'app (window.__spec), oppure ?spec=<base64 JSON> per i test, oppure demo.
// ---------------------------------------------------------------------------------------------
const DEMO = {
  seed: 7, look: 'documentary',
  shots: [
    { style: 'reveal', duration: 4, title: 'Il cervello non dorme mai', subtitle: 'scienza in breve', caption: 'Il tuo cervello lavora anche quando dormi.' },
    { style: 'flythrough', duration: 4, title: '', caption: 'Ogni idea viaggia tra miliardi di neuroni.' },
    { style: 'turntable', duration: 4, title: 'Quanta energia usa', caption: 'Consuma il 20 per cento della tua energia.' },
    { style: 'city', duration: 4, title: '', caption: 'E come una citta con le luci sempre accese.' },
    { style: 'turntable', duration: 4, title: 'Non dorme mai', subtitle: '', caption: 'Ecco perche il cervello non si spegne mai.' },
  ],
};
const query = new URLSearchParams(location.search), LIVE = query.has('live');
function readSpec() {
  if (window.__spec) return window.__spec;
  const q = query.get('spec');
  if (q) {
    try { return JSON.parse(decodeURIComponent(escape(atob(q.replace(/-/g, '+').replace(/_/g, '/'))))); }
    catch (e) { console.error('spec non valido', e); }
  }
  return DEMO;
}
const spec = readSpec();
const SHOTS = Array.isArray(spec.shots) && spec.shots.length ? spec.shots : DEMO.shots;

// argomento del video: serve a scegliere oggetti coerenti per le frasi che non nominano niente di concreto
const topicObjects = findObject([spec.topic, SHOTS.map((s) => `${s.title || ''} ${s.caption || ''}`).join(' ')].join(' '));
const category = topicObjects.length ? categoryOf(topicObjects[0]) : 'generic';
// vecchi progetti senza look: uno coerente con l'argomento, mai neon
const LOOK_BY_CATEGORY = { tech: 'blueprint', space: 'cinematic', nature: 'nature', luxury: 'luxury', money: 'luxury', food: 'pastel', history: 'cinematic', media: 'synthwave' };
const L = resolveLook(spec.look || query.get('look') ? spec : { ...spec, look: LOOK_BY_CATEGORY[category] });
// l'atmosfera (la stessa della musica) rallenta o ravviva i movimenti del look
const MOOD_ENERGY = { energetic: 1.15, tense: 1, epic: 0.95, warm: 0.9, calm: 0.85, mysterious: 0.85 };
const P = L.P, EN = L.energy * (MOOD_ENERGY[spec.mood] || 1);
// colpi della colonna sonora (spec.cues): l'inquadratura fa un piccolo scatto nello stesso istante
const PUNCH = { impact: 1, braam: 1, hit: 0.7, glitch: 0.5 };
const CUES = (Array.isArray(spec.cues) ? spec.cues : []).filter((c) => c && isFinite(c.t) && PUNCH[c.kind]);
const punch = (t) => { let v = 0; for (const c of CUES) { const d = t - c.t; if (d >= 0 && d < 0.6) v = Math.max(v, PUNCH[c.kind] * Math.exp(-d * 8)); } return v; };
const landscape = innerWidth > innerHeight;

// ---------------------------------------------------------------- pagina e caratteri
const $ = (id) => document.getElementById(id);
const titleEl = $('title'), captionEl = $('caption'), progressEl = $('progress'), bigEl = $('big'), labelsEl = $('labels'), scrimEl = $('scrim');
document.body.classList.add('look-' + L.name, L.dark ? 'dark' : 'light');
if (landscape) document.body.classList.add('landscape');
{
  const r = document.documentElement.style, c = L.css;
  const vars = { a: P.a, b: P.b, bg: P.bg, accent: c.onHex, font: c.font, 'cap-font': c.capFont || c.font, weight: c.weight, 'cap-weight': c.capWeight, spacing: c.spacing, tsize: c.size, color: c.color, shadow: c.shadow, plate: c.plate, radius: c.radius, cap: c.cap,
    upper: c.upper ? 'uppercase' : 'none', 'cap-upper': c.capUpper ? 'uppercase' : 'none', align: c.align, italic: c.italic ? 'italic' : 'normal', border: c.border || 'transparent' };
  for (const k in vars) r.setProperty('--' + k, String(vars[k]));
  document.documentElement.style.background = document.body.style.background = P.top;
  if (c.rule) document.body.classList.add('rule'); if (c.box) document.body.classList.add('boxed');
}
const esc = (x) => String(x || '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

// timeline: ogni shot dura almeno 2 s (regola), start calcolato in sequenza se mancante
let cursor = 0;
const shots = SHOTS.map((s, i) => {
  const duration = Math.max(2, Number(s.duration) || 4);
  const start = typeof s.start === 'number' ? s.start : cursor;
  cursor = start + duration;
  return { ...s, index: i, start, duration, end: start + duration, duel: cleanDuel(s.duel, duration), media: (Array.isArray(s.media) ? s.media : []).filter((x) => /^data:image\/(jpeg|png);base64,/.test(x)).slice(0, 6) };
});
conAnime(shots);
preparaLuoghi(shots, spec);
const DURATION = shots[shots.length - 1].end;

// ---------------------------------------------------------------- cosa si vede in ogni shot
{
  // l'oggetto lo decide la frase detta; se non nomina niente: quello dell'argomento, poi l'ultimo nominato, poi un altro nominato nel video.
  // Se tutto il video non nomina niente si vede solo il luogo: mai un oggetto a caso, mai una forma astratta.
  const own = scoreObjects(spec.topic), all = scoreObjects(SHOTS.map((s) => `${s.title || ''} ${s.caption || ''}`).join(' '));
  const main = (own.find(([, q]) => q >= NAMED) || all.find(([, q]) => q >= NAMED) || [''])[0], used = {}; let prev = '', prev2 = '', last = '', dataUsed = 0;
  const LUOGHI = ['flythrough', 'city'], nominati = all.map(([x]) => x);
  shots.forEach((s, i) => {
    if (s.anime || s.duel || s.media.length || haScienza(s) || haLuogo(s)) { s.dat = null; s.obj = ''; return; }
    let k = OBJECTS[s.object] ? s.object : '';
    if (!k && spec.autoObjects !== false) {
      const sc = scoreObjects(s.title, s.caption), named = sc.filter(([, q]) => q >= NAMED).map(([x]) => x);
      k = named[0] || ''; if (k && (k === prev || (used[k] || 0) >= 3)) k = named.find((x) => x !== prev && (used[x] || 0) < 3 && categoryOf(x) !== 'generic') || k;
      if (k) last = k;
      else if (main && !(prev === main && prev2 === main)) k = main;
      else if (last && last !== prev) k = last;
      else if (!main && sc.length && sc[0][0] !== prev) k = sc[0][0];
    }
    if (!k && spec.autoObjects !== false) k = nominati.find((x) => x !== prev) || nominati[0] || '';
    s.obj = k; if (!k && !OBJECTS[s.object]) s.style = s.style in { flythrough: 1, city: 1 } ? s.style : LUOGHI[i % 2]; used[s.obj] = (used[s.obj] || 0) + 1; prev2 = prev; prev = s.obj;
    s.dat = cleanData(s.data) || (s.data === undefined && spec.autoData !== false && dataUsed < Math.ceil(shots.length / 2) ? cleanData(dataFromText(s.caption)) : null);
    if (s.dat) dataUsed++;
  });
}

// ---------------------------------------------------------------- stage
const fixedSamples = Number(query.get('rs')) || Number(spec.samples) || 0;
const stage = createStage({
  background: P.bg, exposure: L.exposure, toneMapping: L.tone, environment: environment(L), envIntensity: L.envIntensity, bloom: LIVE ? null : L.bloom,
  samples: LIVE ? 1 : clamp01((fixedSamples || 8) / 32) * 32, shutter: L.shutter,
  finish: { grain: L.grain, vignette: L.vignette, aberration: L.aberration, sat: L.sat, contrast: L.contrast, scan: L.scan || 0, bars: L.bars && landscape ? 0.055 : 0 },
});
const { scene, camera, renderer, finish } = stage;
const mat = makeMaterials(L), sky = backdrop(L);
if (L.fog) scene.fog = new THREE.FogExp2(new THREE.Color(P.bg).getHex(), L.fog);
scene.add(sky);
const FOV = landscape ? 34 : 44;
camera.fov = FOV; camera.updateProjectionMatrix();

// ---- luci: chiave con ombra morbida (campionata), cielo, due controluce colorate se il look le prevede ----
const key = new THREE.DirectionalLight(L.key.color, L.key.k), keyBase = new THREE.Vector3(), KEY = new THREE.Vector3(...L.key.pos);
key.castShadow = true;
key.shadow.mapSize.set(2048, 2048);
Object.assign(key.shadow.camera, { left: -8, right: 8, top: 9, bottom: -8, near: 0.5, far: 40 });
key.shadow.bias = -0.0004; key.shadow.normalBias = 0.025;
const hemi = new THREE.HemisphereLight(L.hemi.sky, L.hemi.ground, L.hemi.k); scene.add(key, key.target, hemi);
const rimA = new THREE.PointLight(P.a, L.rim, 0, 2), rimB = new THREE.PointLight(P.b, L.rim, 0, 2);
if (L.rim) scene.add(rimA, rimB);
installaLuoghi({ stage, sky, hemi, key, rimA, rimB });
installaScienza({ stage, sky, key, rimA, rimB, KEY });
const spread = L.name === 'documentary' || L.name === 'pastel' ? 0.9 : 0.45;
stage.accum.onSample = (i, n, u, v) => { if (n < 2) return; const a = 6.2832 * u, r = spread * Math.sqrt(v); key.position.set(keyBase.x + Math.cos(a) * r, keyBase.y, keyBase.z + Math.sin(a) * r); };
const lightAt = (x, y, z) => { key.target.position.set(x, y, z); keyBase.set(x + KEY.x, y + KEY.y, z + KEY.z); key.position.copy(keyBase); rimA.position.set(x - 3.6, y + 2.2, z - 2.2); rimB.position.set(x + 3.8, y + 1.2, z - 1.6); };
const lens = (k, focus) => { stage.accum.dof.aperture = L.lens * k; stage.accum.dof.focus = Math.max(0.5, focus); };
const handheld = (lt, seed) => { if (!L.shake) return; const s = shake(lt, L.shake, seed); camera.rotateX(s.pitch); camera.rotateY(s.yaw); camera.rotateZ(s.roll); };
/** Sposta l'inquadratura senza deformare: il soggetto sta sopra i sottotitoli (verticale) o a destra del titolo (orizzontale). */
const frameShift = (x, y) => { const c = window.__taglio; /* copertina: inquadratura scelta da copertina.js */ if (c) return camera.setViewOffset(innerWidth, innerHeight, c.x * innerWidth, c.y * innerHeight, c.w * innerWidth, c.h * innerHeight); camera.setViewOffset(innerWidth, innerHeight, x * innerWidth, y * innerHeight, innerWidth, innerHeight); };

// ---------------------------------------------------------------- etichette agganciate alla scena
function labelFactory(host) {
  return (cls) => {
    const el = document.createElement('div'); el.className = 'lab ' + cls; host.appendChild(el); let last = null; const v = new THREE.Vector3();
    return (html, pos, opacity, hot) => {
      if (html !== last) { el.innerHTML = html; last = html; }
      el.classList.toggle('hot', Boolean(hot));
      host.userData.push(() => { v.copy(pos).project(camera); el.style.opacity = html ? String(opacity) : '0'; const w = (el.offsetWidth / innerWidth) * 100, x = ((v.x + 1) / 2) * 100; /* sempre dentro al fotogramma */ el.style.left = `${cls === 'call' ? Math.max(4, Math.min(95 - w, x)) : Math.max(w / 2 + 3, Math.min(97 - w / 2, x))}%`; el.style.top = `${((1 - v.y) / 2) * 100}%`; });
    };
  };
}

// ---------------------------------------------------------------- entrata del soggetto, diversa per look
function enter(hero, lt, s, base) {
  const first = s.index === 0, d0 = first ? -0.12 : 0.05; let k = 1, y = 0, sx = 1, sy = 1, ry = 0;
  switch (L.enter) {
    // dopo uno stacco il soggetto si riconosce gia' dal primo fotogramma: l'entrata parte da meta' misura, mai da zero
    case 'pop': k = 0.55 + 0.45 * seg(lt, d0, 0.55, ease.outBack); ry = (1 - seg(lt, d0, 0.9, ease.outCubic)) * -1.0; break;
    case 'bounce': { const q = seg(lt, d0, 1.0, ease.outElastic); sy = Math.max(0.5, 0.55 + 0.45 * q); sx = 1 + (1 - q) * 0.2; } break;
    case 'rise': y = (1 - seg(lt, d0, 0.7, ease.outExpo)) * 0.9; k = 0.65 + 0.35 * seg(lt, d0, 0.35, ease.outCubic); ry = (1 - seg(lt, d0, 0.9, ease.outCubic)) * 0.7; break;
    case 'grow': k = 0.6 + 0.4 * seg(lt, d0, 0.9, ease.outCubic); ry = (1 - k) * 1.2; break;
    case 'draw': k = 1; break;
    default: k = 0.9 + 0.1 * seg(lt, d0, 1.6, ease.outCubic); ry = (1 - seg(lt, d0, 2.2, ease.outCubic)) * -0.5;
  }
  // gancio: al fotogramma 0 il soggetto e' gia' in scena
  if (first) { k = Math.max(0.62, k); sy = Math.max(0.7, sy); y = Math.min(0.5, y); }
  if (s.enterFast) { k = Math.max(0.95, k); y = 0; }
  hero.scale.set(k * sx, k * sy, k * sx); hero.position.y = base + y; return ry;
}
function drawOn(hero, lt, first) {   // progetto tecnico: le linee si tracciano, poi compare il pieno
  const k = first ? 0.35 + 0.65 * seg(lt, 0, 1.0, ease.inOutSine) : 0.25 + 0.75 * seg(lt, 0, 1.1, ease.inOutSine);
  hero.traverse((o) => { if (o.userData.edges) { const n = (o.userData.n ??= o.geometry.instanceCount); o.geometry.instanceCount = Math.max(1, Math.round(n * k)); } });
}

/** Il soggetto: oggetto + riflesso nel pavimento lucido + eventuale didascalia tecnica. */
function subject(group, s, size, base, mirror, label) {
  const hero = s.obj ? buildObject(s.obj, mat, L, size) : Object.assign(new THREE.Group(), { userData: { half: size / 2, width: 0, label: '', known: false } }), half = hero.userData.half; if (s.obj) s.sees = () => (half * hero.getWorldScale(new THREE.Vector3()).y) / (camera.position.distanceTo(hero.getWorldPosition(new THREE.Vector3())) * Math.tan((camera.fov * Math.PI) / 360)); const known = hero.userData.known; group.add(hero); if (s.obj) s.eroe = hero;
  let twin = null; if (mirror) { twin = new THREE.Group(); twin.scale.y = -1; const c = hero.clone(true); twin.add(c); twin.userData.c = c; group.add(twin); }
  const call = L.name === 'blueprint' && known && !s.dat ? label('call') : null;
  const float = L.name === 'documentary' || L.name === 'nature' || L.name === 'cinematic' ? 0.015 : 0.05, y0 = base + half + (float > 0.02 ? 0.12 : 0.02);
  return { hero, half, y: y0, width: hero.userData.width, update(lt, spin = 1) {
    const { low } = audio(s.start + lt), ry = enter(hero, lt, s, y0);
    hero.position.y += Math.sin(lt * 1.3) * float; hero.scale.multiplyScalar(1 + low * 0.025);
    hero.rotation.y = ry + Math.sin(lt * 0.75 * EN - 0.5) * 0.5 * spin;
    const h = hero.userData.hands; if (h) { h[2].rotation.z = 2.2 - lt * 1.05; h[1].rotation.z = -0.6 - lt * 0.09; }
    if (L.enter === 'draw') drawOn(hero, lt, s.index === 0);
    if (twin) { twin.userData.c.position.copy(hero.position); twin.userData.c.rotation.copy(hero.rotation); twin.userData.c.scale.copy(hero.scale); }
    if (call) call(`<s></s>${esc(hero.userData.label)}`, group.localToWorld(new THREE.Vector3(hero.userData.width * 0.12, hero.position.y + half * 1.04, 0)), seg(lt, s.index === 0 ? 0.3 : 0.9, 0.3, ease.outCubic));
  } };
}

// ---------------------------------------------------------------- movimenti di camera da studio
const MOVES = {
  orbit: (k, e) => [lerp(-0.5, 0.5, k) * e, lerp(1.0, 0.35, k), lerp(7.6, 6.9, k)],
  push: (k, e) => [lerp(0.22, -0.08, k) * e, lerp(0.7, 0.25, k), lerp(8.8, 6.4, k)],
  crane: (k, e) => [lerp(0.35, 0.1, k) * e, lerp(3.4, 0.5, k), lerp(8.0, 7.0, k)],
  low: (k, e) => [lerp(0.42, -0.3, k) * e, lerp(-0.55, -0.25, k), lerp(7.4, 6.7, k)],
  pull: (k, e) => [lerp(-0.3, 0.12, k) * e, lerp(0.3, 0.9, k), lerp(6.0, 7.6, k)],
};
const MOVE_ORDER = { neon: ['orbit', 'low', 'push', 'crane'], cinematic: ['push', 'low', 'pull', 'orbit'], documentary: ['push', 'orbit', 'crane', 'pull'], pastel: ['orbit', 'crane', 'push', 'pull'], synthwave: ['low', 'push', 'orbit', 'low'], nature: ['orbit', 'push', 'low', 'pull'], blueprint: ['crane', 'orbit', 'pull', 'crane'], luxury: ['orbit', 'low', 'push', 'orbit'] }[L.name];

function studioShot(group, s, rand, ctx, ped) {
  const set = studio(L, mat, rand, ped), d = s.dat; group.add(set.group);
  let subj = null, vis = null, cy, half;
  // soggetto e grafico in un gruppo a parte: per stare tra i testi si rimpicciolisce lui, la camera resta dov'e' (indietreggiando finirebbe sotto le colline)
  const rig = new THREE.Group(); group.add(rig);
  if (d) vis = buildVisual(d, { ...ctx, top: set.top, label: (cls) => { const put = ctx.label(cls); return (html, pos, o, hot) => put(html, rig.localToWorld(pos), o, hot); } }, rig);
  if (!vis || vis.object) subj = subject(rig, s, vis ? 1.75 : 2.25, set.top, set.mirror, ctx.label);
  if (subj) { cy = subj.y; half = subj.half; } else { cy = vis.center; half = vis.half; }
  const move = MOVES[MOVE_ORDER[(s.index + (Number(spec.seed) || 0)) % MOVE_ORDER.length]], e = lerp(0.75, 1, clamp01(EN)), chart = Boolean(d && !vis.object), TAN = Math.tan((FOV * Math.PI) / 360);
  /** Verticale con un dato: soggetto o grafico stanno nella fascia libera tra i testi (misurata), senza passare dietro a titolo e numero. */
  const place = () => {
    const y = s.lay, fit = (f) => { if (vis.step) vis.col = Math.min(24, ((0.95 * vis.step) / (2 * Math.max(move(0, e)[2], move(1, e)[2]) * 1.08 * f * TAN)) * (innerHeight / Math.min(innerWidth, innerHeight)) * 100); return f; };
    if (!y || landscape) return { f: fit(1), sy: null };
    const near = Math.min(move(0, e)[2], move(1, e)[2]) * (chart ? 1.06 : 1), need = Math.max((half * (chart ? 1 : 1.1)) / (TAN * Math.max(0.16, y.bottom - y.top)), chart ? vis.width / 2 / (TAN * (innerWidth / innerHeight) * 0.88) : 0);
    return { f: fit(Math.max(1, need / near)), sy: 0.5 - (y.top + y.bottom) / 2 };
  };
  return (lt) => {
    const k = clamp01(lt / s.duration), q = L.name === 'documentary' || L.name === 'blueprint' ? ease.inOutSine(k) : lerp(k, ease.inOutSine(k), 0.6), { f, sy } = d ? place() : { f: 1, sy: null };
    if (rig.scale.x !== 1 / f) { rig.scale.setScalar(1 / f); rig.position.y = set.top * (1 - 1 / f); rig.updateMatrixWorld(true); }
    if (vis && 'k' in vis) vis.k = 1 / f; // prima la misura, poi le etichette che ci si appoggiano
    set.update(s.start + lt); if (subj) subj.update(lt); if (vis) vis.update(lt, s.index === 0);
    let [a, y, r] = move(q, e); if (chart) { a *= 0.6; r *= 1.06; y = lerp(0.35, y, 0.5); } if (s.index === 0) r *= 1 + 0.1 * (1 - seg(lt, 0, 0.6, ease.outCubic)); const at = set.top + (cy - set.top) / f;
    camera.position.set(Math.sin(a) * r, Math.max(0.28, at + y), Math.cos(a) * r);
    camera.lookAt(0, at, 0); lightAt(0, 0.6, 0);
    if (landscape) frameShift(d ? -0.2 : -0.13, vis && vis.object ? 0.02 : 0.03); else frameShift(0, sy !== null ? sy : vis && vis.object ? -0.035 : s.title ? 0.03 : 0.055);
    lens(1, camera.position.distanceTo(new THREE.Vector3(0, at, 0)) - (half * 0.4) / f);
  };
}

// ---------------------------------------------------------------------------------------------
// Stili di shot del regista. Il look cambia set e movimento; il soggetto viene dalla frase.
// ---------------------------------------------------------------------------------------------
const STYLES = {
  reveal: (group, s, rand, ctx) => studioShot(group, s, rand, ctx, false),
  turntable: (group, s, rand, ctx) => studioShot(group, s, rand, ctx, true),

  // Si vola in un corridoio verso il soggetto, che resta sempre al centro.
  flythrough(group, s, rand, ctx) {
    if (s.dat) return studioShot(group, s, rand, ctx, true);
    const len = 36, set = corridor(L, mat, rand, len); group.add(set.group);
    const travel = lerp(8, 12, clamp01(EN - 0.3))  /* da piu' lontano il soggetto, dopo lo stacco, e' un puntino */, z0 = 6, end = z0 - travel - 5.6, h = new THREE.Group(); h.position.z = end; group.add(h);
    const subj = subject(h, s, 2.2, set.camY - 1.25, set.mirror, ctx.label);
    return (lt) => {
      const k = clamp01(lt / s.duration), q = lerp(k, ease.outCubic(k), 0.55), z = z0 - travel * q; set.update(s.start + lt); subj.update(lt);
      camera.position.set(Math.sin(k * 3.0 + s.index) * 0.35 * (1 - k * 0.6), set.camY + Math.sin(k * 2.2) * 0.12, z);
      camera.lookAt(0, lerp(set.camY - 0.05, subj.y, q), end); if (L.name === 'neon') camera.rotateZ(Math.sin(lt * 0.5) * 0.08);
      lightAt(0, 0.6, lerp(z - 5, end, clamp01(q * 1.1))); frameShift(landscape ? -0.1 : 0, landscape ? 0.02 : 0.05); lens(0.5, Math.max(3, z - end));
    };
  },

  // Vista dall'alto: il soggetto e' il monumento al centro.
  city(group, s, rand, ctx) {
    if (s.dat) return studioShot(group, s, rand, ctx, false);
    const set = city(L, mat, rand); group.add(set.group); const subj = subject(group, s, 2.5, 0.12, false, ctx.label), dir = rand() < 0.5 ? 1 : -1;
    return (lt) => {
      const k = ease.inOutSine(clamp01(lt / s.duration)), a = dir * lerp(-0.75, 0.25, k) * lerp(0.7, 1, EN); set.update(s.start + lt); subj.update(lt);
      const r = lerp(12.5, 8.6, k); camera.position.set(Math.sin(a) * r, lerp(8.2, 4.6, k), Math.cos(a) * r);
      camera.lookAt(0, 1.35, 0); lightAt(0, 0.5, 0); frameShift(landscape ? -0.12 : 0, landscape ? 0.02 : 0.05); lens(L.dark ? 0.45 : 1.1, r);
    };
  },

  // Sciame di sfere (o foglie) che orbita attorno al soggetto.
  orbs(group, s, rand, ctx) {
    if (s.dat) return studioShot(group, s, rand, ctx, true);
    const set = studio(L, mat, rand, false), sw = swarm(L, mat, rand); group.add(set.group, sw.group); const subj = subject(group, s, 1.95, 0.35, set.mirror, ctx.label);
    return (lt) => {
      const k = clamp01(lt / s.duration); set.update(s.start + lt); sw.update(lt, s, EN); subj.update(lt); const a = lerp(0.4, -0.35, k) * lerp(0.7, 1, EN), r = lerp(7.8, 7.0, ease.inOutSine(k));
      camera.position.set(Math.sin(a) * r, subj.y + lerp(0.9, 0.5, k), Math.cos(a) * r); camera.lookAt(0, subj.y, 0); lightAt(0, 0.6, 0); frameShift(landscape ? -0.13 : 0, landscape ? 0.03 : s.title ? 0.03 : 0.055); lens(0.5, r);
    };
  },
};

// ---------------------------------------------------------------- costruzione pigra: nei video lunghi restano in memoria 3 scene
const built = new Map();
function getShot(i) {
  if (built.has(i)) { const b = built.get(i); built.delete(i); built.set(i, b); return b; }
  const s = shots[i], group = new THREE.Group(), host = document.createElement('div'); host.userData = []; labelsEl.appendChild(host); scene.add(group);
  const ctx = { L, mat, esc, builder: () => new Builder(mat, L), label: labelFactory(host), big: (html, o, k) => { if (bigEl.innerHTML !== html) bigEl.innerHTML = html; bigEl.style.opacity = String(o); bigEl.style.transform = `scale(${k})`; } };
  // fin dove arrivano titolo e sottotitolo (0 = in alto, 1 = in basso), animazione esclusa
  const underTitle = () => titleEnd;
  const env = { L, camera, landscape, lightAt, lens, frameShift, underTitle, host, esc }, special = s.anime ? (g, x, r, e) => animeShot(g, x, r, { ...e, renderer }) : haScienza(s) ? scienzaShot : haLuogo(s) ? luogoShot : s.media.length ? mediaShot : s.duel ? duelShot : haReale(s) ? (g, x, r, e) => realeShot(g, x, r, { ...ctx, ...e, shots }) : null;
  const update = special ? special(group, s, rng((Number(spec.seed) || 7) * 101 + s.index * 7 + 3), env) : (STYLES[s.style] || STYLES.reveal)(group, s, rng((Number(spec.seed) || 7) * 101 + s.index * 7 + 3), ctx);
  const b = { s, group, host, update, i }; built.set(i, b);
  while (built.size > 3) { const [k, o] = built.entries().next().value; built.delete(k); scene.remove(o.group); o.host.remove(); o.group.traverse((m) => { if (m.geometry) m.geometry.dispose(); if (m.material && !m.material.userData.shared) m.material.dispose(); }); }
  return b;
}

// ---------------------------------------------------------------- testi
const fitText = (el, max, minK) => { let k = 1; el.style.setProperty('--fit', 1); for (; k > minK; k -= 0.05) { el.style.setProperty('--fit', k.toFixed(2)); const lh = parseFloat(getComputedStyle(el).lineHeight) || 1, inner = el.firstElementChild || el; if (inner.getBoundingClientRect().height <= lh * max * 1.08 && el.scrollWidth <= el.clientWidth + 1) break; } };
let titleEnd = 0, shown = -1, words = [], times = [], groups = [];
function setTexts(s) {
  scienzaPagina(s);
  realeTesti(s, L);
  document.body.classList.toggle('duel', Boolean(s.duel && ['vs', 'azione', 'vittoria'].includes(s.duel.mode)));
  shown = s.index; bigEl.innerHTML = ''; bigEl.style.opacity = '0'; bigEl.className = 'card' + (s.dat && s.dat.type === 'list' ? ' list' : '');
  titleEl.className = 'card pos-' + (['top', 'center', 'low'].includes(s.titlePos) ? s.titlePos : 'top') + (s.titlePlate ? ' plated' : '');
  titleEl.innerHTML = s.title ? `<span class="t">${String(s.title).split('').map((c) => `<span class="c">${esc(c)}</span>`).join('')}</span>${s.subtitle ? `<small>${esc(s.subtitle)}</small>` : ''}` : '';
  // parole intere: senza questo il titolo andrebbe a capo a meta' parola
  if (s.title) titleEl.firstElementChild.innerHTML = String(s.title).split(/\s+/).map((w) => `<span class="wd">${[...w].map((c) => `<span class="c">${esc(c)}</span>`).join('')}</span>`).join(' ');
  if (L.css.anim === 'tracking') titleEl.style.setProperty('--track', '0em');   // non deve contare il fotogramma visto prima
  if (s.title) { fitText(titleEl, landscape ? 3 : s.dat ? 1 : 2, 0.55); if (s.titleScale) titleEl.style.setProperty('--fit', (Number(titleEl.style.getPropertyValue('--fit')) * num(s.titleScale, 1, 0.4, 1)).toFixed(3)); }
  // il fondo del titolo si misura una volta sola, nel momento in cui le lettere sono piu' larghe: uguale per tutta la scena
  if (L.css.anim === 'tracking') titleEl.style.setProperty('--track', '0.05em');
  titleEnd = s.title && titleEl.className.includes('pos-top') ? (titleEl.offsetTop + titleEl.offsetHeight) / innerHeight : 0;
  // sottotitoli parola per parola: gruppi brevi, si accende la parola che la voce sta dicendo
  const tk = String(s.caption || '').split(/\s+/).filter(Boolean); captionEl.classList.toggle('noplate', s.captionPlate === false); groups = [];
    captionEl.innerHTML = `<div class="plate">${tk.map((w) => `<span class="w">${esc(w)}</span>`).join(' ')}</div>`; words = [...captionEl.querySelectorAll('.w')];
  const wt = Array.isArray(s.wordTimes) && s.wordTimes.length === tk.length && s.wordTimes.every((x, i, a) => isFinite(x) && (!i || x >= a[i - 1])) ? s.wordTimes : null;
  const start = typeof s.speechStart === 'number' ? s.speechStart : 0.25, dur = typeof s.speechDur === 'number' && s.speechDur > 0 ? s.speechDur : Math.max(0.5, s.duration - 0.8);
  const weights = tk.map((w) => 2 + w.length + (/[.,!?:;]$/.test(w) ? 3 : 0)), sum = weights.reduce((a, b) => a + b, 0) || 1; let acc = 0;
  times = wt ? wt.map((t0, i) => [t0, i + 1 < wt.length ? wt[i + 1] : Math.max(t0 + 0.1, start + dur)]) : weights.map((w) => { const t0 = start + (acc / sum) * dur; acc += w; return [t0, start + (acc / sum) * dur]; });
  // gruppi di massimo 4 parole che stanno su UNA riga (misurata davvero); se una parola sola non ci sta, si riduce il corpo
  captionEl.style.setProperty('--fit', 1); const plate = captionEl.firstElementChild, pad = parseFloat(getComputedStyle(plate).paddingLeft) * 2 + 4, room = captionEl.clientWidth - pad, W = words.map((el) => el.offsetWidth), gap = words.length > 1 ? Math.max(1, words[1].offsetLeft - words[0].offsetLeft - W[0]) : 0; // spazio vero: nei caratteri a passo fisso e' il doppio
  let cur = [], len = 0; const push = () => { if (cur.length) groups.push(cur); cur = []; len = 0; };
  tk.forEach((w, i) => { if (cur.length && (cur.length >= 4 || len + gap + W[i] > room)) push(); cur.push(i); len += (cur.length > 1 ? gap : 0) + W[i]; if (/[.!?:;]$/.test(w)) push(); }); push();
  // niente parola orfana da sola in coda alla frase, se c'e' posto spostandone una
  for (let k = 1; k < groups.length; k++) { const a = groups[k - 1], b = groups[k]; if (b.length === 1 && a.length > 2 && !/[.!?:;]$/.test(tk[a.at(-1)]) && W[a.at(-1)] + gap + W[b[0]] <= room) b.unshift(a.pop()); }
  const widest = Math.max(1, ...W); if (widest > room) captionEl.style.setProperty('--fit', Math.max(0.5, (room / widest) * 0.98).toFixed(3));
  layoutData(s);
}
/** Numero ed elenco: sotto al titolo (quante righe abbia), dentro ai margini e sopra ai sottotitoli. Si misura il valore FINALE, non quello del conteggio. */
function layoutData(s) {
  titleEl.style.transform = 'none'; bigEl.style.top = ''; bigEl.style.transform = 'none'; for (const k of ['--bk', '--ik']) bigEl.style.setProperty(k, 1); s.lay = null; if (!s.dat) return;
  const H = innerHeight, cap = captionEl.getBoundingClientRect().top || H * 0.65, under = s.title ? titleEl.getBoundingClientRect().bottom : H * 0.12, list = s.dat.type === 'list', scale = num(s.bigScale, 1, 0.3, 1);
  if (list || s.dat.type === 'number') {
    if (under + H * 0.02 > parseFloat(getComputedStyle(bigEl).top)) bigEl.style.top = `${(under + H * 0.02).toFixed(1)}px`;
    bigEl.innerHTML = list ? listHTML(s.dat, esc) : numberHTML(s.dat, esc); const set = (k, v) => bigEl.style.setProperty(k, v.toFixed(3)), limit = cap - H * 0.015;
    let k = scale; set('--bk', k); set('--ik', k);
    if (list) while (k > 0.45 && (bigEl.getBoundingClientRect().bottom > limit || bigEl.scrollWidth > bigEl.clientWidth + 1)) set('--bk', (k -= 0.04));
    else for (const [tag, v] of [['b', '--bk'], ['i', '--ik']]) { const el = bigEl.querySelector(tag); if (!el) continue; const c = getComputedStyle(el), g = document.createRange(); g.selectNodeContents(el); const w = g.getBoundingClientRect().width + parseFloat(c.paddingLeft) + parseFloat(c.paddingRight), room = bigEl.clientWidth * 0.96; if (w > room) set(v, (scale * room) / w); }
    // titolo lungo: il numero si abbassa anche in altezza
    if (!list) for (let q = 0; q < 14 && bigEl.getBoundingClientRect().bottom > limit; q++) for (const v of ['--bk', '--ik']) set(v, Number(bigEl.style.getPropertyValue(v)) * 0.93);
    s.lay = { top: bigEl.getBoundingClientRect().bottom / H + 0.008, bottom: cap / H + 0.03 }; bigEl.innerHTML = '';
  } else s.lay = { top: under / H + 0.02, bottom: cap / H - 0.015 };
}

const hasText = (s) => Boolean(s.title || (s.dat && (s.dat.type === 'number' || s.dat.type === 'list')));
function animTexts(s, lt) {
  // sottotitoli
  if (words.length) {
    const idx = times.findIndex(([, t1]) => lt < t1), active = idx === -1 ? words.length - 1 : idx, g = groups.find((x) => x.includes(active)) || [];
    words.forEach((el, i) => { const on = i === active && lt >= times[i][0]; el.style.display = g.includes(i) ? 'inline-block' : 'none'; el.className = 'w' + (on ? ' on' : ''); });
    const p = seg(lt, g.length ? times[g[0]][0] : 0, 0.16, ease.outBack), first = s.index === 0 && g[0] === 0; captionEl.firstElementChild.style.transform = `scale(${first ? 1 : 0.92 + 0.08 * p})`;
  }
  const co = 1 - seg(lt, s.duration - 0.2, 0.15, ease.linear); captionEl.style.opacity = String(s.caption ? (s.index === 0 ? co : clamp01(seg(lt, 0.02, 0.1, ease.linear) * co)) : 0);
  // titolo: al fotogramma 0 e' gia' leggibile nel primo shot
  const first = s.index === 0, d0 = first ? -0.5 : 0.3, out = 1 - seg(lt, s.duration - 0.35, 0.25, ease.inOutSine), k = seg(lt, d0, 0.55, ease.outCubic), cs = titleEl.querySelectorAll('.c'), n = cs.length || 1; let op = clamp01(seg(lt, d0, 0.3, ease.linear) * out), tf = '';
  const ch = (fn) => cs.forEach((c, i) => fn(c, i));
  switch (L.css.anim) {
    case 'flicker': { const q = (lt - d0) * 24, f = q > 11 || q < 0 ? 1 : [0.2, 1, 0.3, 0.1, 1, 1, 0.4, 1, 0.7, 1, 0.85, 1][Math.floor(q)]; op *= f; break; }
    case 'tracking': titleEl.style.setProperty('--track', `${((1 - seg(lt, d0, 2.4, ease.outCubic)) * 0.05).toFixed(4)}em`); break;
    case 'slide': tf = `translateX(${((1 - k) * -9).toFixed(3)}vmin)`; break;
    case 'pop': ch((c, i) => { c.style.transform = `translateY(${((1 - seg(lt, d0 + (i / n) * 0.3, 0.4, ease.outBack)) * 0.5).toFixed(3)}em) scale(${Math.max(0, seg(lt, d0 + (i / n) * 0.3, 0.4, ease.outBack)).toFixed(3)})`; }); break;
    case 'skew': tf = `translateX(${((1 - k) * 14).toFixed(3)}vmin) skewX(${(-6 - (1 - k) * 14).toFixed(2)}deg)`; break;
    case 'type': ch((c, i) => { c.style.opacity = lt >= d0 + (i / n) * 0.7 ? '1' : '0'; }); break;
    default: tf = `translateY(${((1 - k) * 2.2).toFixed(3)}vh)`;
  }
  titleEl.style.setProperty('--rule', k.toFixed(3)); titleEl.style.opacity = String(s.title ? op : 0); titleEl.style.transform = tf;
  // l'ombra dietro ai testi resta ferma sullo stacco se anche la scena vicina ha dei testi: accendersi e spegnersi a ogni taglio sembra un lampo
  const near = (i) => Boolean(shots[i] && hasText(shots[i])); scrimEl.style.opacity = String(hasText(s) ? clamp01((near(s.index - 1) || first ? 1 : k) * (near(s.index + 1) || s.index === shots.length - 1 ? 1 : out)) : 0);
}

// ---------------------------------------------------------------- stacchi: ogni look ha il suo, breve e mai al buio
const wipeCol = (hex) => finish.u.wipeColor.value.set(hex).convertLinearToSRGB();
function transition(s, lt) {
  const u = finish.u; u.wipe.value = 0; u.rgb.value = 0; let gain = 1; if (s.index === 0 || s.anime || haReale(s) || haScienza(s) || haLuogo(s)) return 1;
  const w = (mode, hex, dur, from = 1) => { u.mode.value = mode; wipeCol(hex); u.wipe.value = from * (1 - seg(lt, 0, dur, ease.inOutSine)); };
  switch (L.transition) {
    case 'flash': u.rgb.value = 0.5 * (1 - seg(lt, 0, 0.16, ease.outCubic)); gain = 1 + 0.25 * (1 - seg(lt, 0, 0.16, ease.outCubic)); break;
    case 'dip': gain = 0.4 + 0.6 * seg(lt, 0, 0.35, ease.outCubic); break;
    case 'slide': w(1, s.index % 2 ? P.a : P.b, 0.34, 0.9); break;
    case 'iris': w(2, s.index % 2 ? P.b : P.a, 0.42, 0.85); break;
    case 'glitch': u.rgb.value = 1 - seg(lt, 0, 0.24, ease.linear); break;
    case 'scan': w(3, P.bg, 0.4, 0.9); break;
    case 'shine': w(4, P.a, 0.7, 1); break;
  }
  return gain;
}

// ---------------------------------------------------------------- un istante del video (funzione pura di t)
const shotAt = (t) => { const i = shots.findIndex((x) => t < x.end); return i < 0 ? shots.length - 1 : i; };
const baseBloom = L.bloom ? L.bloom.strength : 0, num = (x, d, a, b) => (typeof x === 'number' && isFinite(x) ? Math.min(b, Math.max(a, x)) : d);
function update(t) {
  const cur = getShot(shotAt(t)), s = cur.s, lt = Math.max(0, t - s.start);
  built.forEach((b) => { b.group.visible = b === cur; b.host.style.display = b === cur ? '' : 'none'; b.host.userData.length = 0; });
  if (shown !== s.index) setTexts(s);
  camera.zoom = 1 + 0.03 * punch(t); sky.userData.tick(t); cur.update(lt); handheld(lt, s.index);
  camera.updateMatrixWorld(); camera.updateProjectionMatrix(); cur.host.userData.forEach((f) => f());
  animTexts(s, lt);
  if (s.dat && s.dat.type !== 'list' && bigEl.innerHTML) bigEl.style.opacity = String(Number(bigEl.style.opacity) * (1 - seg(lt, s.duration - 0.3, 0.25, ease.linear)));
  const fadeOut = s.index === shots.length - 1 && landscape ? 1 - seg(lt, s.duration - 0.7, 0.7, ease.inOutSine) : 1; // gli Short ripartono in loop: niente nero finale
  finish.u.gain.value = transition(s, lt) * fadeOut * (L.tone ? 1 : num(s.exposure, 1, 0.3, 2)); renderer.toneMappingExposure = L.exposure * num(s.exposure, 1, 0.3, 2);
  if (stage.bloomPass) stage.bloomPass.strength = baseBloom * num(s.bloom, 1, 0, 3);
  scienzaFine(s); luogoAttivo(s);
  progressEl.style.width = `${(100 * clamp01(t / DURATION)).toFixed(2)}%`;
}

const range = (t) => { const s = shots[shotAt(t)]; return [s.start, s.end]; };
installTimeline({ duration: DURATION, update, renderFrame: stage.renderFrame, range, live: LIVE });
installQA({ canvas: renderer.domElement, shots, look: L, subjectSize: (i) => (shots[i].sees ? shots[i].sees() : null), setSamples: (n) => { const p = stage.accum.samples; stage.accum.setSamples(n); return p; }, seek: (t) => window.seek(t), changed: () => { shown = -1; } });
window.__look = { name: L.name, variant: L.variant, objects: shots.map((s) => s.obj), data: shots.map((s) => (s.dat ? s.dat.type : null)) };
// Per le copertine (copertina.js, caricato dall'app dopo la scena): soggetto, camera e colori, niente altro.
window.__studio = { THREE, renderer, scene, camera, stage, shots, look: L };
window.__setSamples = (n) => stage.accum.setSamples(n);
/** Millisecondi per fotogramma (GPU compresa) in `n` punti del video. */
window.__bench = (n = 5) => { const ms = []; for (let i = 0; i < n; i++) { const t = ((i + 0.5) / n) * DURATION; window.seek(t); stage.flush(); const a = performance.now(); window.seek(t + 1 / 30); stage.flush(); ms.push(performance.now() - a); } return { samples: stage.accum.samples, ms: ms.map((x) => Math.round(x)) }; };
// Telefono lento: si riducono i campioni prima di iniziare, cosi' la qualita' resta uguale per tutto il video.
// Il tempo per fotogramma arriva dall'app (nei video lunghi e' piu' stretto) e si misura sulla scena piu' pesante, non sulla prima.
if (!LIVE && !fixedSamples) {
  const budget = num(spec.frameBudgetMs, 400, 40, 5000), time = (t) => { window.seek(t); stage.flush(); const a = performance.now(); window.seek(t + 1 / 30); stage.flush(); return performance.now() - a; };
  const kinds = new Map(); shots.forEach((s) => { const k = haScienza(s) ? 'scienza' + s.index : s.anime ? 'anime' : haLuogo(s) ? 'luogo' + s.luogo.tipo + s.luogo.contesto : s.media.length ? 'media' : haReale(s) ? 'reale' : s.duel ? 'duel' + s.duel.mode + s.duel.arena : s.style + (s.dat ? s.dat.type : ''); if (!kinds.has(k)) kinds.set(k, s.start + s.duration * 0.5); });
  let at = 0, ms = 0; for (const t of [...kinds.values()].slice(0, 6)) { const x = time(t); if (x > ms) { ms = x; at = t; } }
  // sotto i 2 campioni spariscono sfocatura e scia: solo se si e' ancora molto oltre
  while (ms > budget && (stage.accum.samples > 2 || (stage.accum.samples === 2 && ms > budget * 1.5))) { stage.accum.setSamples(stage.accum.samples / 2); ms = time(at); }
  window.__pace = { samples: stage.accum.samples, ms: Math.round(ms), budget }; window.seek(0);
}
// immagini dell'utente e immagini vere: la scena e' pronta solo quando sono state lette tutte
if (conReale(shots) || shots.some((s) => s.media.length)) { window.__ready = false; Promise.all([loadMedia(shots), loadReale(shots)]).then(() => { shown = -1; window.seek(0); window.__ready = true; }); }
