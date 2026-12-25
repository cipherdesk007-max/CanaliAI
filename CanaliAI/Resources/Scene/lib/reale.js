// Immagini e filmati veri del soggetto: a tutto schermo, a strati, con camera lenta, colori uniformi, tagli a tempo e polvere in luce.
// Arrivano come data URL dentro lo spec (shot.reale): la pagina non apre mai indirizzi esterni.
//   shot.reale = [{ src, box?:[x0,y0,x1,y1], punto?:[x,y], maschera?, foto?:[src...], fps? }]   box, punto e maschera li trova il telefono; `foto` = fotogrammi di un filmato
import { THREE, clamp01, lerp, ease, seg } from './stage.js';
import { inquadra, ritaglio, zona, tagli, fuoco, sfuma, sviluppo } from './inquadra.js';
import { numberHTML, listHTML } from './visuals.js';

const BUONO = /^data:image\/(jpeg|png);base64,/, img = new Map(), prep = new Map(), tex = new Map(), MAX_TEX = 4;
const pulite = (s) => (Array.isArray(s.reale) ? s.reale : []).filter((c) => c && (BUONO.test(c.src) || (Array.isArray(c.foto) && c.foto.some((x) => BUONO.test(x))))).slice(0, 4);
const primo = (c) => (c.foto && c.foto.length ? c.foto[0] : c.src);
/** Vera se la scena mostra immagini vere. I grafici (barre, anelli, andamenti) restano in 3D: si leggono meglio. */
export const haReale = (s) => Boolean(s && !s.duel && !(s.media && s.media.length) && !(s.dat && !['number', 'list'].includes(s.dat.type)) && pulite(s).length);
export const conReale = (shots) => shots.some(haReale);
/** Carica tutto prima di iniziare: poi ogni fotogramma e' una funzione pura del tempo. */
export function loadReale(shots) {
  const uno = (src) => img.has(src) || !BUONO.test(src) ? null : new Promise((ok) => { const i = new Image(); i.onload = () => { img.set(src, i); ok(); }; i.onerror = () => ok(); i.src = src; });
  return Promise.all(shots.filter(haReale).flatMap(pulite).flatMap((c) => [...(c.foto && c.foto.length ? c.foto : [c.src]), c.maschera].filter(Boolean).map(uno)));
}

// ---------------------------------------------------------------- preparazione di una foto (una volta sola, risultato piccolo)
function piccola(im, w, h) { const c = document.createElement('canvas'); c.width = w; c.height = h; const x = c.getContext('2d', { willReadFrequently: true }); x.imageSmoothingQuality = 'high'; x.drawImage(im, 0, 0, w, h); const d = x.getImageData(0, 0, w, h).data; c.width = c.height = 0; return d; }
function prepara(c) {
  const src = primo(c); if (prep.has(src)) return prep.get(src); const im = img.get(src); if (!im) return null;
  const W = im.naturalWidth, H = im.naturalHeight, k = 256 / Math.max(W, H), w = Math.max(8, Math.round(W * k)), h = Math.max(8, Math.round(H * k)), px = piccola(im, w, h);
  const kf = 64 / Math.max(W, H), fw = Math.max(8, Math.round(W * kf)), fh = Math.max(8, Math.round(H * kf)), f = fuoco(piccola(im, fw, fh), fw, fh), dev = sviluppo(px), luma = new Float32Array(w * h), M = c.maschera && img.get(c.maschera);
  let box = Array.isArray(c.box) && c.box.length === 4 && c.box.every((v) => isFinite(v)) && c.box[2] > c.box[0] && c.box[3] > c.box[1] ? c.box.map(clamp01) : null, aux, strati = false, aw = w, ah = h;
  if (M) { // sagoma vera: soggetto e fondo diventano due strati, dietro al soggetto si ricostruisce il fondo
    const q = Math.min(1, 640 / Math.max(M.naturalWidth, M.naturalHeight)); aw = Math.max(8, Math.round(M.naturalWidth * q)); ah = Math.max(8, Math.round(M.naturalHeight * q));
    const m = piccola(M, aw, ah), col = piccola(im, aw, ah), n = aw * ah, a = new Float32Array(n); let sum = 0, x0 = aw, y0 = ah, x1 = 0, y1 = 0;
    for (let i = 0; i < n; i++) { a[i] = m[i * 4] / 255; sum += a[i]; if (a[i] > 0.5) { const x = i % aw, y = (i / aw) | 0; x0 = Math.min(x0, x); x1 = Math.max(x1, x + 1); y0 = Math.min(y0, y); y1 = Math.max(y1, y + 1); } }
    const area = sum / n; if (area > 0.015 && area < 0.72 && x1 > x0) { strati = true; if (!box) box = [x0 / aw, y0 / ah, x1 / aw, y1 / ah]; aux = riempi(col, a, aw, ah); }
  }
  if (!box) box = f.box;
  if (!strati) { // senza sagoma: una profondita' morbida (soggetto vicino, basso piu' vicino dell'alto) che piega appena l'immagine
    aw = fw; ah = fh; aux = new Uint8Array(fw * fh * 4); const g = sfuma(f.mappa, fw, fh, 4);
    for (let i = 0; i < fw * fh; i++) aux[i * 4 + 3] = 255 * clamp01(0.62 * g[i] + 0.38 * (((i / fw) | 0) / fh));
  }
  for (let i = 0; i < w * h; i++) { const e = (k) => clamp01((px[i * 4 + k] / 255 * dev.wb[k] - dev.lo) / (dev.hi - dev.lo)) ** dev.gamma; luma[i] = 0.2126 * e(0) + 0.7152 * e(1) + 0.0722 * e(2); }
  if (c.foto) for (const f of [c.foto[c.foto.length >> 1], c.foto[c.foto.length - 1]]) { const im2 = img.get(f); if (!im2) continue; const q = piccola(im2, w, h); for (let i = 0; i < w * h; i++) { const e = (k) => clamp01((q[i * 4 + k] / 255 * dev.wb[k] - dev.lo) / (dev.hi - dev.lo)) ** dev.gamma; luma[i] = Math.max(luma[i], 0.2126 * e(0) + 0.7152 * e(1) + 0.0722 * e(2)); } } // filmato: vale il momento piu' chiaro
  const t = new THREE.DataTexture(aux, aw, ah, THREE.RGBAFormat); t.minFilter = t.magFilter = THREE.LinearFilter; t.needsUpdate = true;
  const vicino = (q) => [Math.min(box[2], Math.max(box[0], q[0])), Math.min(box[3], Math.max(box[1], q[1]))], punto = vicino(Array.isArray(c.punto) && c.punto.length === 2 && c.punto.every((v) => isFinite(v)) ? c.punto : f.punto);
  const p = { W, H, box, punto, dev, strati, aux: t, luma, lw: w, lh: h }; prep.set(src, p); return p;
}
/** Fondo ricostruito: i colori attorno al soggetto entrano nella sagoma (media sempre piu' larga). RGB = fondo, A = sagoma. */
function riempi(col, a, w, h) {
  const n = w * h, out = new Uint8Array(n * 4), D = sfuma(a, w, h, 3), peso = new Float32Array(n), c = [0, 1, 2].map(() => new Float32Array(n)), fine = [0, 1, 2].map(() => new Float32Array(n)), fatto = new Float32Array(n);
  for (let i = 0; i < n; i++) { peso[i] = D[i] > 0.02 ? 0 : 1; for (let k = 0; k < 3; k++) c[k][i] = col[i * 4 + k] * peso[i]; }
  for (const r of [4, 9, 20, 44, 96, 200]) { const R = Math.min(r, (Math.min(w, h) >> 1) - 1), p2 = sfuma(sfuma(peso, w, h, R), w, h, R >> 1), q = c.map((x) => sfuma(sfuma(x, w, h, R), w, h, R >> 1)); for (let i = 0; i < n; i++) { const s = clamp01(p2[i] * 6) * (1 - fatto[i]); if (s <= 0) continue; for (let k = 0; k < 3; k++) fine[k][i] += (q[k][i] / Math.max(1e-6, p2[i])) * s; fatto[i] += s; } }
  for (let i = 0; i < n; i++) { for (let k = 0; k < 3; k++) out[i * 4 + k] = Math.min(255, fine[k][i] / Math.max(1e-6, fatto[i])); out[i * 4 + 3] = a[i] * 255; }
  return out;
}

// ---------------------------------------------------------------- memoria grafica: solo le parti usate, al massimo 4 foto grandi alla volta
function carta(chiave, crea) { let t = tex.get(chiave); if (t) { tex.delete(chiave); tex.set(chiave, t); return t; } t = crea(); tex.set(chiave, t); while (tex.size > MAX_TEX) { const [k, o] = tex.entries().next().value; tex.delete(k); o.dispose(); } return t; }
function foglio(src, z, outH, ch) {
  return carta(src + '|' + z.map((v) => v.toFixed(4)), () => {
    const im = img.get(src), W = im.naturalWidth, H = im.naturalHeight, sx = z[0] * W, sy = z[1] * H, sw = Math.max(2, (z[2] - z[0]) * W), sh = Math.max(2, (z[3] - z[1]) * H), k = Math.min(1, (outH * 1.15) / (ch * H), 3072 / sw, 3072 / sh);
    const c = document.createElement('canvas'); c.width = Math.max(2, Math.round(sw * k)); c.height = Math.max(2, Math.round(sh * k)); const x = c.getContext('2d'); x.imageSmoothingQuality = 'high'; x.drawImage(im, sx, sy, sw, sh, 0, 0, c.width, c.height);
    const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 4; t.minFilter = THREE.LinearMipmapLinearFilter; t.onUpdate = () => { t.onUpdate = null; c.width = c.height = 1; }; /* gia' nella memoria grafica: la copia non serve piu' */ return t;
  });
}
/** Filmato: tre fogli che si riusano, uno per fotogramma vicino. */
const pellicola = new Map();
function fotogramma(src) {
  if (pellicola.has(src)) { const t = pellicola.get(src); pellicola.delete(src); pellicola.set(src, t); return t; }
  while (pellicola.size >= 3) { const [k, o] = pellicola.entries().next().value; pellicola.delete(k); o.dispose(); }
  const t = new THREE.Texture(img.get(src)); t.colorSpace = THREE.SRGBColorSpace; t.generateMipmaps = false; t.minFilter = THREE.LinearFilter; t.needsUpdate = true; pellicola.set(src, t); return t;
}

// ---------------------------------------------------------------- un solo rettangolo a tutto schermo: due foto (per le dissolvenze), sviluppo, luce, polvere
const NERA = (() => { const t = new THREE.DataTexture(new Uint8Array([24, 26, 30, 0]), 1, 1); t.needsUpdate = true; return t; })();
const FOTO = (q) => `uniform sampler2D m${q}, n${q}, x${q}; uniform vec4 c${q}, z${q}, g${q}; uniform vec3 w${q}, o${q}; uniform float mix${q}, st${q}, sf${q};
  vec3 t${q}(vec2 p, float b){ vec2 u = (p - z${q}.xy) / z${q}.zw; u.y = 1. - u.y; u = clamp(u, vec2(.001), vec2(.999)); vec3 c = b > .01 ? texture2D(m${q}, u, b).rgb : texture2D(m${q}, u).rgb; return mix${q} > 0. ? mix(c, texture2D(n${q}, u).rgb, mix${q}) : c; }
  vec3 foto${q}(vec2 s){                      // s: schermo, centro 0, y in basso
    vec2 off = o${q}.xy * c${q}.zw, p = c${q}.xy + s * c${q}.zw; vec3 c;
    if (st${q} > .5) {
      vec2 pf = c${q}.xy + s * c${q}.zw * (1. - o${q}.z) + off, pb = c${q}.xy + s * c${q}.zw * (1. + o${q}.z * .5) - off * .7;
      vec4 xb = texture2D(x${q}, pb); float k = smoothstep(.0, .12, xb.a + .5 * (texture2D(x${q}, pb + vec2(.006, 0.)).a + texture2D(x${q}, pb - vec2(.006, 0.)).a));
      vec3 b = t${q}(pb, sf${q}); if (sf${q} > .01) { vec2 r = c${q}.zw * .0045 * sf${q}; b = (b + t${q}(pb + vec2(r.x, r.y), sf${q}) + t${q}(pb + vec2(-r.x, r.y), sf${q}) + t${q}(pb + vec2(r.x, -r.y), sf${q}) + t${q}(pb - r, sf${q})) / 5.; }
      vec3 fill = pow(xb.rgb, vec3(2.2)); b = mix(b, fill, k); float a = smoothstep(.32, .78, texture2D(x${q}, pf).a); c = mix(b, t${q}(pf, 0.), a);
    } else { float d = texture2D(x${q}, p).a - .5; d = texture2D(x${q}, p + off * d * 1.6).a - .5; c = t${q}(p + off * d * 1.6 + s * c${q}.zw * -d * o${q}.z, 0.); }
    c = pow(max(c, vec3(0.)), vec3(1. / 2.2)) * w${q}; c = clamp((c - g${q}.x) / (g${q}.y - g${q}.x), 0., 1.2); c = pow(c, vec3(g${q}.z)); c = mix(c, .82 + (1. - exp(-(c - .82) * 3.2)) * .16, step(.82, c)); float l = dot(c, vec3(.2126, .7152, .0722)); return max(mix(vec3(l), c, g${q}.w), 0.);
  }`;
const FRAG = `varying vec2 vUv; uniform float k, modo, roll, asp, ora, polvere, espo, semeG, con, scuro; uniform vec2 vento; uniform vec3 ombra, luce, raggio; uniform vec4 fascia;
  ${FOTO('A')} ${FOTO('B')}
  float h1(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
  float granelli(vec2 p, float n, float r){ p *= n; vec2 c = floor(p), f = fract(p) - .5; float a = h1(c + semeG); if (a < .72) return 0.; vec2 o = vec2(h1(c + 3.7), h1(c + 9.1)) * .5 - .25; float s = r * (.5 + h1(c + 5.5)); return smoothstep(s, s * .35, length(f - o)) * (.35 + .65 * sin(ora * (.6 + a) + a * 40.) * sin(ora * (.6 + a) + a * 40.)) * (a - .6) * 2.; }
  void main(){
    vec2 s = vec2(vUv.x - .5, .5 - vUv.y); float cr = cos(roll), sr = sin(roll); vec2 q = vec2(s.x * asp, s.y); q = mat2(cr, -sr, sr, cr) * q; q.x /= asp; vec3 c;
    if (k <= 0.) c = fotoA(q); else if (k >= 1.) c = fotoB(q);
    else if (modo < .5) c = mix(fotoA(q * (1. - .06 * k)), fotoB(q * (1. + .04 * (1. - k))), smoothstep(0., 1., k));                                  // dissolvenza che attraversa
    else if (modo < 1.5) { float e = k * k * (3. - 2. * k), v = sin(3.14159 * k) * .16; vec3 S = vec3(0.); for (int i = 0; i < 10; i++) { float x = q.x * vento.x + e + v * ((float(i) + h1(vUv * 913. + ora)) / 10. - .5); vec2 u = vec2((x > .5 ? x - 1. : x) * vento.x, q.y); S += x > .5 ? fotoB(u) : fotoA(u); } c = S / 10.; } // panoramica a schiaffo
    else { float d = dot(s, normalize(vec2(1., -.45))) + .5, e = smoothstep(k * 1.5 - .5, k * 1.5, d + (h1(floor(s * 90.)) - .5) * .02); c = mix(fotoB(q), fotoA(q), e); c += luce * exp(-pow((d - (k * 1.5 - .25)) * 5., 2.)) * .55; }   // luce che passa e scopre
    float l = dot(c, vec3(.2126, .7152, .0722)); c = mix(c, c * c * (3. - 2. * c), .28);                                                                  // curva morbida
    c = mix(c, c * ombra * 1.9, (1. - smoothstep(0., .5, l)) * .3); c = mix(c, c * luce * 1.12, smoothstep(.45, 1., l) * .28);                           // ombre e luci del look
    float g = exp(-dot(s - raggio.xy, s - raggio.xy) * 2.6) * raggio.z; c += luce * g * (1. - c * .7);                                                    // luce calda di taglio
    vec2 a = vec2(s.x * asp, s.y); float p = granelli(a + vento.y * vec2(ora * .010, -ora * .016), 9., .11) * .5 + granelli(a + vec2(ora * .021, ora * .012 * vento.y), 4., .13) * .28; c += luce * p * polvere;
    float y = vUv.y; float sh = fascia.x * smoothstep(fascia.y, 1., y) + fascia.z * exp(-pow((y - fascia.w) * 6.5, 2.)); c *= 1. - clamp(sh, 0., .82); c *= 1. - scuro;     // ombra solo dietro ai testi
    c *= espo; c = clamp((c - .42) * con + .42, 0., 1.); gl_FragColor = vec4(mix(c / 12.92, pow((c + .055) / 1.055, vec3(2.4)), step(.04045, c)), 1.);
  }`;

/** La scena 3D non serve sotto a una foto: niente ombre, cielo e tone mapping finche' si vede lei. */
function guardia(scene) {
  if (!scene || scene.userData.reale) return; scene.userData.reale = true; const prima = scene.onBeforeRender; let tm = null, spenti = [];
  scene.onBeforeRender = (r, s, ...x) => {
    prima.call(scene, r, s, ...x); const on = scene.children.some((o) => o.visible && o.userData.fotoVera);
    if (on && tm === null) { tm = r.toneMapping; r.toneMapping = THREE.NoToneMapping; r.shadowMap.autoUpdate = false; spenti = scene.children.filter((o) => (o.isMesh || o.isLight) && o.visible); spenti.forEach((o) => { o.visible = false; }); }
    else if (!on && tm !== null) { r.toneMapping = tm; tm = null; r.shadowMap.autoUpdate = true; r.shadowMap.needsUpdate = true; spenti.forEach((o) => { o.visible = true; }); }
  };
}
const rgbDi = (hex) => new THREE.Color(hex).convertLinearToSRGB(), misto = (c, forza) => { const m = Math.max(c.r, c.g, c.b, 0.01); return new THREE.Vector3(lerp(1, c.r / m, forza), lerp(1, c.g / m, forza), lerp(1, c.b / m, forza)); };
const MOTI = ['avvicina', 'scorre', 'allontana', 'avvicina', 'sale', 'allontana'];

/** Quanto scurire dietro a un testo bianco: dipende da quanto e' chiara la foto proprio li' (zona dello schermo, y in basso). */
function ombraPer(x, X0, Y0, X1, Y1) {
  const { p, q } = x, v = []; for (const k of [0, 0.5, 1]) { const r = ritaglio(q, k, 1); for (let j = 0; j < 8; j++) for (let i = 0; i < 12; i++) { const a = r.x + (lerp(X0, X1, i / 11) - 0.5) * r.w, b = r.y + (lerp(Y0, Y1, j / 7) - 0.5) * r.h; v.push(p.luma[Math.min(p.lh - 1, Math.max(0, Math.floor(b * p.lh))) * p.lw + Math.min(p.lw - 1, Math.max(0, Math.floor(a * p.lw)))]); } }
  v.sort((a, b) => a - b); return clamp01(1 - 0.47 / Math.max(0.05, v[Math.floor(v.length * 0.85)] * 1.06));
}
/** Le inquadrature di una scena: una foto sola in una scena lunga diventa due tagli (insieme e dettaglio). */
function montaggio(s, seme, battute, ar, outH, landscape) {
  if (s._reale && s._reale.pronto) return s._reale;
  const clip = pulite(s).filter((c) => img.has(primo(c))), pronto = clip.length > 0; let pezzi = clip.map((c) => ({ c, p: prepara(c), dettaglio: false }));
  if (pezzi.length === 1 && s.duration > 3.4 && !pezzi[0].c.foto) { const { p } = pezzi[0], ch = p.W / p.H > ar ? 1 : p.W / p.H / ar; if (p.H * ch > (outH / 1.7) * 1.35) pezzi.push({ ...pezzi[0], dettaglio: true }); }
  const t = tagli(Math.max(1, pezzi.length), s.duration, s.start, battute);
  pezzi = pezzi.map((x, i) => {
    const fine = i + 1 < t.length ? t[i + 1] : s.duration, i0 = t[i], modo = MOTI[(s.index * 2 + i + seme) % MOTI.length], verso = (s.index + i + seme) % 2 ? 1 : -1;
    const q = inquadra({ w: x.p.W, h: x.p.H, box: x.p.box, punto: x.p.punto }, { apertura: s.index === 0 && i === 0, ar, outH, durata: fine - i0, modo: x.dettaglio ? 'scorre' : modo, verso, dettaglio: x.dettaglio, tx: landscape && (s.title || s.dat) ? 0.64 : 0.5, ty: landscape ? 0.47 : s.dat ? 0.56 : s.title ? 0.47 : 0.43 });
    const y = { p: x.p, q }, o = landscape ? { sotto: ombraPer(y, 0.2, 0.82, 0.8, 0.94), sopra: ombraPer(y, 0.04, 0.08, 0.6, 0.3), mezzo: ombraPer(y, 0.04, 0.3, 0.5, 0.7) } : { sotto: ombraPer(y, 0.1, 0.64, 0.9, 0.73), sopra: ombraPer(y, 0.05, 0.13, 0.8, 0.27), mezzo: ombraPer(y, 0.05, 0.24, 0.6, 0.46) };
    return { ...x, q, o, z: x.c.foto && x.c.foto.length ? [0, 0, 1, 1] : zona(q), i0, fine, verso };
  });
  return (s._reale = { pezzi, pronto });
}

/** Costruisce la scena. env: { L, camera, landscape, big, esc }. Restituisce update(lt). */
export function realeShot(group, s, rand, env) {
  const { L, landscape } = env, spec = window.__spec || {}, seme = Math.abs(Math.floor(Number(spec.seed) || 7)), battute = (Array.isArray(spec.beats) ? spec.beats : []).filter((x) => isFinite(x)), colpi = (Array.isArray(spec.cues) ? spec.cues : []).filter((c) => c && isFinite(c.t) && /impact|braam|hit/.test(c.kind));
  const ar = innerWidth / innerHeight, outH = innerHeight * (window.devicePixelRatio || 1), P = L.P, v = (value) => ({ value }), u = {}, notte = L.dark && L.name !== 'cinematic';
  for (const q of 'AB') Object.assign(u, { ['m' + q]: v(NERA), ['n' + q]: v(NERA), ['x' + q]: v(NERA), ['c' + q]: v(new THREE.Vector4(0.5, 0.5, 1, 1)), ['z' + q]: v(new THREE.Vector4(0, 0, 1, 1)), ['g' + q]: v(new THREE.Vector4(0, 1, 1, 1)), ['w' + q]: v(new THREE.Vector3(1, 1, 1)), ['o' + q]: v(new THREE.Vector3()), ['mix' + q]: v(0), ['st' + q]: v(0), ['sf' + q]: v(0) });
  const calda = misto(rgbDi(L.key.color), 1), fredda = misto(rgbDi(L.dark ? P.b : P.a === '#d3213a' ? '#2b5d80' : P.b), 0.45);
  Object.assign(u, { k: v(0), modo: v(0), roll: v(0), asp: v(ar), ora: v(0), polvere: v(L.name === 'blueprint' || L.name === 'pastel' ? 0.05 : 0.16), espo: v(1), semeG: v(seme % 97), con: v(1 / (1 + (L.contrast - 1) * 0.8)), scuro: v(0), vento: v(new THREE.Vector2(1, 1)), ombra: v(fredda), luce: v(calda), raggio: v(new THREE.Vector3(0.5, -0.6, 0.12)), fascia: v(new THREE.Vector4()) });
  const mesh = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({ uniforms: u, vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0., 1.); }', fragmentShader: FRAG, depthTest: false, depthWrite: false, toneMapped: false }));
  mesh.frustumCulled = false; mesh.renderOrder = 999; group.add(mesh); group.userData.fotoVera = true; guardia(group.parent); s.sees = () => null;
  const dato = s.dat, grande = dato && dato.type === 'number' ? (lt) => env.big(numberHTML(dato, env.esc, s.index === 0 ? 0.35 + 0.65 * seg(lt, 0, 0.8, ease.outCubic) : seg(lt, 0.15, 1, ease.outCubic)), s.index === 0 ? 1 : seg(lt, 0.1, 0.25, ease.outCubic), 0.86 + 0.14 * seg(lt, 0, 0.5, ease.outBack)) : dato ? (lt) => env.big(listHTML(dato, env.esc, lt, s.index === 0), 1, 1) : null;

  // tempo t (assoluto) -> uniform della foto q
  const posa = (q, x, sc, t) => {
    const { p } = x, lt = t - sc.start - x.i0, dur = x.fine - x.i0, k = clamp01((lt + 0.02) / (dur + 0.45)), primoColpo = sc.index === 0 && x.i0 === 0 ? 0.09 * Math.exp(-Math.max(0, lt) * 5) : 0.05 * Math.exp(-Math.max(0, lt) * 7);
    let botta = 0; for (const c of colpi) { const d = t - c.t; if (d >= 0 && d < 0.5) botta = Math.max(botta, Math.exp(-d * 9)); }
    const r = ritaglio(x.q, k, 1 + primoColpo + 0.018 * botta), o = lerp(-1, 1, k) * x.verso, fermo = x.c.foto && x.c.foto.length > 1;
    u['c' + q].value.set(r.x, r.y, r.w, r.h); u['z' + q].value.set(x.z[0], x.z[1], x.z[2] - x.z[0], x.z[3] - x.z[1]); u['x' + q].value = p.aux; u['st' + q].value = p.strati && !fermo ? 1 : 0; u['g' + q].value.set(p.dev.lo, p.dev.hi, p.dev.gamma, p.dev.sat / (1 + (L.sat - 1) * 0.8)); u['w' + q].value.set(...p.dev.wb);
    // gli strati si spostano in versi opposti: e' quello che da' la profondita'. Nei filmati il movimento c'e' gia'.
    u['o' + q].value.set(fermo ? 0 : o * (p.strati ? 0.015 : 0.03), fermo ? 0 : 0.006 * Math.sin(lt * 0.9 + x.i0), fermo ? 0 : (p.strati ? 0.012 + 0.035 * k : 0.02 + 0.03 * k)); u['sf' + q].value = p.strati ? lerp(0.5, 1.5, ease.inOutSine(clamp01(lt / 1.2))) : 0;
    if (fermo) { const f = x.c.foto.filter((y) => img.has(y)), n = f.length, fps = Math.max(4, Math.min(30, Number(x.c.fps) || 15)), a = Math.max(0, lt) * fps, giro = Math.max(1, 2 * (n - 1)), pos = (j) => { const g = j % giro; return g < n ? g : giro - g; }, i = Math.floor(a); u['m' + q].value = fotogramma(f[pos(i)]); u['n' + q].value = fotogramma(f[pos(i + 1)]); u['mix' + q].value = a - i; }
    else { u['m' + q].value = foglio(primo(x.c), x.z, outH, x.q.ch / Math.max(x.q.a.z, x.q.b.z)); u['mix' + q].value = 0; }
  };
  const titolo = Boolean(s.title || dato);
  return (lt) => {
    const t = s.start + lt, me = montaggio(s, seme, battute, ar, outH, landscape); u.ora.value = t; u.espo.value = L.tone && isFinite(s.exposure) && s.exposure ? Math.min(1.6, Math.max(0.5, s.exposure)) : 1;
    u.roll.value = 0.006 * Math.sin(t * 0.37 + seme) * (L.shake ? 1.4 : 0.8); u.raggio.value.set(lerp(0.62, 0.3, clamp01(lt / s.duration)) * (s.index % 2 ? -1 : 1), -0.52, notte ? 0.07 : 0.12);
    const buio = (o) => { // ombra solo quanta ne serve: su una foto scura quasi niente, su una chiara abbastanza da leggere senza cartelli
      u.fascia.value.set(titolo ? Math.min(0.95, Math.max(landscape ? 0.42 : 0.5, o.sopra / (landscape ? 0.6 : 0.52))) : 0.18, landscape ? 0.35 : dato ? 0.38 : 0.55, Math.min(0.8, Math.max(0.3, o.sotto * (landscape ? 1.3 : 1.12) + (landscape ? 0.05 : 0))), landscape ? 0.145 : 0.315); u.scuro.value = dato ? Math.min(0.6, Math.max(0.2, o.mezzo)) : 0; };
    if (grande) grande(lt); env.camera.position.set(0, 0, 8); env.camera.lookAt(0, 0, 0);
    if (!me.pezzi.length) { u.k.value = 0; buio({ sotto: 0, sopra: 0, mezzo: 0 }); return; }
    let i = me.pezzi.length - 1; while (i > 0 && lt < me.pezzi[i].i0) i--; const x = me.pezzi[i], d = lt - x.i0, prima = i > 0 ? { x: me.pezzi[i - 1], s } : (() => { const y = env.shots && env.shots[s.index - 1]; if (!y || !haReale(y)) return null; const m = montaggio(y, seme, battute, ar, outH, landscape); return m.pezzi.length ? { x: m.pezzi.at(-1), s: y } : null; })();
    // stacchi: quasi sempre taglio netto a tempo; ogni tanto dissolvenza, schiaffo o luce. Mai due uguali di fila.
    const giro = (s.index * 3 + i + seme) % 4, calmo = ['calm', 'warm', 'mysterious'].includes(spec.mood), tipo = x.dettaglio ? -1 : calmo ? (giro === 1 ? 2 : 0) : [-1, 1, 2, 0][giro], T = tipo === 1 ? 0.3 : tipo === 0 ? (calmo ? 0.6 : 0.4) : 0.55;
    const mesc = prima && tipo >= 0 && d < T ? ease.inOutSine(clamp01(d / T)) : 1; buio(mesc < 1 ? { sotto: Math.max(x.o.sotto, prima.x.o.sotto * (1 - mesc)), sopra: Math.max(x.o.sopra, prima.x.o.sopra * (1 - mesc)), mezzo: Math.max(x.o.mezzo, prima.x.o.mezzo * (1 - mesc)) } : x.o);
    if (prima && tipo >= 0 && d < T) { posa('A', prima.x, prima.s, t); posa('B', x, s, t); u.k.value = Math.max(0.0001, d / T); u.modo.value = tipo; u.vento.value.x = x.verso; }
    else { posa('A', x, s, t); u.k.value = 0; }
  };
}

// ---------------------------------------------------------------- testi sopra le foto: grandi, bianchi, senza cartelli dietro
const CSS = `.reale #scrim{display:none}
.reale #title:not(.plated){color:#fff;text-shadow:0 .2vmin .5vmin rgba(0,0,0,.55),0 .6vmin 3.4vmin rgba(0,0,0,.6)} .reale #title:not(.plated) .t{background:none;box-shadow:none;filter:none} .reale #title{font-size:calc(12.6vmin*var(--fit));line-height:1.04;border:0;background:none;padding:0}
.landscape.reale #title{font-size:calc(9.6vmin*var(--fit))} .reale #title small{background:none;color:#fff;padding:0;margin:.7em 0 0;opacity:.95}
.reale #caption .plate{border-color:transparent;font-size:calc(7.6vmin*var(--fit));font-weight:800} .landscape.reale #caption .plate{font-size:calc(5.8vmin*var(--fit))}
.reale #caption:not(.piastra) .plate{background:none;color:#fff;text-shadow:0 0 .9vmin rgba(0,0,0,.95),0 .3vmin 2.4vmin rgba(0,0,0,.85),0 0 .3vmin #000} .reale #caption:not(.piastra) .w.on{color:var(--vivo)}
.reale #big b,.reale #big i{background:none;color:#fff;filter:none;text-shadow:0 .4vmin 3vmin rgba(0,0,0,.65)} .reale #big b{color:var(--vivo)}`;
/** All'inizio di ogni scena, prima di misurare i testi. */
export function realeTesti(s, L) {
  const on = haReale(s), b = document.body.classList;
  if (on && !document.getElementById('css-reale')) { const e = document.createElement('style'); e.id = 'css-reale'; e.textContent = CSS; document.head.appendChild(e); const c = new THREE.Color(L.css.onHex || L.P.a), y = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b; document.documentElement.style.setProperty('--vivo', y > 0.4 ? L.css.onHex : '#ffd23f'); }
  b.toggle('reale', on); document.getElementById('caption').classList.toggle('piastra', on && s.captionPlate === true);
}
