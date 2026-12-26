// Alberi, cespugli e vasi: chiome a ciuffi di foglie (texture generata), mosse dal vento nello shader.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { rng } from './math.js';
import { M, materia } from './citta-materia.js';
import { quartieri } from './citta-cantiere.js';

let foglia = null;
function texFoglie() {
  if (foglia) return foglia; const N = 256, c = document.createElement('canvas'); c.width = c.height = N; const x = c.getContext('2d'), r = rng(91);
  x.clearRect(0, 0, N, N);
  for (let i = 0; i < 46; i++) { const a = r() * 6.283, d = Math.sqrt(r()) * N * 0.36, l = N * (0.1 + 0.05 * r()), px = N / 2 + Math.cos(a) * d, py = N / 2 + Math.sin(a) * d, v = 150 + r() * 105; x.save(); x.translate(px, py); x.rotate(a + (r() - 0.5) * 1.8); x.fillStyle = `rgb(${v},${v},${v})`; x.beginPath(); x.moveTo(-l, 0); x.quadraticCurveTo(0, -l * 0.55, l, 0); x.quadraticCurveTo(0, l * 0.55, -l, 0); x.fill(); x.strokeStyle = `rgba(90,90,90,.5)`; x.lineWidth = 1.2; x.beginPath(); x.moveTo(-l, 0); x.lineTo(l, 0); x.stroke(); x.restore(); }
  // i bordi trasparenti prendono il colore delle foglie: niente aloni scuri nelle mipmap
  const d = x.getImageData(0, 0, N, N); for (let i = 0; i < d.data.length; i += 4) if (d.data[i + 3] < 8) { d.data[i] = d.data[i + 1] = d.data[i + 2] = 190; }
  foglia = new THREE.DataTexture(new Uint8Array(d.data.buffer), N, N); foglia.generateMipmaps = true; foglia.minFilter = THREE.LinearMipmapLinearFilter; foglia.magFilter = THREE.LinearFilter; foglia.colorSpace = THREE.SRGBColorSpace; foglia.anisotropy = 4; foglia.needsUpdate = true; return foglia;
}
/** Chioma: n ciuffi (piani) distribuiti sulla superficie di piu' lobi. Alta 1, larga 1, base a y=0. */
function chioma(n, seme, { lobi = 7, ciuffo = 0.3, forma = 'tonda' } = {}) {
  const r = rng(seme), L = [], P = [], Nn = [], UV = [], A = [], ix = [];
  for (let i = 0; i < lobi; i++) { const a = i * 2.4 + r(), h = (i + 0.5) / lobi; const y = forma === 'alta' ? 0.12 + 0.76 * h : 0.32 + 0.42 * h; const rr = forma === 'alta' ? 0.16 * Math.sin(Math.PI * (0.2 + 0.72 * h)) : 0.24 * Math.sin(Math.PI * (0.25 + 0.6 * h)); L.push([Math.cos(a) * rr, y, Math.sin(a) * rr, forma === 'alta' ? 0.2 : 0.24 + 0.06 * r()]); }
  const q = new THREE.Quaternion(), e = new THREE.Euler(), v = new THREE.Vector3(), o = new THREE.Vector3();
  for (let i = 0; i < n; i++) {
    const l = L[i % lobi], z = 2 * r() - 1, a = r() * 6.283, s = Math.sqrt(1 - z * z), k = 0.72 + 0.34 * r(); o.set(Math.cos(a) * s, z * 0.85, Math.sin(a) * s); const c = [l[0] + o.x * l[3] * k, l[1] + o.y * l[3] * k, l[2] + o.z * l[3] * k];
    e.set(r() * 6.28, r() * 6.28, r() * 6.28); q.setFromEuler(e); const g = ciuffo * (0.75 + 0.5 * r()) * 0.5, om = THREE.MathUtils.clamp(0.3 + 0.75 * Math.hypot(c[0], (c[1] - 0.5) * 0.9, c[2]) / 0.46 * (0.62 + 0.5 * c[1]), 0.25, 1.05);
    for (let j = 0; j < 4; j++) { v.set(j & 1 ? g : -g, j & 2 ? g : -g, 0).applyQuaternion(q); P.push(c[0] + v.x, c[1] + v.y, c[2] + v.z); const nx = c[0] * 1.5 + o.x * 0.6, ny = (c[1] - 0.42) * 1.5 + o.y * 0.6 + 0.25, nz = c[2] * 1.5 + o.z * 0.6, nl = Math.hypot(nx, ny, nz) || 1; Nn.push(nx / nl, ny / nl, nz / nl); UV.push(j & 1 ? 1 : 0, j & 2 ? 1 : 0); const t = om * (0.86 + 0.28 * r()); A.push(t * (0.94 + 0.16 * r()), t, t * 0.9); }
    ix.push(i * 4, i * 4 + 1, i * 4 + 3, i * 4, i * 4 + 3, i * 4 + 2);
  }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(Nn, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(UV, 2)); g.setAttribute('color', new THREE.Float32BufferAttribute(A, 3)); g.setIndex(ix); return g;
}
/** Conifera: palchi di rami inclinati. */
function conifera(n, seme) {
  const r = rng(seme), P = [], Nn = [], UV = [], A = [], ix = []; let i = 0;
  for (let k = 0; k < n; k++) { const h = Math.pow((k + 0.5) / n, 0.85), R = 0.3 * (1 - h) + 0.02, a = k * 2.399, l = R * (0.8 + 0.4 * r()), w = R * 0.62, cx = Math.cos(a), cz = Math.sin(a), y = 0.1 + 0.88 * h; const t = 0.62 + 0.38 * r();
    for (const [s, q] of [[-1, 0.1], [1, 0.1], [-1, 1], [1, 1]]) { P.push(cx * l * q - cz * s * w * (0.35 + 0.65 * q), y - l * q * 0.55 + (q < 0.5 ? 0.05 : 0), cz * l * q + cx * s * w * (0.35 + 0.65 * q)); Nn.push(cx * 0.75, 0.62, cz * 0.75); UV.push(s < 0 ? 0 : 1, q); const g = t * (0.45 + 0.6 * q); A.push(g, g, g); }
    ix.push(i, i + 1, i + 3, i, i + 3, i + 2); i += 4; }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(P, 3)); g.setAttribute('normal', new THREE.Float32BufferAttribute(Nn, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(UV, 2)); g.setAttribute('color', new THREE.Float32BufferAttribute(A, 3)); g.setIndex(ix); return g;
}
function tronco() {
  const l = [], cil = (a, b, r0, r1) => { const A = new THREE.Vector3(...a), B = new THREE.Vector3(...b), d = B.clone().sub(A), g = new THREE.CylinderGeometry(r1, r0, d.length(), 7, 1, true); g.applyQuaternion(new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.normalize())); g.translate(...A.add(B).multiplyScalar(0.5).toArray()); l.push(g); };
  cil([0, -0.02, 0], [0, 0.42, 0], 0.028, 0.02); cil([0, 0.4, 0], [0.12, 0.66, 0.06], 0.018, 0.006); cil([0, 0.36, 0], [-0.13, 0.62, 0.03], 0.016, 0.005); cil([0, 0.42, 0], [0.01, 0.72, -0.12], 0.016, 0.005); return mergeGeometries(l);
}
const VERDI = ['#5d7a32', '#4c6d2c', '#6d8537', '#557433', '#7a8a3c'], AUTUNNO = ['#b5762a', '#a3562a', '#c79436', '#7f7a35'], CONI = ['#33502f', '#2c4a32', '#3e5a33'];
/**
 * lista: [{x,y,z,h,tipo,lod,c}] -> gruppo. tipo: 'tonda' | 'alta' | 'pino' | 'cespuglio'. lod 0 = vicino, 1 = lontano.
 */
export function creaVerde(U, lista, { seme = 3, stagione = 'estate' } = {}) {
  const g = new THREE.Group(), r = rng(seme), tex = texFoglie(), cat = {};
  const mat = materia(U, { vegetale: true, map: tex, alphaTest: 0.45, lati: true, vertici: true, ruv: 0.8, muovi: `{ vec3 o = vec3(0.);
#ifdef USE_INSTANCING
o = instanceMatrix[3].xyz;
#endif
float a = uT * 1.7 + o.x * .31 + o.z * .23; float k = uVento * .012 * position.y; transformed.x += k * (sin(a) + .5 * sin(a * 2.3 + position.x * 9.)); transformed.z += k * cos(a * .8 + position.z * 7.); }`, colora: 'gRug = .72; gEmi += diffuseColor.rgb * uNebbiaSole * .05 * uEst;' });
  // lato in ombra: niente nero, la foglia lascia passare luce. Nessun ribaltamento della normale sul retro.
  const base = mat.onBeforeCompile; mat.onBeforeCompile = (s) => { base(s); s.fragmentShader = s.fragmentShader.replace('#include <normal_fragment_begin>', '#include <normal_fragment_begin>\nnormal = normalize(vNormal);').replace('#include <lights_fragment_end>', '#include <lights_fragment_end>\n#if NUM_DIR_LIGHTS > 0\nreflectedLight.directDiffuse += diffuseColor.rgb * directionalLights[0].color * .1;\n#endif'); }; mat.customProgramCacheKey = () => 'luogo-verde';
  lista.forEach((a) => { const k = (a.tipo || 'tonda') + (a.lod ? 1 : 0); (cat[k] ??= []).push(a); });
  const geo = { tonda0: () => chioma(240, 5, { lobi: 9, ciuffo: 0.235 }), tonda1: () => chioma(62, 5, { lobi: 7, ciuffo: 0.4 }), alta0: () => chioma(230, 8, { lobi: 8, ciuffo: 0.195, forma: 'alta' }), alta1: () => chioma(70, 8, { lobi: 6, ciuffo: 0.3, forma: 'alta' }), pino0: () => conifera(180, 4), pino1: () => conifera(56, 4), cespuglio0: () => chioma(110, 12, { lobi: 6, ciuffo: 0.32 }), cespuglio1: () => chioma(34, 12, { lobi: 5, ciuffo: 0.5 }) };
  const tronchi = [], prof = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking, map: tex, alphaTest: 0.45, side: THREE.DoubleSide });
  for (const k in cat) {
    const l = cat[k].map((a) => { const t = a.tipo || 'tonda', pal = a.c ? [a.c] : t === 'pino' ? CONI : stagione === 'autunno' ? AUTUNNO : VERDI, h = a.h || 8, w = t === 'alta' ? h * 0.62 : t === 'pino' ? h * 0.8 : t === 'cespuglio' ? h * 1.25 : h * (0.82 + 0.2 * r()), c = new THREE.Color(pal[Math.floor(r() * pal.length)]).multiplyScalar(1.05 + 0.5 * r()); if (t !== 'cespuglio' && !(a.lod && t === 'pino')) tronchi.push({ m: M.terra, c: '#6a5644', x: a.x, y: a.y, z: a.z, w: t === 'pino' ? h * 0.7 : h, h, d: t === 'pino' ? h * 0.7 : h, ry: r() * 6 }); return { m: 0, c, x: a.x, y: (a.y || 0) - (t === 'cespuglio' ? h * 0.2 : 0), z: a.z, w, h, d: w, ry: r() * 6.283 }; });
    g.add(quartieri(geo[k](), l, mat, U, {}, (m) => { m.customDepthMaterial = prof; }));
  }
  if (tronchi.length) g.add(quartieri(tronco(), tronchi.map((t) => ({ ...t, y: t.y || 0 })), materia(U, { lati: true }), U));
  return g;
}
