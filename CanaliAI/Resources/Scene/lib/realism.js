// Offline "realism" for the frame-by-frame renderer.
//  AccumPass  - replaces RenderPass. Renders N sub-samples per video frame and averages them in linear HDR:
//               sub-frame times (motion blur, 180 deg shutter), sub-pixel jitter (antialiasing, MSAA not needed),
//               thin-lens aperture offsets (real depth of field), optional per-sample hook (area-light soft shadows).
//  FinishPass - after OutputPass, display space: lens vignette, tiny radial chromatic aberration, film grain/dither.
//  shake(t)   - deterministic handheld camera noise.
import * as THREE from 'three';
import { Pass, FullScreenQuad } from 'three/addons/postprocessing/Pass.js';

// low-discrepancy 2D sequence (R2, Roberts 2018): even coverage for any N
const R2 = (i) => [(0.5 + 0.7548776662466927 * i) % 1, (0.5 + 0.5698402909980532 * i) % 1];
// concentric square->disk map (Shirley-Chiu): uniform aperture samples
function disk(u, v) {
  const a = 2 * u - 1, b = 2 * v - 1;
  if (a === 0 && b === 0) return [0, 0];
  let r, phi;
  if (Math.abs(a) > Math.abs(b)) { r = a; phi = (Math.PI / 4) * (b / a); } else { r = b; phi = Math.PI / 2 - (Math.PI / 4) * (a / b); }
  return [r * Math.cos(phi), r * Math.sin(phi)];
}

export class AccumPass extends Pass {
  constructor(scene, camera, { samples = 8, shutter = 0.5, fps = 30, maxHDR = 16 } = {}) {
    super();
    Object.assign(this, { scene, camera, samples, shutter, fps });
    this.needsSwap = false;
    this.frame = null; // { t, update, range:[a,b] } set before composer.render()
    this.dof = { aperture: 0, focus: 7 }; // aperture = lens radius in world units (0 = pinhole)
    this.onSample = null; // (i, n, u, v) => void, e.g. jitter the key light for soft shadows
    this.sampleRT = new THREE.WebGLRenderTarget(1, 1, { type: THREE.HalfFloatType, samples: samples <= 4 ? 4 : 0 });
    this.mat = new THREE.ShaderMaterial({
      uniforms: { tDiffuse: { value: null }, w: { value: 1 }, maxHDR: { value: maxHDR } },
      vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0.0, 1.0); }',
      fragmentShader: 'uniform sampler2D tDiffuse; uniform float w, maxHDR; varying vec2 vUv;'
        + 'void main(){ vec4 c = texture2D(tDiffuse, vUv); gl_FragColor = vec4(min(c.rgb, vec3(maxHDR)) * w, c.a * w); }',
      depthTest: false, depthWrite: false,
      blending: THREE.CustomBlending, blendEquation: THREE.AddEquation, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor,
    });
    this.quad = new FullScreenQuad(this.mat);
    this._right = new THREE.Vector3(); this._up = new THREE.Vector3();
  }
  /** Pochi campioni (telefono lento, anteprima): l'antialiasing torna a farlo l'MSAA. */
  setSamples(n) {
    this.samples = Math.max(1, Math.round(n));
    const msaa = this.samples <= 4 ? 4 : 0;
    if (this.sampleRT.samples !== msaa) { this.sampleRT.dispose(); this.sampleRT.samples = msaa; }
  }
  setSize(w, h) { this.sampleRT.setSize(w, h); this.W = w; this.H = h; }
  render(renderer, writeBuffer, readBuffer) {
    const { scene, camera, frame } = this;
    const n = frame ? this.samples : 1;
    renderer.setRenderTarget(readBuffer);
    renderer.setClearColor(0x000000, 0);
    renderer.clear();
    const bg = scene.background;
    for (let i = 0; i < n; i++) {
      const [u, v] = R2(i);
      if (frame) {
        // stratified sub-frame time, centred on t, never crossing a cut
        const dt = ((i + 0.5) / n - 0.5) * this.shutter / this.fps;
        const [a, b] = frame.range || [-Infinity, Infinity];
        frame.update(Math.min(b - 1e-4, Math.max(a, frame.t + dt)));
      }
      camera.updateMatrixWorld();
      camera.updateProjectionMatrix();
      const P = camera.projectionMatrix.elements;
      // thin lens: move the eye on the aperture disk, shear the frustum so the focus plane stays put
      const { aperture, focus } = this.dof;
      if (aperture > 0 && n > 1) {
        const [dx, dy] = disk(R2(i + 17)[0], R2(i + 17)[1]).map((x) => x * aperture);
        this._right.setFromMatrixColumn(camera.matrixWorld, 0);
        this._up.setFromMatrixColumn(camera.matrixWorld, 1);
        camera.position.addScaledVector(this._right, dx).addScaledVector(this._up, dy);
        camera.updateMatrixWorld();
        P[8] -= P[0] * dx / focus; P[9] -= P[5] * dy / focus;
      }
      // sub-pixel jitter (box filter over one pixel = antialiasing)
      if (n > 1) { P[8] += (2 * (u - 0.5)) / this.W; P[9] += (2 * (v - 0.5)) / this.H; }
      camera.projectionMatrixInverse.copy(camera.projectionMatrix).invert();
      if (this.onSample) this.onSample(i, n, u, v);
      renderer.setRenderTarget(this.sampleRT);
      renderer.setClearColor(0x000000, 1);
      renderer.clear();
      renderer.render(scene, camera);
      this.mat.uniforms.tDiffuse.value = this.sampleRT.texture;
      this.mat.uniforms.w.value = 1 / n;
      renderer.setRenderTarget(readBuffer);
      const ac = renderer.autoClear; renderer.autoClear = false; // FullScreenQuad uses renderer.render(): would wipe the sum
      this.quad.render(renderer);
      renderer.autoClear = ac;
    }
    scene.background = bg;
    camera.updateProjectionMatrix(); // remove the shear/jitter
    if (frame) frame.update(frame.t); // DOM captions and exposure end exactly at t
  }
  dispose() { this.sampleRT.dispose(); this.mat.dispose(); this.quad.dispose(); }
}

export class FinishPass extends Pass {
  // Finitura "da montaggio": sviluppo colore, vignettatura, grana e transizioni (tutto deterministico).
  constructor({ grain = 0.03, vignette = 0.28, aberration = 0.0012, sat = 1, contrast = 1, scan = 0, bars = 0 } = {}) {
    super();
    const v = (value) => ({ value });
    this.u = { tDiffuse: v(null), seed: v(0), grain: v(grain), vig: v(vignette), ca: v(aberration), sat: v(sat), con: v(contrast), scan: v(scan), bars: v(bars),
      gain: v(1), rgb: v(0), wipe: v(0), mode: v(0), wipeColor: v(new THREE.Color(0, 0, 0)), res: v(new THREE.Vector2(1, 1)), px: v(1) };
    this.mat = new THREE.ShaderMaterial({
      uniforms: this.u,
      vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0.0, 1.0); }',
      fragmentShader: `uniform sampler2D tDiffuse; uniform float seed, grain, vig, ca, sat, con, scan, bars, gain, rgb, wipe, px; uniform int mode; uniform vec3 wipeColor; uniform vec2 res; varying vec2 vUv;
        float h(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
        void main(){
          vec2 uv = vUv;
          if (rgb > 0.) { float b = floor(uv.y * 22.); uv.x += (h(vec2(b, seed)) - .5) * .09 * rgb * step(.55, h(vec2(b * 3.1, seed + 2.))); }
          vec2 d = uv - .5; float r2 = dot(d, d); vec2 s = d * ca * r2 * 4. + vec2(rgb * .012, 0.);
          vec3 c = vec3(texture2D(tDiffuse, uv - s).r, texture2D(tDiffuse, uv).g, texture2D(tDiffuse, uv + s).b) * gain;
          float l = dot(c, vec3(.2126, .7152, .0722));
          c = max(vec3(0.), mix(vec3(l), c, sat)); c = clamp((c - .42) * con + .42, 0., 1.);
          c *= mix(1., smoothstep(.95, .2, r2 * 1.6), vig);
          if (scan > 0.) c *= 1. - scan * (.5 + .5 * sin(vUv.y * res.y / px * 2.1));
          if (wipe > 0.) {                                       // la scena nuova si scopre: 1 = coperta, 0 = libera
            float asp = res.x / res.y, k = 0.;
            if (mode == 1) k = smoothstep(1. - wipe - .004, 1. - wipe + .004, vUv.x * .82 + (1. - vUv.y) * .18);                // pannello che scorre via
            else if (mode == 2) k = smoothstep(-.004, .004, length((vUv - vec2(.5, .55)) * vec2(asp, 1.)) - (1. - wipe) * 1.25);  // iride
            else if (mode == 3) k = step(1. - wipe, 1. - vUv.y);                                                                 // tendina tecnica dall'alto
            else if (mode == 4) { float x = vUv.x + vUv.y * .5; c += wipeColor * exp(-pow((x - (1. - wipe) * 1.7) * 7., 2.)) * .55; }  // riflesso che attraversa
            else k = wipe;
            c = mix(c, wipeColor, k);
          }
          if (bars > 0.) c *= step(bars, vUv.y) * step(vUv.y, 1. - bars);
          vec2 q = floor(vUv * res / px / .5);
          float n = h(q + seed * 17.13) + h(q + seed * 31.7 + 5.) - 1.;
          c += n * grain * (0.35 + 0.65 * sqrt(clamp(1. - l, 0., 1.)));
          gl_FragColor = vec4(c, 1.);
        }`,
      depthTest: false, depthWrite: false,
    });
    this.quad = new FullScreenQuad(this.mat);
  }
  setSize(w, h) { this.u.res.value.set(w, h); this.u.px.value = Math.max(1, h / window.innerHeight); }
  render(renderer, writeBuffer, readBuffer) {
    this.u.tDiffuse.value = readBuffer.texture;
    renderer.setRenderTarget(this.renderToScreen ? null : writeBuffer);
    this.quad.render(renderer);
  }
}

// Deterministic handheld shake: sum of incommensurate sines (smooth, no repetition within a video), radians.
export function shake(t, amp = 0.004, seed = 0) {
  const f = (k, a) => Math.sin(t * k + seed * 1.37 + a);
  return {
    pitch: amp * (0.6 * f(1.13, 0.3) + 0.3 * f(2.71, 1.1) + 0.1 * f(6.1, 2.0)),
    yaw: amp * (0.6 * f(0.87, 2.2) + 0.3 * f(2.33, 0.7) + 0.1 * f(5.3, 1.6)),
    roll: amp * 0.5 * (0.7 * f(0.61, 0.9) + 0.3 * f(1.9, 2.8)),
  };
}
