// Luoghi e architettura: un solo materiale per tutto (muri, tetti, strade, prati, facciate). Disegno calcolato nello
// shader in METRI: nessuna immagine da caricare, nitido da vicino, senza sfarfallio da lontano (ogni trama sfuma nella sua media).
import * as THREE from 'three';

/** Classi di materia. Il numero viaggia negli attributi: cambiare l'ordine vuol dire cambiare lo shader. */
export const M = { intonaco: 0, cemento: 1, mattoni: 2, doghe: 3, metallo: 4, pietra: 5, tegole: 6, erba: 7, asfalto: 8, lastre: 9, assi: 10, vetro: 11, vernice: 12, roccia: 13, tessuto: 14, luce: 15, ghiaia: 16, terra: 17, linea: 18, prato: 19, schermo: 20 };

const v = (value) => ({ value });
/** Valori comuni a tutta la scena: li imposta il cielo (citta-cielo.js). Un oggetto per scena, cosi' due scene non si disturbano. */
export const creaU = () => ({
  uT: v(0), uSole: v(new THREE.Vector3(0.5, 0.6, 0.4)), uNebbia: v(new THREE.Color('#c8d2da')), uNebbiaSole: v(new THREE.Color('#ffe2b8')), uNeb: v(new THREE.Vector4(0.0011, 0.006, 0, 0.96)),
  uLuci: v(0), uBagnato: v(0), uNeve: v(0), uOccl: v(null), uOcclBox: v(new THREE.Vector4(0, 0, 1, 0)), uTaglio: v(new THREE.Vector4(1, 0, 0, 1e6)), uSezione: v(new THREE.Color('#d9583f')), uVento: v(1), uEst: v(1),
});

export const NEBBIA = `
uniform vec3 uNebbia, uNebbiaSole, uSole; uniform vec4 uNeb;
vec3 conNebbia(vec3 c, vec3 w){
  vec3 r = w - cameraPosition; float d = length(r); vec3 dir = r / max(d, .001);
  // densita' che cala con la quota, integrata lungo il raggio: in basso la citta' svanisce, i tetti alti restano
  float b = uNeb.y, dy = dir.y * d * b, h = exp(-max(0., cameraPosition.y - uNeb.z) * b), q = abs(dy) > .001 ? (1. - exp(-dy)) / dy : 1.;
  float f = min(uNeb.w, 1. - exp(-uNeb.x * max(0., d - 180.) * clamp(h * q, .12, 1.6)));
  float s = pow(max(0., dot(dir, uSole)), 6.);
  return mix(c, mix(uNebbia, uNebbiaSole, s * .75), f);
}`;

const RUMORE = `
float ha(vec2 p){ vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float ru(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3. - 2. * f); return mix(mix(ha(i), ha(i + vec2(1., 0.)), f.x), mix(ha(i + vec2(0., 1.)), ha(i + 1.), f.x), f.y); }
float fb(vec2 p){ return ru(p) * .5 + ru(p * 2.03 + 7.1) * .28 + ru(p * 4.1 + 3.7) * .15 + ru(p * 8.3) * .07; }`;

const VERT_PRE = `
attribute vec4 aMat;
#ifdef FACCIATA
attribute vec4 aFac; attribute vec4 aFac2; flat varying vec4 vF, vF2;
#endif
varying vec3 vL, vW, vV; flat varying vec3 vN0, vD; varying vec4 vM;
#if defined(VEGETALE) || defined(PERSONA)
uniform float uT, uVento;
#endif`;
const VERT = `
mat4 mT = modelMatrix;
#ifdef USE_INSTANCING
mT = modelMatrix * instanceMatrix;
#endif
vec3 sc = vec3(length(mT[0].xyz), length(mT[1].xyz), length(mT[2].xyz));
vD = sc; vL = position * sc; vN0 = normal; vM = aMat; vW = (mT * vec4(transformed, 1.)).xyz;
vV = (cameraPosition - vW) * mat3(mT[0].xyz / sc.x, mT[1].xyz / sc.y, mT[2].xyz / sc.z);
#ifdef FACCIATA
vF = aFac; vF2 = aFac2;
#endif`;

const FRAG_PRE = `
varying vec3 vL, vW, vV; flat varying vec3 vN0, vD; varying vec4 vM;
uniform float uT, uLuci, uBagnato, uNeve, uEst; uniform sampler2D uOccl; uniform vec4 uOcclBox, uTaglio; uniform vec3 uSezione;
#ifdef FACCIATA
flat varying vec4 vF, vF2;
#endif
${NEBBIA}${RUMORE}
float gRug, gMet, gAlt, gAo; vec3 gEmi;
// riga (1 dentro, 0 fuori) larga 2*m, con bordo largo un pixel; se il pixel copre il passo intero vale la media
float riga(float x, float m, float w, float passo){ float a = clamp(.5 + (m - abs(x)) / max(w, .0001), 0., 1.); return mix(a, 2. * m / passo, smoothstep(.3, .9, w / passo)); }
// giunti di una griglia: 1 sul giunto
float giunto(vec2 p, vec2 passo, float sp, vec2 w){ vec2 q = abs(fract(p / passo - .5) - .5) * passo; float a = riga(q.x, sp, w.x, passo.x), b = riga(q.y, sp, w.y, passo.y); return max(a, b); }
// la "pelle" dei materiali, in metri: cambia colore, ruvidita', metallo e altezza (rilievo)
vec3 pelle(int k, vec2 p, vec3 c, float s){
  vec2 w = fwidth(p) + .0001; float fino = 1. - smoothstep(.02, .12, max(w.x, w.y)), medio = 1. - smoothstep(.15, 1.1, max(w.x, w.y));
  gRug = .85; gMet = 0.; gAlt = 0.; float gr = fb(p * .35 + s * 19.), f1 = mix(.5, ru(p * 23.), fino);
  if (k == 0) { c *= .93 + .1 * gr + .05 * (f1 - .5); c *= 1. - .1 * smoothstep(.45, .9, ru(vec2(p.x * 1.6 + s * 9., p.y * .12))) ; gAlt = f1 * .003; }
  else if (k == 1) { float j = giunto(p, vec2(2.4, 1.3), .012, w); c *= .8 + .3 * gr + .08 * (f1 - .5); c *= 1. - .35 * j; c *= 1. - .14 * smoothstep(.5, .95, ru(vec2(p.x * 2.1 + s * 3., p.y * .16))); gRug = .8; gAlt = f1 * .002 - j * .008; }
  else if (k == 2) { vec2 b = vec2(.26, .078); float r = floor(p.y / b.y); vec2 q = vec2(p.x + mod(r, 2.) * b.x * .5, p.y); vec2 id = floor(q / b); float j = giunto(q - b * .5, b, .006, w); float t = mix(.5, ha(id + s), 1. - smoothstep(.05, .2, w.y)); c *= .74 + .42 * t + .18 * (gr - .5); c = mix(c, vec3(.52, .48, .43), j * .75); gRug = .9; gAlt = (1. - j) * .006 + f1 * .002; }
  else if (k == 3 || k == 10) { vec2 q = k == 3 ? p : p.yx; vec2 ww = k == 3 ? w : w.yx; float b = .145; float id = floor(q.x / b); float j = riga(abs(fract(q.x / b - .5) - .5) * b, .009, ww.x, b); float t = mix(.5, ha(vec2(id, floor(q.y / 2.9 + ha(vec2(id, 3.)) * 5.) + s)), 1. - smoothstep(.05, .3, ww.x)); float ven = mix(.5, fb(vec2(q.x * 26., q.y * 1.3 + id * 7.)), medio); c *= .74 + .3 * t + .32 * (ven - .5); c *= 1. - .72 * j; gRug = .62; gAlt = -j * .012 + ven * .002; }
  else if (k == 4) { gMet = .85; gRug = .34 + .12 * gr; c *= .92 + .12 * gr; }
  else if (k == 5) { vec2 b = vec2(.95, .46); float r = floor(p.y / b.y); vec2 q = vec2(p.x + ha(vec2(r, s)) * b.x, p.y); vec2 id = floor(q / b); float j = giunto(q - b * .5, b, .013, w); float t = mix(.5, ha(id + s), 1. - smoothstep(.25, 1.2, w.y)); c *= .72 + .34 * t + .3 * (gr - .5) + .14 * (mix(.5, fb(p * 5.), medio) - .5); c *= 1. - .5 * j; gRug = .92; gAlt = (1. - j) * .014 + mix(.5, fb(p * 5.), fino) * .02; }
  else if (k == 6) { vec2 b = vec2(.24, .34); float r = floor(p.y / b.y), y = fract(p.y / b.y); vec2 id = vec2(floor(p.x / b.x), r); float t = mix(.5, ha(id + s), 1. - smoothstep(.12, .5, w.y)); float on = mix(.5, .5 + .5 * cos(p.x / b.x * 6.2832), 1. - smoothstep(.05, .2, w.x)); float so = mix(.12, smoothstep(.0, .22, y) * -1. + 1., 1. - smoothstep(.1, .4, w.y)); c *= .72 + .36 * t + .3 * (gr - .5); c *= 1. - .5 * so; c *= .8 + .3 * on; gRug = .85; gAlt = on * .03 + (1. - y) * .02 * (1. - smoothstep(.1, .3, w.y)); }
  else if (k == 7 || k == 19) { float a = fb(p * .09 + s), b2 = mix(.5, fb(p * 2.3), medio), z = mix(.5, ru(p * vec2(31., 19.)), fino); c *= .62 + .5 * a + .35 * (b2 - .5) + .22 * (z - .5); c = mix(c, c * vec3(1.35, 1.14, .62), .4 * smoothstep(.4, .75, fb(p * .045 + 9.))); gRug = 1.; gAlt = z * .012; if (k == 19) { float st = mix(.5, step(.5, fract(p.x / 11.)), 1. - smoothstep(2., 9., w.x)); c *= .86 + .28 * st; } }
  else if (k == 8) { float g2 = mix(.5, ru(p * 41.), fino), m = fb(p * .13 + 4.); c *= .82 + .32 * m + .3 * (g2 - .5); float cr = smoothstep(.035, .0, abs(ru(p * .33 + 2.7) - .5)) * step(.62, ru(p * .05)); c *= 1. - .28 * cr * medio; gRug = .92; gAlt = g2 * .003; }
  else if (k == 9) { vec2 b = vec2(.6, .6) * (1. + s); vec2 id = floor(p / b); float j = giunto(p - b * .5, b, .007 + .004 * s, w); float t = mix(.5, ha(id), 1. - smoothstep(.2, .8, w.y)); c *= .82 + .2 * t + .26 * (gr - .5) + .05 * (f1 - .5); c *= 1. - .42 * j; gRug = .8; gAlt = -j * .006; }
  else if (k == 11) { gRug = .04; c *= .55; }
  else if (k == 12) { gRug = .42; c *= .97 + .05 * gr; }
  else if (k == 13) { float a = fb(p * .11 + s), b2 = fb(p * vec2(.7, 1.9)), st = mix(.5, ru(vec2(p.x * .1, p.y * 1.1 + a * 3.)), 1. - smoothstep(.5, 2., w.y)); c *= .5 + .5 * a + .45 * (b2 - .5) + .35 * (st - .5) + .16; gRug = 1.; gAlt = b2 * .22 + st * .1; }
  else if (k == 14) { float t = mix(.5, .5 + .25 * (sin(p.x * 420.) + sin(p.y * 420.)), 1. - smoothstep(.002, .008, w.x)); c *= .92 + .1 * t + .1 * (gr - .5); gRug = 1.; }
  else if (k == 15) { gEmi += c * (.35 + 4.2 * uLuci) * max(s, .05); gRug = .5; }
  else if (k == 16) { float g2 = mix(.5, ru(p * 13.) * .6 + ru(p * 29.) * .4, 1. - smoothstep(.02, .3, w.x)); c *= .72 + .3 * gr + .4 * (g2 - .5) + .1; gRug = .96; gAlt = g2 * .012; }
  else if (k == 17) { float g2 = mix(.5, fb(p * 3.), medio); c *= .6 + .5 * gr + .3 * (g2 - .5) + .1; gRug = 1.; gAlt = g2 * .03; }
  else if (k == 18) { float co = smoothstep(.62, .8, fb(p * 4.2 + s)); c *= .95 - .3 * mix(.18, co, medio); gRug = .7; }
  else if (k == 20) { vec2 id = floor(p * vec2(7., 9.)); gEmi += c * (.25 + .5 * ha(id + s)) * (.5 + uLuci); gRug = .2; }
  return c;
}
#ifdef FACCIATA
uniform vec3 uCieloAlto;
// stanza dietro al vetro (interior mapping): pareti, soffitto, tende, luce accesa o spenta
vec3 stanza(vec2 q, vec2 mezzo, vec3 vista, float r, float r2, out float luce){
  vec3 d = -normalize(vista); vec3 o = vec3(q, 0.); vec3 b = vec3(mezzo.x * 1.35, mezzo.y * 1.25, 3.2 + 2. * r2);
  float tx = ((d.x > 0. ? b.x : -b.x) - o.x) / (abs(d.x) < .001 ? .001 : d.x), ty = ((d.y > 0. ? b.y : -b.y) - o.y) / (abs(d.y) < .001 ? .001 : d.y), tz = b.z / max(.05, abs(d.z));
  float t = min(tx, min(ty, tz)); vec3 h = o + d * t; float pr = clamp(t / 6., 0., 1.);
  vec3 muro = mix(vec3(.62, .57, .5), vec3(.45, .52, .56), step(.5, r2)); muro = mix(muro, vec3(.6, .36, .26), step(.86, fract(r * 7.3)));
  vec3 c = muro; if (t == ty) c = d.y > 0. ? vec3(.8) : vec3(.33, .23, .15);
  else if (t == tz) { float a = step(abs(h.x - b.x * (r - .5)), .55 + r2 * .5) * step(h.y, -b.y * .15 + r * .4); c = mix(c, vec3(.16, .13, .11) + .25 * vec3(r2, r, .3), a); }
  luce = step(1. - vF2.z, fract(r * 13.7 + r2 * 3.1));
  return c * (1. - .72 * pr);
}
vec3 facciata(vec3 base, vec2 p, vec2 dim, vec3 vista, float asse){
  int k = int(vM.x + .5); float s = vM.y; vec2 w = fwidth(p) + .0001;
  float pT = vF2.y, passo = vF.y, alt = vF.x; vec2 fin = vF.zw * .5; bool terra = p.y < pT; float y0 = pT;
  if (terra) { alt = pT; y0 = 0.; passo *= vF2.x > 1.5 ? 1. : 1.25; fin = vec2(passo * .42, pT * .36); }
  float n = max(1., floor(dim.x / passo + .5)), cella = dim.x / n; if (terra) fin.x = cella * .43; fin.x = min(fin.x, cella * .47);
  float u = p.x / cella, vv = (p.y - y0) / alt, piani = max(1., floor((dim.y - y0) / alt + .25)); vec2 id = vec2(floor(u), floor(vv) + (terra ? -9. : 0.));
  vec2 q = vec2((fract(u) - .5) * cella, (fract(vv) - (terra ? .43 : .5)) * alt); bool attico = !terra && floor(vv) >= piani;
  vec3 c = pelle(k, p + s * 7., base, s); float altM = gAlt, rugM = gRug;
  float fascia = riga(abs(fract(vv - .5) - .5) * alt, .11, w.y, alt) * (vF2.x < 1.5 ? 1. : .4); // marcapiano
  c = mix(c, c * 1.16 + .03, fascia * .8);
  c *= 1. - .16 * smoothstep(.5, .9, ru(vec2(p.x * 1.3 + s * 5., p.y * .1))); // colature
  float lato = smoothstep(.0, .35, min(p.x, dim.x - p.x)); 
  if (attico) return c;
  // davanzali e architravi chiari
  float cor = riga(q.x, fin.x + .13, w.x, cella) * riga(q.y, fin.y + .15, w.y, alt); if (vF2.x < .5) c = mix(c, vec3(.78, .75, .69) * (.9 + .15 * ru(p * 3.)), cor * .85);
  float buco = riga(q.x, fin.x, w.x, cella) * riga(q.y, fin.y, w.y, alt);
  // incasso vero: il vetro sta dietro il filo del muro e si sposta con lo sguardo
  float prof = vF2.x > 1.5 ? .06 : .2; vec2 sp = clamp(vista.xy / max(.15, abs(vista.z)), -2.5, 2.5) * prof; vec2 g = q - sp; float vicino = 1. - smoothstep(.12, .5, max(w.x, w.y));
  g = mix(q, g, vicino); float vet = buco * riga(g.x, fin.x, w.x, cella) * riga(g.y, fin.y, w.y, alt); 
  float rid = ha(id + floor(s * 91.) + asse * 17.), rid2 = ha(id.yx * 1.7 + floor(s * 53.) + asse * 5.);
  float tel = .055, mont = vF2.x > 1.5 ? .03 : .035; // telaio e montanti
  float vano = riga(g.x, fin.x - tel, w.x, cella) * riga(g.y, fin.y - tel, w.y, alt); float mx = terra ? fin.x * .667 : fin.x; vano *= 1. - riga(abs(fract(g.x / mx + (terra ? .5 : .5)) - .5) * mx, mont, w.x, mx) * step(.8, fin.x + (vF2.x > 1.5 ? 0. : .4)); if (vF2.x > .5) vano *= 1. - riga(g.y + fin.y * .45, mont, w.y, alt);
  vano *= vet; float luce; vec3 st = stanza(g, fin, vec3(vista.xy, -abs(vista.z)), rid, rid2, luce); 
  float chiuse = terra ? 0. : step(.55, rid2) * step(abs(abs(g.x) - fin.x), fin.x * (.25 + .4 * rid)) + step(.86, rid) * step(fin.y - g.y, fin.y * (.5 + rid2)); // tende e tapparelle
  vec3 tenda = mix(vec3(.72, .69, .63), vec3(.42, .44, .46), step(.93, rid)) * (.85 + .15 * sin(g.x * 40.)); st = mix(st * .42, tenda * .55, min(1., chiuse) * .9);
  float media = 1. - vicino; st = mix(st, vec3(.13, .14, .15) + .1 * rid2, media * .8);
  vec3 calda = mix(vec3(1., .72, .4), vec3(1., .88, .7), rid2); if (terra) { luce = max(luce, step(.25, rid)); calda = vec3(1., .86, .66); }
  vec3 tl = vF2.x > .5 ? vec3(.07, .075, .08) : mix(vec3(.75, .73, .68), vec3(.13, .16, .15), step(.55, s)); 
  c = mix(c, c * .42, buco); c = mix(c, tl, vet); c = mix(c, vec3(.018), vano);
  float acceso = luce * uLuci; gEmi += vano * (st * (.34 * uEst + acceso * 1.9 * calda) ); 
  gRug = mix(rugM, .5, vet); gRug = mix(gRug, .035, vano); gAlt = altM * (1. - buco); gMet = 0.;
  gSpec = mix(1., vF2.x > 1.5 ? 5. : 2.1, vano); gAo *= 1. - .35 * (buco - vet) - .2 * smoothstep(fin.y - .5, fin.y, g.y) * vano;
  if (terra) { float ins = riga(p.y - pT * .885, pT * .07, w.y, 99.) * step(.35, ha(vec2(id.x, s))); vec3 ic = .5 + .5 * cos(6.283 * (ha(vec2(floor(id.x * .5), s * 7.)) + vec3(0., .33, .6))); c = mix(c, mix(ic * ic * .5, vec3(.08), .35), ins); gEmi += ins * ic * .5 * uLuci; }
  return c;
}
#endif`;

const FRAG = `
gAo = 1.; gEmi = vec3(0.); gRug = roughness; gMet = metalness; gAlt = 0.; gSpec = 1.; vec3 an = abs(vN0); vec2 pq; vec2 dm; vec3 vi;
bool su = an.y > .6;
if (su) { pq = vL.xz; dm = vD.xz; vi = vec3(vV.x, vV.z, vV.y); }
else if (an.x > an.z) { float g = sign(vN0.x); pq = vec2(-vL.z * g, vL.y); dm = vD.zy; vi = vec3(-vV.z * g, vV.y, abs(vV.x)); }
else { float g = sign(vN0.z); pq = vec2(vL.x * g, vL.y); dm = vD.xy; vi = vec3(vV.x * g, vV.y, abs(vV.z)); }
#ifdef MONDO
pq = su ? vW.xz : (abs(vN0.x) > abs(vN0.z) ? vW.zy : vW.xy);
#endif
#ifdef FACCIATA
if (su) { vec2 b = dm * .5 - abs(pq); float orlo = min(b.x, b.y); vec3 t = pelle(16, pq + vM.y * 9., vec3(.36, .35, .33) * (.75 + .5 * fract(vM.y * 5.7)), vM.y); vec3 co = pelle(1, pq, vec3(.56, .54, .5), vM.y); float e = 1. - clamp((orlo - .42) / max(.02, fwidth(orlo)) + .5, 0., 1.); diffuseColor.rgb = mix(t, co, e); gAo *= mix(.7, 1., smoothstep(.4, 2., orlo) + e); }
else diffuseColor.rgb = facciata(diffuseColor.rgb, pq + vec2(dm.x * .5, dm.y * .5), dm, vi, an.x > an.z ? sign(vN0.x) : 2. + sign(vN0.z));
#else
#ifndef VEGETALE
diffuseColor.rgb = pelle(int(vM.x + .5), pq, diffuseColor.rgb, vM.y);
#endif
#endif
// occlusione: mappa dall'alto di quanto e' chiuso il posto, piu' forte in basso
vec2 ou = (vW.xz - uOcclBox.xy) * uOcclBox.z + .5; if (uOcclBox.w > 0. && ou.x > 0. && ou.x < 1. && ou.y > 0. && ou.y < 1.) { float oc = texture2D(uOccl, ou).r; gAo *= 1. - uOcclBox.w * oc * exp(-max(0., vW.y) * .11); }
if (uBagnato > 0.) { float bu = su ? 1. : .35; diffuseColor.rgb *= 1. - .42 * uBagnato * bu; float po = su ? smoothstep(.47, .6, fb(vW.xz * .17)) : 0.; gRug = mix(gRug, mix(.34, .05, po), uBagnato * bu * (vW.y < 1. ? 1. : .6)); gAlt *= 1. - po; }
#ifdef VEGETALE
if (uNeve > 0.) diffuseColor.rgb = mix(diffuseColor.rgb, vec3(.86, .89, .94), uNeve * .7 * smoothstep(-.1, .6, normalize(vNormal).y));
#endif
`;

/**
 * Materiale. opz: facciata (finestre calcolate), taglio (spaccato: si apre lungo uTaglio e il pieno si colora), mondo (trama in coordinate del luogo),
 * vegetale (foglie), vetro (trasparente con riflesso che cresce di taglio), lati (DoubleSide).
 */
export function materia(U, opz = {}) {
  const m = new THREE.MeshStandardMaterial({ color: '#ffffff', roughness: opz.ruv ?? 0.85, metalness: opz.met ?? 0, fog: false, vertexColors: Boolean(opz.vertici), side: opz.taglio || opz.lati ? THREE.DoubleSide : THREE.FrontSide, envMapIntensity: 1, map: opz.map || null, alphaTest: opz.alphaTest || 0 });
  if (opz.vetro) { m.transparent = true; m.depthWrite = false; }
  if (opz.colore) m.color.set(opz.colore);
  if (opz.poligono) { m.polygonOffset = true; m.polygonOffsetFactor = opz.poligono; m.polygonOffsetUnits = opz.poligono * 2; }
  const def = ['facciata', 'taglio', 'mondo', 'vegetale', 'vetro'].filter((k) => opz[k]).map((k) => `#define ${k.toUpperCase()}\n`).join('') + (opz.persona ? '#define PERSONA\n' : '');
  m.onBeforeCompile = (s) => {
    Object.assign(s.uniforms, U, { uCieloAlto: U.uNebbia }, opz.u || {});
    let vs = opz.vertexPrima ? opz.vertexPrima(s.vertexShader) : s.vertexShader;
    s.vertexShader = def + vs.replace('#include <common>', `#include <common>\n${VERT_PRE}`).replace('#include <project_vertex>', `${opz.muovi || ''}\n#include <project_vertex>\n${VERT}`);
    s.fragmentShader = def + s.fragmentShader.replace('#include <common>', `#include <common>\nfloat gSpec;\n${FRAG_PRE}`)
      .replace('#include <clipping_planes_fragment>', `#ifdef TAGLIO\nif (dot(vW, uTaglio.xyz) > uTaglio.w) discard;\n#endif`)
      .replace('#include <color_fragment>', `#include <color_fragment>\n${FRAG}${opz.colora || ''}`)
      .replace('#include <roughnessmap_fragment>', 'float roughnessFactor = gRug;').replace('#include <metalnessmap_fragment>', 'float metalnessFactor = gMet;')
      .replace('#include <normal_fragment_maps>', `#include <normal_fragment_maps>
#ifndef VEGETALE
        { vec3 sx = dFdx(-vViewPosition), sy = dFdy(-vViewPosition); float hx = dFdx(gAlt), hy = dFdy(gAlt); vec3 r1 = cross(sy, normal), r2 = cross(normal, sx); float de = dot(sx, r1); vec3 gr = sign(de) * (hx * r1 + hy * r2); float lim = abs(de) / max(length(gr), 1e-9), sfu = 1. - smoothstep(.015, .09, max(length(sx), length(sy))); vec3 nn = abs(de) * normal - gr * min(1., lim * .9) * sfu; if (dot(nn, nn) > 1e-20 && sfu > 0.) normal = normalize(nn); }
#endif
        vec3 nMondo = inverseTransformDirection(normal, viewMatrix);
        if (uNeve > 0.) { float nv = smoothstep(.45, .8, nMondo.y) * smoothstep(1. - uNeve * 1.15, 1.02 - uNeve * .75, .25 + .75 * fb(vW.xz * .7)); diffuseColor.rgb = mix(diffuseColor.rgb, vec3(.86, .89, .94), nv); roughnessFactor = mix(roughnessFactor, .8, nv); }`)
      .replace('#include <emissivemap_fragment>', 'totalEmissiveRadiance += gEmi;')
      .replace('#include <lights_physical_fragment>', '#include <lights_physical_fragment>\nmaterial.specularColor *= gSpec;')
      .replace('#include <aomap_fragment>', 'reflectedLight.indirectDiffuse *= gAo; reflectedLight.indirectSpecular *= gAo * gAo; reflectedLight.directDiffuse *= mix(1., gAo, .35);')
      .replace('#include <opaque_fragment>', `
#ifdef VETRO
        { float fr = pow(1. - clamp(abs(dot(normalize(vViewPosition), normal)), 0., 1.), 4.); diffuseColor.a = clamp(${(opz.opaco ?? 0.16).toFixed(3)} + .75 * fr + .5 * dot(reflectedLight.directSpecular, vec3(.33)), 0., .97); outgoingLight = reflectedLight.indirectSpecular * 1.4 / max(diffuseColor.a, .12) * (.3 + fr) + reflectedLight.directSpecular + diffuseColor.rgb * .06; }
#endif
#ifdef TAGLIO
        if (!gl_FrontFacing) { vec2 z = vec2(vW.x + vW.z, vW.y); float ht = .93 + .07 * step(.5, fract((z.x + z.y) * 2.2)); outgoingLight = (vM.z > .5 ? diffuseColor.rgb : uSezione) * (.62 + .25 * uEst) * ht; }
#endif
#include <opaque_fragment>`)
      .replace('#include <fog_fragment>', 'gl_FragColor.rgb = conNebbia(gl_FragColor.rgb, vW);');
  };
  m.customProgramCacheKey = () => 'luogo' + def + (opz.chiave || '') + (opz.opaco || '') + (opz.map ? 'm' : '');
  return m;
}
/** Ombra coerente con lo spaccato: la parte tolta non fa ombra. */
export function ombraTaglio(U) {
  const m = new THREE.MeshDepthMaterial({ depthPacking: THREE.RGBADepthPacking, side: THREE.DoubleSide });
  m.onBeforeCompile = (s) => { s.uniforms.uTaglio = U.uTaglio;
    s.vertexShader = s.vertexShader.replace('#include <common>', '#include <common>\nvarying vec3 vWo;').replace('#include <project_vertex>', '#include <project_vertex>\nvWo = (modelMatrix *\n#ifdef USE_INSTANCING\ninstanceMatrix *\n#endif\nvec4(transformed, 1.)).xyz;');
    s.fragmentShader = s.fragmentShader.replace('#include <common>', '#include <common>\nvarying vec3 vWo; uniform vec4 uTaglio;').replace('#include <clipping_planes_fragment>', 'if (dot(vWo, uTaglio.xyz) > uTaglio.w) discard;'); };
  m.customProgramCacheKey = () => 'luogo-ombra-taglio'; return m;
}
