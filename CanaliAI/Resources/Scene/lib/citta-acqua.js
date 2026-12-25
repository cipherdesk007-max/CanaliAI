// Acqua: onde calcolate, riflesso del cielo, colore che cambia con la profondita' e con lo sguardo. Mare, fiume, canale, lago.
import * as THREE from 'three';
import { NEBBIA } from './citta-materia.js';

/** opz: {w, d, x, y, z, onda (0-1), colore, fondo, seg, geo}. Il riflesso usa il cielo analitico (orizzonte e zenit), non una seconda passata. */
export function acqua(U, { w = 100, d = 100, x = 0, y = 0, z = 0, onda = 0.3, colore = '#2d6672', fondo = '#0f2f3a', geo = null, seg = 1, scia = null, buco = null } = {}) {
  const m = new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: 0.06, metalness: 0, fog: false }), u = { uCol: { value: new THREE.Color(colore) }, uFondo: { value: new THREE.Color(fondo) }, uOnda: { value: onda }, uBuco: { value: new THREE.Vector2(...(buco || [0, 0])) }, uScia: { value: scia || new THREE.Vector4(0, 0, 0, 0) } };
  m.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, U, u);
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vW;').replace('#include <project_vertex>', '#include <project_vertex>\nvW = (modelMatrix * vec4(transformed, 1.)).xyz;');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', `#include <common>\nvarying vec3 vW; uniform float uT, uOnda, uBagnato; uniform vec3 uCol, uFondo; uniform vec4 uScia; uniform vec2 uBuco;\n${NEBBIA}
      float ha(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
      float ru(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(ha(i), ha(i + vec2(1., 0.)), f.x), mix(ha(i + vec2(0., 1.)), ha(i + 1.), f.x), f.y); }
      float mare(vec2 p, float k){ float a = 0.; p *= mat2(.8, .6, -.6, .8); a += ru(p * .06 + uT * vec2(.05, .03)) * 1.7; a += ru(p * .19 - uT * vec2(.11, -.06)) * .8; a += (1. - abs(2. * ru(p * .43 + uT * vec2(.2, .12)) - 1.)) * .36; a += (1. - abs(2. * ru(p * 1.1 - uT * vec2(.3, .22)) - 1.)) * .15 * k; a += ru(p * 3.1 + uT * vec2(.5, -.4)) * .05 * k; return a; }`)
      .replace('#include <clipping_planes_fragment>', 'if (uBuco.x > 0. && pow(abs(vW.x) / uBuco.x, 7.) + pow(vW.z / uBuco.y, 2.) < .93) discard;').replace('#include <normal_fragment_maps>', `float dw = length(cameraPosition - vW), px = max(fwidth(vW.x), fwidth(vW.z)), kk = 1. - smoothstep(.1, .8, px), e = max(.06, px); vec2 P = vW.xz; float h0 = mare(P, kk), hx = mare(P + vec2(e, 0.), kk), hz = mare(P + vec2(0., e), kk);
        float am = uOnda * mix(1., .35, smoothstep(.3, 4., px)); vec3 nw = normalize(vec3(-(hx - h0) / e * am, 1., -(hz - h0) / e * am)); normal = normalize((viewMatrix * vec4(nw, 0.)).xyz);
        float schiuma = 0.; if (uScia.z > 0.) { vec2 q = vW.xz - uScia.xy; float dietro = -q.x; float lar = uScia.w + max(0., dietro) * .16; float bordo = abs(abs(q.y) - lar * .9); schiuma = smoothstep(uScia.z, 0., dietro) * step(0., dietro + 4.) * (smoothstep(lar * .42, 0., bordo) * .8 + smoothstep(uScia.w * 1.1, 0., abs(q.y)) * .8) * smoothstep(.3, .75, ru(vW.xz * .7 + uT * .4) * .6 + ru(vW.xz * 2.3) * .5); }
        schiuma += smoothstep(1.5, 1.95, h0 * .62) * smoothstep(.45, .8, uOnda) * smoothstep(.45, .8, ru(P * 1.7 + uT * .2)) * .8;
        float vis = clamp(dot(normalize(cameraPosition - vW), nw), 0., 1.); diffuseColor.rgb = mix(uCol * (.85 + .25 * (h0 - 1.2)), uFondo, pow(vis, .7)); diffuseColor.rgb = mix(diffuseColor.rgb, vec3(.86, .9, .92), clamp(schiuma, 0., .92)); roughnessFactor = mix(mix(.07, .24, smoothstep(.05, 3., px)), .7, clamp(schiuma, 0., 1.));`)
      .replace('#include <fog_fragment>', 'gl_FragColor.rgb = conNebbia(gl_FragColor.rgb, vW);');
  };
  m.customProgramCacheKey = () => 'luogo-acqua'; const g = new THREE.Mesh(geo || new THREE.PlaneGeometry(w, d, seg, seg).rotateX(-Math.PI / 2), m); g.position.set(x, y, z); g.receiveShadow = true; g.userData.u = u; return g;
}
