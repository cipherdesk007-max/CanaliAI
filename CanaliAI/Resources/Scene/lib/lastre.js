// Costruttore generale "lastre": N lastre parallele con spessori, distanze, foro, telaio, pressione, brina, graffio, crepa e rottura.
// Vale per finestrini, vetri doppi, schermi, blindature, strati di un materiale. Unita': centimetri. +z = dentro, -z = fuori.
//   creaLastre(liv, spec) -> { gruppo, strati, ancore, posa(stato), eventi, misura }
// Lo stato e' un oggetto semplice: a parita' di stato l'immagine e' la stessa (nessuna memoria fra un fotogramma e l'altro).
import { THREE, creaM, V } from './scienza-mat.js';
import { clamp01, lerp, ease, smoothstep } from './math.js';

export const FORTE = '#ff5a12'; // l'unico colore forte: la lastra che lavora. L'aria e' azzurro pallido, le spinte sono bianche.
const U = (value) => ({ value }), F = (x) => Number(x).toFixed(4);
/** Il colore forte e' un valore: gli shader sono scritti in arancio, qui i loro arancioni diventano la tinta chiesta (stessa luce, stessa quantita' di bianco). */
export function tinge(hex) {
  if (!hex || hex.toLowerCase() === FORTE) return { glsl: (s) => s, hex: (h) => h }; const c = new THREE.Color(hex), m = Math.max(c.r, c.g, c.b), T = [c.r / m, c.g / m, c.b / m], conv = (r, g, b) => { const w = Math.min(0.75, Math.max(0, b / r) + Math.max(0, g / r - 0.12) * 0.5); return T.map((x) => r * (x + (1 - x) * w)); };
  return { glsl: (s) => s && s.replace(/vec3\((1\.\d*|\.\d+),(\.\d+),(\.\d+)\)/g, (q, r, g, b) => (+r >= 0.6 && +g <= 0.62 && +b <= 0.3 ? `vec3(${conv(+r, +g, +b).map((x) => x.toFixed(4)).join(',')})` : q)), hex: () => hex };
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

export const STATO0 = { taglio: 1e3, separa: 0, riga: 0, crepa: 0, volo: -1, brina: 0, appanna: 0, asciuga: 0, griglia: 0, uno: 0, sagoma: 0, faro: 0, flette: {}, carico: {}, spento: {}, frecce: {}, nascondi: {}, t: 0 };

/** Tappo della sezione a x = 0: un profilo chiuso [d, z] che corre lungo il bordo si taglia li' in due sagome piane, sopra e sotto. */
export function tappi(forma, profilo, mat) {
  const g = new THREE.Group(); for (const s of [1, -1]) { const sh = new THREE.Shape(profilo.map(([d, z]) => new THREE.Vector2(-z, s * (forma.h / 2 + d)))), geo = new THREE.ShapeGeometry(sh); geo.rotateY(Math.PI / 2); const m = new THREE.Mesh(geo, mat); m.position.x = 0.002; m.receiveShadow = true; g.add(m); } return g;
}

/**
 * spec: { forma:{w,h,n}, strati:[{nome, s spessore, dopo distanza alla prossima, tinta, foro:{x,y,r}, z (facoltativa)}], telaio:{largo, tinta}, centro: nome dello strato a z=0,
 *         frecce:{nome:{strato, lato, righe, colonne | ogni, lunga, grossa}}, crepa:{strato,x,y,bracci}, graffio:{strato,punti}, brina, appanna, griglia, sagoma }
 */
export function creaLastre(liv, spec, rand) {
  const TT = tinge(spec.tinta), M0 = creaM(liv), M = (o) => M0({ ...o, glsl: TT.glsl(o.glsl) }), forma = spec.forma, gruppo = new THREE.Group(), strati = [], per = {}, foroSu = spec.strati.find((q) => q.foro), foro = foroSu && foroSu.foro;
  // posizioni: dall'interno (+z) all'esterno (-z), con lo strato `centro` a z = 0
  let z = 0; const Z = spec.strati.map((q) => { const c = z - q.s / 2; z -= q.s + (q.dopo || 0); return c; }), z0 = Z[Math.max(0, spec.strati.findIndex((q) => q.nome === spec.centro))];
  const uBv = U(1), comune = `{vec2 q=position.xy/vec2(${F(forma.w / 2)},${F(forma.h / 2)});float a=max(0.,1.-q.x*q.x),b=max(0.,1.-q.y*q.y);transformed.z-=uFl*a*b;}`;
  const BORDO = 'vec3(.20,.72,.66)', CARICO = 'vec3(1.,.13,.008)';
  // vetro trasparente: facce quasi invisibili, fianchi verde acqua che raccolgono la luce; sotto sforzo si accende
  const corpoGlsl = (q) => `float bo=vA;float g1=.5+.5*sin(vP.y*.16+vP.x*.09+1.3);float dg=vP.x*.62+vP.y*.36;float fa=smoothstep(-7.5,-4.,dg)*smoothstep(-.5,-2.2,dg)*.8+smoothstep(.6,1.4,dg)*smoothstep(3.2,2.2,dg)*.45;col=mix(vec3(.03,.05,.052),mix(vec3(.30,.36,.38),${BORDO},uBv),bo);luce+=vec3(.62,.80,.82)*fa*(1.-bo)*(1.-min(1.,uCar))*.55*uBv;alfa+=fa*(1.-bo)*1.6*uBv;alfa=mix(1.,${F(q.fianco ?? 7)}*mix(.5,1.,uBv),bo);luce+=${BORDO}*bo*(.16+.34*g1)*(1.-uSp*.8)*uBv;luce+=${CARICO}*uCar*(.34+.9*bo+.10*g1);alfa+=uCar*${F(q.pieno ?? 13)};col=mix(col,vec3(.85,.10,.004),min(1.,uCar*2.2));alfa*=1.-.7*uSp;`;
  const taglioGlsl = (q) => `vec2 e=vU;float sp=${F(q.s)};float bd=min(e.x,sp-e.x)/sp;float m=smoothstep(0.,.5,bd);float w=fwidth(e.x)/sp;float filo=1.-smoothstep(.05,.05+max(.05,w*1.4),bd);float gr=.55+.45*vn(vec3(e.y*.7,e.x*3./sp,2.));
 float dn=1.-smoothstep(0.,.16,bd);col=mix(vec3(.012,.045,.048),vec3(.05,.20,.19),dn*.8);float st=vn(vec3(e.y*.35+7.,e.x*5./sp,4.));float ri=smoothstep(.10,.16,bd)*smoothstep(.30,.20,bd)*step(e.x,sp*.5);luce+=vec3(.10,.30,.29)*(.10*st+.42*ri*(.35+.65*gr)+.30*dn);luce+=vec3(.62,.98,.94)*filo*.62*(1.-uSp*.55);float la=exp(-pow((e.y-uLampo)*.9,2.));luce+=vec3(.55,.78,.76)*la*(.25+.6*filo);
 float ca=clamp(uCar,0.,1.);col=mix(col,vec3(.9,.11,.004),pow(ca,.6));luce=mix(luce,${CARICO}*(.50+.25*(1.-m))+vec3(1.,.42,.16)*filo*.45,pow(ca,.6));`;
  spec.strati.forEach((q, i) => {
    const u = { uFl: U(0), uCar: U(0), uSp: U(0), uBv, uLampo: U(1e4) }, zc = q.z ?? Z[i] - z0, g = new THREE.Group(); g.position.z = zc; gruppo.add(g);
    const corpoM = M({ c: '#ffffff', r: q.r ?? 0.05, vetro: q.vetro ?? 0.045, vetroMax: 0.6, rifra: 0.05, env: 1.15, aux: true, taglio: 'x', vert: comune, u, glsl: corpoGlsl(q), fine: 'diffuseColor.a=min(diffuseColor.a,.93);' });
    corpoM.side = THREE.DoubleSide; const taglioM = M({ c: '#ffffff', r: 0.16, env: 0.7, lati: 2, vert: comune, u, aux: true, glsl: taglioGlsl(q) });
    const c = new THREE.Mesh(lastra(forma, q.s, q.foro, q.smusso ?? Math.min(0.09, q.s * 0.2)), corpoM); c.renderOrder = 10 + i; const t = new THREE.Mesh(new THREE.BufferGeometry(), taglioM); t.castShadow = t.receiveShadow = true; t.frustumCulled = c.frustumCulled = false; c.userData.tinta = t.userData.tinta = q.nome; c.userData.taglio = 1; g.add(c, t);
    const S = { nome: q.nome, q, i, z: zc, g, u, corpi: [{ c, t }], taglio: null, corpoM }; strati.push(S); per[q.nome] = S;
  });
  /** Faccia del taglio alla quota x: due pezzi se passa dal foro. */
  function facce(S, x) {
    if (S.taglio === x) return; S.taglio = x; const Y = mezzaAltezza(forma, x), h = S.q.s / 2, vis = Math.abs(x) < forma.w / 2, pos = [], nor = [], uv = [], aux = [], idx = [], f = S.q.foro, pezzi = []; if (!vis) { for (const c of S.corpi) c.t.visible = false; return; }
    const d = f ? Math.sqrt(Math.max(0, f.r ** 2 - (x - f.x) ** 2)) : 0; if (d > 0) pezzi.push([-Y, f.y - d], [f.y + d, Y]); else pezzi.push([-Y, Y]);
    for (const [y0, y1] of pezzi) { const n = Math.max(8, Math.round((y1 - y0) / 0.25)), K = 9, base = pos.length / 3; for (let i = 0; i <= n; i++) { const y = lerp(y0, y1, i / n), v = Math.min(y - y0, y1 - y); for (let k = 0; k < K; k++) { const zz = lerp(h, -h, k / (K - 1)); pos.push(x + 0.0005, y, zz); nor.push(1, 0, 0); uv.push(h - zz, y); aux.push(v); } } for (let i = 0; i < n; i++) for (let k = 0; k < K - 1; k++) { const a = base + i * K + k; idx.push(a, a + 1, a + K, a + 1, a + K + 1, a + K); } }
    const g = new THREE.BufferGeometry(); for (const [n, a, q] of [['position', pos, 3], ['normal', nor, 3], ['uv', uv, 2], ['aux', aux, 1]]) g.setAttribute(n, new THREE.Float32BufferAttribute(a, q)); g.setIndex(idx); for (const c of S.corpi) { c.t.geometry.dispose(); c.t.geometry = g; }
  }
  // ---------------------------------------------------------------- telaio e guarnizione, con la loro sezione piena
  const zs = strati.filter((s) => !s.q.sciolta), zA = zs[0].z + zs[0].q.s / 2, zB = zs.at(-1).z - zs.at(-1).q.s / 2, telaio = new THREE.Group(), tappiT = new THREE.Group(); gruppo.add(telaio); telaio.add(tappiT);
  if (spec.telaio) {
    const gm = (o) => M({ taglio: 'x', lati: 2, ...o }), e = 0.55, k = spec.telaio.largo ?? 1.5, gomma = gm({ c: '#15171a', r: 0.62, glsl: 'alt=.012*vn(vP*9.);' }), metallo = gm({ c: spec.telaio.tinta || '#8f959c', r: 0.34, m: 0.9, env: 0.9 });
    const pg = [[-e, zA], [-e + 0.1, zA + 0.13], [0.1, zA + 0.15], [0.34, zA], [0.34, zB], [0.1, zB - 0.15], [-e + 0.1, zB - 0.13], [-e, zB]], pm = [[0.36, zA + 0.02], [0.42, zA + 0.22], [0.6, zA + 0.34], [k - 0.25, zA + 0.34], [k - 0.06, zA + 0.26], [k, zA + 0.08], [k, zB + 0.1], [k - 0.08, zB - 0.02], [0.36, zB - 0.02]];
    const a = new THREE.Mesh(corri(forma, pg, { chiuso: true }), gomma), b = new THREE.Mesh(corri(forma, pm, { chiuso: true }), metallo); for (const m of [a, b]) { m.castShadow = m.receiveShadow = true; m.userData.tinta = 'telaio'; m.userData.taglio = 1; telaio.add(m); }
    // in sezione la gomma riempie solo fra una lastra e l'altra: le lastre restano infilate dentro
    const G2 = [[pg[0], pg[1], pg[2], pg[3], [0.34, zA], [0, zA]]]; zs.forEach((s, i) => { const n = zs[i + 1]; if (n) G2.push([[-e, s.z - s.q.s / 2], [0.34, s.z - s.q.s / 2], [0.34, n.z + n.q.s / 2], [-e, n.z + n.q.s / 2]]); }); G2.push([[0, zB], [0.34, zB], pg[5], pg[6], pg[7]]); G2.push([[0, zA], [0.34, zA], [0.34, zB], [0, zB]]);
    const tg = M({ c: '#24282d', r: 0.7, lati: 2 }), tm = M({ c: '#aab0b7', r: 0.45, m: 0.5, env: 0.7, lati: 2, glsl: 'col*=.86+.14*step(.5,fract((vP.y+vP.z)*2.2));' }); for (const p of G2) tappiT.add(tappi(forma, p, tg)); tappiT.add(tappi(forma, pm, tm)); tappiT.traverse((o) => { if (o.isMesh) o.userData.tinta = 'telaio'; });
  }
  // ---------------------------------------------------------------- frecce bianche: una fila per faccia; la punta tocca la lastra. Lunghezza uguale = spinta uguale
  const fg = freccia(), fM = M({ c: '#f4f6f8', r: 0.38, env: 0.55, glsl: 'luce=vec3(.10);' }), file = {}, D = new THREE.Object3D();
  for (const [nome, o] of Object.entries(spec.frecce || {})) { const S = per[o.strato], L = o.ogni ? celle(forma, o.ogni) : o.righe.flatMap((y) => (o.colonne || [0]).map((x) => [x, y])), m = new THREE.InstancedMesh(o.ogni ? freccia(12) : fg, fM, L.length); m.frustumCulled = false; m.castShadow = m.receiveShadow = true; m.userData.tinta = 'frecce'; m.renderOrder = 5; gruppo.add(m); file[nome] = { o, S, L, m }; }
  // ---------------------------------------------------------------- disegni appoggiati alle facce: brina, condensa, centimetri
  const velino = (S, faccia, fr, u, ordine, tinta, testa = '') => { const g = new THREE.PlaneGeometry(forma.w, forma.h, 1, 1), m = new THREE.Mesh(g, new THREE.ShaderMaterial({ uniforms: { uT: liv.uT, uX: liv.uX, ...u }, transparent: true, depthWrite: false, side: THREE.DoubleSide, vertexShader: 'varying vec2 q;varying vec3 vv;void main(){q=position.xy;vec4 p=modelViewMatrix*vec4(position,1.);vv=p.xyz;gl_Position=projectionMatrix*p;}', fragmentShader: TT.glsl(`precision highp float;varying vec2 q;varying vec3 vv;uniform float uT,uX;${testa}
float h(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}
void main(){vec2 e=abs(q)/vec2(${F(forma.w / 2)},${F(forma.h / 2)});float dentro=pow(e.x,${F(forma.n ?? 3.4)})+pow(e.y,${F(forma.n ?? 3.4)});if(dentro>1.||q.x>uX)discard;${fr}}`) })); m.position.z = faccia === 'fuori' ? -S.q.s / 2 - 0.015 : S.q.s / 2 + 0.015; m.renderOrder = ordine; m.frustumCulled = false; m.userData.tinta = tinta; S.g.add(m); return m; };
  const uH = U(new THREE.Vector3(foro ? foro.x : 0, foro ? foro.y : 0, foro ? foro.r : 0.1));
  // brina a felci cresciuta dal bordo del foro (ghiaccio che si vede davvero attorno al forellino)
  const uBr = { uBr: U(0), uH, tF: U(spec.brina ? felci(spec.brina.raggio, foro ? foro.r : 0.15) : null) };
  const brina = spec.brina ? velino(per[spec.brina.strato], spec.brina.faccia, `vec2 p=(q-uH.xy)/${F((spec.brina.raggio || 1) * 2)}+.5;if(p.x<0.||p.x>1.||p.y<0.||p.y>1.)discard;float r=length(q-uH.xy);if(r<uH.z*1.02)discard;vec4 f=texture2D(tF,p);float lu=f.r;float a=f.a*uBr;if(a<.004)discard;gl_FragColor=vec4(mix(vec3(.16,.21,.28),vec3(.80,.86,.93),lu*lu),a*.85);`, uBr, 26, 'brina', 'uniform float uBr;uniform vec3 uH;uniform sampler2D tF;') : null;
  // condensa: velo lattiginoso e gocce di misure diverse che rovesciano lo sfondo; qualche colata. Si ritira allargandosi dal foro; verso il foro corre un filo di vapore
  const uAp = { uAp: U(0), uAs: U(0), uH };
  const appanna = spec.appanna ? velino(per[spec.appanna.strato], spec.appanna.faccia, `
 float w=length(fwidth(q));vec2 dh=q-uH.xy;float r=length(dh),an=atan(dh.y,dh.x);float orlo=uAs*(1.+.05*sin(an*3.+1.)+.05*(n(q*.55+3.)-.5));float via=uAs<=0.?0.:1.-smoothstep(orlo-1.2-uAs*.22,orlo+.05,r);
 float neb=.62+.20*n(q*.22)+.12*n(q*.9+4.)+.06*n(q*5.);float ga=0.;vec3 gc=vec3(0.);
 for(int k=0;k<4;k++){float sc=k==0?.55:k==1?1.25:k==2?2.9:6.;float vis=1.-smoothstep(.16,.42,w*sc);if(vis<=0.)continue;vec2 p=q*sc+float(k)*17.3;vec2 i=floor(p);for(int a=-1;a<=1;a++)for(int b=-1;b<=1;b++){vec2 c=i+vec2(a,b);float s=h(c+3.1+float(k));if(s<(k==0?.72:k==1?.55:.30))continue;vec2 o=p-(c+.5+.8*(vec2(h(c),h(c+9.7))-.5));o.y*=o.y>0.?.82:1.06;float R=(.10+.34*h(c+5.5)*h(c+7.7))*(1.+.12*sin(atan(o.y,o.x)*3.+s*20.));float d=length(o)/R;if(d<1.){vec2 nn=o/R;float zz=sqrt(1.-d*d);float su=nn.y;vec3 fondo=mix(vec3(.34,.35,.37),vec3(.018,.040,.085),smoothstep(-.75,.35,su));fondo*=.55+.45*zz;float sp=pow(max(0.,dot(normalize(vec3(nn,zz)),normalize(vec3(-.5,.62,.6)))),60.);float m=smoothstep(1.,.88,d)*vis;ga=max(ga,m);gc=mix(gc,fondo+vec3(1.4)*sp,m);}}}
 // colate: strisce ripulite dalla goccia che scende
 for(int k=0;k<9;k++){float fk=float(k);float cx=(h(vec2(fk,1.))-.5)*${F(forma.w * 0.9)},y1=${F(forma.h / 2)}*(1.-1.1*h(vec2(fk,2.))),len=4.+13.*h(vec2(fk,3.));float x=cx+.28*sin(q.y*.7+fk)+.10*sin(q.y*2.3+fk*3.);float ww=.10+.10*h(vec2(fk,4.));float st=(1.-smoothstep(ww*.6,ww,abs(q.x-x)))*step(y1-len,q.y)*smoothstep(y1,y1-1.5,q.y);neb*=1.-.85*st;vec2 o=(q-vec2(cx+.28*sin((y1-len)*.7+fk)+.10*sin((y1-len)*2.3+fk*3.),y1-len))/vec2(ww*1.5,ww*2.);float d=length(o);if(d<1.){float m=smoothstep(1.,.85,d);ga=max(ga,m);gc=mix(gc,mix(vec3(.34,.35,.37),vec3(.018,.04,.085),smoothstep(-.7,.4,o.y))+vec3(1.3)*pow(max(0.,1.-length(o-vec2(-.35,.42))*2.6),2.),m);}}
 float bordo=smoothstep(1.,.80,dentro);vec3 lat=mix(vec3(.20,.225,.26),vec3(.40,.415,.44),smoothstep(-19.,15.,q.y*-1.+q.x*-.30));vec3 c=mix(lat,gc,ga);float a=max(neb*.96,ga)*uAp*(1.-via);
 float vap=0.;if(uAs>0.){float s=an*2.6+1.2*sin(r*.5);float f1=n(vec2(s*1.6,r*.55+uT*3.2)),f2=n(vec2(s*4.1+9.,r*.9+uT*4.1));vap=smoothstep(.52,.95,f1*.65+f2*.35)*exp(-r*.16)*smoothstep(uH.z,uH.z*3.,r)*smoothstep(0.,3.,uAs)*.38*uAp;}
 vec3 cf=mix(c,vec3(.86,.93,1.),vap*(1.-a));float af=a+vap*(1.-a);if(r<uH.z)discard;gl_FragColor=vec4(cf,clamp(af,0.,.97));`, uAp, 27, 'condensa', 'uniform float uAp,uAs;uniform vec3 uH;') : null;
  // centimetri quadrati incisi nella lastra: uno acceso, poi l'onda che accende tutti
  const uG = { uGr: U(0), uUno: U(0), uLin: U(0), uC0: U(new THREE.Vector2(...(spec.griglia ? spec.griglia.da : [0, 0]))) };
  const griglia = spec.griglia ? velino(per[spec.griglia.strato], spec.griglia.faccia, `
 vec2 c=floor(q),f=q-c;float d=length(c-uC0);float w=max(fwidth(q.x),fwidth(q.y));float acc=smoothstep(d-.2,d+1.1,uGr);float io=step(d,.5);acc=max(acc,io*uUno);vec2 m=min(f,1.-f);float li=1.-smoothstep(.014,.014+w*1.3,min(m.x,m.y));float onda=acc*(1.-smoothstep(0.,8.,uGr-d));
 vec3 inc=vec3(.55,.82,.80);float vic=exp(-d*.10);float a0=li*uLin*(.10+.34*vic);vec3 k=mix(vec3(.98,.125,.006)*(.52+.10*h(c)),vec3(1.5,.62,.28),clamp(li*.75+onda*.35,0.,1.));k+=io*uUno*vec3(.6,.13,.02)*(1.-acc*.0);gl_FragColor=vec4(mix(inc,k,acc),max(a0,acc*(.80+.15*li)));`, uG, 29, 'griglia', 'uniform float uGr,uUno,uLin;uniform vec2 uC0;') : null;
  // ---------------------------------------------------------------- graffio: solco sottile con labbri scheggiati e polvere che si stacca
  let graffio = null, polvere = null; const uR = { uR: U(0) };
  if (spec.graffio) { const S = per[spec.graffio.strato], cu = new THREE.CatmullRomCurve3(spec.graffio.punti.map((p) => V(p[0], p[1], 0))), n = 420, pos = [], u = [], l = [], idx = [], L0 = cu.getLength(), W = spec.graffio.largo ?? 0.05; for (let i = 0; i <= n; i++) { const f = i / n, p = cu.getPointAt(f), t = cu.getTangentAt(f); for (const s of [1, -1]) { pos.push(p.x - t.y * W * 3 * s, p.y + t.x * W * 3 * s, 0); u.push(f); l.push(s * 3); } if (i < n) { const b = i * 2; idx.push(b, b + 1, b + 2, b + 1, b + 3, b + 2); } }
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('u', new THREE.Float32BufferAttribute(u, 1)); g.setAttribute('l', new THREE.Float32BufferAttribute(l, 1)); g.setIndex(idx);
    graffio = new THREE.Mesh(g, new THREE.ShaderMaterial({ uniforms: uR, transparent: true, depthWrite: false, side: THREE.DoubleSide, vertexShader: 'attribute float u,l;varying float a,b;varying vec2 q;void main(){a=u;b=l;q=position.xy;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}', fragmentShader: `varying float a,b;varying vec2 q;uniform float uR;float h(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}float n(float x){float i=floor(x);return mix(h(vec2(i,1.)),h(vec2(i+1.,1.)),smoothstep(0.,1.,fract(x)));}
void main(){if(a>uR)discard;float s=a*${F(L0)};float cap=smoothstep(0.,.25,s)*smoothstep(0.,.03,${F(L0)}-s);float w=(.32+.42*n(s*2.3)+.25*n(s*11.))*cap;float x=b+.25*(n(s*3.1+7.)-.5);float fw=fwidth(b);float solco=1.-smoothstep(w,w+fw,abs(x));float lab=smoothstep(w*.2,w,x)*solco;float sch=step(.74,h(floor(vec2(s*16.,b*1.6+20.))))*smoothstep(w+1.1*n(s*6.+3.),w,abs(x))*cap;
 float d2=1.-smoothstep(.10,.10+fw,abs(x-1.5-.5*n(s*1.7)));d2*=step(.45,n(s*1.1+20.))*.35*cap;float fresco=.55*exp(-(uR-a)*${F(L0)}*1.6);vec3 c=mix(vec3(.30,.37,.42),vec3(.95,1.,1.02),clamp(lab+sch*.7+fresco,0.,1.));float al=max(solco*.92,max(sch*.75,d2));if(al<.01)discard;gl_FragColor=vec4(c,al);}` })); graffio.position.z = S.q.s / 2 + 0.01; graffio.renderOrder = 28; graffio.frustumCulled = false; graffio.userData.tinta = 'graffio'; S.g.add(graffio); graffio.userData.curva = cu;
    const NP = 90; polvere = new THREE.InstancedMesh(new THREE.TetrahedronGeometry(1), M({ c: '#dfeaec', r: 0.5, env: 0.8 }), NP); polvere.frustumCulled = false; polvere.renderOrder = 6; polvere.userData.tinta = 'graffio'; const P = [...Array(NP)].map((_, i) => ({ f: (i + rand()) / NP, a: rand() * 6.28, v: rand(), r: rand(), s: rand() })); S.g.add(polvere);
    polvere.userData.posa = (k, dur) => { let n = 0; for (const p of P) { if (p.f > k) continue; const e = (k - p.f) * dur, c = cu.getPointAt(p.f), v = 0.8 + 2.2 * p.v; D.position.set(c.x + Math.cos(p.a) * v * e * 0.7, c.y + Math.sin(p.a) * v * e * 0.5 - 4.2 * e * e, S.q.s / 2 + 0.05 + v * e * 0.8); D.rotation.set(p.a + e * 9 * p.r, e * 11 * p.v, p.s * 6); D.scale.setScalar((0.012 + 0.035 * p.s * p.s) * (1 - smoothstep(0.7, 1.4, e))); if (D.scale.x < 0.002) continue; D.updateMatrix(); polvere.setMatrixAt(n++, D.matrix); } polvere.count = n; polvere.instanceMatrix.needsUpdate = true; }; }
  // ---------------------------------------------------------------- frattura vera: la lastra e' gia' a pezzi; la fessura li apre, poi volano
  let rottura = null; if (spec.crepa) { const S = per[spec.crepa.strato], P = [spec.crepa.x, spec.crepa.y], uC = { uFr: U(0), uCar: S.u.uCar, uFl: S.u.uFl, uVolo: U(0) }; rottura = { S, uC, versioni: {} };
    rottura.crea = (meta) => { const g = new THREE.Group(), gm = pezzi(forma, S.q.s, P, spec.crepa.bracci ?? 11, meta, rng2(spec.crepa.seme ?? 5)), mat = new THREE.ShaderMaterial({ uniforms: { ...uC }, transparent: true, depthWrite: false, side: THREE.DoubleSide,
      vertexShader: `uniform vec3 centro;attribute float bd,lato,r0,ond;uniform float uFr,uFl;varying float vB,vL,vA;varying vec3 vN,vV;varying vec3 vQ;attribute vec2 giu;void main(){vA=smoothstep(0.,2.4,uFr-r0-ond);vB=bd;vL=lato;vec3 p=position;p.xy+=giu*vA*${F(Math.min(1, forma.w / 20))}*(.02+.05*fract(r0*7.31));vec2 q=(position.xy+centro.xy)/vec2(${F(forma.w / 2)},${F(forma.h / 2)});vQ=vec3(position.xy+centro.xy,position.z);p.z-=uFl*max(0.,1.-q.x*q.x)*max(0.,1.-q.y*q.y);vec4 m=modelViewMatrix*vec4(p,1.);vV=m.xyz;vN=normalMatrix*normal;gl_Position=projectionMatrix*m;}`,
      fragmentShader: TT.glsl(`precision highp float;varying float vB,vL,vA;varying vec3 vN,vV,vQ;uniform float uCar,uSeme2,uVolo;float h(vec2 p){vec3 a=fract(vec3(p.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}
void main(){vec3 N=normalize(vN),V=normalize(-vV);if(dot(N,V)<0.)N=-N;float nv=abs(dot(N,V));vec3 R=reflect(-V,N);float fr=.045+.955*pow(1.-nv,4.);
 // riflesso dello studio: due pannelli morbidi che ogni pezzo prende a modo suo
 float p1=smoothstep(.55,.95,dot(R,normalize(vec3(.55,.62,.55)))),p2=smoothstep(.72,.97,dot(R,normalize(vec3(-.75,.15,.62))));float faccia=.035+.42*p1+.24*p2+(.10+.16*uVolo)*uSeme2;
 float forza=mix(.22,1.,smoothstep(.28,.62,n(vQ.xy*.31+5.)));vec2 qi=vQ.xy-vec2(${F(P[0])},${F(P[1])});float ri=length(qi),ai=atan(qi.y,qi.x)*3.66+1.1*n(qi*.35+2.);float dl=abs(fract(ai)-.5)*ri/3.66;float fine_=(1.-smoothstep(.012,.012+max(fwidth(ri),.004)*1.3,dl))*step(.42,n(vec2(floor(ai)*3.1,ri*.55)))*smoothstep(.4,1.5,ri)*exp(-ri*.085)*vA*(1.-vL);float urto=exp(-ri*ri*.75)*vA*(.55+.45*n(qi*9.))*(1.-vL);
 float dv=max(fwidth(vB),.001);float bordo=vA*(1.-smoothstep(0.,.25+.75*n(vQ.xy*2.),vB))*(1.-vL);float gro=${F(Math.min(1, forma.w / 20))}*(.03+.13*n(vQ.xy*1.3+3.));float filo=vA*(1.-smoothstep(gro,gro+dv*1.2,vB))*(1.-vL);
 bordo*=forza;filo*=forza;vec3 teal=vec3(.20,.72,.66);vec3 c=vec3(.70,.88,.90)*faccia*(.35+fr*2.);float a=.05+fr*.5+faccia*.22;
 float gl=.35+.65*n(vQ.xy*vec2(3.1,2.3)+vQ.z*5.);c+=mix(teal*.5,vec3(.85,1.,.98),gl)*bordo*.16;a+=bordo*.10;c+=vec3(1.,1.06,1.06)*filo*(.30+1.0*gl);a+=filo*.75;c+=vec3(.75,.92,.92)*fine_*.40+vec3(.85,.98,1.)*urto*.6;a+=fine_*.35+urto*.6;
 if(vL>.5){float ez=abs(vQ.z)/${F(S.q.s / 2)};float sp=smoothstep(.80,1.,ez);float strie=pow(n(vec2(vQ.x*1.1+vQ.y*1.3,vQ.z*7.)),3.);c=(teal*(.10+.38*strie)+vec3(.8,1.,1.)*sp*.55*gl)*vA;a=(.10+.30*strie+.45*sp*gl)*vA;c*=forza;a*=mix(.35,1.,forza);}
 vec3 O=vec3(1.,.13,.008);float k=uCar*(1.-vL*.3);c=mix(c,O*(.45+.35*n(vQ.xy*.2))+vec3(1.,.55,.3)*filo*1.2,clamp(k,0.,1.)*.9);a=mix(a,.8,clamp(k,0.,1.)*.9);
 gl_FragColor=vec4(c,clamp(a,0.,.96));}`) });
      for (const p of gm) { const m = mat.clone(); m.uniforms = { ...mat.uniforms, uFr: uC.uFr, uCar: uC.uCar, uFl: uC.uFl, uVolo: uC.uVolo, centro: U(V(p.c[0], p.c[1], 0)), uSeme2: U(p.k[0]) }; const o = new THREE.Mesh(p.geo, m); o.frustumCulled = false; o.renderOrder = 10 + S.i; o.userData.tinta = S.nome; o.userData.fermo = p; o.position.set(p.c[0], p.c[1], 0); g.add(o); } S.g.add(g); return g; };
    rottura.di = (meta) => (rottura.versioni[meta] = rottura.versioni[meta] || rottura.crea(meta)); }
  // ---------------------------------------------------------------- sagoma tratteggiata: dov'era la lastra prima di piegarsi (sul piano del taglio)
  let sagoma = null; if (spec.sagoma) { const S = per[spec.sagoma.strato], Y = mezzaAltezza(forma, 0) - 0.4, passo = spec.sagoma.passo ?? 1.5, L = []; for (const f of [0.5, -0.5]) for (let y = -Y; y < Y - passo * 0.5; y += passo) L.push([y + passo * 0.27, f * S.q.s]); sagoma = new THREE.InstancedMesh(new THREE.BoxGeometry(0.02, passo * 0.54, spec.sagoma.grosso ?? 0.09), new THREE.MeshBasicMaterial({ color: '#cfd6dc', transparent: true, depthTest: false }), L.length); L.forEach(([y, z], i) => { D.position.set(0.06, y, z); D.rotation.set(0, 0, 0); D.scale.setScalar(1); D.updateMatrix(); sagoma.setMatrixAt(i, D.matrix); }); sagoma.renderOrder = 40; sagoma.frustumCulled = false; sagoma.userData.tinta = 'sagoma'; S.g.add(sagoma); }
  // anello di luce attorno al foro: "eccolo"
  let faro = null; if (foro) { faro = new THREE.Mesh(new THREE.RingGeometry(0.94, 1, 96), new THREE.MeshBasicMaterial({ color: '#ffffff', transparent: true, depthWrite: false, depthTest: false, side: THREE.DoubleSide })); faro.position.set(foro.x, foro.y, foroSu.s / 2 + 0.03); faro.renderOrder = 41; faro.userData.tinta = foroSu.nome; per[foroSu.nome].g.add(faro);
    const al = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.ShaderMaterial({ uniforms: { uA: U(0) }, transparent: true, depthWrite: false, depthTest: false, blending: THREE.AdditiveBlending, vertexShader: 'varying vec2 q;void main(){q=position.xy;vec4 c=modelViewMatrix*vec4(0.,0.,0.,1.);float s=length(modelMatrix[0].xyz);gl_Position=projectionMatrix*(c+vec4(position.xy*s,0.,0.));}', fragmentShader: 'varying vec2 q;uniform float uA;void main(){float r=length(q);if(r>1.)discard;float a=pow(1.-r,2.2)*uA;gl_FragColor=vec4(vec3(.75,.95,1.)*a,a);}' })); al.renderOrder = 40; al.scale.setScalar(5.5); al.frustumCulled = false; al.userData.tinta = foroSu.nome; faro.add(al); faro.userData.alone = al.material.uniforms.uA; }
  // ---------------------------------------------------------------- posa: dallo stato alla scena
  function posa(s) {
    const S = { ...STATO0, ...s }; liv.uX.value = S.taglio; uBv.value = S.bordi ?? 1; const inSez = Math.abs(S.taglio) < forma.w / 2; telaio.visible = !S.nascondi.telaio; tappiT.visible = Math.abs(S.taglio) < 1e-3;
    strati.forEach((q, i) => {
      const verso = i - (strati.length - 1) / 2, k = Array.isArray(S.separa) ? S.separa[i] : S.separa; q.g.position.z = q.z - verso * (spec.esploso ?? 9) * k; q.g.visible = !S.nascondi[q.nome]; facce(q, S.taglio);
      q.u.uFl.value = S.flette[q.nome] || 0; q.u.uCar.value = S.carico[q.nome] || 0; q.u.uSp.value = S.spento[q.nome] || 0; q.u.uLampo.value = (S.lampo && S.lampo[q.nome]) ?? 1e4; const rot = rottura && rottura.S === q && (S.crepa > 0 || S.volo >= 0); for (const c of q.corpi) { c.c.visible = !rot; c.t.visible = !rot && inSez; }
    });
    if (rottura) { for (const g of Object.values(rottura.versioni)) g.visible = false; if (S.crepa > 0 || S.volo >= 0) { const g = rottura.di(inSez ? 1 : 0); g.visible = true; rottura.uC.uVolo.value = S.volo >= 0 ? 1 : 0; rottura.uC.uFr.value = S.volo >= 0 ? 90 : S.crepa * 48; for (const o of g.children) { const p = o.userData.fermo, tt = Math.max(0, S.volo - p.d * 0.010 - 0.05 * p.k[0]); let e = p.resta ? 0 : tt; const v = (26 + 20 * p.k[1]) * (spec.crepa.verso ?? -1), fr = 1 - Math.exp(-e * 1.5), sp = fr / 1.5; o.position.set(p.c[0] + (p.c[0] - spec.crepa.x) * 0.34 * sp * (0.6 + p.k[2]), p.c[1] + (p.c[1] - spec.crepa.y) * 0.34 * sp * (0.6 + p.k[3]) - 2.2 * e * e, v * sp); const an = sp * (1.6 + 4.2 * p.k[2]) * (p.k[3] > 0.5 ? 1 : -1); o.quaternion.setFromAxisAngle(V(p.k[1] - 0.5, p.k[2] - 0.5, 0.35 * (p.k[3] - 0.5)).normalize(), an); } } }
    for (const [, f] of Object.entries(file)) f.m.visible = false; for (const [n, f] of Object.entries(file)) { const k = S.frecce[n] || 0; f.m.visible = k > 0.001; if (!f.m.visible) continue; const { o, S: q, L } = f, lato = o.lato === 'fuori' ? -1 : 1, fl = S.flette[o.strato] || 0, bat = 1 + 0.05 * Math.sin(S.t * 7); L.forEach(([x, y], i) => { const r = o.onda ? clamp01((k * 40 - Math.hypot(x - o.onda[0], y - o.onda[1])) / 3.2) : clamp01(k * 1.35 - 0.35 * (i % 7) / 7), e = ease.outCubic(r), ln = (o.lunga ?? 1.1) * e * bat, ax = Math.max(0, 1 - ((2 * x) / forma.w) ** 2) * Math.max(0, 1 - ((2 * y) / forma.h) ** 2); D.position.set(x, y, q.g.position.z + lato * (q.q.s / 2 + 0.03 + (o.stacco ?? 0.5) * (1 - e)) - fl * ax); D.rotation.set(0, lato < 0 ? Math.PI : 0, 0); const g = (o.grossa ?? 0.9) * smoothstep(0, 0.25, r); D.scale.set(g, g, Math.max(1e-4, ln)); D.updateMatrix(); f.m.setMatrixAt(i, D.matrix); }); f.m.instanceMatrix.needsUpdate = true; }
    if (brina) { uBr.uBr.value = S.brina; brina.visible = S.brina > 0; } if (appanna) { uAp.uAp.value = S.appanna; uAp.uAs.value = S.asciuga; appanna.visible = S.appanna > 0; } if (griglia) { uG.uGr.value = S.griglia; uG.uUno.value = S.uno; uG.uLin.value = S.linee ?? 1; griglia.visible = S.griglia > 0 || S.uno > 0 || S.linee > 0; }
    if (graffio) { uR.uR.value = S.riga; graffio.visible = polvere.visible = S.riga > 0; if (S.riga > 0) polvere.userData.posa(S.riga, S.durataRiga ?? 1.4); } if (sagoma) { sagoma.visible = S.sagoma > 0; sagoma.material.opacity = S.sagoma; } if (faro) { faro.visible = S.faro > 0; const r = (S.faroR ?? spec.faro ?? 1.6) * (1 + 1.6 * (1 - ease.outCubic(clamp01(S.faro)))); faro.scale.setScalar(r); faro.material.opacity = clamp01(S.faro) * 0.95; faro.userData.alone.value = clamp01(S.faro) * 0.6; }
  }
  const mondo = (S, x, y, dz = 0) => { gruppo.updateMatrixWorld(); return V(x, y, dz).applyMatrix4(S.g.matrixWorld); }, faccia = (n) => [per[n].z + per[n].q.s / 2, per[n].z - per[n].q.s / 2];
  return { gruppo, strati, per, posa, foro, forma, telaio, faccia, graffio, zA, zB, rottura, punto: (n, x, y, f = 0) => mondo(per[n], x, y, (f * per[n].q.s) / 2) };
}
const rng2 = (s) => { let k = (s * 7919) % 2147483647 || 1; return () => { k = (k * 16807) % 2147483647; return k / 2147483647; }; };

/** Pezzi di una lastra rotta: raggi storti dal punto d'urto, anelli spezzati, bordi frastagliati. meta = 1: solo la parte dietro il piano del taglio (x <= 0). */
export function pezzi(forma, s, P, N, meta, rnd) {
  const RR = [0, 1.1, 2.7, 5.2, 8.8, 13.6, 20, 29, 44].map((r) => r * Math.min(1, forma.w / 20)), A = [], a0 = rnd() * 6.28; for (let i = 0; i < N; i++) A.push(a0 + ((i + 0.62 * (rnd() - 0.5)) / N) * Math.PI * 2);
  const nodo = RR.map((r, j) => A.map((a, i) => { const rr = r * (0.82 + 0.40 * rnd()), aa = a + (rnd() - 0.5) * 0.20 * Math.min(1, j / 2) + 0.05 * Math.sin(j * 1.7 + i); return [P[0] + Math.cos(aa) * rr, P[1] + Math.sin(aa) * rr]; }));
  const H = (x) => { const v = Math.sin(x * 127.1) * 43758.5453; return v - Math.floor(v); };
  // lato fra due nodi, sempre lo stesso da qualunque pezzo lo si guardi
  const lato = (a, b) => { const giro = a[0] + a[1] * 1.7 > b[0] + b[1] * 1.7, p = giro ? b : a, q = giro ? a : b, l = Math.hypot(q[0] - p[0], q[1] - p[1]), n = Math.max(2, Math.min(9, Math.round(l / 0.9))), nx = -(q[1] - p[1]) / (l || 1), ny = (q[0] - p[0]) / (l || 1), o = []; for (let i = 0; i <= n; i++) { const f = i / n, w = Math.sin(f * Math.PI) * l * 0.05 * (H(p[0] * 3.1 + p[1]) - 0.5) * 2 + (i && i < n ? (H(p[0] + p[1] * 5.3 + i * 1.37) - 0.5) * Math.min(0.34, l * 0.07) : 0); o.push([lerp(p[0], q[0], f) + nx * w, lerp(p[1], q[1], f) + ny * w]); } if (giro) o.reverse(); return o; };
  const tagli = bordo(forma, 72).map((b) => [b.nx, b.ny, b.x * b.nx + b.y * b.ny]); if (meta) tagli.push([1, 0, 0]);
  const ritaglia = (pol) => { let tocca = false; for (const [nx, ny, d] of tagli) { const o = []; for (let i = 0; i < pol.length; i++) { const a = pol[i], b = pol[(i + 1) % pol.length], da = a[0] * nx + a[1] * ny - d, db = b[0] * nx + b[1] * ny - d; if (da <= 0) o.push(a); if (da <= 0 !== db <= 0) { const f = da / (da - db); o.push([lerp(a[0], b[0], f), lerp(a[1], b[1], f), 1]); if (nx !== 1 || ny !== 0) tocca = true; } } pol = o; if (pol.length < 3) return null; } return { pol, tocca }; };
  const out = []; for (let i = 0; i < N; i++) { const k = (i + 1) % N; let j = 0; while (j < RR.length - 1) { let j2 = j + 1; while (j2 < RR.length - 1 && rnd() < (j2 < 2 ? 0 : 0.28)) j2++; // qualche raggio salta un anello: pezzi lunghi e pezzi corti
      const giro = []; for (let m = j; m < j2; m++) giro.push(...lato(nodo[m][i], nodo[m + 1][i]).slice(0, -1)); giro.push(...lato(nodo[j2][i], nodo[j2][k]).slice(0, -1)); for (let m = j2; m > j; m--) giro.push(...lato(nodo[m][k], nodo[m - 1][k]).slice(0, -1)); if (j > 0) giro.push(...lato(nodo[j][k], nodo[j][i]).slice(0, -1)); j = j2;
      let pol = giro.filter((p, q) => { const b = giro[(q + 1) % giro.length]; return Math.hypot(p[0] - b[0], p[1] - b[1]) > 1e-4; }); if (pol.length < 3) continue; let ar = 0; pol.forEach((p, q) => { const b = pol[(q + 1) % pol.length]; ar += p[0] * b[1] - b[0] * p[1]; }); if (ar < 0) pol.reverse(); const R = ritaglia(pol); if (!R) continue; pol = R.pol.filter((p, q, L) => { const b = L[(q + 1) % L.length]; return Math.hypot(p[0] - b[0], p[1] - b[1]) > 2e-3; }); if (pol.length < 3) continue; ar = 0; let cx = 0, cy = 0; pol.forEach((p, q) => { const b = pol[(q + 1) % pol.length], w = p[0] * b[1] - b[0] * p[1]; ar += w; cx += (p[0] + b[0]) * w; cy += (p[1] + b[1]) * w; }); if (Math.abs(ar) < 0.02) continue; cx /= 3 * ar; cy /= 3 * ar;
      out.push(pezzo(pol, [cx, cy], s, P, R.tocca, [rnd(), rnd(), rnd(), rnd()], Math.abs(ar) / 2)); } }
  return out;
}
function pezzo(pol, c, s, P, tocca, k, area) {
  const n = pol.length, pos = [], nor = [], bd = [], lat = [], r0 = [], ond = [], giu = [], idx = [], h = s / 2, orlo = Math.min(0.34, Math.sqrt(area) * 0.22);
  const inn = pol.map((p, i) => { const a = pol[(i + n - 1) % n], b = pol[(i + 1) % n]; let x = -(b[1] - a[1]), y = b[0] - a[0]; const l = Math.hypot(x, y) || 1; return [x / l, y / l]; }), R = pol.map((p) => Math.hypot(p[0] - P[0], p[1] - P[1])), O = pol.map((p, i) => { const b = pol[(i + 1) % n], q = [p[0] - P[0], p[1] - P[1]], l = Math.hypot(...q) || 1, d = [b[0] - p[0], b[1] - p[1]], m = Math.hypot(...d) || 1; return Math.abs((q[0] * d[0] + q[1] * d[1]) / (l * m)) < 0.6 ? 11 : 0; }); // gli anelli si aprono dopo i raggi: seconda ondata
  const put = (x, y, z, nx, ny, nz, b, l, i) => { pos.push(x - c[0], y - c[1], z); nor.push(nx, ny, nz); bd.push(b); lat.push(l); r0.push(R[i]); ond.push(O[i]); giu.push(...inn[i]); return pos.length / 3 - 1; };
  for (const z of [1, -1]) { const e = pol.map((p, i) => put(p[0], p[1], z * h, 0, 0, z, 0, 0, i)), d = pol.map((p, i) => put(p[0] + inn[i][0] * orlo, p[1] + inn[i][1] * orlo, z * h, 0, 0, z, 1, 0, i)); for (let i = 0; i < n; i++) { const j = (i + 1) % n; z > 0 ? idx.push(e[i], e[j], d[i], e[j], d[j], d[i]) : idx.push(e[i], d[i], e[j], e[j], d[i], d[j]); } const T = THREE.ShapeUtils.triangulateShape(pol.map((p, i) => new THREE.Vector2(p[0] + inn[i][0] * orlo, p[1] + inn[i][1] * orlo)), []); for (const t of T) z > 0 ? idx.push(d[t[0]], d[t[1]], d[t[2]]) : idx.push(d[t[0]], d[t[2]], d[t[1]]); }
  for (let i = 0; i < n; i++) { const j = (i + 1) % n, a = pol[i], b = pol[j], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1, nx = (b[1] - a[1]) / l, ny = -(b[0] - a[0]) / l, q = [put(a[0], a[1], h, nx, ny, 0, 0, 1, i), put(b[0], b[1], h, nx, ny, 0, 0, 1, j), put(a[0], a[1], -h, nx, ny, 0, 0, 1, i), put(b[0], b[1], -h, nx, ny, 0, 0, 1, j)]; idx.push(q[0], q[2], q[1], q[1], q[2], q[3]); }
  const g = new THREE.BufferGeometry(); for (const [nn, a, q] of [['position', pos, 3], ['normal', nor, 3], ['bd', bd, 1], ['lato', lat, 1], ['r0', r0, 1], ['ond', ond, 1], ['giu', giu, 2]]) g.setAttribute(nn, new THREE.Float32BufferAttribute(a, q)); g.setIndex(idx); return { geo: g, c, k, d: Math.hypot(c[0] - P[0], c[1] - P[1]), resta: tocca && k[0] < 0.62, area };
}

/** Brina a felci: rami che crescono dal bordo del foro verso fuori, con barbe laterali. R = luce del cristallo, A = quanto copre. */
function felci(raggio, rf, lato = 1536) {
  const c = document.createElement('canvas'); c.width = c.height = lato; const x = c.getContext('2d'), k = lato / 2 / raggio, rnd = rng2(23); x.translate(lato / 2, lato / 2); x.lineCap = 'round';
  const nebbia = x.createRadialGradient(0, 0, rf * k, 0, 0, raggio * 0.72 * k); nebbia.addColorStop(0, 'rgba(150,150,150,.20)'); nebbia.addColorStop(0.35, 'rgba(120,120,120,.10)'); nebbia.addColorStop(1, 'rgba(100,100,100,0)'); x.fillStyle = nebbia; x.beginPath(); x.arc(0, 0, raggio * k, 0, 7); x.fill();
  const tratto = (a, b, w, l, al) => { x.strokeStyle = `rgba(${l},${l},${l},${al})`; x.lineWidth = w; x.beginPath(); x.moveTo(a[0], a[1]); x.lineTo(b[0], b[1]); x.stroke(); };
  function ramo(p, an, lun, w, liv) { const n = Math.max(3, Math.round(lun / (liv ? 5 : 7))); let q = p, a = an; const cur = (rnd() - 0.5) * (liv ? 0.5 : 0.9); for (let i = 0; i < n; i++) { const f = i / n, st = lun / n; a += cur / n + (rnd() - 0.5) * 0.05; const z = [q[0] + Math.cos(a) * st, q[1] + Math.sin(a) * st], r = Math.hypot(...z) / k / raggio, al = Math.max(0, 1 - r ** 3) * (0.75 + 0.25 * rnd()); if (r > 0.98) return; tratto(q, z, Math.max(0.7, w * (1 - 0.8 * f)), Math.round(150 + 105 * rnd()), al * (liv === 2 ? 0.55 : 0.9)); if (liv < 2) for (const s of [1, -1]) if (rnd() < 0.86) ramo(z, a + s * (0.95 + 0.12 * rnd()), lun * (liv ? 0.26 : 0.20) * (1 - f) ** 0.7 * (0.5 + 0.7 * rnd()) + 2, w * 0.5, liv + 1); q = z; } }
  for (let i = 0; i < 17; i++) { const a = ((i + rnd() * 0.8) / 17) * Math.PI * 2, r0 = rf * (1.04 + 0.1 * rnd()) * k; ramo([Math.cos(a) * r0, Math.sin(a) * r0], a + (rnd() - 0.5) * 0.7, raggio * k * (0.25 + 0.70 * rnd() ** 1.6), 3.4, 0); }
  const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.NoColorSpace; t.generateMipmaps = true; t.minFilter = THREE.LinearMipmapLinearFilter; t.anisotropy = 4; t.premultiplyAlpha = false; return t;
}

/**
 * Aria come granelli: tanti = tanta pressione. Tre zone: dentro, intercapedine, fuori. Attraversa il foro, riempie, scappa se la lastra esterna cede.
 * A: { dentro, fuori (nomi delle lastre), zona:[y0,y1], zDentro, zFuori, profondo, passo, granello, passoGap, granelloGap, evita(x,y,z) }
 * stato: dentro, fuori, colma (raggio riempito dal foro; >=90 = piena), passaggio, preme, fuga
 */
export function creaAria(liv, L, A) {
  const M = creaM(liv), gruppo = new THREE.Group(), zI = L.faccia(A.dentro), zF = L.faccia(A.fuori), foro = L.foro, forma = L.forma, gr = A.granello ?? 0.075, ps = A.passo ?? 0.44, GR = [], pav = (x) => x - Math.floor(x), casoN = (i, j, k, m) => pav(Math.sin(i * 127.1 + j * 311.7 + k * 74.7 + m * 53.3) * 43758.5453), [ya, yb] = A.zona, gap = zI[1] - zF[0], prof = A.profondo ?? 6;
  const metti = (reg, za, zb, passo, r) => { const nz = Math.max(1, Math.round((zb - za) / passo)), dz = (zb - za) / nz, ny = Math.round((yb - ya) / passo), nx = Math.max(2, Math.floor(prof / passo)); for (let i = 0; i < nx; i++) for (let j = 0; j < ny; j++) for (let k = 0; k < nz; k++) { const c = (m) => casoN(i, j, k + (reg === 'f' ? 100 : reg === 'g' ? 200 : 0), m), of = (i % 2) * 0.5, g = { reg, R: r * (0.86 + 0.28 * c(8)), x: -0.05 - r * 1.2 - (i + 0.35 * c(1)) * passo, y: ya + (j + 0.5 + of * 0.9 + 0.5 * (c(2) - 0.5)) * passo, z: za + (k + 0.5 + 0.5 * (c(3) - 0.5) + (reg === 'g' ? 0 : of * 0.6 - 0.15)) * dz, r: c(4), a: c(5) * 6.283, b: c(6) * 6.283, v: 0.7 + 0.6 * c(7) }; g.z = Math.min(zb - r, Math.max(za + r, g.z)); if (reg === 'g' && ((2 * Math.abs(g.x)) / forma.w) ** forma.n + ((2 * Math.abs(g.y)) / (forma.h - 1.4)) ** forma.n > 1) continue; if (A.evita && A.evita(g.x, g.y, g.z, r)) continue; GR.push(g); } };
  metti('d', zI[0], zI[0] + A.zDentro, ps, gr); metti('f', zF[1] - A.zFuori, zF[1], ps, gr); metti('g', zF[0], zI[1], A.passoGap ?? Math.min(ps, gap / 2), A.granelloGap ?? gr);
  const y0c = A.crepa ? A.crepa[1] : 0, fo = foro || { x: 0, y: 0, r: 0 }; for (const g of GR) { g.d = Math.hypot(g.x - fo.x, g.y - fo.y); g.e = Math.hypot(g.y - y0c, g.x); }
  const mat = M({ c: A.colore || '#9ccbef', r: 0.42, env: 0.5, glsl: 'luce=vec3(.012,.026,.040);' }), gran = new THREE.InstancedMesh(new THREE.SphereGeometry(1, 13, 9), mat, GR.length); gran.frustumCulled = false; gran.castShadow = false; gran.receiveShadow = true; gran.userData.tinta = 'aria'; gruppo.add(gran); const mG = new THREE.Matrix4(), cG = new THREE.Color(); gran.setColorAt(0, cG);
  function posaGranelli(S) {
    const t = S.t, preme = S.preme || 0, Rp = fo.r, colma = S.colma || 0, fuga = S.fuga || 0, pas = S.passaggio || 0; let n = 0; const fI = (S.flette || {})[A.dentro] || 0, fF = (S.flette || {})[A.fuori] || 0, am = ps * 0.10;
    for (const g of GR) { const gr = g.R;
      let x = g.x, y = g.y, z = g.z, k = 1; x += -am * (1 + Math.sin(t * 1.1 * g.v + g.a)) * 0.4; y += am * Math.sin(t * 1.3 * g.v + g.b); z += (g.reg === 'g' ? 0.15 : 1) * am * Math.sin(t * 1.0 * g.v + g.a + 1.7); const fl = Math.max(0, 1 - ((2 * y) / forma.h) ** 2) * Math.max(0, 1 - ((2 * x) / forma.w) ** 2);
      if (g.reg === 'd') { k = smoothstep(g.r - 0.06, g.r + 0.02, (S.dentro ?? 1) * 1.02); const u = z - zI[0], pr = preme * (0.10 + 0.05 * Math.sin(t * 7)); z = zI[0] + Math.max(gr * 1.1, u * (1 - pr * Math.exp(-u / A.zDentro * 3))) - fI * fl; if (pas > 0 && foro) { const c = Math.hypot(x - foro.x, y - foro.y, u) / (ps * 6), q = 0.42 * pas * Math.exp(-c * 2.2); x = lerp(x, foro.x, q); y = lerp(y, foro.y, q); } }
      else if (g.reg === 'f') { k = smoothstep(g.r - 0.05, g.r + 0.05, S.fuori ?? 1); z -= (1 - k) * A.zFuori * 0.4 + fF * fl; if (fuga > 0) z -= fuga * 3 * Math.exp(-(g.e ** 2) / 60); }
      else { if (colma <= 0) continue; const u = colma >= 90 ? 1 : clamp01((colma - g.d * 0.78 - 0.55 * g.r) / 1.25); if (u <= 0) continue; if (u < 1 && foro) { // cabina -> foro -> posto suo
          const an = g.a, rr = Math.max(0, Rp - gr) * 0.8 * Math.sqrt(g.r), hx = foro.x + Math.cos(an) * rr, hy = foro.y + Math.sin(an) * rr, x0 = hx - 0.25 * Math.abs(Math.cos(an)) * (0.4 + g.r), y0 = hy + Math.sin(an) * (0.35 + 0.7 * g.r), z0 = zI[0] + 0.9; if (u < 0.34) { const f = ease.inOutSine(u / 0.34); x = lerp(x0, hx, f); y = lerp(y0, hy, f); z = lerp(z0, zI[0], f); } else if (u < 0.46) { const f = (u - 0.34) / 0.12; x = hx; y = hy; z = lerp(zI[0], zI[1], f); } else { const f = ease.outCubic((u - 0.46) / 0.54); x = lerp(hx, x, f); y = lerp(hy, y, f); z = lerp(zI[1], z, ease.outCubic(clamp01(f * 1.3))); } k = smoothstep(0, 0.1, u); x = Math.min(x, -gr * 0.6); }
        z -= lerp(fI, fF, clamp01((zI[1] - z) / (gap || 1))) * fl;
        if (fuga > 0) { const e = Math.max(0, fuga - g.e * 0.012 - 0.05 * g.r); if (e > 0) { const f = 1 - Math.exp(-e * 2.1); z -= f * (A.zFuori * (0.7 + 1.1 * g.r)); y += (y - y0c) * f * 0.55 * (0.3 + g.v) ; x -= f * 3 * g.v; k *= 1 - smoothstep(0.75, 0.98, f); } } }
      if (k < 0.02) continue; mG.makeScale(gr * k, gr * k, gr * k); mG.setPosition(x, y, z); cG.setScalar(lerp(1.1, 0.10, clamp01(-x / (prof * 0.95)) ** 0.75)); gran.setColorAt(n, cG); gran.setMatrixAt(n++, mG);
    }
    gran.count = n; gran.instanceMatrix.needsUpdate = true; if (gran.instanceColor) gran.instanceColor.needsUpdate = true;
  }
  // fili d'aria: linee di corrente attraverso il foro (iperboli, come in un orifizio), con impulsi che viaggiano
  const uFi = { uT: liv.uT, uK: U(0), uTesta: U(0) }, filiM = new THREE.ShaderMaterial({ uniforms: uFi, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, vertexShader: 'attribute float seme;varying float u,m,f;void main(){u=uv.x;m=seme;vec4 p=modelViewMatrix*vec4(position,1.);f=abs(dot(normalize(normalMatrix*normal),normalize(-p.xyz)));gl_Position=projectionMatrix*p;}',
    fragmentShader: 'varying float u,m,f;uniform float uT,uK,uTesta;void main(){float s=fract(u*1.6-uT*.95+m);float p=smoothstep(0.,.75,s)*smoothstep(1.,.93,s);float a=(.07+p)*smoothstep(0.,.10,u)*smoothstep(1.,.80,u)*step(u,uTesta)*f*uK;gl_FragColor=vec4(mix(vec3(.30,.62,.95),vec3(.85,.96,1.),p)*a*.80,a);}' }), fili = new THREE.Group(), rand = rng2(41);
  if (foro) { const zc = (zI[0] + zI[1]) / 2, nA = 13, nB = 4;
    for (let b = 0; b < nB; b++) for (let a = 0; a < nA; a++) { // mezzo giro dietro il piano del taglio (x < taglio)
      const nu = [0.12, 0.42, 0.74, 0.96][b], an = Math.PI / 2 + ((a + (b % 2) * 0.5) / (nA - 1)) * Math.PI, r0 = foro.r * nu, P = [], cx = Math.cos(an), cy = Math.sin(an), ap = Math.asin(Math.min(0.995, nu)) * 0.93;
      for (let i = 0; i <= 26; i++) { const m = lerp(3.5, 0, i / 26), r = foro.r * Math.cosh(m) * Math.sin(ap), zz = zc + foro.r * Math.sinh(m) * Math.cos(ap) + (zI[0] - zc) * smoothstep(0, 0.6, m); P.push(V(foro.x + cx * Math.max(r, r0 * 0.96), foro.y + cy * Math.max(r, r0 * 0.96), zz)); }
      const q = P.at(-1), R1 = 0.9 + 1.5 * nu + 0.5 * rand(), zl = zI[1] - gap * (0.88 - 0.62 * nu); for (let i = 1; i <= 26; i++) { const f = i / 26, r = lerp(r0, r0 + R1 * 2.2, Math.pow(f, 1.7)); P.push(V(foro.x + cx * r, foro.y + cy * r, lerp(q.z, zl, ease.outCubic(f)))); }
      const g = new THREE.TubeGeometry(new THREE.CatmullRomCurve3(P), 110, 0.0085, 6, false); g.setAttribute('seme', new THREE.Float32BufferAttribute(new Float32Array(g.attributes.position.count).fill(rand()), 1)); const m = new THREE.Mesh(g, filiM); m.frustumCulled = false; m.renderOrder = 34; m.userData.tinta = 'aria'; fili.add(m); }
  } gruppo.add(fili);
  return { gruppo, posa: (S) => { posaGranelli(S); fili.visible = (S.passaggio || 0) > 0; uFi.uK.value = clamp01((S.passaggio || 0) * 3); uFi.uTesta.value = S.passaggio || 0; }, quanti: GR.length };
}
/** Centri delle celle da `p` centimetri che stanno dentro al bordo. */
function celle(f, p) { const L = []; for (let y = -Math.floor(f.h / 2 / p); y < f.h / 2 / p; y++) for (let x = -Math.floor(f.w / 2 / p); x < f.w / 2 / p; x++) { const X = (x + 0.5) * p, Y = (y + 0.5) * p; if (Math.abs((2 * X) / (f.w - 1)) ** f.n + Math.abs((2 * Y) / (f.h - 1)) ** f.n < 1) L.push([X, Y]); } return L; }
/** Eventi del contratto: da un avanzamento k (0..1) allo stato. Generali: nessuno sa di che oggetto si parla. */
export const EVENTI = {
  seziona: (S, k, a) => { S.taglio = lerp(a.da ?? 14, a.a ?? 0, k); },
  apre: (S, k, a) => { S.separa = lerp(a.da ?? 0, a.a ?? 1, k); },
  apreInFila: (S, k, a) => { S.separa = a.n.map((v, i) => v * ease.inOutCubic(clamp01(k * 1.5 - 0.25 * i))); },
  chiudeInFila: (S, k, a) => { S.separa = a.n.map((v, i) => v * (1 - ease.inOutCubic(clamp01(k * 1.4 - 0.2 * i)))); },
  attraversa: (S, k) => { S.passaggio = k; },
  riempie: (S, k, a) => { if (a.dove === 'intercapedine') S.colma = lerp(a.da ?? 0, a.a ?? 6, k); else S[a.dove] = lerp(a.da ?? 0, a.a ?? 1, k); },
  spinge: (S, k, a) => { S.frecce = { ...S.frecce }; for (const f of a.frecce) S.frecce[f] = lerp(a.da ?? 0, a.a ?? 1, k); if (a.preme) S.preme = k; },
  carica: (S, k, a) => { S.carico = { ...S.carico, [a.strato]: lerp(a.da ?? 0, a.a ?? 1, k) }; if (a.flette !== undefined) S.flette = { ...S.flette, [a.strato]: lerp(a.fda ?? 0, a.flette, k) }; },
  confronta: (S, k, a) => { S.spento = { ...S.spento }; for (const n of a.spegne || []) S.spento[n] = k; },
  accende: (S, k, a) => { if (a.griglia !== undefined) S.griglia = lerp(0, a.griglia, k); if (a.uno) S.uno = Math.max(S.uno || 0, k); if (a.strato) S.carico = { ...S.carico, [a.strato]: k * (a.a ?? 1) }; },
  indica: (S, k, a) => { S.faro = k; if (a.r) S.faroR = a.r; },
  lampo: (S, k, a) => { S.lampo = { [a.strato]: lerp(a.da, a.a, k) }; },
  ricorda: (S, k) => { S.sagoma = k; },
  graffia: (S, k, a) => { S.riga = k; S.durataRiga = a.durata; },
  incrina: (S, k) => { S.crepa = k; },
  cede: (S, k, a) => { S.volo = k * (a.durata ?? 1); S.fuga = S.volo; },
  asciuga: (S, k, a) => { S.asciuga = lerp(a.da ?? 0, a.a ?? 45, k); },
};
