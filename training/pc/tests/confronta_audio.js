// node confronta_audio.js lavoro.json voci/ fuori   -> scrive voci/<i>-<k>.f32 (48 kHz, per il codice Swift) e fuori.js.{f32,json}
const fs = require('fs'), A = require('../studio/audio.js'), [, , lavoro, voci, fuori] = process.argv;
const a = JSON.parse(fs.readFileSync(lavoro)).video.audio, f32 = (p) => { const b = fs.readFileSync(p); return new Float32Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)); };
const v = a.battute.map((b, i) => b.pezzi.map((_, k) => { const x = A.ricampiona(f32(`${voci}/${i}-${k}.raw`), 44100); fs.writeFileSync(`${voci}/${i}-${k}.f32`, Buffer.from(x.buffer)); return x; }));
const parti = [], t = Date.now(), r = A.costruisci(a, v, 48000, (l, d) => { const x = new Float32Array(l.length * 2); for (let i = 0; i < l.length; i++) { x[2 * i] = l[i]; x[2 * i + 1] = d[i]; } parti.push(Buffer.from(x.buffer)); });
r.secondi = (Date.now() - t) / 1000; fs.writeFileSync(fuori + '.js.f32', Buffer.concat(parti)); fs.writeFileSync(fuori + '.js.json', JSON.stringify(r));
