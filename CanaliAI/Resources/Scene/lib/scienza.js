// "Scienza spiegata": un soggetto grande su fondo scuro pulito, salti di scala continui, misure, tagli, forze, confronti e grafici minimi.
// Uno shot la chiede con s.scienza = { soggetto, ... } oppure { passi: [ {soggetto, ...}, ... ] }. I dati (misure, valori, nomi) arrivano SOLO dal copione.
//
// PASSO: { soggetto, ...parametri del soggetto,
//   misura|misure: { valore } fisso oppure { da, a, unita, unitaA?, dove?, testo?, inizio?, fine? } (tempi 0..1),  etichette: [{ su: 'nucleo', testo, da?, lato? }],
//   frecce: [{ su: 'alto'|ancora|[x,y,z], verso: 'su'|'giu'|'sinistra'|'destra'|[x,y,z], testo?, valore?, unita?, lungo?, entra?, colore? }],
//   grafico: { tipo: 'linea'|'barre', titolo?, unita?, punti: [[nome, valore], ...] },  scala: { valore, unita },  taglio: 0..1 | {da, a},  vista: { az, el, zoom } (numeri o [da, a]),  da: secondi,  fuoco: ancora verso cui si entra,  verso: 'dentro'|'fuori' }
// SHOT: { passi, forti: [parole in grassetto], didascalia: 'alto'|'basso', salto: secondi, fondo: '#rrggbb' }
// PARAMETRI: labbra {coppia, colore, pelle, distanza}  pelle {colore}  occhio {colore, taglio, raggi}  foglia {colore, rugiada}  capello {colore}  cellula {tipo: animale|vegetale, colore, intera, taglio}  sangue {quantita, velocita}
//   virus {punte, colore, colorePunte, taglio}  batterio {colore}  dna {coppie}  neurone {colore}  atomi {coppia, colori, distanza, agitazione}  atomo {elemento, protoni, neutroni, elettroni}  cristallo {tipo: sale|diamante|ferro|oro|rame|silicio, celle}
//   molecola {nome | atomi: [[elemento,x,y,z]], doppi}  stati {stato, sostanza, agitazione}  goccia {colore, durata}  liquido {livello, densita, bolle, agitazione}  onda {tipo: suono|mare|luce, passi_onda, ampiezza, velocita}  prisma  bolla  magnete  fiocco
//   blocco {inclinazione, forma: palla, moto}  pendolo {lunghezza, angolo, periodo}  molla {ampiezza, periodo}  confronto {voci: [{nome, valore, unita, soggetto?, colore?}]}  grafico
//   terra {taglio, longitudine, strati}  luna  sole {taglio, strati}  pianeta {nome | colore, colore2, tipo, anelli, strati}  saturno  sistema {corpi: [{nome, colore, raggio}], scelto}  galassia {bracci, stelle}  buco_nero  strati {strati: [{nome, raggio, colore}]}
// Aggancio in main.js: installaScienza(...) una volta, scienzaPagina(s) in testa a setTexts, scienzaShot come scena speciale, scienzaFine(s) dopo l'esposizione.
import { creaM, V, maglia, alone, THREE } from './scienza-mat.js';
import { Sopra, preparaMisura, lunghezza, inMetri, unita, numero, decimaliDi } from './scienza-misure.js';
import { clamp01, lerp, seg, ease, smoothstep, rng } from './math.js';
import { ORGANICI } from './scienza-organici.js';
import { MICRO } from './scienza-micro.js';
import { FISICA } from './scienza-fisica.js';
import { SPAZIO } from './scienza-spazio.js';
import { NUOVI } from './scienza-processi.js';
import { TEMI } from './scienza-temi.js';

export const SOGGETTI = { ...ORGANICI, ...MICRO, ...FISICA, ...SPAZIO, ...NUOVI, ...TEMI };
export const NOMI_SCIENZA = Object.keys(SOGGETTI);
const piatto = (x) => String(x || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
/** Il soggetto nominato dalla frase, se ce n'e' uno (serve quando il copione chiede `scienza` senza dire quale). */
export function soggettoDa(testo) { const t = piatto(testo); let best = '', bl = 0; for (const k of NOMI_SCIENZA) for (const w of SOGGETTI[k].parole || []) if (w.length > bl && new RegExp(`(^|[^a-z0-9])${w}($|[^a-z0-9])`).test(t)) { best = k; bl = w.length; } return best; }

const num = (x, d, a, b) => (typeof x === 'number' && isFinite(x) ? Math.min(b, Math.max(a, x)) : d), txt = (x, n) => (typeof x === 'string' ? x.trim().slice(0, n) : '');
const COL = /^#[0-9a-f]{6}$/i;
function pulisciGrafico(g) {
  if (!g || typeof g !== 'object' || !Array.isArray(g.punti)) return null; const punti = g.punti.map((p) => (Array.isArray(p) ? { x: txt(String(p[0]), 14), y: p[1] } : { x: txt(String(p.nome ?? p.x ?? ''), 14), y: p.valore ?? p.y })).filter((p) => typeof p.y === 'number' && isFinite(p.y)).slice(0, 12).map((p) => ({ ...p, d: decimaliDi(p.y) }));
  return punti.length < 2 ? null : { tipo: g.tipo === 'barre' ? 'barre' : 'linea', punti, unita: txt(g.unita, 18), titolo: txt(g.titolo, 48), colore: COL.test(g.colore) ? g.colore : null, forte: Number.isInteger(g.forte) ? g.forte : undefined };
}
function pulisciPasso(p) {
  if (!p || typeof p !== 'object') return null; const k = piatto(p.soggetto).replace(/[^a-z0-9]/g, '_'); if (!SOGGETTI[k]) return null;
  const fine = (l, f, n) => (Array.isArray(l) ? l : l ? [l] : []).map(f).filter(Boolean).slice(0, n);
  return { ...p, soggetto: k, misure: fine(p.misura || p.misure, preparaMisura, 3), etichette: fine(p.etichette, (e) => (e && txt(e.testo, 26) ? { su: e.su || e.testo, testo: txt(e.testo, 26), da: num(e.da, null, 0, 1), lato: e.lato === 'sinistra' ? -1 : e.lato === 'destra' ? 1 : 0 } : null), 7),
    frecce: fine(p.frecce, (f) => (f && typeof f === 'object' ? { su: f.su || 'centro', verso: f.verso || 'giu', testo: txt(f.testo, 24), valore: num(f.valore, null, -1e30, 1e30), d: decimaliDi(f.valore), unita: txt(f.unita, 12), lungo: num(f.lungo, 1, 0.2, 2.5), colore: COL.test(f.colore) ? f.colore : null, da: num(f.da, null, 0, 1), entra: f.entra === true } : null), 6),
    grafico: pulisciGrafico(p.grafico), scala: p.scala && inMetri(p.scala.valore, p.scala.unita) > 0 ? { m: inMetri(p.scala.valore, p.scala.unita), v: p.scala.valore, u: unita(p.scala.unita) } : null };
}
/** Spec dello shot -> dati puliti (o null: allora la scena resta quella normale). */
export function pulisciScienza(s) {
  const q = s && s.scienza; if (!q) return null; const o = typeof q === 'object' ? q : {}; let passi = (Array.isArray(o.passi) ? o.passi : [o]).map(pulisciPasso).filter(Boolean).slice(0, 5);
  if (!passi.length) { const k = soggettoDa(`${s.title || ''} ${s.caption || ''}`); if (!k) return null; passi = [pulisciPasso({ ...o, passi: undefined, soggetto: k })]; }
  return { passi, forti: (Array.isArray(o.forti) ? o.forti : []).map(piatto), fondo: COL.test(o.fondo) ? o.fondo : null, didascalia: o.didascalia === 'basso' ? 'basso' : 'alto', salto: num(o.salto, 1.5, 0.6, 3) };
}
const cache = new WeakMap();
const dati = (s) => { if (!s || !s.scienza) return null; if (!cache.has(s)) cache.set(s, pulisciScienza(s)); return cache.get(s); };
export const haScienza = (s) => Boolean(dati(s));

// ---------------------------------------------------------------- luci e pagina
let S = null, G = null, accesa = false, envSc = null;
export function installaScienza(x) { // le due luci di taglio sono di questa scena: spente, non cambiano niente nelle altre
  let hemi = null; x.stage.scene.traverse((o) => { if (o.isHemisphereLight) hemi = o; }); if (!hemi) { hemi = new THREE.HemisphereLight('#fff', '#fff', 0); x.stage.scene.add(hemi); } const ta = new THREE.PointLight('#bcd2ff', 9, 0, 2), tb = new THREE.PointLight('#ffd9b8', 4.2, 0, 2); ta.visible = tb.visible = false; x.stage.scene.add(ta, tb); S = { ...x, hemi, ta, tb }; }
function studioScuro() { // pannelli morbidi in una stanza nera: riflessi lunghi e puliti su pelle, vetro e sfere
  const sc = new THREE.Scene(), box = (w, h, x, y, z, k, c = '#ffffff') => { const m = new THREE.Mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({ color: new THREE.Color(c).multiplyScalar(k), side: THREE.DoubleSide })); m.position.set(x, y, z); m.lookAt(0, 0, 0); sc.add(m); };
  sc.background = new THREE.Color('#07080b'); sc.add(new THREE.Mesh(new THREE.SphereGeometry(30, 24, 16), new THREE.MeshBasicMaterial({ color: '#0b0d12', side: THREE.BackSide })));
  box(9, 5, -5, 9, 5, 7); box(3, 10, 11, 2, -3, 5, '#cfe0ff'); box(2.5, 9, -11, 1, -4, 3.4, '#ffe2cc'); box(12, 4, 0, -9, 3, 0.35, '#8ea2c8'); box(4, 4, 3, 5, 11, 0.9); return sc;
}
const CSS = `
.scsvg text{paint-order:stroke;stroke:rgba(0,0,0,.6);stroke-width:.9vmin;stroke-linejoin:round}
.scsvg{position:absolute;inset:0;width:100%;height:100%;z-index:2;overflow:visible;font-family:-apple-system,"SF Pro Display",Helvetica,Arial,sans-serif;letter-spacing:-.01em;filter:drop-shadow(0 0 .7vmin rgba(0,0,0,.7))}
body.scienza #scrim,body.scienza #progress{display:none}
body.scienza #caption{top:14.5vh;bottom:auto;left:7vw;right:7vw;text-align:center}
body.scienza.sc-basso #caption{top:auto;bottom:21vh}
body.scienza #caption .plate,body.scienza #caption.noplate .plate{background:none;border-color:transparent;padding:0 .2em;color:#fff;text-transform:none;letter-spacing:-.022em;font-family:-apple-system,"SF Pro Display",Helvetica,Arial,sans-serif;font-weight:300;font-size:calc(7.7vmin*var(--fit));text-shadow:0 0 1.2vmin rgba(0,0,0,.75),0 0 4vmin rgba(0,0,0,.6)}
body.scienza #caption .w.on{color:#fff}body.scienza #caption .w[data-forte]{font-weight:700}
body.scienza #title{top:9vh;left:7vw;right:7vw;text-align:center;color:#fff;font-family:-apple-system,"SF Pro Display",Helvetica,Arial,sans-serif;font-weight:300;font-style:normal;text-transform:none;letter-spacing:-.02em;font-size:calc(8vmin*var(--fit));text-shadow:0 0 1.2vmin rgba(0,0,0,.75),0 0 4vmin rgba(0,0,0,.6);border:0;background:none;padding:0;max-width:none}
body.scienza #title .t{background:none;box-shadow:none}body.scienza #title::before{display:none}body.scienza #title small{background:none;box-shadow:none;opacity:.75;display:block;padding:0;font-weight:400}
body.scienza.landscape #caption{top:auto;bottom:6.5vh;left:12vw;right:12vw}body.scienza.landscape #caption .plate{font-size:calc(6vmin*var(--fit))}body.scienza.landscape #title{top:5vh;left:10vw;right:10vw;font-size:calc(7vmin*var(--fit))}
body.scienza.sc-titolo:not(.landscape) #caption{top:auto;bottom:21vh}`;
/** Accende o spegne luci, fondo e caratteri della scena scientifica. Va chiamata prima di misurare i testi. */
export function scienzaPagina(s) {
  const D = dati(s), on = Boolean(D); if (!S || (!on && !accesa)) return; const { stage, sky, key, rimA, rimB, KEY } = S, { scene, renderer, finish, camera } = stage, c = key.shadow.camera, { hemi, ta, tb } = S;
  if (on && !document.getElementById('css-scienza')) { const e = document.createElement('style'); e.id = 'css-scienza'; e.textContent = CSS; document.head.appendChild(e); }
  const b = document.body.classList; b.toggle('scienza', on); b.toggle('sc-basso', on && D.didascalia === 'basso'); b.toggle('sc-titolo', on && Boolean(s.title));
  if (on && !accesa) {
    G = { env: scene.environment, ek: scene.environmentIntensity, er: scene.environmentRotation.clone(), fog: scene.fog, bg: scene.background.clone(), sky: sky.visible, h: hemi.intensity, hs: hemi.color.clone(), hg: hemi.groundColor.clone(), k: key.intensity, kc: key.color.clone(), K: KEY.clone(), a: rimA.visible, b: rimB.visible, tm: renderer.toneMapping, fov: camera.fov, sh: [c.left, c.right, c.top, c.bottom], u: Object.fromEntries(['grain', 'vig', 'ca', 'sat', 'con', 'scan', 'bars'].map((n) => [n, finish.u[n].value])) };
    if (!envSc) { const p = new THREE.PMREMGenerator(renderer), rt = renderer.getRenderTarget(), t = renderer.toneMapping, st = studioScuro(); renderer.toneMapping = THREE.NoToneMapping; envSc = p.fromScene(st, 0.03).texture; renderer.toneMapping = t; renderer.setRenderTarget(rt); st.traverse((o) => { if (o.isMesh) { o.geometry.dispose(); o.material.dispose(); } }); p.dispose(); }
    scene.environment = envSc; scene.environmentIntensity = 0.55; scene.environmentRotation.set(0, 0, 0); scene.fog = null; sky.visible = false; hemi.intensity = 0.25; hemi.color.set('#cfdcff'); hemi.groundColor.set('#2a2420'); key.intensity = 3.1; key.color.set('#fff4e8'); rimA.visible = rimB.visible = false; ta.visible = tb.visible = true; KEY.set(-4.2, 7.5, 6.5);
    renderer.toneMapping = THREE.ACESFilmicToneMapping; Object.assign(c, { left: -5, right: 5, top: 5, bottom: -5 }); c.updateProjectionMatrix(); const V0 = { grain: 0.014, vig: 0.22, ca: 0, sat: 1.06, con: 1.04, scan: 0, bars: 0 }; for (const n in V0) finish.u[n].value = V0[n];
  } else if (!on) {
    scene.environment = G.env; scene.environmentIntensity = G.ek; scene.environmentRotation.copy(G.er); scene.fog = G.fog; scene.background.copy(G.bg); sky.visible = G.sky; hemi.intensity = G.h; hemi.color.copy(G.hs); hemi.groundColor.copy(G.hg); key.intensity = G.k; key.color.copy(G.kc); KEY.copy(G.K); rimA.visible = G.a; rimB.visible = G.b; ta.visible = tb.visible = false; renderer.toneMapping = G.tm; camera.fov = G.fov; [c.left, c.right, c.top, c.bottom] = G.sh; c.updateProjectionMatrix(); for (const n in G.u) finish.u[n].value = G.u[n];
  }
  if (on) scene.background.set(D.fondo || '#010102'); accesa = on;
}
/** Dopo l'esposizione dello stile: la scena scientifica ha sempre la stessa resa. */
export function scienzaFine(s) { if (!S || !accesa || !dati(s)) return; S.stage.renderer.toneMappingExposure = 1.0; if (S.stage.bloomPass) S.stage.bloomPass.strength = Math.min(S.stage.bloomPass.strength, 0.22); }

// ---------------------------------------------------------------- regia
const FOV = 26, TAN = Math.tan((FOV * Math.PI) / 360), VERSI = { su: [0, 1, 0], giu: [0, -1, 0], sinistra: [-1, 0, 0], destra: [1, 0, 0], avanti: [0, 0, 1], indietro: [0, 0, -1] };
const testoForte = /^[^a-z0-9]*[\d]/i, VUOTE = /^(della|delle|degli|dello|dalla|dalle|nella|nelle|sulla|sulle|questo|questa|quello|quella|quando|sempre|essere|ancora|perche|quanto|quanti|anche|sono|hanno|come|ogni|molto|tutti|tutto|tutte|siamo|viene|dentro|sotto|sopra|prima|dopo|allora|mentre|devono|possono|dovrebbe)$/;

function freccia(K, f) {
  const c = f.colore || '#ffb04a', g = new THREE.Group(), m = K.M({ c, r: 0.35, glsl: 'luce=col*.35;' }); m.depthTest = false; m.transparent = true; const a = maglia(new THREE.CylinderGeometry(0.045, 0.045, 1, 16), m), b = maglia(new THREE.ConeGeometry(0.15, 0.36, 28), m); a.renderOrder = 20; b.renderOrder = 21; a.geometry.translate(0, 0.5, 0); b.geometry.translate(0, 0.18, 0); g.add(a, b);
  g.userData.metti = (o, d, l) => { g.visible = l > 0.02; g.position.copy(o); g.quaternion.setFromUnitVectors(V(0, 1, 0), d); const t = Math.min(0.34, l * 0.6); a.scale.set(1, Math.max(0.001, l - t), 1); b.position.y = l - t; b.scale.setScalar(Math.min(1, l / 0.5)); }; return g;
}
function pavimento(K, y) { // piano scuro appena lucido, che svanisce nel fondo: da' contatto e ombra senza bordi
  const m = maglia(new THREE.CircleGeometry(9, 64), K.M({ c: '#23262e', r: 0.78, alfa: 1, scrive: true, env: 0.35, glsl: 'float d=length(vP.xy);alfa=smoothstep(7.5,2.2,d);col*=mix(1.15,.55,smoothstep(0.,6.,d));alt=vn(vP*14.)*.0015;' }), { cast: false }); m.rotation.x = -Math.PI / 2; m.position.y = y; return m;
}

export function scienzaShot(group, s, rand, env) {
  const D = dati(s), { camera, landscape, lightAt, lens, frameShift, host, L } = env, sopra = new Sopra(host), n = D.passi.length, dur = s.duration; s.sees = () => 0.6;
  // tempi: parti uguali, oppure `da` (secondi) scritto dal copione
  const T = D.passi.map((p, i) => num(p.da, null, 0, dur) ?? null), inizio = T.map((t, i) => (i === 0 ? 0 : t ?? (dur * i) / n)), corto = Math.min(...inizio.map((t, i) => (inizio[i + 1] ?? dur) - t)), J = n > 1 ? Math.min(D.salto, corto * 0.8) : 0;
  const liv = D.passi.map((p, i) => {
    const u = { uT: { value: 0 }, uDis: { value: 1 }, uSeme: { value: 0 }, uZ: { value: 1e3 }, uA: { value: 0 } }, K = { u, M: creaM(u), rnd: rng(Math.floor(rand() * 1e9) + i * 97), landscape, crea: (k, q, uu) => SOGGETTI[k].crea(q || {}, uu || K) };
    const o = SOGGETTI[p.soggetto].crea(p, K), g = new THREE.Group(); g.add(o.g); group.add(g); if (o.suolo !== undefined) g.add(pavimento(K, o.suolo));
    const frecce = p.frecce.map((f) => { const m = freccia(K, f); o.g.add(m); return m; }), ombre = []; g.traverse((m) => { if (m.castShadow) ombre.push(m); });
    return { p, o, g, u, frecce, ombre, om: true, i, dim: o.dim, vista: { ...(o.vista || {}), ...(typeof p.vista === 'object' ? p.vista : {}) } };
  });
  const verso = liv.slice(1).map((b, i) => { const a = liv[i]; if (b.p.verso === 'fuori' || b.p.verso === 'dentro') return b.p.verso === 'fuori' ? -1 : 1; return a.p.scala && b.p.scala ? (b.p.scala.m > a.p.scala.m ? -1 : 1) : (SOGGETTI[b.p.soggetto].m || 1) > (SOGGETTI[a.p.soggetto].m || 1) ? -1 : 1; });
  const zona = (l) => { const ha = l.p.grafico && !l.o.grafico; if (landscape) return { y0: s.title ? 0.17 : 0.08, y1: 0.8, x0: ha ? 0.02 : 0.08, x1: ha ? 0.56 : 0.92 }; const giu = D.didascalia === 'basso' || s.title; return { y0: giu ? 0.17 : 0.235, y1: ha ? 0.6 : giu ? 0.72 : 0.84, x0: 0.06, x1: 0.94 }; };
  const inquadra = (l, k) => { // distanza giusta per riempire la zona libera, piu' un movimento lento
    const z = zona(l), v = l.vista, asp = innerWidth / innerHeight, e = lerp(k, ease.inOutSine(k), 0.7), r = (a, d) => (Array.isArray(a) ? lerp(a[0], a[1], e) : a ?? d), [hw, hh, hz = 0] = typeof l.o.dim === 'function' ? l.o.dim(k) : l.dim;
    const d = Math.max(hh / (TAN * (z.y1 - z.y0)), hw / (TAN * asp * (z.x1 - z.x0))) * r(v.zoom, 1) + hz, mira = l.o.mira ? (typeof l.o.mira === 'function' ? l.o.mira(k) : l.o.mira) : V();
    return { az: r(v.az, lerp(-0.22, 0.22, e)), el: r(v.el, lerp(0.16, 0.08, e)), d, m: mira.clone(), sx: 0.5 - (z.x0 + z.x1) / 2, sy: 0.5 - (z.y0 + z.y1) / 2, rol: r(v.rollio, 0) };
  };
  const fuoco = (l) => { const f = l.p.fuoco && l.o.ancore && l.o.ancore[l.p.fuoco] ? l.o.ancore[l.p.fuoco] : l.o.fuoco; return (typeof f === 'function' ? f() : f || V()).clone(); };
  const P = V(), schermo = (v) => { P.copy(v).project(camera); return [((P.x + 1) / 2) * innerWidth, ((1 - P.y) / 2) * innerHeight]; };
  let parole = null;
  return (lt) => {
    const spans = document.querySelectorAll('#caption .w'); if (spans.length && spans[0] !== parole) { parole = spans[0]; const w = [...spans].map((x) => piatto(x.textContent).replace(/[^a-z0-9]/g, '')); w.forEach((x, i) => { if (D.forti.length ? D.forti.some((f) => f === x || f.split(/\s+/).includes(x)) : testoForte.test(x) || (/^\d/.test(w[i - 1] || '') && x.length > 1)) spans[i].dataset.forte = 1; }); if (!D.forti.length && !w.some((x) => /^\d/.test(x))) { let b = -1; w.forEach((x, i) => { if (x.length > 5 && !VUOTE.test(x) && (b < 0 || x.length > w[b].length)) b = i; }); if (b >= 0) spans[b].dataset.forte = 1; } }
    // a che punto siamo: passo corrente e salto in corso
    let i = 0; for (let j = 1; j < n; j++) if (lt >= inizio[j]) i = j; let a = i, tau = 0; for (let j = 1; j < n; j++) { const q = (lt - (inizio[j] - J / 2)) / J; if (q > 0 && q < 1) { a = j - 1; tau = q; } } const salta = tau > 0;
    if (!salta) a = i;
    const seme = ((lt * 60) % 1 + 1) % 1, tl = (l) => clamp01((lt - inizio[l.i]) / ((inizio[l.i + 1] ?? dur) - inizio[l.i]));
    const w = salta ? ease.inOutSine(tau) : 0;
    liv.forEach((l) => {
      const esce = salta && l.i === a, entra = salta && l.i === a + 1, vis = salta ? esce || entra : l.i === i; l.g.visible = vis; if (!vis) return; const k = tl(l), loc = lt - inizio[l.i]; l.k = k; l.loc = loc; l.u.uT.value = lt; l.u.uSeme.value = seme;
      let sc = 1, dis = 1; l.g.position.set(0, 0, 0); l.g.rotation.set(0, 0, 0);
      // valori animati, in ordine: misure -> geometria del soggetto
      l.val = l.p.misure.map((m) => { const x0 = m.inizio ?? 0.12, x1 = m.fine ?? 0.85; return m.a(m.muove ? ease.inOutSine(clamp01((k - x0) / Math.max(0.01, x1 - x0))) : 1); });
      l.o.anima?.(Math.max(0, loc + (l.i ? J / 2 : 0)), k, { t: lt, dur, valore: l.val[0] ? l.val[0].k : null, muove: l.p.misure[0]?.muove });
      if (salta) { const vv = verso[a], q = ease.inOutSine(tau); if (esce) { sc = Math.exp(vv * q * 3.3); dis = 1 - smoothstep(0.34, 0.6, tau); } else { sc = Math.exp(vv * (q - 1) * 1.7); dis = smoothstep(0.42, 0.68, tau); }
        const f = fuoco(l), g = esce ? ease.inOutSine(clamp01(tau * 1.5)) : 1 - ease.inOutSine(clamp01((tau - 0.4) / 0.6)), cc = l.i === a ? inquadra(l, k).m : inquadra(l, k).m, piccolo = (vv > 0) === entra; /* chi e' piccolo sta fermo al centro, chi e' enorme scorre verso il suo punto di fuga */ const base = piccolo ? cc : f; l.g.position.copy(base).multiplyScalar(1 - sc); if (!piccolo) l.g.position.addScaledVector(cc.clone().sub(f), g); }
      l.g.scale.setScalar(sc); l.u.uDis.value = dis; const om = sc > 0.6 && sc < 2.2; if (om !== l.om) { l.om = om; l.ombre.forEach((m) => { m.castShadow = om; }); }
      l.frecce.forEach((m, j) => { const f = l.p.frecce[j], o = punto(l, f.su), d = Array.isArray(f.verso) ? V(...f.verso.map(Number)).normalize() : V(...(VERSI[f.verso] || VERSI.giu)), g = seg(k, f.da ?? 0.12 + j * 0.1, 0.16, ease.outBack), len = 1.25 * f.lungo * Math.max(0, g); if (f.entra) o.addScaledVector(d, -len - 0.05); m.userData.metti(o, d, len); m.userData.fine = o.clone().addScaledVector(d, len + 0.16); m.userData.g = g; });
      l.g.updateMatrixWorld(true);
    });
    const A = liv[a], c = inquadra(A, A.k); if (salta) { const B = inquadra(liv[a + 1], liv[a + 1].k); for (const x of ['az', 'el', 'd', 'sx', 'sy', 'rol']) c[x] = lerp(c[x], B[x], w); c.m.lerp(B.m, w); }
    if (s.index === 0) c.d *= 1 + 0.08 * (1 - seg(lt, 0, 0.8, ease.outCubic));
    camera.fov = FOV; camera.updateProjectionMatrix(); const ce = Math.cos(c.el); camera.position.set(c.m.x + Math.sin(c.az) * ce * c.d, c.m.y + Math.sin(c.el) * c.d, c.m.z + Math.cos(c.az) * ce * c.d); camera.lookAt(c.m); if (c.rol) camera.rotateZ(c.rol); lightAt(c.m.x, c.m.y, c.m.z); const lu = liv[salta && tau > 0.5 ? a + 1 : a].o.luce || {}; if (S) { S.key.intensity = lu.key ?? 3.1; S.stage.scene.environmentIntensity = lu.env ?? 0.55; S.ta.intensity = lu.rimA ?? 30; S.tb.intensity = lu.rimB ?? 14; S.ta.position.set(c.m.x - 3.8, c.m.y + 2.4, c.m.z - 3); S.tb.position.set(c.m.x + 4, c.m.y + 1, c.m.z - 2.4); S.hemi.intensity = lu.hemi ?? 0.25; if (lu.pos) { S.KEY.set(...lu.pos); lightAt(c.m.x, c.m.y, c.m.z); S.KEY.set(-4.2, 7.5, 6.5); } }
    const mo = A.o.fuocoLente ?? 0; if (L.lens) lens((salta ? 0.02 : A.o.lente ?? 0.05) / L.lens, Math.max(1, c.d - (A.dim[2] || 0) - mo)); else lens(0, c.d);
    frameShift(c.sx, c.sy);
    host.userData.push(() => { sopra.inizia(); const fine = 1 - seg(lt, dur - 0.22, 0.2, ease.linear); liv.forEach((l) => { if (!l.g.visible) return; const o = salta ? (l.i === a ? 1 - clamp01(tau * 5) : clamp01((tau - 0.82) * 6)) : 1; if (o > 0.01) disegna(l, o * fine); }); scale(a, tau, fine); sopra.finisci(); });
  };
  /** Un punto del soggetto: nome d'ancora, [x,y,z], o i lati del soggetto. */
  function punto(l, q) { const an = l.o.ancore || {}, [hw, hh] = l.dim, m = l.o.mira && !(typeof l.o.mira === 'function') ? l.o.mira : V(); if (Array.isArray(q)) return V(...q.map(Number)); const k = piatto(q), f = an[k] || an[Object.keys(an).find((x) => k.includes(x)) || '']; if (f) return (typeof f === 'function' ? f() : f).clone(); return { alto: V(m.x, m.y + hh * 0.9, 0), basso: V(m.x, m.y - hh * 0.9, 0), sinistra: V(m.x - hw * 0.9, m.y, 0), destra: V(m.x + hw * 0.9, m.y, 0) }[k] || m.clone(); }
  function disegna(l, o) {
    const mondo = (v) => schermo(l.g.localToWorld(v.clone())), k = l.k, first = s.index === 0 && l.i === 0;
    l.p.misure.forEach((m, j) => { const e = (l.o.misure && (l.o.misure[m.dove] || (!m.dove && l.o.misure[Object.keys(l.o.misure)[j]]))) || (() => { const [hw, hh] = l.dim; return m.dove === 'altezza' ? [V(hw * 1.08, -hh), V(hw * 1.08, hh)] : [V(-hw, -hh * 1.08), V(hw, -hh * 1.08)]; }), [pa, pb, lato] = e(), g = m.muove && first ? 1 : seg(k, m.inizio ?? 0.05 + j * 0.12, 0.14, ease.outCubic); if (g > 0.01) sopra.misura(mondo(pa), mondo(pb), g, o * clamp01(g * 2), l.val[j].s, m.testo, lato === 0 ? 0 : lato || 1); });
    const L2 = l.p.etichette.map((e, j) => { const [x, y] = mondo(punto(l, e.su)); return { testo: e.testo, x, y, lato: e.lato || (x < innerWidth * (0.5 - l.sbx || 0.5) ? -1 : 1), g: seg(k, e.da ?? 0.12 + j * 0.09, 0.14, ease.outCubic) }; }).filter((e) => e.g > 0.01); if (L2.length && o > 0.5) { const z = zona(l), c = mondo(V()), [hw, hh] = l.dim, su = mondo(V(0, (l.o.mira && l.o.mira.y || 0) + hh * 1.04, (l.dim[2] || 0) * 0.5))[1], giu = mondo(V(0, (l.o.mira && l.o.mira.y || 0) - hh * 1.04, (l.dim[2] || 0) * 0.5))[1]; if (!landscape && hh < hw * 1.22) sopra.righe(L2, Math.max(su, z.y0 * innerHeight), giu, (su + giu) / 2 || c[1]); else sopra.richiami(L2, z.y0 * innerHeight + 2, z.y1 * innerHeight); }
    l.frecce.forEach((m, j) => { const f = l.p.frecce[j], g = clamp01((m.userData.g || 0) * 2 - 1); if (!g || (!f.testo && f.valore === null)) return; const [x, y] = mondo(m.userData.fine), v = Math.min(innerWidth, innerHeight) / 100, ve = Array.isArray(f.verso) ? '' : f.verso, su = ve === 'su', or = ve === 'sinistra' ? -1 : ve === 'destra' ? 1 : 0, parti = [...(f.testo ? [[f.testo, 1]] : []), ...(f.valore !== null ? [[numero(f.valore, f.d), 1], ...(f.unita ? [[f.unita, 0]] : [])] : [])]; sopra.testo(parti, f.entra ? x : x + or * 0.5 * v, f.entra ? y + (su ? 2 : -2) * 0 + (or ? -5 * v : 0) : y + (su ? -3.5 : ve === 'giu' ? 3.5 : 5) * v * (or ? 0.9 : 1), { anc: f.entra && !or ? 'start' : 'middle', o: o * g, size: 4.4 }); });
    if (l.o.sopra) l.o.sopra(sopra, mondo, o, k);
    if (l.p.grafico) { const r = l.o.grafico ? (landscape ? [0.14, 0.2, 0.86, 0.72] : [0.1, 0.3, 0.9, 0.74]) : landscape ? [0.6, 0.26, 0.93, 0.68] : [0.12, 0.67, 0.88, 0.83]; sopra.grafico(l.p.grafico, r, clamp01(k * 1.25), o); }
  }
  /** Righello di scala: compare solo se il copione ha dato le grandezze; durante il salto scorre tra i due valori. */
  function scale(a, tau, fine) {
    const l = liv[a]; if (!l.p.scala) return; const b = liv[a + 1], v = Math.min(innerWidth, innerHeight) / 100; let t; if (tau > 0 && b && b.p.scala) { const q = ease.inOutSine(tau); t = q < 0.02 ? [numero(l.p.scala.v, decimaliDi(l.p.scala.v)), l.p.scala.u] : q > 0.98 ? [numero(b.p.scala.v, decimaliDi(b.p.scala.v)), b.p.scala.u] : lunghezza(Math.exp(lerp(Math.log(l.p.scala.m), Math.log(b.p.scala.m), q))); } else t = [numero(l.p.scala.v, decimaliDi(l.p.scala.v)), l.p.scala.u];
    const x = innerWidth / 2, y = innerHeight * (landscape ? 0.845 : D.didascalia === 'basso' || s.title ? 0.135 : 0.885), h = 9 * v; if (landscape && s.caption) return; sopra.linea(x - h, y, x + h, y, 0.9 * fine); for (let i = -4; i <= 4; i++) { const f = ((i + 4 + tau * 6 * (verso[a] || 1)) % 8 + 8) % 8 - 4, r = salto(f); sopra.linea(x + (f / 4) * h, y - r * v, x + (f / 4) * h, y, 0.75 * fine); } sopra.testo([[t[0], 1], [t[1], 0]], x, y + 4.2 * v, { anc: 'middle', o: fine, size: 4.2 });
  }
  function salto(f) { return Math.abs(f) > 3.9 || Math.abs(f) < 0.05 ? 1.5 : 0.8; }
}
