// Storie e duelli: arena, combattimento, camera, colpi, barre. Tutto e' funzione pura di t: si puo' saltare a qualunque istante.
// Spec (campo `duel` di uno shot, lo prepara Agents/Storie.swift):
//   { mode: 'vs'|'azione'|'vittoria'|'dialogo'|'solo'|'corsa'|'volo', a, b, na?, nb?, arena, hpA, hpB, vince?: 'a'|'b'|'pari',
//     beats: [{ chi: 'a'|'b', mossa, esito, danno, forte }] }   l'istante di ogni colpo lo calcola `times` dalla durata dello shot
import { THREE, clamp01, clamp, lerp, ease, seg, rng, smoothstep } from './stage.js';
import { buildFighter, FIGHTERS, MOVES3D, REACT, STILL, sample, mix, alive, run, fly } from './fighters.js';

const TAU = Math.PI * 2, C = (x) => new THREE.Color(x), V = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z);
export const ARENAS = ['tempio', 'canyon', 'tetto', 'foresta'], MODES = ['vs', 'azione', 'vittoria', 'dialogo', 'solo', 'corsa', 'volo'], OUTCOMES = Object.keys(REACT);
const num = (x, d, a, b) => (typeof x === 'number' && isFinite(x) ? clamp(x, a, b) : d);

/** Istanti dei colpi: stessa formula di DuelScene.tempi (Models/Duello.swift) e tempiColpi (training/pc/studio/audio.js), cosi' suoni e immagini coincidono. */
export function times(beats, D) {
  const p = beats.map((b) => (b.mossa === 'energia' || b.mossa === 'picchiata' ? 0.95 : 0.6)), q = beats.map((b) => (b.forte || b.esito === 'ko' ? 1.35 : 0.5)), S = p.reduce((a, x, i) => a + x + q[i], 0), k = Math.min(1, D / S), air = Math.max(0, D - S) / (beats.length + 1);
  let t = 0; return beats.map((_, i) => { t += air + p[i] * k; const r = t; t += q[i] * k; return r; });
}

/** Accetta solo valori conosciuti: un campo sbagliato diventa quello di serie, mai un errore. */
export function cleanDuel(q, duration) {
  if (!q || typeof q !== 'object' || !MODES.includes(q.mode)) return null;
  const ids = Object.keys(FIGHTERS), a = FIGHTERS[q.a] ? q.a : ids[0], b = FIGHTERS[q.b] && q.b !== a ? q.b : ids.find((x) => x !== a);
  const beats = (Array.isArray(q.beats) ? q.beats : []).filter((x) => x && MOVES3D[x.mossa]).slice(0, 8)
    .map((x) => ({ chi: x.chi === 'b' ? 'b' : 'a', mossa: x.mossa, esito: REACT[x.esito] ? x.esito : 'colpo', danno: num(x.danno, 0, 0, 1), forte: Boolean(x.forte) || x.esito === 'ko' }));
  times(beats, duration).forEach((t, i) => { beats[i].t = t; });
  return { mode: q.mode, a, b, na: String(q.na || FIGHTERS[a].name).slice(0, 16), nb: String(q.nb || FIGHTERS[b].name).slice(0, 16), arena: ARENAS.includes(q.arena) ? q.arena : ARENAS[0], hpA: num(q.hpA, 1, 0, 1), hpB: num(q.hpB, 1, 0, 1), vince: ['a', 'b', 'pari'].includes(q.vince) ? q.vince : 'pari', beats };
}

// ---------------------------------------------------------------- arene
function arenaSet(kind, L, rand) {
  const group = new THREE.Group(), P = L.P, std = (color, o = {}) => new THREE.MeshStandardMaterial({ color, roughness: 0.9, ...o }), tint = (hex, k = 0.22) => C(hex).lerp(C(P.bg), k);
  const many = (geo, mat, list, shadow = true) => { const m = new THREE.InstancedMesh(geo, mat, list.length), o = new THREE.Object3D(); list.forEach((q, i) => { o.position.set(q.x, q.y || 0, q.z); o.rotation.set(q.rx || 0, q.ry || 0, q.rz || 0); o.scale.set(q.sx || 1, q.sy || 1, q.sz || q.sx || 1); o.updateMatrix(); m.setMatrixAt(i, o.matrix); if (q.c) m.setColorAt(i, C(q.c)); }); m.castShadow = m.receiveShadow = shadow; m.frustumCulled = false; group.add(m); return m; };
  const floor = (color, r = 70, y = 0) => { const m = new THREE.Mesh(new THREE.CircleGeometry(r, 72), std(color)); m.rotation.x = -Math.PI / 2; m.position.y = y; m.receiveShadow = true; group.add(m); return m; };
  const ring = (r, w, color, y = 0.01) => { const m = new THREE.Mesh(new THREE.RingGeometry(r - w, r, 96), std(color)); m.rotation.x = -Math.PI / 2; m.position.y = y; m.receiveShadow = true; group.add(m); };
  /** Punti sparsi dietro e ai lati: mai davanti alla camera (z > 2) e mai dentro il cerchio di gioco. */
  const around = (n, r0, r1, fn) => Array.from({ length: n }, (_, i) => { const a = Math.PI + (((i + rand() * 0.8) / n) - 0.5) * 4.0 - Math.PI / 2 + Math.PI / 2, r = lerp(r0, r1, rand()); return fn(Math.sin(a) * r, Math.cos(a) * r, i); });
  switch (kind) {
    case 'canyon': {
      floor(tint('#c08457')); const g = new THREE.IcosahedronGeometry(1, 2), p = g.attributes.position; for (let i = 0; i < p.count; i++) { const v = V().fromBufferAttribute(p, i), k = 1 + 0.16 * Math.sin(v.x * 5 + v.y * 3) * Math.cos(v.z * 4 - v.y * 6); p.setXYZ(i, v.x * k, v.y * k, v.z * k); } const flat = g.toNonIndexed(); flat.computeVertexNormals();
      many(flat, std('#ffffff'), around(16, 13, 30, (x, z) => ({ x, z, y: 1, sx: 1.6 + rand() * 2.2, sy: 4 + rand() * 7, ry: rand() * TAU, c: ['#b5653c', '#9c5232', '#c67b4e'][Math.floor(rand() * 3)] })));
      many(flat, std('#ffffff'), around(26, 6.6, 11, (x, z) => ({ x, z, y: 0.05, sx: 0.2 + rand() * 0.45, sy: 0.15 + rand() * 0.35, ry: rand() * TAU, c: '#8a5236' }))); ring(5.2, 0.12, tint('#8f5636')); break; }
    case 'tetto': {
      floor(tint('#4a4f5c', 0.1), 7.5); ring(7.5, 0.25, '#c9a53e', 0.012); ring(4.2, 0.08, '#d8d8d8', 0.012);
      const wall = new THREE.Mesh(new THREE.TorusGeometry(7.6, 0.16, 8, 96), std(tint('#2e323c', 0.1))); wall.rotation.x = Math.PI / 2; wall.position.y = 0.12; wall.castShadow = true; group.add(wall);
      const slab = new THREE.Mesh(new THREE.CylinderGeometry(7.6, 7.6, 14, 64), std('#2b2e37')); slab.position.y = -7.02; group.add(slab);
      const towers = around(38, 15, 44, (x, z) => ({ x, z, w: 2.4 + rand() * 2.6, top: -3 + rand() * 11 })), unit = new THREE.BoxGeometry(1, 1, 1);
      many(unit, std('#ffffff', { roughness: 0.6 }), towers.map((q) => ({ x: q.x, z: q.z, y: (q.top - 26) / 2, sx: q.w, sy: q.top + 26, sz: q.w, c: tint(['#343a4d', '#3f4358', '#2b3142'][Math.floor(rand() * 3)], 0.15) })), false);
      const lit = []; for (const q of towers) for (let y = q.top - 0.7; y > -8 && lit.length < 1500; y -= 0.8) for (let k = -1; k <= 1; k++) if (rand() < 0.5) { const face = q.z < -8 ? 0 : Math.sign(-q.x); lit.push(face ? { x: q.x + face * (q.w / 2 + 0.02), z: q.z + k * q.w * 0.28, y, sx: 0.02, sy: 0.32, sz: q.w * 0.16 } : { x: q.x + k * q.w * 0.28, z: q.z + q.w / 2 + 0.02, y, sx: q.w * 0.16, sy: 0.32, sz: 0.02 }); }
      many(unit, new THREE.MeshBasicMaterial({ color: C('#ffcf87').multiplyScalar(1.05) }), lit, false); break; }
    case 'foresta': {
      floor(tint('#5b7a3c')); ring(5.4, 0.9, tint('#8b7750'), 0.008);
      const t = around(34, 8.5, 26, (x, z) => ({ x, z, h: 5 + rand() * 5, w: 0.28 + rand() * 0.3 })); many(new THREE.CylinderGeometry(0.75, 1.15, 1, 9), std('#ffffff'), t.map((q) => ({ x: q.x, z: q.z, y: q.h / 2 - 0.1, sx: q.w, sy: q.h, c: ['#5c452f', '#6d5236', '#4c3927'][Math.floor(rand() * 3)] })));
      const crowns = []; for (const q of t) for (let i = 0; i < 3; i++) crowns.push({ x: q.x + (rand() - 0.5) * 1.6, z: q.z + (rand() - 0.5) * 1.6, y: q.h - 0.4 + i * 0.75, sx: 1.7 - i * 0.35 + rand() * 0.5, sy: 1.0 + rand() * 0.4, ry: rand() * 3, c: ['#3e7a3a', '#4f8f3f', '#2f6236'][i] }); many(new THREE.IcosahedronGeometry(1, 1), std('#ffffff', { flatShading: true }), crowns);
      many(new THREE.ConeGeometry(0.05, 0.34, 4), std('#ffffff'), around(240, 5.6, 14, (x, z) => ({ x, z, y: 0.12, sx: 1, sy: 0.6 + rand(), rz: (rand() - 0.5) * 0.7, c: '#6f9a42' })), false); break; }
    default: {
      floor(tint('#8d8778')); ring(6.2, 0.35, tint('#5d584d')); ring(4.4, 0.1, tint('#b9b19c')); ring(1.1, 0.08, tint('#b9b19c'));
      many(new THREE.BoxGeometry(1, 1, 1), std('#ffffff'), Array.from({ length: 24 }, (_, i) => { const a = (i / 24) * TAU; return { x: Math.sin(a) * 5.3, z: Math.cos(a) * 5.3, y: 0.004, sx: 0.04, sy: 0.02, sz: 1.5, ry: a, c: '#6e685b' }; }), false);
      const n = 13, col = Array.from({ length: n }, (_, i) => { const a = Math.PI + (i / (n - 1) - 0.5) * 3.9; return { x: Math.sin(a) * 9, z: Math.cos(a) * 9, h: i % 5 === 3 ? 2.2 : 5.4, a }; });
      const shaft = new THREE.CylinderGeometry(0.42, 0.5, 1, 20), stone = () => std('#ffffff', { roughness: 0.82 }); many(shaft, stone(), col.map((q) => ({ x: q.x, z: q.z, y: q.h / 2, sx: 1, sy: q.h, c: '#c9bfa8' })));
      many(new THREE.BoxGeometry(1.25, 0.3, 1.25), stone(), col.flatMap((q) => [{ x: q.x, z: q.z, y: 0.15, ry: q.a, c: '#a89f8a' }, { x: q.x, z: q.z, y: q.h + 0.1, ry: q.a, c: '#a89f8a', rz: q.h < 3 ? 0.2 : 0 }]));
      many(new THREE.BoxGeometry(4.75, 0.55, 1.1), stone(), col.slice(0, -1).map((q, i) => ({ q, r: col[i + 1] })).filter(({ q, r }) => q.h > 3 && r.h > 3).map(({ q, r }) => ({ x: (q.x + r.x) / 2, z: (q.z + r.z) / 2, y: 5.8, ry: (q.a + r.a) / 2, c: '#b9ae96' })));
      many(new THREE.CylinderGeometry(0.34, 0.18, 0.7, 12), stone(), [-1, 1].map((s) => ({ x: s * 5.6, z: -4.4, y: 0.35, c: '#4d4840' }))); many(new THREE.ConeGeometry(0.2, 0.75, 10), new THREE.MeshBasicMaterial({ color: C('#ff9d45').multiplyScalar(1.7) }), [-1, 1].map((s) => ({ x: s * 5.6, z: -4.4, y: 1.02 })), false); }
  }
  return group;
}

// ---------------------------------------------------------------- colpi a distanza: ogni elemento ha la sua forma
function projectile(F) {
  const g = new THREE.Group(), glow = (k = 1.7, o = 1) => new THREE.MeshBasicMaterial({ color: C(F.g).multiplyScalar(k), transparent: o < 1, opacity: o, depthWrite: o >= 1, fog: false, side: THREE.DoubleSide }), solid = (c) => new THREE.MeshStandardMaterial({ color: c, roughness: 0.6 }), add = (geo, m, x = 0, y = 0, z = 0) => { const o = new THREE.Mesh(geo, m); o.position.set(x, y, z); g.add(o); return o; };
  const parts = []; switch (F.el) {
    case 'vento': for (let i = 0; i < 3; i++) parts.push(add(new THREE.TorusGeometry(0.34 - i * 0.05, 0.035, 8, 30, Math.PI * 1.1), glow(1.5), 0, 0, -i * 0.22)); break;
    case 'pietra': add(new THREE.DodecahedronGeometry(0.3), solid(F.c)); parts.push(add(new THREE.OctahedronGeometry(0.2), glow(), 0, 0, 0.2)); for (let i = 0; i < 4; i++) add(new THREE.DodecahedronGeometry(0.1), solid(F.e), Math.sin(i * 1.6) * 0.33, Math.cos(i * 1.6) * 0.33, -0.25); break;
    case 'ingranaggi': for (let i = 0; i < 2; i++) { const w = new THREE.Group(); w.add(new THREE.Mesh(new THREE.TorusGeometry(0.24, 0.06, 8, 28), solid(i ? F.e : F.c))); for (let k = 0; k < 10; k++) { const t = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.1, 0.09), solid(i ? F.e : F.c)); t.position.set(Math.cos((k / 10) * TAU) * 0.33, Math.sin((k / 10) * TAU) * 0.33, 0); w.add(t); } w.add(new THREE.Mesh(new THREE.CircleGeometry(0.11, 20), glow())); w.position.set(i ? 0.12 : -0.1, i ? 0.3 : -0.12, i * -0.3); g.add(w); parts.push(w); } break;
    case 'foglie': for (let i = 0; i < 12; i++) { const o = add(new THREE.SphereGeometry(0.1, 10, 6), i % 3 ? solid(F.e) : glow(1.2), Math.sin(i * 2.4) * 0.27, Math.cos(i * 2.4) * 0.27, 0.35 - i * 0.075); o.scale.set(0.5, 1.4, 0.18); o.rotation.set(i, i * 2, 0); } parts.push(g.children[0]); break;
    case 'acqua': add(new THREE.SphereGeometry(0.27, 24, 16), new THREE.MeshStandardMaterial({ color: F.c, roughness: 0.08, transparent: true, opacity: 0.85 })); for (let i = 0; i < 2; i++) { const o = add(new THREE.TorusGeometry(0.36, 0.045, 8, 34, 4.4), glow(1.2)); o.rotation.x = i * 1.2; parts.push(o); } break;
    case 'ombra': add(new THREE.SphereGeometry(0.24, 24, 16), new THREE.MeshBasicMaterial({ color: '#0d0718', fog: false })); for (let i = 0; i < 2; i++) { const o = add(new THREE.TorusGeometry(0.34 + i * 0.08, 0.022, 8, 40), glow(1.7)); o.rotation.x = 1 + i; parts.push(o); } break;
    case 'fuoco': add(new THREE.SphereGeometry(0.22, 20, 14), glow(1.9)); for (let i = 0; i < 5; i++) { const o = add(new THREE.ConeGeometry(0.13, 0.75, 10), glow(1.1, 0.8), Math.sin(i * 1.26) * 0.12, Math.cos(i * 1.26) * 0.12, -0.35); o.rotation.x = -Math.PI / 2; parts.push(o); } break;
    default: { const o = add(new THREE.CylinderGeometry(1, 1, 1, 24, 1, true), glow(1.2, 0.55)), i = add(new THREE.CylinderGeometry(0.5, 0.5, 1, 16, 1, true), glow(2.2)); g.userData.beam = [o, i]; }
  }
  g.visible = false; return { g, beam: g.userData.beam, spin: (t) => parts.forEach((o, i) => { o.rotation.z = t * (9 + i * 2) * (i % 2 ? -1 : 1); }) };
}

/** Lampo, anello, scintille e polvere di un colpo. `d` = secondi (rallentati) dopo il colpo. */
function impact(color, big, rand) {
  const g = new THREE.Group(), basic = (k, add = true) => new THREE.MeshBasicMaterial({ color: C(color).multiplyScalar(k), transparent: true, depthWrite: false, fog: false, side: THREE.DoubleSide, blending: add ? THREE.AdditiveBlending : THREE.NormalBlending });
  const star = new THREE.Shape(), n = 9; for (let i = 0; i <= n * 2; i++) { const a = (i / (n * 2)) * TAU, r = i % 2 ? 0.16 : 0.34 + 0.22 * rand(); star[i ? 'lineTo' : 'moveTo'](Math.cos(a) * r, Math.sin(a) * r); }
  const s = new THREE.Mesh(new THREE.ShapeGeometry(star), basic(1.8, false)), core = new THREE.Mesh(new THREE.CircleGeometry(0.17, 24), new THREE.MeshBasicMaterial({ color: '#ffffff', transparent: true, depthWrite: false, fog: false })), ring = new THREE.Mesh(new THREE.RingGeometry(0.93, 1, 56), basic(1.3)), dust = new THREE.Mesh(new THREE.RingGeometry(0.5, 1, 56), new THREE.MeshBasicMaterial({ color: '#d9cdb8', transparent: true, depthWrite: false })); dust.rotation.x = -Math.PI / 2;
  const N = big ? 34 : 18, sp = new THREE.InstancedMesh(new THREE.BoxGeometry(0.035, 0.035, 0.24), basic(1.7, false), N), dir = Array.from({ length: N }, () => { const a = rand() * TAU, z = rand() * 1.6 - 0.8, q = Math.sqrt(1 - z * z); return V(Math.cos(a) * q, Math.sin(a) * q * 0.9 + 0.25, z).multiplyScalar(2.2 + rand() * (big ? 4.6 : 2.8)); }), o = new THREE.Object3D(); sp.frustumCulled = false;
  core.position.z = 0.01; g.add(s, core, ring, sp, dust); g.visible = false; const K = big ? 1.7 : 1;
  return { g, update(d, at, camera) {
    g.visible = d >= 0 && d < 0.8; if (!g.visible) return; g.position.copy(at); for (const m of [s, core, ring]) m.quaternion.copy(camera.quaternion);
    const f = clamp01(d / 0.16); s.scale.setScalar(K * (0.7 + 0.9 * f)); core.scale.setScalar(K * (1 + f)); s.material.opacity = core.material.opacity = 1 - f * f; s.visible = core.visible = f < 1;
    const r = clamp01(d / 0.42); ring.scale.setScalar((big ? 1.25 : 0.95) * (0.15 + 0.95 * ease.outCubic(r))); ring.material.opacity = 0.7 * (1 - r);
    dir.forEach((v, i) => { const k = (1 - Math.exp(-d * 4)) / 4; o.position.copy(v).multiplyScalar(k); o.position.y -= 3.2 * d * d; o.lookAt(o.position.x + v.x, o.position.y + v.y - 6.4 * d, o.position.z + v.z); o.scale.setScalar(Math.max(0, 1 - d / 0.62)); o.updateMatrix(); sp.setMatrixAt(i, o.matrix); }); sp.instanceMatrix.needsUpdate = true;
    dust.position.y = 0.03 - at.y; dust.scale.setScalar(K * (0.4 + 1.6 * ease.outCubic(clamp01(d / 0.7)))); dust.material.opacity = (big ? 0.3 : 0.16) * (1 - clamp01(d / 0.7));
  } };
}
const aura = (color) => { const m = new THREE.Mesh(new THREE.CylinderGeometry(0.5, 0.72, 2.3, 28, 1, true), new THREE.ShaderMaterial({ uniforms: { c: { value: C(color) }, t: { value: 0 }, k: { value: 0 } }, transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.AdditiveBlending, vertexShader: 'varying vec2 u; void main(){ u = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.); }',
  fragmentShader: 'uniform vec3 c; uniform float t, k; varying vec2 u; void main(){ float a = u.x * 6.2832, w = .5 + .5 * sin(a * 7. + sin(u.y * 9. - t * 9.) * 1.3), f = smoothstep(1., .1, u.y + .25 * w) * smoothstep(0., .06, u.y); gl_FragColor = vec4(c * (f * (.08 + .62 * w * w * w)) * k, 1.); }' })); m.position.y = 1.15; return m; };

// ---------------------------------------------------------------- lo shot
/** env: { L, camera, landscape, lightAt, lens, frameShift, host, esc } */
export function duelShot(group, s, rand, env) {
  const q = s.duel, { L, camera, landscape } = env, D = s.duration, two = !['solo', 'corsa', 'volo'].includes(q.mode); group.add(arenaSet(q.arena, L, rand));
  const A = buildFighter(q.a), B = two ? buildFighter(q.b) : null, who = { a: A, b: B }, sgn = { a: 1, b: -1 }, SEP = landscape ? 1.5 : 1.12; group.add(A.root); if (B) group.add(B.root); for (const f of B ? [A, B] : [A]) f.head.name = 'testa';
  s.eroe = B && q.mode === 'vittoria' && q.vince === 'b' ? B.root : A.root;   // il soggetto della copertina
  if (q.mode === 'vs') s.istante = 0.2;   // il momento in cui la camera guarda proprio lui
  const auras = {}; for (const k of two ? ['a', 'b'] : ['a']) { auras[k] = aura(who[k].F.g); who[k].root.add(auras[k]); }
  const fx = q.beats.map((b) => { const F = who[b.chi].F, r = rng(Math.round(b.t * 100) + 5), im = impact(F.g, b.forte, r); group.add(im.g); let pr = null; if (MOVES3D[b.mossa].ranged) { pr = projectile(F); group.add(pr.g); } return { b, im, pr }; });
  // il preparativo non pesta il colpo prima: se c'e' poco tempo si accorcia
  q.beats.forEach((b, i) => { const keys = MOVES3D[b.mossa].keys, W = -keys[0][0], free = b.t - (i ? q.beats[i - 1].t + (q.beats[i - 1].forte ? 1.35 : 0.5) : -0.2); b.k = Math.max(1, W / Math.max(0.35, free)); b.W = W / b.k; });
  /** Tempo dell'azione dopo il colpo: un attimo di fermo, poi (colpi forti) rallentatore. */
  const act = (b, d) => (d < 0 ? d * b.k : b.forte ? (d < 0.09 ? 0 : d < 0.95 ? (d - 0.09) * 0.42 : 0.361 + (d - 0.95)) : Math.max(0, d - 0.05));
  const reachX = (b) => (2 * SEP - MOVES3D[b.mossa].reach * who[b.chi].F.h) * sgn[b.chi];
  /** Posizione in campo (x, y, z) di un campione all'istante lt. */
  const place = (k, lt, out) => {
    let x = -SEP * sgn[k], y = 0, z = 0;
    for (const b of q.beats) {
      const d = act(b, lt - b.t), m = MOVES3D[b.mossa]; if (lt < b.t - b.W) break;
      if (b.chi === k) { if (!m.ranged) { x += reachX(b) * (d < 0 ? ease.inCubic(clamp01((d + 0.45) / 0.45)) : 1 - ease.inOutSine(clamp01((d - 0.22) / 0.42))); if (m.fly) y += m.fly * (d < -0.45 ? ease.outCubic(clamp01((d + 1) / 0.5)) : d < 0.08 ? 1 - ease.inCubic(clamp01((d + 0.45) / 0.5)) * 0.8 : 0.2 * (1 - clamp01((d - 0.08) / 0.12))); } }
      else { const r = REACT[b.esito]; if (r.side) z += r.side * ease.inOutSine(clamp01((d + 0.3) / 0.25)) * (1 - ease.inOutSine(clamp01((d - 0.2) / 0.35))); if (d >= 0) { const back = ease.outCubic(clamp01(d / (r.up ? 0.7 : 0.22))); x -= sgn[k] * r.back * back * (b.esito === 'ko' ? 1 : 1 - ease.inOutSine(clamp01((d - 0.25) / 0.3))); if (r.up) y += r.up * Math.sin(clamp01(d / 0.62) * Math.PI); } }
    }
    return out.set(x, y, z);
  };
  const posed = (k, lt) => {
    for (let i = q.beats.length - 1; i >= 0; i--) { const b = q.beats[i]; if (lt < b.t - b.W) continue; const d = act(b, lt - b.t);
      if (b.chi === k) return sample(MOVES3D[b.mossa].keys, d); const r = REACT[b.esito]; if (d >= r.keys[0][0] || i === 0) return sample(r.keys, d);
      return sample(REACT[q.beats[i - 1].esito].keys, 9); }
    return STILL.guardia;
  };
  const hpAt = (k, lt) => { let h = k === 'a' ? q.hpA : q.hpB; for (const b of q.beats) if (b.chi !== k) h -= b.danno * seg(lt, b.t, 0.35, ease.outCubic); return clamp01(h); };
  const hud = two && q.mode !== 'dialogo' ? makeHud(env, q, A, B) : null, vs = q.mode === 'vs' ? tag(env.host, 'vs', 'VS') : null;
  const p1 = V(), p2 = V(), v = V(), at = V(), dirCam = rand() < 0.5 ? -1 : 1, yaw0 = (landscape ? 0.2 : 0.48) * dirCam, W0 = q.vince === 'b' ? 'b' : 'a';
  s.sees = () => { const f = who[q.mode === 'vittoria' ? W0 : 'a'] || A; return (f.height * 0.5) / (camera.position.distanceTo(f.core(v)) * Math.tan((camera.fov * Math.PI) / 360)); };
  const TAN = () => Math.tan((camera.fov * Math.PI) / 360), aspect = innerWidth / innerHeight, fit = (w, h) => Math.max(w / 2 / (TAN() * aspect * 0.86), h / 2 / (TAN() * (landscape ? 0.62 : 0.42)));
  const face = (f, k, open) => { f.root.rotation.y = sgn[k] * (Math.PI / 2 - open); };
  const shot = (x, y, z, r, yaw, lift, sx = 0, sy = landscape ? 0.05 : 0.06) => { camera.position.set(x + Math.sin(yaw) * r, Math.max(0.3, y + lift), z + Math.cos(yaw) * r); camera.lookAt(x, y, z); env.frameShift(sx, clear(x, y, z, sy)); env.lens(0.35, camera.position.distanceTo(tgt.set(x, y, z))); env.lightAt(x, 0.6, z); };
  /** In verticale il titolo sta sopra: se una testa ci finisce sotto, la camera si allontana un po' e l'immagine scende quanto basta. Vale anche per chi salta. */
  const tgt = V(), top = V(), highest = () => { camera.updateMatrixWorld(); camera.updateProjectionMatrix(); let m = 1; for (const f of B ? [A, B] : [A]) { f.root.updateMatrixWorld(true); f.head.getWorldPosition(top); top.y += 0.42 * f.F.h; m = Math.min(m, 0.5 - top.project(camera).y / 2); } return m; };
  const clear = (x, y, z, sy) => {
    const T = landscape ? 0 : env.underTitle(); if (!T) return sy; camera.clearViewOffset();
    const lim = T + 0.012 + sy, h = highest(); if (h >= lim) return sy;   // h e lim: altezze senza lo spostamento dell'immagine
    const c = 0.5, far = clamp((c - h) / Math.max(0.05, c - lim), 1, 1.3); camera.position.sub(tgt.set(x, y, z)).multiplyScalar(far).add(tgt); camera.position.y = Math.max(0.3, camera.position.y); camera.lookAt(x, y, z);
    return sy - Math.min(0.2, Math.max(0, lim - highest()));
  };

  return (lt) => {
    const t = s.start + lt, k = clamp01(lt / D);
    switch (q.mode) {
      case 'azione': {
        place('a', lt, A.root.position); place('b', lt, B.root.position); let big = 0, shakeK = 0, down = 0, fell = 'b';
        for (const { b } of fx) { const d = lt - b.t; if (b.esito === 'ko') { down = ease.inOutSine(clamp01((d - 0.12) / 0.75)); fell = b.chi === 'a' ? 'b' : 'a'; } if (b.forte) big = Math.max(big, smoothstep(-0.12, 0.12, d) * (1 - smoothstep(1.0, 1.5, d))); if (d >= 0 && d < 0.5) shakeK = Math.max(shakeK, (b.esito === 'schiva' ? 0 : b.forte ? 1 : b.esito === 'parata' ? 0.35 : 0.5) * Math.exp(-d * 9)); }
        for (const c of ['a', 'b']) { const f = who[c], b = q.beats.findLast((x) => lt >= x.t - x.W && lt < x.t + 0.7), busy = b ? 1 : 0, still = q.beats.some((x) => x.esito === 'ko' && x.chi !== c && lt >= x.t); face(f, c, busy ? 0.12 : 0.3); f.set(alive(posed(c, lt), t + (c === 'b' ? 0.8 : 0), still ? 0.15 : busy ? 0.3 : 1), t, busy ? 2.5 : 0.4);
          let fl = 0; for (const x of q.beats) if (x.chi !== c && x.esito !== 'schiva') { const d = lt - x.t; if (d >= 0 && d < 0.14) fl = (1 - d / 0.14) * (x.esito === 'parata' ? 0.15 : 0.45); } f.flash(fl, fl ? '#ffffff' : '#000000');
          let au = 0; for (const x of q.beats) if (x.chi === c && (MOVES3D[x.mossa].ranged || x.forte)) { const d = lt - x.t; au = Math.max(au, smoothstep(-x.W, -x.W * 0.4, d) * (1 - smoothstep(0, 0.3, d))); } auras[c].material.uniforms.k.value = au * 1.6; auras[c].material.uniforms.t.value = t; auras[c].visible = au > 0.01; }
        // centro e distanza mediati su mezzo secondo: la camera segue l'azione senza scatti
        let cx = 0, gap = 0, cy = 0; for (let i = -3; i <= 3; i++) { const tt = clamp(lt + i * 0.09, 0, D); place('a', tt, p1); place('b', tt, p2); cx += (p1.x + p2.x) / 14; gap += Math.abs(p1.x - p2.x) / 7; cy += Math.max(p1.y, p2.y) / 7; }
        const yaw = lerp(yaw0 * lerp(1.15, 0.75, k) + dirCam * 0.38 * big, sgn[fell] * (landscape ? 0.45 : 0.95), down); cx -= sgn[fell] * 0.55 * down; gap += 1.1 * down; const w = gap * Math.cos(yaw) + (landscape ? 1.6 : 1.55), r = Math.max(landscape ? 4.4 : 4.6, fit(w, 2.3 + cy)) * (1 - 0.14 * big) * (s.index === 0 ? 1 + 0.08 * (1 - seg(lt, 0, 0.6, ease.outCubic)) : 1), cyy = lerp(1.0 + cy * 0.45, 0.95 + cy * 0.4, big);
        shot(cx, cyy, 0, r, yaw, lerp(0.55, -0.35, big)); if (shakeK > 0.01) { const f = lt * 31; camera.position.x += Math.sin(f * 2.1) * 0.07 * shakeK; camera.position.y += Math.sin(f * 2.9 + 1) * 0.07 * shakeK; camera.rotateZ(Math.sin(f * 1.7) * 0.018 * shakeK); }
        for (const { b, im, pr } of fx) {
          const d = lt - b.t, atk = who[b.chi], def = who[b.chi === 'a' ? 'b' : 'a'], o = sgn[b.chi]; if (d < -1.2 || d > 2) { im.g.visible = false; if (pr) pr.g.visible = false; continue; }
          place(b.chi === 'a' ? 'b' : 'a', b.t, p1); const miss = b.esito === 'schiva'; at.set(p1.x - o * 0.26, (b.mossa === 'montante' ? 1.55 : b.mossa === 'giravolta' || b.mossa === 'calcio' ? 1.25 : 1.32) * def.F.h, miss ? 0 : 0.1); im.update(miss ? -1 : act(b, d), at, camera); if (b.esito === 'parata' && im.g.visible) im.g.scale.setScalar(0.65);
          if (!pr) continue; const ad = d; atk.hand('L', v); atk.hand('R', p2); v.add(p2).multiplyScalar(0.5); const g = pr.g; g.rotation.set(0, (o * Math.PI) / 2, 0); pr.spin(t);
          if (pr.beam) { const on = ad > -0.16 && ad < (b.forte ? 0.75 : 0.34); g.visible = ad > -b.W * 0.75 && ad < (b.forte ? 0.75 : 0.34); if (!g.visible) continue; const x0 = v.x + o * 0.12, x1 = on ? lerp(x0, miss ? at.x + o * 6 : at.x, clamp01((ad + 0.16) / 0.14)) : x0 + o * 0.12, len = Math.max(0.12, Math.abs(x1 - x0)), rr = on ? 0.13 * (1 + 0.15 * Math.sin(t * 60)) * (1 - 0.6 * clamp01((ad - 0.1) / 0.6)) : 0.06 + 0.09 * clamp01((ad + b.W) / b.W); g.position.set((x0 + x1) / 2, v.y, v.z); pr.beam.forEach((m) => { m.rotation.x = Math.PI / 2; m.scale.set(rr, len, rr); }); }
          else { const flyK = clamp01((ad + 0.2) / 0.2), end = miss ? 0.35 : 0; g.visible = ad > -b.W * 0.7 && ad < end; if (!g.visible) continue; const grow = lerp(0.2, 1, clamp01((ad + b.W * 0.7) / (b.W * 0.5))); g.scale.setScalar(grow * (b.forte ? 1.35 : 1)); if (ad < -0.2) g.position.copy(v); else if (ad < 0) g.position.lerpVectors(v, at, flyK); else g.position.set(at.x + o * ad * 14, at.y, at.z); }
        }
        break; }
      case 'vs': {
        for (const c of ['a', 'b']) { const f = who[c], on = c === 'a' ? seg(lt, 0.1, 0.5) : seg(lt, D * 0.36, 0.5); f.root.position.set(-SEP * 0.95 * sgn[c], 0, 0); face(f, c, 0.62); f.set(alive(mix(STILL.guardia, STILL.carica, on * (0.6 + 0.4 * Math.sin(t * 2))), t + (c === 'b' ? 1 : 0)), t, 1.2 * on); auras[c].material.uniforms.k.value = 0.9 * on; auras[c].material.uniforms.t.value = t; f.flash(0, '#000000'); }
        // primo piano di uno, poi dell'altro, poi tutti e due: il gancio e' gia' nel primo fotogramma
        const e1 = seg(lt, D * 0.3, 0.45, ease.inOutCubic), e2 = seg(lt, D * 0.6, 0.55, ease.inOutCubic), x = lerp(lerp(-SEP, SEP, e1), 0, e2), wide = fit(2 * SEP + 1.5, 2.5), low = !landscape && s.title ? 1 : 0, r = lerp(landscape ? 3.1 : 3.4 + 0.75 * low, wide, e2) + 0.25 * (1 - k); shot(x, lerp(1.3 + 0.24 * low, 1.05, e2), 0, r, lerp(lerp(0.35, -0.35, e1), 0.12, e2), lerp(-0.45, 0.2, e2), landscape ? -0.16 * (1 - e2) : 0);
        vs(e2, 50, landscape ? 47 : 41); break; }
      case 'vittoria': {
        const even = q.vince === 'pari', X = landscape ? 1.25 : 0.85;
        for (const c of ['a', 'b']) { const f = who[c], win = even || c === W0; f.root.position.set(-X * sgn[c], 0, win ? 0.35 : -0.55); f.root.rotation.y = sgn[c] * (win ? 0.25 : 0.7); f.set(alive(win ? mix(STILL.ferma, STILL.vittoria, seg(lt, 0.0, 0.45, ease.outBack) * 0.999) : STILL.ginocchio, t + (c === 'b' ? 0.9 : 0), 0.8), t, 0.6); f.flash(0, '#000000'); auras[c].material.uniforms.k.value = win ? 0.8 : 0; auras[c].material.uniforms.t.value = t; auras[c].visible = win; }
        const a = lerp(0.55, -0.35, ease.inOutSine(k)) * dirCam, r = fit(landscape ? 4.2 : 2.9, 2.7) * lerp(1.0, 0.9, k); shot((even ? 0 : -X * sgn[W0] * 0.35), 1.15, 0, r, a, lerp(-0.4, 0.1, k)); break; }
      case 'dialogo': {
        for (const c of ['a', 'b']) { const f = who[c], talk = 0.5 + 0.5 * Math.sin(t * 2.6 + (c === 'b' ? Math.PI : 0)), p = { ...STILL.ferma }; p.sR += 0.75 * talk; p.eR += 0.9 * talk; p.oR += 0.2 * talk; p.nod = 0.08 * Math.sin(t * 3.1 + sgn[c]); f.root.position.set(-0.95 * sgn[c], 0, 0); face(f, c, 0.5); f.set(alive(p, t + (c === 'b' ? 1.3 : 0)), t); auras[c].visible = false; }
        shot(0, 1.12, 0, fit(3.3, 2.5) * lerp(1.05, 0.93, k), lerp(0.45, -0.3, ease.inOutSine(k)) * dirCam, 0.12); break; }
      case 'solo': {
        const up = seg(lt, 0.15, 0.7) * (0.75 + 0.25 * Math.sin(t * 2.2)); A.root.position.set(0, 0, 0); A.root.rotation.y = 0.15; A.set(alive(mix(STILL.ferma, STILL.carica, up), t), t, up); auras.a.material.uniforms.k.value = up; auras.a.material.uniforms.t.value = t;
        shot(0, 1.02, 0, fit(1.9, 2.5) * lerp(1.0, 0.82, ease.inOutSine(k)), lerp(-0.6, 0.45, ease.inOutSine(k)) * dirCam, lerp(-0.45, 0.25, k), landscape ? -0.12 : 0); break; }
      default: {
        // corsa o volo in cerchio dentro l'arena: la camera lo precede e guarda indietro
        const up = q.mode === 'volo', R = 4.1, a = (lt + 0.4) * (up ? 0.62 : 1.02) * dirCam + 2.6, x = Math.sin(a) * R, z = Math.cos(a) * R, h = up ? 1.9 + 0.45 * Math.sin(lt * 1.3) : 0; A.root.position.set(x, h, z); A.root.rotation.y = a + (Math.PI / 2) * dirCam; A.set(up ? fly(t) : run(t, 4.2), t, 4); auras.a.visible = up; auras.a.material.uniforms.k.value = 0; auras.a.material.uniforms.t.value = t;
        A.core(v); const lead = a + 0.92 * dirCam + 0.12 * Math.sin(lt), rc = landscape ? 3.4 : 2.7; camera.position.set(Math.sin(lead) * rc, up ? v.y - 0.55 : 0.85, Math.cos(lead) * rc); const away = v.distanceTo(camera.position), want = fit(1.7, up ? 2.1 : 2.4); camera.position.sub(v).multiplyScalar(want / away).add(v); camera.position.y = Math.max(0.35, camera.position.y); camera.lookAt(v.x, v.y - (up ? 0.1 : 0.2), v.z); env.frameShift(landscape ? -0.08 : 0, 0.05); env.lens(0.4, want); env.lightAt(v.x, 0.6, v.z); }
    }
    if (hud) hud(hpAt('a', lt), hpAt('b', lt), hpAt('a', lt - 0.45), hpAt('b', lt - 0.45));
  };
}
function tag(host, cls, text) { const el = document.createElement('div'); el.className = 'lab ' + cls; el.textContent = text; host.appendChild(el); return (o, x, y) => { el.style.opacity = String(o); el.style.left = x + '%'; el.style.top = y + '%'; el.style.transform = `translate(-50%,-50%) scale(${(2 - o).toFixed(3)})`; }; }
/** Nomi e barre dell'energia in alto. Bianca = il danno appena preso. */
function makeHud(env, q, A, B) {
  const el = document.createElement('div'); el.className = 'hud'; el.innerHTML = [['a', q.na, A], ['b', q.nb, B]].map(([k, n, f]) => `<div class="${k}"><b>${env.esc(n)}</b><span><em></em><i style="background:${f.F.g}"></i></span></div>`).join(''); env.host.appendChild(el);
  const bars = [...el.querySelectorAll('i')], ghost = [...el.querySelectorAll('em')], pc = (x) => `${(x * 100).toFixed(1)}%`;
  return (a, b, ga, gb) => [[a, ga], [b, gb]].forEach(([h, g], i) => { bars[i].style.width = pc(h); ghost[i].style.width = pc(Math.max(h, g)); });
}
