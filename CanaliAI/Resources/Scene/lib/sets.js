// Le scenografie: ogni look ha un set, una luce d'ambiente, un corridoio, una citta' e uno sciame propri.
// Convenzione: pavimento a y = 0, soggetto intorno a y = 1.3, camera davanti (z positivo).
import { THREE, rng, ease, seg, smoothstep, audio } from './stage.js';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { fatLines, noise3 } from './objects.js';

const TAU = Math.PI * 2, C = (x) => new THREE.Color(x), mixHex = (a, b, t) => C(a).lerp(C(b), t);

// ---------------------------------------------------------------- luce d'ambiente (riflessi)
export function environment(L) {
  const s = new THREE.Scene(), P = L.P;
  const panel = (w, h, pos, color, k) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: C(color).multiplyScalar(k), side: THREE.DoubleSide })); m.position.set(...pos); m.lookAt(0, 0, 0); s.add(m); };
  const dome = (top, mid, bot, k = 1) => { const m = new THREE.Mesh(new THREE.SphereGeometry(20, 32, 24), new THREE.MeshBasicMaterial({ vertexColors: true, side: THREE.BackSide })); const p = m.geometry.attributes.position, col = new Float32Array(p.count * 3), t = C(top), i = C(mid), b = C(bot);
    for (let n = 0; n < p.count; n++) { const y = p.getY(n) / 20, c = y > 0 ? i.clone().lerp(t, Math.pow(y, 0.6)) : i.clone().lerp(b, Math.min(1, -y * 4)); c.multiplyScalar(k).toArray(col, n * 3); } m.geometry.setAttribute('color', new THREE.BufferAttribute(col, 3)); s.add(m); };
  switch (L.env) {
    case 'night': dome('#05070f', '#0c1124', '#020308'); panel(9, 2, [0, 10, 2], '#dfe9ff', 5); panel(1, 9, [-9, 1, 3], P.a, 7); panel(1, 9, [9, 1, 2], P.b, 7); panel(5, 1, [0, 3, -11], P.a, 3); break;
    case 'windows': dome('#0a0f12', '#1a2023', '#0b0907'); for (let i = 0; i < 4; i++) panel(1.6, 8, [10, 2, -4 + i * 3], '#ffc78a', 7); panel(8, 5, [-10, 3, 2], P.b, 0.9); panel(7, 3, [0, 9, 6], '#cfdde2', 1.0); break;
    case 'sunset': dome(P.top, P.bg, P.floor, 1.3); panel(20, 0.8, [0, 0.8, -12], P.sun[0], 6); panel(20, 0.5, [0, 1, 12], P.b, 4); panel(6, 2.5, [0, 10, 3], '#ffffff', 3.5); panel(1, 8, [-11, 3, 2], P.a, 5); break;
    case 'sky': dome(P.top, P.bg, P.floor, 1.15); panel(3, 3, [8, 7, 4], P.sunCol, 14); break;
    case 'softbox': dome('#3a2d1d', '#4a3a26', '#1a130b'); panel(10, 1.6, [0, 9, 4], '#fff3df', 8); panel(1.4, 11, [-8, 2, 4], '#fff3df', 9); panel(0.7, 11, [8.5, 2, 3], '#ffffff', 8); panel(9, 5, [3, 3, 11], '#ffe2b8', 1.1); panel(12, 0.35, [0, 1, -10], P.a, 5); break;
    default: dome('#ffffff', '#d9dde2', '#a8a39b', 0.85); panel(9, 5, [0, 10, 2], '#ffffff', 5); panel(3, 8, [-10, 3, 4], '#ffffff', 3.2); panel(1.5, 8, [10, 3, 3], '#ffffff', 3.6); panel(5, 8, [2, 0, 12], '#8a9099', 1);
  }
  return s;
}

// ---------------------------------------------------------------- fondali
/** Cupola infinita: sfumatura, sole (anche a strisce), nuvole, stelle, oppure carta millimetrata. */
export function backdrop(L) {
  const P = L.P, name = L.name, sun = P.sun || [P.sunCol || P.a, P.a];
  const u = { top: { value: C(P.top) }, mid: { value: C(P.bg) }, bot: { value: C(P.floor) }, line: { value: C(P.line || '#ffffff') }, s0: { value: C(sun[0]) }, s1: { value: C(sun[1]) }, t: { value: 0 },
    sunDir: { value: new THREE.Vector3(...(name === 'nature' ? [0.5, 0.3, -1] : [0, 0.17, -1])).normalize() }, kind: { value: { synthwave: 1, nature: 2, blueprint: 3, neon: 4, cinematic: 5, luxury: 6 }[name] || 0 }, px: { value: 1 } };
  const m = new THREE.Mesh(new THREE.SphereGeometry(1, 48, 32), new THREE.ShaderMaterial({
    uniforms: u, side: THREE.BackSide, depthWrite: false, depthTest: false, fog: false,
    vertexShader: 'varying vec3 vD; void main(){ vD = position; vec4 p = projectionMatrix * vec4(mat3(viewMatrix) * position, 1.); gl_Position = p.xyww; }',
    fragmentShader: `uniform vec3 top, mid, bot, line, s0, s1, sunDir; uniform float t, px; uniform int kind; varying vec3 vD;
      float h(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
      float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.-2.*f); return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
      float fb(vec2 p){ float a = .5, s = 0.; for (int i = 0; i < 5; i++) { s += a * n(p); p = p * 2.03 + 7.1; a *= .5; } return s; }
      void main(){
        vec3 d = normalize(vD); float y = d.y; vec3 c;
        if (kind == 3) { gl_FragColor = vec4(mix(mid, top, .5 + .5 * y), 1.); return; }
        c = y > 0. ? mix(mid, top, pow(smoothstep(0., kind == 1 ? .42 : kind == 2 ? .34 : .75, y), .75)) : mix(mid, bot, smoothstep(0., .25, -y));
        float sd = dot(d, sunDir);
        if (kind == 1) {
          c = mix(c, s1, .4 * exp(-max(y, 0.) * 9.));
          vec2 g = vec2(d.x, d.y - sunDir.y) / max(.05, -d.z * .98); float r = length(g), R = .175;
          float yy = (g.y + R) / (2. * R), cut = yy < .62 ? step(.5 - (.62 - yy) * .55, fract(yy * 11.)) : 1.;
          float disk = smoothstep(R, R - .004, r) * step(d.z, 0.) * step(0., y) * cut;
          c += s1 * .35 * exp(-r * 3.2) * step(d.z, 0.);
          c = mix(c, mix(s1, s0, smoothstep(.1, .9, yy)) * 1.02, disk);
          vec2 q = d.xy * 160. / max(.2, abs(d.z)); float st = step(.992, h(floor(q))) * smoothstep(.45, .0, length(fract(q) - .5)); c += st * smoothstep(.25, .6, y) * .8;
        } else if (kind == 2) {
          c += s0 * (.55 * pow(max(sd, 0.), 18.) + 2.5 * smoothstep(.9992, .9996, sd));
          if (y > .015) { vec2 q = d.xz / (y + .12) * 1.3 + t * .012; float k = smoothstep(.54, .8, fb(q)); c = mix(c, vec3(1., .98, .95) * (1. + .25 * pow(max(sd, 0.), 4.)), k * .85 * smoothstep(.015, .16, y)); }
        } else if (kind == 4) {
          vec2 q = d.xy * 120. / max(.25, abs(d.z)); c += step(.994, h(floor(q))) * smoothstep(.4, 0., length(fract(q) - .5)) * smoothstep(.1, .5, y) * .5;
        } else if (kind == 5) { c *= .75 + .5 * fb(d.xy * 3. + t * .02); c += mid * 1.1 * exp(-length(d.xy - vec2(.12, .16)) * 3.) * step(d.z, 0.);
        } else if (kind == 6) { c = mix(c, mid * 1.4, exp(-length(d.xy - vec2(0., .12)) * 3.2) * step(d.z, 0.)); }
        gl_FragColor = vec4(c, 1.);
      }` }));
  m.renderOrder = -10; m.frustumCulled = false; m.userData.tick = (t) => { u.t.value = t; };
  return m;
}

// ---------------------------------------------------------------- texture procedurali
const texCache = new Map();
function canvasTex(key, size, paint, rep = 1, srgb = true) {
  if (!texCache.has(key)) { const c = document.createElement('canvas'); c.width = c.height = size; paint(c.getContext('2d'), size); const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(rep, rep); t.anisotropy = 8; if (srgb) t.colorSpace = THREE.SRGBColorSpace; texCache.set(key, t); }
  return texCache.get(key);
}
/** Rumore che si ripete senza giunte (toro), 0..1 */
function tileNoise(seed, oct, freq) { const n = noise3(seed); return (u, v) => { let s = 0, a = 0.5, f = freq; for (let i = 0; i < oct; i++) { const A = u * TAU, B = v * TAU, r = f / TAU; s += a * n(Math.cos(A) * r + 9, Math.sin(A) * r + Math.cos(B) * r + 5, Math.sin(B) * r + 3); f *= 2; a *= 0.5; } return s; }; }
const fill = (g, n, fn) => { const im = g.createImageData(n, n); for (let y = 0; y < n; y++) for (let x = 0; x < n; x++) { const c = fn(x / n, y / n); im.data.set([c[0], c[1], c[2], 255], (y * n + x) * 4); } g.putImageData(im, 0, 0); };
const concreteTex = (rep) => canvasTex('concrete' + rep, 384, (g, n) => { const a = tileNoise(3, 5, 5), b = tileNoise(8, 3, 40); fill(g, n, (u, v) => { const k = 150 + a(u, v) * 110 + (b(u, v) - 0.45) * 50; return [k, k, k]; }); g.strokeStyle = 'rgba(20,20,20,.55)'; g.lineWidth = 2; g.strokeRect(0, 0, n, n); }, rep);
const marbleTex = (P) => canvasTex('marble' + P.a, 512, (g, n) => { const a = tileNoise(5, 5, 4), b = tileNoise(21, 4, 6), base = C(P.floor).convertLinearToSRGB(), v0 = C(P.a).convertLinearToSRGB(); fill(g, n, (u, v) => { const k = Math.abs(Math.sin((u + v) * TAU + a(u, v) * 13)), vein = Math.pow(1 - k, 14) * (0.25 + b(u, v)), s = 1 + (a(v, u) - 0.5) * 0.9; return [0, 1, 2].map((i) => { const x = [base.r, base.g, base.b][i] * 255 * s, y = [v0.r, v0.g, v0.b][i] * 255; return x + (y - x) * Math.min(0.75, vein); }); }); }, 5);
const windowTex = (key, wall, lit, share) => canvasTex('win' + key, 256, (g, n) => { const r = rng(17); g.fillStyle = wall; g.fillRect(0, 0, n, n); for (let y = 0; y < 8; y++) for (let x = 0; x < 8; x++) { const on = r() < share; g.fillStyle = on ? lit[Math.floor(r() * lit.length)] : 'rgba(0,0,0,.55)'; g.globalAlpha = on ? 0.55 + r() * 0.45 : 1; g.fillRect(x * 32 + 7, y * 32 + 6, 18, 20); g.globalAlpha = 1; } });
const dotTex = () => canvasTex('dot', 64, (g) => { const q = g.createRadialGradient(32, 32, 0, 32, 32, 32); q.addColorStop(0, 'rgba(255,255,255,1)'); q.addColorStop(0.35, 'rgba(255,255,255,.4)'); q.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = q; g.fillRect(0, 0, 64, 64); });

// ---------------------------------------------------------------- pezzi comuni
/** Ombra di contatto: senza, gli oggetti sembrano incollati sullo sfondo. */
export function contactShadow(r, strength, color = '#000000') {
  const m = new THREE.Mesh(new THREE.PlaneGeometry(r * 2, r * 2), new THREE.MeshBasicMaterial({ map: dotTex(), color, transparent: true, opacity: strength, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -2, polygonOffsetUnits: -2 }));
  m.rotation.x = -Math.PI / 2; m.position.y = 0.012; m.renderOrder = 1; return m;
}
function dust(rand, n, box, color, size, opacity = 0.7, add = true) {
  const p = new Float32Array(n * 3); for (let i = 0; i < n; i++) p.set([(rand() - 0.5) * box[0], rand() * box[1], (rand() - 0.5) * box[2]], i * 3);
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.BufferAttribute(p, 3));
  return new THREE.Points(g, new THREE.PointsMaterial({ size, map: dotTex(), color, transparent: true, opacity, depthWrite: false, blending: add ? THREE.AdditiveBlending : THREE.NormalBlending }));
}
/** Limbo fotografico tondo: pavimento e parete senza spigolo, a 360 gradi. */
function cyc(color, r = 15, h = 16, z = 0) {
  const pts = [new THREE.Vector2(0.001, 0), new THREE.Vector2(r - 5, 0)]; for (let i = 1; i <= 12; i++) { const a = (i / 12) * Math.PI / 2; pts.push(new THREE.Vector2(r - 5 + Math.sin(a) * 5, 5 - Math.cos(a) * 5)); } pts.push(new THREE.Vector2(r, h));
  const m = new THREE.Mesh(new THREE.LatheGeometry(pts, 96), new THREE.MeshStandardMaterial({ color, roughness: 0.95, side: THREE.DoubleSide, envMapIntensity: 0.6 })); m.receiveShadow = true; m.position.z = z; return m;
}
function shaft(w, h, color, k) {
  return new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.ShaderMaterial({ uniforms: { c: { value: C(color).multiplyScalar(k) } }, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, side: THREE.DoubleSide,
    vertexShader: 'varying vec2 v; void main(){ v = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.); }',
    fragmentShader: 'uniform vec3 c; varying vec2 v; void main(){ float e = smoothstep(0., .35, v.x) * smoothstep(1., .65, v.x) * smoothstep(0., .45, v.y) * (.35 + .65 * v.y); gl_FragColor = vec4(c * e, 1.); }' }));
}
const arch = (w, h, t, d) => { const s = new THREE.Shape(), r = w / 2; s.moveTo(-r - t, 0); s.lineTo(-r - t, h - r); s.absarc(0, h - r, r + t, Math.PI, 0, true); s.lineTo(r + t, 0); s.lineTo(r, 0); s.lineTo(r, h - r); s.absarc(0, h - r, r, 0, Math.PI, false); s.lineTo(-r, 0); s.closePath(); const g = new THREE.ExtrudeGeometry(s, { depth: d, bevelEnabled: true, bevelSize: 0.03, bevelThickness: 0.03, bevelSegments: 2, curveSegments: 32 }); g.translate(0, 0, -d / 2); return g; };
const disc = (r, y, h, mat, seg = 96) => { const m = new THREE.Mesh(new THREE.CylinderGeometry(r, r, h, seg), mat); m.position.y = y + h / 2; m.receiveShadow = m.castShadow = true; return m; };
const ringPts = (r, y = 0, n = 96, a0 = 0, a1 = TAU) => { const p = []; for (let i = 0; i < n; i++) for (const k of [i, i + 1]) { const a = a0 + (k / n) * (a1 - a0); p.push(Math.cos(a) * r, y, Math.sin(a) * r); } return p; };
const gridPts = (half, step, y = 0) => { const p = []; for (let i = -half; i <= half + 1e-6; i += step) p.push(-half, y, i, half, y, i, i, y, -half, i, y, half); return p; };

/** Molte scatole in una sola mesh, con uv proporzionali (le finestre restano quadrate) e colore per scatola. */
function boxes(list, uvk = 1) {
  const pos = [], nor = [], uv = [], col = [];
  for (const { x, y = 0, z, w, h, d, c = '#ffffff' } of list) { const k = C(c), X0 = x - w / 2, X1 = x + w / 2, Z0 = z - d / 2, Z1 = z + d / 2, Y0 = y, Y1 = y + h;
    const q = (a, b, e, f, n, U, V2) => { const o = Math.round(X0 * 7 + Z0 * 3) / 8; for (const [p, u, v] of [[a, 0, 0], [b, U, 0], [e, U, V2], [a, 0, 0], [e, U, V2], [f, 0, V2]]) { pos.push(...p); nor.push(...n); uv.push(u + o, v + o); col.push(k.r, k.g, k.b); } };
    q([X0, Y0, Z1], [X1, Y0, Z1], [X1, Y1, Z1], [X0, Y1, Z1], [0, 0, 1], w * uvk, h * uvk); q([X1, Y0, Z0], [X0, Y0, Z0], [X0, Y1, Z0], [X1, Y1, Z0], [0, 0, -1], w * uvk, h * uvk);
    q([X1, Y0, Z1], [X1, Y0, Z0], [X1, Y1, Z0], [X1, Y1, Z1], [1, 0, 0], d * uvk, h * uvk); q([X0, Y0, Z0], [X0, Y0, Z1], [X0, Y1, Z1], [X0, Y1, Z0], [-1, 0, 0], d * uvk, h * uvk); q([X0, Y1, Z1], [X1, Y1, Z1], [X1, Y1, Z0], [X0, Y1, Z0], [0, 1, 0], 0, 0); }
  const g = new THREE.BufferGeometry(); for (const [n, a, s] of [['position', pos, 3], ['normal', nor, 3], ['uv', uv, 2], ['color', col, 3]]) g.setAttribute(n, new THREE.Float32BufferAttribute(a, s)); return g;
}
const boxEdges = (list) => { const p = []; for (const { x, y = 0, z, w, h, d } of list) { const X = [x - w / 2, x + w / 2], Y = [y, y + h], Z = [z - d / 2, z + d / 2]; for (const a of [0, 1]) for (const b of [0, 1]) { p.push(X[0], Y[a], Z[b], X[1], Y[a], Z[b], X[a], Y[0], Z[b], X[a], Y[1], Z[b], X[a], Y[b], Z[0], X[a], Y[b], Z[1]); } } return p; };

/** Griglia luminosa synthwave con linee antialias. */
function gridFloor(L, size = 160) {
  const P = L.P, m = new THREE.Mesh(new THREE.PlaneGeometry(size, size), new THREE.ShaderMaterial({ uniforms: { base: { value: C(P.floor) }, line: { value: C(P.a) }, far: { value: mixHex(P.bg, P.a, 0.3) } }, extensions: { derivatives: true },
    vertexShader: 'varying vec3 w; varying float z; void main(){ vec4 p = modelMatrix * vec4(position, 1.); w = p.xyz; vec4 q = viewMatrix * p; z = -q.z; gl_Position = projectionMatrix * q; }',
    fragmentShader: `uniform vec3 base, line, far; varying vec3 w; varying float z;
      void main(){ vec2 g = w.xz / 1.1, f = max(fwidth(g), 1e-4), a = abs(fract(g - .5) - .5); vec2 l = smoothstep(f * 1.1 + .018, f * .2 + .006, a); vec2 gl = exp(-a * 16.) * .22; float fade = exp(-z * .035);
        float k = max(l.x, l.y) * min(1., .05 / max(f.x, f.y) + .25) ; vec3 c = base + line * (k * 1.25 + max(gl.x, gl.y)) * fade; gl_FragColor = vec4(mix(far * .5, c, clamp(fade * 1.6, 0., 1.)), 1.); }` }));
  m.rotation.x = -Math.PI / 2; return m;
}
function mountains(rand, L, wire) {
  const g = new THREE.PlaneGeometry(150, 16, 74, 5), p = g.attributes.position, n = noise3(Math.floor(rand() * 999)); for (let i = 0; i < p.count; i++) { const x = p.getX(i), row = Math.round((p.getY(i) + 8) / 3.2), away = smoothstep(9, 34, Math.abs(x)), h = away * (0.25 + n(x * 0.13, row, 3)) * 15 * Math.sin((row / 5) * Math.PI); p.setXYZ(i, x, Math.max(0, h), -row * 3.2); } g.computeVertexNormals();
  const grp = new THREE.Group(); grp.add(new THREE.Mesh(g, new THREE.MeshBasicMaterial({ color: mixHex(L.P.floor, L.P.top, 0.5), polygonOffset: true, polygonOffsetFactor: 2, polygonOffsetUnits: 2, side: THREE.DoubleSide })));
  if (wire) { const w = new THREE.LineSegments(new THREE.WireframeGeometry(g), new THREE.LineBasicMaterial({ color: C(L.P.b), transparent: true, opacity: 0.45 })); grp.add(w); } grp.position.z = -42; return grp;
}
function palm(rand, L) {
  const g = new THREE.Group(), dark = new THREE.MeshStandardMaterial({ color: mixHex(L.P.floor, L.P.a, 0.12), roughness: 0.6, side: THREE.DoubleSide }), H = 4.2 + rand() * 1.6, bend = (rand() - 0.5) * 1.2;
  const c = new THREE.CatmullRomCurve3([new THREE.Vector3(0, 0, 0), new THREE.Vector3(bend * 0.3, H * 0.5, 0), new THREE.Vector3(bend, H, 0)]); g.add(new THREE.Mesh(new THREE.TubeGeometry(c, 16, 0.12, 8), dark));
  for (let i = 0; i < 9; i++) { const a = (i / 9) * TAU + rand(), s = new THREE.Shape(); s.moveTo(0, 0); s.quadraticCurveTo(0.9, 0.55, 2.1, -0.75); s.quadraticCurveTo(0.95, 0.1, 0, -0.12); const m = new THREE.Mesh(new THREE.ShapeGeometry(s, 10), dark); m.position.set(bend, H, 0); m.rotation.y = a; g.add(m); const t = m.clone(); t.rotation.x = 0.7; g.add(t); } return g;
}
// natura
const landHeight = (seed, path) => { const n = noise3(seed); return (x, z) => { const e = path ? smoothstep(1.6, 9, Math.abs(x)) : smoothstep(3.2, 13, Math.hypot(x, z)); let s = 0, a = 1, f = 0.09; for (let i = 0; i < 4; i++) { s += a * (n(x * f + 7, 1, z * f + 3) - 0.42); a *= 0.45; f *= 2.1; } const far = smoothstep(16, 60, Math.hypot(x, path ? 0 : z)); const h = (s * 3.2 + far * 5) * e + (n(x * 0.8, 3, z * 0.8) - 0.5) * 0.12 * e; return path || h < 0 ? h : h * (1 - smoothstep(-1, 3, z)); }; }; // dal lato della camera niente colline: finirebbe sottoterra
function terrain(L, hf, size = 120, cz = 0) {
  const g = new THREE.PlaneGeometry(size, size, 150, 150); g.rotateX(-Math.PI / 2); const p = g.attributes.position, col = new Float32Array(p.count * 3), n = noise3(77), a = C(L.P.floor), b = mixHex(L.P.floor, '#c9b36a', 0.4), d = mixHex(L.P.floor, '#1d3a1c', 0.45);
  for (let i = 0; i < p.count; i++) { const x = p.getX(i), z = p.getZ(i) + cz; p.setY(i, hf(x, z)); p.setZ(i, z); const k = n(x * 0.35, 5, z * 0.35), c = a.clone().lerp(k > 0.5 ? b : d, Math.min(1, Math.abs(k - 0.5) * 2)); c.toArray(col, i * 3); }
  g.setAttribute('color', new THREE.BufferAttribute(col, 3)); g.computeVertexNormals(); const m = new THREE.Mesh(g, new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 1 })); m.receiveShadow = true; return m;
}
function instanced(geo, mat, list, shadow = true) { const m = new THREE.InstancedMesh(geo, mat, list.length), o = new THREE.Object3D(); list.forEach(({ p, s = [1, 1, 1], r = [0, 0, 0], c }, i) => { o.position.set(...p); o.scale.set(...(Array.isArray(s) ? s : [s, s, s])); o.rotation.set(...r); o.updateMatrix(); m.setMatrixAt(i, o.matrix); if (c) m.setColorAt(i, C(c)); }); m.castShadow = shadow; m.receiveShadow = true; m.frustumCulled = false; return m; }
function woods(rand, L, hf, spots) {
  const g = new THREE.Group(), trunks = [], cones = [], balls = [], G = ['#2f6b34', '#3f7f3a', '#5a8f3c', '#7a9a3e'];
  for (const [x, z, pine] of spots) { const y = hf(x, z), s = 0.8 + rand() * 0.9; trunks.push({ p: [x, y + 0.5 * s, z], s: [s, s, s], c: '#6b4a30' }); const c = mixHex(G[Math.floor(rand() * 4)], L.P.bg, 0.06); if (pine) for (let k = 0; k < 4; k++) cones.push({ p: [x, y + (0.95 + k * 0.62) * s, z], s: [s * (1 - k * 0.2), s, s * (1 - k * 0.2)], r: [0, rand() * 6, 0], c }); else for (let k = 0; k < 4; k++) balls.push({ p: [x + (rand() - 0.5) * 0.9 * s, y + (1.45 + rand() * 0.8) * s, z + (rand() - 0.5) * 0.9 * s], s: s * (0.55 + rand() * 0.35), r: [rand() * 6, rand() * 6, 0], c }); }
  const lm = new THREE.MeshStandardMaterial({ roughness: 0.95, flatShading: true }); if (trunks.length) g.add(instanced(new THREE.CylinderGeometry(0.09, 0.16, 1.2, 8), lm, trunks)); if (cones.length) g.add(instanced(new THREE.ConeGeometry(0.85, 1.25, 9), lm, cones)); if (balls.length) g.add(instanced(new THREE.IcosahedronGeometry(1, 1), lm, balls)); return g;
}
function grass(rand, L, hf, n, area, cz = 0, keep = null) {
  const b = new THREE.BufferGeometry(); b.setAttribute('position', new THREE.Float32BufferAttribute([-0.022, 0, 0, 0.022, 0, 0, 0.05, 0.3, 0.05], 3)); b.setAttribute('normal', new THREE.Float32BufferAttribute([0, 1, 0.2, 0, 1, 0.2, 0, 1, 0.2], 3));
  const list = [], flowers = []; for (let i = 0; i < n; i++) { const x = (rand() - 0.5) * area[0], z = (rand() - 0.5) * area[1] + cz; if (keep && !keep(x, z)) continue; const y = hf(x, z); list.push({ p: [x, y, z], s: [1, 0.5 + rand() * 0.95, 1], r: [0, rand() * 6.28, 0], c: mixHex(rand() < 0.5 ? '#6f9a3a' : '#8fae48', L.P.floor, rand() * 0.6) }); if (rand() < 0.018) flowers.push({ p: [x, y + 0.26, z], s: 0.035 + rand() * 0.03, c: ['#ffffff', '#ffd94a', '#f27fb2', '#b48cf0'][Math.floor(rand() * 4)] }); }
  const g = new THREE.Group(), m = instanced(b, new THREE.MeshStandardMaterial({ side: THREE.DoubleSide, roughness: 1 }), list, false); g.add(m); if (flowers.length) g.add(instanced(new THREE.IcosahedronGeometry(1, 1), new THREE.MeshStandardMaterial({ roughness: 0.8 }), flowers, false)); return g;
}
const rock = (rand, r, color) => { const g = new THREE.IcosahedronGeometry(r, 3), p = g.attributes.position, n = noise3(Math.floor(rand() * 9999)), v = new THREE.Vector3(); for (let i = 0; i < p.count; i++) { v.fromBufferAttribute(p, i); const k = 0.75 + 0.5 * n(v.x * 1.6 / r + 4, v.y * 1.6 / r + 4, v.z * 1.6 / r + 4); v.multiplyScalar(k); p.setXYZ(i, v.x, v.y, v.z); } g.computeVertexNormals(); const m = new THREE.Mesh(g, new THREE.MeshStandardMaterial({ color, roughness: 0.95, flatShading: true })); m.castShadow = m.receiveShadow = true; return m; };

// ---------------------------------------------------------------- set da studio (reveal, turntable, dati)
/** Restituisce { group, top, update }: top = altezza del piano su cui sta il soggetto. ped = con piedistallo. */
export function studio(L, mat, rand, ped) {
  const g = new THREE.Group(), P = L.P; let top = 0, tick = () => {}, shadow = [1.5, 0.45], mirror = 0;
  const std = (o) => new THREE.MeshStandardMaterial(o), phy = (o) => new THREE.MeshPhysicalMaterial(o);
  switch (L.name) {
    case 'neon': {
      const f = new THREE.Mesh(new THREE.CircleGeometry(40, 64), phy({ color: P.floor, metalness: 0.6, roughness: 0.32, transparent: true, opacity: 0.93 })); f.rotation.x = -Math.PI / 2; f.receiveShadow = true; g.add(f); mirror = 1; shadow = [1.3, 0.6];
      const v = Math.floor(rand() * 3), signs = [];
      if (v === 0) { const m = new THREE.Mesh(new THREE.TorusGeometry(1.75, 0.028, 12, 128), mat.glow(P.a, 1.9)); m.position.set(0, 2.0, -2); const n = new THREE.Mesh(new THREE.TorusGeometry(2.05, 0.016, 12, 128, 4.2), mat.glow(P.b, 2.2)); n.position.set(0, 2.2, -2.3); n.rotation.z = 0.5; signs.push(m, n); }
      else if (v === 1) for (let i = 0; i < 9; i++) { const h = 1.6 + 2.6 * Math.abs(Math.sin(i * 1.3 + rand())); const m = new THREE.Mesh(new THREE.CapsuleGeometry(0.022, h, 6, 12), mat.glow(i % 3 === 1 ? P.b : P.a, i % 3 === 1 ? 2.2 : 1.7)); m.position.set((i - 4) * 0.72, h / 2 + 0.15, -2.4 - Math.abs(i - 4) * 0.15); signs.push(m); }
      else for (let i = 0; i < 3; i++) { const m = new THREE.Mesh(new THREE.TorusGeometry(1.9 + i * 0.5, 0.02, 8, 3), mat.glow(i % 2 ? P.b : P.a, 1.9)); m.rotation.z = Math.PI / 2; m.position.set(0, 1.45, -2 - i * 0.5); signs.push(m); }
      signs.forEach((m) => { g.add(m); const r = m.clone(); r.scale.y *= -1; r.position.y *= -1; if (v === 2) { r.scale.y = 1; r.rotation.z = -Math.PI / 2; } g.add(r); });
      const wall = new THREE.Mesh(new THREE.PlaneGeometry(40, 14), std({ color: mixHex(P.bg, '#000000', 0.2), roughness: 0.55, metalness: 0.3 })); wall.position.set(0, 7, -4.2); g.add(wall);
      if (ped) { g.add(disc(1.5, 0, 0.28, phy({ color: '#0b0e18', metalness: 0.5, roughness: 0.3, clearcoat: 1 }))); const e = new THREE.Mesh(new THREE.TorusGeometry(1.5, 0.014, 10, 128), mat.glow(P.b, 2)); e.rotation.x = Math.PI / 2; e.position.y = 0.28; g.add(e); top = 0.28; mirror = 0; }
      g.add(dust(rand, 160, [9, 5, 8], mixHex(P.a, '#ffffff', 0.5), 0.03, 0.5)); break; }
    case 'cinematic': {
      const f = new THREE.Mesh(new THREE.PlaneGeometry(60, 60), std({ color: P.floor, map: concreteTex(14), roughness: 0.6, roughnessMap: concreteTex(14), metalness: 0.05, bumpMap: concreteTex(14), bumpScale: 0.6 })); f.rotation.x = -Math.PI / 2; f.receiveShadow = true; g.add(f);
      const wm = std({ color: P.floor, map: concreteTex(3), bumpMap: concreteTex(3), bumpScale: 0.8, roughness: 0.9 }); const wall = new THREE.Mesh(new THREE.BoxGeometry(30, 14, 0.4), wm); wall.position.set(0, 7, -5.2); wall.receiveShadow = true; g.add(wall);
      const v = Math.floor(rand() * 2); if (v === 0) { const o = new THREE.Mesh(new THREE.CircleGeometry(1.75, 96), new THREE.MeshBasicMaterial({ color: C(P.a).multiplyScalar(0.95) })); o.position.set(0, 2.3, -4.98); const rim = new THREE.Mesh(new THREE.TorusGeometry(1.82, 0.12, 16, 96), wm); rim.position.copy(o.position); g.add(o, rim); }
      else for (let i = -2; i <= 2; i++) { const s = new THREE.Mesh(new THREE.PlaneGeometry(0.34, 5.4), new THREE.MeshBasicMaterial({ color: C(P.a).multiplyScalar(0.95) })); s.position.set(i * 1.25, 3.1, -4.98); g.add(s); }
      for (let i = 0; i < 4; i++) { const s = shaft(1.1, 9, P.a, 0.1); s.position.set(2.6 - i * 1.4, 3.0, -1.6 - i * 0.6); s.rotation.z = -0.62; g.add(s); }
      for (const x of [-3.6, 3.6]) { const c = new THREE.Mesh(new THREE.BoxGeometry(0.9, 14, 0.9), wm); c.position.set(x, 7, -2.4); c.castShadow = c.receiveShadow = true; g.add(c); }
      if (ped) { const m = new THREE.Mesh(new RoundedBoxGeometry(2.5, 0.42, 2.0, 3, 0.03), std({ color: mixHex(P.floor, '#ffffff', 0.1), map: concreteTex(3), bumpMap: concreteTex(3), bumpScale: 0.5, roughness: 0.8 })); m.position.y = 0.21; m.castShadow = m.receiveShadow = true; g.add(m); top = 0.42; }
      const d = dust(rand, 260, [8, 5, 7], P.a, 0.028, 0.75); g.add(d); tick = (t) => { d.position.y = (t * 0.05) % 0.5; d.rotation.y = t * 0.02; }; shadow = [1.5, 0.55]; break; }
    case 'documentary': {
      g.add(cyc(P.floor)); const v = Math.floor(rand() * 3), flat = (c) => std({ color: c, roughness: 0.9 });
      if (v === 0) { const d = new THREE.Mesh(new THREE.CylinderGeometry(1.75, 1.75, 0.12, 96), flat(P.a)); d.rotation.x = Math.PI / 2; d.position.set(0.45, 2.1, -2.6); d.castShadow = true; g.add(d); }
      else if (v === 1) { const a = new THREE.Mesh(new THREE.BoxGeometry(1.7, 4.4, 0.14), flat(P.a)); a.position.set(-0.85, 2.2, -2.7); const b = new THREE.Mesh(new THREE.BoxGeometry(1.7, 3.1, 0.14), flat(P.b)); b.position.set(0.95, 1.55, -2.3); a.castShadow = b.castShadow = true; g.add(a, b); }
      else { const a = new THREE.Mesh(arch(2.5, 3.9, 0.34, 0.3), flat(P.b)); a.position.set(0, 0, -2.4); a.castShadow = a.receiveShadow = true; const s = new THREE.Mesh(new THREE.SphereGeometry(0.34, 48, 32), flat(P.a)); s.position.set(1.55, 0.34, -1.3); s.castShadow = true; g.add(a, s); }
      if (ped) { const m = new THREE.Mesh(new RoundedBoxGeometry(2.3, 0.5, 1.9, 3, 0.02), flat('#ffffff')); m.position.y = 0.25; m.castShadow = m.receiveShadow = true; g.add(m); top = 0.5; } shadow = [1.35, 0.42]; break; }
    case 'pastel': {
      g.add(cyc(P.floor)); const clay = (c) => std({ color: c, roughness: 0.8 }), white = mixHex(P.bg, '#ffffff', 0.7);
      const v = Math.floor(rand() * 2); if (v === 0) { const a = new THREE.Mesh(arch(2.7, 3.9, 0.36, 0.55), clay(white)); a.position.z = -2.3; const b = new THREE.Mesh(arch(3.7, 4.55, 0.36, 0.55), clay(mixHex(P.b, '#ffffff', 0.25))); b.position.z = -2.8; for (const m of [a, b]) { m.castShadow = m.receiveShadow = true; g.add(m); } }
      else { const s = new THREE.Mesh(new THREE.SphereGeometry(1.8, 64, 48), clay(mixHex(P.b, '#ffffff', 0.3))); s.position.set(0.3, 2.4, -3.3); s.castShadow = true; g.add(s); for (let i = 0; i < 3; i++) { const st = new THREE.Mesh(new RoundedBoxGeometry(1.1, 0.45 * (i + 1), 1.1, 4, 0.08), clay(i % 2 ? white : mixHex(P.a, '#ffffff', 0.45))); st.position.set(-1.9 - i * 0.2, 0.225 * (i + 1), -1.2 - i * 0.9); st.castShadow = st.receiveShadow = true; g.add(st); } }
      const cl = new THREE.Group(); [[-1.75, 3.35, -1.5, 1], [1.85, 2.75, -1.2, 0.8]].forEach(([x, y, z, s]) => { const q = new THREE.Group(); [[0, 0, 0.3], [0.3, -0.05, 0.22], [-0.3, -0.05, 0.23], [0.1, 0.15, 0.22]].forEach(([a, b, r]) => { const m = new THREE.Mesh(new THREE.SphereGeometry(r, 32, 24), clay('#ffffff')); m.position.set(a, b, 0); m.castShadow = true; q.add(m); }); q.position.set(x, y, z); q.userData.x = x; q.scale.setScalar(s); cl.add(q); }); g.add(cl);
      [[-1.35, 0.24, 0.9, P.a], [1.5, 0.17, 0.75, P.b], [1.15, 0.11, 1.35, '#ffffff']].forEach(([x, r, z, c]) => { const m = new THREE.Mesh(new THREE.SphereGeometry(r, 40, 28), clay(mixHex(c, '#ffffff', 0.15))); m.position.set(x, r, z); m.castShadow = true; g.add(m); });
      if (ped) { g.add(disc(1.5, 0, 0.26, clay(white)), disc(1.18, 0.26, 0.24, clay(mixHex(P.a, '#ffffff', 0.5)))); top = 0.5; } tick = (t) => { cl.children.forEach((q, i) => { q.position.x = q.userData.x + Math.sin(t * 0.5 + i * 2) * 0.12; }); }; shadow = [1.35, 0.3]; break; }
    case 'synthwave': {
      g.add(gridFloor(L), mountains(rand, L, true)); for (const [x, z] of [[-3.3, -3], [3.5, -4.2], [-5.2, -8], [5.4, -9]]) { const p = palm(rand, L); p.position.set(x, 0, z); g.add(p); }
      if (ped) { const m = disc(1.45, 0, 0.3, phy({ color: P.top, metalness: 0.7, roughness: 0.2, clearcoat: 1 }), 6); g.add(m); const e = new THREE.Mesh(new THREE.TorusGeometry(1.45, 0.02, 8, 6), mat.glow(P.b, 1.6)); e.rotation.set(Math.PI / 2, 0, Math.PI / 6); e.position.y = 0.31; g.add(e); top = 0.3; } shadow = [1.4, 0.75]; break; }
    case 'nature': {
      const hf = landHeight(Math.floor(rand() * 9999), false); g.add(terrain(L, hf)); const sp = []; for (let i = 0; i < 150; i++) { const a = rand() * TAU, r = 7.5 + rand() * 34; sp.push([Math.cos(a) * r, Math.sin(a) * r - 4, rand() < 0.65]); } g.add(woods(rand, L, hf, sp.filter(([x, z]) => z < 3 || Math.abs(x) > 14)));
      g.add(grass(rand, L, hf, 9000, [15, 13], -1.6, (x, z) => Math.hypot(x, z) > 1.15 && z < 3.9 - rand() * 0.9)); for (let i = 0; i < 9; i++) { const a = rand() * TAU, r = 2 + rand() * 3, k = rock(rand, 0.16 + rand() * 0.3, '#8b8c84'); k.position.set(Math.cos(a) * r, 0.03, Math.min(1.7, Math.sin(a) * r - 1)); g.add(k); }
      const s = rock(rand, 1.55, '#94938a'); s.scale.set(1, 0.4, 1); s.position.y = -0.1; g.add(s); top = 0.42; const d = dust(rand, 90, [8, 4, 8], '#fff2c0', 0.035, 0.8); g.add(d); tick = (t) => { d.position.set(Math.sin(t * 0.3) * 0.3, Math.sin(t * 0.21) * 0.15, 0); }; shadow = [1.25, 0.55]; break; }
    case 'blueprint': {
      const p = P.line; g.add(fatLines(gridPts(9, 1), p, 0.7, 1, 0.22)); g.add(fatLines(ringPts(1.7), p, 1.2, 1, 0.8), fatLines(ringPts(2.1), P.b, 0.9, 1, 0.7)); const tk = []; for (let i = 0; i < 72; i++) { const a = (i / 72) * TAU, r = i % 6 ? 2.0 : 1.88; tk.push(Math.cos(a) * r, 0, Math.sin(a) * r, Math.cos(a) * 2.1, 0, Math.sin(a) * 2.1); } g.add(fatLines(tk, P.b, 0.9, 1, 0.8));
      const ax = []; for (let i = 0; i < 22; i++) if (i % 3 !== 2) { const y = i * 0.17; ax.push(0, y, 0, 0, y + 0.12, 0); } g.add(fatLines(ax, P.a, 1.0, 1, 0.75));
      if (ped) { const b = [{ x: 0, z: 0, w: 2.4, h: 0.4, d: 2.0 }]; g.add(new THREE.Mesh(boxes(b), mat('metal')), fatLines(boxEdges(b), p, 1.3)); top = 0.4; } shadow = [0, 0]; break; }
    case 'luxury': {
      const f = new THREE.Mesh(new THREE.CircleGeometry(40, 64), phy({ color: '#ffffff', map: marbleTex(P), metalness: 0.1, roughness: 0.16, clearcoat: 1, clearcoatRoughness: 0.05, transparent: true, opacity: 0.86 })); f.rotation.x = -Math.PI / 2; f.receiveShadow = true; g.add(f); mirror = 1; shadow = [1.3, 0.7];
      const wm = std({ color: P.wall, roughness: 0.55, metalness: 0.15 }), list = [], gold = mat('gold'); for (let i = 0; i < 46; i++) { const a = -1.45 + (i / 45) * 2.9; list.push({ p: [Math.sin(a) * 6.2, 4, -Math.cos(a) * 6.2 + 1.6] }); } g.add(instanced(new THREE.CylinderGeometry(0.24, 0.24, 8, 24), wm, list));
      const v = Math.floor(rand() * 2); if (v === 0) for (let i = 0; i < 3; i++) { const m = new THREE.Mesh(new THREE.TorusGeometry(1.7 + i * 0.24, 0.028 - i * 0.006, 16, 160), gold); m.position.set(0, 1.75, -2.3 - i * 0.25); g.add(m); const r = m.clone(); r.position.y *= -1; g.add(r); }
      else for (let i = -4; i <= 4; i++) { const m = new THREE.Mesh(new THREE.BoxGeometry(0.035, 4.6 - Math.abs(i) * 0.55, 0.035), gold); m.position.set(i * 0.42, (4.6 - Math.abs(i) * 0.55) / 2, -2.5); g.add(m); }
      if (ped) { g.add(disc(1.5, 0, 0.16, phy({ color: '#0b0b0c', roughness: 0.14, clearcoat: 1 })), disc(1.52, 0.16, 0.03, gold), disc(1.25, 0.19, 0.18, phy({ color: '#0b0b0c', roughness: 0.14, clearcoat: 1 })), disc(1.27, 0.37, 0.025, gold)); top = 0.4; mirror = 0; }
      const d = dust(rand, 120, [7, 5, 6], P.a, 0.024, 0.7); g.add(d); tick = (t) => { d.position.y = (t * 0.06) % 0.6; }; break; }
  }
  if (shadow[1]) { const s = contactShadow(shadow[0], shadow[1], L.name === 'pastel' ? '#7a4a5a' : '#000000'); s.position.y = top + 0.014; g.add(s); }
  return { group: g, top, update: tick, mirror };
}

// ---------------------------------------------------------------- corridoio (flythrough): si vola verso il soggetto
export function corridor(L, mat, rand, len = 40) {
  const g = new THREE.Group(), P = L.P, n = Math.round(len / 3), std = (o) => new THREE.MeshStandardMaterial(o); let tick = () => {}, camY = 1.7, mirror = false;
  const each = (fn, a = 0) => { for (let i = a; i < n; i++) fn(i, 2 - i * 3); };
  switch (L.name) {
    case 'neon': { const fr = [new THREE.TorusGeometry(2.5, 0.022, 8, 6), new THREE.TorusGeometry(2.5, 0.022, 8, 4), new THREE.TorusGeometry(2.4, 0.022, 8, 96)][Math.floor(rand() * 3)], ma = mat.glow(P.a, 1.5), mb = mat.glow(P.b, 1.8);
      each((i, z) => { const m = new THREE.Mesh(fr, i % 4 === 2 ? mb : ma); m.position.set(0, 1.9, z); m.rotation.z = fr.parameters.tubularSegments === 4 ? Math.PI / 4 : Math.PI / 6 + i * 0.04; g.add(m); });
      const pan = [], wm = new THREE.MeshPhysicalMaterial({ color: '#0c1020', metalness: 0.7, roughness: 0.35, clearcoat: 0.6 }); for (let i = 0; i < n * 2; i++) for (let k = 0; k < 7; k++) { if (rand() < 0.25) continue; const a = (k / 7) * TAU + 0.2; pan.push({ p: [Math.cos(a) * (3.1 + rand() * 0.5), 1.9 + Math.sin(a) * (3.1 + rand() * 0.5), 3 - i * 1.5], r: [0, 0, a + Math.PI / 2], s: [1, 1, 1] }); } g.add(instanced(new RoundedBoxGeometry(2.0, 0.16, 1.3, 2, 0.05), wm, pan, false)); camY = 1.9; break; }
    case 'cinematic': { const f = new THREE.Mesh(new THREE.PlaneGeometry(40, 120), std({ color: P.floor, map: concreteTex(14), roughnessMap: concreteTex(14), roughness: 0.55 })); f.rotation.x = -Math.PI / 2; f.position.z = -30; f.receiveShadow = true; g.add(f); const cm = std({ color: P.floor, map: concreteTex(3), bumpMap: concreteTex(3), bumpScale: 0.7, roughness: 0.9 });
      const cg = new THREE.BoxGeometry(0.8, 9, 0.8), lg = new THREE.BoxGeometry(6.4, 0.7, 0.8); each((i, z) => { for (const x of [-2.8, 2.8]) { const c = new THREE.Mesh(cg, cm); c.position.set(x, 4.5, z); c.castShadow = c.receiveShadow = true; g.add(c); } const l = new THREE.Mesh(lg, cm); l.position.set(0, 5.4, z); l.castShadow = true; g.add(l); const s = shaft(1.0, 9, P.a, 0.06); s.position.set(1.0, 2.8, z - 1.5); s.rotation.z = -0.62; g.add(s); });
      g.add(dust(rand, 500, [6, 5, 50], P.a, 0.03, 0.7)); g.children.at(-1).position.z = -18; break; }
    case 'documentary': { const f = new THREE.Mesh(new THREE.PlaneGeometry(80, 140), std({ color: P.floor, roughness: 0.95 })); f.rotation.x = -Math.PI / 2; f.position.z = -30; f.receiveShadow = true; g.add(f); each((i, z) => { const c = i % 4 === 1 ? P.a : i % 4 === 3 ? P.b : '#ffffff', m = new THREE.Mesh(new THREE.BufferGeometry(), std({ color: c, roughness: 0.9 })); const w = 5.2, h = 4.9, t = 0.34, s = new THREE.Shape(); s.moveTo(-w / 2, 0); s.lineTo(-w / 2, h); s.lineTo(w / 2, h); s.lineTo(w / 2, 0); s.lineTo(w / 2 - t, 0); s.lineTo(w / 2 - t, h - t); s.lineTo(-w / 2 + t, h - t); s.lineTo(-w / 2 + t, 0); s.closePath(); m.geometry = new THREE.ExtrudeGeometry(s, { depth: 0.34, bevelEnabled: false }); m.position.z = z; m.castShadow = m.receiveShadow = true; g.add(m); }); break; }
    case 'pastel': { const f = new THREE.Mesh(new THREE.PlaneGeometry(80, 140), std({ color: P.floor, roughness: 0.95 })); f.rotation.x = -Math.PI / 2; f.position.z = -30; f.receiveShadow = true; g.add(f); const cs = [P.a, '#ffffff', P.b, '#ffe08a', '#b9a7f2'], geo = arch(4.0, 4.5, 0.42, 0.7); each((i, z) => { const m = new THREE.Mesh(geo, std({ color: mixHex(cs[i % 5], '#ffffff', 0.22), roughness: 0.8 })); m.position.z = z; m.castShadow = m.receiveShadow = true; g.add(m); for (const x of [-1.7, 1.7]) { const r = 0.16 + rand() * 0.2, b = new THREE.Mesh(new THREE.SphereGeometry(r, 32, 24), std({ color: mixHex(cs[(i + 2) % 5], '#ffffff', 0.15), roughness: 0.7 })); b.position.set(x * (0.85 + rand() * 0.2), r, z - 1.5); b.castShadow = true; g.add(b); } }); break; }
    case 'synthwave': { g.add(gridFloor(L, 200)); const mt = mountains(rand, L, true); mt.position.z = -70; g.add(mt); each((i, z) => { for (const x of [-3.4, 3.4]) { if (i % 2) { const p = palm(rand, L); p.position.set(x * (1 + rand() * 0.2), 0, z); g.add(p); } else { const m = new THREE.Mesh(new THREE.ConeGeometry(0.34, 1.1, 4), mat('metal', '#ffffff')); m.position.set(x * 0.8, 0.55, z); g.add(m); } } }); break; }
    case 'nature': { const hf = landHeight(Math.floor(rand() * 9999), true); g.add(terrain(L, hf, 130, -30)); const sp = []; for (let i = 0; i < 230; i++) { const s = rand() < 0.5 ? -1 : 1; sp.push([s * (2.6 + Math.pow(rand(), 1.5) * 22), 6 - rand() * 60, rand() < 0.6]); } g.add(woods(rand, L, hf, sp)); g.add(grass(rand, L, hf, 14000, [13, 52], -18, (x) => Math.abs(x) > 0.55)); camY = 1.55; break; }
    case 'blueprint': { const gates = []; each((i, z) => { gates.push({ x: 0, z, w: 4.6, h: 4.6, d: 0.5 }); }); g.add(fatLines(boxEdges(gates), P.line, 1.2, 1, 0.85)); const c = []; each((i, z) => { for (let k = 0; k < 48; k++) for (const q of [k, k + 1]) { const a = (q / 48) * TAU; c.push(Math.cos(a) * 1.9, 2.0 + Math.sin(a) * 1.9, z - 1.5); } }); g.add(fatLines(c, P.b, 1.0, 1, 0.8)); const fl = []; for (let x = -2; x <= 2; x++) fl.push(x * 1.15, 0, 6, x * 1.15, 0, -50); each((i, z) => fl.push(-2.3, 0, z - 1.5, 2.3, 0, z - 1.5)); g.add(fatLines(fl, P.line, 0.8, 1, 0.4)); camY = 1.9; break; }
    case 'luxury': { const f = new THREE.Mesh(new THREE.PlaneGeometry(40, 120), new THREE.MeshPhysicalMaterial({ map: marbleTex(P), roughness: 0.14, clearcoat: 1, transparent: true, opacity: 0.85 })); f.rotation.x = -Math.PI / 2; f.position.z = -30; f.receiveShadow = true; g.add(f); const gold = mat('gold'), wall = std({ color: P.wall, roughness: 0.55, metalness: 0.15 }), a1 = arch(3.7, 4.9, 0.07, 0.12), a2 = arch(3.95, 5.1, 0.5, 0.9), q = new THREE.Group(); each((i, z) => { const m = new THREE.Mesh(a1, gold), w = new THREE.Mesh(a2, wall); m.position.z = z + 0.52; w.position.z = z; w.castShadow = true; q.add(m, w); }); g.add(q); const r = q.clone(); r.scale.y = -1; g.add(r); g.add(dust(rand, 300, [5, 5, 44], P.a, 0.024, 0.8)); g.children.at(-1).position.z = -18; mirror = true; break; }
  }
  return { group: g, update: tick, camY, mirror };
}

// ---------------------------------------------------------------- citta' / plastico / bosco dall'alto
export function city(L, mat, rand) {
  const g = new THREE.Group(), P = L.P, std = (o) => new THREE.MeshStandardMaterial(o); let tick = () => {};
  const plan = (n, step, hmin, hmax, colors, gap = 2.1) => { const out = []; for (let i = -n; i <= n; i++) for (let j = -n; j <= n; j++) { const x = i * step + (rand() - 0.5) * 0.15, z = j * step + (rand() - 0.5) * 0.15, r = Math.hypot(x, z); if (r < gap || (i % 4 === 0 && r > gap + 1)) continue; let h = (hmin + Math.pow(rand(), 2.2) * (hmax - hmin)) * smoothstep(gap - 0.8, gap + 5.5, r) + 0.25, w = step * (0.6 + rand() * 0.22), d = step * (0.6 + rand() * 0.22); if (z > -1.5 && r < 15) h = Math.min(h, 0.3 + 0.25 * rand() + Math.max(0, Math.abs(x) - z * 0.6 - 3) * 0.35); out.push({ x, z, w, h, d, c: colors[Math.floor(rand() * colors.length)] }); if (h > 2.4 && rand() < 0.6) out.push({ x, z, y: h, w: w * 0.6, h: h * 0.2, d: d * 0.6, c: colors[0] }); } return out; };
  const ground = (m) => { const f = new THREE.Mesh(new THREE.PlaneGeometry(160, 160), m); f.rotation.x = -Math.PI / 2; f.receiveShadow = true; g.add(f); return f; };
  const lit = (list, key, lights, share, k, o = {}) => { const t = windowTex(key, '#000000', lights, share), m = new THREE.Mesh(boxes(list, 0.55), std({ vertexColors: true, roughness: 0.45, metalness: 0.4, emissiveMap: t, emissive: '#ffffff', emissiveIntensity: k, ...o })); m.castShadow = m.receiveShadow = true; g.add(m); return m; };
  switch (L.name) {
    case 'neon': { const l = plan(10, 1.35, 0.6, 7, ['#141a33', '#0f1428', '#1b1636']); lit(l, 'n' + P.a, [P.a, P.a, '#cfe6ff', P.b], 0.36, 1.1); g.add(fatLines(boxEdges(l.filter((_, i) => i % 6 === 0)), P.a, 1.1, 1.5)); g.add(fatLines(boxEdges(l.filter((_, i) => i % 11 === 3)), P.b, 1.1, 1.9)); ground(std({ color: '#0a0d18', metalness: 0.6, roughness: 0.4 })); break; }
    case 'cinematic': { const l = plan(12, 1.4, 0.8, 8, ['#3a4146', '#2c3236', '#4a4741']); lit(l, 'c' + P.a, [P.a, '#ffe3b8', '#ffd08a'], 0.24, 1.15, { metalness: 0.1, roughness: 0.8 }); ground(std({ color: '#23282b', roughness: 0.6 })); for (let i = 0; i < 7; i++) { const m = new THREE.Mesh(new THREE.PlaneGeometry(26, 3), new THREE.MeshBasicMaterial({ map: dotTex(), color: mixHex(P.bg, '#ffffff', 0.25), transparent: true, opacity: 0.16, depthWrite: false })); m.position.set((rand() - 0.5) * 16, 0.8 + rand(), -3 - i * 2.2); g.add(m); } break; }
    case 'documentary': { const l = plan(11, 1.35, 0.4, 5, ['#ffffff', '#fbfaf7', '#f1efea']); l.forEach((b, i) => { if (i % 17 === 4) b.c = P.a; else if (i % 23 === 7) b.c = P.b; }); const m = new THREE.Mesh(boxes(l), std({ vertexColors: true, roughness: 0.9 })); m.castShadow = m.receiveShadow = true; g.add(m); ground(std({ color: P.floor, roughness: 0.95 })); break; }
    case 'pastel': { const cs = [P.a, P.b, '#ffffff', '#ffe08a', '#b9a7f2'].map((c) => mixHex(c, '#ffffff', 0.3)), by = cs.map(() => []), roofs = []; for (const b of plan(8, 1.7, 0.5, 2.6, [0, 1, 2, 3, 4], 2.0)) { if (b.y) continue; const k = b.c; by[k].push({ p: [b.x, b.h / 2, b.z], s: [b.w, b.h, b.d] }); roofs.push({ p: [b.x, b.h + 0.28, b.z], s: [b.w * 0.8, 0.56, b.d * 0.8], r: [0, Math.PI / 4, 0], c: cs[(k + 1) % 5] }); } by.forEach((l, k) => l.length && g.add(instanced(new RoundedBoxGeometry(1, 1, 1, 3, 0.09), std({ color: cs[k], roughness: 0.8 }), l))); g.add(instanced(new THREE.ConeGeometry(0.75, 1, 4), std({ roughness: 0.8 }), roofs)); const tr = []; for (let i = 0; i < 70; i++) { const a = rand() * TAU, r = 1.9 + rand() * 11; tr.push({ p: [Math.cos(a) * r, 0.42, Math.sin(a) * r], s: 0.2 + rand() * 0.16, c: rand() < 0.5 ? '#a8dcae' : '#86cba0' }); } g.add(instanced(new THREE.SphereGeometry(1, 20, 14), std({ roughness: 0.85 }), tr)); ground(std({ color: P.floor, roughness: 0.95 })); break; }
    case 'synthwave': { const l = plan(10, 1.5, 0.8, 7.5, ['#1d1046', '#2a1360', '#160a38']); lit(l, 's' + P.a, [P.b, P.sun[0], P.a], 0.36, 0.95); g.add(fatLines(boxEdges(l.filter((_, i) => i % 5 === 0)), P.b, 1.0, 1.2)); g.add(gridFloor(L)); break; }
    case 'nature': { const hf = landHeight(Math.floor(rand() * 9999), false); g.add(terrain(L, hf)); const sp = []; for (let i = 0; i < 330; i++) { const a = rand() * TAU, r = 3.6 + Math.pow(rand(), 0.7) * 34; sp.push([Math.cos(a) * r, Math.sin(a) * r, rand() < 0.55]); } g.add(woods(rand, L, hf, sp.filter(([x, z]) => z < -1.5 || Math.abs(x) > 5.5 + z * 0.6))); const w = new THREE.Mesh(new THREE.CircleGeometry(3.4, 64), new THREE.MeshPhysicalMaterial({ color: '#3f8fae', roughness: 0.08, metalness: 0.2, clearcoat: 1 })); w.rotation.x = -Math.PI / 2; w.scale.set(1.25, 0.8, 1); w.position.set(-1.2, 0.05, 3.2); g.add(w); g.add(grass(rand, L, hf, 7000, [13, 13], 0, (x, z) => ((x + 1.2) / 4.3) ** 2 + ((z - 3.2) / 2.8) ** 2 > 1)); break; }
    case 'blueprint': { const l = plan(8, 1.5, 0.5, 5.5, ['#fff']); g.add(new THREE.Mesh(boxes(l), mat('plastic')), fatLines(boxEdges(l), P.line, 1.0, 1, 0.9)); g.add(fatLines(boxEdges(l.filter((_, i) => i % 19 === 5)), P.a, 1.6)); g.add(fatLines(gridPts(14, 1.5), P.b, 0.7, 1, 0.35)); break; }
    case 'luxury': { const l = [], cap = []; for (const b of plan(9, 1.45, 0.8, 6.5, ['#4a4f58', '#6a5a44'])) { if (b.y) continue; l.push(b, { ...b, y: b.h, w: b.w * 0.72, d: b.d * 0.72, h: b.h * 0.22 }, { ...b, y: b.h * 1.22, w: b.w * 0.42, d: b.d * 0.42, h: b.h * 0.16 }); cap.push({ x: b.x, z: b.z, y: b.h - 0.05, w: b.w * 1.03, h: 0.07, d: b.d * 1.03 }, { x: b.x, z: b.z, y: b.h * 1.38, w: b.w * 0.2, h: b.h * 0.14, d: b.d * 0.2 }); for (const s of [-0.25, 0.25]) cap.push({ x: b.x + b.w * s, z: b.z, w: 0.04, h: b.h, d: b.d * 1.02 }); } const m = new THREE.Mesh(boxes(l), new THREE.MeshPhysicalMaterial({ vertexColors: true, roughness: 0.2, clearcoat: 1 })); m.castShadow = m.receiveShadow = true; const gm = new THREE.Mesh(boxes(cap), mat('gold')); gm.castShadow = true; g.add(m, gm); const lp = new THREE.PointLight('#ffe2b4', 320, 0, 2); lp.position.set(-3.5, 4.5, 5.5); g.add(lp); ground(new THREE.MeshPhysicalMaterial({ map: marbleTex(P), roughness: 0.2, clearcoat: 1 })); break; }
  }
  if (L.name !== 'blueprint' && L.name !== 'nature') { const p = disc(1.35, 0, 0.12, L.name === 'luxury' ? mat('gold') : std({ color: L.dark ? '#1b2030' : '#ffffff', roughness: 0.6 })); g.add(p); }
  return { group: g, update: tick };
}

// ---------------------------------------------------------------- sciame di sfere attorno al soggetto (orbs)
export function swarm(L, mat, rand) {
  const N = L.name === 'documentary' || L.name === 'blueprint' ? 60 : 90, P = L.P, big = L.name === 'pastel' ? 1.35 : 1, items = [];
  const col = { neon: ['#c8d2ff'], cinematic: ['#e9e2d6', '#c9a27a'], documentary: ['#ffffff', '#ffffff', P.a, P.b], pastel: [P.a, P.b, '#ffffff', '#ffe08a'], synthwave: ['#ffffff'], nature: ['#8fae48', '#e9c46a', '#7a9a3e', '#d98a4a'], luxury: ['#ffc75a', '#f7f0e2', '#101012'], blueprint: ['#ffffff'] }[L.name];
  const kinds = { neon: 'metal', synthwave: 'metal', cinematic: 'metal', luxury: 'plastic' }, groups = new THREE.Group(), by = col.map(() => []);
  for (let i = 0; i < N; i++) { const u = i / N, it = { u, a: u * TAU * 6.18 + rand() * 0.4, r: 1.75 + rand() * 1.5, y: 0.35 + rand() * 2.5, s: (0.075 + Math.pow(rand(), 2.5) * 0.21) * big, w: 0.25 + rand() * 0.35, p: rand() * 6.28 }; const k = i % col.length; it.k = k; it.i = by[k].length; by[k].push(it); items.push(it); }
  const leaf = L.name === 'nature', geo = leaf ? new THREE.IcosahedronGeometry(1, 0) : L.name === 'blueprint' ? new THREE.IcosahedronGeometry(1, 1) : new THREE.SphereGeometry(1, 32, 24); if (leaf) geo.scale(1.3, 0.22, 0.7);
  const meshes = by.map((l, k) => { const m = new THREE.InstancedMesh(geo, mat(kinds[L.name] || 'plastic', col[k]), l.length); m.castShadow = true; m.frustumCulled = false; groups.add(m); return m; });
  const lines = L.name === 'blueprint' ? by.map((l) => { const e = new THREE.EdgesGeometry(geo, 1); return l.map(() => { const q = fatLines(e.attributes.position.array, P.line, 0.9, 1, 0.8); groups.add(q); return q; }); }) : null;
  const o = new THREE.Object3D();
  return { group: groups, update(lt, s, en) { const { low } = audio(s.start + lt); for (const it of items) { const a = it.a + lt * it.w * en, q = Math.max(1e-4, seg(lt, s.index === 0 ? -1 : it.u * 0.5, 0.6, ease.outBack)); o.position.set(Math.cos(a) * it.r, it.y + Math.sin(lt * 0.9 + it.p) * 0.14, Math.sin(a) * it.r); o.scale.setScalar(it.s * q * (1 + low * 0.25) * (1 - 0.8 * smoothstep(0.2, 1.2, o.position.z) * smoothstep(1.9, 0.9, Math.abs(o.position.x)))); /* davanti al soggetto si rimpiccioliscono */ o.rotation.set(lt * it.w * 2 + it.p, lt * it.w + it.p, it.p); o.updateMatrix(); meshes[it.k].setMatrixAt(it.i, o.matrix); if (lines) { const l = lines[it.k][it.i]; l.position.copy(o.position); l.scale.copy(o.scale); l.rotation.copy(o.rotation); } } meshes.forEach((m) => { m.instanceMatrix.needsUpdate = true; }); } };
}
