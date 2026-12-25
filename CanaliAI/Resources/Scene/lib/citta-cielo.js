// Cielo, ora del giorno e meteo: da "ora" (0-24) e "meteo" escono sole, foschia, nuvole, luce d'ambiente e luci accese.
import * as THREE from 'three';
import { clamp01, lerp, smoothstep, rng } from './math.js';

const ORE = { alba: 6.9, mattina: 9.2, giorno: 11, mezzogiorno: 12.6, pomeriggio: 16.2, tramonto: 18.45, crepuscolo: 19.25, notte: 22.5 };
const METEO = ['sereno', 'velato', 'nuvoloso', 'pioggia', 'neve', 'nebbia'];
export const oraDi = (x) => (typeof x === 'number' && isFinite(x) ? ((x % 24) + 24) % 24 : ORE[String(x || '').toLowerCase()] ?? 16.2);
export const meteoDi = (x) => (METEO.includes(x) ? x : 'velato');

// altezza del sole (gradi) -> tavolozza: alto, orizzonte, sole, forza del sole, ambiente, foschia, foschia verso il sole, luci accese
const T = [
  [-14, '#0a1226', '#1c2740', '#9fb6e0', 0.35, 0.5, '#18213a', '#243056', 1],
  [-5, '#1c2f57', '#8a6f86', '#ff9a6a', 0.05, 0.75, '#5d5c78', '#d08a72', 1],
  [1, '#40639c', '#f7a06a', '#ff8a40', 1.9, 0.85, '#d3a08c', '#ffae6c', 0.55],
  [9, '#3f78bd', '#f7cc98', '#ffb368', 3.5, 0.95, '#dcc0a6', '#ffd196', 0.12],
  [24, '#2f6db8', '#c9dbe8', '#ffe6c2', 4.1, 1, '#c3cfd8', '#f3e6d0', 0],
  [55, '#2463b4', '#bcd6ea', '#fff4e4', 4.4, 1.05, '#c0d0dd', '#e6ecee', 0],
].map((r) => r.map((x) => (typeof x === 'string' ? new THREE.Color(x) : x)));
function tavolozza(e) {
  let i = 0; while (i < T.length - 2 && e > T[i + 1][0]) i++; const a = T[i], b = T[i + 1], k = clamp01((e - a[0]) / (b[0] - a[0]));
  return a.map((x, j) => (x.isColor ? x.clone().lerp(b[j], k) : lerp(x, b[j], k)));
}

/** Tutta la luce del luogo e' tarata per l'esposizione dei look (circa 0.9-1). */
const ESPO = 0.72;
const SKY = `
uniform vec3 uAlto, uOriz, uSoleC, uSoleD, uNub, uTerra; uniform float uCop, uTc, uNotte, uGrigio, uSeme, uPmrem; varying vec3 vD;
float ha(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float ru(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(ha(i), ha(i + vec2(1., 0.)), f.x), mix(ha(i + vec2(0., 1.)), ha(i + 1.), f.x), f.y); }
float fb(vec2 p){ float a = .5, s = 0.; for (int i = 0; i < 5; i++) { s += a * ru(p); p = mat2(1.6, 1.2, -1.2, 1.6) * p; a *= .5; } return s; }
void main(){
  vec3 d = normalize(vD); float y = max(d.y, 0.), c = max(0., dot(d, uSoleD));
  vec3 col = mix(uOriz, uAlto, pow(smoothstep(0., .62, y), .62));
  col += uSoleC * (pow(c, 8.) * .16 + pow(c, 90.) * .5) * (1. - uGrigio);
  if (y > .004) {
    vec2 p = d.xz / (d.y + .13); vec2 q = p * .95 + uSeme + vec2(uTc * .012, uTc * .004); float n = fb(q + .55 * fb(q * 1.7)), m = smoothstep(1. - uCop, 1.28 - uCop * .82, n + .12);
    float ps = fb(q + uSoleD.xz * .16 + .55 * fb(q * 1.7)); float lu = clamp(.62 + (n - ps) * 2.6, 0., 1.4);
    vec3 nu = mix(uNub * .52, uNub * 1.12 + uSoleC * .16 * (1. - uGrigio), lu * mix(1., .75, m)); nu += uSoleC * pow(c, 5.) * .55 * (1. - m) * (1. - uGrigio);
    col = mix(col, nu, m * smoothstep(.0, .16, y) * .94);
  }
  if (uNotte > .05) { vec2 sp = d.xz / (d.y + .35) * 130.; float st = step(.9965, ha(floor(sp))) * smoothstep(.5, .1, length(fract(sp) - .5)); col += st * uNotte * (1. - uCop) * smoothstep(.05, .3, y); }
  col += uSoleC * smoothstep(.99985, .99996, c) * 9. * (1. - uGrigio) * (1. - uPmrem);
  if (d.y < 0.) col = mix(uOriz, uTerra, smoothstep(0., -.18, d.y) * uPmrem);
  gl_FragColor = vec4(col, 1.);
}`;

/**
 * { ora, meteo, seme, verso } -> { gruppo, U aggiornati, sole, luce(center, raggio), update(t, camera) }
 * verso: da che parte viene il sole rispetto all'inquadratura (gradi; 0 = davanti a chi guarda verso -z, 90 = da destra).
 */
export function creaCielo({ renderer, U, ora, meteo, seme = 7, verso = 62, raggio = 260, centro = [0, 0, 0], foschia = 1, orizzonte = 0 }) {
  const g = new THREE.Group(), O = oraDi(ora), W = meteoDi(meteo), giorno = Math.sin(((O - 6.4) / 12.6) * Math.PI), el = O > 6 && O < 19.2 ? Math.max(1.2, 2 + 50 * giorno) : O >= 19.2 && O < 20.2 ? -6 : -14;
  const [, alto, oriz, soleC, soleK, amb, neb, nebS, luci] = tavolozza(el), notte = el < -8 ? 1 : 0;
  const cop = { sereno: 0.36, velato: 0.52, nuvoloso: 0.8, pioggia: 1.02, neve: 0.98, nebbia: 0.9 }[W], grigio = { sereno: 0, velato: 0.12, nuvoloso: 0.62, pioggia: 0.95, neve: 0.85, nebbia: 0.9 }[W], sp = 1 - grigio;
  // da nuvoloso in poi il cielo si ingrigisce e il sole si vela, ma l'ora si legge ancora
  const bn = (c, k, v) => { const l = 0.3 * c.r + 0.55 * c.g + 0.15 * c.b; return c.clone().lerp(new THREE.Color(l, l * 1.02, l * 1.07), k).multiplyScalar(v); };
  const A = bn(alto, grigio * 0.85, lerp(1, 1.25, grigio)), H = bn(oriz, grigio * 0.8, lerp(1, 0.86, grigio)), N = bn(neb, grigio * 0.8, lerp(1, 0.86, grigio)), NS = bn(nebS, grigio, lerp(1, 0.85, grigio));
  const e = Math.max(el, notte ? 38 : 3.2) * Math.PI / 180, a = (verso * Math.PI) / 180, dir = new THREE.Vector3(Math.sin(a) * Math.cos(e), Math.sin(e), -Math.cos(a) * Math.cos(e)).normalize();
  const dens = { sereno: 0.00062, velato: 0.00098, nuvoloso: 0.0012, pioggia: 0.0021, neve: 0.0026, nebbia: 0.0062 }[W] * foschia;
  for (const c of [A, H, N, NS]) c.multiplyScalar(ESPO); U.uSole.value.copy(dir); U.uNebbia.value.copy(N); U.uNebbiaSole.value.copy(NS); U.uNeb.value.set(dens, W === 'nebbia' ? 0.012 : 0.0042, orizzonte, 0.995); U.uLuci.value = Math.max(luci, W === 'pioggia' ? 0.35 : W === 'nebbia' ? 0.3 : 0); U.uBagnato.value = W === 'pioggia' ? 1 : 0; U.uNeve.value = W === 'neve' ? 1 : 0; U.uEst.value = lerp(1, 0.16, Math.max(luci, notte)); U.uVento.value = W === 'pioggia' ? 1.8 : 1;

  const u = { uAlto: { value: A }, uOriz: { value: H.clone().lerp(N, 0.9) }, uSoleC: { value: soleC.clone().multiplyScalar(ESPO * (notte ? 0.15 : 1)) }, uSoleD: { value: dir }, uNub: { value: bn(oriz.clone().lerp(new THREE.Color('#ffffff'), 0.5 * (1 - luci)), grigio, ESPO * (notte ? 0.45 : lerp(1, 0.72, grigio))) }, uTerra: { value: N.clone().multiplyScalar(0.36).lerp(new THREE.Color('#3b352c'), 0.4 * (1 - luci)) }, uCop: { value: cop }, uTc: { value: 0 }, uNotte: { value: notte }, uGrigio: { value: grigio }, uSeme: { value: (seme * 3.713) % 41 }, uPmrem: { value: 1 } };
  const cupola = new THREE.Mesh(new THREE.SphereGeometry(1, 48, 32), new THREE.ShaderMaterial({ uniforms: u, vertexShader: 'varying vec3 vD; void main(){ vD = position; vec4 p = projectionMatrix * mat4(mat3(modelViewMatrix)) * vec4(position, 1.); gl_Position = p.xyww; }', fragmentShader: SKY, side: THREE.BackSide, depthWrite: false, depthTest: true, toneMapped: false }));
  cupola.frustumCulled = false; cupola.renderOrder = -10;
  const sc = new THREE.Scene(); sc.add(cupola); const pm = new THREE.PMREMGenerator(renderer), tm = renderer.toneMapping; renderer.toneMapping = THREE.NoToneMapping; const rt = pm.fromScene(sc, 0, 0.1, 10); renderer.toneMapping = tm; pm.dispose(); u.uPmrem.value = 0; g.add(cupola);

  const sole = new THREE.DirectionalLight(soleC.clone().lerp(new THREE.Color('#ffffff'), 0.18), soleK * 2.75 * ESPO * lerp(1, 0.07, grigio)); sole.castShadow = true; sole.shadow.mapSize.set(4096, 4096); sole.shadow.radius = lerp(1, 5, grigio);
  const cielo = new THREE.HemisphereLight(A.clone().lerp(H, 0.5), new THREE.Color('#6b6152').lerp(N, 0.3), 0.2 * ESPO * amb * lerp(1, 1.8, grigio)); g.add(sole, sole.target, cielo);
  const punta = (x, y, z, r) => { const c = sole.shadow.camera; Object.assign(c, { left: -r, right: r, top: r, bottom: -r, near: 10, far: 1500 }); c.updateProjectionMatrix(); sole.target.position.set(x, y, z); sole.position.set(x, y, z).addScaledVector(dir, 750); sole.target.updateMatrixWorld(); sole.updateMatrixWorld(); sole.shadow.bias = -0.00012; sole.shadow.normalBias = r / 4096 * 3.2; sole.shadow.autoUpdate = false; sole.shadow.needsUpdate = true; };
  punta(...centro, raggio);

  // pioggia e neve: strisce o fiocchi in una scatola che segue la camera, funzione pura del tempo
  let cade = null;
  if (W === 'pioggia' || W === 'neve') {
    const n = W === 'pioggia' ? 2600 : 3400, r = rng(seme + 5), p = new Float32Array(n * 12), s = new Float32Array(n * 16), ix = []; 
    for (let i = 0; i < n; i++) { const x = r(), y = r(), z = r(), w = r(); for (let k = 0; k < 4; k++) { p.set([x, y, z], (i * 4 + k) * 3); s.set([k & 1 ? 1 : -1, k & 2 ? 1 : -1, w, r()], (i * 4 + k) * 4); } ix.push(i * 4, i * 4 + 1, i * 4 + 2, i * 4 + 2, i * 4 + 1, i * 4 + 3); }
    const gg = new THREE.BufferGeometry(); gg.setAttribute('position', new THREE.BufferAttribute(p, 3)); gg.setAttribute('s', new THREE.BufferAttribute(s, 4)); gg.setIndex(ix);
    const neve = W === 'neve'; cade = new THREE.Mesh(gg, new THREE.ShaderMaterial({ transparent: true, depthWrite: false, uniforms: { t: { value: 0 }, box: { value: 46 }, col: { value: N.clone().lerp(new THREE.Color('#ffffff'), neve ? 0.8 : 0.45).multiplyScalar(lerp(1, 0.45, luci)) } },
      vertexShader: `attribute vec4 s; uniform float t, box; varying vec2 q; varying float a; void main(){ q = s.xy; vec3 b = vec3(box, box * .8, box); vec3 v = ${neve ? 'vec3(1.1 * sin(t * .7 + s.z * 6.) * .6, -1.6 - s.z, .5)' : 'vec3(1.6, -13. - 3. * s.z, .6)'};
        vec3 p = position * b + v * t; p = mod(p - cameraPosition + b * .5, b) - b * .5; float d = length(p); a = smoothstep(1.2, 4., d) * (1. - smoothstep(box * .3, box * .48, d));
        vec3 w = p + cameraPosition; vec4 c = viewMatrix * vec4(w, 1.); ${neve ? 'c.xy += s.xy * (.012 + .016 * s.z);' : 'vec3 dv = normalize((viewMatrix * vec4(v, 0.)).xyz); c.xyz += dv * s.y * .34; c.x += s.x * .0065;'} gl_Position = projectionMatrix * c; }`,
      fragmentShader: `uniform vec3 col; varying vec2 q; varying float a; void main(){ gl_FragColor = vec4(col, a * ${neve ? 'smoothstep(1., .3, length(q)) * .9' : '(1. - abs(q.x)) * (1. - q.y * q.y) * .3'}); }` })); cade.frustumCulled = false; cade.renderOrder = 20; g.add(cade);
  }
  return { gruppo: g, sole, punta, env: rt.texture, envK: lerp(0.62, 1.05, grigio) * (notte ? 1.6 : lerp(1, 1.7, luci)), notte, luci, dir, W, O, orizzonte: H,
    update(t) { u.uTc.value = t; U.uT.value = t; if (cade) cade.material.uniforms.t.value = t; }, spegni() { if (sole.shadow.map) { sole.shadow.map.dispose(); sole.shadow.map = null; } }, dispose() { rt.dispose(); this.spegni(); } };
}
