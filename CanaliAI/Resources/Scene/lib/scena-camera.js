// Dove sta la camera: esce da scatola della parte + piano + lato + mossa. Un costruttore puo' proporre una vista sua (sa dove sta il suo punto interessante), mai per un video solo.
import { THREE, lerp } from './spiega.js';
import { ALTEZZE } from './scena-posti.js';
const G = Math.PI / 180, TAN = Math.tan(15 * G);
export const LATI = { davanti: [4, 3], tre_quarti: [32, 12], fianco: [80, 6], dietro: [205, 9], alto: [28, 56], basso: [24, -16] };
// quanto schermo (larghezza, altezza) riempie la scatola della parte. Sopra 1 esce dai bordi: soggetto enorme.
export const RIEMPIE = { intero: [1.02, 0.7], medio: [1.35, 0.9], macro: [1.7, 1.15], sezione: [1.25, 0.86], esploso: [1.0, 0.66], panorama: [1.5, 0.6] };
export function assi(az, el) { const a = az * G, e = el * G, f = new THREE.Vector3(Math.sin(a) * Math.cos(e), Math.sin(e), Math.cos(a) * Math.cos(e)), r = new THREE.Vector3(Math.cos(a), 0, -Math.sin(a)), u = new THREE.Vector3().crossVectors(f, r); return { f, r, u }; }
/** Distanza giusta perche' la scatola riempia lo schermo quanto chiede il piano, vista da quell'angolo. */
export function distanza(box, az, el, [fw, fh], asp) {
  const { f, r, u } = assi(az, el), c = box.getCenter(new THREE.Vector3()), s = box.getSize(new THREE.Vector3()).multiplyScalar(0.5), h = (v) => Math.abs(v.x) * s.x + Math.abs(v.y) * s.y + Math.abs(v.z) * s.z; return Math.max(h(r) / (TAN * asp * fw), h(u) / (TAN * fh)) + h(f) * 0.55 * (c ? 1 : 0);
}
export function inquadra(q, I, p, asp) {
  const v = I.vista, mossa = v.mossa || 'entra', lato = v.lato || p.lato, sua = q.o.vista?.({ parte: I.parte, evento: I.evento, args: I.args, piano: v.piano, lato, mossa, ambiente: p.ambiente }) || {};
  if (sua.da && sua.a) return { ...sua, propria: true, da: { ...sua.da, m: [...sua.da.m] }, a: { ...sua.a, m: [...sua.a.m] } };
  const [a0, e0] = LATI[lato], az = (sua.az ?? a0 + (q.voce.fronte || 0)) + (sua.daz || 0), el = p.posto ? sua.almeno /* quello che guarda in su si vede solo dall'alto */ ?? Math.min(sua.fra?.[1] ?? 90, Math.max(sua.fra?.[0] ?? -90, ALTEZZE[lato] ?? 5)) : sua.el ?? e0, box = sua.scatola || q.o.scatola(sua.parte || I.parte), c = sua.m ? new THREE.Vector3(...sua.m) : box.getCenter(new THREE.Vector3()), R = sua.riempie || RIEMPIE[v.piano], d = sua.d || distanza(box, az, el, R, asp), posa = (k, daz = 0, del = 0, lat = 0) => { const { r, u } = assi(az + daz, el + del), m = c.clone().addScaledVector(u, d * k * TAN * 0.05).addScaledVector(r, lat * d * TAN * asp); return { m: m.toArray(), az: az + daz, el: el + del, d: d * k }; };
  // 'sorvola' gira attorno al soggetto; di lato scorre solo un panorama, o cio' che e' piu' largo dello schermo e si guarda da vicino
  const lim = q.o.giri, giro = lim ? [Math.max(6, Math.min(18, az - lim[0])), Math.max(6, Math.min(18, lim[1] - az))] : [18, 18], largo = v.piano === 'panorama' || q.voce.largo === true;
  // una foto intera partiva da un francobollo: chi lo dice comincia piu' vicino
  // la prima immagine del video parte gia' da vicino: al fotogramma 0 un soggetto piccolo non ferma chi scorre
  const lontano = q.o.lontano || 1.9, forte = I.evento === 'avvicina' ? (p.n === 0 && I === p.imm[0] ? Math.min(lontano, 1.3) : lontano) : 1.22;
  if (I.evento === 'allontana') { const f = q.o.fuoco ? q.o.fuoco() : null, a = posa(1.0, 4), da = posa(0.42, -8); if (f) da.m = f.toArray().map((x, i) => lerp(da.m[i], x, 0.85)); return { da, a }; }
  return { entra: { da: posa(forte, -9, 3), a: posa(0.92, 3) }, esce: { da: posa(0.84, 6), a: posa(1.12, -4, 3) }, gira: { da: posa(1.02, -17, 2), a: posa(0.96, 13) }, scorre: largo ? { da: posa(1.04, -6, 1, -0.3), a: posa(0.98, 6, 0, 0.22) } : { da: posa(1.03, -giro[0], 1.5, -0.03), a: posa(0.97, giro[1], 0, 0.03) }, ferma: { da: posa(1.03), a: posa(0.98) } }[I.evento === 'sorvola' && mossa === 'entra' ? 'scorre' : mossa];
}
