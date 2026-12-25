// Stage Three.js: renderer, tone mapping, luce d'ambiente, accumulo, bloom, finitura e aggancio alla timeline.
import * as THREE from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { OutputPass } from 'three/addons/postprocessing/OutputPass.js';
import { AccumPass, FinishPass } from './realism.js';

export { shake } from './realism.js';

export * from './math.js';
export { THREE };

/**
 * Renderer, scena, camera e post-produzione.
 *  - preserveDrawingBuffer: lo snapshot avviene dopo seek().
 *  - AccumPass media N sotto-campioni in HDR lineare: sfocatura di movimento, profondita' di campo, ombre morbide, antialiasing.
 *  - Il bloom lavora solo sopra 1.0 (sorgenti luminose vere), quindi non brucia piu' gli oggetti chiari.
 *  - `environment(THREE)` restituisce una piccola scena di pannelli luminosi: i riflessi cambiano con il look, senza file HDRI.
 */
export function createStage({ background = 0x05060a, fov = 40, exposure = 1, toneMapping = 'ACESFilmicToneMapping', environment = null, envIntensity = 0.6,
  bloom = null, samples = 8, shutter = 0.5, finish = {} } = {}) {
  const w = window.innerWidth, h = window.innerHeight, dpr = window.devicePixelRatio || 1;
  const renderer = new THREE.WebGLRenderer({ antialias: false, preserveDrawingBuffer: true, powerPreference: 'high-performance', alpha: false });
  renderer.setPixelRatio(dpr);
  renderer.setSize(w, h);
  renderer.toneMapping = toneMapping ? THREE[toneMapping] : THREE.NoToneMapping;
  renderer.toneMappingExposure = exposure;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  document.body.appendChild(renderer.domElement);

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(background);
  if (environment) {
    const pmrem = new THREE.PMREMGenerator(renderer), tm = renderer.toneMapping;
    renderer.toneMapping = THREE.NoToneMapping;
    scene.environment = pmrem.fromScene(environment, 0.025).texture;
    renderer.toneMapping = tm;
    environment.traverse((o) => { if (o.isMesh) { o.geometry.dispose(); o.material.dispose(); } });
    pmrem.dispose();
  }
  scene.environmentIntensity = envIntensity;
  const camera = new THREE.PerspectiveCamera(fov, w / h, 0.1, 300);

  const target = new THREE.WebGLRenderTarget(w * dpr, h * dpr, { type: THREE.HalfFloatType, samples: 0 });
  const composer = new EffectComposer(renderer, target);
  composer.setPixelRatio(dpr);
  composer.setSize(w, h);
  const accum = new AccumPass(scene, camera, { samples, shutter, maxHDR: 12 });
  composer.addPass(accum);
  let bloomPass = null;
  if (bloom) {
    bloomPass = new UnrealBloomPass(new THREE.Vector2(w, h), bloom.strength, bloom.radius, bloom.threshold);
    composer.addPass(bloomPass);
  }
  composer.addPass(new OutputPass()); // tone mapping + sRGB
  const fin = new FinishPass(finish);
  composer.addPass(fin);

  const resize = () => {
    const nw = Math.max(1, window.innerWidth), nh = Math.max(1, window.innerHeight), ndpr = window.devicePixelRatio || 1;
    camera.aspect = nw / nh;
    camera.updateProjectionMatrix();
    renderer.setPixelRatio(ndpr);
    renderer.setSize(nw, nh);
    composer.setPixelRatio(ndpr);
    composer.setSize(nw, nh);
  };
  window.addEventListener('resize', resize);

  /** Un fotogramma: update(t) viene richiamato per ogni sotto-campione, dentro l'intervallo `range` dello shot. */
  const renderFrame = (t, update, range) => {
    if (accum.samples > 1) { accum.frame = { t, update, range }; } else { accum.frame = null; update(t); }
    fin.u.seed.value = Math.round(t * 30) % 977;
    composer.render(0);
    accum.frame = null;
  };
  /** Aspetta davvero la GPU: serve a misurare il tempo di un fotogramma. */
  const flush = () => { const gl = renderer.getContext(); gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4)); };
  return { THREE, renderer, scene, camera, composer, bloomPass, accum, finish: fin, resize, renderFrame, flush };
}

/**
 * Lets `render.mjs --qa` check 3D text (a text mesh, a plane with a canvas texture) against the frame edges and the
 * safe area, like HTML text: call it once per text object. The object's on-screen box is reported through
 * window.__qaText() while it is visible, in front of the camera and at least 30% opaque.
 */
const trackedText = [];
export function trackText(object, label, camera) {
  trackedText.push({ object, label: String(label), camera });
  window.__qaText = () => trackedText.flatMap(({ object, label, camera }) => {
    for (let o = object; o; o = o.parent) if (!o.visible) return [];
    const mats = [object.material].flat().filter(Boolean);
    if (mats.length && mats.every((m) => m.transparent && m.opacity < 0.3)) return [];
    const box = new THREE.Box3().setFromObject(object);
    if (box.isEmpty()) return [];
    camera.updateMatrixWorld();
    let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
    for (let i = 0; i < 8; i++) {
      const p = new THREE.Vector3(i & 1 ? box.max.x : box.min.x, i & 2 ? box.max.y : box.min.y, i & 4 ? box.max.z : box.min.z);
      if (p.clone().applyMatrix4(camera.matrixWorldInverse).z >= -camera.near) return []; // behind or at the camera
      p.project(camera);
      const x = ((p.x + 1) / 2) * innerWidth, y = ((1 - p.y) / 2) * innerHeight;
      x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x); y1 = Math.max(y1, y);
    }
    return [{ text: label, x0, y0, x1, y1 }];
  });
}

/**
 * Collega la scena al renderer.
 *   update(t)            - imposta tutti i valori animati al tempo t (funzione pura di t)
 *   renderFrame(t, u, r) - disegna il fotogramma
 * ?live: anteprima in tempo reale in una normale pagina.
 */
export function installTimeline({ duration, update, renderFrame, range, live, onFrame }) {
  let lastT = 0;
  const seek = (t) => { lastT = t; renderFrame(t, update, range(t)); if (onFrame) onFrame(t); };
  window.__duration = duration;
  window.seek = seek;
  if (live) {
    const start = performance.now();
    const loop = () => { seek(((performance.now() - start) / 1000) % duration); requestAnimationFrame(loop); };
    requestAnimationFrame(loop);
  } else {
    seek(0); // never leave the first frame black
    window.addEventListener('resize', () => seek(lastT));
  }
  window.__ready = true;
}
