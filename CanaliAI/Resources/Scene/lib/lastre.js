// Costruttore generale "lastre": N lastre parallele con spessori, distanze, foro, telaio, pressione, brina, graffio, crepa e rottura.
// Vale per finestrini, vetri doppi, schermi, blindature, strati di un materiale. Unita': centimetri. +z = dentro, -z = fuori.
//   creaLastre(liv, spec) -> { gruppo, strati, ancore, posa(stato), eventi, misura }
// Lo stato e' un oggetto semplice: a parita' di stato l'immagine e' la stessa (nessuna memoria fra un fotogramma e l'altro).
import { THREE, creaM, V } from './scienza-mat.js';
import { clamp01, lerp, ease, smoothstep } from './math.js';

export const FORTE = '#ff5a12'; // l'unico colore forte: la spinta dell'aria
const U = (value) => ({ value }), F = (x) => Number(x).toFixed(4);
/** Il colore forte e' un valore: gli shader sono scritti in arancio, qui i loro arancioni diventano la tinta chiesta (stessa luce, stessa quantita' di bianco). */
export function tinge(hex) {
  if (!hex || hex.toLowerCase() === FORTE) return { glsl: (s) => s, hex: (h) => h }; const c = new THREE.Color(hex), m = Math.max(c.r, c.g, c.b), T = [c.r / m, c.g / m, c.b / m], conv = (r, g, b) => { const w = Math.min(0.75, Math.max(0, b / r) + Math.max(0, g / r - 0.12) * 0.5); return T.map((x) => r * (x + (1 - x) * w)); };
  return { glsl: (s) => s && s.replace(/vec3\((1\.|\.\d+),(\.\d+),(\.\d+)\)/g, (q, r, g, b) => (+r >= 0.6 && +g <= 0.62 && +b <= 0.3 ? `vec3(${conv(+r, +g, +b).map((x) => x.toFixed(4)).join(',')})` : q)), hex: () => hex };
}

/** Bordo della lastra: rettangolo dagli angoli tondi continui (superellisse). n = 2 ellisse, 8 quasi rettangolo. */
export function bordo({ w, h, n = 3.4 }, seg = 176) {
  const P = []; for (let i = 0; i < seg; i++) { const a = (i / seg) * Math.PI * 2, c = Math.cos(a), s = Math.sin(a); P.push([(w / 2) * Math.sign(c) * Math.abs(c) ** (2 / n), (h / 2) * Math.sign(s) * Math.abs(s) ** (2 / n)]); }
  // ricampiona a passo costante: niente triangoli lunghi negli angoli
  const L = [0]; for (let i = 0; i < seg; i++) { const a = P[i], b = P[(i + 1) % seg]; L.push(L[i] + Math.hypot(b[0] - a[0], b[1] - a[1])); } const Q = []; let j = 0;
  for (let i = 0; i < seg; i++) { const x = (i / seg) * L[seg]; while (L[j + 1] < x) j++; const f = (x - L[j]) / (L[j + 1] - L[j] || 1), a = P[j], b = P[(j + 1) % seg]; Q.push([lerp(a[0], b[0], f), lerp(a[1], b[1], f)]); }
  return Q.map((p, i) => { const a = Q[(i + seg - 1) % seg], b = Q[(i + 1) % seg], dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy) || 1; return { x: p[0], y: p[1], nx: dy / l, ny: -dx / l }; });
}
/** Solido ottenuto facendo correre un profilo [d, z, morbido] lungo il bordo: guarnizioni, telai, svasature, pareti. d = quanto sta fuori dal bordo. */
export function corri(forma, profilo, { chiuso = false, seg = 176, passi = 0 } = {}) {
  const B = bordo(forma, seg); let P = profilo.map(([d, z]) => new THREE.Vector2(d, z)); if (passi) P = new THREE.SplineCurve(P).getPoints(passi); const m = P.length, pos = [], uv = [], idx = [];
  B.concat([B[0]]).forEach((b, i) => { let l = 0; P.forEach((p, k) => { if (k) l += p.distanceTo(P[k - 1]); pos.push(b.x + b.nx * p.x, b.y + b.ny * p.x, p.y); uv.push(i / seg, l); }); });
  for (let i = 0; i < seg; i++) for (let k = 0; k < (chiuso ? m : m - 1); k++) { const a = i * m + k, b = i * m + ((k + 1) % m), c = (i + 1) * m + k, d = (i + 1) * m + ((k + 1) % m); idx.push(a, c, b, b, c, d); }
  const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2)); g.setIndex(idx); g.computeVertexNormals();
  const N = g.attributes.normal; for (let k = 0; k < m; k++) { const a = k, b = seg * m + k, x = N.getX(a) + N.getX(b), y = N.getY(a) + N.getY(b), z = N.getZ(a) + N.getZ(b), l = Math.hypot(x, y, z) || 1; N.setXYZ(a, x / l, y / l, z / l); N.setXYZ(b, x / l, y / l, z / l); } return g;
}
/** Lastra piena con spigoli smussati e, se c'e', un foro vero (smussato anche lui). aux = 1 sui fianchi: li' l'acrilico raccoglie la luce. */
function lastra(forma, s, foro, smusso, seg = 176) {
  const B = bordo(forma, seg), h = s / 2, c = foro || { x: 0, y: 0, r: 0 }, m = Math.min(smusso, h * 0.8), mf = foro ? Math.min(foro.smusso ?? foro.r * 0.22, h * 0.6) : 0, R = [0, 0.004, 0.012, 0.03, 0.07, 0.14, 0.25, 0.4, 0.56, 0.72, 0.86, 0.95, 1], A = 5;
  // giro completo della sezione: fianco del foro, faccia dentro, fianco esterno, faccia fuori
  const giro = []; // { q: 0 foro 1 bordo (posizione lungo il raggio), of, ob (scostamenti), z, nr, nz, fianco }
  if (foro) for (let i = 0; i <= A; i++) { const a = (i / A) * Math.PI / 2; giro.push({ q: 0, o: mf * (1 - Math.cos(a)) * -1 + 0, of: mf - mf * Math.cos(a), z: h - mf + mf * Math.sin(a), nr: -Math.cos(a), nz: Math.sin(a), k: 1 }); }
  R.forEach((r, i) => { if (foro && !i) return; giro.push({ q: r, of: mf * (1 - r), ob: -m * r, z: h, nr: 0, nz: 1, k: 0 }); });
  for (const [dir, sg] of [[1, 1], [-1, -1]]) for (let i = 0; i <= A; i++) { const a = (dir > 0 ? i : A - i) / A * Math.PI / 2; giro.push({ q: 1, ob: -m + m * Math.sin(a), z: sg * (h - m + m * Math.cos(a)), nr: Math.sin(a), nz: sg * Math.cos(a), k: 1 }); }
  [...R].reverse().forEach((r, i) => { if (foro && r === 0) return; giro.push({ q: r, of: mf * (1 - r), ob: -m * r, z: -h, nr: 0, nz: -1, k: 0 }); });
  if (foro) for (let i = 0; i <= A; i++) { const a = (1 - i / A) * Math.PI / 2; giro.push({ q: 0, of: mf - mf * Math.cos(a), z: -(h - mf + mf * Math.sin(a)), nr: -Math.cos(a), nz: -Math.sin(a), k: 1 }); }
  const M = giro.length, pos = [], nor = [], aux = [], uv = [], idx = [];
  for (let i = 0; i <= seg; i++) { const b = B[i % seg], dx = b.x - c.x, dy = b.y - c.y, l = Math.hypot(dx, dy), ux = dx / l, uy = dy / l; for (const p of giro) { const x0 = c.x + ux * (c.r + (p.of || 0)), y0 = c.y + uy * (c.r + (p.of || 0)), x1 = b.x + b.nx * (p.ob || 0), y1 = b.y + b.ny * (p.ob || 0), x = lerp(x0, x1, p.q), y = lerp(y0, y1, p.q), fx = p.q < 0.5 ? ux : b.nx, fy = p.q < 0.5 ? uy : b.ny; pos.push(x, y, p.z); nor.push(fx * p.nr, fy * p.nr, p.nz); aux.push(p.k); uv.push(x, y); } }
  for (let i = 0; i < seg; i++) for (let k = 0; k < M - (foro ? 0 : 1); k++) { const a = i * M + k, b = i * M + ((k + 1) % M), d = (i + 1) * M + k, e = (i + 1) * M + ((k + 1) % M); idx.push(a, b, d, b, e, d); }
  const g = new THREE.BufferGeometry(); for (const [n, d, q] of [['position', pos, 3], ['normal', nor, 3], ['aux', aux, 1], ['uv', uv, 2]]) g.setAttribute(n, new THREE.Float32BufferAttribute(d, q)); g.setIndex(idx); return g;
}
/** Semialtezza della lastra alla distanza x dal centro. */
export const mezzaAltezza = ({ w, h, n = 3.4 }, x) => { const k = Math.min(1, Math.abs((2 * x) / w)); return (h / 2) * (1 - k ** n) ** (1 / n); };

/** Freccia tornita, smussata: lunghezza 1 lungo -z, punta in 0. */
function freccia(seg = 28) {
  const P = [[0, 0], [0.012, 0.004], [0.028, 0.03], [0.226, 0.4], [0.236, 0.43], [0.228, 0.448], [0.21, 0.452], [0.105, 0.44], [0.098, 0.45], [0.095, 0.48], [0.095, 0.95], [0.084, 0.982], [0.05, 1], [0, 1]].map(([r, z]) => new THREE.Vector2(r, z)); const g = new THREE.LatheGeometry(P, seg); g.rotateX(Math.PI / 2); return g;
}

export const STATO0 = { taglio: 1e3, separa: 0, colma: 0, riga: 0, crepa: 0, rotto: 0, fuga: 0, preme: 0, brina: 0, asciuga: 0, vuotaIn: 0, griglia: 0, passaggio: 0, corrente: 0, flette: {}, carico: {}, spento: {}, dentro: 0, fuori: 0, intercap: 0, frecce: {}, nascondi: {}, t: 0 };

/**
 * spec: { forma:{w,h,n}, strati:[{nome, s spessore, dopo distanza alla prossima, tinta, foro:{x,y,r}, z (facoltativa)}], telaio:{guarnizione:true}, centro: nome dello strato a z=0,
 *         aria:{y0,y1 zona disegnata, dentro, fuori}, crepa:{strato,x,y,raggio}, graffio:{strato,punti}, seme }
 */
export function creaLastre(liv, spec, rand) {
  const TT = tinge(spec.tinta), M0 = creaM(liv), M = (o) => M0({ ...o, glsl: TT.glsl(o.glsl) }), forma = spec.forma, gruppo = new THREE.Group(), strati = [], per = {}, foroSu = spec.strati.find((q) => q.foro), foro = foroSu && foroSu.foro;
  // posizioni: dall'interno (+z) all'esterno (-z), con lo strato `centro` a z = 0
  let z = 0; const Z = spec.strati.map((q) => { const c = z - q.s / 2; z -= q.s + (q.dopo || 0); return c; }), z0 = Z[Math.max(0, spec.strati.findIndex((q) => q.nome === spec.centro))];
  const uLuce = U(new THREE.Color(TT.hex(FORTE))), scuro = '#0b0d10';
  const comune = `vec3 fl=vec3(0.);{vec2 q=position.xy/vec2(${F(forma.w / 2)},${F(forma.h / 2)});float a=max(0.,1.-q.x*q.x),b=max(0.,1.-q.y*q.y);`;
  spec.strati.forEach((q, i) => {
    const u = { uFl: U(0), uCar: U(0), uSp: U(0), uRot: U(0), uLato: U(0), uYb: U(spec.crepa ? spec.crepa.y : 0), uOrl: U(0) }, zc = Z[i] - z0, g = new THREE.Group(); g.position.z = zc; gruppo.add(g);
    // flessione e rottura: le due meta' si aprono verso l'esterno come battenti
    const vert = `${comune}transformed.z-=uFl*a*b;objectNormal.xy+=vec2(0.);}if(uLato!=0.){float L=${F(forma.h / 2)};float d=clamp((position.y-uYb)*uLato/L,0.,1.);transformed.z-=uRot*2.6*(1.-d)*(1.-d*.4);transformed.y+=uLato*uRot*.55;}`;
    const rotto = `if(uLato!=0.){float e=uYb+.55*(vn(vec3(vP.xz*vec2(1.6,2.6),3.))-.5)+.22*(vn(vec3(vP.xz*vec2(7.,9.),8.))-.5);if((vP.y-e)*uLato<0.)discard;}`;
    const tinta = new THREE.Color(q.tinta || '#dfe8ee');
    // corpo trasparente: riflesso di taglio, bordo che raccoglie luce, e la spinta che lo colora dall'interno
    const corpoM = M({ c: '#ffffff', r: q.r ?? 0.07, vetro: q.vetro ?? 0.035, vetroMax: 0.5, rifra: 0.1, env: 1, aux: true, taglio: 'x', vert, u, lacca: 0,
      glsl: `${rotto}col=vec3(${F(tinta.r)},${F(tinta.g)},${F(tinta.b)})*(1.-uSp*.6);float bo=vA;alfa=mix(1.,8.,bo);luce+=vec3(${F(tinta.r)},${F(tinta.g)},${F(tinta.b)})*bo*.10*(1.-uSp);luce+=vec3(1.,.105,.006)*uCar*(.30+.80*bo);alfa+=uCar*9.;col=mix(col,vec3(.80,.092,.002),min(1.,uCar*2.2));`, fine: 'diffuseColor.a=min(diffuseColor.a,.93);' });
    corpoM.side = THREE.FrontSide; const geo = lastra(forma, q.s, q.foro, q.smusso ?? Math.min(0.09, q.s * 0.2)); const corpi = [];
    // faccia del taglio: acrilico satinato, piena, con il filo di luce sugli spigoli
    const taglioM = M({ c: '#ffffff', r: 0.34, env: 0.8, lati: 2, vert, u, aux: true,
      glsl: `${rotto}vec2 e=vU;float sp=${F(q.s)};float bd=min(e.x,sp-e.x);col=vec3(${F(0.60 + tinta.r * 0.1)},${F(0.66 + tinta.g * 0.1)},${F(0.72 + tinta.b * 0.1)});col*=.74+.30*smoothstep(0.,sp*.5,bd)+.05*vn(vP*vec3(3.,1.2,30.));col=mix(col,vec3(.30,.33,.37),uSp*.45);float fi=1.-smoothstep(.0,.035,bd);luce+=vec3(.55,.62,.7)*fi*.5*(1.-uSp*.7);float st=.55+.45*smoothstep(sp*.15,sp,e.x);col=mix(col,vec3(.80,.092,.002)*(.70+.35*st),pow(clamp(uCar,0.,1.),.55)*.97);luce+=vec3(1.,.09,.002)*uCar*.10*st;` });
    for (const lato of [0, 1, -1]) { const us = { ...u, uLato: U(lato) }, mk = (m0) => { const m = m0.clone(); m.onBeforeCompile = (sh) => { m0.onBeforeCompile(sh); sh.uniforms.uLato = us.uLato; }; m.customProgramCacheKey = m0.customProgramCacheKey; m.defines = m0.defines; return m; };
      const c = new THREE.Mesh(geo, mk(corpoM)); c.castShadow = false; c.receiveShadow = false; c.renderOrder = 10 + i; const t = new THREE.Mesh(new THREE.BufferGeometry(), mk(taglioM)); t.castShadow = true; t.receiveShadow = true; t.frustumCulled = c.frustumCulled = false; c.userData.tinta = t.userData.tinta = q.nome; c.userData.taglio = 1; g.add(c, t); corpi.push({ lato, c, t }); }
    const S = { nome: q.nome, q, i, z: zc, g, u, corpi, taglio: null }; strati.push(S); per[q.nome] = S;
  });
  /** Faccia del taglio alla quota x: due pezzi se passa dal foro. */
  function facce(S, x) {
    if (S.taglio === x) return; S.taglio = x; const Y = mezzaAltezza(forma, x), h = S.q.s / 2, vis = Math.abs(x) < forma.w / 2, pos = [], nor = [], uv = [], aux = [], idx = [], f = S.q.foro, pezzi = []; if (!vis) { for (const c of S.corpi) c.t.visible = false; return; }
    const d = f ? Math.sqrt(Math.max(0, f.r ** 2 - (x - f.x) ** 2)) : 0; if (d > 0) pezzi.push([-Y, f.y - d, 0, 1], [f.y + d, Y, 1, 0]); else pezzi.push([-Y, Y, 0, 0]);
    for (const [y0, y1, a0, a1] of pezzi) { const n = Math.max(8, Math.round((y1 - y0) / 0.25)), K = 9, base = pos.length / 3; for (let i = 0; i <= n; i++) { const r = Math.min(S.q.smusso ?? 0.09, h * 0.5), y = lerp(y0, y1, i / n), v = Math.min(y - y0, y1 - y); for (let k = 0; k < K; k++) { const zz = lerp(h, -h, k / (K - 1)); pos.push(x + 0.0005, y, zz); nor.push(1, 0, 0); uv.push(h - zz, y); aux.push(v); } } for (let i = 0; i < n; i++) for (let k = 0; k < K - 1; k++) { const a = base + i * K + k; idx.push(a, a + 1, a + K, a + 1, a + K + 1, a + K); } }
    const g = new THREE.BufferGeometry(); for (const [n, a, q] of [['position', pos, 3], ['normal', nor, 3], ['uv', uv, 2], ['aux', aux, 1]]) g.setAttribute(n, new THREE.Float32BufferAttribute(a, q)); g.setIndex(idx); for (const c of S.corpi) { if (c.lato === 0) c.t.geometry.dispose(); c.t.geometry = g; }
  }
  // ---------------------------------------------------------------- telaio e guarnizione
  const zs = strati.filter((s) => !s.q.sciolta), zA = zs[0].z + zs[0].q.s / 2, zB = zs.at(-1).z - zs.at(-1).q.s / 2, telaio = new THREE.Group(); gruppo.add(telaio);
  if (spec.telaio) {
    const gm = (o) => M({ taglio: 'x', lati: 2, ...o }), e = 0.55, k = spec.telaio.largo ?? 1.5, gomma = gm({ c: '#15171a', r: 0.62, glsl: 'alt=.012*vn(vP*9.);' }), metallo = gm({ c: spec.telaio.tinta || '#b9bec4', r: 0.36, m: 1, env: 1.1 });
    const labbro = (z1, z2) => [[-e, z1], [-e + 0.1, z1 + 0.13], [0.1, z1 + 0.15], [0.34, z1], [0.34, z2], [0.1, z2 - 0.15], [-e + 0.1, z2 - 0.13], [-e, z2], [-e + 0.12, z2 + 0.03], [0.05, z2 + 0.05], [0.05, z1 - 0.05], [-e + 0.12, z1 - 0.03]];
    const a = new THREE.Mesh(corri(forma, labbro(zA, zB), { chiuso: true }), gomma), b = new THREE.Mesh(corri(forma, [[0.36, zA + 0.02], [0.42, zA + 0.22], [0.6, zA + 0.34], [k - 0.25, zA + 0.34], [k - 0.06, zA + 0.26], [k, zA + 0.08], [k, zB + 0.1], [k - 0.08, zB - 0.02], [0.36, zB - 0.02]], { chiuso: true }), metallo); for (const m of [a, b]) { m.castShadow = m.receiveShadow = true; m.userData.tinta = 'telaio'; m.userData.taglio = 1; telaio.add(m); }
  }
  // ---------------------------------------------------------------- aria: un volume a veli sul piano del taglio e dietro. Densita' = pressione. Riempie, esce, si vuota.
  const A = spec.aria, sIn = per[A.dentro], sFu = per[A.fuori], zI = [sIn.z + sIn.q.s / 2, sIn.z - sIn.q.s / 2], zF = [sFu.z + sFu.q.s / 2, sFu.z - sFu.q.s / 2], uA = { uX: liv.uX, uT: liv.uT, uZI: U(new THREE.Vector2(...zI)), uZF: U(new THREE.Vector2(...zF)), uP: U(new THREE.Vector3()), uFr: U(0), uFlI: U(0), uFlF: U(0), uVuo: U(0), uHo: U(new THREE.Vector3(foro ? foro.x : 0, foro ? foro.y : 0, foro ? foro.r : 0)), uK: U(1), uRo: U(0), uYb: U(spec.crepa ? spec.crepa.y : 0), uTa: U(1e3) };
  const veloM = new THREE.ShaderMaterial({ uniforms: uA, transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneMinusSrcAlphaFactor,
    vertexShader: `attribute float strato;varying vec3 q;varying float s;uniform float uTa;void main(){q=position;q.x=min(uTa,${F(forma.w / 2)})-strato;s=strato;gl_Position=projectionMatrix*modelViewMatrix*vec4(q,1.);}`,
    fragmentShader: TT.glsl(`precision highp float;varying vec3 q;varying float s;uniform float uT,uFr,uFlI,uFlF,uVuo,uK,uRo,uYb;uniform vec2 uZI,uZF;uniform vec3 uP,uHo;
float h(vec3 p){p=fract(p*.1031);p+=dot(p,p.zyx+31.32);return fract((p.x+p.y)*p.z);}float n(vec3 p){vec3 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);vec2 e=vec2(0.,1.);return mix(mix(mix(h(i),h(i+e.yxx),f.x),mix(h(i+e.xyx),h(i+e.yyx),f.x),f.y),mix(mix(h(i+e.xxy),h(i+e.yxy),f.x),mix(h(i+e.xyy),h(i+e.yyy),f.x),f.y),f.z);}
void main(){vec2 e=q.xy/vec2(${F(forma.w / 2)},${F(forma.h / 2)});float b=max(0.,1.-e.x*e.x)*max(0.,1.-e.y*e.y);if(abs(e.y)>.995)discard;
 float zi0=uZI.x-uFlI*b,zi1=uZI.y-uFlI*b,zf0=uZF.x-uFlF*b,zf1=uZF.y-uFlF*b;float d=0.;vec3 w=q*vec3(.9,.62,.9);
 float fine=n(w*.8+vec3(0.,-uT*.12,s*.4));float nube=.55+.75*fine*fine;
 if(q.z>zi0){d=uP.x*(.80+.34*exp(-(q.z-zi0)*1.4))*smoothstep(0.,.02,q.z-zi0+.02)*mix(1.,smoothstep(0.,1.1,q.z-zi0),step(.02,s));d*=1.-smoothstep(${F(A.zDentro * 0.6)},${F(A.zDentro)},q.z);}
 else if(q.z<zi1&&q.z>zf0){float r=length(vec3(q.x-uHo.x,q.y-uHo.y,(q.z-zi1)*.7));float fr=uFr*(1.+.28*(fine-.5));d=uP.y*(1.-smoothstep(fr*.72,fr+.02,r))*step(.001,uFr);d*=1.-uVuo;}
 else if(q.z<=zi1&&q.z>=zi0-1.&&false)d=0.;
 else if(q.z<zf1){d=uP.z*(1.-smoothstep(${F(A.zFuori * 0.55)},${F(A.zFuori)},zf1-q.z));}
 else if(q.z<=zi0&&q.z>=zi1){float r=length(q.xy-uHo.xy);if(r>uHo.z)discard;d=max(uP.x*smoothstep(0.,.5,uFr),0.);}
 else discard;
 if(uRo>0.){float g=(q.y-uYb);float cono=exp(-g*g/(.5+max(0.,zf0-q.z)*1.1))*smoothstep(${F(A.zFuori + 2)},0.,zf1-q.z);if(q.z<zf0+.1)d=max(d,uRo*cono*.9*(.6+.8*fine));}
 float dd=pow(clamp(d,0.,1.4),1.6);float bd=smoothstep(0.,3.5,min(q.y-(${F(A.y0)}),(${F(A.y1)})-q.y));float a=clamp(dd*nube*uK*${F(1.1 / (A.veli ?? 9))}*bd,0.,1.);if(a<.003)discard;vec3 c=mix(vec3(.62,.035,.0015),vec3(1.,.15,.018),clamp(dd*nube,0.,1.));gl_FragColor=vec4(c*a*.52,a*.46);}`) });
  const N = A.veli ?? 9, vp = [], vs = [], vi = []; for (let k = 0; k < N; k++) { const f = 1 - k / (N - 1), x = 0.004 + f * f * (A.profondo ?? 6), b = k * 4; for (const [y, zz] of [[A.y0, zI[0] + A.zDentro], [A.y1, zI[0] + A.zDentro], [A.y0, zF[1] - A.zFuori], [A.y1, zF[1] - A.zFuori]]) { vp.push(0, y, zz); vs.push(x); } vi.push(b, b + 1, b + 2, b + 1, b + 3, b + 2); }
  const vg = new THREE.BufferGeometry(); vg.setAttribute('position', new THREE.Float32BufferAttribute(vp, 3)); vg.setAttribute('strato', new THREE.Float32BufferAttribute(vs, 1)); vg.setIndex(vi); const velo = new THREE.Mesh(vg, veloM); velo.frustumCulled = false; velo.renderOrder = 30; velo.userData.tinta = 'aria'; velo.userData.velo = 1; gruppo.add(velo);
  // ---------------------------------------------------------------- granelli d'aria: reticolo regolare appena mosso; quanti se ne vedono = pressione. Uno per uno passano dal foro.
  const gr = A.granello ?? 0.062, ps = A.passo ?? 0.44, GR = [], pav = (x) => x - Math.floor(x), casoN = (i, j, k, m) => pav(Math.sin(i * 127.1 + j * 311.7 + k * 74.7 + m * 53.3) * 43758.5453);
  { const [ya, yb] = A.zona || [A.y0, A.y1], gap = zI[1] - zF[0], nx = Math.floor((A.profondo ?? 6) * 0.46 / ps), metti = (reg, za, zb, passo) => { const nz = Math.max(1, Math.round((zb - za) / passo)), dz = (zb - za) / nz, ny = Math.round((yb - ya) / passo); for (let i = 0; i < nx; i++) for (let j = 0; j < ny; j++) for (let k = 0; k < nz; k++) { const c = (m) => casoN(i, j, k + (reg === 'f' ? 100 : reg === 'g' ? 200 : 0), m), of = (i % 2) * 0.5; GR.push({ reg, x: -0.05 - gr - (i + 0.10 * c(1)) * passo, y: ya + (j + 0.5 + of * 0.9 + 0.22 * (c(2) - 0.5)) * passo, z: za + (k + 0.5 + 0.22 * (c(3) - 0.5) + (reg === 'g' ? 0 : of * 0.6 - 0.15)) * dz, r: c(4), a: c(5) * 6.283, b: c(6) * 6.283, v: 0.7 + 0.6 * c(7) }); } };
    metti('d', zI[0] + gr * 1.4, zI[0] + A.zDentro * 0.8, ps); metti('f', zF[1] - A.zFuori * 0.8, zF[1] - gr * 1.4, ps); metti('g', zF[0] + gr * 1.3, zI[1] - gr * 1.3, Math.min(ps, gap / 2)); }
  const zfo = foro || { x: 0, y: 0, r: 0 }; for (const g of GR) { g.d = Math.hypot(g.x - zfo.x, g.y - zfo.y); g.e = spec.crepa ? Math.abs(g.y - spec.crepa.y) + Math.abs(g.x) * 0.35 : 0; }
  const granM = M({ c: TT.hex('#ff6a24'), r: 0.38, env: 0.7, glsl: 'luce=vec3(1.,.13,.012)*.05;' }), gran = new THREE.InstancedMesh(new THREE.SphereGeometry(1, 11, 7), granM, GR.length); gran.frustumCulled = false; gran.castShadow = false; gran.receiveShadow = true; gran.userData.tinta = 'aria'; gruppo.add(gran); const mG = new THREE.Matrix4(), cG = new THREE.Color(); gran.setColorAt(0, cG);
  function posaGranelli(S) {
    const t = S.t, preme = S.preme || 0, Rp = foro ? foro.r : 0; let n = 0; const fI = S.flette[A.dentro] || 0, fF = S.flette[A.fuori] || 0;
    for (const g of GR) {
      let x = g.x, y = g.y, z = g.z, k = 1; const am = g.reg === 'g' ? 0.018 : 0.035; x += -0.03 * (1 + Math.sin(t * 1.1 * g.v + g.a)) * 0.5; y += am * Math.sin(t * 1.3 * g.v + g.b); z += am * Math.sin(t * 1.0 * g.v + g.a + 1.7); const fl = Math.max(0, 1 - ((2 * y) / forma.h) ** 2) * Math.max(0, 1 - ((2 * x) / forma.w) ** 2);
      if (g.reg === 'd') { k = smoothstep(g.r - 0.06, g.r + 0.02, S.dentro * 1.02); const u = z - zI[0]; z = zI[0] + Math.max(gr * 1.1, u * (1 - 0.30 * preme * Math.exp(-u * 0.55))) - fI * fl; if (S.passaggio > 0 && foro) { const c = Math.hypot(x - foro.x, y - foro.y, u), q = 0.55 * S.passaggio * Math.exp(-c * 0.8); x = lerp(x, foro.x, q); y = lerp(y, foro.y, q); } }
      else if (g.reg === 'f') { k = smoothstep(g.r - 0.05, g.r + 0.05, S.fuori); z -= (1 - k) * 2.6 + fF * fl; }
      else { if (S.colma <= 0) continue; const u = S.colma >= 90 ? 1 : clamp01((S.colma - g.d * 0.78 - 0.55 * g.r) / 1.25); if (u <= 0) continue; if (u < 1 && foro) { // cabina -> foro -> posto suo
          const an = g.a, rr = Rp * 0.52 * Math.sqrt(g.r), hx = foro.x + Math.cos(an) * rr, hy = foro.y + Math.sin(an) * rr, x0 = hx * 1 - 0.25 * Math.abs(Math.cos(an)) * (0.4 + g.r), y0 = hy + Math.sin(an) * (0.35 + 0.7 * g.r), z0 = zI[0] + 0.9; if (u < 0.34) { const f = ease.inOutSine(u / 0.34); x = lerp(x0, hx, f); y = lerp(y0, hy, f); z = lerp(z0, zI[0], f); } else if (u < 0.46) { const f = (u - 0.34) / 0.12; x = hx; y = hy; z = lerp(zI[0], zI[1], f); } else { const f = ease.outCubic((u - 0.46) / 0.54); x = lerp(hx, x, f); y = lerp(hy, y, f); z = lerp(zI[1], z, ease.outCubic(clamp01(f * 1.3))); } k = smoothstep(0, 0.1, u); x = Math.min(x, -gr * 0.6); }
        z -= lerp(fI, fF, clamp01((zI[1] - z) / (zI[1] - zF[0] || 1))) * fl;
        if (S.rotto > 0) { const o = clamp01(S.fuga * 1.9 - g.e * 0.085); if (o > 0) { const f = o * o * (3 - 2 * o), yb = spec.crepa.y; y = lerp(y, yb + (g.r - 0.5) * 0.5, clamp01(f * 2)); z = f < 0.5 ? lerp(z, zF[0], f * 2) : zF[0] - (f - 0.5) * 2 * (9 + 5 * g.r); if (f > 0.5) y += (g.r - 0.5) * (f - 0.5) * 6; k *= 1 - smoothstep(0.8, 1, f); } } }
      if (k < 0.02) continue; mG.makeScale(gr * k, gr * k, gr * k); mG.setPosition(x, y, z); cG.setScalar(lerp(1.15, 0.30, clamp01(-x / 3.0) ** 0.8)); gran.setColorAt(n, cG); gran.setMatrixAt(n++, mG);
    }
    gran.count = n; gran.instanceMatrix.needsUpdate = true; if (gran.instanceColor) gran.instanceColor.needsUpdate = true;
  }
  // ---------------------------------------------------------------- fili d'aria: linee di corrente attraverso il foro (iperboli, come in un orifizio), con impulsi che viaggiano
  const uFi = { uT: liv.uT, uK: U(0), uTesta: U(0) }, filiM = new THREE.ShaderMaterial({ uniforms: uFi, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, vertexShader: 'attribute float seme;varying float u,m,f;void main(){u=uv.x;m=seme;vec4 p=modelViewMatrix*vec4(position,1.);f=abs(dot(normalize(normalMatrix*normal),normalize(-p.xyz)));gl_Position=projectionMatrix*p;}',
    fragmentShader: TT.glsl('varying float u,m,f;uniform float uT,uK,uTesta;void main(){float s=fract(u*1.6-uT*.95+m);float p=smoothstep(0.,.75,s)*smoothstep(1.,.93,s);float a=(.10+p)*smoothstep(0.,.10,u)*smoothstep(1.,.80,u)*step(u,uTesta)*f*uK;gl_FragColor=vec4(mix(vec3(1.,.16,.02),vec3(1.,.62,.30),p)*a*1.5,a);gl_FragColor.rgb*=.72;}') }), fili = new THREE.Group();
  if (foro) {
    const zc = (zI[0] + zI[1]) / 2, gap = zI[1] - zF[0], G = []; const nA = 13, nB = 4;
    for (let b = 0; b < nB; b++) for (let a = 0; a < nA; a++) { // mezzo giro dietro il piano del taglio (x < taglio)
      const nu = [0.12, 0.42, 0.74, 0.96][b], an = Math.PI / 2 + ((a + (b % 2) * 0.5) / (nA - 1)) * Math.PI, r0 = foro.r * nu, P = [], cx = Math.cos(an), cy = Math.sin(an), ap = Math.asin(Math.min(0.995, nu)) * 0.93;
      for (let i = 0; i <= 26; i++) { const m = lerp(3.5, 0, i / 26), r = foro.r * Math.cosh(m) * Math.sin(ap), zz = zc + foro.r * Math.sinh(m) * Math.cos(ap) + (zI[0] - zc) * smoothstep(0, 0.6, m); P.push(V(foro.x + cx * Math.max(r, r0 * 0.96), foro.y + cy * Math.max(r, r0 * 0.96), zz)); }
      const q = P.at(-1), R1 = 0.9 + 1.5 * nu + 0.5 * rand(), zl = zI[1] - gap * (0.88 - 0.62 * nu); for (let i = 1; i <= 26; i++) { const f = i / 26, r = lerp(r0, r0 + R1 * 2.2, Math.pow(f, 1.7)); P.push(V(foro.x + cx * r, foro.y + cy * r, lerp(q.z, zl, ease.outCubic(f)) - (zI[1] - q.z) * 0)); }
      const g = new THREE.TubeGeometry(new THREE.CatmullRomCurve3(P), 110, 0.0085, 6, false); g.setAttribute('seme', new THREE.Float32BufferAttribute(new Float32Array(g.attributes.position.count).fill(rand()), 1)); G.push(g); }
    for (const g of G) { const m = new THREE.Mesh(g, filiM); m.frustumCulled = false; m.renderOrder = 34; m.userData.tinta = 'aria'; fili.add(m); }
  } gruppo.add(fili);
  // ---------------------------------------------------------------- frecce: una fila per faccia; lunghezza = pressione, la punta tocca la lastra
  const fg = freccia(), fM = M({ c: TT.hex(FORTE), r: 0.42, env: 0.75, glsl: 'luce=vec3(1.,.10,.004)*.10;' }), file = {}, D = new THREE.Object3D();
  for (const [nome, o] of Object.entries(spec.frecce || {})) { const S = per[o.strato], L = o.ogni ? celle(forma, o.ogni) : o.righe.flatMap((y) => (o.colonne || [0]).map((x) => [x, y])), m = new THREE.InstancedMesh(o.ogni ? freccia(12) : fg, fM, L.length); m.frustumCulled = false; m.castShadow = true; m.receiveShadow = true; m.userData.tinta = 'frecce'; m.renderOrder = 5; gruppo.add(m); file[nome] = { o, S, L, m }; }
  // ---------------------------------------------------------------- crepa, graffio, brina, centimetri: disegni appoggiati alle facce
  const velino = (S, faccia, fr, u, ordine, tinta, op = {}) => { const g = new THREE.PlaneGeometry(forma.w, forma.h, 1, 1), m = new THREE.Mesh(g, new THREE.ShaderMaterial({ uniforms: { uT: liv.uT, uX: liv.uX, ...u }, transparent: true, depthWrite: false, side: THREE.DoubleSide, vertexShader: 'varying vec2 q;varying vec3 vv;void main(){q=position.xy;vec4 p=modelViewMatrix*vec4(position,1.);vv=p.xyz;gl_Position=projectionMatrix*p;}', fragmentShader: TT.glsl(`precision highp float;varying vec2 q;varying vec3 vv;uniform float uT,uX;${op.testa || ''}
float h(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}
void main(){vec2 e=abs(q)/vec2(${F(forma.w / 2)},${F(forma.h / 2)});float dentro=pow(e.x,${F(forma.n ?? 3.4)})+pow(e.y,${F(forma.n ?? 3.4)});if(dentro>1.||q.x>uX)discard;${fr}}`) })); m.position.z = faccia === 'fuori' ? -S.q.s / 2 - 0.015 : S.q.s / 2 + 0.015; m.renderOrder = ordine; m.frustumCulled = false; m.userData.tinta = tinta; S.g.add(m); return m; };
  const uCr = { uC: U(0), uP: U(new THREE.Vector2(spec.crepa ? spec.crepa.x : 0, spec.crepa ? spec.crepa.y : 0)) };
  const crepaO = spec.crepa ? velino(per[spec.crepa.strato], spec.crepa.faccia, `
 vec2 p=q-uP;float r=length(p)+1e-3,R=${F(spec.crepa.raggio)};float N=${F(spec.crepa.bracci ?? 13)};float s=(atan(p.y,p.x)/6.2831853+.5)*N+.42*(n(vec2(r*.30,3.))-.5)*min(1.,r*.3)+.05*(n(q*2.2)-.5);s=mod(s,N);float s2=s+.42*sin(s*2.0943951+1.)*.9;float id=mod(floor(s2),N),f=fract(s2);float dr=min(f,1.-f)*6.2831853/N*r/(1.+.79*cos(s*2.0943951+1.));
 float lun=R*(.45+.75*h(vec2(id,2.)));float lun2=R*(.45+.75*h(vec2(mod(id+(f>.5?1.:-1.)+N,N),2.)));float lr=log(r/.55)/.72+h(vec2(id,7.))*1.1+.06*(n(q*1.6+7.)-.5);float ir=floor(lr),fr=fract(lr);float da=min(fr,1.-fr)*r*.72;float ce=h(vec2(id,ir+20.)),bordoA=step(.42,h(vec2(id,ir+(fr>.5?1.:0.)+60.)));
 float vis=1.-smoothstep(uC*R*1.25-1.2,uC*R*1.25,r+2.*h(vec2(id,9.)));if(vis<=0.)discard;float px=length(fwidth(q));float w=(.009+.020/(1.+r*.35))*(.55+.9*n(q*3.1+11.));
 float viva=1.-smoothstep(.75,1.,r/max(lun,lun2));float la=(1.-smoothstep(w,w+px*1.2,dr))*viva;float lb=(1.-smoothstep(w*.7,w*.7+px*1.2,da))*bordoA*(1.-smoothstep(.55,.9,r/lun));float li=max(la,lb*.8);
 float alone=max(exp(-dr*9.)*viva,exp(-da*10.)*bordoA*.6*(1.-smoothstep(.55,.9,r/lun)))*.14;float gg=.5+.5*sin(dot(q,vec2(cos(ce*40.),sin(ce*40.)))*.34+ce*20.);float fac=(gg*gg*gg*(.10+.55*ce*ce)+.02)*(1.-smoothstep(.25,.85,r/lun));float cuore=exp(-r*r*1.6)*.55;
 vec3 c=mix(vec3(.62,.70,.80),vec3(1.05,1.06,1.08),li);gl_FragColor=vec4(c,clamp(li*.95+alone+fac+cuore,0.,.97)*vis);`, uCr, 28, 'crepa', { testa: 'uniform float uC;uniform vec2 uP;' }) : null;
  const uB = { uBr: U(0), uAs: U(0), uH: U(new THREE.Vector3(foro ? foro.x : 0, foro ? foro.y : 0, foro ? foro.r : 0.1)), uSoleB: U(new THREE.Vector2(-8, 9)) };
  // condensa: velo lattiginoso + goccioline con luce propria (menisco). Si ritira allargandosi dal foro.
  const brina = spec.brina ? velino(per[spec.brina.strato], spec.brina.faccia, `
 float w=length(vec3(fwidth(q),0.));float r=length(q-uH.xy);float an=atan(q.y-uH.y,q.x-uH.x);float fr=uAs*(1.+.10*sin(an*3.+1.)+.16*(n(q*.55+3.)-.5)+.06*(n(q*2.3)-.5));float via=1.-smoothstep(fr-.9-uAs*.10,fr+.05,r)*step(.0001,1.-step(1e4,uAs));if(uAs<=0.)via=0.;
 float neb=.70+.16*n(q*.35)+.12*n(q*1.7+4.)+.06*n(q*9.);vec3 g=vec3(0.);float ga=0.,lu=0.;
 for(int k=0;k<3;k++){float sc=k==0?2.1:k==1?4.6:10.;float vis=1.-smoothstep(.10,.30,w*sc);if(vis<=0.)continue;vec2 p=q*sc+float(k)*17.3,i=floor(p);for(int a=-1;a<=1;a++)for(int b=-1;b<=1;b++){vec2 c=i+vec2(a,b);float s=h(c+3.1);if(s<.35)continue;vec2 o=c+.5+.7*(vec2(h(c),h(c+9.7))-.5)-p;float R=.12+.30*s*h(c+5.5);float d=length(o)/R;if(d<1.){vec2 nn=-o/R;float z=sqrt(1.-d*d);float sp=pow(max(0.,dot(normalize(vec3(nn,z)),normalize(vec3(-.5,.62,.6)))),40.);float caus=smoothstep(-.2,1.,dot(nn,normalize(vec2(.5,-.62))));float m=smoothstep(1.,.86,d)*vis;ga=max(ga,m);lu=mix(lu,.22+.75*caus*d+2.6*sp,m);}}}
 float bordo=smoothstep(1.,.90,dentro);vec3 lat=mix(vec3(.66,.74,.86),vec3(1.04,.98,.92),smoothstep(-14.,16.,q.y+q.x*-.35))*.80;vec3 c=mix(lat,vec3(.80,.86,.95)*lu,ga*.78);float a=max(neb*(1.-ga*.55),ga*.62)*uBr*(1.-via)*(.72+.28*bordo);float resti=ga*step(.88,h(floor(q*2.1)))*via*.0;gl_FragColor=vec4(c,clamp(a+resti,0.,.97));`, uB, 27, 'brina', { testa: 'uniform float uBr,uAs;uniform vec3 uH;uniform vec2 uSoleB;' }) : null;
  const uG = { uGr: U(0), uUno: U(0), uC0: U(new THREE.Vector2(...(spec.griglia ? spec.griglia.da : [0, 0]))) };
  const griglia = spec.griglia ? velino(per[spec.griglia.strato], spec.griglia.faccia, `
 vec2 c=floor(q),f=q-c;float d=length(c-uC0);float w=max(fwidth(q.x),fwidth(q.y));float acc=smoothstep(d-.2,d+1.1,uGr);acc=max(acc,step(d,.5)*uUno);vec2 m=min(f,1.-f);float li=1.-smoothstep(.022,.022+w*1.5,min(m.x,m.y));float onda=acc*(1.-smoothstep(0.,7.,uGr-d));float p=.05+.12*h(c)+.62*onda;p=max(p,step(d,.5)*.78);vec2 sm=smoothstep(vec2(.03),vec2(.03+w),m);float pieno=sm.x*sm.y;
 vec3 k=mix(vec3(1.,.55,.30),vec3(1.,.13,.012),pieno);gl_FragColor=vec4(k*(.42+.78*p),acc*mix(.62,.35+p*.6,pieno));`, uG, 29, 'griglia', { testa: 'uniform float uGr,uUno;uniform vec2 uC0;' }) : null;
  let graffio = null; const uR = { uR: U(0) }; if (spec.graffio) { const S = per[spec.graffio.strato], cu = new THREE.CatmullRomCurve3(spec.graffio.punti.map((p) => V(p[0], p[1], 0))), n = 240, pos = [], u = [], l = [], idx = []; for (let i = 0; i <= n; i++) { const f = i / n, p = cu.getPointAt(f), t = cu.getTangentAt(f), w = (spec.graffio.largo ?? 0.05) * (0.55 + 0.45 * Math.sin(f * 19 + Math.sin(f * 47))) * smoothstep(0, 0.05, f) * smoothstep(1, 0.97, f); for (const s of [1, -1]) { pos.push(p.x - t.y * w * s, p.y + t.x * w * s, 0); u.push(f); l.push(s); } if (i < n) { const b = i * 2; idx.push(b, b + 1, b + 2, b + 1, b + 3, b + 2); } }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('u', new THREE.Float32BufferAttribute(u, 1)); g.setAttribute('l', new THREE.Float32BufferAttribute(l, 1)); g.setIndex(idx); graffio = new THREE.Mesh(g, new THREE.ShaderMaterial({ uniforms: uR, transparent: true, depthWrite: false, side: THREE.DoubleSide, vertexShader: 'attribute float u,l;varying float a,b;varying vec2 q;void main(){a=u;b=l;q=position.xy;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}', fragmentShader: `varying float a,b;varying vec2 q;uniform float uR;float h(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}void main(){if(a>uR)discard;float r=h(floor(q*28.));float s=smoothstep(1.,.3,abs(b));vec3 c=mix(vec3(.30,.34,.40),vec3(1.05,1.08,1.12),smoothstep(-.1,.45,b+r*.5));gl_FragColor=vec4(c,s*(.70+.3*r));}` })); graffio.position.z = S.q.s / 2 + 0.01; graffio.renderOrder = 28; graffio.frustumCulled = false; graffio.userData.tinta = 'graffio'; S.g.add(graffio); graffio.userData.curva = cu; }
  const lato0 = uA.uHo.value.z;
  // ---------------------------------------------------------------- posa: dallo stato alla scena
  function posa(s) {
    const S = { ...STATO0, ...s }; liv.uX.value = S.taglio; uA.uTa.value = S.taglio; telaio.visible = !S.nascondi.telaio;
    strati.forEach((q, i) => {
      const verso = i - (strati.length - 1) / 2, k = Array.isArray(S.separa) ? S.separa[i] : S.separa; q.g.position.z = q.z - verso * (spec.esploso ?? 9) * k; q.g.visible = !S.nascondi[q.nome]; facce(q, S.taglio);
      q.u.uFl.value = S.flette[q.nome] || 0; q.u.uCar.value = S.carico[q.nome] || 0; q.u.uSp.value = S.spento[q.nome] || 0; const rot = spec.crepa && spec.crepa.strato === q.nome ? S.rotto : 0; q.u.uRot.value = rot; for (const c of q.corpi) { const on = rot > 0 ? c.lato !== 0 : c.lato === 0; c.c.visible = on; c.t.visible = on && Math.abs(S.taglio) < forma.w / 2; }
    });
    uA.uP.value.set(S.dentro, S.intercap || S.dentro, S.fuori); uA.uFr.value = S.colma; uA.uFlI.value = S.flette[A.dentro] || 0; uA.uFlF.value = S.flette[A.fuori] || 0; uA.uVuo.value = S.vuotaIn; uA.uRo.value = S.corrente; uA.uHo.value.z = S.nascondi[A.dentro] ? 1e3 : lato0; velo.visible = S.dentro + S.fuori + S.colma + S.corrente > 0 && !S.nascondi.aria; gran.visible = velo.visible && Math.abs(S.taglio) < forma.w / 2; if (gran.visible) posaGranelli(S); fili.visible = S.passaggio > 0; uFi.uK.value = clamp01(S.passaggio * 3); uFi.uTesta.value = S.passaggio;
    for (const [n, f] of Object.entries(file)) { const k = S.frecce[n] || 0; f.m.visible = k > 0.001; if (!f.m.visible) continue; const { o, S: q, L } = f, lato = o.lato === 'fuori' ? -1 : 1, fl = S.flette[o.strato] || 0; L.forEach(([x, y], i) => { const r = o.onda ? clamp01((k * 40 - Math.hypot(x - o.onda[0], y - o.onda[1])) / 3.2) : clamp01(k * 1.35 - 0.35 * (i % 7) / 7), e = ease.outCubic(r), ln = (o.lunga ?? 1.1) * (o.forza ?? 1) * e, ax = Math.max(0, 1 - ((2 * x) / forma.w) ** 2) * Math.max(0, 1 - ((2 * y) / forma.h) ** 2); D.position.set(x, y, q.g.position.z + lato * (q.q.s / 2 + 0.03 + (o.stacco ?? 0.5) * (1 - e)) - fl * ax); D.rotation.set(0, lato < 0 ? Math.PI : 0, 0); const g = (o.grossa ?? 0.9) * smoothstep(0, 0.25, r); D.scale.set(g, g, Math.max(1e-4, ln)); D.updateMatrix(); f.m.setMatrixAt(i, D.matrix); }); f.m.instanceMatrix.needsUpdate = true; }
    if (crepaO) { uCr.uC.value = S.crepa; crepaO.visible = S.crepa > 0 && S.rotto <= 0; } if (brina) { uB.uBr.value = S.brina; uB.uAs.value = S.asciuga; brina.visible = S.brina > 0; } if (griglia) { uG.uGr.value = S.griglia; uG.uUno.value = S.uno || 0; griglia.visible = S.griglia > 0 || S.uno > 0; } if (graffio) { uR.uR.value = S.riga; graffio.visible = S.riga > 0; }
  }
  const mondo = (S, x, y, dz = 0) => { gruppo.updateMatrixWorld(); return V(x, y, dz).applyMatrix4(S.g.matrixWorld); };
  return { gruppo, strati, per, posa, foro, forma, telaio, zI, zF, graffio, punto: (n, x, y, f = 0) => mondo(per[n], x, y, (f * per[n].q.s) / 2) };
}
/** Centri delle celle da `p` centimetri che stanno dentro al bordo. */
function celle(f, p) { const L = []; for (let y = -Math.floor(f.h / 2 / p); y < f.h / 2 / p; y++) for (let x = -Math.floor(f.w / 2 / p); x < f.w / 2 / p; x++) { const X = (x + 0.5) * p, Y = (y + 0.5) * p; if (Math.abs((2 * X) / (f.w - 1)) ** f.n + Math.abs((2 * Y) / (f.h - 1)) ** f.n < 1) L.push([X, Y]); } return L; }
/** Eventi del contratto: da un avanzamento k (0..1) allo stato. Generali: nessuno sa di che oggetto si parla. */
export const EVENTI = {
  seziona: (S, k, a) => { S.taglio = lerp(a.da ?? 14, a.a ?? 0, k); },
  apre: (S, k, a) => { S.separa = lerp(a.da ?? 0, a.a ?? 1, k); },
  apreInFila: (S, k, a) => { S.separa = a.n.map((v, i) => v * ease.inOutCubic(clamp01(k * 1.5 - 0.25 * i))); },
  chiude: (S, k, a) => { S.separa = lerp(a.da ?? 1, 0, k); },
  attraversa: (S, k, a) => { S.passaggio = k; },
  riempie: (S, k, a) => { if (a.dove === 'intercapedine') S.colma = lerp(a.da ?? 0, a.a ?? 6, k); else S[a.dove] = lerp(a.da ?? 0, a.a ?? 1, k); },
  spinge: (S, k, a) => { S.frecce = { ...S.frecce }; for (const f of a.frecce) S.frecce[f] = lerp(a.da ?? 0, a.a ?? 1, k); if (a.preme) S.preme = k; },
  carica: (S, k, a) => { S.carico = { ...S.carico, [a.strato]: lerp(a.da ?? 0, a.a ?? 1, k) }; if (a.flette !== undefined) S.flette = { ...S.flette, [a.strato]: lerp(a.fda ?? 0, a.flette, k) }; },
  confronta: (S, k, a) => { S.spento = { ...S.spento }; for (const n of a.spegne || []) S.spento[n] = k; },
  accende: (S, k, a) => { if (a.griglia !== undefined) S.griglia = lerp(0, a.griglia, k); if (a.uno) S.uno = Math.max(S.uno || 0, k); if (a.strato) S.carico = { ...S.carico, [a.strato]: k * (a.a ?? 1) }; },
  graffia: (S, k) => { S.riga = k; },
  incrina: (S, k) => { S.crepa = k; },
  cede: (S, k, a) => { S.rotto = k; S.fuga = k; S.corrente = smoothstep(0, 0.3, k) * (a.soffio ?? 1) * (1 - smoothstep(0.75, 1, k) * (a.cala ?? 0.7)); S.vuotaIn = smoothstep(0.02, 0.35, k); },
  asciuga: (S, k, a) => { S.asciuga = lerp(a.da ?? 0, a.a ?? 45, k); },
};
