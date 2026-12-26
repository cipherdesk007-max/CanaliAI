// Ogni ritaglio deve restare dentro alla foto (anche con strati e rotazione), muoversi piano e non sgranare.
import fs from 'node:fs'; import path from 'node:path'; import os from 'node:os';
const L = path.resolve(import.meta.dirname, '../../../CanaliAI/Resources/Scene/lib'), T = fs.mkdtempSync(path.join(os.tmpdir(), 'inq-'));
fs.writeFileSync(T + '/package.json', '{"type":"module"}'); for (const f of ['math.js', 'inquadra.js']) fs.copyFileSync(`${L}/${f}`, `${T}/${f}`);
const { inquadra, ritaglio, zona, tagli, fuoco, sviluppo, MARGINE } = await import(`file://${T}/inquadra.js`); fs.rmSync(T, { recursive: true });
let n = 0, err = 0; const ok = (c, m) => { n++; if (!c) { err++; if (err < 12) console.log('KO', m); } };
let q = 1; const rnd = () => (q = (q * 16807) % 2147483647) / 2147483647;
for (let k = 0; k < 6000; k++) {
  const w = 1000 + rnd() * 4000, h = 1000 + rnd() * 4000, x0 = rnd() * 0.9, y0 = rnd() * 0.9, box = [x0, y0, x0 + rnd() * (1 - x0), y0 + rnd() * (1 - y0)], ar = rnd() < 0.5 ? 9 / 16 : 16 / 9, durata = 1.5 + rnd() * 5;
  const o = { ar, outH: ar < 1 ? 1920 : 1080, durata, modo: ['avvicina', 'scorre', 'allontana', 'sale'][k % 4], verso: k % 2 ? 1 : -1, dettaglio: k % 5 === 0, apertura: k % 7 === 0, tx: 0.5, ty: 0.44 }, p = inquadra({ w, h, box, punto: [rnd(), rnd()] }, o), z = zona(p); let prima = null;
  for (let t = 0; t <= 1.0001; t += 0.1) { const r = ritaglio(p, t), mx = r.w * MARGINE, my = r.h * MARGINE;
    ok(r.x - r.w / 2 - mx * 0.9 >= -1e-6 && r.x + r.w / 2 + mx * 0.9 <= 1 + 1e-6 && r.y - r.h / 2 - my * 0.9 >= -1e-6 && r.y + r.h / 2 + my * 0.9 <= 1 + 1e-6, `fuori ${JSON.stringify([o, box, r])}`);
    ok(r.x - r.w / 2 >= z[0] - 1e-6 && r.x + r.w / 2 <= z[2] + 1e-6 && r.y - r.h / 2 >= z[1] - 1e-6 && r.y + r.h / 2 <= z[3] + 1e-6, 'fuori dalla parte caricata'); ok(Math.abs((r.w * w) / (r.h * h) / ar - 1) < 1e-6, 'proporzioni');
    if (prima) ok(Math.hypot((r.x - prima.x) / r.w, (r.y - prima.y) / r.h) / (0.1 * durata) < 0.3, 'troppo veloce ' + JSON.stringify([o.durata, o.modo, o.dettaglio, box, w, h, p])); prima = r; }
  ok(Math.abs(p.a.z / p.b.z - 1) > 0.015 || Math.abs(p.a.x - p.b.x) > 0.01 * p.cw || Math.abs(p.a.y - p.b.y) > 0.01 * p.ch, `foto ferma ${JSON.stringify(p)}`);
}
const t = tagli(3, 6, 10, [10.4, 11.9, 12.5, 14.2, 15.8]); ok(t[0] === 0 && Math.abs(t[1] - 1.9) < 1e-9 && Math.abs(t[2] - 4.2) < 1e-9, 'tagli a tempo ' + t); ok(tagli(2, 4).join() === '0,2', 'senza musica');
const W = 64, H = 40, px = new Uint8ClampedArray(W * H * 4).fill(40); for (let y = 10; y < 30; y++) for (let x = 40; x < 58; x++) { const i = (y * W + x) * 4; px[i] = 230; px[i + 1] = 120 + ((x * y) % 60); } const f = fuoco(px, W, H); ok(f.punto[0] > 0.55 && f.box[0] > 0.4, 'fuoco ' + JSON.stringify(f.box));
const s = sviluppo(px); ok(s.lo < s.hi && s.gamma >= 0.7 && s.gamma <= 1.35 && s.wb.every((x) => x > 0.85 && x < 1.15), 'sviluppo'); ok(isFinite(sviluppo(new Uint8ClampedArray(400)).gamma), 'foto nera');
console.log(`inquadrature: ${n} prove, errori: ${err}`); process.exit(err ? 1 : 0);
