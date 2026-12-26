// Duello a cartone: dalle inquadrature al fotogramma. Aggancio in main.js: cleanAnime(...) nei dati dello shot e animeShot al posto di duelShot.
// Spec (campo `anime` di uno shot, oppure `duel` con resa: 'anime'):
//   { a, b: id di EROI, luogo: prato|bosco|lago|rovine, cielo: sereno|nuvoloso|tramonto|notte, seme, vince: 'a'|'b'|'pari', colori: { a: {...}, b: {...} },
//     piani: [{ tipo, chi: 'a'|'b'|'due', peso | durata, mossa, esito, aura, colpi: [{ chi, mossa, esito, forte }] }] }
//   tipo: faccia presenta occhi scatto scontro scambio colpo carica energia schivata esplosione conseguenze finale. Senza `piani` il racconto lo sceglie la durata.
import { THREE, clamp, clamp01, lerp, ease, rng, smoothstep } from './stage.js';
import { V, rgb, MONDO, tela } from './anime-toon.js';
import { EROI, eroe } from './anime-corpo.js';
import { COLPI, REAZIONI } from './anime-pose.js';
import { VOLTI, primoPiano } from './anime-volto.js';
import { mondo, LUOGHI, CIELI } from './anime-mondo.js';
import { effetti, FINITURA } from './anime-effetti.js';
import { PIANI, inquadra, ALTRO } from './anime-piani.js';

export { EROI, LUOGHI, CIELI }; export const TIPI = Object.keys(PIANI);
const num = (x, d, a, b) => (typeof x === 'number' && isFinite(x) ? clamp(x, a, b) : d), CHI = ['a', 'b'];
/** Racconti pronti: [durata minima, elenco di [tipo, peso, altro]]. Il primo che entra nella durata. */
const RACCONTI = [
  [17, [['faccia', 2.3], ['occhi', 1.5, { chi: 'due' }], ['scatto', 1.5, { chi: 'due' }], ['scontro', 1.6], ['scambio', 3.0], ['colpo', 1.8, { chi: 'b' }], ['carica', 1.4], ['energia', 1.1, { esito: 'schiva' }], ['schivata', 1.2], ['esplosione', 2.2], ['conseguenze', 1.9], ['finale', 2.1]]],
  [10, [['faccia', 1.9], ['occhi', 1.1, { chi: 'due' }], ['scatto', 1.1], ['scambio', 2.4], ['carica', 1.1], ['energia', 1.0, { esito: 'schiva' }], ['esplosione', 1.9], ['finale', 1.7]]],
  [6, [['faccia', 1.5], ['scatto', 0.9], ['scambio', 1.9], ['colpo', 1.7], ['finale', 1.4]]],
  [3.4, [['occhi', 0.9, { chi: 'due' }], ['scambio', 1.8], ['colpo', 1.5]]], [0, [['faccia', 1]]],
];
const SERIE = [[['pugno', 'parata'], ['gancio', 'schiva'], ['calcio', 'colpo', 1], ['spazzata', 'schiva']], [['pugno', 'schiva'], ['calcio', 'sotto'], ['montante', 'colpo', 1], ['gancio', 'parata']], [['gancio', 'parata'], ['calcio', 'sotto'], ['pugno', 'parata'], ['montante', 'colpo', 1]]];

/** Un duello di Storie.swift (modo, colpi con istante) diventa un elenco di inquadrature che rispettano quegli istanti. */
function daDuello(q, D) {
  const m = q.mode, L = [], P = (tipo, da, a, o = {}) => { if (a - da > 0.05) L.push({ tipo, da, durata: a - da, ...o }); };
  if (m === 'vs') { P('presenta', 0, D * 0.33, { chi: 'a' }); P('presenta', D * 0.33, D * 0.66, { chi: 'b' }); P('faccia', D * 0.66, D, { chi: 'a', aura: true }); }
  else if (m === 'azione') { const B = (q.beats || []).map((b) => ({ ...b, mossa: { giravolta: 'calcio' }[b.mossa] || b.mossa })); let da = 0; B.forEach((b, i) => { const n = B[i + 1], fine = n ? Math.max(b.t + 0.25, (b.t + 0.45 + n.t - 0.5) / 2) : D; if (b.mossa === 'energia') { const c = b.t - 0.5; if (c - da > 0.6) { P('carica', da, c, { chi: b.chi }); da = c; } P('energia', da, fine, { chi: b.chi, esito: { schiva: 'schiva', parata: 'parata' }[b.esito] || 'colpo', istante: b.t - da }); } else if (b.esito === 'ko') P('colpo', da, fine, { chi: b.chi, mossa: b.mossa, esito: 'ko', istante: b.t - da }); else { const u = L.at(-1), c = { chi: b.chi, mossa: b.mossa, esito: b.esito === 'schiva' && b.mossa === 'calcio' ? 'sotto' : b.esito, forte: b.forte }; if (u && u.tipo === 'scambio') { u.durata = fine - u.da; u.colpi.push({ ...c, t: b.t - u.da }); } else P('scambio', da, fine, { colpi: [{ ...c, t: b.t - da }] }); } da = fine; }); if (!B.length) P('faccia', 0, D); }
  else if (m === 'vittoria') P('finale', 0, D); else if (m === 'corsa' || m === 'volo') P('scatto', 0, D, { chi: 'a' }); else if (m === 'solo') { P('presenta', 0, D * 0.55, { chi: 'a' }); P('carica', D * 0.55, D, { chi: 'a' }); } else P('faccia', 0, D, { fermo: true });
  return L;
}
/** Accetta solo valori conosciuti: un campo sbagliato diventa quello di serie, mai un errore. */
export function cleanAnime(q, D, duel) {
  if ((!q || typeof q !== 'object') && duel && (duel.resa === 'anime' || (window.__spec && window.__spec.resa === 'anime'))) q = { a: duel.a, b: duel.b, vince: duel.vince, luogo: { tempio: 'rovine', canyon: 'prato', tetto: 'lago', foresta: 'bosco' }[duel.arena], piani: daDuello(duel, D), _tempi: true };
  if (!q || typeof q !== 'object') return null; const ids = Object.keys(EROI), a = EROI[q.a] ? q.a : ids[0], b = EROI[q.b] && q.b !== a ? q.b : ids.find((x) => x !== a), seme = Math.abs(Math.floor(num(q.seme, num(window.__spec && Number(window.__spec.seed), 7, 0, 1e9), 0, 1e9))) % 9973, r = rng(seme + 5);
  const vince = ['a', 'b', 'pari'].includes(q.vince) ? q.vince : 'pari', luogo = LUOGHI.includes(q.luogo) ? q.luogo : LUOGHI[seme % 4], cielo = CIELI.includes(q.cielo) ? q.cielo : { lago: 'nuvoloso', rovine: 'tramonto' }[luogo] || 'sereno';
  let L = (Array.isArray(q.piani) ? q.piani : []).filter((p) => p && TIPI.includes(p.tipo)).slice(0, 24); if (!L.length) L = RACCONTI.find(([m]) => D >= m)[1].map(([tipo, peso, o]) => ({ tipo, peso, ...o }));
  const princ = vince === 'pari' ? 'a' : vince; let piani = L.map((p) => { const o = { tipo: p.tipo, chi: p.chi === 'due' ? 'due' : CHI.includes(p.chi) ? p.chi : princ, durata: num(p.durata, num(p.peso, 1.5, 0.2, 20), 0.2, 60), aura: p.aura, fermo: Boolean(p.fermo), mossa: COLPI[p.mossa] ? p.mossa : undefined, esito: typeof p.esito === 'string' ? p.esito : undefined, istante: p.istante }; if (p.tipo === 'scambio') o.colpi = (Array.isArray(p.colpi) ? p.colpi : []).filter((c) => c && COLPI[c.mossa]).slice(0, 8).map((c, i) => ({ chi: CHI.includes(c.chi) ? c.chi : CHI[i % 2], mossa: c.mossa, esito: REAZIONI[c.esito] ? c.esito : 'parata', forte: Boolean(c.forte), t: c.t })); return o; });
  // le durate si adattano allo shot; gli istanti che arrivano dal copione non si toccano
  if (!q._tempi) { const S = piani.reduce((x, p) => x + p.durata, 0); piani.forEach((p) => { p.durata *= D / S; }); while (piani.length > 1 && piani.some((p) => p.durata < 0.55)) { piani.splice(piani.reduce((m, p, i) => (p.durata < piani[m].durata ? i : m), 0), 1); const S2 = piani.reduce((x, p) => x + p.durata, 0); piani.forEach((p) => { p.durata *= D / S2; }); } }
  let t = 0; piani.forEach((p, i) => { p.t0 = t; t += p.durata; if (p.tipo === 'scambio') { if (!p.colpi.length) { const n = clamp(Math.round(p.durata / 0.72), 1, 4), S = SERIE[(seme + i) % SERIE.length].slice(4 - n), da = r() < 0.5 ? 0 : 1; p.colpi = S.map(([mossa, esito, forte], j) => ({ chi: CHI[(da + j) % 2], mossa, esito, forte: Boolean(forte) })); } const n = p.colpi.length; p.colpi.forEach((c, j) => { if (!(typeof c.t === 'number' && isFinite(c.t))) c.t = 0.34 + (j / n) * Math.max(0, p.durata - 0.45); }); } });
  return { a, b, vince, luogo, cielo, seme, piani, colori: q.colori && typeof q.colori === 'object' ? q.colori : null };
}

// ---------------------------------------------------------------- palco: scena propria, un solo disegno per fotogramma (niente accumulo)
let PALCO = null;
function palco(R) {
  if (PALCO && PALCO.R === R) return PALCO; const sc = new THREE.Scene(), cam = new THREE.PerspectiveCamera(34, 1, 0.1, 420), sole = new THREE.DirectionalLight(0xffffff, 1); sole.castShadow = true; sole.shadow.mapSize.set(2048, 2048); sole.shadow.normalBias = 0.028; sole.shadow.bias = -0.0006; Object.assign(sole.shadow.camera, { near: 0.5, far: 60 }); sc.add(sole, sole.target); const E = effetti(); sc.add(E.g);
  const v = (value) => ({ value }), vuoto = new THREE.Texture(), u = { tS: v(null), tA: v(vuoto), tB: v(vuoto), uLin: v(new THREE.Vector4()), uLinCol: v(V(1, 1, 1)), uImpCol: v(V(1, 0.5, 0.2)), uFlash: v(V(1, 1, 1)), uCen: v(new THREE.Vector2(0.5, 0.5)), uRis: v(new THREE.Vector2(1080, 1920)), uT: v(0), uImp: v(0), uFlashK: v(0), uBloom: v(0.55), uVig: v(0.22), uSep: v(0), uSat: v(1.06), uSRGB: v(0), uQa: v(new THREE.Vector4(0, 0, 1, 1)), uQb: v(new THREE.Vector4(0, 0, 1, 1)), uQuadri: v(0) };
  const mat = new THREE.ShaderMaterial({ uniforms: u, depthTest: false, depthWrite: false, toneMapped: false, vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0., 1.); }', fragmentShader: FINITURA });
  return (PALCO = { R, sc, cam, sole, E, u, mat, rt: null, eroi: new Map(), mondi: new Map(), occhi: new Map(), chiave: '' });
}
/** Un eroe con colori cambiati dal copione resta un personaggio originale: si accettano solo i campi dei colori. */
function prendiEroe(P, id, colori) { const k = id + JSON.stringify(colori || 0); if (!P.eroi.has(k)) { let base = null; if (colori) { base = { ...EROI[id] }; for (const c of ['pelle', 'occhi', 'energia', 'capelli', 'capelli2', 'veste', 'veste2', 'calzoni', 'stivali', 'cinta', 'accento', 'manto', 'fodera']) if (/^#[0-9a-f]{6}$/i.test(colori[c] || '')) base[c] = colori[c]; } while (P.eroi.size >= 4) { const [q, e] = P.eroi.entries().next().value; P.sc.remove(e.gruppo); e.butta(); P.eroi.delete(q); } const e = eroe(id, base); P.sc.add(e.gruppo); P.eroi.set(k, e); } const e = P.eroi.get(k); P.eroi.delete(k); P.eroi.set(k, e); return e; }
function prendiMondo(P, luogo, cielo, seme) { const k = luogo + cielo + seme; if (!P.mondi.has(k)) { for (const [q, m] of P.mondi) { P.sc.remove(m.gruppo); m.butta(); P.mondi.delete(q); } const m = mondo(luogo, cielo, seme); P.sc.add(m.gruppo); P.mondi.set(k, m); } return P.mondi.get(k); }

/** Prepara un duello: restituisce { disegna(t), eventi, materiale }. W, H = pixel veri del fotogramma. */
export function preparaDuello(R, q, W, H) {
  const P = palco(R), land = W > H; let eA, eB, M; // la cache e' condivisa fra gli shot: si richiedono a ogni fotogramma, cosi' tornare indietro nel video funziona sempre
  const prendi = () => { eA = prendiEroe(P, q.a, q.colori && q.colori.a); eB = prendiEroe(P, q.b, q.colori && q.colori.b); M = prendiMondo(P, q.luogo, q.cielo, q.seme % 5); }; prendi();
  const HH = { a: eA.F.h, b: eB.F.h }, FF = { a: eA.F, b: eB.F }; let crat = null, solco = null;
  const N = q.piani.map((p, i) => { const D = p.durata, T = clamp(num(p.istante, { colpo: Math.min(0.75, D * 0.42), energia: Math.min(0.62, D * 0.55), scontro: Math.min(0.75, D * 0.45) }[p.tipo] || D * 0.4, 0.05, D), 0.05, D - 0.05), C = { p: { ...p }, D, T, chi: p.chi === 'due' ? 'a' : p.chi, H: HH, F: FF, land, asp: W / H, cam: P.cam, aura(k, f) { (k === 'a' ? eA : eB).aura(f); }, seme: (q.seme + i * 3) % 97, luogo: q.luogo, vince: q.vince, crat, t: 0, punto(x, c, k) { MONDO.uPunto.value.copy(x); MONDO.uPuntoCol.value.set(...rgb(c)); MONDO.uPuntoK.value = k; }, urto(x, z, r, k) { MONDO.uUrto.value.set(x, z, r, k); } }; const x = PIANI[p.tipo](C); C.stato = x.stato; const o = { p, C, x, crat, solco }; if (C.p._cratere) crat = C.p._cratere; if (C.p._solco) solco = C.p._solco; if (!o.crat && C.p._cratere) o.crat = C.p._cratere; if (C.p._solco) o.solco = C.p._solco; return o; });
  const eventi = N.flatMap(({ p, x }) => (x.eventi || []).map(([t, tipo, forte]) => ({ t: p.t0 + t, tipo, forte: Boolean(forte) })));
  const petto = (s, h) => { const b = s.posa.bac, c = Math.cos(s.giro), n = Math.sin(s.giro), g = s.posa.gira[0], y = 0.94 + 0.35 * Math.cos(g), z = b[2] + 0.35 * Math.sin(g) + 0.1; return V(s.pos.x + z * n * h, s.pos.y + (y + b[1] - 0.94) * h, s.pos.z + z * c * h); };
  const viso = (k, o) => { const F = FF[k], ch = [q[k], k, land, o].join(); if (!P.occhi.has(ch)) { while (P.occhi.size >= 4) { const [a, t] = P.occhi.entries().next().value; t.dispose(); P.occhi.delete(a); } const w = land ? 1280 : 1080, h = land ? 1080 : o ? 1920 : 1080; P.occhi.set(ch, tela(w, h, (c) => primoPiano(c, w, h, F, { ...VOLTI.deciso, gx: 0, ira: 1, apri: 0.84 }, { s: land ? 2.0 : o ? 1.75 : 1.5, cy: o && !land ? 0.42 : 0.47, yv: 455, seme: q.seme + (k === 'a' ? 1 : 2) }), { alfa: true, mip: false })); } return P.occhi.get(ch); };
  // corridoio fra camera e azione, uguale per tutta l'inquadratura (niente alberi che spariscono in corsa)
  const cp = new THREE.PerspectiveCamera(), sgombra = (n) => n.via || (n.via = n.x.occhi ? [] : [0, 0.25, 0.5, 0.75, 1].map((k) => { const lt = k * n.C.D, q = n.x.cam(lt), v = n.C.t; n.C.t = 0; inquadra(cp, n.C, q); n.C.t = v; const m = q.mira || [q.x, 0, q.z], a = cp.position; return [a.x, a.z, m[0], m[2]].map((x) => +x.toFixed(2)); }));
  const disegna = (tv) => {
    const t = Math.round(clamp(tv, 0, 1e6) * 1e4) / 1e4, ch = [q.a, q.b, q.luogo, q.cielo, W, H, t, N.length, q.seme, JSON.stringify(q.piani).length].join(); let i = N.length - 1; while (i > 0 && t < N[i].p.t0 - 1e-4) i--; const { p, C, x, crat: cr, solco: so } = N[i], lt = t - p.t0, u = P.u; if (P.chiave === ch && P.ultimo === disegna) return; P.chiave = ch; P.ultimo = disegna; prendi(); C.nero = false;
    if (!P.rt || P.rt.width !== W || P.rt.height !== H) { if (P.rt) P.rt.dispose(); P.rt = new THREE.WebGLRenderTarget(W, H, { samples: 4, generateMipmaps: true, minFilter: THREE.LinearMipmapLinearFilter }); u.tS.value = P.rt.texture; u.uRis.value.set(W, H); }
    u.uLin.value.set(0, 0, 1, 0); u.uImp.value = 0; u.uFlashK.value = 0; u.uT.value = t; u.uQuadri.value = 0; u.uCen.value.set(0.5, land ? 0.52 : 0.56); u.uImpCol.value.set(...rgb(FF[C.chi].energia)); C.t = t;
    if (x.occhi) { // primi piani disegnati: si stringe, trema, la fascia si apre
      const n = x.occhi.length, a = ease.outCubic(clamp01(lt / 0.16)), z = 1 + 0.07 * clamp01(lt / C.D) + 0.25 * (1 - a), tr = 0.0016 * Math.sin(lt * 70); u.uQuadri.value = n; u.tA.value = viso(x.occhi[0], n === 1); u.uLinCol.value.set(...rgb(FF[x.occhi[0]].energia)); const asp = W / H, per = (w, h, c) => { const k = land && n === 2 ? 1280 / 1080 : w / h; return k / asp; };
      // la tela non ha le proporzioni del quadro: si centra la meta' giusta
      const f = (v, s, k) => { if (land) v.set(n === 2 ? s * -0.25 * 1 + tr : tr, 0, z, s); else v.set(tr * 2, n === 2 ? s * 0.235 : 0, z, s); }; f(u.uQa.value, -1, 'a'); u.uSep.value = n === 2 ? (1 - a) * 0.9 : 0; if (n === 2) { u.tB.value = viso(x.occhi[1], false); f(u.uQb.value, 1, 'b'); } u.uSRGB.value = u.uSRGB.value; return; }
    P.sc.background = null; const S = P.sc, E = P.E, vento = V(0.75 + 0.25 * Math.sin(t * 0.9), 0, -0.22), passo = x.passo || 1, tp = Math.floor(lt * 30 / passo + 1e-3) * passo / 30; MONDO.uPix.value = 1 / (land ? 1080 : 1920); MONDO.uPuntoK.value = 0; MONDO.uUrto.value.set(0, 0, 0, 0); MONDO.uOra.value = t; M.accendi(); for (const m of P.mondi.values()) m.gruppo.visible = m === M;
    inquadra(P.cam, C, x.cam(lt)); E.comincia(); eA.aura(0); eB.aura(0); x.fx(lt, E, u); E.finisci(); if (u.uImp.value > 0 && !C.nero) { M.gruppo.visible = false; E.nudo(); eA.aura(0); eB.aura(0); MONDO.uPuntoK.value = 0; } if (P.cam.position.y < 0.2) P.cam.position.y = 0.2; M.ora(t, vento, P.cam.position); M.libera(sgombra(N[i])); MONDO.uVento.value.copy(vento);
    const sm = M.suolo.uniforms; if (cr) sm.uCratere.value.set(cr[0], cr[1], cr[2], x.cratere ? x.cratere(lt) : cr[3] || 1); else sm.uCratere.value.set(0, 0, 1, 0); if (so) { sm.uSolco.value.set(...so); sm.uSolcoK.value = x.solco ? x.solco(lt) : 1; } else sm.uSolcoK.value = 0;
    let cx = 0, n = 0, cz = 0; for (const e of P.eroi.values()) e.gruppo.visible = false; for (const [k, e] of [['a', eA], ['b', eB]]) { const s = x.stato(k, tp); if (s.via) continue; e.gruppo.visible = true; const camp = [0, 0.08, 0.17, 0.28, 0.42].map((d) => { const a = petto(x.stato(k, tp - d), HH[k]), b = petto(x.stato(k, tp - d - 0.066), HH[k]); return a.sub(b).multiplyScalar(1 / 0.066).clampLength(0, 9); }), V0 = V(); s.storia = (d) => { let j = 0; const D = [0, 0.08, 0.17, 0.28, 0.42]; while (j < 3 && d > D[j + 1]) j++; return V0.lerpVectors(camp[j], camp[j + 1], clamp01((d - D[j]) / (D[j + 1] - D[j]))); }; s.ora = t; s.vento = s.vento || vento; e.metti(s); cx += s.pos.x; cz += s.pos.z; n++; }
    const L = MONDO.uSole.value, T = V(n ? cx / n : 0, 0.8, n ? cz / n : 0), rag = x.ombra || (n === 2 ? 5.2 : 3.6), oc = P.sole.shadow.camera; if (oc.right !== rag) { oc.left = oc.bottom = -rag; oc.right = oc.top = rag; oc.updateProjectionMatrix(); } P.sole.target.position.copy(T); P.sole.position.copy(T).addScaledVector(L, 22); // luce di taglio: sempre da dietro rispetto alla camera
    const d = P.cam.getWorldDirection(V()); MONDO.uTaglio.value.set(d.x * 0.75 - d.z * 0.65, 0.42, d.z * 0.75 + d.x * 0.65).normalize();
    const old = R.getRenderTarget(), au = R.shadowMap.autoUpdate, tm = R.toneMapping, ac = R.autoClear; R.shadowMap.autoUpdate = true; R.toneMapping = THREE.NoToneMapping; R.autoClear = true; const cc = R.getClearColor(new THREE.Color()).clone(), ca = R.getClearAlpha(); R.setClearColor(0xffffff, 1); R.setRenderTarget(P.rt); R.render(S, P.cam); R.setClearColor(cc, ca); R.setRenderTarget(old); R.shadowMap.autoUpdate = au; R.toneMapping = tm; R.autoClear = ac;
  };
  return { disegna, eventi, materiale: P.mat, u: P.u, piani: N, palco: P };
}
/** Libera tutto (fine del video). */
export function buttaAnime() { if (!PALCO) return; for (const e of PALCO.eroi.values()) e.butta(); for (const m of PALCO.mondi.values()) m.butta(); for (const t of PALCO.occhi.values()) t.dispose(); if (PALCO.rt) PALCO.rt.dispose(); PALCO = null; }

/** Come in reale.js (stesso segno sulla scena: chi arriva primo la installa): niente cielo, ombre e sviluppo del colore sotto a un quadro pieno. */
function guardia(scene) {
  if (!scene || scene.userData.reale) return; scene.userData.reale = true; const prima = scene.onBeforeRender; let tm = null, spenti = [];
  scene.onBeforeRender = (r, s, ...x) => { prima.call(scene, r, s, ...x); const on = scene.children.some((o) => o.visible && o.userData.fotoVera); if (on && tm === null) { tm = r.toneMapping; r.toneMapping = THREE.NoToneMapping; r.shadowMap.autoUpdate = false; spenti = scene.children.filter((o) => (o.isMesh || o.isLight) && o.visible); spenti.forEach((o) => { o.visible = false; }); } else if (!on && tm !== null) { r.toneMapping = tm; tm = null; r.shadowMap.autoUpdate = true; r.shadowMap.needsUpdate = true; spenti.forEach((o) => { o.visible = true; }); } };
}
/** Da chiamare una volta sugli shot gia' preparati: chi ha `anime` (o un duello con resa 'anime') passa a questa resa. */
export function conAnime(shots) { for (const s of shots) { s.anime = cleanAnime(s.anime, s.duration, s.duel ? { ...s.duel, resa: s.resa || ((((window.__spec || {}).shots || [])[s.index] || {}).duel || {}).resa } : null); if (s.anime) { s.duel = null; s.media = []; } } }

/** Lo shot dentro al video. env: { camera, renderer }. */
export function animeShot(group, s, rand, env) {
  const R = env.renderer, dpr = window.devicePixelRatio || 1, W = Math.round(innerWidth * dpr), H = Math.round(innerHeight * dpr), d = preparaDuello(R, s.anime, W, H), m = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), d.materiale); d.materiale.userData.shared = true; m.frustumCulled = false; m.renderOrder = 999; group.add(m); group.userData.fotoVera = true; guardia(group.parent); s.sees = () => null; s.anime.eventi = d.eventi;
  return (lt) => { d.u.uSRGB.value = 0; d.disegna(Math.floor((lt + s.start) * 30 + 0.3) / 30 - s.start); /* i sotto-campioni della sfocatura cadono tutti sullo stesso fotogramma */ env.camera.position.set(0, 0, 8); env.camera.lookAt(0, 0, 0); };
}
