// "Scienza spiegata", parte 1: materiali con rilievo e colore calcolati, tagli, dissolvenze, vetro, geometrie di servizio.
// Tutto nasce in codice (nessuna immagine scaricata) ed e' una funzione pura del tempo.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
export { THREE, mergeGeometries };

export const RUMORE = `
float h31(vec3 p){p=fract(p*.1031);p+=dot(p,p.zyx+31.32);return fract((p.x+p.y)*p.z);}
float h21(vec2 p){vec3 q=fract(vec3(p.xyx)*.1031);q+=dot(q,q.yzx+33.33);return fract((q.x+q.y)*q.z);}
float vn(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);vec2 e=vec2(0.,1.);
 return mix(mix(mix(h31(i),h31(i+e.yxx),f.x),mix(h31(i+e.xyx),h31(i+e.yyx),f.x),f.y),mix(mix(h31(i+e.xxy),h31(i+e.yxy),f.x),mix(h31(i+e.xyy),h31(i+e.yyy),f.x),f.y),f.z);}
float fbm(vec3 p){float a=.5,s=0.;for(int i=0;i<4;i++){s+=a*vn(p);p=p*2.03+7.1;a*=.5;}return s;}
vec3 vor(vec2 p){vec2 i=floor(p),f=fract(p);float a=9.,b=9.,id=0.;for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){vec2 g=vec2(x,y),c=i+g;vec2 o=vec2(h21(c),h21(c+57.3));float d=length(g+o-f);if(d<a){b=a;a=d;id=h21(c+9.7);}else if(d<b)b=d;}return vec3(a,b,id);}
`;
let serie = 0; const SENZA = { value: 1e9 };
/**
 * Materiale fisico con codice GLSL breve. Il codice puo' cambiare: col (colore), alt (rilievo, in unita' dell'oggetto), rug (ruvidita'), luce (emissione), alfa.
 * Ha a disposizione: vP posizione locale, vO normale locale, vU uv, vA attributo libero `aux`, uT tempo, e i rumori vn/fbm/vor.
 *  intero: non si dissolve mai: senza scarti la scheda salta da sola i punti coperti.
 *  svelto: il rilievo si legge dai punti vicini invece di rifare il conto tre volte (il testo e' quanto vale, in GLSL).
 *  taglio: 'z' toglie cio' che sta davanti a uZ, 'spicchio' toglie uno spicchio di ampiezza uA attorno all'asse y.  vetro: trasparente con bordi pieni.  sss: luce che passa sotto la superficie.
 */
export function creaM(liv) {
  return (o = {}) => {
    const vetro = o.vetro !== undefined, alfa = vetro || o.alfa !== undefined;
    const m = new THREE.MeshPhysicalMaterial({ color: o.c ?? '#ffffff', roughness: o.r ?? 0.5, metalness: o.m ?? 0, envMapIntensity: o.env ?? 1, side: o.lati === 2 || o.taglio ? THREE.DoubleSide : o.lati === -1 ? THREE.BackSide : THREE.FrontSide });
    if (o.spec !== undefined) m.specularIntensity = o.spec;
    if (o.lacca) { m.clearcoat = o.lacca; m.clearcoatRoughness = o.laccaR ?? 0.12; }
    if (o.irid) { m.iridescence = 1; m.iridescenceIOR = 1.35; m.iridescenceThicknessRange = [120, 480]; }
    if (alfa) { m.transparent = true; m.opacity = o.alfa ?? 1; m.depthWrite = o.scrive ?? false; }
    if (o.vivi) m.vertexColors = true;
    if (o.somma) { m.transparent = true; m.blending = THREE.AdditiveBlending; m.depthWrite = false; }
    const defs = { ...(o.aux ? { AUX: 1 } : {}), ...(o.taglio === 'z' ? { TZ: 1 } : {}), ...(o.taglio === 'spicchio' ? { TA: 1 } : {}), ...(o.taglio === 'x' ? { TX: 1 } : {}) }; m.defines = { ...m.defines, ...defs };
    const extra = o.u || {}, testa = Object.keys(extra).map((k) => { const v = extra[k].value; return `uniform ${typeof v === 'number' ? 'float' : v.isTexture ? 'sampler2D' : v.isColor || v.isVector3 ? 'vec3' : v.isVector2 ? 'vec2' : 'vec4'} ${k};`; }).join('');
    const sss = o.sss ? new THREE.Color(o.sss) : null, v3 = (c) => `vec3(${c.r.toFixed(4)},${c.g.toFixed(4)},${c.b.toFixed(4)})`;
    const ril = Boolean(o.glsl && /\balt\s*[-+*]?=/.test(o.glsl)), deforma = o.vert || '';
    const frag = `#include <common>
varying vec3 vP,vO;varying vec2 vU;varying float vA,vS;varying vec3 vII;uniform float uT,uDis,uSeme,uZ,uA,uX;${testa}${RUMORE}${o.funz || ''}
${o.glsl ? `void sup(vec3 vP,vec2 vU,inout vec3 col,inout float alt,inout float rug,inout vec3 luce,inout float alfa){${o.glsl}}` : ''}
float IG(vec2 p){return fract(52.9829189*fract(dot(p,vec2(.06711056,.00583715))));}
vec3 rilievo(vec3 sp,vec3 n,vec2 dh){vec3 a=dFdx(sp),b=dFdy(sp),r1=cross(b,n),r2=cross(n,a);float d=dot(a,r1);d*=float(gl_FrontFacing)*2.-1.;vec3 g=sign(d)*(dh.x*r1+dh.y*r2);return normalize(abs(d)*n-g);}`;
    m.onBeforeCompile = (sh) => {
      Object.assign(sh.uniforms, { uT: liv.uT, uDis: liv.uDis, uSeme: liv.uSeme, uZ: liv.uZ, uA: liv.uA, uX: liv.uX || SENZA }, extra);
      sh.vertexShader = sh.vertexShader.replace('#include <common>', `#include <common>
varying vec3 vP,vO;varying vec2 vU;varying float vA,vS;varying vec3 vII;uniform float uT;${testa}
#ifdef AUX
attribute float aux;
#endif
${o.vert ? RUMORE : ''}`).replace('#include <beginnormal_vertex>', `#include <beginnormal_vertex>
vO=normal;vP=position;vU=uv;vA=0.;vII=vec3(0.);
#ifdef AUX
vA=aux;
#endif
vS=length(modelMatrix[0].xyz);
#ifdef USE_INSTANCING
vS*=length(instanceMatrix[1].xyz);vII=instanceMatrix[3].xyz;
#endif`).replace('#include <begin_vertex>', `#include <begin_vertex>
${deforma}`);
      sh.fragmentShader = sh.fragmentShader.replace('#include <common>', frag).replace('#include <color_fragment>', `#include <color_fragment>
${o.intero ? '' : 'if(uDis<.999&&fract(IG(gl_FragCoord.xy)+uSeme)>=uDis)discard;'}
#ifdef TZ
if(vP.z>uZ)discard;
#endif
#ifdef TA
if(abs(atan(vP.x,vP.z))<uA)discard;
#endif
#ifdef TX
if(vP.x>uX)discard;
#endif
vec3 col=diffuseColor.rgb,luce=vec3(0.);float alt=0.,rug=roughness,alfa=diffuseColor.a;
${o.glsl ? 'sup(vP,vU,col,alt,rug,luce,alfa);' : ''}${ril && o.svelto ? 'vec2 dAlt=vec2(dFdx(alt),dFdy(alt));{float mA=length(fwidth(vP))*.9;dAlt=clamp(dAlt,-mA,mA)*' + o.svelto + ';}' : ril ? `vec2 dAlt=vec2(0.);{vec3 c2=vec3(0.),l2=vec3(0.);float a1=0.,a2=0.,r2=0.,f2=1.;sup(vP+dFdx(vP),vU+dFdx(vU),c2,a1,r2,l2,f2);sup(vP+dFdy(vP),vU+dFdy(vU),c2,a2,r2,l2,f2);dAlt=vec2(a1,a2)-alt;}` : ''}
diffuseColor=vec4(col,alfa);`)
        .replace('#include <roughnessmap_fragment>', 'float roughnessFactor=clamp(rug,.03,1.);')
        .replace('#include <normal_fragment_maps>', ril ? 'normal=rilievo(-vViewPosition,normal,dAlt*vS*' + (o.rilK ?? 0.5).toFixed(2) + ');' : '')
        .replace('#include <clearcoat_normal_fragment_begin>', '#include <clearcoat_normal_fragment_begin>\n#ifdef USE_CLEARCOAT\nclearcoatNormal=normalize(mix(nonPerturbedNormal,normal,' + (o.laccaN ?? 0.55).toFixed(2) + '));\n#endif')
        .replace('#include <emissivemap_fragment>', 'totalEmissiveRadiance+=luce;')
        // la seconda luce (cupola) fa solo ombra morbida: niente riflesso tondo, che sul vetro sembrerebbe una lampadina
        .replace('#include <lights_fragment_begin>', THREE.ShaderChunk.lights_fragment_begin.replace(/(NUM_DIR_LIGHTS; i \+\+ \) \{[\s\S]*?)(RE_Direct\( directLight[^;]*;)/, `$1
#if UNROLLED_LOOP_INDEX == 1
 vec3 spP=reflectedLight.directSpecular;
 #ifdef USE_CLEARCOAT
 vec3 spC=clearcoatSpecularDirect;
 #endif
#endif
 $2
#if UNROLLED_LOOP_INDEX == 1
 reflectedLight.directSpecular=spP;
 #ifdef USE_CLEARCOAT
 clearcoatSpecularDirect=spC;
 #endif
#endif
`))
        .replace('#include <lights_physical_fragment>', `#include <lights_physical_fragment>
{vec3 du=dFdx(normal),dv=dFdy(normal);float q=min(.5*(dot(du,du)+dot(dv,dv)),.22);material.roughness=clamp(pow(pow(material.roughness,4.)+q,.25),.045,1.);
#ifdef USE_CLEARCOAT
vec3 cu=dFdx(clearcoatNormal),cv=dFdy(clearcoatNormal);float qc=min(.5*(dot(cu,cu)+dot(cv,cv)),.22);material.clearcoatRoughness=clamp(pow(pow(material.clearcoatRoughness,4.)+qc,.25),.045,1.);
#endif
}`)
        .replace('#include <opaque_fragment>', `
${sss ? `{vec3 nn=normal;float nv=1.-abs(dot(nn,normalize(vViewPosition)));
#if NUM_DIR_LIGHTS > 0
float dl=dot(nn,directionalLights[0].direction);outgoingLight+=${v3(sss)}*(.12+.88*diffuseColor.rgb)*(max(0.,(dl+.75)/1.75)*.42*(1.-max(dl,0.))+pow(nv,3.)*.5)*${((o.sssK ?? 1) * 0.25).toFixed(3)}*directionalLights[0].color*.32;
#endif
}` : ''}
${vetro ? `{vec3 V=normalize(vViewPosition);float nv=1.-abs(dot(normal,V));float a0=${(+o.vetro).toFixed(3)};
#ifdef USE_ENVMAP
vec3 rd=inverseTransformDirection(refract(-V,faceforward(normal,-V,normal),${(o.ior ?? 0.78).toFixed(2)}),viewMatrix);outgoingLight+=textureCubeUV(envMap,rd,.08).rgb*diffuseColor.rgb*${(o.rifra ?? 0.35).toFixed(2)};
#endif
diffuseColor.a=clamp(alfa*mix(a0,${(o.vetroMax ?? 0.92).toFixed(2)},pow(nv,2.2))+dot(reflectedLight.directSpecular+reflectedLight.indirectSpecular,vec3(.35)),0.,1.);}` : ''}
${o.fine || ''}
outgoingLight*=smoothstep(0.,.45,uDis);
#include <opaque_fragment>`);
    };
    const id = JSON.stringify([o.glsl, o.funz, o.vert, o.vetro, o.vetroMax, o.sss, o.sssK, o.fine, o.ior, o.rifra, o.laccaN, o.rilK, o.svelto, o.intero, Object.keys(defs), testa]); m.customProgramCacheKey = () => id;
    m.name = 'sc' + (++serie);
    if (o.glsl2) m.userData.glsl2 = o.glsl2;
    return m;
  };
}
/** Ombra coerente con i tagli: senza questo la parte tolta farebbe ancora ombra. */
export function ombraTagliata(liv, modo) {
  const d = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking, side: THREE.DoubleSide });
  d.onBeforeCompile = (sh) => { sh.uniforms.uZ = liv.uZ; sh.uniforms.uA = liv.uA; sh.vertexShader = sh.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vP;').replace('#include <begin_vertex>', '#include <begin_vertex>\nvP=position;');
    sh.fragmentShader = sh.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec3 vP;uniform float uZ,uA;').replace('#include <map_fragment>', modo === 'z' ? 'if(vP.z>uZ)discard;' : 'if(abs(atan(vP.x,vP.z))<uA)discard;'); };
  d.customProgramCacheKey = () => 'ombra' + modo; return d;
}

// ---------------------------------------------------------------- geometrie di servizio
export const V = (x = 0, y = 0, z = 0) => new THREE.Vector3(x, y, z);
export function maglia(geo, mat, { cast = true, riceve = true, ordine = 0 } = {}) { const m = new THREE.Mesh(geo, mat); m.castShadow = cast; m.receiveShadow = riceve; m.renderOrder = ordine; return m; }
export function sposta(geo, fn) { const p = geo.attributes.position, v = V(); for (let i = 0; i < p.count; i++) { v.fromBufferAttribute(p, i); fn(v, i); p.setXYZ(i, v.x, v.y, v.z); } p.needsUpdate = true; geo.computeVertexNormals(); return geo; }
const DM = new THREE.Object3D(), DC = new THREE.Color(), SU = V(0, 1, 0), DV = V();
/** Istanze: fn(i, o, c) mette posizione, rotazione, scala in `o` e il colore in `c`. */
export function istanze(geo, mat, n, fn, op = {}) {
  const m = new THREE.InstancedMesh(geo, mat, Math.max(1, n)); m.count = n; m.castShadow = op.cast ?? true; m.receiveShadow = op.riceve ?? true; m.frustumCulled = false; m.renderOrder = op.ordine || 0;
  m.userData.poni = (f, colori) => { for (let i = 0; i < m.count; i++) { DM.position.set(0, 0, 0); DM.rotation.set(0, 0, 0); DM.scale.set(1, 1, 1); f(i, DM, DC); DM.updateMatrix(); m.setMatrixAt(i, DM.matrix); if (colori) m.setColorAt(i, DC); } m.instanceMatrix.needsUpdate = true; if (colori && m.instanceColor) m.instanceColor.needsUpdate = true; };
  m.userData.poni(fn, op.colori ?? true); geo.addEventListener('dispose', () => m.dispose()); return m;
}
/** Teca di vetro: spigoli sottili e pareti quasi invisibili. */
export function teca(K, W, H, Z) {
  const g = new THREE.Group(), v = maglia(new THREE.BoxGeometry(W * 2, H * 2, Z * 2), K.M({ c: '#dcecff', r: 0.04, vetro: 0.03, vetroMax: 0.16, rifra: 0.05, spec: 0.3 }), { cast: false, riceve: false, ordine: 5 }), m = K.M({ c: '#eaf4ff', r: 0.12, lacca: 1, glsl: 'luce=vec3(.04,.05,.06);' }), P = []; g.add(v);
  for (const a of [-1, 1]) for (const b of [-1, 1]) P.push([V(a * W, -H, b * Z), V(a * W, H, b * Z)], [V(-W, a * H, b * Z), V(W, a * H, b * Z)], [V(a * W, b * H, -Z), V(a * W, b * H, Z)]); g.add(istanze(cilindro(10), m, P.length, (i, o) => { asta(o, P[i][0], P[i][1], 0.016); }, { colori: false, riceve: false })); return g;
}
/** Mette `o` come un'asta dal punto a al punto b (geometria alta 1 lungo y, centrata). */
export function asta(o, a, b, r) { DV.subVectors(b, a); const l = DV.length() || 1e-6; o.position.addVectors(a, b).multiplyScalar(0.5); o.quaternion.setFromUnitVectors(SU, DV.divideScalar(l)); o.scale.set(r, l, r); }
export const palla = (a = 32, b = 20) => new THREE.SphereGeometry(1, a, b);
export const cilindro = (n = 12) => new THREE.CylinderGeometry(1, 1, 1, n, 1);
/** Tubo lungo una curva con raggio variabile r(t). */
export function tubo(punti, r, seg = 60, lati = 10, chiuso = false) {
  const c = new THREE.CatmullRomCurve3(punti, chiuso), g = new THREE.TubeGeometry(c, seg, 1, lati, chiuso), p = g.attributes.position, q = V(), v = V(), f = typeof r === 'function' ? r : () => r;
  for (let i = 0; i <= seg; i++) { c.getPointAt(Math.min(1, i / seg), q); const k = f(i / seg); for (let j = 0; j <= lati; j++) { const n = i * (lati + 1) + j; v.fromBufferAttribute(p, n).sub(q).multiplyScalar(k).add(q); p.setXYZ(n, v.x, v.y, v.z); } }
  g.computeVertexNormals(); return g;
}
/** Superficie da una funzione (u,v 0..1) -> Vector3; `aux` facoltativo per i materiali. */
export function superficie(fn, nu, nv, aux) {
  const g = new THREE.PlaneGeometry(1, 1, nu, nv), p = g.attributes.position, uv = g.attributes.uv, a = aux ? new Float32Array(p.count) : null, v = V();
  for (let i = 0; i < p.count; i++) { const x = uv.getX(i), y = uv.getY(i); fn(x, y, v); p.setXYZ(i, v.x, v.y, v.z); if (a) a[i] = aux(x, y); }
  if (a) g.setAttribute('aux', new THREE.BufferAttribute(a, 1)); g.computeVertexNormals(); return g;
}
/** Rumore liscio su CPU, stesso risultato ovunque: serve a deformare le forme. */
const hC = (x, y, z) => { let h = Math.imul(x | 0, 374761393) ^ Math.imul(y | 0, 668265263) ^ Math.imul(z | 0, 1440662683); h = Math.imul(h ^ (h >>> 13), 1274126177); return ((h ^ (h >>> 16)) >>> 0) / 4294967296; };
export function rumore(x, y, z) { const i = Math.floor(x), j = Math.floor(y), k = Math.floor(z), s = (t) => t * t * (3 - 2 * t), a = s(x - i), b = s(y - j), c = s(z - k), l = (p, q, t) => p + (q - p) * t;
  return l(l(l(hC(i, j, k), hC(i + 1, j, k), a), l(hC(i, j + 1, k), hC(i + 1, j + 1, k), a), b), l(l(hC(i, j, k + 1), hC(i + 1, j, k + 1), a), l(hC(i, j + 1, k + 1), hC(i + 1, j + 1, k + 1), a), b), c) * 2 - 1; }
/** Alone luminoso morbido, sempre rivolto alla camera (vale anche per gli stili senza bagliore). */
export function alone(col, r, k = 1) {
  const m = new THREE.SpriteMaterial({ color: col, transparent: true, blending: THREE.AdditiveBlending, depthWrite: false, opacity: k }); m.onBeforeCompile = (sh) => { sh.fragmentShader = sh.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec2 vQ;').replace('#include <opaque_fragment>', 'float d=length(vQ-.5)*2.;outgoingLight*=pow(max(0.,1.-d),2.6);diffuseColor.a=opacity;\n#include <opaque_fragment>'); sh.vertexShader = sh.vertexShader.replace('#include <common>', '#include <common>\nvarying vec2 vQ;').replace('void main() {', 'void main() {\nvQ=uv;'); };
  m.customProgramCacheKey = () => 'alone'; const s = new THREE.Sprite(m); s.scale.setScalar(r * 2); return s;
}
