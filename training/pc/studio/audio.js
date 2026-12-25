// Audio dei video sul Mac: copia fedele, in JavaScript, di CanaliAI/Render/{AudioMaster,MusicEngine,SFXEngine,AudioPipeline}.swift
// e della stima dei tempi delle parole di SpeechEngine.swift. Gira dentro lo stesso Chrome che disegna le scene (o in Node per le
// prove): niente da compilare sul Mac. tests/test_audio_mac.py lo confronta con il codice Swift vero, campione per campione.
// SE CAMBI UNO DEI FILE SWIFT, CAMBIA ANCHE QUESTO.
(function (radice) {
'use strict';
const SR = 48000, FPS = 30, SPF = 1600, TAU = 2 * Math.PI;
const dbToGain = (db) => Math.pow(10, db / 20), gainToDb = (g) => 20 * Math.log10(Math.max(g, 1e-9));
const { sin, cos, exp, tanh, min, max, abs, pow, trunc, floor, ceil, sqrt } = Math;

// ---------------------------------------------------------------- caso con seme (SplitMix64, 64 bit fatti con due da 32)
const mulhi = (a, b) => { // parte alta di a*b (32x32 senza segno)
  const a0 = a & 0xffff, a1 = a >>> 16, b0 = b & 0xffff, b1 = b >>> 16, p = a0 * b0, q = a1 * b0 + (p >>> 16), r = a0 * b1 + (q & 0xffff);
  return (a1 * b1 + floor(q / 65536) + floor(r / 65536)) >>> 0;
};
class Caso {
  constructor(seed, salt = 0) {
    const M = (1n << 64n) - 1n, s = ((BigInt(trunc(seed)) & M) * 0x9E3779B97F4A7C15n + (BigInt(salt) & M) * 0xD1B54A32D192ED03n) & M;
    this.h = Number(s >> 32n); this.l = Number(s & 0xffffffffn);
  }
  copia() { const c = Object.create(Caso.prototype); c.h = this.h; c.l = this.l; return c; }
  next() { // risultato in this.a (alto) e this.b (basso)
    let l = this.l + 0x7F4A7C15, h = this.h + 0x9E3779B9 + (l > 0xffffffff ? 1 : 0); this.l = l >>>= 0; this.h = h >>>= 0;
    let zl = (l ^ ((l >>> 30) | (h << 2))) >>> 0, zh = (h ^ (h >>> 30)) >>> 0;                         // z ^= z >> 30
    let t = (mulhi(zl, 0x1CE4E5B9) + Math.imul(zh, 0x1CE4E5B9) + Math.imul(zl, 0xBF58476D)) >>> 0; zl = Math.imul(zl, 0x1CE4E5B9) >>> 0; zh = t;
    t = (zl ^ ((zl >>> 27) | (zh << 5))) >>> 0; zh = (zh ^ (zh >>> 27)) >>> 0; zl = t;                 // z ^= z >> 27
    t = (mulhi(zl, 0x133111EB) + Math.imul(zh, 0x133111EB) + Math.imul(zl, 0x94D049BB)) >>> 0; zl = Math.imul(zl, 0x133111EB) >>> 0; zh = t;
    this.b = (zl ^ ((zl >>> 31) | (zh << 1))) >>> 0; this.a = (zh ^ (zh >>> 31)) >>> 0;                // z ^= z >> 31
  }
  unit() { this.next(); return (this.a * 2097152 + (this.b >>> 11)) / 9007199254740992; }
  bipolar() { return this.unit() * 2 - 1; }
  int(n) { this.next(); return n <= 1 ? 0 : ((this.a % n) * (4294967296 % n) + this.b) % n; }
}

class Biquad {
  constructor(b0, b1, b2, a1, a2) { this.b0 = b0; this.b1 = b1; this.b2 = b2; this.a1 = a1; this.a2 = a2; this.z1 = 0; this.z2 = 0; }
  process(x) { const y = this.b0 * x + this.z1; this.z1 = this.b1 * x - this.a1 * y + this.z2; this.z2 = this.b2 * x - this.a2 * y; return y; }
  static highPass(f, q = 0.7071) { const w = TAU * f / SR, c = cos(w), al = sin(w) / (2 * q), a0 = 1 + al; return new Biquad((1 + c) / 2 / a0, -(1 + c) / a0, (1 + c) / 2 / a0, -2 * c / a0, (1 - al) / a0); }
  static highShelf(f, db) {
    const a = pow(10, db / 40), w = TAU * f / SR, c = cos(w), al = sin(w) / 2 * sqrt(2), s = 2 * sqrt(a) * al, a0 = (a + 1) - (a - 1) * c + s;
    return new Biquad(a * ((a + 1) + (a - 1) * c + s) / a0, -2 * a * ((a - 1) + (a + 1) * c) / a0, a * ((a + 1) + (a - 1) * c - s) / a0, 2 * ((a - 1) - (a + 1) * c) / a0, ((a + 1) - (a - 1) * c - s) / a0);
  }
}

class Volume { // LUFS integrati (ITU-R BS.1770)
  constructor() {
    const s1 = () => new Biquad(1.53512485958697, -2.69169618940638, 1.19839281085285, -1.69065929318241, 0.73248077421585);
    const s2 = () => new Biquad(1, -2, 1, -1.99004745483398, 0.99007225036621);
    this.l1 = s1(); this.r1 = s1(); this.l2 = s2(); this.r2 = s2(); this.e = 0; this.n = 0; this.hops = [];
  }
  add(l, r) { const a = this.l2.process(this.l1.process(l)), b = this.r2.process(this.r1.process(r)); this.e += a * a + b * b; if (++this.n === 4800) { this.hops.push(this.e / 4800); this.e = 0; this.n = 0; } }
  get integrato() {
    const h = this.hops; if (h.length < 4) return null;
    const b = []; for (let i = 0; i + 4 <= h.length; i++) b.push((h[i] + h[i + 1] + h[i + 2] + h[i + 3]) / 4);
    const loud = (x) => -0.691 + 10 * Math.log10(max(x, 1e-12)), media = (v) => v.reduce((x, y) => x + y, 0) / v.length;
    const forti = b.filter((x) => loud(x) > -70); if (!forti.length) return null;
    const gate = loud(media(forti)) - 10, rel = forti.filter((x) => loud(x) > gate); return rel.length ? loud(media(rel)) : null;
  }
}

class Limitatore { // picco reale (4x), 5 ms di anticipo
  constructor(tettoDb, rilascioMs = 60) {
    this.c = Math.fround(dbToGain(tettoDb)); this.rel = 1 - exp(-1 / (rilascioMs / 1000 * SR));
    this.dl = new Float32Array(246); this.dr = new Float32Array(246); this.g = new Float32Array(240).fill(1); this.held = new Float32Array(240).fill(1);
    this.pos = 0; this.hl = new Float32Array(24); this.hr = new Float32Array(24); this.hp = 0; this.mv = 1; this.age = 0; this.env = 1; this.sum = 240; this.rid = 0; this.ol = 0; this.or = 0;
  }
  process(l, r) {
    const { hl, hr, held, g, dl, dr, c } = this, F = Limitatore.fasi;
    hl[this.hp] = l; hl[this.hp + 12] = l; hr[this.hp] = r; hr[this.hp + 12] = r; const hp = this.hp = (this.hp + 1) % 12;
    let picco = max(abs(hl[hp + 5]), abs(hr[hp + 5]));
    for (let p = 0; p < 3; p++) { const h = F[p]; let a = 0, b = 0; for (let k = 0; k < 12; k++) { a += hl[hp + k] * h[k]; b += hr[hp + k] * h[k]; } a = abs(a); b = abs(b); if (a > picco) picco = a; if (b > picco) picco = b; }
    const need = picco > c ? c / picco : 1, gi = this.pos % 240; held[gi] = need;
    if (need <= this.mv) { this.mv = need; this.age = 0; } else if (++this.age >= 240) { this.mv = 1; this.age = 0; for (let k = 0; k < 240; k++) { const v = held[(gi - k + 240) % 240]; if (v < this.mv) { this.mv = v; this.age = k; } } }
    this.env = this.mv < this.env ? this.mv : this.env + (this.mv - this.env) * this.rel;
    this.sum -= g[gi]; g[gi] = this.env; this.sum += g[gi];
    const k = min(1, this.sum / 240); if (k < this.minG || this.minG === undefined) this.minG = k;
    const di = this.pos % 246; this.ol = dl[di] * k; this.or = dr[di] * k; dl[di] = l; dr[di] = r; this.pos++;
  }
  get riduzioneDb() { return min(0, gainToDb(this.minG ?? 1)); }
}
Limitatore.LAT = 246;
Limitatore.fasi = [1, 2, 3].map((p) => { const f = p / 4, h = []; for (let k = 0; k < 12; k++) { const x = k - 5 - f, s = abs(x) < 1e-9 ? 1 : sin(Math.PI * x) / (Math.PI * x); h.push(s * (0.5 + 0.5 * cos(Math.PI * x / 7))); } const t = h.reduce((a, b) => a + b, 0); return Float32Array.from(h, (v) => v / t); });

// ---------------------------------------------------------------- voce
function finestre(x, win) { const n = ceil(x.length / win), out = new Float32Array(n); for (let w = 0, i = 0; w < n; w++) { const e = min(x.length, i + win); let s = 0; for (let k = i; k < e; k++) s += x[k] * x[k]; out[w] = sqrt(s / (e - i)); i = e; } return out; }
const massimo = (a) => { let m = 0; for (const v of a) if (v > m) m = v; return m; };
function ritaglia(x) { // toglie il silenzio ai bordi, lasciando 30 ms
  if (x.length <= 960) return [x, 0];
  const lv = finestre(x, 240), gate = max(massimo(lv) * dbToGain(-45), 0.0004); let a = -1, b = -1;
  for (let i = 0; i < lv.length; i++) if (lv[i] > gate) { if (a < 0) a = i; b = i; }
  if (a < 0) return [new Float32Array(0), 0];
  const s = max(0, a * 240 - 1440), e = min(x.length, (b + 1) * 240 + 1440); return [x.slice(s, e), s];
}
function rmsVoce(x) { const lv = finestre(x, 960), top = massimo(lv); if (top <= 0.00001) return -100; let e = 0, n = 0; for (const v of lv) if (v > top * 0.0178) { e += v * v; n++; } return 10 * Math.log10(max(e / max(1, n), 1e-10)); }
function pareggia(x, db) { const ora = rmsVoce(x); if (ora <= -90) return; const g = dbToGain(min(40, db - ora)); for (let i = 0; i < x.length; i++) x[i] *= g; }
function pulisci(x, db = -20) {
  if (!x.length) return x; const y = x.slice(); pareggia(y, db);
  const hp = Biquad.highPass(80), hs = Biquad.highShelf(3500, 2), att = 1 - exp(-1 / (0.005 * SR)), rel = 1 - exp(-1 / (0.080 * SR)); let env = 0;
  for (let i = 0; i < y.length; i++) { const v = hp.process(y[i]), a = v * v; env += (a - env) * (a > env ? att : rel); const over = 10 * Math.log10(max(env, 1e-10)) + 18; y[i] = hs.process(over > 0 ? v * dbToGain(-over * (1 - 1 / 3)) : v); }
  pareggia(y, db); const f = min(480, trunc(y.length / 2)); for (let i = 0; i < f; i++) { const g = i / f; y[i] *= g; y[y.length - 1 - i] *= g; } return y;
}
/** Mono da qualunque frequenza a 48 kHz: sinc con finestra di Kaiser. */
function ricampiona(x, rate) {
  if (rate === SR || !x.length) return x instanceof Float32Array ? x : Float32Array.from(x);
  const mcd = (a, b) => (b ? mcd(b, a % b) : a), d = mcd(SR, rate), L = SR / d, M = rate / d, H = 24, cut = min(1, L / M) * 0.97, out = new Float32Array(floor(x.length * L / M));
  const i0 = (v) => { let s = 1, t = 1; for (let k = 1; k < 30; k++) { t *= (v / (2 * k)) ** 2; s += t; } return s; }, B = 9, fasi = new Map();
  const nucleo = (f) => { let h = fasi.get(f); if (h) return h; h = new Float32Array(2 * H); let sum = 0; for (let k = 0; k < 2 * H; k++) { const t = k - H + 1 - f / L, s = abs(t) < 1e-9 ? 1 : sin(Math.PI * t * cut) / (Math.PI * t * cut); h[k] = s * i0(B * sqrt(max(0, 1 - (t / H) ** 2))); sum += h[k]; } for (let k = 0; k < 2 * H; k++) h[k] /= sum; fasi.set(f, h); return h; };
  for (let n = 0; n < out.length; n++) { const p = n * M, i = floor(p / L), h = nucleo(p % L); let s = 0; for (let k = 0; k < 2 * H; k++) { const j = i + k - H + 1; if (j >= 0 && j < x.length) s += x[j] * h[k]; } out[n] = s; }
  return out;
}

// ---------------------------------------------------------------- tempi delle parole (WordTiming.estimate)
function peso(w) { let g = 0, c = 0, v = false; for (const ch of w.toLowerCase()) { if ('aeiouàèéìíòóùúy'.includes(ch)) { g += v ? 0.25 : 1; v = true; } else { v = false; if (/\p{L}/u.test(ch)) c++; } } return 0.35 + g + 0.28 * c; }
function tempiParole(pezzo, x) { // pezzo: { testo, parole: [[indice, posizione], ...] }
  const n = pezzo.parole.length; if (!n) return [];
  const pesi = [], pause = [];
  for (let i = 0; i < n; i++) { const s = pezzo.testo.slice(pezzo.parole[i][1], i + 1 < n ? pezzo.parole[i + 1][1] : undefined).trim(); pesi.push(max(0.5, s.split(' ').filter(Boolean).reduce((a, w) => a + peso(w), 0))); pause.push(',.;:!?…'.includes(s.at(-1) || ' ')); }
  const lv = finestre(x, 480), gate = massimo(lv) * 0.02, on = Array.from(lv, (v) => v > gate);
  if (!on.includes(true)) return pesi.map((_, i) => i * 0.01);
  const buchi = []; let s0 = -1; on.forEach((o, i) => { if (!o) { if (s0 < 0) s0 = i; } else { if (s0 > 0 && i - s0 >= 9) buchi.push([s0, i]); s0 = -1; } });
  const stendi = (da, a) => { const act = []; for (let k = da[1]; k < max(da[1] + 1, min(a[1], on.length)); k++) if (k < on.length && on[k]) act.push(k); let sum = 0, acc = 0; for (let w = da[0]; w < a[0]; w++) sum += pesi[w]; const o = []; for (let w = da[0]; w < a[0]; w++) { const k = act.length ? min(act.length - 1, trunc(acc / sum * act.length)) : 0; acc += pesi[w]; o.push((act.length ? act[k] : da[1]) / 100); } return o; };
  const primo = stendi([0, 0], [n, on.length]), ancore = []; let usati = 0;
  for (let i = 1; i < n; i++) { if (!pause[i - 1]) continue; let best = -1, bd = 0.7; for (let g = usati; g < buchi.length; g++) { const d = abs(buchi[g][1] / 100 - primo[i]); if (d < bd) { bd = d; best = g; } } if (best >= 0) { ancore.push([i, buchi[best][0], buchi[best][1]]); usati = best + 1; } }
  const out = []; let da = [0, 0]; for (const [w, fine, inizio] of ancore) { out.push(...stendi(da, [w, fine])); da = [w, inizio]; } out.push(...stendi(da, [n, on.length])); return out;
}

// ---------------------------------------------------------------- strumenti
const hz = (m) => 440 * pow(2, (m - 69) / 12);
class SVF {
  constructor() { this.i1 = 0; this.i2 = 0; this.low = 0; this.band = 0; this.high = 0; }
  process(x, cut, q) { const g = Math.tan(Math.PI * min(cut, 20000) / SR), k = 1 / q, a1 = 1 / (1 + g * (g + k)), a2 = g * a1, a3 = g * a2, v3 = x - this.i2, v1 = a1 * this.i1 + a2 * v3, v2 = this.i2 + a2 * this.i1 + a3 * v3; this.i1 = 2 * v1 - this.i1; this.i2 = 2 * v2 - this.i2; this.low = v2; this.band = v1; this.high = x - k * v1 - v2; }
}
class Sega {
  constructor(f, ph) { this.dt = f / SR; this.ph = ph; }
  next() { const { dt } = this; let { ph } = this, v = 2 * ph - 1; if (ph < dt) { const t = ph / dt; v -= t + t - t * t - 1; } else if (ph > 1 - dt) { const t = (ph - 1) / dt; v -= t * t + t + t + 1; } ph += dt; if (ph >= 1) ph -= 1; this.ph = ph; return v; }
}
const ROTTA = { kick: [1, 0], softKick: [1, 0], taiko: [1, .3], snare: [1, .12], rim: [1, .12], tick: [1, .12], clap: [1, .16], gated: [1, .16], hat: [1, .03], openHat: [1, .03], shaker: [1, .03], crash: [1, .2], subBass: [0, 0], sawBass: [0, 0], roundBass: [0, 0],
  superPad: [0, .18], warmPad: [0, .18], strings: [0, .35], airPad: [0, .35], pluck: [0, .35], arp: [0, .35], lead: [0, .35], kalimba: [0, .35], bell: [0, .35], piano: [0, .25], epiano: [0, .25], spiccato: [0, .22] };
const LIV = { kick: .62, softKick: .62, taiko: .6, subBass: .3, sawBass: .62, roundBass: .45, superPad: 1.5, strings: 1.7, warmPad: 1.7, airPad: 1.7, arp: 2.2, pluck: 2.2, spiccato: 2, lead: 1.6, piano: 1.5, epiano: 1.2, kalimba: 1.5, bell: 1.6, hat: .8, openHat: .8, shaker: 1.3, crash: 1.2, snare: 1.1, gated: 1.1, clap: 1.1, rim: 1.2, tick: 1.2 };

function suona(v, midi, dur, seed) {
  const rnd = new Caso(seed, midi * 131 + 977), f = hz(midi);
  const mono = (sec, corpo) => { const n = trunc(sec * SR), l = new Float32Array(n), coda = min(n, 240); for (let i = 0; i < n; i++) l[i] = corpo(i, i / SR) * (i >= n - coda ? (n - i) / coda : 1); return { l, r: l }; };
  switch (v) {
    case 'kick': case 'softKick': { const s = v === 'softKick'; let ph = 0, lp = 0; return mono(s ? .32 : .4, (_, t) => { ph += (s ? 46 + 62 * exp(-t * 34) : 47 + 150 * exp(-t * 38)) / SR; lp += (rnd.bipolar() - lp) * .35; const click = lp * exp(-t * 350) * (s ? .12 : .45); return tanh((sin(TAU * ph) * exp(-t * (s ? 10 : 7.5)) + click) * (s ? 1 : 1.5)) * min(1, t * 1500); }); }
    case 'taiko': { let ph = 0; const flt = new SVF(), f0 = hz(midi + 6); return mono(1.1, (_, t) => { ph += f0 * (1 + .7 * exp(-t * 28)) / SR; flt.process(rnd.bipolar(), 260 + 1400 * exp(-t * 40), .8); return tanh((sin(TAU * ph) * exp(-t * 4.6) + .35 * sin(TAU * ph * 1.59) * exp(-t * 9) + flt.low * exp(-t * 16) * 1.1) * 1.2) * min(1, t * 1200); }); }
    case 'snare': case 'gated': { const g = v === 'gated', flt = new SVF(); return mono(g ? .24 : .22, (_, t) => { flt.process(rnd.bipolar(), g ? 3200 : 4200, .6); const e = g ? (t < .17 ? .75 * exp(-t * 2) : .75 * exp(-(t - .17) * 90)) : exp(-t * 19), tono = sin(TAU * (185 * t + 1.6 * (1 - exp(-t * 60)))) * exp(-t * 22); return tanh((flt.band * .9 + flt.high * .22) * e * 1.3 + tono * .7) * min(1, t * 2500); }); }
    case 'clap': { const flt = new SVF(); return mono(.25, (_, t) => { flt.process(rnd.bipolar(), 1500, 1.4); let e = 0; for (const o of [0, .011, .023]) if (t >= o) e = max(e, exp(-(t - o) * 190)); if (t >= .032) e = max(e, .75 * exp(-(t - .032) * 24)); return flt.band * e * 1.5; }); }
    case 'rim': case 'tick': { const R = v === 'rim', a = R ? 1720 : 2350; return mono(R ? .09 : .05, (_, t) => (sin(TAU * a * t) * .6 + sin(TAU * a * .47 * t) * (R ? .7 : .15) + rnd.bipolar() * .25 * exp(-t * 400)) * exp(-t * (R ? 65 : 130)) * min(1, t * 4000)); }
    case 'hat': case 'openHat': case 'shaker': case 'crash': {
      const hp = Biquad.highPass(v === 'crash' ? 3200 : v === 'shaker' ? 4800 : 7000), hp2 = Biquad.highPass(v === 'crash' ? 3200 : v === 'shaker' ? 4800 : 7000);
      const dec = { hat: 55, openHat: 13, shaker: 34, crash: 2.6 }[v], len = { hat: .09, openHat: .3, shaker: .13, crash: 1.8 }[v], part = [3140, 4210, 5330, 6120, 7570, 8830];
      const b = mono(len, (_, t) => { let m = 0; if (v !== 'shaker') for (const p of part) m += sin(TAU * p * t) > 0 ? .16 : -.16; const att = v === 'shaker' ? min(1, t * 70) : min(1, t * 3000); return hp2.process(hp.process(rnd.bipolar() * .8 + m)) * exp(-t * dec) * att; });
      if (v === 'crash') { b.r = new Float32Array(b.l.length); b.r.set(b.l.subarray(0, b.l.length - 480), 480); } return b; }
    case 'subBass': case 'roundBass': { const R = v === 'roundBass'; return mono(dur + .08, (_, t) => { const e = min(1, t * 90) * (t < dur ? 1 : max(0, 1 - (t - dur) / .08)) * (R ? .35 + .65 * exp(-t * 3) : 1), w = TAU * f * t; return tanh(sin(w) * 1.3 + sin(w * 2) * (R ? .28 : .18) + sin(w * 3) * (R ? .12 * exp(-t * 9) : .05)) * .8 * e; }); }
    case 'sawBass': { const o1 = new Sega(f, .1), o2 = new Sega(f * 1.006, .6), flt = new SVF(); return mono(dur + .05, (_, t) => { flt.process((o1.next() + o2.next()) * .5, 180 + 1500 * exp(-t * 14), 1.3); return tanh((flt.low * 1.2 + sin(TAU * f * t) * .6) * 1.2) * .8 * min(1, t * 400) * (t < dur ? 1 : max(0, 1 - (t - dur) / .05)); }); }
    case 'superPad': case 'strings': case 'warmPad': case 'airPad': {
      const [det, cut, att, rel] = { superPad: [.011, 3200, .02, .12], strings: [.007, 2600, .16, .35], airPad: [.007, 1700, .35, .6], warmPad: [.006, 1500, .06, .25] }[v], n = trunc((dur + rel) * SR), b = { l: new Float32Array(n), r: new Float32Array(n) };
      for (let ch = 0; ch < 2; ch++) {
        const o = [0, 1, 2].map((k) => new Sega(f * (1 + det * (k - 1) + (ch === 0 ? det : -det) * .5), rnd.unit())), flt = new SVF(), aria = new SVF(), lfo = rnd.unit() * TAU, rum = rnd.copia(), y0 = ch ? b.r : b.l;
        for (let i = 0; i < n; i++) { const t = i / SR; flt.process((o[0].next() + o[1].next() + o[2].next()) / 3, cut * (1 + .3 * sin(TAU * .17 * t + lfo)), .75); let y = flt.low; if (v === 'airPad') { aria.process(rum.bipolar(), f * 4, 9); y += aria.band * .05; } const e = min(1, t / att) * (t < dur ? 1 : max(0, 1 - (t - dur) / rel)); y0[i] = y * e * e; }
      } return b; }
    case 'pluck': case 'arp': case 'spiccato': { const sp = v === 'spiccato', pl = v === 'pluck', o1 = new Sega(f, rnd.unit()), o2 = new Sega(f * 1.0055, rnd.unit()), o3 = new Sega(f * .995, rnd.unit()), flt = new SVF();
      return mono(pl ? .6 : sp ? .3 : .26, (_, t) => { flt.process((o1.next() + o2.next() + o3.next()) / 3, (sp ? 700 : 500) + (pl ? 5200 : sp ? 1400 : 3000) * exp(-t * (pl ? 11 : 20)), sp ? .8 : 1.6); return flt.low * min(1, t * (sp ? 120 : 600)) * exp(-t * (pl ? 6 : sp ? 13 : 15)); }); }
    case 'lead': { const o1 = new Sega(f, 0), o2 = new Sega(f * 1.007, .3), flt = new SVF(); return mono(dur + .15, (_, t) => { flt.process((o1.next() + o2.next()) * .5, 1300 + 1600 * min(1, t * 6), 1.1); return flt.low * min(1, t * 60) * (t < dur ? 1 : max(0, 1 - (t - dur) / .15)) * (1 + .12 * sin(TAU * 5.2 * t) * min(1, t * 2)); }); }
    case 'piano': { const n = min(9, max(2, trunc(9000 / f))), A = [], P = []; for (let h = 1; h <= n; h++) { A.push(1 / pow(h, 1.75)); P.push(f * h * sqrt(1 + .00035 * h * h)); } const base = 1.1 + f / 420; let lp = 0;
      return mono(min(3.2, dur + .9), (_, t) => { let s = 0; for (let k = 0; k < n; k++) s += A[k] * sin(TAU * P[k] * t) * exp(-t * base * (1 + .55 * k)); lp += (rnd.bipolar() - lp) * .12; return (s * .62 + lp * exp(-t * 90) * .35) * min(1, t * 420) * (t < dur + .3 ? 1 : exp(-(t - dur - .3) * 7)); }); }
    case 'epiano': return mono(min(2.6, dur + .5), (_, t) => { const m = sin(TAU * f * t) * (.25 + .95 * exp(-t * 5)), tine = sin(TAU * f * 14 * t) * exp(-t * 24) * (f < 700 ? .1 : .03); return (sin(TAU * f * t + m) + tine) * .6 * exp(-t * 1.5) * min(1, t * 500) * (t < dur ? 1 : exp(-(t - dur) * 9)) * (1 + .1 * sin(TAU * 4.6 * t)); });
    case 'kalimba': return mono(min(1.5, dur + .5), (_, t) => { const w = TAU * f * t; return (sin(w) * exp(-t * 4.5) + .22 * sin(w * 3.93) * exp(-t * 16) + .08 * sin(w * 9.1) * exp(-t * 45)) * .75 * min(1, t * 900); });
    case 'bell': return mono(2.2, (_, t) => sin(TAU * f * t + 1.1 * exp(-t * 3.2) * sin(TAU * f * 3.51 * t)) * exp(-t * 2.4) * .6 * min(1, t * 700));
  }
  throw new Error('strumento ' + v);
}

class Riverbero {
  constructor(decay, damp) { this.L = Riverbero.len.map((n) => new Float32Array(n)); this.i = new Int32Array(8); this.lp = new Float32Array(8); this.decay = decay; this.damp = damp; this.a = 0; this.b = 0; }
  process(l, r) {
    const { L, i, lp, decay, damp } = this; let sum = 0, a = 0, b = 0;
    for (let k = 0; k < 8; k++) { const v = L[k][i[k]]; lp[k] = v + (lp[k] - v) * damp; sum += lp[k]; if (k % 2 === 0) a += k % 4 === 0 ? v : -v; else b += k % 4 === 1 ? v : -v; }
    sum *= .25; for (let k = 0; k < 8; k++) { L[k][i[k]] = (k % 2 === 0 ? l : r) * .5 + (lp[k] - sum) * decay; if (++i[k] === L[k].length) i[k] = 0; }
    this.a = a * .7; this.b = b * .7;
  }
}
Riverbero.len = [1687, 1933, 2153, 2383, 2689, 2971, 3271, 3607];

// ---------------------------------------------------------------- piano musicale
const GENERI = ['neon', 'cinematic', 'documentary', 'pastel', 'synthwave', 'nature', 'blueprint', 'luxury'];
function genere(look, mood, seed) {
  if (look && GENERI.includes(String(look).toLowerCase())) return String(look).toLowerCase();
  const c = { energetic: ['neon', 'synthwave', 'blueprint'], tense: ['cinematic', 'blueprint', 'neon'], calm: ['nature', 'documentary', 'pastel'], epic: ['cinematic', 'synthwave'], warm: ['pastel', 'luxury', 'documentary'], mysterious: ['blueprint', 'cinematic', 'nature'] }[mood];
  return c[new Caso(seed, 11).int(c.length)];
}
const TEMPI = [26, 24, 20, 18, 16, 15, 14];
const SCALE = { M: [0, 2, 4, 5, 7, 9, 11], lyd: [0, 2, 4, 6, 7, 9, 11], mix: [0, 2, 4, 5, 7, 9, 10], dor: [0, 2, 3, 5, 7, 9, 10], phr: [0, 1, 3, 5, 7, 8, 10], m: [0, 2, 3, 5, 7, 8, 10] };
const GIRI = { M: [[0, 4, 5, 3], [0, 5, 3, 4], [3, 4, 5, 0], [0, 2, 3, 4], [5, 3, 0, 4]], lyd: [[0, 1, 0, 4], [0, 4, 1, 5], [0, 1, 5, 4]], mix: [[0, 6, 3, 0], [0, 3, 6, 3], [0, 4, 3, 6]], dor: [[0, 3, 0, 6], [0, 6, 3, 0], [0, 2, 3, 6]], phr: [[0, 1, 0, 6], [0, 1, 5, 1], [0, 5, 1, 0]], m: [[0, 5, 2, 6], [0, 3, 5, 4], [0, 6, 5, 6], [5, 6, 0, 2], [0, 2, 6, 3]] };
class Piano {
  static crea(look, mood, seed, evita) { let p = Piano.bozza(look, mood, seed), k = 1; while (p.firma === evita && k < 6) { p = Piano.bozza(look, mood, seed + k * 7919); k++; } return p; }
  static bozza(look, mood, seed) {
    const p = new Piano(), kit = genere(look, mood, seed); let t = { neon: 5, cinematic: 1, nature: 1, luxury: 1, documentary: 2, pastel: 2, synthwave: 4, blueprint: 3 }[kit];
    if (mood === 'energetic') t++; if (mood === 'calm' || mood === 'warm') t--; t = min(6, max(0, t));
    const r = new Caso(seed, 23), modi = { energetic: kit === 'neon' || kit === 'synthwave' ? ['m', 'dor', 'M'] : ['M', 'mix', 'dor'], tense: ['m', 'phr'], calm: ['M', 'lyd'], epic: ['m', 'm', 'dor'], warm: ['M', 'M', 'mix'], mysterious: ['dor', 'm', 'phr'] }[mood];
    const modo = modi[r.int(modi.length)], giri = GIRI[modo];
    Object.assign(p, { kit, mood, seed, fpb: TEMPI[t], root: r.int(12), scale: SCALE[modo], modo }); p.giro = giri[r.int(giri.length)]; p.ritmo = r.int(3); p.total = 0; p.bars = []; p.accents = []; return p;
  }
  get bpm() { return 1800 / this.fpb; } get beat() { return this.fpb / 30; } get beatSamples() { return this.fpb * SPF; }
  get firma() { return `${this.kit}:${Math.round(this.bpm)}:${this.root}${this.modo}:${this.giro.join('-')}:${this.ritmo}`; }
  get battiti() { const n = max(0, floor(this.total / this.beat)), o = []; for (let i = 0; i <= n; i++) if (i * this.beat < this.total) o.push(i * this.beat); return o; }
  fotogrammi(start, need) { const end = start + need; for (const g of this.fpb % 2 === 0 ? [this.fpb, this.fpb / 2] : [this.fpb]) { const snap = trunc((end + g - 1) / g) * g; if ((snap - end) / 30 <= .45) return snap - start; } return need; }
  arrangia(inizi, capitoli, total) {
    this.total = total; const bar = this.beat * 4, n = max(1, ceil(total / bar)), bars = new Array(n).fill('groove'), at = (t) => min(n - 1, Math.round(t / bar)); this.accents = [];
    if (capitoli.some((c) => c != null)) {
      const st = new Set([0]); for (let i = 1; i < inizi.length && i < capitoli.length; i++) if (capitoli[i] !== capitoli[i - 1]) st.add(at(inizi[i]));
      this.accents = [...st].sort((a, b) => a - b); const span = max(4, Math.round(20 / bar)), ciclo = ['groove', 'full', 'light', 'full'];
      this.accents.forEach((s, c) => { const e = c + 1 < this.accents.length ? this.accents[c + 1] : n; for (let b = s; b < max(s, e); b++) { bars[b] = ciclo[trunc((b - s) / span) % 4]; if ((b - s) % span === span - 1 || b === e - 1) bars[b] = 'breakdown'; } });
    } else {
      const half = at(total * .45); for (let b = 0; b < n; b++) bars[b] = b >= half ? 'full' : 'groove';
      if (inizi.length > 1) for (let b = 0; b < min(n, at(inizi[1])); b++) bars[b] = 'light';
      if (inizi.length >= 5) { const a = at(inizi[inizi.length - 2]), z = at(inizi.at(-1)); for (let b = a; b < z; b++) bars[b] = 'breakdown'; if (z < n) this.accents = [z]; }
    }
    bars[0] = 'hook'; bars[n - 1] = n > 1 ? 'final' : 'hook'; this.bars = bars;
  }
  grado(bar) { if (bar >= this.bars.length - 1 && this.bars.length > 1) return 0; let c = 0; this.accents.forEach((a, i) => { if (a <= bar) c = i; }); return this.giro[(bar + (c % 2) * 2) % this.giro.length]; }
  nota(step, base) { const o = floor(step / 7); return base + this.root + this.scale[step - o * 7] + 12 * o; }
}

// batteria: cassa / rullante / piatti a sedicesimi (X forte, x piano)
const RITMI = {
  neon: [['X...X...X...X...', '....X.......X...', 'x.X.x.X.x.X.x.Xx'], ['X.....X...X.....', '....X.......X..x', 'X.x.X.x.X.xxX.x.'], ['X..X..X...X..X..', '....X.......X...', 'x.x.xxx.x.x.xxxx']],
  synthwave: [['X...X...X...X...', '....X.......X...', 'x.x.x.x.x.x.x.x.'], ['X.......X.X.....', '....X.......X...', 'X.x.X.x.X.x.X.x.'], ['X.....X.X.......', '....X.......X...', 'xxX.xxX.xxX.xxX.']],
  pastel: [['X......xX.x.....', '....X.......X...', 'x.x.x.x.x.x.x.x.'], ['X.x.......X.....', '....X.......X..x', 'x.xxx.x.x.xxx.x.'], ['X.....x..xX.....', '....X.......X...', '..x...x...x...x.']],
  luxury: [['X......X..X.....', '........X.......', 'x.xxx.x.x.xxx.xx'], ['X.........X..x..', '........X......x', 'x.x.x.xxx.x.x.x.'], ['X..x......X.....', '........X.......', 'xxx.x.xxx.x.xxx.']],
  blueprint: [['X.......X.......', '...x..x...x.x...', 'x.x.x.x.x.x.x.x.'], ['X.....X.........', '..x..x..x..x..x.', 'x...x...x...x.xx'], ['X...X...X...X...', '...x..x.....x..x', '..x...x...x...x.']],
  documentary: [['X.......X.......', '', 'x.x.x.x.x.x.x.x.'], ['X.....X.........', '....x.......x...', '..x...x...x...x.'], ['X.........X.....', '............x...', 'x.xxx.xxx.xxx.xx']],
  cinematic: [['X.......x.x.....', '............X...', ''], ['X..x..x.X.......', '............X.x.', ''], ['X.....x.X.....xx', '........X.......', '']],
  nature: [['', '', '..x...x...x...x.'], ['', '', 'x..x..x.x..x..x.'], ['', '', '']],
};
const BATTERIA = { neon: ['kick', null, 'hat'], synthwave: ['kick', 'gated', 'hat'], pastel: ['softKick', 'rim', 'hat'], luxury: ['softKick', 'clap', 'shaker'], blueprint: ['softKick', 'tick', 'tick'], documentary: ['softKick', 'rim', 'shaker'], cinematic: ['taiko', 'taiko', 'shaker'], nature: ['softKick', 'rim', 'shaker'] };

function motivo(r, rado) {
  const rr = rado ? [[0, 8], [0, 6, 12], [4, 12], [0, 10]] : [[0, 3, 6, 10], [0, 4, 6, 12], [2, 4, 8, 11, 14], [0, 6, 8, 14]];
  const frase = (rh) => { let s = [0, 2, 4][r.int(3)]; return rh.map((at, k) => { if (at % 8 === 0 || k === 0) { let m = 0, d = 99; for (const c of [0, 2, 4, 7]) if (abs(c - s) < d) { d = abs(c - s); m = c; } s = m; } else s = max(-1, min(9, s + [-2, -1, 1, 1, 2][r.int(5)])); return { at, len: max(2, (k + 1 < rh.length ? rh[k + 1] : 16) - at), step: s }; }); };
  const ra = rr[r.int(4)], rb = rr[r.int(4)], a = frase(ra), b = frase(rb), c = a.map((x) => ({ ...x })); c.at(-1).step++;
  return [a, b, c, [{ at: 0, len: 6, step: 4 }, { at: 6, len: 10, step: 2 }]];
}

/** Bus stereo che cresce da solo: si legge e si scarta dall'inizio. */
class Bus {
  constructor() { this.l = new Float32Array(1 << 19); this.r = new Float32Array(1 << 19); this.n = 0; }
  fino(n) { if (n > this.l.length) for (const k of ['l', 'r']) { const x = new Float32Array(max(n, this.l.length * 2)); x.set(this[k]); this['_' + k] = x; } if (this._l) { this.l = this._l; this.r = this._r; this._l = this._r = null; } if (n > this.n) this.n = n; }
  somma(s, off, gl, gr) { this.fino(off + s.l.length); const { l, r } = this, a = s.l, b = s.r, n = a.length; for (let i = 0; i < n; i++) { l[off + i] += a[i] * gl; r[off + i] += b[i] * gr; } }
  scarta(k) { for (const x of [this.l, this.r]) { x.copyWithin(0, k, this.n); x.fill(0, max(0, this.n - k), this.n); } this.n = max(0, this.n - k); }
}

class Musica {
  constructor(p) {
    this.p = p; this.note = []; this.kicks = []; this.nn = 0; this.pos = 0; this.dr = new Bus(); this.to = new Bus(); this.we = new Bus(); this.cache = new Map(); this.cs = 0;
    const largo = ['cinematic', 'nature', 'luxury'].includes(p.kit); this.rev = new Riverbero(largo ? .86 : .74, largo ? .35 : .45);
    const d = max(1, trunc(p.beatSamples * 3 / 4)); this.eL = new Float32Array(d); this.eR = new Float32Array(d); this.ep = 0; this.pump = 0; this.ki = 0;
    this.pd = { neon: .65, synthwave: .5, luxury: .3, pastel: .3, blueprint: .3 }[p.kit] ?? .12; this.echo = p.kit === 'documentary' || p.kit === 'cinematic' ? .12 : .3;
    this.cL = Biquad.highPass(45); this.cR = Biquad.highPass(45); this.aL = Biquad.highShelf(2500, 5); this.aR = Biquad.highShelf(2500, 5);
    this.componi(); this.note.sort((a, b) => a.at - b.at); this.kicks.sort((a, b) => a.t - b.t);
  }
  battito() { const n = Math.round(this.p.total * 60), out = new Float32Array(n), src = this.kicks.length ? this.kicks : this.p.battiti.map((t) => ({ t, g: .35 })); for (const k of src) { const a = max(0, ceil(k.t * 60)); for (let i = a; i < min(n, a + 40); i++) out[i] = max(out[i], k.g * exp(-(i / 60 - k.t) * 8)); } return out; }
  next(n, L, R) {
    while (this.nn < this.note.length && this.note[this.nn].at < this.pos + n) this.metti(this.note[this.nn++]);
    const { dr, to, we, eL, eR, echo, rev, kicks, pd, cL, cR, aL, aR } = this; dr.fino(n); to.fino(n); we.fino(n); const rel = exp(-1 / (.11 * SR)), D = eL.length;
    for (let i = 0; i < n; i++) {
      const ora = this.pos + i; while (this.ki < kicks.length && trunc(kicks[this.ki].t * SR) <= ora) { this.pump = max(this.pump, kicks[this.ki].g); this.ki++; }
      this.pump *= rel; const duck = 1 - pd * min(1, this.pump), a = eL[this.ep], b = eR[this.ep]; eL[this.ep] = we.l[i] + b * .42; eR[this.ep] = we.r[i] * .3 + a * .42; if (++this.ep === D) this.ep = 0;
      rev.process(we.l[i] + a * echo, we.r[i] + b * echo);
      L[i] = aL.process(cL.process(dr.l[i] + (to.l[i] + a * echo + rev.a) * duck)) * .5; R[i] = aR.process(cR.process(dr.r[i] + (to.r[i] + b * echo + rev.b) * duck)) * .5;
    }
    dr.scarta(n); to.scarta(n); we.scarta(n); this.pos += n;
  }
  metti(x) {
    const k = `${x.v}|${x.m}|${Math.round(x.d * 200)}`; let s = this.cache.get(k); if (!s) { s = suona(x.v, x.m, x.d, this.p.seed); if (this.cs > 6e6) { this.cache.clear(); this.cs = 0; } this.cache.set(k, s); this.cs += s.l.length; }
    const off = x.at - this.pos, g = x.g * LIV[x.v], gl = g * min(1, 1 - x.p), gr = g * min(1, 1 + x.p), [bat, manda] = ROTTA[x.v]; (bat ? this.dr : this.to).somma(s, off, gl, gr); if (manda) this.we.somma(s, off, gl * manda, gr * manda);
  }
  componi() {
    const p = this.p, r = new Caso(p.seed, 31), se = trunc(p.beatSamples / 4), barS = p.beatSamples * 4, bs = p.beat, barT = bs * 4, K = p.kit; if (!p.bars.length) return;
    const swing = K === 'pastel' ? .22 : K === 'luxury' ? .14 : 0, lofi = p.mood === 'calm' || p.mood === 'warm', [dk, ds, dh] = RITMI[K][p.ritmo], [kV, sV0, hV] = BATTERIA[K], sV = sV0 || (p.ritmo === 1 ? 'snare' : 'clap'), dl = lofi ? .7 : p.mood === 'epic' ? 1.1 : 1;
    const mot = motivo(r, K === 'cinematic' || K === 'nature' || p.mood === 'mysterious' || p.mood === 'calm'), arp = [[0, 1, 2, 3], [0, 2, 1, 3], [0, 2, 3, 1], [3, 2, 1, 0]][r.int(4)]; let centro = 60;
    const step = (b, s) => b * barS + s * se + (s % 2 === 1 ? trunc(se * swing) : 0), dentro = (at) => at / SR < p.total;
    const hit = (v, at, g, pan = 0, m = 0) => { if (dentro(at)) this.note.push({ at, v, m, d: .1, g, p: pan }); }, play = (v, at, m, d, g, pan = 0) => { if (dentro(at)) this.note.push({ at, v, m, d, g, p: pan }); };
    p.bars.forEach((parte, b) => {
      const deg = p.grado(b), ultima = b === p.bars.length - 1 && b > 0, passi = { luxury: [2, 4, 6, 8], pastel: [0, 2, 4, 6], nature: [0, 2, 4, 8], documentary: [0, 2, 4, 8], blueprint: [0, 4, 8] }[K] || [0, 2, 4];
      const ac = passi.map((s) => { let n = p.nota(deg + s, 48); while (n < centro - 6.5) n += 12; while (n > centro + 6.5) n -= 12; return n; }).sort((x, y) => x - y);
      centro = centro * .7 + .3 * min(64, max(56, ac.reduce((x, y) => x + y, 0) / ac.length)); let ba = p.nota(deg, 24); while (ba < 31) ba += 12; while (ba > 42) ba -= 12;
      const q = p.nota(deg + 4, 24) % 12, ba5 = ba + ((q - ba % 12) + 12) % 12, busy = parte === 'groove' || parte === 'full', start = b * barS;
      if (parte !== 'breakdown' && !ultima) {
        [...dk].forEach((c, i) => { if (c === '.' || (parte === 'light' && i % 8)) return; const g = (c === 'X' ? .95 : .55) * dl, at = step(b, i); hit(kV, at, g, 0, kV === 'taiko' ? 30 + (i % 3) * 3 : 0); if (kV !== 'taiko' && dentro(at)) this.kicks.push({ t: at / SR, g: min(1, g) }); if (kV === 'taiko') this.kicks.push({ t: at / SR, g: g * .8 }); });
        if (parte !== 'light' && parte !== 'hook') [...ds].forEach((c, i) => { if (c !== '.') hit(sV, step(b, i), (c === 'X' ? .6 : .28) * dl, sV === 'tick' ? (i % 4 < 2 ? -.5 : .5) : .05, sV === 'taiko' ? 38 : 80); });
        if (parte !== 'hook') {
          [...dh].forEach((c, i) => { if (c === '.' || (parte === 'light' && i % 4 !== 2)) return; hit(hV, step(b, i), (c === 'X' ? .3 : .17) * (.82 + .36 * r.unit()) * dl, i % 2 === 0 ? .25 : -.2, 96); });
          if (parte === 'full' && ['neon', 'synthwave', 'luxury'].includes(K)) for (const i of [2, 6, 10, 14]) hit('openHat', step(b, i), .1 * dl, .3);
          if (b + 1 < p.bars.length && (p.bars[b + 1] !== parte || p.accents.includes(b + 1)) && dk) { const f = K === 'cinematic' ? 'taiko' : ['pastel', 'documentary', 'blueprint'].includes(K) ? 'rim' : 'snare'; [12, 13, 14, 15].forEach((i, k) => { if (f !== 'rim' || k % 2 === 0) hit(f, step(b, i), (.18 + .1 * k) * dl, k * .15 - .2, 45 - 3 * k); }); }
        }
      }
      if (dk && (b === 0 || p.accents.includes(b))) hit('crash', start, K === 'pastel' || K === 'documentary' ? .12 : .26, .15);
      const len = ultima ? max(.5, p.total - start / SR) : barT, [pV, pG] = { neon: ['superPad', .115], synthwave: ['superPad', .12], cinematic: ['strings', .17], nature: ['airPad', .2], luxury: ['warmPad', .08], pastel: ['warmPad', .08], blueprint: ['warmPad', .11], documentary: ['warmPad', .11] }[K], pm = parte === 'breakdown' ? 1.25 : parte === 'light' ? .85 : 1;
      ac.forEach((m, k) => play(pV, start, m, len, pG * pm, k * .3 - .35)); if (K === 'cinematic' || p.mood === 'epic') play(pV, start, ba + 12, len, pG * .9);
      if (ultima) play(K === 'neon' || K === 'synthwave' ? 'sawBass' : 'subBass', start, ba, len, .42);
      else switch (K) {
        case 'neon': if (parte !== 'breakdown') for (const i of [[2, 6, 10, 14], [0, 3, 6, 10, 11], [0, 3, 6, 8, 11, 14]][p.ritmo]) play('sawBass', step(b, i), i === 14 ? ba + 12 : ba, bs * .42, .34); play('subBass', start, ba, barT, .2); break;
        case 'synthwave': if (parte === 'breakdown') play('subBass', start, ba, barT, .35); else for (let i = 0; i < 8; i++) play('sawBass', step(b, i * 2), i % 2 === 1 && p.ritmo !== 1 ? ba + 12 : ba, bs * .4, .36); break;
        case 'luxury': case 'pastel': play('roundBass', step(b, 0), ba, bs * 1.4, .5); if (busy) { play('roundBass', step(b, 7), ba5, bs * .4, .36); play('roundBass', step(b, 10), ba, bs * 1.1, .44); if (b % 2 === 1) play('roundBass', step(b, 14), ba + 12, bs * .4, .3); } break;
        case 'blueprint': for (const i of parte === 'breakdown' ? [0] : [0, 6, 12]) play('roundBass', step(b, i), i === 12 ? ba5 : ba, bs * .9, .42); break;
        case 'cinematic': play('subBass', start, ba, barT, .42); break;
        default: play('subBass', start, ba, barT * .98, .3);
      }
      const T = [...ac, ac[0] + 12];
      if (ultima) { const v = { neon: 'pluck', synthwave: 'pluck', blueprint: 'kalimba', nature: 'kalimba', pastel: 'epiano', luxury: 'epiano' }[K] || 'piano'; T.forEach((m, k) => play(v, start + trunc(k * se / 2), m + (v === 'kalimba' ? 12 : 0), max(1, len), .3, k * .25 - .35)); }
      else switch (K) {
        case 'neon': case 'synthwave': if (parte !== 'hook' || K === 'synthwave') for (let i = 0; i < 16; i++) { if (K !== 'synthwave' && (i * 3) % 8 >= 5) continue; let m = T[arp[i % 4] % T.length] + (parte === 'full' && i % 8 > 3 ? 24 : 12); if (m > 90) m -= 12; play('arp', step(b, i), m, bs * .24, parte === 'light' || parte === 'breakdown' ? .085 : .12, i % 2 === 0 ? -.45 : .45); } break;
        case 'cinematic': if (parte !== 'breakdown') for (let i = 0; i < 8; i++) play('spiccato', step(b, i * 2), i % 4 === 3 ? ac[1] : i % 4 === 2 ? ba + 24 : ac[0], bs * .3, (i % 4 === 0 ? .2 : .13) * (parte === 'light' ? .7 : 1), -.3); break;
        case 'documentary': for (let i = 0; i < 8; i++) if (parte !== 'breakdown' || i % 4 === 0) play('piano', step(b, i * 2), T[[0, 2, 1, 3, 2, 1, 3, 2][i] % T.length] + (i === 0 ? 0 : 12), bs * 1.6, i === 0 ? .26 : .15, (i % 3) * .2 - .2); break;
        case 'pastel': for (const i of b % 2 === 0 ? [0, 6, 11] : [2, 8]) if (parte !== 'hook' || i === 0) for (const m of ac) play('epiano', step(b, i) + trunc(r.unit() * 500), m, bs * 1.3, .13, .1); break;
        case 'luxury': for (const i of b % 2 === 0 ? [0, 7] : [3, 10]) ac.forEach((m, k) => play('epiano', step(b, i) + k * 260, m, bs * 2, .14, k * .15 - .2)); break;
        case 'nature': for (const i of [0, 3, 6, 8, 11, 14]) if (parte !== 'breakdown' || i % 8 === 0) play('kalimba', step(b, i), T[(i * arp[1] + trunc(i / 3)) % T.length] + 12, 1.2, .17, i % 4 < 2 ? -.4 : .4); break;
        case 'blueprint': for (let i = (3 - (b * 16) % 3) % 3; i < 16; i += 3) if (parte !== 'breakdown' || i % 2 === 0) play('kalimba', step(b, i), T[arp[trunc((b * 16 + i) / 3) % 4] % T.length] + 12, .7, .16, i % 2 === 0 ? -.35 : .35); break;
      }
      if (parte === 'full' || (parte === 'breakdown' && K !== 'neon') || (parte === 'hook' && K === 'cinematic')) {
        const [v, g] = { neon: ['pluck', .24], synthwave: ['lead', .11], cinematic: ['piano', .3], documentary: ['bell', .09], pastel: ['kalimba', .2], luxury: ['bell', .1], nature: ['piano', .2], blueprint: ['bell', .1] }[K];
        for (const n of mot[b % 4]) { let m = p.nota(deg + n.step, 60); while (m > 84) m -= 12; while (m < 67) m += 12; play(v, step(b, n.at), m, n.len * bs / 4, g * (n.at % 4 === 0 ? 1 : .8), .12); }
      }
    });
  }
}

// ---------------------------------------------------------------- effetti
const TIPI = ['impact', 'braam', 'riser', 'whoosh', 'swell', 'hit', 'tick', 'glitch', 'shimmer', 'pop', 'wind', 'blip', 'punch', 'guard'];
/** Istanti dei colpi di una scena d'azione: stessa formula di DuelScene.tempi (app) e di times (scena). */
const tempiColpi = (colpi, D) => { const p = colpi.map((b) => (['energia', 'picchiata'].includes(b.mossa) ? .95 : .6)), q = colpi.map((b) => (b.forte || b.esito === 'ko' ? 1.35 : .5)), S = p.reduce((a, x, i) => a + x + q[i], 0), k = min(1, D / S), aria = max(0, D - S) / (colpi.length + 1); let t = 0; return colpi.map((_, i) => { t += aria + p[i] * k; const r = t; t += q[i] * k; return r; }); };
const lotta = (d, inizio, D) => { const V = -20, T = tempiColpi(d.beats, D); return d.beats.flatMap((b, i) => { const t = inizio + T[i], o = [{ t, kind: b.mossa === 'energia' ? 'swell' : 'whoosh', gainDb: V - 12 }]; if (b.esito === 'parata') o.push({ t, kind: 'guard', gainDb: V - 9 }); else if (b.esito !== 'schiva') { o.push({ t, kind: 'punch', gainDb: V - (b.forte ? 6 : 8) }); if (b.forte || b.esito === 'ko') o.push({ t, kind: 'impact', gainDb: V - 8 }); } return o; }); };
function effetti(scene, kit, mood) {
  if (!scene.length) return []; const V = -20, quieto = mood === 'calm' || mood === 'warm', s0 = quieto ? -4 : 0, out = [{ t: 0, kind: kit === 'cinematic' || mood === 'epic' ? 'braam' : 'impact', gainDb: V - 7 + s0 }];
  const taglio = { neon: 'whoosh', cinematic: 'swell', pastel: 'pop', synthwave: 'glitch', nature: 'wind', blueprint: 'blip', luxury: 'shimmer' }[kit]; let ult = 0;
  for (let i = 1; i < scene.length; i++) {
    const s = scene[i]; let usato = false;
    if (s.duello) { if (s.duello.mode !== 'dialogo') { out.push({ t: s.inizio, kind: 'whoosh', gainDb: V - 13 + s0 }); ult = i; } continue; }
    if (s.stile === 'reveal' || s.apre) { if (!quieto && scene[i - 1].durata >= 1.4) out.push({ t: s.inizio, kind: 'riser', gainDb: V - 13 }, { t: s.inizio, kind: 'impact', gainDb: V - 10 }); else out.push({ t: s.inizio, kind: 'swell', gainDb: V - 14 + s0 }); usato = true; }
    else if (s.stile === 'flythrough' || s.stile === 'city') { out.push({ t: s.inizio, kind: kit === 'nature' ? 'wind' : 'whoosh', gainDb: V - 11 + s0 }); usato = true; }
    else if (i - ult >= 2 && taglio) { out.push({ t: ['pop', 'blip', 'glitch'].includes(taglio) ? s.inizio - .06 : s.inizio, kind: taglio, gainDb: V - 12 + s0 }); usato = true; }
    if (usato) ult = i;
    if (s.titolo && !(quieto && usato) && s.durata > 1.3) { const k = ['documentary', 'blueprint', 'luxury'].includes(kit) ? 'tick' : 'hit'; out.push({ t: s.inizio + .3, kind: k, gainDb: V - (k === 'tick' ? 17 : 14) + s0 }); }
  }
  for (const s of scene) if (s.duello) out.push(...lotta(s.duello, s.inizio, s.durata));
  return out.sort((a, b) => a.t - b.t);
}
class Suoni {
  constructor(root, minore, seed) { this.root = root; this.minore = minore; this.seed = seed; this.c = {}; }
  prendi(k) { if (this.c[k]) return this.c[k]; const s = this.fai(k), n = s.l.length, coda = min(n, 480); for (let i = 0; i < coda; i++) { const g = i / coda; s.l[n - 1 - i] *= g; s.r[n - 1 - i] *= g; } const top = max(massimo(finestre(s.l, 2400)), massimo(finestre(s.r, 2400))); if (top > 0) for (let i = 0; i < n; i++) { s.l[i] /= top; s.r[i] /= top; } return this.c[k] = s; }
  fai(k) {
    const rnd = new Caso(this.seed, 500 + TIPI.indexOf(k)), f0 = hz(24 + this.root), o = [0, 0], terza = this.minore ? 1.1892 : 1.2599;
    const st = (sec, anc, corpo) => { const n = trunc(sec * SR), l = new Float32Array(n), r = new Float32Array(n); for (let i = 0; i < n; i++) { corpo(i, i / SR); l[i] = o[0]; r[i] = o[1]; } return { l, r, ancora: trunc(anc * SR) }; }, due = (a, b = a) => { o[0] = a; o[1] = b; }, fl = new SVF(), fr = new SVF();
    let ph = 0;
    switch (k) {
      case 'impact': return st(1.5, 0, (_, t) => { ph += (36 + 85 * exp(-t * 14)) / SR; const b = tanh(sin(TAU * ph) * exp(-t * 3.6) * 1.8), c = 300 + 5000 * exp(-t * 18), e = exp(-t * 9) * .8 + exp(-t * 2.5) * .12; fl.process(rnd.bipolar(), c, .7); fr.process(rnd.bipolar(), c, .7); const a = min(1, t * 1500); due((b + fl.low * e) * a, (b + fr.low * e) * a); });
      case 'braam': { const fs = [f0 * 2, f0 * 2.012, f0 * 3, f0 * 4.015, f0], A = fs.map((f) => new Sega(f, rnd.unit())), B = fs.map((f) => new Sega(f * 1.004, rnd.unit())); return st(2.2, 0, (_, t) => { let a = 0, b = 0; for (let i = 0; i < 5; i++) { a += A[i].next(); b += B[i].next(); } const c = 140 + 1500 * exp(-t * 2.6), e = min(1, t * 200) * exp(-t * 1.7); fl.process(a / 5, c, .9); fr.process(b / 5, c, .9); const sub = sin(TAU * (38 * t + 3 * (1 - exp(-t * 12)))) * exp(-t * 3) * .7; due(tanh((fl.low * 2.4 + sub) * 1.2) * e, tanh((fr.low * 2.4 + sub) * 1.2) * e); }); }
      case 'riser': { const d = 1.4, N = trunc(d * SR); return st(d, d, (i, t) => { const x = t / d; ph += f0 * 8 * pow(2, x * x) / SR; const c = 300 * pow(2, x * 4.6); fl.process(rnd.bipolar(), c, 1.3); fr.process(rnd.bipolar(), c, 1.3); const tr = .7 + .3 * sin(TAU * (4 * t + 6 * t * t / d)), e = pow(x, 2.2) * (i > N - 240 ? (N - i) / 240 : 1), z = tanh(sin(TAU * ph) * 2) * .16; due((fl.band + z) * e * tr, (fr.band + z) * e * tr); }); }
      case 'whoosh': case 'wind': { const w = k === 'wind', a = w ? .7 : .34; return st(w ? 1.8 : .8, a, (_, t) => { const su = t < a, e = su ? pow(t / a, 2.4) : exp(-(t - a) * (w ? 3 : 9)), c = su ? 350 * pow(2, t / a * (w ? 1.6 : 3.2)) : (w ? 1050 : 3200) * exp(-(t - a) * (w ? .9 : 4)) + 250; fl.process(rnd.bipolar(), c, w ? 1.6 : 1); fr.process(rnd.bipolar(), c * 1.07, w ? 1.6 : 1); const p = min(1, max(0, t / (2 * a))); due(fl.band * e * (1 - .6 * p), fr.band * e * (.4 + .6 * p)); }); }
      case 'swell': { const fs = [f0 * 8, f0 * 8 * terza, f0 * 8 * 1.4983, f0 * 16], d = 1.1; return st(d + .12, d, (_, t) => { const e = t < d ? pow(t / d, 3) : exp(-(t - d) * 45); let a = 0, b = 0; fs.forEach((f, i) => { a += sin(TAU * f * t + i); b += sin(TAU * f * 1.003 * t + i * 2); }); const c = 900 + 3500 * min(1, t / d); fl.process(rnd.bipolar(), c, .8); fr.process(rnd.bipolar(), c, .8); due((a * .2 + fl.band * .35) * e, (b * .2 + fr.band * .35) * e); }); }
      case 'hit': { const f = f0 * 16; return st(.7, 0, (_, t) => { const c = rnd.bipolar() * exp(-t * 300) * .4, w = TAU * f * t, s = sin(w) * exp(-t * 8) + .5 * sin(w * 1.4983) * exp(-t * 10), g = sin(w * 2.76) * exp(-t * 22) * .35, a = min(1, t * 2000); due((s * .6 + g + c) * a, (s * .6 - g + c) * a); }); }
      case 'punch': return st(.32, 0, (_, t) => { ph += (62 + 150 * exp(-t * 38)) / SR; fl.process(rnd.bipolar(), 700 + 3200 * exp(-t * 60), .8); due((tanh(sin(TAU * ph) * 2.2) * exp(-t * 15) + fl.low * exp(-t * 34) * 1.3) * min(1, t * 2500)); });
      case 'guard': return st(.24, 0, (_, t) => due((sin(TAU * 410 * t) * exp(-t * 26) + sin(TAU * 1130 * t) * exp(-t * 40) * .5 + rnd.bipolar() * exp(-t * 160) * .6) * min(1, t * 3000)));
      case 'tick': return st(.09, 0, (_, t) => due((sin(TAU * 1900 * t) * .6 + sin(TAU * 3100 * t) * .3 + rnd.bipolar() * .3 * exp(-t * 500)) * exp(-t * 85) * min(1, t * 4000)));
      case 'glitch': { let h1 = 0, h2 = 0; return st(.2, .1, (i, t) => { const s = trunc(t / .025); if (i % (6 + s * 5) === 0) { h1 = rnd.bipolar(); h2 = rnd.bipolar(); } const z = sin(TAU * f0 * (8 + (s * 5) % 11) * t) > 0 ? .35 : -.35, e = (s % 3 === 1 ? .25 : 1) * min(1, t * 800) * exp(-t * 7); due((h1 * .45 + z) * e, (h2 * .45 + z) * e); }); }
      case 'shimmer': { const R = [1, terza, 1.4983, 2, 2 * terza, 2.9966, 4], G = []; for (let g = 0; g < 16; g++) { const at = g * .045 + rnd.unit() * .02; G.push([at, f0 * 32 * R[(g * 3) % 7], rnd.unit()]); } return st(1.6, .35, (_, t) => { let a = 0, b = 0; for (const [at, f, p] of G) if (t >= at) { const v = sin(TAU * f * (t - at)) * exp(-(t - at) * 7) * min(1, (t - at) * 300); a += v * (1 - p); b += v * p; } due(a * .3, b * .3); }); }
      case 'pop': return st(.12, 0, (_, t) => { ph += (420 + 700 * min(1, t * 22)) / SR; due(sin(TAU * ph) * exp(-t * 42) * min(1, t * 1200)); });
      case 'blip': return st(.14, 0, (_, t) => { const f = t < .05 ? f0 * 32 : f0 * 32 * 1.4983, e = t < .05 ? min(1, t * 900) * min(1, (.05 - t) * 900) : exp(-(t - .05) * 45) * min(1, (t - .05) * 900); due((sin(TAU * f * t) + .2 * sin(TAU * f * 2 * t)) * e * .6); });
    }
    throw new Error('effetto ' + k);
  }
}

// ---------------------------------------------------------------- mixaggio e master: -14 LUFS, mai sopra -1,5 dBTP
const BLOCCO = 4096;
class Master {
  constructor(voce, piano, cues, suoni, fade) { Object.assign(this, { voce, piano, fade, total: voce.length, cues: cues.map((c) => [c, suoni.prendi(c.kind)]) }); }
  render(sink) {
    const T = this.total, vm = new Volume(); for (let i = 0; i < T; i++) vm.add(this.voce[i], this.voce[i]); const vL = vm.integrato; let mg = 0, mL = null;
    if (this.piano) { const e = new Musica(this.piano), m = new Volume(); this.mL = new Float32Array(T); this.mR = new Float32Array(T); for (let d = 0; d < T; d += BLOCCO) { const n = min(BLOCCO, T - d), a = this.mL.subarray(d, d + n), b = this.mR.subarray(d, d + n); e.next(n, a, b); for (let i = 0; i < n; i++) m.add(a[i], b[i]); } mL = m.integrato; if (mL != null) mg = dbToGain(min(30, (vL ?? -22) + (vL == null ? 0 : -8) - mL)); }
    this.mg = mg; this.duck = this.curva(); const pre = new Volume(); this.mix('all', (l, r) => { for (let i = 0; i < l.length; i++) pre.add(l[i], r[i]); });
    let gain = pre.integrato == null ? 0 : min(30, -14 - pre.integrato);
    if (pre.integrato != null) for (let k = 0; k < 2; k++) { const post = new Volume(); this.limita(gain, (l, r) => { for (let i = 0; i < l.length; i++) post.add(l[i], r[i]); }); const g = post.integrato; if (g == null || abs(g + 14) <= .1) break; gain += min(3, -14 - g); }
    const fin = new Volume(), rid = this.limita(gain, (l, r) => { for (let i = 0; i < l.length; i++) fin.add(l[i], r[i]); sink(l, r); });
    return { lufs: fin.integrato ?? -70, guadagnoDb: gain, limitatoreDb: rid, voceLufs: vL, musicaLufs: mL, musicaSottoVoce: this.sotto() };
  }
  curva() { // 0 = musica piena, 1 = abbassata; un valore ogni 5 ms
    const n = trunc(this.total / 240) + 2, lv = finestre(this.voce, 960), gate = dbToGain(-40), on = new Uint8Array(n); for (let i = 0; i < lv.length; i++) if (lv[i] > gate) on.fill(1, max(0, i * 4 - 12), min(n - 1, i * 4 + 34) + 1);
    const att = 1 - exp(-.005 / .040), rel = 1 - exp(-.005 / .200), out = new Float32Array(n); let e = 0; for (let i = 0; i < n; i++) { const t = on[i] && i >= 40 ? 1 : 0; e += (t - e) * (t > e ? att : rel); out[i] = e; } return out;
  }
  d(s) { const D = this.duck, i = trunc(s / 240); if (i + 1 >= D.length) return D[D.length - 1] || 0; return D[i] + (D[i + 1] - D[i]) * ((s % 240) / 240); }
  mix(cosa, sink) {
    const T = this.total, fadeN = max(1, trunc(this.fade * SR)), k = 1 - exp(-TAU * 250 / SR), mg = this.mg; let a1 = 0, b1 = 0;
    for (let pos = 0; pos < T; pos += BLOCCO) {
      const n = min(BLOCCO, T - pos), l = new Float32Array(n), r = new Float32Array(n); if (cosa === 'all') for (let i = 0; i < n; i++) l[i] = r[i] = this.voce[pos + i];
      if (this.piano) for (let i = 0; i < n; i += 16) { const g0 = this.d(pos + i), g1 = this.d(pos + i + 16), l0 = dbToGain(-10 * g0), l1 = dbToGain(-10 * g1), h0 = dbToGain(-12 * g0), h1 = dbToGain(-12 * g1); for (let j = 0; j < min(16, n - i); j++) { const x = j / 16, lo = (l0 + (l1 - l0) * x) * mg, hi = (h0 + (h1 - h0) * x) * mg, o = pos + i + j, a = this.mL[o], b = this.mR[o]; a1 += (a - a1) * k; b1 += (b - b1) * k; const f = min(1, (T - o) / fadeN); l[i + j] += (a1 * lo + (a - a1) * hi) * f; r[i + j] += (b1 * lo + (b - b1) * hi) * f; } }
      if (cosa === 'all') for (const [c, b] of this.cues) { const s = Math.round(c.t * SR) - b.ancora, a = max(0, pos - s), e = min(b.l.length, pos + n - s); if (a >= e) continue; const g = dbToGain(c.gainDb); for (let i = a; i < e; i++) { const o = s + i, d = g * dbToGain(-4 * this.d(o)) * min(1, (T - o) / fadeN); l[o - pos] += b.l[i] * d; r[o - pos] += b.r[i] * d; } }
      sink(l, r);
    }
  }
  limita(gain, sink) {
    const lim = new Limitatore(-1.5), g = Math.fround(dbToGain(gain)); let salta = Limitatore.LAT;
    this.mix('all', (l, r) => { const n = l.length, s = min(salta, n), ol = new Float32Array(n - s), or = new Float32Array(n - s); for (let i = 0; i < n; i++) { lim.process(l[i] * g, r[i] * g); if (i >= s) { ol[i - s] = lim.ol; or[i - s] = lim.or; } } salta -= s; if (ol.length) sink(ol, or); });
    const n = min(this.total, Limitatore.LAT), tl = new Float32Array(n), tr = new Float32Array(n); for (let i = 0; i < n; i++) { lim.process(0, 0); tl[i] = lim.ol; tr[i] = lim.or; } sink(tl, tr); return lim.riduzioneDb;
  }
  sotto() { if (!this.piano) return null; const m = new Volume(), v = new Volume(); let pos = 0; this.mix('music', (l, r) => { for (let i = 0; i < l.length; i++) if (this.d(pos + i) > .9) { m.add(l[i], r[i]); v.add(this.voce[pos + i], this.voce[pos + i]); } pos += l.length; }); return m.integrato == null || v.integrato == null ? null : m.integrato - v.integrato; }
}

// ---------------------------------------------------------------- tutta la catena
const pausa = (segno, mood, gancio) => (gancio && ['?', ':', '…'].includes(segno) ? .35 : [':', ';', '—'].includes(segno) ? .16 : mood === 'energetic' ? .18 : ['tense', 'mysterious', 'epic'].includes(mood) ? .25 : .22);
/** Una battuta: pezzi sintetizzati -> voce pulita e inizio di ogni parola (s dall'inizio della voce). */
function battuta(b, voci, rate, mood, gancio) {
  const parti = [], tempi = new Array(b.parole).fill(null); let len = 0; const metti = (x) => { parti.push(x); len += x.length; };
  b.pezzi.forEach((p, k) => {
    const [y] = ritaglia(ricampiona(voci[k], rate)); if (!y.length) throw new Error('la voce non ha prodotto audio per: ' + p.testo);
    const t = tempiParole(p, y), base = len / SR; p.parole.forEach(([i], j) => { tempi[i] = base + t[j]; });
    const f = min(240, trunc(y.length / 2)); for (let i = 0; i < f; i++) { const g = i / f; y[i] *= g; y[y.length - 1 - i] *= g; } metti(y);
    if (k + 1 < b.pezzi.length) metti(new Float32Array(trunc((pausa(p.segno, mood, gancio) - .06) * SR)));
  });
  const y = new Float32Array(len); let o = 0; for (const x of parti) { y.set(x, o); o += x.length; }
  let dopo = len / SR; const parole = new Array(b.parole).fill(0); for (let i = b.parole - 1; i >= 0; i--) { dopo = min(dopo, tempi[i] ?? dopo); parole[i] = dopo; }
  return { voce: pulisci(y), parole };
}
/**
 * q: { musica, seme, look, mood, evita, attacco, minimo, stili[], conTitolo[], capitoli[], battute: [{ parole: n, pezzi: [{ testo, parole: [[indice, posizione]], segno }] }] }
 * voci[i][k]: Float32Array mono a `rate` Hz per il pezzo k della battuta i. sink(l, r) riceve il master stereo a 48 kHz, a blocchi.
 */
function costruisci(q, voci, rate, sink) {
  const mood = q.mood, piano = q.musica ? Piano.crea(q.look, mood, q.seme, q.evita) : null, out = { durate: [], parlato: [], parole: [] }, pezzi = [], inizi = [], attacco = trunc(q.attacco * SR); let fot = 0;
  q.battute.forEach((b, i) => {
    let s = new Float32Array(0), w = null; if (b.pezzi.length) { const r = battuta(b, voci[i], rate, mood, i === 0); s = r.voce; w = r.parole.map((t) => t + q.attacco); }
    const detto = s.length / SR, need = ceil(max(q.minimo, q.attacco + detto + .35) * FPS), n = piano ? piano.fotogrammi(fot, need) : need;
    inizi.push(fot / FPS); pezzi.push([fot * SPF + attacco, s]); fot += n; out.durate.push(n / FPS); out.parlato.push(detto); out.parole.push(w);
  });
  const voce = new Float32Array(fot * SPF); for (const [o, s] of pezzi) voce.set(s, o);
  const total = fot / FPS, cap = q.capitoli && q.capitoli.length === inizi.length ? q.capitoli : inizi.map(() => null), lungo = cap.some((c) => c != null), kit = piano ? piano.kit : genere(q.look, mood, q.seme);
  if (piano) piano.arrangia(inizi, cap, total);
  const scene = inizi.map((t, i) => ({ inizio: t, durata: out.durate[i], stile: q.stili[i] || '', titolo: Boolean(q.conTitolo[i]), apre: i > 0 && cap[i] !== cap[i - 1], duello: (q.duelli && q.duelli[i]) || null }));
  out.effetti = q.musica ? effetti(scene, kit, mood) : []; out.battiti = piano ? piano.battiti : []; out.firma = piano ? piano.firma : null; out.basso = piano ? Array.from(new Musica(piano).battito()) : [];
  out.misure = new Master(voce, piano, out.effetti, new Suoni(piano ? piano.root : 0, piano ? piano.scale[2] === 3 : true, q.seme), lungo ? 1.5 : .6).render(sink);
  const env = finestre(voce, SR / 60), top = max(massimo(env) || 1, .0001); out.rms = Array.from(env, (v) => min(1, v / top)); return out;
}
radice.CanaliAudio = { costruisci, ricampiona, tempiParole, ritaglia, pulisci, Piano, Musica, Caso, Volume };
})(typeof globalThis !== 'undefined' ? globalThis : window);
if (typeof module !== 'undefined' && module.exports) module.exports = globalThis.CanaliAudio;
