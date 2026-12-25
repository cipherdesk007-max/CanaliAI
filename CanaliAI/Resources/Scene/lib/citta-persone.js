// Persone piccole: corpo modellato (testa, capelli, busto, braccia, gambe, scarpe), camminata nello shader, vestiti e carnagioni diversi.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { rng } from './math.js';
import { materia } from './citta-materia.js';
import { istanze } from './citta-cantiere.js';

/** Tubo ovale lungo una linea: anelli [y, rx, rz, z, x]. parte: 0 pelle, 1 capelli, 2 maglia, 3 pantaloni, 4 scarpe. arto: 0 fermo, 1/2 gambe, 3/4 braccia. */
function tubo(anelli, parte, arto = 0, n = 12) {
  const p = [], ix = [], P = [], A = []; anelli.forEach(([y, rx, rz, z = 0, x = 0]) => { for (let i = 0; i < n; i++) { const a = (i / n) * 6.283185; p.push(x + Math.cos(a) * rx, y, z + Math.sin(a) * rz); P.push(parte); A.push(arto); } });
  for (let j = 0; j < anelli.length - 1; j++) for (let i = 0; i < n; i++) { const a = j * n + i, b = j * n + (i + 1) % n; ix.push(a, a + n, b, b, a + n, b + n); }
  for (const [j, s] of [[0, 1], [anelli.length - 1, -1]]) { const [y, , , z = 0, x = 0] = anelli[j], c = p.length / 3; p.push(x, y, z); P.push(parte); A.push(arto); for (let i = 0; i < n; i++) { const a = j * n + i, b = j * n + (i + 1) % n; if (s > 0) ix.push(c, a, b); else ix.push(c, b, a); } }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(p, 3)); g.setAttribute('aParte', new THREE.Float32BufferAttribute(P, 1)); g.setAttribute('aArto', new THREE.Float32BufferAttribute(A, 1)); g.setIndex(ix); g.computeVertexNormals(); return g;
}
function corpo(gonna) {
  const l = [];
  for (const [s, a] of [[-1, 1], [1, 2]]) { const x = s * 0.092; l.push(tubo([[0.06, 0.045, 0.05, -0.01, x], [0.28, 0.056, 0.062, -0.012, x], [0.36, 0.062, 0.068, -0.015, x], [0.5, 0.066, 0.07, 0, x], [0.72, 0.085, 0.092, 0, x], [0.9, 0.094, 0.108, 0, x * 0.95]], gonna ? 0 : 3, a)); l.push(tubo([[0.0, 0.043, 0.12, 0.045, x], [0.045, 0.047, 0.125, 0.043, x], [0.075, 0.042, 0.085, 0.01, x], [0.1, 0.038, 0.045, -0.01, x]], 4, a)); }
  if (gonna) l.push(tubo([[0.52, 0.225, 0.19], [0.7, 0.19, 0.155], [0.94, 0.145, 0.112]], 3)); else l.push(tubo([[0.82, 0.12, 0.1], [0.9, 0.172, 0.125], [1.0, 0.158, 0.112]], 3));
  l.push(tubo([[0.95, 0.166, 0.118], [1.06, 0.15, 0.106], [1.22, 0.172, 0.12, 0.008], [1.36, 0.188, 0.118, 0], [1.44, 0.15, 0.092, -0.01], [1.475, 0.075, 0.065, -0.012]], 2, 0, 16));
  for (const [s, a] of [[-1, 3], [1, 4]]) { const x = s * 0.2; l.push(tubo([[1.43, 0.04, 0.045, 0, x * 0.93], [1.38, 0.058, 0.06, 0, x], [1.2, 0.05, 0.053, 0, x * 1.08], [1.1, 0.045, 0.047, 0.005, x * 1.12], [0.93, 0.036, 0.037, 0.03, x * 1.14]].reverse(), 2, a, 10)); l.push(tubo([[0.79, 0.018, 0.03, 0.05, x * 1.13], [0.86, 0.027, 0.042, 0.042, x * 1.14], [0.94, 0.027, 0.03, 0.03, x * 1.14]], 0, a, 8)); }
  l.push(tubo([[1.45, 0.052, 0.054, -0.008], [1.55, 0.05, 0.052, 0.002]], 0)); l.push(tubo([[1.51, 0.03, 0.04, 0.025], [1.535, 0.055, 0.07, 0.018], [1.6, 0.07, 0.088, 0.008], [1.67, 0.075, 0.092, 0.002], [1.73, 0.062, 0.078, -0.004], [1.765, 0.025, 0.035, -0.006]], 0, 0, 16));
  l.push(tubo(gonna ? [[1.42, 0.06, 0.03, -0.075], [1.52, 0.082, 0.055, -0.055], [1.64, 0.088, 0.085, -0.025], [1.73, 0.076, 0.09, -0.012], [1.785, 0.035, 0.045, -0.012]] : [[1.57, 0.07, 0.04, -0.062], [1.65, 0.083, 0.076, -0.03], [1.72, 0.075, 0.09, -0.012], [1.78, 0.034, 0.045, -0.01]], 1, 0, 16));
  l.push(tubo([[1.585, 0.008, 0.012, 0.1], [1.63, 0.007, 0.008, 0.094]], 0, 0, 6)); return mergeGeometries(l);
}
const PELLI = ['#e2b193', '#c68d68', '#8d5a3c', '#efc6a8', '#6d432c', '#d6a07a'], CAP = ['#2a1d16', '#4b3222', '#8a6238', '#16130f', '#9a938a', '#b58b52'], SU = ['#c9483a', '#e8e4da', '#2f5d8c', '#e0a63a', '#3f6b52', '#262b33', '#8fa9b8', '#b8637c', '#d8cdb8'], GIU = ['#2b3546', '#3d4148', '#1f2226', '#7b6a55', '#4d5f7a', '#a89a84'];
const ANIMA = `
attribute float aParte, aArto; attribute vec4 aGente; attribute vec3 aPelle, aCap, aGiu; varying float vParte; varying vec3 vC0, vC1, vC3;`;
const MUOVI = `{
  float f = aGente.x, v = aGente.y, sed = aGente.z; float ph = f * 6.283 + uT * v * 4.3; float am = clamp(v / 1.3, 0., 1.6); float s = sin(ph);
  if (aArto > .5) { bool ga = aArto < 2.5; float lato = (aArto == 1. || aArto == 4.) ? 1. : -1.; vec3 pv = ga ? vec3(0., .92, 0.) : vec3(0., 1.4, 0.); float an = lato * s * am * (ga ? .5 : .42); if (!ga) an += .04 * sin(uT * 1.3 + f * 9.);
    if (ga && sed > .5) an = -1.45;
    vec3 q = transformed - pv; float gi = 0.; if (ga && transformed.y < .5) { float kn = sed > .5 ? 1.45 : max(0., -cos(ph) * lato) * am * .85; vec3 k0 = vec3(0., .5 - pv.y, 0.); q -= k0; float cs = cos(kn), sn = sin(kn); q.yz = vec2(cs * q.y + sn * q.z, -sn * q.y + cs * q.z); objectNormal.yz = vec2(cs * objectNormal.y + sn * objectNormal.z, -sn * objectNormal.y + cs * objectNormal.z); q += k0; }
    if (!ga && transformed.y < 1.12) { float kn = -(.18 + .3 * am); if (aGente.w > .5) kn = -1.9; vec3 k0 = vec3(0., 1.12 - pv.y, 0.); q -= k0; float cs = cos(kn), sn = sin(kn); q.yz = vec2(cs * q.y + sn * q.z, -sn * q.y + cs * q.z); q += k0; }
    float c = cos(an), n = sin(an); q.yz = vec2(c * q.y + n * q.z, -n * q.y + c * q.z); transformed = q + pv; }
  transformed.y += abs(cos(ph)) * .025 * am - (sed > .5 ? .47 : 0.); transformed.x += sin(ph) * .012 * am;
}`;
/**
 * lista: [{x,y,z,ry,v,h,sed,tel, su, giu, via:[dx,dz,lunghezza]}] v = passo in m/s (0 = ferma); via = percorso avanti e indietro all'infinito.
 * Restituisce { gruppo, update(t) }: la posizione e' funzione pura del tempo.
 */
export function creaGente(U, lista, { seme = 11 } = {}) {
  const g = new THREE.Group(), r = rng(seme), pezzi = [], pick = (a) => a[Math.floor(r() * a.length)];
  const mat = materia(U, { persona: true, ruv: 0.85, lati: true, chiave: 'gente', vertexPrima: (v) => v.replace('#include <common>', `#include <common>\n${ANIMA}`).replace('#include <begin_vertex>', '#include <begin_vertex>\nvParte = aParte; vC0 = aPelle; vC1 = aCap; vC3 = aGiu;'), muovi: MUOVI.replaceAll('objectNormal.yz', 'objN.yz').replaceAll('objectNormal.y', 'objN.y').replaceAll('objectNormal.z', 'objN.z').replace('{', '{ vec3 objN = objectNormal;'),
    colora: 'if (vParte < .5) diffuseColor.rgb = vC0; else if (vParte < 1.5) diffuseColor.rgb = vC1; else if (vParte > 2.5) diffuseColor.rgb = vParte < 3.5 ? vC3 : vec3(.05, .048, .045); gRug = vParte < .5 ? .55 : .9; gAlt = 0.;' });
  const cf = mat.onBeforeCompile; mat.onBeforeCompile = (s) => { cf(s); s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying float vParte; varying vec3 vC0, vC1, vC3;'); };
  for (const gonna of [false, true]) {
    const l = lista.filter((x, i) => (x.gonna ?? ((i * 7) % 10 < 4)) === gonna); if (!l.length) continue; const geo = corpo(gonna), n = l.length, G = new Float32Array(n * 4), K = [0, 1, 2].map(() => new Float32Array(n * 3)), col = new THREE.Color();
    l.forEach((x, i) => { G.set([r(), x.v || 0, x.sed ? 1 : 0, x.tel ? 1 : 0], i * 4); [pick(PELLI), pick(CAP), x.giu || pick(GIU)].forEach((c, k) => { col.set(c); K[k].set([col.r, col.g, col.b], i * 3); }); x.k = (x.h || 1.62 + 0.24 * r()) / 1.78; });
    geo.setAttribute('aGente', new THREE.InstancedBufferAttribute(G, 4)); ['aPelle', 'aCap', 'aGiu'].forEach((k, i) => geo.setAttribute(k, new THREE.InstancedBufferAttribute(K[i], 3)));
    const m = istanze(geo, l.map((x) => ({ m: 14, c: x.su || pick(SU), x: x.x, y: x.y || 0, z: x.z, w: x.k, h: x.k, d: x.k, ry: x.ry || 0 })), mat, U); m.frustumCulled = false; g.add(m); pezzi.push([m, l]);
  }
  const M4 = new THREE.Matrix4(), Q = new THREE.Quaternion(), Y = new THREE.Vector3(0, 1, 0), Pp = new THREE.Vector3(), S = new THREE.Vector3();
  return { gruppo: g, update(t) { for (const [m, l] of pezzi) { let mosso = false; l.forEach((x, i) => { if (!x.via) return; mosso = true; const L = x.via[2], d0 = Math.hypot(x.via[0], x.via[1]) || 1, giro = L * 2; let s = ((x.fase || 0) * giro + t * x.v) % giro; const indietro = s > L; if (indietro) s = giro - s; const dx = x.via[0] / d0, dz = x.via[1] / d0; m.setMatrixAt(i, M4.compose(Pp.set(x.x + dx * s, x.y || 0, x.z + dz * s), Q.setFromAxisAngle(Y, Math.atan2(dx, dz) + (indietro ? Math.PI : 0)), S.setScalar(x.k))); }); if (mosso) m.instanceMatrix.needsUpdate = true; } } };
}
