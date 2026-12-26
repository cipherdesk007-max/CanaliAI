// Resa a cartone: toni netti, ombra portata netta, luce di taglio, contorni a guscio, maglie a stazioni.
// Qui i colori sono quelli dello schermo (sRGB), senza sviluppo: un cartone si dipinge gia' con il colore finale.
import { THREE, clamp01, lerp } from './stage.js';

export const V = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z), TAU = Math.PI * 2;
/** '#rrggbb' -> [r, g, b] cosi' com'e' sullo schermo. */
export const rgb = (h) => (Array.isArray(h) ? h : [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16) / 255));
export const css = (c, a = 1) => { const [r, g, b] = rgb(c).map((x) => Math.round(clamp01(x) * 255)); return `rgba(${r},${g},${b},${a})`; };
export const mesci = (a, b, k) => { a = rgb(a); b = rgb(b); return a.map((x, i) => lerp(x, b[i], k)); };
export const scala = (a, k) => rgb(a).map((x) => clamp01(x * k));
/** Tono d'ombra: piu' scuro, piu' saturo e verso il viola (la pelle verso il rosso). */
export function ombraDi(c, pelle = false) {
  const [r, g, b] = rgb(c); if (pelle) return [r * 0.83, g * 0.67, b * 0.68];
  const o = [r * 0.6, g * 0.58, b * 0.74], m = (o[0] + o[1] + o[2]) / 3; return o.map((x) => clamp01(m + (x - m) * 1.18));
}

/** Uniform comuni a tutto il mondo: un solo oggetto, condiviso per riferimento. */
export const MONDO = {
  uSole: { value: V(-0.5, 0.75, 0.55).normalize() }, uTaglio: { value: V(0.75, 0.35, -0.6).normalize() }, uLuceTaglio: { value: V(1, 1, 1) }, uVelo: { value: V(0.6, 0.75, 0.85) }, uNebbia: { value: new THREE.Vector2(40, 160) },
  uTinta: { value: V(1, 1, 1) }, uTintaOmbra: { value: V(1, 1, 1) }, uPunto: { value: V(0, 1, 0) }, uPuntoCol: { value: V(1, 0.6, 0.2) }, uPuntoK: { value: 0 }, uOra: { value: 0 }, uVento: { value: V(1, 0, 0.2) }, uPix: { value: 1 / 1920 },
  uUrto: { value: new THREE.Vector4(0, 0, 0, 0) }, // centro x,z, raggio dell'onda, forza
};
const testaV = `#include <common>
#include <skinning_pars_vertex>
attribute vec3 tinta, ombra, mappa; attribute vec4 par; uniform vec3 uVento; uniform float uOra; uniform vec3 uCiocca;
vec3 onda(vec3 p, float f){ return f <= 0. ? vec3(0.) : uCiocca * f + vec3(sin(uOra * 5.3 + p.y * 9. + p.x * 7.), .6 * sin(uOra * 4.1 + p.x * 11.), cos(uOra * 4.7 + p.y * 8.)) * .012 * f * (1. + 2.5 * length(uCiocca)); }`;
const posaV = `vec3 transformed = position + onda(position, par.w); vec3 objectNormal = normal;
#include <skinbase_vertex>
#include <skinnormal_vertex>
#include <skinning_vertex>
mat4 mm = modelMatrix;
#ifdef USE_INSTANCING
  mm = modelMatrix * instanceMatrix;
#endif
vec4 worldPosition = mm * vec4(transformed, 1.); vec3 nW = normalize(mat3(mm) * objectNormal);`;

/** Materiale a cartone. o: { doppio, corpo: texture (pieghe, disegni, capelli, metallo), luce: solo colore pieno, nebbia, pietra } */
export function toon(o = {}) {
  const u = THREE.UniformsUtils.merge([THREE.UniformsLib.lights, { uMappa: { value: null }, uCiocca: { value: V() }, uLampo: { value: 0 }, uLampoCol: { value: V(1, 1, 1) }, uTaglioK: { value: o.taglio ?? 1 } }]);
  for (const k in MONDO) u[k] = MONDO[k]; if (o.corpo) u.uMappa.value = o.corpo;
  const defines = {}; for (const k of ['corpo', 'luce', 'nebbia', 'pietra', 'erba']) if (o[k]) defines['P_' + k.toUpperCase()] = 1;
  return new THREE.ShaderMaterial({
    uniforms: u, defines, lights: true, side: o.doppio ? THREE.DoubleSide : THREE.FrontSide, toneMapped: false,
    vertexShader: `${testaV}
#include <shadowmap_pars_vertex>
varying vec3 vT, vO, vN, vP, vL, vM; varying vec4 vPar; varying vec2 vU;
void main(){ ${posaV}
#ifdef P_ERBA
  worldPosition.y *= smoothstep(1.2, 3.6, length(cameraPosition - vec3(instanceMatrix[3].xyz)));
#endif
  vec3 transformedNormal = normalize((viewMatrix * vec4(nW, 0.)).xyz); vN = nW; vP = worldPosition.xyz; vT = tinta; vO = ombra; vPar = par; vU = uv; vL = position; vM = mappa;
#ifdef USE_INSTANCING_COLOR
  vT *= instanceColor; vO *= instanceColor;
#endif
  #include <shadowmap_vertex>
  gl_Position = projectionMatrix * viewMatrix * worldPosition; }`,
    fragmentShader: `#include <common>
#include <packing>
#include <lights_pars_begin>
#include <shadowmap_pars_fragment>
#include <shadowmask_pars_fragment>
uniform vec3 uSole, uTaglio, uLuceTaglio, uVelo, uTinta, uTintaOmbra, uPunto, uPuntoCol, uLampoCol; uniform vec2 uNebbia; uniform float uPuntoK, uLampo, uTaglioK, uOra; uniform sampler2D uMappa;
varying vec3 vT, vO, vN, vP, vL, vM; varying vec4 vPar; varying vec2 vU;
float hs(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float ns(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(hs(i), hs(i + vec2(1., 0.)), f.x), mix(hs(i + vec2(0., 1.)), hs(i + 1.), f.x), f.y); }
float netto(float x){ float e = fwidth(x) * .75 + .004; return smoothstep(-e, e, x); }
void main(){
  vec3 n = normalize(vN); 
#ifdef P_ERBA
  n = vec3(0., 1., 0.);
#else
  if (!gl_FrontFacing) n = -n;
#endif
  vec3 v = normalize(cameraPosition - vP); vec3 base = vT, scura = vO;
#ifdef P_LUCE
  gl_FragColor = vec4(base * uTinta, 1.); return;
#endif
  float l = dot(n, uSole) + vPar.x;
#ifdef P_CORPO
  if (vM.z > .5 && vM.z < 1.5) {
  // pieghe: macchie allungate lungo la manica che spostano il confine fra luce e ombra
  float pg = ns(vec2(vU.x * 7., vU.y * 2.6)) - .5; pg += .5 * (ns(vec2(vU.x * 15. + 3., vU.y * 5. + vU.x * 4.)) - .5); l += pg * vPar.z; }
#endif
#ifdef P_PIETRA
  float pt = ns(vL.xy * 5. + vL.z * 3.) + .5 * ns(vL.zy * 13. + vL.x * 5.) - .75; l += pt * .55; float cr = netto(.045 - abs(ns(vL.xy * 2.3 + vL.zz * 1.7 + 7.) - .5)); base = mix(base, scura, cr * .8);
#endif
  float ombraP = 1.;
#if defined(USE_SHADOWMAP) && NUM_DIR_LIGHT_SHADOWS > 0
  ombraP = netto(getShadowMask() - .5);
#endif
  float k = min(netto(l - .12), ombraP), prof = netto(-.42 - l) ;
  vec3 c = mix(scura * uTintaOmbra, base * uTinta, k); c = mix(c, scura * uTintaOmbra * .8, prof * .75);
#ifdef P_CORPO
  // disegno sopra al colore: volto, bordi, stemmi (tela a colori premoltiplicati)
  if (vM.x >= 0.) { vec4 q = texture2D(uMappa, vM.xy); c = mix(c, q.rgb / max(q.a, .001) * mix(uTintaOmbra * vec3(.74, .68, .8), uTinta, k), q.a); }
  if (vM.z > 1.5 && vM.z < 2.5) { // capelli: riflesso ad anello, spezzato ciocca per ciocca
    vec3 hh = normalize(v + vec3(0., 1.25, 0.)); float a = dot(n, hh), zg = (hs(vec2(floor(vU.x * 3.) + vPar.z * 91., 3.)) - .5) * .05 + .05 * abs(fract(vU.x * 3.) - .5), an = netto(a - .86 - zg) * netto(.955 - zg - a); c = mix(c, min(vec3(1.), base * uTinta * 1.18 + .14), an * k * .85); }
  if (vM.z > 2.5) { float a = dot(n, normalize(v + uSole)); c = mix(c, vec3(1., .98, .9), netto(a - .955) * k * .9); c = mix(c, scura * .7, netto(.12 - abs(n.y + .05)) * .5); } // metallo
#endif
  if (uTaglioK > 0.) { float fr = 1. - max(0., dot(n, v)), tg = netto(fr - .66) * netto(dot(n, uTaglio) - .12) * uTaglioK; c = mix(c, min(vec3(1.), base * .55 + uLuceTaglio * .6), tg * .85); }
  if (uPuntoK > 0.) { vec3 d = uPunto - vP; float r = length(d), q = dot(n, d / r) * .9 + .1 - r * .07 / uPuntoK; c = mix(c, min(vec3(1.), base * .72 + uPuntoCol * .42), netto(q - .34) * min(1., uPuntoK) * .6); }
  c = mix(c, uLampoCol, uLampo);
#ifdef P_NEBBIA
  c = mix(c, uVelo, clamp((length(cameraPosition - vP) - uNebbia.x) / (uNebbia.y - uNebbia.x), 0., .85));
#endif
  gl_FragColor = vec4(c, 1.); }`,
  });
}
/** Contorno: la stessa maglia gonfiata e rovesciata; spessore in pixel (riferiti a 1920 di altezza), piu' fine da lontano. */
export function contorno(px = 3.2, colore = null, dietro = 0) {
  const u = { uCiocca: { value: V() }, uPx: { value: px }, uLinea: { value: V(...(colore ? rgb(colore) : [0, 0, 0])) }, uFissa: { value: colore ? 1 : 0 }, uDietro: { value: dietro }, uFiamma: { value: 0 } }; for (const k in MONDO) u[k] = MONDO[k];
  return new THREE.ShaderMaterial({ uniforms: u, side: THREE.BackSide, toneMapped: false,
    vertexShader: `${testaV}
uniform float uPx, uPix, uFissa, uDietro, uFiamma; uniform vec3 uLinea; varying vec3 vC;
void main(){ ${posaV}
  vec4 pv = viewMatrix * worldPosition; gl_Position = projectionMatrix * pv; vec2 d = (projectionMatrix * viewMatrix * vec4(nW, 0.)).xy; float asp = projectionMatrix[1][1] / projectionMatrix[0][0]; d.x *= asp; d = d / max(length(d), 1e-4); d.x /= asp;
  float w = gl_Position.w, vic = clamp(projectionMatrix[1][1] * 1.55 / w, .32, 1.5); gl_Position.xy += d * uPx * par.y * vic * uPix * 2. * w; gl_Position.z += .0006 * w; if (uDietro > 0.) { vec4 o = projectionMatrix * vec4(pv.xy, pv.z - uDietro * length(mm[0].xyz), 1.); gl_Position.z = o.z / o.w * w; }
  if (uFiamma > 0.) { // alone di fiamma attorno alla sagoma: linguette che salgono
    vec3 wp = worldPosition.xyz; float n = .5 + .5 * sin(wp.x * 21. + wp.y * 15. - uOra * 19.) * sin(wp.z * 17. - wp.y * 27. + uOra * 13.); gl_Position.xy += d * uFiamma * (.35 + .9 * n) * uPix * 2. * w; gl_Position.y += uFiamma * 1.5 * n * n * max(0., d.y + .25) * uPix * 2. * w; }
  vC = mix(ombra * .34, uLinea, uFissa); }`,
    fragmentShader: 'varying vec3 vC; void main(){ gl_FragColor = vec4(vC, 1.); }' });
}

/** Maglia fatta di tubi a stazioni; ogni vertice ha colore, ombra, parametri e pesi delle ossa. par = (spinta verso la luce, spessore linea, pieghe, flessibilita'). */
export class Maglia {
  constructor() { this.p = []; this.t = []; this.o = []; this.q = []; this.uv = []; this.m = []; this.si = []; this.sw = []; this.i = []; this.salda = []; this.zone = 0; }
  vert(p, c, s, q, uv, w, m) { this.m.push(...(m || [-1, -1, 0])); this.p.push(p.x, p.y, p.z); this.t.push(...c); this.o.push(...s); this.q.push(...q); this.uv.push(...uv); const a = [0, 0, 0, 0], b = [0, 0, 0, 0]; (w || [[0, 1]]).slice(0, 4).forEach(([j, k], i) => { a[i] = j; b[i] = k; }); this.si.push(...a); this.sw.push(...b); this.salda.push(this.zone); return this.p.length / 3 - 1; }
  /** st: [{ c: centro, x: asse largo, z: asse profondo, a, b: raggi, n: squadratura, col, omb, w: pesi, q }] ; giro = lati. */
  tubo(st, giro = 16, o = {}) {
    this.zone++; const righe = []; let L = 0;
    st.forEach((s, i) => {
      if (i) L += s.c.distanceTo(st[i - 1].c); const r = []; for (let j = 0; j <= giro; j++) {
        const t = (j / giro) * TAU - Math.PI, cs = Math.cos(t), sn = Math.sin(t), e = 2 / (s.n || 2), kx = Math.sign(sn) * Math.pow(Math.abs(sn), e), kz = Math.sign(cs) * Math.pow(Math.abs(cs), e), p = s.c.clone().addScaledVector(s.x, kx * s.a).addScaledVector(s.z, kz * s.b); if (o.piega) o.piega(p, i, j / giro, s);
        r.push(this.vert(p, s.col, s.omb, s.q || [0, 1, 0, 0], [j / giro, L * (o.v || 1) + (o.v0 || 0)], s.w, o.mappa && s.v !== undefined ? [...o.mappa(j / giro, s.v, p), o.tipo || 0] : [-1, -1, o.tipo || 0])); } righe.push(r); });
    for (let i = 0; i < righe.length - 1; i++) for (let j = 0; j < giro; j++) { const a = righe[i][j], b = righe[i][j + 1], c = righe[i + 1][j], d = righe[i + 1][j + 1]; this.i.push(a, b, c, b, d, c); }
    return this;
  }
  /** Aggiunge una geometria di Three.js gia' pronta, trasformata e colorata. */
  geo(g, m, col, omb, w, q = [0, 1, 0, 0], tipo = 0) { this.zone++; if (m) g.applyMatrix4(m); const base = this.p.length / 3, p = g.attributes.position, uv = g.attributes.uv, v = V(); for (let i = 0; i < p.count; i++) this.vert(v.fromBufferAttribute(p, i), col, omb, q, uv ? [uv.getX(i), uv.getY(i)] : [0, 0], w, [-1, -1, tipo]); if (g.index) for (const k of g.index.array) this.i.push(base + k); else for (let i = 0; i < p.count; i++) this.i.push(base + i); g.dispose(); return this; }
  fine(ossa = true) {
    const g = new THREE.BufferGeometry(), F = (a, n) => new THREE.BufferAttribute(new Float32Array(a), n); g.setAttribute('position', F(this.p, 3)); g.setAttribute('tinta', F(this.t, 3)); g.setAttribute('ombra', F(this.o, 3)); g.setAttribute('par', F(this.q, 4)); g.setAttribute('uv', F(this.uv, 2)); g.setAttribute('mappa', F(this.m, 3));
    if (ossa) { g.setAttribute('skinIndex', new THREE.BufferAttribute(new Uint16Array(this.si), 4)); g.setAttribute('skinWeight', F(this.sw, 4)); }
    g.setIndex(this.i); g.computeVertexNormals();
    // normali unite dove i vertici coincidono (cambio di colore, chiusura del giro), tubo per tubo
    const n = g.attributes.normal, map = new Map(); for (let i = 0; i < n.count; i++) { const k = `${this.salda[i]}|${Math.round(this.p[i * 3] * 2e4)}|${Math.round(this.p[i * 3 + 1] * 2e4)}|${Math.round(this.p[i * 3 + 2] * 2e4)}`, m = map.get(k); if (m) { m[0] += n.getX(i); m[1] += n.getY(i); m[2] += n.getZ(i); m.push(i); } else map.set(k, [n.getX(i), n.getY(i), n.getZ(i), i]); }
    for (const m of map.values()) { const l = Math.hypot(m[0], m[1], m[2]) || 1; for (let j = 3; j < m.length; j++) n.setXYZ(m[j], m[0] / l, m[1] / l, m[2] / l); }
    return g;
  }
}
/** Da' tinta unica e parametri a una geometria qualsiasi (rocce, colonne, erba...). */
export function dipingi(g, col, omb = ombraDi(col), q = [0, 1, 0, 0]) { const n = g.attributes.position.count, f = (v, k) => { const a = new Float32Array(n * k); for (let i = 0; i < n; i++) a.set(v, i * k); return new THREE.BufferAttribute(a, k); }; g.setAttribute('tinta', f(rgb(col), 3)); g.setAttribute('ombra', f(rgb(omb), 3)); g.setAttribute('par', f(q, 4)); g.setAttribute('mappa', f([-1, -1, 0], 3)); if (!g.attributes.uv) g.setAttribute('uv', f([0, 0], 2)); return g; }
/** Tela generata: disegna(ctx, w, h) una volta sola. */
export function tela(w, h, disegna, o = {}) { const c = document.createElement('canvas'); c.width = w; c.height = h; const x = c.getContext('2d'); disegna(x, w, h); const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.NoColorSpace; t.anisotropy = o.aniso || 4; if (o.ripeti) t.wrapS = THREE.RepeatWrapping; if (o.ripetiY) t.wrapT = THREE.RepeatWrapping; t.generateMipmaps = o.mip !== false; t.minFilter = o.mip === false ? THREE.LinearFilter : THREE.LinearMipmapLinearFilter; t.premultiplyAlpha = Boolean(o.alfa); t.userData.ctx = x; return t; }
