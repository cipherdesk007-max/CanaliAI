// Foto o fotogrammi mandati dall'utente (solo dopo che ha confermato i diritti): un quadro nella scena con un movimento lento.
// Arrivano come data URL JPEG/PNG dentro lo spec: la pagina non scarica mai niente.
import { THREE, clamp01, lerp, ease } from './stage.js';

const store = new Map();
export function loadMedia(shots) {
  return Promise.all(shots.flatMap((s) => s.media).map((src) => store.has(src) ? null : new Promise((done) => { const im = new Image(); im.onload = () => { const t = new THREE.Texture(im); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; t.needsUpdate = true; store.set(src, t); changed.forEach((f) => f()); done(); }; im.onerror = () => done(); im.src = src; })));
}
const changed = new Set();
export function mediaShot(group, s, rand, env) {
  const { L, camera, landscape } = env, P = L.P, H = landscape ? 2.5 : 2.6, W = landscape ? 4.4 : 1.95, wall = new THREE.Mesh(new THREE.PlaneGeometry(60, 40), new THREE.MeshStandardMaterial({ color: P.floor, roughness: 0.95 })); wall.position.set(0, 1.4, -1.6); wall.receiveShadow = true; group.add(wall);
  const rig = new THREE.Group(); rig.position.y = 1.4; group.add(rig); const frame = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 0.1), new THREE.MeshStandardMaterial({ color: L.dark ? '#f3f1ea' : '#22252b', roughness: 0.6 })); frame.castShadow = true; rig.add(frame);
  const pics = s.media.map((src, i) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.MeshBasicMaterial({ color: '#ffffff', transparent: true, toneMapped: false, fog: false })); m.position.z = 0.056 + i * 0.002; rig.add(m); return { m, src, a: 1 }; });
  const fill = () => pics.forEach((p) => { const t = store.get(p.src); if (!t || p.m.material.map) return; p.m.material.map = t; p.m.material.needsUpdate = true; const a = t.image.width / Math.max(1, t.image.height), h = Math.min(H, W / a); p.m.scale.set(h * a, h, 1); }); fill(); changed.add(fill);
  s.sees = () => (H / 2) / (camera.position.distanceTo(rig.position) * Math.tan((camera.fov * Math.PI) / 360)); const dir = rand() < 0.5 ? 1 : -1;
  return (lt) => {
    const k = clamp01(lt / s.duration), n = pics.length, step = s.duration / n; let w = 1, h = 1;
    pics.forEach((p, i) => { const o = i === 0 ? 1 : ease.inOutSine(clamp01((lt - i * step + 0.2) / 0.4)); p.m.material.opacity = o; p.m.visible = o > 0.001; if (o > 0.5) { w = p.m.scale.x; h = p.m.scale.y; } }); frame.scale.set(w + 0.12, h + 0.12, 1);
    rig.rotation.set(0.02 * Math.sin(lt), dir * lerp(-0.2, 0.14, ease.inOutSine(k)), 0); const T = Math.tan((camera.fov * Math.PI) / 360), r = Math.max((W * 0.56) / (T * (innerWidth / innerHeight)), (H * 0.5) / (T * (landscape ? 0.62 : 0.5))) * lerp(1.06, 0.95, k);
    camera.position.set(dir * lerp(0.35, -0.25, k), 1.5, r); camera.lookAt(0, 1.4, 0); env.frameShift(0, landscape ? 0.06 : 0.05); env.lens(0, r); env.lightAt(0, 1.4, 0);
  };
}
