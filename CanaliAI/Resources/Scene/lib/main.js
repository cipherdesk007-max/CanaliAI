// Scena: tutto il codice della pagina. Va impacchettato in scene.bundle.js (vedi tools/build-scene.sh).

import { THREE, createStage, installTimeline, ease, seg, keys, rng, clamp01, audio, lerp } from './stage.js';

// ---------------------------------------------------------------------------------------------
// Spec: iniettato dall'app (window.__spec), oppure ?spec=<base64 JSON> per i test, oppure demo.
// ---------------------------------------------------------------------------------------------
const DEMO = {
  seed: 7,
  palette: { bg: '#04050a', a: '#2de2ff', b: '#ff2d95' },
  shots: [
    { style: 'reveal', hero: 'knot', duration: 4, title: 'Il futuro e\' qui', subtitle: 'canale demo', caption: 'Benvenuti nel canale.' },
    { style: 'flythrough', duration: 4, title: '', caption: 'Viaggiamo dentro il tunnel di luce.' },
    { style: 'turntable', hero: 'crystal', duration: 4, title: 'Cristallo', caption: 'Un oggetto, una luce, una storia.' },
    { style: 'city', duration: 4, title: '', caption: 'Una citta\' fatta di cubi sospesi.' },
    { style: 'orbs', duration: 4, title: 'Iscriviti', subtitle: 'nuovo video ogni giorno', caption: 'Ci vediamo al prossimo video.' },
  ],
};
function readSpec() {
  if (window.__spec) return window.__spec;
  const q = new URLSearchParams(location.search).get('spec');
  if (q) {
    try { return JSON.parse(decodeURIComponent(escape(atob(q.replace(/-/g, '+').replace(/_/g, '/'))))); }
    catch (e) { console.error('spec non valido', e); }
  }
  return DEMO;
}
const spec = readSpec();
const P = Object.assign({ bg: '#04050a', a: '#2de2ff', b: '#ff2d95' }, spec.palette || {});
const BG = new THREE.Color(P.bg).getHex();
const glow = (hex, k) => new THREE.Color(hex).multiplyScalar(k);
const isLandscape = innerWidth > innerHeight;
if (isLandscape) document.body.classList.add('landscape');
document.documentElement.style.background = P.bg;
document.body.style.background = P.bg;
document.getElementById('title').style.setProperty('--glow', P.a + '99');
document.getElementById('caption').style.setProperty('--accent', P.a);

// timeline: ogni shot dura almeno 2 s (regola), start calcolato in sequenza se mancante
let cursor = 0;
const shots = (spec.shots && spec.shots.length ? spec.shots : DEMO.shots).map((s, i) => {
  const duration = Math.max(2, Number(s.duration) || 4);
  const start = typeof s.start === 'number' ? s.start : cursor;
  cursor = start + duration;
  return { ...s, index: i, start, duration, end: start + duration };
});
const DURATION = shots[shots.length - 1].end;

const stage = createStage({ background: BG, envIntensity: 0.45, bloom: { strength: 0.75, radius: 0.55, threshold: 0.88 } });
const { scene, camera, renderer } = stage;
scene.fog = new THREE.FogExp2(BG, 0.04);
camera.fov = isLandscape ? 36 : 44; // verticale: un po' piu' largo per contenere l'eroe
camera.updateProjectionMatrix();

// ---- luci condivise: key con ombra + due rim colorate che orbitano (regola delle tre luci) ----
const key = new THREE.DirectionalLight(0xffffff, 1.8);
key.position.set(4, 7, 5);
key.castShadow = true;
key.shadow.mapSize.set(1024, 1024);
Object.assign(key.shadow.camera, { left: -6, right: 6, top: 6, bottom: -6, near: 0.5, far: 25 });
key.shadow.bias = -0.0005;
scene.add(key);
const rimA = new THREE.PointLight(new THREE.Color(P.a), 80, 0, 2);
const rimB = new THREE.PointLight(new THREE.Color(P.b), 80, 0, 2);
scene.add(rimA, rimB);

// sprite rotondo per le particelle (nessun file da caricare)
const dot = document.createElement('canvas');
dot.width = dot.height = 64;
{ const g = dot.getContext('2d'), gr = g.createRadialGradient(32, 32, 0, 32, 32, 32);
  gr.addColorStop(0, 'rgba(255,255,255,1)'); gr.addColorStop(0.35, 'rgba(255,255,255,.45)'); gr.addColorStop(1, 'rgba(255,255,255,0)');
  g.fillStyle = gr; g.fillRect(0, 0, 64, 64); }
const dotTex = new THREE.CanvasTexture(dot);

function makeDust(rand, n, radius, color) {
  const pos = new Float32Array(n * 3);
  for (let i = 0; i < n; i++) {
    const r = 2.5 + rand() * radius, a = rand() * Math.PI * 2, y = (rand() - 0.35) * 8;
    pos.set([Math.cos(a) * r, y, Math.sin(a) * r], i * 3);
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  return new THREE.Points(geo, new THREE.PointsMaterial({
    size: 0.05, map: dotTex, color, transparent: true, opacity: 0.8, depthWrite: false, blending: THREE.AdditiveBlending,
  }));
}

function makeFloor(y = -2.1) {
  const floor = new THREE.Mesh(
    new THREE.CircleGeometry(40, 96),
    new THREE.MeshStandardMaterial({ color: 0x080a12, metalness: 0.8, roughness: 0.3 })
  );
  floor.rotation.x = -Math.PI / 2;
  floor.position.y = y;
  floor.receiveShadow = true;
  return floor;
}

const metal = (hex) => new THREE.MeshPhysicalMaterial({ color: hex, metalness: 1, roughness: 0.2, clearcoat: 1, clearcoatRoughness: 0.25 });
function makeHero(kind, color) {
  let geo;
  switch (kind) {
    case 'sphere': geo = new THREE.SphereGeometry(1.25, 128, 96); break;
    case 'crystal': geo = new THREE.IcosahedronGeometry(1.35, 0); break;
    case 'cube': geo = new THREE.BoxGeometry(1.8, 1.8, 1.8, 8, 8, 8); break;
    case 'torus': geo = new THREE.TorusGeometry(1.1, 0.42, 96, 256); break;
    case 'capsule': geo = new THREE.CapsuleGeometry(0.75, 1.3, 32, 96); break;
    default: geo = new THREE.TorusKnotGeometry(1, 0.34, 320, 56, 2, 3);
  }
  const mat = kind === 'crystal'
    ? new THREE.MeshPhysicalMaterial({ color, metalness: 1, roughness: 0.12, clearcoat: 1, iridescence: 0.6, flatShading: true })
    : metal(color);
  const m = new THREE.Mesh(geo, mat);
  m.castShadow = true;
  return m;
}

// ---------------------------------------------------------------------------------------------
// Stili di shot. Ognuno costruisce un gruppo (prima di __ready) e restituisce update(lt, shot).
// ---------------------------------------------------------------------------------------------
const STYLES = {
  // Logo/titolo: l'eroe entra con outBack, anelli luminosi, push-in lento.
  reveal(group, s, rand) {
    const hero = makeHero(s.hero || 'knot', new THREE.Color(P.a).lerp(new THREE.Color(0xffffff), 0.55));
    group.add(hero, makeFloor());
    const rings = [0, 1, 2].map((i) => {
      const m = new THREE.Mesh(new THREE.TorusGeometry(2.1 + i * 0.55, 0.012, 16, 256),
        new THREE.MeshBasicMaterial({ color: i % 2 ? glow(P.b, 6) : glow(P.a, 3.5) }));
      m.rotation.x = Math.PI / 2; group.add(m); return m;
    });
    const dust = makeDust(rand, 800, 9, new THREE.Color(P.a).lerp(new THREE.Color(0xffffff), 0.6));
    group.add(dust);
    const D = s.duration;
    const cam = [[0, [0, 1.0, 12]], [D * 0.45, [4.6, 1.8, 7.2]], [D, [1.2, 1.2, 6.6]]];
    return (lt) => {
      const { rms } = audio(s.start + lt);
      // primo shot: l'eroe e' gia' quasi in scena al fotogramma 0 (gancio: niente secondi vuoti all'inizio)
      const grow = s.index === 0 ? 0.6 + 0.4 * seg(lt, 0, 0.5, ease.outBack) : seg(lt, 0.15, 1.3, ease.outBack);
      hero.scale.setScalar(Math.max(1e-4, grow) * (1 + rms * 0.06));
      hero.rotation.set(lt * 0.35, lt * 0.6, 0);
      rings.forEach((r, i) => {
        r.rotation.z = lt * (0.25 + i * 0.12) * (i % 2 ? -1 : 1);
        r.scale.setScalar(seg(lt, 0.6 + i * 0.22, 1.3, ease.outExpo) * (1 + rms * 0.08));
      });
      dust.rotation.y = lt * 0.05;
      camera.position.set(...keys(cam, lt, ease.inOutSine));
      camera.lookAt(0, 0.15, 0);
    };
  },

  // Prodotto su piedistallo: rotazione lineare continua, orbita camera ~90 gradi.
  turntable(group, s, rand) {
    const hero = makeHero(s.hero || 'sphere', new THREE.Color(P.a).lerp(new THREE.Color(0xffffff), 0.35));
    hero.position.y = 0.2;
    const ped = new THREE.Mesh(new THREE.CylinderGeometry(1.7, 1.85, 0.5, 128),
      new THREE.MeshPhysicalMaterial({ color: 0x0d1020, metalness: 0.6, roughness: 0.35, clearcoat: 1 }));
    ped.position.y = -1.35; ped.receiveShadow = true; ped.castShadow = true;
    const edge = new THREE.Mesh(new THREE.TorusGeometry(1.72, 0.015, 12, 256), new THREE.MeshBasicMaterial({ color: glow(P.b, 5) }));
    edge.rotation.x = Math.PI / 2; edge.position.y = -1.1;
    group.add(hero, ped, edge, makeFloor(-1.6), makeDust(rand, 500, 8, 0xffffff));
    const D = s.duration;
    return (lt) => {
      const { rms } = audio(s.start + lt);
      hero.rotation.y = lt * 0.7;
      hero.position.y = 0.2 + Math.sin(lt * 1.2) * 0.08;
      edge.material.color.copy(glow(P.b, 4 + rms * 4));
      const ang = lerp(-0.6, 0.95, ease.inOutSine(clamp01(lt / D)));
      const r = lerp(7.8, 6.4, ease.inOutSine(clamp01(lt / D)));
      camera.position.set(Math.sin(ang) * r, 1.1 + 0.4 * ease.inOutSine(clamp01(lt / D)), Math.cos(ang) * r);
      camera.lookAt(0, -0.1, 0);
    };
  },

  // Volo dentro un tunnel di anelli lungo una curva.
  flythrough(group, s, rand) {
    const pts = [];
    for (let i = 0; i <= 12; i++) pts.push(new THREE.Vector3(Math.sin(i * 0.9) * 3, Math.cos(i * 0.6) * 1.5, -i * 8));
    const curve = new THREE.CatmullRomCurve3(pts);
    const N = 70;
    const geo = new THREE.TorusGeometry(2.2, 0.02, 12, 128);
    const mats = [new THREE.MeshBasicMaterial({ color: glow(P.a, 1.8) }), new THREE.MeshBasicMaterial({ color: glow(P.b, 2.6) })];
    for (let i = 0; i < N; i++) {
      const u = i / N, p = curve.getPointAt(u), tan = curve.getTangentAt(u);
      const ring = new THREE.Mesh(geo, mats[i % 2]);
      ring.position.copy(p); ring.lookAt(p.clone().add(tan)); ring.rotation.z = rand() * Math.PI;
      group.add(ring);
    }
    const cubes = new THREE.InstancedMesh(new THREE.BoxGeometry(0.35, 0.35, 0.35), metal(0x8090d0), 220);
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), e = new THREE.Euler();
    for (let i = 0; i < 220; i++) {
      const u = rand(), p = curve.getPointAt(u), a = rand() * Math.PI * 2, r = 3 + rand() * 4;
      e.set(rand() * 6, rand() * 6, 0); q.setFromEuler(e);
      m4.compose(new THREE.Vector3(p.x + Math.cos(a) * r, p.y + Math.sin(a) * r, p.z), q, new THREE.Vector3(1, 1, 1).multiplyScalar(0.5 + rand()));
      cubes.setMatrixAt(i, m4);
    }
    group.add(cubes);
    const D = s.duration;
    return (lt) => {
      const u = 0.02 + 0.55 * ease.inOutSine(clamp01(lt / D));
      const p = curve.getPointAt(u), look = curve.getPointAt(Math.min(1, u + 0.04));
      camera.position.copy(p);
      camera.lookAt(look);
      camera.rotateZ(Math.sin(lt * 0.5) * 0.12);
    };
  },

  // Citta' di cubi sospesi, ripresa dall'alto con deriva lenta.
  city(group, s, rand) {
    const G = 22, count = G * G;
    const mesh = new THREE.InstancedMesh(new THREE.BoxGeometry(1, 1, 1),
      new THREE.MeshPhysicalMaterial({ color: 0x1a2040, metalness: 0.9, roughness: 0.3, clearcoat: 1 }), count);
    const heights = new Float32Array(count), phase = new Float32Array(count);
    for (let i = 0; i < count; i++) { heights[i] = 0.4 + Math.pow(rand(), 3) * 5; phase[i] = rand() * 6.28; }
    mesh.castShadow = true; mesh.receiveShadow = true;
    const lights = new THREE.InstancedMesh(new THREE.BoxGeometry(1, 0.06, 1), new THREE.MeshBasicMaterial({ color: 0xffffff }), count);
    const ca = glow(P.a, 3), cb = glow(P.b, 5);
    for (let i = 0; i < count; i++) lights.setColorAt(i, rand() < 0.5 ? ca : cb);
    group.add(mesh, lights);
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion();
    const D = s.duration;
    return (lt) => {
      const { rms } = audio(s.start + lt);
      for (let i = 0; i < count; i++) {
        const x = (i % G) - G / 2, z = Math.floor(i / G) - G / 2;
        const h = heights[i] * (0.85 + 0.15 * Math.sin(lt * 0.8 + phase[i])) * (1 + rms * 0.25);
        const y = -2 + Math.sin(lt * 0.6 + phase[i]) * 0.3;
        m4.compose(new THREE.Vector3(x * 1.4, y + h / 2, z * 1.4), q, new THREE.Vector3(0.9, h, 0.9));
        mesh.setMatrixAt(i, m4);
        m4.compose(new THREE.Vector3(x * 1.4, y + h + 0.04, z * 1.4), q, new THREE.Vector3(0.9, 1, 0.9));
        lights.setMatrixAt(i, m4);
      }
      mesh.instanceMatrix.needsUpdate = true; lights.instanceMatrix.needsUpdate = true;
      const k = ease.inOutSine(clamp01(lt / D));
      camera.position.set(lerp(-9, 6, k), lerp(9, 6.5, k), lerp(14, 9, k));
      camera.lookAt(lerp(-1, 1, k), 0, 0);
    };
  },

  // Sfere astratte a spirale che pulsano con la voce.
  orbs(group, s, rand) {
    const N = 160;
    const mesh = new THREE.InstancedMesh(new THREE.SphereGeometry(0.18, 32, 24), metal(0xc0c8ff), N);
    const glowMesh = new THREE.InstancedMesh(new THREE.SphereGeometry(0.06, 12, 8), new THREE.MeshBasicMaterial({ color: 0xffffff }), N);
    const ca = glow(P.a, 4), cb = glow(P.b, 6);
    for (let i = 0; i < N; i++) glowMesh.setColorAt(i, i % 3 ? ca : cb);
    const core = new THREE.Mesh(new THREE.IcosahedronGeometry(0.9, 5), new THREE.MeshBasicMaterial({ color: glow(P.a, 2.2) }));
    group.add(mesh, glowMesh, core, makeFloor(-2.6), makeDust(rand, 600, 10, 0xffffff));
    const m4 = new THREE.Matrix4(), q = new THREE.Quaternion(), one = new THREE.Vector3(1, 1, 1);
    const D = s.duration;
    return (lt) => {
      const { rms } = audio(s.start + lt);
      for (let i = 0; i < N; i++) {
        const u = i / N, a = u * Math.PI * 14 + lt * 0.5, r = 1.4 + u * 2.6 + Math.sin(lt * 1.5 + i) * 0.08;
        const p = new THREE.Vector3(Math.cos(a) * r, (u - 0.5) * 3.5 + Math.sin(lt + u * 9) * 0.15, Math.sin(a) * r);
        const sc = seg(lt, u * 1.2, 0.6, ease.outBack) * (1 + rms * 0.4);
        m4.compose(p, q, one.clone().multiplyScalar(Math.max(1e-4, sc))); mesh.setMatrixAt(i, m4);
        m4.compose(p.multiplyScalar(1.0), q, one.clone().multiplyScalar(Math.max(1e-4, sc))); glowMesh.setMatrixAt(i, m4);
      }
      mesh.instanceMatrix.needsUpdate = true; glowMesh.instanceMatrix.needsUpdate = true;
      core.scale.setScalar(0.8 + rms * 0.5 + Math.sin(lt * 2) * 0.04);
      const ang = lt * 0.25;
      const r = lerp(10, 8, ease.inOutSine(clamp01(lt / D)));
      camera.position.set(Math.sin(ang) * r, 2.2, Math.cos(ang) * r);
      camera.lookAt(0, 0, 0);
    };
  },
};

// costruzione di tutti gli shot prima di __ready
const built = shots.map((s) => {
  const group = new THREE.Group();
  group.visible = false;
  scene.add(group);
  const make = STYLES[s.style] || STYLES.reveal;
  const update = make(group, s, rng((spec.seed || 7) * 101 + s.index));
  return { s, group, update };
});

const titleEl = document.getElementById('title');
const captionEl = document.getElementById('caption');
const progressEl = document.getElementById('progress');
let shownIndex = -1;
const esc = (x) => String(x || '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));

function update(t) {
  const cur = built.find((b) => t < b.s.end) || built[built.length - 1];
  const s = cur.s, lt = Math.max(0, t - s.start);
  built.forEach((b) => { b.group.visible = b === cur; });
  cur.update(lt);

  rimA.position.set(Math.cos(t * 0.8) * 5, 2.5, Math.sin(t * 0.8) * 5);
  rimB.position.set(Math.cos(t * 0.8 + Math.PI) * 5, 1.8, Math.sin(t * 0.8 + Math.PI) * 5);

  if (shownIndex !== s.index) {
    shownIndex = s.index;
    titleEl.innerHTML = s.title ? esc(s.title) + (s.subtitle ? `<small>${esc(s.subtitle)}</small>` : '') : '';
    // Sottotitoli parola per parola (tecnica dei migliori Shorts): ogni parola si accende quando la voce la dice.
    const words = String(s.caption || '').split(/\s+/).filter(Boolean);
    captionEl.innerHTML = words.map((w) => `<span class="w">${esc(w)}</span>`).join(' ');
    cur.words = [...captionEl.querySelectorAll('.w')];
    // tempo di ogni parola proporzionale alla sua lunghezza (+ una piccola base), dentro la durata della voce
    const weights = words.map((w) => 2 + w.length), sum = weights.reduce((a, b) => a + b, 0) || 1;
    const start = typeof s.speechStart === 'number' ? s.speechStart : 0.25;
    const dur = typeof s.speechDur === 'number' && s.speechDur > 0 ? s.speechDur : Math.max(0.5, s.duration - 0.8);
    let acc = 0;
    cur.wordTimes = weights.map((w) => { const t0 = start + (acc / sum) * dur; acc += w; return [t0, start + (acc / sum) * dur]; });
  }
  if (cur.words) {
    // a gruppi di 4 parole: si vede solo il gruppo che la voce sta dicendo
    const idx = cur.wordTimes.findIndex(([, t1]) => lt < t1);
    const active = idx === -1 ? cur.words.length - 1 : idx;
    const group = Math.floor(active / 4);
    cur.words.forEach((el, i) => {
      const [t0] = cur.wordTimes[i];
      const inGroup = Math.floor(i / 4) === group;
      el.style.display = inGroup ? 'inline-block' : 'none';
      const on = lt >= t0 && i === active;
      el.className = 'w' + (on ? ' on' : lt >= t0 ? ' done' : '');
      const pop = seg(lt, t0, 0.18, ease.outBack);
      el.style.transform = `scale(${lt >= t0 ? 0.85 + 0.15 * pop + (on ? 0.08 : 0) : 0.85})`;
    });
  }
  // titolo: entra 0.6 s dopo l'eroe, esce prima della fine dello shot
  const ta = seg(lt, s.index === 0 ? 0.1 : 0.6, s.index === 0 ? 0.35 : 0.8, ease.outCubic), tb = 1 - seg(lt, s.duration - 0.9, 0.6, ease.inOutSine);
  titleEl.style.opacity = String(s.title ? clamp01(ta * tb) : 0);
  titleEl.style.transform = `translateY(${(1 - ta) * 2.5}vh)`;
  const ca = seg(lt, 0.05, 0.2, ease.outCubic), cb = 1 - seg(lt, s.duration - 0.35, 0.3, ease.linear);
  captionEl.style.opacity = String(s.caption ? clamp01(ca * cb) : 0);

  // stacchi netti con un lampo di 4 fotogrammi (ritmo da Short, niente secondi al buio tra le scene);
  // primo fotogramma gia' acceso (gancio); dissolvenza finale solo nei video lunghi: gli Short ripartono in loop
  const last = s.index === built.length - 1, long = document.body.classList.contains('landscape');
  const flash = s.index === 0 ? 0 : 0.6 * (1 - seg(lt, 0, 0.14, ease.outCubic));
  const fadeIn = s.index === 0 ? 0.55 + 0.45 * seg(lt, 0, 0.25, ease.outCubic) : 1;
  const fadeOut = last && long ? 1 - seg(lt, s.duration - 0.7, 0.7, ease.inOutSine) : 1;
  renderer.toneMappingExposure = (0.05 + 0.95 * clamp01(fadeIn * fadeOut)) * (1 + flash);
  progressEl.style.width = `${(100 * clamp01(t / DURATION)).toFixed(2)}%`;
}

installTimeline({ duration: DURATION, update, render: stage.render });
