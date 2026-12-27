// Il mondo a colori dei video, parente stretto delle copertine: fondo vivo che cambia a ogni atto, raggi o cerchi che si muovono, forme 3D dello stesso colore,
// una parete che prende l'ombra. Sta dietro al soggetto e non entra mai nei conti (userData.fondo): chi guarda la mappa dei pixel non lo vede.
import { THREE, clamp01, ease } from './spiega.js';
// a = bordo, b = centro, f = le forme, s = la parola forte dei sottotitoli. Colori pieni ma non chiari: le scritte bianche si devono leggere.
export const MONDI = {
  viola: { a: '#23106b', b: '#7a3df0', f: '#8d55ff', s: '#ffd21f' }, blu: { a: '#06226e', b: '#1f74f2', f: '#3d8dff', s: '#ffd21f' }, corallo: { a: '#7d1430', b: '#f2503f', f: '#ff6d58', s: '#ffe45c' },
  verde: { a: '#02453f', b: '#0fa37d', f: '#22bd94', s: '#ffe45c' }, magenta: { a: '#560b58', b: '#d930a0', f: '#ee4cb8', s: '#ffe45c' }, ambra: { a: '#7a2c05', b: '#e87f12', f: '#f79a34', s: '#fff27a' }, petrolio: { a: '#04304a', b: '#0b8fae', f: '#21abc9', s: '#ffd21f' },
};
/** Il soggetto acceso ha la tinta del video: il fondo sta sempre dall'altra parte dei colori. */
const PER_TINTA = { arancio: ['blu', 'viola', 'petrolio', 'verde'], rosso: ['petrolio', 'blu', 'viola', 'verde'], giallo: ['viola', 'blu', 'magenta', 'petrolio'], verde: ['viola', 'blu', 'magenta', 'corallo'], ciano: ['magenta', 'viola', 'corallo', 'ambra'], viola: ['verde', 'ambra', 'petrolio', 'corallo'] };
export function mondoDi(tinta, seme, atto) { const L = PER_TINTA[tinta] || PER_TINTA.arancio, i = (seme >>> 3) % L.length; return { ...MONDI[L[(i + atto) % L.length]], motivo: ((seme >>> 7) + atto) % 3 }; }

const FRAG = `varying vec2 q;uniform vec3 uA,uB,uF;uniform float uT,uM,uH,uC;
float h1(float n){return fract(sin(n*127.1)*43758.5453);}
void main(){vec2 p=(q-vec2(.0,.02))*vec2(1.,uH);float r=length(p*vec2(1.,.72));vec3 c=mix(uB,uA,smoothstep(.05,1.45,r));
float a=atan(p.y,p.x),k=0.;
if(uM<.5){float n=9.,s=abs(fract((a+uT*.10)/6.2831853*n)-.5)*2.,w=fwidth(a)*n/6.28*2.+.012;k=smoothstep(.5-w,.5+w,s)*smoothstep(.12,.7,r)*.17;}
else if(uM<1.5){float s=fract(r*2.3-uT*.16),w=.02;k=(smoothstep(.0,w,s)-smoothstep(.5,.5+w,s))*.13*smoothstep(1.7,.2,r);}
else{vec2 g=p*7.+vec2(uT*.22,uT*.13),i=fract(g)-.5;i.x=fract(g.x+.5*mod(floor(g.y),2.))-.5;float R=.08+.20*smoothstep(.2,1.7,r);k=smoothstep(R+.03,R-.03,length(i))*.20;}
c=mix(c,uF*1.15,k);c+=uB*.35*exp(-r*r*2.6);
float o=uC*2.6;c+=uF*.8*exp(-pow((r-o)*5.,2.))*(1.-smoothstep(.0,1.,uC));
gl_FragColor=vec4(c*uK_,1.);}`;
export function preparaMondo(E) {
  const { scene } = E, u = { uA: { value: new THREE.Color() }, uB: { value: new THREE.Color() }, uF: { value: new THREE.Color() }, uT: { value: 0 }, uM: { value: 0 }, uH: { value: 1.78 }, uC: { value: 1 } };
  const quadro = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({ uniforms: u, depthTest: false, depthWrite: false, vertexShader: 'varying vec2 q;void main(){q=position.xy;gl_Position=vec4(position.xy,1.,1.);}', fragmentShader: FRAG.replace('uK_', '1.0') }));
  quadro.frustumCulled = false; quadro.renderOrder = -1000; quadro.userData.fondo = 1;
  // forme dello stesso colore del fondo: danno profondita' e movimento senza rubare l'occhio
  const mat = new THREE.MeshStandardMaterial({ roughness: 0.42, metalness: 0 }), GEO = [new THREE.SphereGeometry(1, 40, 28), new THREE.TorusGeometry(0.8, 0.32, 24, 56), new THREE.CapsuleGeometry(0.48, 1.0, 10, 28), new THREE.IcosahedronGeometry(1, 0)];
  const forme = new THREE.Group(), POSTI = [[-0.92, 0.80, 0.17], [0.95, 0.66, 0.12], [-1.02, -0.30, 0.13], [1.02, -0.12, 0.09], [0.86, -0.80, 0.19], [-0.72, -0.90, 0.11], [0.35, 0.95, 0.08], [-0.98, 0.28, 0.07]];
  POSTI.forEach((p, i) => { const m = new THREE.Mesh(GEO[i % 4], mat); m.userData.fondo = 1; m.castShadow = m.receiveShadow = false; m.renderOrder = -900; forme.add(m); });
  // la parete: prende solo l'ombra del soggetto, cosi' non galleggia nel nulla
  const parete = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.ShadowMaterial({ opacity: 0.3, depthWrite: false })); parete.receiveShadow = true; parete.userData.fondo = 1; parete.renderOrder = -800;
  const g = new THREE.Group(); g.add(quadro, forme, parete); g.visible = false; scene.add(g);
  const av = new THREE.Vector3(), de = new THREE.Vector3(), su = new THREE.Vector3();
  E.mondo = {
    spegni() { g.visible = false; },
    /** m = mondoDi(...), t = secondi, ta = secondi dal cambio di atto, c = la camera adesso */
    accendi(m, t, ta, c, seme) {
      const cam = E.cam; g.visible = true; u.uA.value.set(m.a); u.uB.value.set(m.b); u.uF.value.set(m.f); mat.color.set(m.f).multiplyScalar(0.82); u.uM.value = m.motivo; u.uT.value = t; u.uC.value = clamp01(ta / 0.9); u.uH.value = 1 / cam.aspect;
      cam.getWorldDirection(av); de.setFromMatrixColumn(cam.matrixWorld, 0); su.setFromMatrixColumn(cam.matrixWorld, 1); const Z = c.d * 1.75, alto = Math.tan(cam.fov * Math.PI / 360) * Z, largo = alto * cam.aspect;
      forme.children.forEach((o, i) => { const [x, y, r] = POSTI[i], f = seme % 7 + i * 1.7, e = ease.outBack ? ease.outBack(clamp01((ta - i * 0.03) / 0.5)) : ease.outCubic(clamp01((ta - i * 0.03) / 0.5)); o.position.copy(cam.position).addScaledVector(av, Z * (1 + 0.1 * Math.sin(f))).addScaledVector(de, (x + 0.05 * Math.sin(t * 0.5 + f)) * largo).addScaledVector(su, (y + 0.035 * Math.cos(t * 0.62 + f * 1.3)) * alto); o.scale.setScalar(Math.max(1e-4, r * alto * 0.62 * e)); o.rotation.set(t * 0.22 + f, t * 0.31 + f * 2, f); });
      parete.position.copy(cam.position).addScaledVector(av, c.d * 1.2); parete.quaternion.copy(cam.quaternion); parete.scale.setScalar(c.d * 1.6);
    },
    libera() { scene.remove(g); quadro.geometry.dispose(); quadro.material.dispose(); GEO.forEach((x) => x.dispose()); mat.dispose(); parete.geometry.dispose(); parete.material.dispose(); },
  };
  return E;
}
