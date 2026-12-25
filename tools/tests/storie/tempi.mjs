// Gli istanti dei colpi devono essere gli stessi nella scena, nel programma del Mac e nell'app (tempi.json lo scrive main.swift).
import { readFileSync } from 'node:fs'; import { createRequire } from 'node:module';
const R = new URL('../../../', import.meta.url), prendi = (f, da, a) => { const s = readFileSync(new URL(f, R), 'utf8'), i = s.indexOf(da); return s.slice(i, s.indexOf(a, i)); };
const times = new Function(prendi('CanaliAI/Resources/Scene/lib/duel.js', 'function times', '\n}\n') + '\n}\nreturn times;')();
const { min, max } = Math, tempiColpi = new Function('min', 'max', prendi('training/pc/studio/audio.js', 'const tempiColpi', '\nconst lotta') + '\nreturn tempiColpi;')(min, max);
let err = 0, n = 0; for (const c of JSON.parse(readFileSync(process.argv[2], 'utf8'))) for (const f of [times, tempiColpi]) { n++; const t = f(c.colpi, c.durata); if (t.length !== c.tempi.length || t.some((x, i) => Math.abs(x - c.tempi[i]) > 1e-9)) { err++; console.log('KO', f.name, c.durata, t, c.tempi); } }
console.log(`tempi dei colpi: ${n} confronti, ${err} errori`); process.exit(err || !n ? 1 : 0);
