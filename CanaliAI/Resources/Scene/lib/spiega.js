// Motore delle spiegazioni: atti -> piani (tagli) -> immagini (eventi agganciati alla parola). Generale: non sa di che cosa parla il video.
//   piano:    { da, ambiente, base (stato), cam: [[t, {m,az,el,d,fov,rol}]...], campioni }
//   immagine: { parola, f, n, evento, args, durata, prima, dopo, copre, soggetto }
// Ogni cosa dipende solo da t. Testi, etichette e righello si disegnano nel canvas finale; il righello legge la scala della camera.
import { THREE, createStage, clamp01, lerp, ease, smoothstep } from './stage.js';
import { numero } from './scienza-misure.js';
export { THREE, clamp01, lerp, ease, smoothstep };

/** Curva unica e morbida fra chiavi [t, valore]: monotona (mai oltre i valori dati), partenza e arrivo gia' in movimento quanto dice `vivo`. */
export function curva(K, t, vivo = 0.0) {
  const n = K.length; if (n === 1 || t <= K[0][0]) return K[0][1]; if (t >= K[n - 1][0]) return K[n - 1][1]; let i = 0; while (t > K[i + 1][0]) i++;
  const s = (j) => (K[j + 1][1] - K[j][1]) / (K[j + 1][0] - K[j][0]), m = (j) => { if (j === 0) return s(0) * vivo; if (j === n - 1) return s(n - 2) * vivo; const a = s(j - 1), b = s(j); return a * b <= 0 ? 0 : (2 * a * b) / (a + b); };
  const h = K[i + 1][0] - K[i][0], x = (t - K[i][0]) / h, x2 = x * x, x3 = x2 * x; return (2 * x3 - 3 * x2 + 1) * K[i][1] + (x3 - 2 * x2 + x) * h * m(i) + (-2 * x3 + 3 * x2) * K[i + 1][1] + (x3 - x2) * h * m(i + 1);
}
const CAM0 = { az: 0, el: 0, d: 50, fov: 30, rol: 0 };
/** Camera attorno a un punto: distanza in scala logaritmica (avvicinarsi di 10 volte e' un moto uniforme per l'occhio). */
export function camera(cam, K, t, vivo, su = 'y') {
  const g = (f) => curva(K.map(([a, v]) => [a, f({ ...CAM0, ...v })]), t, vivo), d = Math.exp(g((v) => Math.log(v.d))), az = g((v) => v.az) * Math.PI / 180, el = g((v) => v.el) * Math.PI / 180;
  // il bersaglio segue la distanza, non il tempo: niente sbandate durante gli zoom di molte volte
  const A = K[0][1], B = K.at(-1)[1], segue = Math.abs(Math.log(A.d / B.d)) > 0.9 ? A.m.map((x, i) => lerp(x, B.m[i], clamp01((d - A.d) / (B.d - A.d)))) : null;
  const m = segue || [0, 1, 2].map((i) => g((v) => v.m[i])); cam.fov = g((v) => v.fov); if (su === 'z') { cam.position.set(m[0] + Math.sin(az) * Math.cos(el) * d, m[1] - Math.cos(az) * Math.cos(el) * d, m[2] + Math.sin(el) * d); cam.up.set(0, 0, 1); } else { cam.position.set(m[0] + Math.sin(az) * Math.cos(el) * d, m[1] + Math.sin(el) * d, m[2] + Math.cos(az) * Math.cos(el) * d); cam.up.set(0, 1, 0); } cam.lookAt(m[0], m[1], m[2]); const r = g((v) => v.rol); if (r) cam.rotateZ(r * Math.PI / 180); cam.near = Math.max(0.05, d * 0.02); cam.far = 6000; cam.updateProjectionMatrix(); cam.updateMatrixWorld(); return { m, d };
}

export function creaMotore({ campioni = 8 } = {}) {
  const stage = createStage({ background: 0x000000, fov: 30, exposure: 1, toneMapping: 'NeutralToneMapping', samples: campioni, shutter: 0.5, envIntensity: 0.5, bloom: { strength: 0.16, radius: 0.55, threshold: 1.25 }, finish: { grain: 0.012, vignette: 0.26, aberration: 0, sat: 1, contrast: 1 } });
  const { renderer, scene, camera: cam, accum } = stage; renderer.shadowMap.type = THREE.PCFShadowMap;
  const luce = (lato) => { const l = new THREE.DirectionalLight('#fff', 1); l.castShadow = true; l.shadow.mapSize.set(lato, lato); l.shadow.bias = -0.0006; l.shadow.normalBias = 0.02; scene.add(l, l.target); return l; }, chiave = luce(1536), cupola = luce(768);
  // studio nero: tre pannelli morbidi neutri, piu' un filo di riempimento
  const st = new THREE.Scene(), pannello = (w, h, p, c, k) => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color(c).multiplyScalar(k), side: THREE.DoubleSide })); m.position.set(...p); m.lookAt(0, 0, 0); st.add(m); }; st.add(new THREE.Mesh(new THREE.SphereGeometry(40), new THREE.MeshBasicMaterial({ color: new THREE.Color(0.035, 0.038, 0.045), side: THREE.BackSide })));
  pannello(7, 16, [14, 6, 3], '#ffffff', 6.5); pannello(4, 18, [-9, 3, 13], '#f3f6ff', 3.4); pannello(16, 6, [0, 17, 2], '#ffffff', 4.2); pannello(3, 14, [-15, 1, -7], '#eaf1ff', 3.6);
  const pm = new THREE.PMREMGenerator(renderer), tm = renderer.toneMapping; renderer.toneMapping = THREE.NoToneMapping; const studio = pm.fromScene(st, 0.02).texture; renderer.toneMapping = tm; pm.dispose();
  const Luce = { dir: new THREE.Vector3(0.6, 0.7, 0.5), r: 20, m: new THREE.Vector3(), morbida: 0.12, asse: new THREE.Vector3(0, 1, 0), kC: 1, kU: 1 }, q1 = new THREE.Quaternion(), v1 = new THREE.Vector3(), ZZ = new THREE.Vector3(0, 0, 1);
  const punta = (l, dir, r) => { const D = r * 3.2; l.target.position.copy(Luce.m); l.position.copy(Luce.m).addScaledVector(dir, D); const c = l.shadow.camera; c.left = c.bottom = -r; c.right = c.top = r; c.near = D - r * 2.6; c.far = D + r * 2.6; c.updateProjectionMatrix(); l.updateMatrixWorld(); l.target.updateMatrixWorld(); };
  /** Per ogni campione: la luce chiave si sposta sul suo pannello, la cupola arriva da un punto diverso, con la sua ombra. */
  const campione = (i, n) => { const a = (i + 0.5) / n, b = (i * 0.61803398875) % 1, g = b * Math.PI * 2, rr = Math.sqrt(a), k = Luce.morbida; v1.set(Math.cos(g) * rr * k, Math.sin(g) * rr * k, 1).normalize(); q1.setFromUnitVectors(ZZ, Luce.dir); v1.applyQuaternion(q1); punta(chiave, v1, Luce.r); const c2 = ((i * 0.75487766 + 0.37) % 1), z = Math.sqrt(1 - c2 * 0.93), s = Math.sqrt(1 - z * z), h = ((i * 0.56984029 + 0.13) % 1) * Math.PI * 2; v1.set(Math.cos(h) * s, Math.sin(h) * s, z); q1.setFromUnitVectors(ZZ, Luce.asse); v1.applyQuaternion(q1); punta(cupola, v1, Luce.r); };
  accum.onSample = campione; const tela = document.createElement('canvas'); tela.width = renderer.domElement.width; tela.height = renderer.domElement.height; tela.style.cssText = 'display:block;width:100vw;height:100vh'; renderer.domElement.remove(); document.body.prepend(tela);
  return { stage, renderer, scene, cam, chiave, cupola, Luce, studio, campione, tela, campioni: null };
}

/**
 * video: { sotto, piani, etichette, misure, apri(ip), stato(t, ip), ambiente(E, p, t, c), applica(stato, p, t), nome(mesh), durata, ySotto }
 *   piano: { da, cam: [[t, posa]...], vivo, campioni, salto } - salto = { da, a, meta, verso } durante uno zoom di scala: due piani vicini si dissolvono uno nell'altro.
 * Non sa niente di scena.json: quello lo traduce scena.js. Restituisce { durata, disegna(t, opz), testi, mappa, tela }.
 */
export function creaVideo(E, video) {
  const { stage, cam } = E, { renderer, scene, accum } = stage, W = renderer.domElement.width, H = renderer.domElement.height, v = W / 100, tela = E.tela || (E.tela = document.createElement('canvas')); tela.width = W; tela.height = H; const cx = tela.getContext('2d', { alpha: false });
  const pianoA = (t) => { let i = 0; while (i < video.piani.length - 1 && t >= video.piani[i + 1].da - 1e-6) i++; return i; }, fineDi = (i) => (i < video.piani.length - 1 ? video.piani[i + 1].da : video.durata);
  const stato = (t, ip = pianoA(t)) => { video.apri(ip); return video.stato(t, ip); };
  function posaCamera(t, ip) { const p = video.piani[ip], c = camera(cam, p.cam, t, p.vivo ?? 0.35, p.su); for (const s of p.salti || []) { const k = clamp01((t - s.da) / (s.a - s.da)), q = s.verso > 0 ? ease.inCubic(clamp01(k * 2)) * 1.5 : -ease.outCubic(1 - clamp01(k * 2 - 1)) * 1.1, f = Math.exp(-q), m = V3(c.m); cam.position.sub(m).multiplyScalar(f).add(m); c.d *= f; cam.near = Math.max(1e-3, c.d * 0.02); cam.updateProjectionMatrix(); cam.updateMatrixWorld(); } accum.dof.focus = (p.fuoco ?? 1) * c.d; accum.dof.aperture = (p.apertura ?? 0) * c.d; return c; }
  function aggiorna(t, ip) { const p = video.piani[ip]; video.apri(ip); const c = posaCamera(t, ip); E.Luce.m.set(...(p.luceM || c.m)); video.ambiente(E, p, t, c); video.applica(video.stato(t, ip), p, t); }
  const proietta = (P) => { const q = P.clone().project(cam); return { x: ((q.x + 1) / 2) * W, y: ((1 - q.y) / 2) * H, dietro: q.z > 1 }; };
  // ---------------------------------------------------------------- testi nel canvas
  const FONT = (peso, px) => `${peso} ${px}px Figtree, -apple-system, "SF Pro Display", Helvetica, Arial, sans-serif`;
  function scritta(parti, x, y, px, { anc = 'middle', o = 1, ombra = 0.55 } = {}) { let w = 0; const L = parti.map(([s, f]) => { cx.font = FONT(f ? 800 : 500, px); const l = cx.measureText(s).width; w += l; return l; }); let X = anc === 'middle' ? x - w / 2 : anc === 'end' ? x - w : x; X = Math.max(4.2 * v, Math.min(W - 4.2 * v - w, X)); const x0 = X; cx.textBaseline = 'alphabetic'; cx.textAlign = 'left'; cx.globalAlpha = o; if (ombra) { cx.shadowColor = `rgba(0,0,0,${ombra})`; cx.shadowBlur = px * 0.16; cx.shadowOffsetY = px * 0.035; } parti.forEach(([s, f], i) => { cx.font = FONT(f ? 800 : 500, px); cx.fillStyle = '#fff'; cx.fillText(s, X, y); X += L[i]; }); cx.shadowBlur = 0; cx.shadowColor = 'transparent'; cx.shadowOffsetY = 0; cx.globalAlpha = 1; return { x0, y0: y - px * 0.76, x1: x0 + w, y1: y + px * 0.24 }; }
  const linea = (a, b, o, w = 0.3) => { cx.globalAlpha = o; cx.lineCap = 'round'; cx.strokeStyle = 'rgba(0,0,0,.35)'; cx.lineWidth = (w + 0.34) * v; cx.beginPath(); cx.moveTo(...a); cx.lineTo(...b); cx.stroke(); cx.strokeStyle = '#fff'; cx.lineWidth = w * v; cx.beginPath(); cx.moveTo(...a); cx.lineTo(...b); cx.stroke(); cx.globalAlpha = 1; };
  /** Righello: la misura scritta viene dai pixel della linea per la scala della camera in quel punto. Non si puo' scrivere a mano. */
  function righello(m, t) { const k = ease.outCubic(clamp01((t - m.da) / 0.45)) * smoothstep(m.a, m.a - 0.2, t); if (k <= 0) return null; const [A, B] = m.punti(t), a = proietta(A), b = proietta(B), px = Math.hypot(a.x - b.x, a.y - b.y), M = A.clone().add(B).multiplyScalar(0.5), prof = M.clone().applyMatrix4(cam.matrixWorldInverse).z * -1, scala = (2 * prof * Math.tan((cam.fov * Math.PI) / 360)) / H, vista3 = M.clone().sub(cam.position).normalize(), scorcio = Math.max(0.2, B.clone().sub(A).normalize().cross(vista3).length()), cm = (px * scala * (m.scala || 1)) / scorcio, mx = (a.x + b.x) / 2, my = (a.y + b.y) / 2, g = ease.outCubic(clamp01((t - m.da) / 0.35)), pa = [lerp(mx, a.x, g), lerp(my, a.y, g)], pb = [lerp(mx, b.x, g), lerp(my, b.y, g)], l = px || 1, n = [-(b.y - a.y) / l * 1.5 * v, (b.x - a.x) / l * 1.5 * v]; linea(pa, pb, k); for (const p of [pa, pb]) linea([p[0] - n[0], p[1] - n[1]], [p[0] + n[0], p[1] + n[1]], k);
    const testo = m.scrivi(cm, numero), oriz = Math.abs(a.x - b.x) > Math.abs(a.y - b.y), r = oriz ? scritta(testo, mx, Math.max(a.y, b.y) + (m.sotto ?? 6.2) * v, 4.5 * v, { o: k }) : scritta(testo, Math.max(a.x, b.x) + 3 * v, my + 1.6 * v, 4.5 * v, { anc: 'start', o: k }); return { tipo: 'righello', testo: testo.map((q) => q[0]).join(''), ...r, px, cm, vero: A.distanceTo(B) * (m.scala || 1) }; }
  /** Etichetta con filo: `lato` e `giu` sono scelti una volta per piano (niente salti da un fotogramma all'altro); sempre nella fascia 288-1248, mai sotto i sottotitoli. */
  function etichetta(e, t) { const k = ease.outCubic(clamp01((t - e.da) / 0.4)) * smoothstep(e.a, e.a - 0.2, t); if (k <= 0) return null; const px = (e.size || (e.senzaFilo ? (e.dato ? 7.6 : 5.2) : 5)) * v, forte = e.forte !== false; if (e.fisso) return { tipo: 'etichetta', testo: e.testo, ...scritta([[e.testo, forte]], e.fisso[0] * W, e.fisso[1] * H, px, { o: k }) };
    const p = proietta(e.punto(t)); if (p.dietro) return null; if (e.sposta) { const s = e.sposta(t); p.x += s[0] * W; p.y += s[1] * H; } const Y0 = 0.262 * H, Y1 = 0.628 * H; if (e.senzaFilo) return { tipo: 'etichetta', testo: e.testo, ...scritta([[e.testo, forte]], p.x, Math.max(Y0, Math.min(Y1, p.y)) + (e.riga || 0) * 7 * v, px, { o: k }) };
    const lato = e.lato || 1, qx = Math.max(16 * v, Math.min(W - 16 * v, p.x + lato * 17 * v)), qy = Math.max(Y0, Math.min(Y1, p.y + (e.giu || 1) * 11 * v)) + (e.riga || 0) * 7 * v, dentro = p.x > 0 && p.x < W && p.y > 0.05 * H && p.y < 0.95 * H; if (dentro) { linea([p.x, p.y], [lerp(p.x, qx, k), lerp(p.y, qy, k)], k, 0.26); cx.globalAlpha = k; cx.fillStyle = '#fff'; cx.beginPath(); cx.arc(p.x, p.y, 0.75 * v, 0, 7); cx.fill(); cx.globalAlpha = 1; } return { tipo: 'etichetta', testo: e.testo, ...scritta([[e.testo, forte]], qx, qy + (qy < p.y ? -1.6 : 4.8) * v, px, { o: k }) }; }
  /** Fascia alta: la luce cala verso l'alto su tutta la larghezza, come in uno studio. Nessuna macchia dietro le parole. */
  function fascia(k) { if (k <= 0) return; const g = cx.createLinearGradient(0, 0, 0, H * 0.36); for (let i = 0; i <= 12; i++) { const f = i / 12; g.addColorStop(f, `rgba(0,0,0,${(k * (1 - smoothstep(0.35, 1, f))).toFixed(3)})`); } cx.fillStyle = g; cx.fillRect(0, 0, W, H * 0.36); }
  function sottotitolo(t) { let g = null; for (const s of video.sotto) if (t >= s.da - 0.02 && t < s.a) g = s; if (!g) return null; const o = clamp01((t - g.da + 0.05) / 0.09); return { tipo: 'sottotitolo', testo: g.parti.map((q) => q[0]).join(''), ...scritta(g.parti, W / 2, video.ySotto * H, 7.2 * v, { o: Math.max(0.35, o), ombra: 0.9 }) }; }
  function testi(t) { const ip = pianoA(t), R = []; for (const m of video.misure) if (t >= m.da && t < m.a - 1e-4) R.push(righello(m, t)); for (const e of video.etichette) if (t >= e.da && t < e.a - 1e-4) R.push(etichetta(e, t)); R.push(sottotitolo(t)); return R.filter(Boolean); }
  // ---------------------------------------------------------------- mappa a colori piatti: chi c'e' in ogni pixel. Stesso codice del materiale vero (tagli, pieghe, fori), solo il colore finale cambia.
  const MW = 270, MH = 480, piatti = new WeakMap(), rtM = new THREE.WebGLRenderTarget(MW, MH, { type: THREE.UnsignedByteType }), coda = (a) => `if(gl_FragColor.a<${a})discard;gl_FragColor=vec4(uIdM,0.,0.,1.);}`;
  const piatto = (m, id) => { let q = piatti.get(m); if (!q) piatti.set(m, (q = {})); if (q[id]) return q[id]; const w = m.clone(); w.blending = THREE.NoBlending; w.transparent = true; w.toneMapped = false; const u = { value: id / 255 }, chiudi = (f) => 'uniform float uIdM;\n' + f.replace(/\}\s*$/, coda(m.isShaderMaterial ? '.10' : '.012')); if (m.isShaderMaterial) { w.uniforms = { ...m.uniforms, uIdM: u }; w.fragmentShader = chiudi(m.fragmentShader); } else { w.defines = m.defines; w.onBeforeCompile = (sh, r) => { m.onBeforeCompile(sh, r); sh.uniforms.uIdM = u; sh.fragmentShader = chiudi(sh.fragmentShader); }; w.customProgramCacheKey = () => m.customProgramCacheKey() + '|mappa'; } return (q[id] = w); };
  function mappa(t, { ip = pianoA(t), stato: S = null, camera: k = null, dietro = null } = {}) { // dietro(nome) = false: i vetri con quel nome si tolgono, cosi' si vede che cosa mostrano
    aggiorna(t, ip); if (S) video.applica(S, video.piani[ip], t); if (k) { cam.position.fromArray(k.pos); cam.quaternion.fromArray(k.q); cam.fov = k.fov; cam.updateProjectionMatrix(); cam.updateMatrixWorld(); } scene.updateMatrixWorld(); const nomi = ['vuoto'], cambi = [];
    scene.traverse((o) => { if (!(o.isMesh || o.isSprite || o.isPoints) || !o.material || Array.isArray(o.material)) return; const n = video.nome(o); cambi.push([o, o.material, o.renderOrder, o.visible]); if (!n || o.isSprite || (dietro && o.material.transparent && !dietro(n))) { o.visible = false; return; } let id = nomi.indexOf(n); if (id < 0) id = nomi.push(n) - 1; const tr = o.material.transparent; o.material = piatto(o.material, id); if (!tr) o.renderOrder = Math.min(o.renderOrder, 0) - 1; });
    const n0 = renderer.toneMapping, sh = renderer.shadowMap.autoUpdate, bg = scene.background; renderer.toneMapping = THREE.NoToneMapping; renderer.shadowMap.autoUpdate = false; renderer.setRenderTarget(rtM); renderer.setClearColor(0, 1); renderer.clear(); scene.background = null; renderer.render(scene, cam); scene.background = bg; const b = new Uint8Array(MW * MH * 4); renderer.readRenderTargetPixels(rtM, 0, 0, MW, MH, b); renderer.setRenderTarget(null); renderer.toneMapping = n0; renderer.shadowMap.autoUpdate = sh; for (const [o, m, r, vis] of cambi) { o.material = m; o.renderOrder = r; o.visible = vis; }
    const conta = {}, box = {}, idx = new Uint8Array(MW * MH); for (let i = 0; i < idx.length; i++) { idx[i] = b[i * 4]; const n = nomi[idx[i]] || 'altro', x = i % MW, y = MH - 1 - Math.floor(i / MW); conta[n] = (conta[n] || 0) + 1 / idx.length; const q = (box[n] = box[n] || [1e9, 1e9, -1, -1]); q[0] = Math.min(q[0], x); q[1] = Math.min(q[1], y); q[2] = Math.max(q[2], x); q[3] = Math.max(q[3], y); }
    return { nomi, conta, box, pixel: idx, cam: { pos: cam.position.toArray(), q: cam.quaternion.toArray(), fov: cam.fov } };
  }
  const rendi = (t, ip, n) => { accum.setSamples(n); stage.renderFrame(t, (q) => aggiorna(q, ip), [video.piani[ip].da, fineDi(ip)]); };
  function disegna(t, { testo = true, campioni } = {}) {
    const ip = pianoA(t), p = video.piani[ip], n = campioni || E.campioni || p.campioni || 8; let altro = null, o = 0;
    for (const s of p.salti || []) { const m = (s.da + s.a) / 2, x = (t - m) / (s.a - s.da) / 0.13; if (Math.abs(x) < 1) { altro = ip + s.verso; o = 0.5 * (1 - smoothstep(0, 1, Math.abs(x))); } }
    cx.globalAlpha = 1; if (altro !== null && video.piani[altro]) { const q = video.piani[altro]; rendiFuori(t, altro, n, q); cx.drawImage(renderer.domElement, 0, 0, W, H); cx.globalAlpha = 1 - o; }
    rendi(t, ip, n); cx.drawImage(renderer.domElement, 0, 0, W, H); cx.globalAlpha = 1; fascia(p.fascia ?? 0.6); return testo ? testi(t) : [];
  }
  // il piano accanto si disegna anche un poco oltre il suo taglio: serve solo alla dissolvenza del salto di scala
  const rendiFuori = (t, ip, n) => { accum.setSamples(n); stage.renderFrame(t, (q) => aggiorna(q, ip), [-1, 1e6]); };
  /** Immagine finita senza testi, piccola: per i conti sul colore e sulla luce. */
  const mini = document.createElement('canvas'); mini.width = MW; mini.height = MH; const cm = mini.getContext('2d', { willReadFrequently: true });
  function piccola(t, { ip = pianoA(t), stato: S = null } = {}) { accum.setSamples(1); stage.renderFrame(t, (q) => { aggiorna(q, ip); if (S) video.applica(S, video.piani[ip], q); }, [-1, 1e6]); cm.drawImage(renderer.domElement, 0, 0, MW, MH); return cm.getImageData(0, 0, MW, MH).data; }
  const chiudi = () => { rtM.dispose(); tela.width = tela.height = 1; };
  return { durata: video.durata, disegna, testi, stato, mappa, piccola, tela, pianoA, proietta, aggiorna, posaCamera, fineDi, chiudi, W, H };
}
const V3 = (a) => new THREE.Vector3(...a);
/** Sottotitoli: righe scritte "prima parte | seconda *parola forte*"; i tempi vengono dalle parole misurate sull'audio, contando le lettere. */
export function gruppi(voce, righe) {
  const pul = (s) => s.toLowerCase().replace(/[^a-zà-ù0-9]/g, ''), out = [];
  righe.forEach((r, i) => { const f = voce.frasi[i], car = []; for (const [p, da, a] of f.parole) { const c = pul(p); [...c].forEach((_, j) => car.push(da + ((a - da) * j) / c.length)); } let n = 0; const G = (Array.isArray(r) ? r : r.split('|')).map((x) => x.trim()); G.forEach((g) => { const da = car[Math.min(n, car.length - 1)] ?? f.inizio; n += pul(g).length; out.push({ frase: i, da: Math.max(0, da), parti: g.split('*').map((s, j) => [s, j % 2 === 1]).filter((q) => q[0]) }); }); });
  out.forEach((g, i) => { const b = out[i + 1], fine = voce.frasi[g.frase].fine; g.a = b ? (b.frase === g.frase ? b.da : Math.min(b.da, fine + 0.35)) : Math.min(voce.durata, fine + 0.5); }); return out;
}
