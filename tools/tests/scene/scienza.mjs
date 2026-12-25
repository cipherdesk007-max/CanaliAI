// Scena "scienza spiegata": numeri italiani, unita', pulizia dei dati, soggetti costruibili senza schermo. Si lancia con tools/tests/scene/scienza.sh
import { pulisciScienza, soggettoDa, SOGGETTI, NOMI_SCIENZA } from '../../../CanaliAI/Resources/Scene/lib/scienza.js';
import { numero, lunghezza, preparaMisura } from '../../../CanaliAI/Resources/Scene/lib/scienza-misure.js';
import { creaM } from '../../../CanaliAI/Resources/Scene/lib/scienza-mat.js';
import { rng } from '../../../CanaliAI/Resources/Scene/lib/math.js';
let n = 0, err = 0; const ok = (x, w) => { n++; if (!x) { err++; console.log('KO', w); } };
const eq = (a, b, w) => ok(JSON.stringify(a) === JSON.stringify(b), `${w}: ${JSON.stringify(a)} invece di ${JSON.stringify(b)}`);
eq(numero(12742), '12.742', 'migliaia'); eq(numero(3.13, 2), '3,13', 'virgola'); eq(numero(-0.001, 1), '0,0', 'mai meno zero'); eq(numero(1480), '1480', 'quattro cifre');
eq(lunghezza(1.79e-9), ['1,79', 'nm'], 'nm'); eq(lunghezza(0.05), ['5,00', 'cm'], 'cm'); eq(lunghezza(1.2742e7), ['12.742', 'km'], 'km');
{ const m = preparaMisura({ da: 3.13, a: 1.79, unita: 'mm', unitaA: 'nanometri' }); eq(m.a(0).s, ['3,13', 'mm'], 'inizio esatto'); eq(m.a(1).s, ['1,79', 'nm'], 'fine esatta'); ok(['µm', 'nm', 'mm'].includes(m.a(0.5).s[1]), 'unita in mezzo'); }
ok(preparaMisura({ unita: 'mm' }) === null, 'misura senza valore: niente numeri inventati');
ok(pulisciScienza({}) === null, 'shot normale'); ok(pulisciScienza({ scienza: { soggetto: 'inesistente' }, caption: 'niente' }) === null, 'soggetto sconosciuto'); eq(pulisciScienza({ scienza: true, caption: 'Le cellule del corpo' }).passi[0].soggetto, 'cellula', 'soggetto dalla frase'); eq(soggettoDa('un buco nero'), 'buco_nero', 'parole composte');
ok(pulisciScienza({ scienza: { soggetto: 'terra', grafico: { punti: [['a', 'x'], ['b', 2]] } } }).passi[0].grafico === null, 'grafico con dati non validi');
ok(NOMI_SCIENZA.length >= 30, 'soggetti ' + NOMI_SCIENZA.length);
globalThis.document = { createElement: () => ({ getContext: () => new Proxy({}, { get: () => () => {}, set: () => true }) }) };
for (const k of NOMI_SCIENZA) for (const landscape of [false, true]) { const u = Object.fromEntries(['uT', 'uDis', 'uSeme', 'uZ', 'uA'].map((x) => [x, { value: 0 }])), K = { u, M: creaM(u), rnd: rng(3), landscape, crea: (q, p) => SOGGETTI[q].crea(p, K) };
  try { const p = k === 'confronto' ? { voci: [{ nome: 'a', valore: 1, unita: 'mm' }, { nome: 'b', valore: 1, unita: 'km' }] } : {}, o = SOGGETTI[k].crea(p, K), d = typeof o.dim === 'function' ? o.dim(0.5) : o.dim; ok(o.g && d.every(isFinite), k + ' misure'); let nan = 0, tri = 0; for (const [t, x] of [[0, 0], [0.7, 0.3], [3.9, 0.98]]) o.anima?.(t, x, { valore: null }); o.g.updateMatrixWorld(true); o.g.traverse((m) => { if (m.geometry) { const a = m.geometry.attributes.position.array; for (let i = 0; i < a.length; i += 97) if (!isFinite(a[i])) nan++; tri += ((m.geometry.index ? m.geometry.index.count : a.length / 3) / 3) * (m.count || 1); } if (m.instanceMatrix) for (const x of m.instanceMatrix.array) if (!isFinite(x)) nan++; }); ok(!nan, k + ' coordinate non valide'); ok(tri < 1.6e6, `${k}: ${Math.round(tri)} triangoli`); if (process.env.VERBOSE && !landscape) console.log(k, Math.round(tri / 1000) + 'k triangoli');
    for (const a of Object.values(o.ancore || {})) { const v = typeof a === 'function' ? a() : a; ok(isFinite(v.x + v.y + v.z), k + ' ancora'); } } catch (e) { ok(false, k + ' ' + e.message); } }
console.log(`scienza: ${n} controlli, ${err} errori`); process.exit(err ? 1 : 0);
