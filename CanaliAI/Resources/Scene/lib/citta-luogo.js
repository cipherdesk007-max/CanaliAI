// Scena "luogo": s.luogo nel copione -> citta' o paesaggio, edificio protagonista, ora, meteo e volo di camera.
// Aggancio in main.js: installaLuoghi, haLuogo, luogoShot, luogoAttivo (quattro righe, vedi in fondo).
import * as THREE from 'three';
import { clamp, clamp01, lerp, ease, smoothstep, rng } from './math.js';
import { creaU, M, materia } from './citta-materia.js';
import { creaCielo, oraDi, meteoDi } from './citta-cielo.js';
import { creaCitta, STILI, mappaOcclusione } from './citta.js';
import { creaNatura } from './citta-natura.js';
import { creaEdificio, EDIFICI } from './citta-edifici.js';
import { creaVeicoli } from './citta-veicoli.js';
import { creaGente } from './citta-persone.js';
import { creaVerde } from './citta-verde.js';

const MOSSE = ['volo', 'orbita', 'avvicina', 'sali', 'insegui', 'spaccato', 'dettaglio', 'strada', 'allontana'];
const PAROLE = [['diga', /\bdig(a|he)\b/], ['ponte', /\bpont[ei]\b|viadott/], ['stadio', /\bstadi(o)?\b|\baren[ae]\b|anfiteatr/], ['castello', /\bcastell|fortezz|\brocca\b|medieval/], ['stazione', /\bstazion|ferrovi|binari/], ['nave', /\bnav[ei]\b|transatlantic|crocier|piroscaf/], ['torre', /grattaciel|\btorr[ei]\b/], ['casa', /\bcas[ae]\b|\bvill[ae]\b|appartament/], ['terrazze', /terrazz|palazz|condomini|giardin[oi] pensil/]];
/** Dal testo al tipo di luogo; '' se la frase non ne nomina uno. */
export const trovaLuogo = (testo) => { const t = String(testo || '').toLowerCase(); let b = '', p = 1e9; for (const [k, re] of PAROLE) { const m = re.exec(t); if (m && m.index < p) { p = m.index; b = k; } } return b; };
const num = (x, d, a, b) => (typeof x === 'number' && isFinite(x) ? clamp(x, a, b) : d), testo = (x, n = 40) => String(x ?? '').slice(0, n);
/** Ripulisce s.luogo. Restituisce null se non c'e'. Le misure scritte in scena sono SOLO quelle del copione. */
export function pulisciLuogo(l) {
  if (!l || typeof l !== 'object') return null; const tipo = l.tipo === 'citta' ? 'citta' : EDIFICI[l.tipo] ? l.tipo : null; if (!tipo) return null; const E = EDIFICI[tipo] || {};
  return { ...l, tipo, ora: l.ora ?? 'pomeriggio', meteo: meteoDi(l.meteo), stile: STILI[l.stile] ? l.stile : E.stile || 'nordica', contesto: ['citta', 'mare', 'valle', 'collina', 'campagna', 'fiume'].includes(l.contesto) ? l.contesto : E.contesto || 'citta', camera: MOSSE.includes(l.camera) ? l.camera : 'volo', dettaglio: testo(l.dettaglio, 24), misure: (Array.isArray(l.misure) ? l.misure : []).filter((m) => m && testo(m.testo)).slice(0, 4).map((m) => ({ testo: testo(m.testo, 28), asse: ['alto', 'largo', 'fondo'].includes(m.asse) ? m.asse : 'alto', da: num(m.da, 0, 0, 1), a: num(m.a, 1, 0, 1) })), etichette: (Array.isArray(l.etichette) ? l.etichette : []).filter((m) => m && testo(m.testo)).slice(0, 4).map((m) => ({ testo: testo(m.testo, 32), ancora: testo(m.ancora, 24) })) };
}
export const haLuogo = (s) => Boolean(s && s.luogo);
export function preparaLuoghi(shots, spec = {}) { for (const s of shots) { s.luogo = pulisciLuogo(s.luogo && { seme: spec.seed, ...s.luogo }) || (spec.autoLuoghi && !(s.data || s.duel || (s.media && s.media.length)) ? pulisciLuogo({ seme: spec.seed, tipo: trovaLuogo(`${s.title || ''} ${s.caption || ''}`) }) : null); } }

let S = null, acceso = null; const G0 = {};
export function installaLuoghi(o) { S = o; }
/** Accende la luce del luogo o rimette com'era quella del look. Va chiamata a ogni istante, dopo le altre luci. */
export function luogoAttivo(s) {
  const l = haLuogo(s) ? s.luogo.A || null : null; if (l === acceso) return; if (acceso) acceso.cielo.spegni(); // la mappa d'ombra pesa: ne resta in memoria una sola
  const { scene } = S.stage, spenti = [S.sky, S.hemi, S.key, S.rimA, S.rimB].filter(Boolean);
  if (!acceso) { G0.env = scene.environment; G0.k = scene.environmentIntensity; G0.fog = scene.fog; G0.near = S.stage.camera.near; G0.far = S.stage.camera.far; G0.fov = S.stage.camera.fov; G0.vis = spenti.map((x) => x.visible); }
  if (l) { scene.environment = l.cielo.env; scene.environmentIntensity = l.cielo.envK; scene.fog = null; spenti.forEach((x) => { x.visible = false; }); }
  else { scene.environment = G0.env; scene.environmentIntensity = G0.k; scene.fog = G0.fog; spenti.forEach((x, i) => { x.visible = G0.vis[i]; }); Object.assign(S.stage.camera, { near: G0.near, far: G0.far, fov: G0.fov }); }
  acceso = l;
}

/** Costruisce il mondo di una scena. Indipendente dalla pagina: serve anche alla pagina di prova. */
/** Sole all'orizzonte: di lato e un po' davanti, cosi' si vede il bagliore e l'acqua brilla. */
const basso = (ora) => { const o = oraDi(ora); return (o > 6 && o < 8) || (o > 17.6 && o < 20.2); };
export function creaLuogo(l, { renderer, seme = 7 }) {
  const U = creaU(), g = new THREE.Group(), passi = [], base = { seme, stile: l.stile };
  const cielo = creaCielo({ renderer, U, ora: l.ora, meteo: l.meteo, seme, verso: num(l.sole, (basso(l.ora) ? -72 : -146) * giroDi(l, seme), -180, 180), foschia: num(l.foschia, 1, 0.1, 4) * (l.contesto === 'citta' ? 1 : 0.62) }); g.add(cielo.gruppo);
  if (/^#[0-9a-f]{6}$/i.test(l.coloreSezione || '')) U.uSezione.value.set(l.coloreSezione); if (l.camera === 'spaccato' || l.spaccato) cielo.envK *= 1.4;
  let E = null, citta = null, natura = null;
  if (l.tipo !== 'citta') { E = creaEdificio(U, l.tipo, l, { seme, citta: l.contesto === 'citta' }); }
  const sp = E ? E.spazio : { w: 60, d: 40 };
  if (l.contesto === 'citta') { citta = creaCitta(U, { ...base, spazio: sp, canale: l.canale !== false, tram: l.tram !== false, traffico: num(l.traffico, 0.7, 0, 1), gente: num(l.gente, 0.7, 0, 1.5), alti: num(l.alti, 0.5, 0, 1), aperto: E && l.camera === 'spaccato' && E.taglio.n[0] ? 1 : 0 }); g.add(citta.gruppo); passi.push(citta.update); }
  else { natura = creaNatura(U, l.contesto, { ...base, E, l }); g.add(natura.gruppo); if (natura.update) passi.push(natura.update); }
  if (E) { g.add(E.gruppo); if (E.update) passi.push(E.update); if (E.veicoli.length) { const v = creaVeicoli(U, E.veicoli); g.add(v.gruppo); passi.push(v.update); } if (E.gente.length) { const v = creaGente(U, E.gente, { seme: seme + 5 }); g.add(v.gruppo); passi.push(v.update); } }
  const W = { gruppo: g, U, cielo, citta, natura, E, seme, update(t) { cielo.update(t); for (const f of passi) f(t); }, dispose() { cielo.dispose(); if (U.uOccl.value) U.uOccl.value.dispose(); g.traverse((o) => { if (o.geometry) o.geometry.dispose(); }); } };
  g.traverse((o) => { if (o.isMesh && !o.isInstancedMesh) { o.updateMatrix(); o.matrixAutoUpdate = false; } });
  // gli alberi si piantano per ultimi, uno schema per inquadratura: nessuno davanti all'obiettivo, lungo tutto il volo
  W.inquadra = (l2, o) => {
    const rg = regia(l2, W, { seme, ...o }), tr = []; if (l2.camera !== 'insegui') for (let i = 0; i <= 30; i++) { const q = rg.a(i / 30, 0); tr.push([q.pos.clone(), q.mira.clone(), q.d]); }
    const v = new THREE.Vector3(), w = new THREE.Vector3(), copre = (a) => tr.some(([p, m, d]) => { const ra = (a.h || 6) * (a.tipo === 'cespuglio' ? 0.6 : 0.46); v.set(a.x, a.y + (a.h || 6) * 0.55, a.z).sub(p); if (v.length() < ra + 1.2) return true; w.copy(m).sub(p).normalize(); const k = v.dot(w); return a.tipo !== 'cespuglio' && k > 0 && k < d * 0.62 && v.addScaledVector(w, -k).length() < ra * 0.9 + k * (a.h > 2 ? 0.13 : 0.05); });
    const lista = [...(E ? E.verde : []), ...((citta || natura).alberi || [])].filter((a) => !copre(a)); rg.verde = new THREE.Group(); if (lista.length) rg.verde.add(creaVerde(U, lista, { seme, stagione: l.stagione })); g.add(rg.verde); return rg;
  };
  return W;
}

/** Da che lato si guarda (1 = da destra). Il sole sta sempre dall'altra parte: facciate modellate e ombre lunghe verso la camera. */
export const giroDi = (l, seme) => (l.giro === 1 || l.giro === -1 ? l.giro : rng(seme * 31 + 7)() < 0.5 ? 1 : -1);
// ---------------------------------------------------------------- camera: pose (mira, giro, altezza, distanza) e curva morbida fra le pose
const R = Math.PI / 180;
function curva(P, k) { // Catmull-Rom su [x,y,z,az,el,ln d]: la velocita' non salta mai fra una posa e l'altra
  if (P.length === 1) return P[0]; const n = P.length - 1, x = clamp01(k) * n, i = Math.min(n - 1, Math.floor(x)), t = x - i, a = P[Math.max(0, i - 1)], b = P[i], c = P[i + 1], d = P[Math.min(n, i + 2)];
  return b.map((_, j) => 0.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t * t * t));
}
export function regia(l, W, { orizz, seme = 7, durata = 5 }) {
  const E = W.E, r = rng(seme * 31 + 7), fov = orizz ? 32 : 44, asp = orizz ? 16 / 9 : 9 / 16, tan = Math.tan((fov / 2) * R), H = E ? E.alto : 24, La = E ? E.largo : 90, Pr = E ? E.fondo : 60, gira = giroDi(l, seme);
  const riempie = (w, h, m = 1.15) => Math.max((h / 2 / tan) * m, (w / 2 / (tan * asp)) * m), c = E ? E.centro : [0, 8, 0], diag = Math.hypot(La, Pr) * 0.82, dE = riempie(Math.min(diag, H * 2.2 + La * 0.35), H * 1.5, 1.05), posa = (x, y, z, az, el, d) => [x, y, z, az * R, el * R, Math.log(d)];
  const azE = E && E.az !== undefined ? E.az : 34, eroe = posa(...c, azE * gira, E && E.el !== undefined ? E.el : 17, dE), gen = posa(c[0], c[1] * 0.6 + 22, c[2] - 30, (azE - 12) * gira, 21, Math.max(dE * 1.2, Math.min(420, dE * 1.9 + 70))), A = E ? E.ancore : {}, nomi = Object.keys(A), nd = A[l.dettaglio] ? l.dettaglio : A[E && E.principale] ? E.principale : nomi[0], q = nd && A[nd];
  const det = q ? posa(q.p.x, q.p.y, q.p.z, (q.az ?? azE) * (q.fisso ? 1 : gira), q.el ?? 14, (q.d ?? 14) * (orizz ? 0.92 : 1.15)) : posa(c[0], 3, c[2] + 20, 10 * gira, 8, 24), mez = eroe.map((x, i) => (i === 5 ? lerp(eroe[5], det[5], 0.45) : lerp(x, det[i], 0.55)));
  const sposta = (p, o) => p.map((x, i) => x + (o[i] || 0)), mossa = l.camera; let P;
  switch (mossa) {
    case 'orbita': P = [sposta(eroe, [0, 0, 0, -26 * R * gira, 6 * R, 0.1]), eroe, sposta(eroe, [0, 0, 0, 26 * R * gira, -2 * R, -0.04])]; break;
    case 'avvicina': P = [sposta(eroe, [0, 0, 0, 14 * R * gira, 5 * R, 0.32]), sposta(eroe, [0, 0, 0, -6 * R * gira, -3 * R, -0.22])]; break;
    case 'allontana': P = [det, mez, eroe, sposta(gen, [0, 0, 0, 0, 0, -0.35])]; break;
    case 'dettaglio': P = [sposta(det, [0, 0, 0, 13 * R * gira, 5 * R, 0.35]), sposta(det, [0, 0, 0, -9 * R * gira, 0, -0.08])]; break;
    case 'sali': P = [posa(c[0], 2.2, c[2] + Pr * 0.42, 12 * gira, 3, 26), posa(c[0], H * 0.45, c[2] + Pr * 0.2, 22 * gira, 6, dE * 0.55), sposta(eroe, [0, H * 0.12, 0, 0, 8 * R, 0.05])]; break;
    case 'spaccato': { const z = E ? E.vistaTaglio : null; const p = z ? posa(...z.p, z.az, z.el, riempie(z.w, z.h, 1.06)) : eroe; P = [sposta(p, [0, 0, 0, 24 * R, 9 * R, 0.36]), p, sposta(p, [0, 0, 0, -8 * R, -2 * R, -0.16])]; break; }
    case 'strada': P = [posa(-6 * gira, 2.4, c[2] + Pr / 2 + 16, 62 * gira, 2, 30), posa(6 * gira, 3.2, c[2] + Pr / 2 + 12, 44 * gira, 3, 24)]; break;
    default: P = [gen, sposta(eroe, [0, 0, 0, 10 * R * gira, 5 * R, 0.12]), mez, det];
  }
  // niente palazzi fra camera e soggetto: se il raggio ne tocca uno, si alza quel tanto che serve (deciso prima, quindi fluido)
  const vol = W.citta ? W.citta.volumi.filter((v) => Math.hypot(v[0], v[1]) < 420) : [], ph = new THREE.Vector3(), mi = new THREE.Vector3();
  const metti = (p) => { const d = Math.exp(p[5]); mi.set(p[0], p[1], p[2]); ph.set(p[0] + Math.sin(p[3]) * Math.cos(p[4]) * d, p[1] + Math.sin(p[4]) * d, p[2] + Math.cos(p[3]) * Math.cos(p[4]) * d); };
  const libero = (p) => { metti(p); for (let i = 1; i <= 24; i++) { const k = i / 24, x = lerp(mi.x, ph.x, k), y = lerp(mi.y, ph.y, k), z = lerp(mi.z, ph.z, k), m = 2 + 5 * k; for (const v of vol) if (y < v[4] + m && Math.abs(x - v[0]) < v[2] / 2 + m && Math.abs(z - v[1]) < v[3] / 2 + m) return false; } return true; };
  let alza = []; if (vol.length) { const N = 24; for (let i = 0; i <= N; i++) { let a = 0; const p = curva(P, i / N); while (a < 60 && !libero(sposta(p, [0, 0, 0, 0, a * R]))) a += 2.5; alza.push(a * R); } for (let q = 0; q < 6; q++) alza = alza.map((x, i) => Math.max(x, 0.5 * ((alza[i - 1] ?? x) + (alza[i + 1] ?? x)) * 0.97)); for (let q = 0; q < 4; q++) alza = alza.map((x, i) => (x * 2 + (alza[i - 1] ?? x) + (alza[i + 1] ?? x)) / 4); }
  const suolo = W.natura ? W.natura.quota : () => 0, K = mossa === 'volo' || mossa === 'allontana' ? (k) => lerp(k, ease.inOutSine(k), 0.75) : (k) => lerp(k, ease.inOutSine(k), 0.55);
  return { fov, durata, nome: nd, pose: P, a(k0, lt) {
    let k = K(clamp01(k0)), p = curva(P, k); if (alza.length) { const x = k * (alza.length - 1), i = Math.min(alza.length - 2, Math.floor(x)); p = sposta(p, [0, 0, 0, 0, lerp(alza[i], alza[i + 1], smoothstep(0, 1, x - i))]); }
    metti(p); ph.y = Math.max(ph.y, suolo(ph.x, ph.z) + 1.4); return { pos: ph, mira: mi, d: Math.exp(p[5]) };
  } };
}
/** Inseguimento: camera dietro e di lato a un'auto del viale (o su strada in campagna). */
function insegui(W, l) {
  const v = W.citta ? W.citta.viale : W.natura && W.natura.viale; if (!v) return null; const co = v.corsie[2] || v.corsie[0], vel = 12, zc = co.z; let x0 = -150;
  let t0 = 0; const posto = (t) => { const s = vel * (t - t0); return { x: x0 + s, y: v.y ? v.y(x0 + s) : 0, z: v.zx ? v.zx(x0 + s) : zc, ry: v.dir ? v.dir(x0 + s) : Math.PI / 2, s }; }; 
  const auto = creaVeicoli(W.U, [{ tipo: ['utilitaria', 'berlina', 'familiare', 'suv', 'furgone', 'autobus', 'camion'].includes(l.veicolo) ? l.veicolo : 'familiare', c: /^#[0-9a-f]{6}$/i.test(l.coloreVeicolo || '') ? l.coloreVeicolo : '#e2a01c', dett: true, moto: (t) => posto(t) }]); W.gruppo.add(auto.gruppo); const pos = new THREE.Vector3(), mira = new THREE.Vector3();
  return { gruppo: auto.gruppo, parti: (t) => { // entra nel varco piu' largo della corsia: nessuno la tampona
    t0 = t; if (!co.posti) return; let best = -1; for (let x = -190; x <= -70; x += 2) { const q = (((x + co.L / 2 - co.vel * t) % co.L) + co.L) % co.L; let m = 60; for (const p of co.posti) { const d = Math.abs(p - q); m = Math.min(m, d, co.L - d); } if (m > best + 0.5) { best = m; x0 = x; } } }, update: (t) => auto.update(t), a(k, lt, t, orizz) { const p = posto(t), e = ease.inOutSine(k), an = p.ry + Math.PI + lerp(-0.42, 0.78, e), d = lerp(11.5, 7.6, e) * (orizz ? 0.9 : 1.12), h = lerp(4.6, 2.1, e); mira.set(p.x + Math.sin(p.ry) * 1.2, (p.y || 0) + 0.95, p.z + Math.cos(p.ry) * 1.2); pos.set(p.x + Math.sin(an) * d, (p.y || 0) + h, p.z + Math.cos(an) * d); return { pos, mira, d }; } };
}

const mondi = new Map();
/** Due scene di fila nello stesso posto usano lo stesso mondo: cambia solo l'inquadratura. */
const chiave = (l) => JSON.stringify({ ...l, camera: l.camera === 'spaccato' || Boolean(l.spaccato), spaccato: 0, dettaglio: 0, misure: 0, etichette: 0, giro: giroDi(l, l.seme || 7), A: 0, veicolo: 0, coloreVeicolo: l.tipo === 'citta' ? 0 : l.coloreVeicolo, W: 0 });
export function luogoShot(group, s, rand, env) {
  const l = s.luogo, { stage } = S, orizz = env.landscape, seme = num(l.seme, 7, 0, 1e9), k = chiave(l); for (const [q, m] of mondi) if (q !== k && !m.usi.some((u) => u.parent)) { m.W.dispose(); mondi.delete(q); } // le scene buttate liberano cielo e ombre
  if (!mondi.has(k)) mondi.set(k, { W: creaLuogo({ ...l, A: undefined }, { renderer: stage.renderer, seme }), usi: [] }); const { W, usi } = mondi.get(k); usi.push(group); if (!W.gruppo.parent) group.add(W.gruppo); l.A = W;
  const mano = montaRegia(l, W, { orizz, durata: s.duration }), cam = env.camera, T = env.label ? misure(l, W, env, group) : null;
  return (lt) => { if (W.gruppo.parent !== group) group.add(W.gruppo); const t = s.start + lt, q = mano(lt, t); cam.position.copy(q.pos); cam.near = q.near; cam.far = q.far; cam.fov = q.fov; cam.up.set(0, 1, 0); cam.lookAt(q.mira); if (orizz) env.frameShift(s.title ? -0.1 : 0, 0.02); else env.frameShift(0, 0.05); stage.accum.dof.aperture = q.lente; stage.accum.dof.focus = q.d; if (T) T(lt); };
}
/** Muove mondo, ombre e camera in un istante. Usata dalla scena e dalla pagina di prova. */
export function montaRegia(l, W, { orizz, durata = 5 }) {
  const g = W.inquadra(l, { orizz, durata }), I = l.camera === 'insegui' ? insegui(W, l) : null, taglia = W.E && (l.camera === 'spaccato' || l.spaccato) ? W.E.taglio : null; let primo = null, foto = null;
  return (lt, t) => {
    if (W.verde !== g.verde) { if (W.verde) W.verde.visible = false; g.verde.visible = true; W.verde = g.verde; }
    const mia = I ? I.gruppo : null; if (W.mia !== mia) { if (W.mia) W.mia.visible = false; if (mia) mia.visible = true; W.mia = mia; }
    const k = clamp01(lt / durata); if (I) { if (primo === null) { primo = t - lt; I.parti(primo); } I.update(t); } W.update(t);
    if (taglia) { const e = l.camera === 'spaccato' ? ease.inOutCubic(clamp01((k - 0.1) / 0.5)) : 1; W.U.uTaglio.value.set(...taglia.n, lerp(taglia.da, taglia.a, e)); }
    const q = I ? I.a(k, lt, t, orizz) : g.a(k, lt), r = clamp(q.d * 1.35, 34, 300), pt = q.mira; fot = Math.round(t * 30); if (fot !== foto || !W.cielo.sole.shadow.map) { foto = fot; W.cielo.punta(pt.x, 0, pt.z, r + Math.max(0, pt.y) * 0.8); } // una mappa d'ombra per fotogramma, non per campione
    return { pos: q.pos, mira: q.mira, d: q.d, fov: g.fov, near: clamp(q.d * 0.03, 0.25, 4), far: 5200, lente: q.d < 45 ? q.d * 0.0011 : 0 };
  };
}
/** Quote e nomi: linee sottili agganciate all'edificio, con il testo del copione. */
function misure(l, W, env, dove) {
  if (!W.E || !(l.misure.length || l.etichette.length)) return null; const E = W.E, [cx, , cz] = E.centro, w = E.largo / 2, d = E.fondo / 2, y0 = E.base || 0, H = E.alto, mat = new THREE.MeshBasicMaterial({ color: '#ffffff', fog: false, depthTest: false, transparent: true }), put = [], pt = (x, y, z) => new THREE.Vector3(x, y, z);
  l.misure.forEach((m, i) => { const o = 3 + i * 3.5, A = m.asse === 'alto' ? [pt(cx + w + o, y0 + H * m.da, cz + d), pt(cx + w + o, y0 + H * m.a, cz + d)] : m.asse === 'largo' ? [pt(cx - w + 2 * w * m.da, y0 + 0.6, cz + d + o), pt(cx - w + 2 * w * m.a, y0 + 0.6, cz + d + o)] : [pt(cx + w + o, y0 + 0.6, cz - d + 2 * d * m.da), pt(cx + w + o, y0 + 0.6, cz - d + 2 * d * m.a)]; const b = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), mat); b.renderOrder = 30; const capi = [0, 1].map(() => { const c = new THREE.Mesh(b.geometry, mat); c.renderOrder = 30; dove.add(c); return c; }); dove.add(b); const lab = env.label('call'); put.push((lt, sp) => { const e = ease.inOutCubic(clamp01((lt - 0.5 - i * 0.35) / 0.9)), B = A[0].clone().lerp(A[1], e), dir = A[1].clone().sub(A[0]).normalize(), L = Math.max(0.01, A[0].distanceTo(B)); b.position.copy(A[0]).lerp(B, 0.5); b.quaternion.setFromUnitVectors(new THREE.Vector3(0, 1, 0), dir); b.scale.set(sp, L, sp); [A[0], B].forEach((q, j) => { capi[j].position.copy(q); capi[j].quaternion.copy(b.quaternion); capi[j].scale.set(sp * 9, sp, sp * 9); }); lab(`<s></s>${env.esc(m.testo)}`, A[0].clone().lerp(A[1], 0.55), clamp01((lt - 1 - i * 0.35) / 0.3)); }); });
  l.etichette.forEach((m, i) => { const a = E.ancore[m.ancora]; if (!a) return; const lab = env.label('call'); put.push((lt) => lab(`<s></s>${env.esc(m.testo)}`, a.p.clone().add(new THREE.Vector3(0, 1.5, 0)), clamp01((lt - 0.8 - i * 0.4) / 0.35))); });
  return (lt) => { const sp = env.camera.position.distanceTo(pt(...E.centro)) * 0.0022; for (const f of put) f(lt, sp); };
}
