// Il luogo del duello, dipinto in codice: cielo, monti, bosco, prato, lago, rovine. Le tele si disegnano una volta sola; in scena ci sono pochissime maglie.
import { THREE, clamp01, lerp, rng, smoothstep } from './stage.js';
import { V, TAU, rgb, css, mesci, scala, ombraDi, toon, contorno, dipingi, tela, MONDO } from './anime-toon.js';

export const LUOGHI = ['prato', 'bosco', 'lago', 'rovine'], CIELI = ['sereno', 'nuvoloso', 'tramonto', 'notte'];
/** alto, medio, basso = cielo; nl, no = nuvola in luce e in ombra; velo = foschia; tinta/ombra = filtro sui personaggi; erba = 4 toni. */
const ARIE = {
  sereno: { alto: '#2b78cf', medio: '#6fb8ec', basso: '#d5f0f2', nl: '#ffffff', nm: '#dbe9f6', no: '#9dbfe2', velo: '#bfe0ea', tinta: [1, 1, 1], om: [0.93, 0.97, 1.05], taglio: [1, 1, 0.95], erba: ['#2f6b3c', '#4f9443', '#79b750', '#a9d568'], bosco: ['#1f4d3e', '#2f7043', '#4f9448', '#86bd55'], monte: ['#5f8fb0', '#7fb0c4', '#4d8a7c'], copre: 0.42, sole: [-0.5, 0.78, 0.5] },
  nuvoloso: { alto: '#3f6d9c', medio: '#6f9cbd', basso: '#c3dbe0', nl: '#c9d9e2', nm: '#8fa9bd', no: '#56708c', velo: '#a3c0cb', tinta: [0.95, 0.98, 1], om: [0.88, 0.94, 1.06], taglio: [0.92, 0.98, 1], erba: ['#2c5744', '#45784a', '#66965a', '#93b873'], bosco: ['#1c4240', '#2a5f4a', '#417c50', '#6c9f62'], monte: ['#567a94', '#7699ab', '#43756f'], copre: 0.95, sole: [-0.45, 0.8, 0.5] },
  tramonto: { alto: '#3b3f86', medio: '#c8628a', basso: '#ffcf87', nl: '#ffd9a0', nm: '#f0917f', no: '#7a4f8f', velo: '#f0a884', tinta: [1.04, 0.93, 0.84], om: [0.92, 0.8, 0.98], taglio: [1, 0.82, 0.5], erba: ['#3d4a45', '#6b7340', '#a59347', '#e0b95c'], bosco: ['#2f2c48', '#4d4250', '#7d5a50', '#c98a52'], monte: ['#7a5f94', '#a87398', '#6b5480'], copre: 0.6, sole: [-0.72, 0.42, 0.42] },
  notte: { alto: '#0d1638', medio: '#26407c', basso: '#6d8fc0', nl: '#9fb8e0', nm: '#5f7cb4', no: '#2c4078', velo: '#4a6aa6', tinta: [0.72, 0.8, 1.02], om: [0.52, 0.6, 0.94], taglio: [0.75, 0.9, 1], erba: ['#152c42', '#1f4a55', '#2f6a68', '#57958a'], bosco: ['#0f1f38', '#173248', '#24495a', '#3f6f78'], monte: ['#2b4478', '#3f5f96', '#223a66'], copre: 0.35, sole: [0.45, 0.8, 0.4] },
};

// ---------------------------------------------------------------- pittura
const giro = (W, x, r, fn) => { fn(x); if (x - r < 0) fn(x + W); if (x + r > W) fn(x - W); };
/** Una nuvola a sbuffi: base piatta, tre toni, la luce viene da sinistra in alto. */
function nuvola(c, W, r, x0, y0, L, A, H, forza = 1) {
  const B = []; const n = Math.round(8 + L / 16); for (let i = 0; i < n; i++) { const q = (i + r()) / n * 2 - 1, e = Math.pow(1 - Math.abs(q), 0.55), k = r(); B.push([x0 + q * L * 0.5, y0 - k * A * e * 0.75, lerp(0.2, 0.42, r()) * A * (0.45 + 0.75 * e)]); }
  const strato = (col, dx, dy, s, al) => { c.fillStyle = css(col, al); for (const [x, y, q] of B) giro(W, x, q * 1.3, (X) => { c.beginPath(); c.ellipse(X + dx * q, y + dy * q, q * s * 1.12, q * s, 0, 0, 7); c.fill(); }); };
  c.save(); c.beginPath(); c.rect(0, 0, W, y0 + A * 0.05); c.clip(); strato(H.no, 0, 0, 1, forza); strato(H.nm, -0.1, -0.14, 0.9, forza); strato(H.nl, -0.2, -0.27, 0.74, forza); c.restore();
  // sfilacci sotto e di lato
  for (let i = 0; i < 9; i++) { const x = x0 + (r() - 0.5) * L * 1.15, w = L * (0.08 + 0.16 * r()), y = y0 + (r() - 0.3) * A * 0.12; c.fillStyle = css(r() < 0.5 ? H.no : H.nm, 0.8 * forza); giro(W, x, w, (X) => { c.beginPath(); c.ellipse(X, y, w, A * (0.018 + 0.03 * r()), 0, 0, 7); c.fill(); }); }
}
const cieloTela = (H, notte, r) => tela(4096, 1024, (c, W, h) => {
  const g = c.createLinearGradient(0, 0, 0, h); g.addColorStop(0, css(H.alto)); g.addColorStop(0.55, css(H.medio)); g.addColorStop(0.93, css(H.basso)); g.addColorStop(1, css(H.basso)); c.fillStyle = g; c.fillRect(0, 0, W, h);
  // pennellate larghe nel cielo
  for (let i = 0; i < 260; i++) { const y = r() * h * 0.8, x = r() * W, k = clamp01(y / h), w = 120 + r() * 360; c.fillStyle = css(mesci(mesci(H.alto, H.medio, clamp01(k / 0.55)), '#ffffff', r() * 0.12), 0.16); giro(W, x, w, (X) => { c.beginPath(); c.ellipse(X, y, w, 5 + r() * 16, 0, 0, 7); c.fill(); }); }
  if (notte) for (let i = 0; i < 700; i++) { const s = r() < 0.06 ? 2.6 : 1.3; c.fillStyle = css('#ffffff', 0.35 + 0.6 * r()); c.fillRect(r() * W, Math.pow(r(), 1.3) * h * 0.75, s, s); }
  const n = Math.round(44 * H.copre) + 10; if (H.copre > 0.8) for (let i = 0; i < 150; i++) { const k = r(), y = lerp(40, h * 0.8, k), w = lerp(260, 90, k) * (0.6 + r()); c.fillStyle = css([H.no, H.nm, H.nm, H.nl][Math.floor(r() * 4)], 0.75); const x = r() * W; giro(W, x, w * 1.3, (X) => { for (let j = 0; j < 7; j++) { c.beginPath(); c.ellipse(X + Math.cos(j * 2.4) * w * 0.55, y + Math.sin(j * 1.9) * w * 0.07, w * (0.25 + 0.06 * (j % 4)), w * 0.045 * (1 + (j % 3) * 0.5), -0.05, 0, 7); c.fill(); } }); }
  const lista = Array.from({ length: n }, () => { const k = Math.pow(r(), 0.8); return [k, r() * W]; }).sort((a, b) => a[0] - b[0]);
  for (const [k, x] of lista) nuvola(c, W, r, x, lerp(h * 0.24, h * 0.9, k), lerp(520, 150, k) * (0.6 + 0.9 * r()), lerp(190, 48, k) * (0.7 + 0.6 * r()), H, lerp(1, 0.85, k));
  const v = c.createLinearGradient(0, h * 0.7, 0, h); v.addColorStop(0, css(H.basso, 0)); v.addColorStop(1, css(H.basso, 0.9)); c.fillStyle = v; c.fillRect(0, h * 0.7, W, h * 0.3);
}, { ripeti: true, mip: false });

const montiTela = (H, r) => tela(4096, 512, (c, W, h) => {
  c.clearRect(0, 0, W, h);
  for (let s = 0; s < 3; s++) {
    const base = [mesci(H.monte[0], H.velo, 0.45), mesci(H.monte[1], H.velo, 0.12), H.monte[2]][s], A = [300, 250, 130][s], y0 = h * [0.8, 0.86, 0.94][s], P = [], pk = [], n = [9, 12, 17][s];
    for (let i = 0; i < n; i++) pk.push([(i + 0.15 + 0.7 * r()) / n * W, A * (0.45 + 0.6 * r()), W / n * (0.55 + 0.45 * r())]); const f1 = r() * 9, f2 = r() * 9, alt = (x) => { let m = 0; for (const [px, a, w] of pk) { let d = Math.abs(x - px); d = Math.min(d, W - d); m = Math.max(m, a * Math.pow(Math.max(0, 1 - d / w), 1.15)); } const t = (x / W) * TAU; return m * 0.92 + A * 0.05 * Math.sin(t * 31 + f1) + A * 0.03 * Math.sin(t * 73 + f2) + A * 0.012 * Math.sin(t * 211) + A * 0.1; };
    c.beginPath(); c.moveTo(0, h); for (let x = 0; x <= W; x += 4) { P.push(alt(x)); c.lineTo(x, y0 - alt(x)); } c.lineTo(W, h); c.closePath(); c.fillStyle = css(base); c.fill(); c.save(); c.clip();
    // versanti: a destra di ogni cima l'ombra, a sinistra colpi di luce; costoni che scendono
    const om = mesci(base, H.bosco[0], 0.42), lu = mesci(base, H.nl, 0.28); for (const [px, a, w] of pk) giro(W, px, w, (X) => { const y = y0 - alt(((px % W) + W) % W); c.fillStyle = css(om, 0.8); c.beginPath(); c.moveTo(X, y - 4); let xx = X, yy = y; for (let k = 0; k < 7; k++) { xx += (r() - 0.35) * w * 0.1; yy += a * 0.17; c.lineTo(xx, yy); } c.lineTo(X + w * 0.9, y0 + 40); c.lineTo(X + w, y0 - 10); c.closePath(); c.fill(); for (let k = 0; k < 11; k++) { const q = r(), sx = X + (r() - 0.62) * w * 0.9 * q, sy = y + a * q * 0.9; c.fillStyle = css(r() < 0.55 ? lu : om, 0.6); c.beginPath(); c.moveTo(sx, sy); c.lineTo(sx - w * 0.05 - r() * w * 0.09, sy + a * (0.12 + 0.2 * r())); c.lineTo(sx + w * 0.03 * r(), sy + a * 0.13); c.closePath(); c.fill(); } });
    if (s > 0) for (let i = 0; i < 2600; i++) { const x = r() * W, a = alt(x), q = 0.25 + 0.75 * r(), y = y0 - a + a * q; c.fillStyle = css(mesci(r() < 0.6 ? H.bosco[1] : H.bosco[2], base, s === 1 ? 0.6 : 0.25), 0.7); c.beginPath(); c.ellipse(x, y, 4 + r() * 10, 2 + r() * 4, 0, 0, 7); c.fill(); }
    c.restore(); const g = c.createLinearGradient(0, y0 - A * 0.55, 0, y0 + 20); g.addColorStop(0, css(H.velo, 0)); g.addColorStop(1, css(H.velo, 0.62)); c.globalCompositeOperation = 'source-atop'; c.fillStyle = g; c.fillRect(0, 0, W, h); c.globalCompositeOperation = 'source-over';
  }
}, { ripeti: true, alfa: true });

/** Una chioma: massa scura, poi colpi di foglia sempre piu' chiari verso la luce. */
function chioma(c, W, r, x, y, R, T, foglia, fitto = 1) {
  const gruppi = Array.from({ length: 7 }, (_, i) => { const a = i / 7 * TAU + r(), d = i ? R * 0.52 * (0.7 + 0.5 * r()) : 0; return [x + Math.cos(a) * d, y + Math.sin(a) * d * 0.72, R * (0.5 + 0.18 * r())]; }).sort((a, b) => a[1] - b[1]);
  const colpo = (X, Y, s, a, col) => { c.fillStyle = col; giro(W, X, s * 2, (q) => { c.beginPath(); c.ellipse(q, Y, s * 1.35, s * 0.72, a, 0, 7); c.fill(); }); };
  c.fillStyle = css(T[0]); for (const [gx, gy, g] of gruppi) { giro(W, gx, g, (X) => { c.beginPath(); c.arc(X, gy, g, 0, 7); c.fill(); }); for (let i = 0; i < 22 * fitto; i++) { const a = r() * TAU; colpo(gx + Math.cos(a) * g, gy + Math.sin(a) * g, foglia * (0.7 + 0.7 * r()), a + 1.5, css(T[0])); } }
  for (const [gx, gy, g] of gruppi) for (const [k, n, da] of [[1, 26, 0.95], [2, 20, 0.72], [3, 9, 0.5]]) for (let i = 0; i < n * fitto; i++) { const a = r() * TAU, d = Math.sqrt(r()) * g * da, o = (k - 0.4) * 0.17; colpo(gx - g * o + Math.cos(a) * d, gy - g * o * 1.25 + Math.sin(a) * d * 0.8, foglia * (0.6 + 0.6 * r()), a * 0.5 - 0.4, css(T[k])); }
}
const boscoTela = (H, r) => tela(4096, 512, (c, W, h) => {
  c.clearRect(0, 0, W, h); for (let s = 0; s < 4; s++) { const v = [0.5, 0.3, 0.12, 0][s], T = H.bosco.map((x) => mesci(x, H.velo, v)), n = [34, 40, 46, 60][s], R = [84, 72, 62, 46][s], y = h - [235, 165, 95, 26][s]; c.fillStyle = css(T[0]); c.fillRect(0, y, W, h - y); for (let i = 0; i < n; i++) { const x = (i + r()) / n * W; chioma(c, W, r, x, y - R * 0.25 + (r() - 0.5) * R * 0.8, R * (0.75 + 0.6 * r()), T, 9 - s, 0.8); } }
}, { ripeti: true, alfa: true });
const alberoTela = (H, tipo, r) => tela(640, 896, (c, W, h) => {
  c.clearRect(0, 0, W, h); const tr = mesci('#4a3626', H.bosco[0], 0.35), tl = mesci('#8a6a48', H.bosco[2], 0.2), x = W / 2, G = 99999;
  if (tipo === 2) { c.fillStyle = css(tr); c.fillRect(x - 13, h * 0.4, 26, h * 0.6); c.fillStyle = css(H.bosco[0]); c.beginPath(); c.moveTo(x, h * 0.05); c.lineTo(x + 200, h * 0.9); c.lineTo(x - 200, h * 0.9); c.closePath(); c.fill(); for (let i = 0; i < 21; i++) { const q = i / 20, y = lerp(h * 0.06, h * 0.88, q), w = lerp(18, 235, Math.pow(q, 0.85)); for (const [k, dx, n] of [[0, 0, 24], [1, -0.1, 22], [2, -0.26, 13], [3, -0.42, 5]]) for (let j = 0; j < n; j++) { const u = (r() * 2 - 1) * (1 - k * 0.2) + dx, X = x + u * w; c.fillStyle = css(H.bosco[k]); c.beginPath(); c.ellipse(X, y + Math.abs(u) * w * 0.32 - k * 7, 9 + q * 17, 6 + q * 8, u * 0.9, 0, 7); c.fill(); } } return; }
  const ramo = (a, b, d, e, s) => { c.beginPath(); c.moveTo(a - s, b); c.quadraticCurveTo((a + d) / 2 - s * 0.6, (b + e) / 2, d, e); c.quadraticCurveTo((a + d) / 2 + s * 0.6, (b + e) / 2, a + s, b); c.closePath(); c.fill(); };
  c.fillStyle = css(tr); c.beginPath(); c.moveTo(x - 46, h); c.quadraticCurveTo(x - 20, h * 0.86, x - 20, h * 0.5); c.lineTo(x + 18, h * 0.5); c.quadraticCurveTo(x + 20, h * 0.86, x + 50, h); c.closePath(); c.fill(); ramo(x, h * 0.66, x - 150, h * 0.42, 13); ramo(x, h * 0.62, x + 150, h * 0.4, 13); c.fillStyle = css(tl); for (let i = 0; i < 9; i++) c.fillRect(x - 18 + r() * 12, h * (0.52 + 0.45 * r()), 4 + r() * 5, 26 + r() * 40);
  const C = tipo ? [[0, 0.22, 150], [-120, 0.33, 118], [125, 0.32, 120], [-40, 0.42, 120], [70, 0.43, 108]] : [[0, 0.2, 130], [-135, 0.36, 128], [140, 0.34, 122], [0, 0.4, 150], [-190, 0.47, 82], [195, 0.45, 80]]; for (const [dx, y, R] of C) chioma(c, G, r, x + dx, h * y, R, H.bosco, 12, 1.25);
}, { alfa: true });
/** Colpi di pennello ripetibili in ogni direzione: grigio = tono dell'erba. */
const pennelloTela = (r) => tela(1024, 1024, (c, W, h) => { c.fillStyle = 'rgb(112,112,112)'; c.fillRect(0, 0, W, h); for (let i = 0; i < 5200; i++) { const x = r() * W, y = r() * h, w = 10 + r() * 52, s = 2 + r() * 7, v = Math.round(45 + r() * 185), a = (r() - 0.5) * 0.5; c.fillStyle = `rgba(${v},${v},${v},.8)`; for (const dx of [-W, 0, W]) for (const dy of [-h, 0, h]) { const X = x + dx, Y = y + dy; if (X < -80 || X > W + 80 || Y < -80 || Y > h + 80) continue; c.beginPath(); c.ellipse(X, Y, w, s, a, 0, 7); c.fill(); } } }, { ripeti: true, ripetiY: true, aniso: 16 });

// ---------------------------------------------------------------- materiali del luogo
const QUAD = { fondale: (map, o = {}) => new THREE.ShaderMaterial({ uniforms: { m: { value: map }, rip: { value: o.rip || 1 }, tinta: { value: V(1, 1, 1) }, uLampo: { value: 0 }, uLampoCol: { value: V(1, 1, 1) } }, side: THREE.BackSide, transparent: Boolean(o.alfa), depthWrite: false, toneMapped: false,
  vertexShader: 'varying vec2 u; void main(){ u = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.); }', fragmentShader: 'uniform sampler2D m; uniform float rip, uLampo; uniform vec3 tinta, uLampoCol; varying vec2 u; void main(){ vec4 c = texture2D(m, vec2(u.x * rip, u.y)); c.rgb = c.rgb / max(c.a, .001) * tinta; gl_FragColor = vec4(mix(c.rgb, uLampoCol, uLampo), c.a); }' }) };
const suolo = (H, map, luogo) => {
  const u = THREE.UniformsUtils.merge([THREE.UniformsLib.lights, { uCratere: { value: new THREE.Vector4(0, 0, 1, 0) }, uSolco: { value: new THREE.Vector4(0, 0, 0, 0) }, uSolcoK: { value: 0 }, uRiva: { value: luogo === 'lago' ? -7 : -999 }, uE: { value: H.erba.map((x) => V(...rgb(x))) }, uAcqua: { value: [mesci('#1c5f7f', H.velo, 0.1), mesci('#2f8aa6', H.medio, 0.25), mesci('#bfe9ee', H.nl, 0.4)].map((x) => V(...x)) }, uRifl: { value: V(...mesci(H.bosco[1], '#1c5f7f', 0.35)) }, uCielo: { value: V(...rgb(H.basso)) } }]); for (const k in MONDO) u[k] = MONDO[k]; u.m = { value: map };
  return new THREE.ShaderMaterial({ uniforms: u, lights: true, toneMapped: false,
    vertexShader: `#include <common>
#include <shadowmap_pars_vertex>
uniform vec4 uCratere; varying vec3 vP; float hs(vec2 p){ return fract(sin(dot(p, vec2(12.98, 78.23))) * 43758.54); }
void main(){ vec3 p = position; vec4 worldPosition = modelMatrix * vec4(p, 1.); float d = length(worldPosition.xz - uCratere.xy) / uCratere.z, a = atan(worldPosition.z - uCratere.y, worldPosition.x - uCratere.x);
  float orlo = .1 * sin(a * 5.) + .07 * sin(a * 11. + 1.); worldPosition.y += uCratere.w * uCratere.z * (-.24 * (1. - smoothstep(0., .85 + orlo, d)) + .11 * exp(-pow((d - 1. - orlo) * 5., 2.)));
  vec3 transformedNormal = normalize((viewMatrix * vec4(0., 1., 0., 0.)).xyz); vP = worldPosition.xyz;
  #include <shadowmap_vertex>
  gl_Position = projectionMatrix * viewMatrix * worldPosition; }`,
    fragmentShader: `#include <common>
#include <packing>
#include <lights_pars_begin>
#include <shadowmap_pars_fragment>
#include <shadowmask_pars_fragment>
uniform sampler2D m; uniform vec3 uE[4], uAcqua[3], uRifl, uCielo, uTinta, uTintaOmbra, uVelo, uPunto, uPuntoCol; uniform vec4 uCratere, uSolco, uUrto; uniform float uSolcoK, uRiva, uOra, uPuntoK; varying vec3 vP;
float hs(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float ns(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(hs(i), hs(i + vec2(1., 0.)), f.x), mix(hs(i + vec2(0., 1.)), hs(i + 1.), f.x), f.y); }
float netto(float x){ float e = fwidth(x) * .8 + .003; return smoothstep(-e, e, x); }
void main(){ vec2 p = vP.xz; float dist = length(cameraPosition - vP);
  float a = texture2D(m, p * .115).r, b = texture2D(m, p.yx * .031 + .37).r, g = texture2D(m, p * .42).r, vic = smoothstep(26., 5., dist);
  float t = (ns(p * .22) - .5) * .9 + (b - .45) * 1.15 + (a - .45) * mix(.45, .9, vic) + (g - .45) * .5 * vic + .42;
  // l'onda d'urto schiaccia e schiarisce l'erba
  float du = length(p - uUrto.xy) - uUrto.z; t += uUrto.w * exp(-du * du * .8) * .6;
  vec3 c = mix(uE[0], uE[1], netto(t - .12)); c = mix(c, uE[2], netto(t - .47)); c = mix(c, uE[3], netto(t - .86) * .9);
  // terra smossa: cratere con crepe e solco
  float d = length(p - uCratere.xy) / uCratere.z, an = atan(p.y - uCratere.y, p.x - uCratere.x), or = .1 * sin(an * 5.) + .07 * sin(an * 11. + 1.) + (a - .45) * .3;
  float raggi = abs(fract(an * 2.0 + ns(vec2(an * 3., d * 2.5)) * .35) - .5) * d, crepa = netto((.05 * (2.3 - d) - raggi)) * step(d, 2.2);
  float terra = netto(1.12 + or - d) * step(.01, uCratere.w), s0 = 0.; if (uSolcoK > 0.) { vec2 ab = uSolco.zw - uSolco.xy; float q = clamp(dot(p - uSolco.xy, ab) / dot(ab, ab), 0., uSolcoK); float ds = length(p - uSolco.xy - ab * q); s0 = netto(.62 + (a - .45) * .9 - ds); }
  vec3 T1 = vec3(.30, .22, .19), T2 = vec3(.45, .34, .27), T3 = vec3(.6, .47, .36); vec3 te = mix(T1, T2, netto(a + (d - .7) * .55 * step(.01, uCratere.w) - .4)); te = mix(te, T3, netto(b * .6 + a * .6 + (d - 1.) * .5 * step(.01, uCratere.w) - .72)); c = mix(c, te, max(terra, s0)); c = mix(c, T1 * .7, crepa * step(.01, uCratere.w));
  float om = netto(getShadowMask() - .5); c *= mix(vec3(.56, .6, .8) * uTintaOmbra, uTinta, om);
  if (uPuntoK > 0.) { float r = length(uPunto - vP); c = mix(c, min(vec3(1.), c * .6 + uPuntoCol * .6), netto(1. - r / (2.2 + 3.2 * uPuntoK) + (a - .45) * .4) * min(1., uPuntoK) * .6); }
  // acqua: riflessi a fasce, schiuma a riva
  float ri = uRiva + 1.1 * sin(p.x * .21) + .5 * sin(p.x * .57 + 1.) + (ns(p * .8) - .5) * .7, w = ri - p.y; if (w > -1.3) {
    vec2 q = vec2(p.x * .35, p.y * 1.5); float o1 = ns(q + vec2(uOra * .35, uOra * .5)), o2 = ns(q * 2.3 + vec2(-uOra * .5, uOra * .4)), o = o1 * .65 + o2 * .35, lon = smoothstep(4., 40., w);
    vec3 A = mix(uAcqua[0], uAcqua[1], netto(o - .5)); A = mix(A, uRifl, netto(lon * .9 + (o - .5) * 1.3 - .62) * .75); A = mix(A, uAcqua[2], netto(o - mix(.74, .66, lon))); A = mix(A, uAcqua[2] * 1.05, netto(sin((w - uOra * .55 + o1 * 1.6) * 2.4) - .86 - w * .06) * step(w, 5.)); float ou = length(p - uUrto.xy) - uUrto.z; A = mix(A, vec3(1.), netto(uUrto.w * exp(-ou * ou * 1.4) - .35 + (o - .5) * .5));
    A *= mix(uTintaOmbra * .8, uTinta, om); float riva = netto(w); c = mix(mix(c, mix(T2, T3, netto(a - .45)) * uTinta, netto(w + 1.05 + (a - .45) * .8)), A, riva); c = mix(c, vec3(1.), netto(.13 + .1 * sin(uOra * 1.4 + p.x) - abs(w - .1))); }
  c = mix(c, uVelo, smoothstep(22., 75., dist) * .55); gl_FragColor = vec4(c, 1.); }` });
};
const alberoMat = (map, H) => { const u = { m: { value: map } }; for (const k in MONDO) u[k] = MONDO[k]; return new THREE.ShaderMaterial({ uniforms: u, side: THREE.DoubleSide, alphaToCoverage: true, toneMapped: false,
  vertexShader: `uniform float uOra; uniform vec3 uVento; uniform vec4 uUrto; varying vec2 u; varying float vD; varying vec3 vC;
void main(){ u = uv; vec4 b = instanceMatrix * vec4(0., 0., 0., 1.); float s = length(instanceMatrix[1].xyz), f = length(instanceMatrix[0].xyz); vec3 lato = normalize(vec3(viewMatrix[0][0], 0., viewMatrix[2][0])); float al = position.y * position.y;
  vec2 da = b.xz - uUrto.xy; float d = length(da) - uUrto.z, sp = uUrto.w * exp(-d * d * .035); vec3 p = b.xyz + lato * position.x * f + vec3(0., position.y * s, 0.); p.xz += (uVento.xz * (.12 + .06 * sin(uOra * 1.7 + b.x)) + normalize(da + .001) * sp * 1.7) * al * s * .2; p.y -= sp * al * s * .1;
  vC = instanceColor; vec4 e = viewMatrix * vec4(p, 1.); vD = -e.z; gl_Position = projectionMatrix * e; }`,
  fragmentShader: 'uniform sampler2D m; uniform vec3 uVelo, uTinta; varying vec2 u; varying float vD; varying vec3 vC; void main(){ vec4 c = texture2D(m, u); float a = clamp((c.a - .5) / max(fwidth(c.a), .0001) + .5, 0., 1.); if (a < .05) discard; gl_FragColor = vec4(mix(c.rgb / max(c.a, .001) * vC, uVelo, smoothstep(18., 80., vD) * .6), a); }' }); };

/** Costruisce il luogo. Restituisce { gruppo, cratere(x,z,r,k), solco(...), ora(t), butta() }. */
export function mondo(luogo, cielo, seme = 7) {
  const H = ARIE[cielo] || ARIE.sereno, r = rng(seme * 53 + LUOGHI.indexOf(luogo) * 7 + 1), g = new THREE.Group(), tele = [], T = (t) => { tele.push(t); return t; }, bosco = luogo === 'bosco', H1 = H;
  const cil = (raggio, alto, y, map, rip, ordine, alfa = true) => { const m = new THREE.Mesh(new THREE.CylinderGeometry(raggio, raggio, alto, 72, 1, true), QUAD.fondale(map, { rip, alfa })); m.position.y = y; m.renderOrder = ordine; m.frustumCulled = false; g.add(m); return m; };
  const cie = cil(180, 150, 66, T(cieloTela(H, cielo === 'notte', r)), 2, -30, false), tappo = new THREE.Mesh(new THREE.CircleGeometry(180, 40).rotateX(Math.PI / 2), new THREE.MeshBasicMaterial({ toneMapped: false })); tappo.material.color.setRGB(...rgb(H.alto), THREE.LinearSRGBColorSpace); tappo.position.y = 140.9; tappo.renderOrder = -31; g.add(tappo);
  const mon = cil(150, 46, 17, T(montiTela(H, r)), 2, -29), bos = cil(74, 12.6, 5.6, T(boscoTela(H, r)), 3, -28); if (luogo === 'lago') { bos.scale.set(1.35, 1.1, 1.35); }
  const pen = T(pennelloTela(r)), sm = suolo(H, pen, luogo), piano = new THREE.PlaneGeometry(36, 36, 110, 110).rotateX(-Math.PI / 2), terra = new THREE.Mesh(piano, sm); terra.receiveShadow = true; terra.frustumCulled = false; g.add(terra);
  const fuori = new THREE.Mesh(new THREE.RingGeometry(17.9, 150, 4, 1, Math.PI / 4).rotateX(-Math.PI / 2), sm); { const q = fuori.geometry.attributes.position; for (let i = 0; i < q.count; i++) { const x = q.getX(i), z = q.getZ(i), m = Math.max(Math.abs(x), Math.abs(z)) || 1, d = Math.hypot(x, z) < 30 ? 18 : 150; q.setXYZ(i, x / m * d, -0.002, z / m * d); } } fuori.receiveShadow = true; fuori.frustumCulled = false; g.add(fuori);
  const pezzi = [], zero = new THREE.Matrix4().makeScale(0, 0, 0); let sgombro = '';
  const molti = (geo, mat, L, o = {}) => { const m = new THREE.InstancedMesh(geo, mat, L.length), d = new THREE.Object3D(); L.forEach((q, i) => { d.position.set(q.x, q.y || 0, q.z); d.rotation.set(q.rx || 0, q.ry || 0, q.rz || 0); d.scale.set(q.sx || 1, q.sy || q.sx || 1, q.sz || q.sx || 1); d.updateMatrix(); m.setMatrixAt(i, d.matrix); if (q.c) { const c = new THREE.Color(); c.setRGB(...q.c, THREE.LinearSRGBColorSpace); m.setColorAt(i, c); } }); m.castShadow = Boolean(o.ombra); m.receiveShadow = o.riceve !== false; m.frustumCulled = false; if (o.ordine) m.renderOrder = o.ordine; g.add(m); if (!o.fisso) pezzi.push({ m, L, M: m.instanceMatrix.array.slice() }); return m; };
  const acqua = (x, z) => luogo === 'lago' && z < -5.2 + 1.1 * Math.sin(x * 0.21);
  // alberi dipinti, sempre rivolti alla camera: danno la profondita' fra il prato e il bosco lontano
  const A = [[], [], []], nA = bosco ? 90 : luogo === 'rovine' ? 34 : 26; for (let i = 0; i < nA; i++) { const a = (i + r() * 0.8) / nA * TAU, d = bosco ? lerp(9.5, 34, Math.pow(r(), 0.8)) : lerp(19, 42, r()), x = Math.sin(a) * d, z = Math.cos(a) * d; if (acqua(x, z + 3)) continue; const s = lerp(7, 11.5, r()) * (bosco ? 1.1 : 0.85), k = 0.9 + 0.2 * r(); A[r() < 0.3 ? 2 : r() < 0.5 ? 0 : 1].push({ x, z, y: -0.12, sx: s * 0.714 * (r() < 0.5 ? -1 : 1), sy: s, sz: 1, c: [k, k, k] }); }
  const pq = new THREE.PlaneGeometry(1, 1).translate(0, 0.5, 0); A.forEach((L, i) => { if (L.length) molti(pq, alberoMat(T(alberoTela(H, i, r)), H), L, { riceve: false }); });
  if (bosco) { const L = []; for (let i = 0; i < 13; i++) { const a = (i + 0.5 * r()) / 13 * TAU, d = 7.8 + 2.6 * r(); L.push({ x: Math.sin(a) * d, z: Math.cos(a) * d, sx: 0.34 + 0.2 * r(), sy: 11, ry: r() * 6 }); } const tg = new THREE.CylinderGeometry(0.62, 1, 1, 14, 6, true).translate(0, 0.48, 0), q = tg.attributes.position; for (let i = 0; i < q.count; i++) { const y = q.getY(i), a = Math.atan2(q.getZ(i), q.getX(i)), k = 1 + 0.75 * Math.exp(-(y + 0.02) * 26) * (0.7 + 0.4 * Math.sin(a * 5)) + 0.06 * Math.sin(a * 7 + y * 9); q.setX(i, q.getX(i) * k); q.setZ(i, q.getZ(i) * k); } tg.computeVertexNormals(); dipingi(tg, mesci('#7a5c40', H.bosco[2], 0.18), mesci('#3a2c30', H.bosco[0], 0.4), [0, 1, 0, 0]); molti(tg, toon({ pietra: true, nebbia: true }), L, { ombra: true }); molti(tg, contorno(3.2), L, { riceve: false }); }
  // ciuffi d'erba: stessi toni del prato
  const lama = new THREE.BufferGeometry(), P = [], F = []; for (let i = 0; i < 6; i++) { const a = i * 2.4, b = 0.02 + 0.028 * (i % 3), l = 0.1 + 0.04 * ((i * 7) % 4), px = Math.cos(a) * b, pz = Math.sin(a) * b, dx = Math.cos(a) * 0.075, dz = Math.sin(a) * 0.075, w = 0.011; P.push(px - w, 0, pz, px + w, 0, pz, px + dx * 0.4 - w * 0.7, l * 0.6, pz + dz * 0.4, px + dx * 0.4 + w * 0.7, l * 0.6, pz + dz * 0.4, px + dx, l, pz + dz); const k = i * 5; F.push(k, k + 1, k + 2, k + 1, k + 3, k + 2, k + 2, k + 3, k + 4); } lama.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); lama.setIndex(F); lama.setAttribute('normal', new THREE.Float32BufferAttribute(P.map((_, i) => (i % 3 === 1 ? 1 : 0)), 3)); dipingi(lama, '#ffffff', [0.56, 0.6, 0.8]); { const q = lama.attributes.par; for (let i = 0; i < q.count; i++) q.setW(i, [0, 0, 0.45, 0.45, 1][i % 5]); }
  const em = toon({ doppio: true, taglio: 0, erba: true }), E = [], nE = luogo === 'rovine' ? 1700 : 3000; for (let i = 0; i < nE * 1.6 && E.length < nE; i++) { const a = r() * TAU, d = 0.4 + 15 * Math.pow(r(), 0.72), x = Math.sin(a) * d, z = Math.cos(a) * d; if (acqua(x, z)) continue; const m = Math.sin(x * 0.9 + 1) * Math.cos(z * 0.8) + r() * 1.1; if (m < -0.1) continue; E.push({ x, z, sx: 0.7 + 0.8 * r(), sy: 0.6 + 0.9 * r(), ry: r() * 6, c: mesci(H.erba[1 + Math.floor(r() * 2.6)], H.erba[2], 0.3) }); } const erba = molti(lama, em, E, { fisso: true });
  // sassi e rovine: contorno e crepe
  const pie = mesci('#b9b3a4', H.velo, 0.12), po = mesci(ombraDi('#a9a294'), H.alto, 0.12), sas = (d) => { const s = new THREE.IcosahedronGeometry(1, d), q = s.attributes.position; const v = V(); for (let i = 0; i < q.count; i++) { v.fromBufferAttribute(q, i); const k = 0.82 + 0.3 * Math.abs(Math.sin(v.x * 4.1 + v.y * 2.7) * Math.cos(v.z * 3.7 - v.y)); q.setXYZ(i, v.x * k, v.y * k * 0.8, v.z * k); } s.computeVertexNormals(); return s; };
  // il contorno vuole normali continue: si spinge dal centro
  const guscio = (geo) => { const q = geo.clone(), a = q.attributes.position, n = q.attributes.normal, v = V(); q.computeBoundingBox(); const c = q.boundingBox.getCenter(V()), e = q.boundingBox.getSize(V()); for (let i = 0; i < a.count; i++) { v.fromBufferAttribute(a, i).sub(c); v.set(v.x / e.x, v.y / e.y, v.z / e.z).normalize(); n.setXYZ(i, v.x, v.y, v.z); } return q; };
  const pm = toon({ pietra: true, nebbia: true }), pl = contorno(3), blocchi = (geo, L) => { dipingi(geo, pie, po); molti(geo, pm, L, { ombra: true }); molti(guscio(geo), pl, L, { riceve: false }); };
  { const L = []; for (let i = 0; i < 26; i++) { const a = r() * TAU, d = 5 + 11 * r(), s = 0.1 + 0.42 * Math.pow(r(), 2.4), x = Math.sin(a) * d, z = Math.cos(a) * d; if (!acqua(x, z + 1)) L.push({ x, z, y: s * 0.25, sx: s, ry: r() * 6 }); } blocchi(sas(1), L); }
  if (luogo === 'rovine') {
    const fusto = new THREE.CylinderGeometry(0.46, 0.52, 1, 20, 4), rocchi = [], basi = [], cap = []; const fq = fusto.attributes.position; for (let i = 0; i < fq.count; i++) { const a = Math.atan2(fq.getZ(i), fq.getX(i)), k = 1 - 0.05 * Math.abs(Math.sin(a * 6)); fq.setX(i, fq.getX(i) * k); fq.setZ(i, fq.getZ(i) * k); } fusto.computeVertexNormals();
    for (let i = 0; i < 12; i++) { const a = Math.PI + (i - 5.5) * 0.43, d = 9.5 + (i % 3 === 1 ? 2.2 : 0), x = Math.sin(a) * d, z = Math.cos(a) * d, n = [5, 5, 2, 5, 1, 4, 5, 5, 3, 1, 5, 4][i]; basi.push({ x, z, y: 0.14, sx: 1.35, sy: 0.32, sz: 1.35, ry: a }); for (let j = 0; j < n; j++) rocchi.push({ x: x + (r() - 0.5) * 0.05, z: z + (r() - 0.5) * 0.05, y: 0.8 + j, sy: 0.99, sx: 1 - j * 0.02, ry: r() * 6, rz: j === n - 1 && n < 5 ? 0.12 : 0 }); if (n === 5) cap.push({ x, z, y: 5.45, sx: 1.4, sy: 0.35, sz: 1.4, ry: a }); }
    for (const [i, j] of [[0, 1], [6, 7]]) { const p = (k) => { const a = Math.PI + (k - 5.5) * 0.43, d = 9.5 + (k % 3 === 1 ? 2.2 : 0); return [Math.sin(a) * d, Math.cos(a) * d]; }, [x, z] = p(i), [u, w] = p(j); cap.push({ x: (x + u) / 2, z: (z + w) / 2, y: 5.95, sx: Math.hypot(u - x, w - z) + 1.2, sy: 0.7, sz: 1.05, ry: Math.atan2(-(w - z), u - x) }); }
    for (let i = 0; i < 9; i++) { const a = r() * TAU, d = 6 + 5 * r(); rocchi.push({ x: Math.sin(a) * d, z: Math.cos(a) * d, y: 0.42, rz: Math.PI / 2, ry: r() * 6, sx: 0.9, sy: 0.8 + r() }); basi.push({ x: Math.cos(a) * d, z: Math.sin(a) * d, y: 0.2, sx: 0.5 + r(), sy: 0.5, sz: 0.5 + r() * 0.6, ry: r() * 6, rx: r() * 0.5 }); }
    const cubo = new THREE.BoxGeometry(1, 1, 1, 2, 2, 2); blocchi(fusto, rocchi); blocchi(cubo, [...basi, ...cap]); }
  // foglie nell'aria: funzione pura del tempo
  const nF = 46, fo = new THREE.InstancedMesh(dipingi(new THREE.CircleGeometry(0.045, 5), '#ffffff', '#c9c9d9'), toon({ doppio: true, taglio: 0 }), nF), FF = Array.from({ length: nF }, () => [r(), r(), r(), r(), 0.5 + r()]), fd = new THREE.Object3D(), fc = new THREE.Color(), cf = [H.erba[3], H.erba[2], cielo === 'tramonto' ? '#ffb45e' : '#f2efc0']; for (let i = 0; i < nF; i++) { fc.setRGB(...rgb(cf[i % 3]), THREE.LinearSRGBColorSpace); fo.setColorAt(i, fc); } fo.frustumCulled = false; g.add(fo);
  return { gruppo: g, H, suolo: sm, erba: em, cie, mon, bos,
    /** Imposta la luce e i toni comuni: va chiamata quando questo luogo entra in scena. */
    accendi() { const u = MONDO; u.uSole.value.set(...H.sole).normalize(); u.uLuceTaglio.value.set(...H.taglio); u.uVelo.value.set(...rgb(H.velo)); u.uTinta.value.set(...H.tinta); u.uTintaOmbra.value.set(...H.om); },
    ora(t, vento, cam) { em.uniforms.uCiocca.value.set(vento.x * 0.05, 0, vento.z * 0.05); FF.forEach((q, i) => { const L = 16, x = ((q[0] * L + t * vento.x * 1.7 * q[4]) % L + L) % L - L / 2, z = ((q[1] * L + t * (vento.z * 1.7 + 0.15) * q[4]) % L + L) % L - L / 2, y = 0.3 + ((q[2] * 4 - t * 0.28 * q[4]) % 4 + 4) % 4 + 0.25 * Math.sin(t * 1.7 + q[3] * 9); fd.position.set(x, y, z); fd.rotation.set(t * 2.1 * q[4] + q[3] * 9, t * 1.7 + q[0] * 9, t + q[1] * 5); fd.scale.set(1, 0.55, 1).multiplyScalar(0.7 + 0.7 * q[3]); if (cam) { const d = Math.hypot(cam.x - x, cam.y - y, cam.z - z); fd.scale.multiplyScalar(smoothstep(1.6, 4, d)); } fd.updateMatrix(); fo.setMatrixAt(i, fd.matrix); }); fo.instanceMatrix.needsUpdate = true; },
    lampo(k, col) { for (const m of [cie, mon, bos]) { m.material.uniforms.uLampo.value = k; m.material.uniforms.uLampoCol.value.set(...rgb(col)); } },
    /** Toglie alberi, colonne e sassi che starebbero addosso alla camera o fra lei e l'azione. S: segmenti [x0, z0, x1, z1]. */
    libera(S) { const k = JSON.stringify(S); if (k === sgombro) return; sgombro = k; for (const { m, L, M } of pezzi) { m.instanceMatrix.array.set(M); L.forEach((q, i) => { const R = Math.max(Math.abs(q.sx || 1), q.sz || 0) * 0.5; if (S.some(([a, b, c, d]) => { const X = c - a, Z = d - b, t = Math.max(0, Math.min(1, ((q.x - a) * X + (q.z - b) * Z) / (X * X + Z * Z || 1))); return Math.hypot(q.x - a - X * t, q.z - b - Z * t) < R + 0.5 + 1.9 * (1 - t); })) m.setMatrixAt(i, zero); }); m.instanceMatrix.needsUpdate = true; } },
    butta() { g.traverse((o) => { if (o.geometry) o.geometry.dispose(); if (o.material) o.material.dispose(); if (o.isInstancedMesh) o.dispose(); }); tele.forEach((t) => t.dispose()); } };
}
