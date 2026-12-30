// Le azioni che si vedono fra una o due cose vere (AzioneVisibile.swift): chi agisce, che cosa cambia, il contatto. Ogni scena ha un prima, un mentre e un dopo; a meta' l'azione si vede gia'.
// p.a = la cosa che cambia, p.da = chi agisce o il posto, p.cosa = quello che non ha una forma sua (aria, acqua, calore): lo disegna il motore, del suo colore. Nessuna scritta, niente facce. Vale per qualunque argomento.
import { THREE, V, maglia, istanze } from './scienza-mat.js';
import { cala, pende } from './cs-appoggio.js';
const c01 = (x) => Math.min(1, Math.max(0, x)), lerp = (a, b, k) => a + (b - a) * k, s01 = (x) => { x = c01(x); return x * x * (3 - 2 * x); }, fase = (k, a, b) => s01((k - a) / (b - a)), TAU = Math.PI * 2, RIQ = [0, 0, 3.2, 3.75];
/** Il piano su cui poggiano le cose: lo stesso di scena-posti.js. */
export const TERRA = -1.75;
const piega = (s) => (s || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
/** Di che cosa e' fatto quello che non ha una forma: [parole, come si muove, colore]. */
const MATERIE = [
  [/inchiostr/, 'liquido', '#1b2350'], [/sangue/, 'liquido', '#d0202c'], [/oli[oi]|benzina|miele/, 'liquido', '#e8a92c'], [/latte|schium/, 'liquido', '#f6f1e6'], [/lava|magma/, 'fuoco', '#ff5a1a'], [/fang/, 'liquido', '#8a5a34'], [/coll[ae]|cera/, 'liquido', '#f0cf6a'], [/vernice/, 'liquido', '#e0452f'], [/acqu|liquid|pioggia/, 'liquido', '#2f9df4'],
  [/scoppi|esplos|fuoco|fiamm/, 'fuoco', '#ff8a1c'], [/calor|energia|corrente|elettr|scintill|luce/, 'fuoco', '#ffb01f'], [/miscel/, 'gas', '#58cfb4'], [/vapor/, 'gas', '#eaf4fb'], [/fum|scarico|anidride/, 'gas', '#77808c'], [/gas|azoto|idrogeno/, 'gas', '#b38be0'], [/aria|vent|ossigeno/, 'gas', '#8fd0ff'],
  [/sabbi|zucchero|\bsal[ei]\b|polver/, 'grani', '#e6c27a'],
];
export const materiaDi = (nome) => { const f = piega(nome), m = MATERIE.find(([re]) => re.test(f)); return m ? { modo: m[1], c: m[2] } : { modo: 'gas', c: '#8fd0ff' }; };

/** Gli attrezzi delle scene: sbuffi e gocce, frecce, lampi, ombre a terra. */
function banco(P, K, p) {
  const { ctx } = P, piano = () => new THREE.PlaneGeometry(1, 1), D = Array.from({ length: 64 }, () => [ctx.rnd(), ctx.rnd(), ctx.rnd(), ctx.rnd()]);
  const B = {
    /** Molte particelle; dove(i, r) -> [x, y, z, grandezza 0..1]. Gas e fuoco sono sbuffi morbidi, i liquidi gocce lucide, il resto grani. */
    nube(nome, n = 34, r = 0.34) {
      const { modo, c } = typeof nome === 'object' ? nome : materiaDi(nome), morbido = modo === 'gas' || modo === 'fuoco', uC = { value: new THREE.Color(c) };
      const mat = morbido ? ctx.M({ c: '#ffffff', alfa: 1, r: 1, env: 0, spec: 0, lati: 2, u: { uC }, glsl: `float d=length(vU-.5)*2.;float n=fbm(vec3(vU*3.,vP.z));alfa=smoothstep(1.,.25,d+n*.35)*${modo === 'gas' ? '.62' : '.8'};col=uC*(.75+.45*smoothstep(1.,0.,length(vU-vec2(.38,.66))*1.6));luce=${modo === 'fuoco' ? 'mix(uC,vec3(1.,.86,.42),smoothstep(.75,.05,d))*.75' : 'uC*.22'};` })
        : ctx.M({ c, r: modo === 'liquido' ? 0.12 : 0.8, spec: modo === 'liquido' ? 0.8 : 0.2, env: modo === 'liquido' ? 0.7 : 0.2, glsl: 'luce=col*.16;' });
      const m = istanze(morbido ? piano() : new THREE.SphereGeometry(0.5, 14, 10), mat, n, () => {}, { colori: false, cast: false, riceve: false, ordine: morbido ? 5 : 0 }); P.add(m, 'n');
      const R = morbido ? r * 2.3 : modo === 'liquido' ? r * 0.72 : r * 0.36;
      return (dove, forza = 1) => { m.visible = forza > 0.01; if (m.visible) m.userData.poni((i, o) => { const [x, y, z, g = 1] = dove(i, D[i % 64], n); o.position.set(x, y, z); o.scale.setScalar(Math.max(1e-4, R * g * forza * (0.65 + 0.7 * D[(i * 7) % 64][3]))); if (morbido) o.rotation.z = D[i % 64][2] * TAU; else if (modo === 'liquido') o.scale.y *= 1.18; }, false); };
    },
    /** Una freccia piena, dello stesso colore in tutto il video: da dove a dove va la cosa. */
    freccia(curva, r = 0.085) {
      const c = curva.getPoint ? curva : new THREE.CatmullRomCurve3(curva), mat = ctx.M({ c: ctx.tintaHex || '#ff8a1c', r: 0.45, spec: 0.3, env: 0.2, glsl: 'luce=col*.42;' }), g = new THREE.TubeGeometry(c, 60, r, 10), m = P.add(maglia(g, mat, { cast: false }), 'f'), q = P.add(maglia(new THREE.ConeGeometry(r * 2.9, r * 5.2, 24), mat, { cast: false }), 'f'), su = V(0, 1, 0);
      return (u) => { m.visible = q.visible = u > 0.04; if (!m.visible) return; g.setDrawRange(0, Math.floor(60 * u) * 60); const e = Math.max(0.02, Math.min(1, u)); c.getPoint(e, q.position); q.quaternion.setFromUnitVectors(su, c.getTangent(e)); q.scale.setScalar(Math.min(1, u * 3)); };
    },
    /** Il colpo: raggi corti attorno al punto di contatto. */
    lampo(n = 9, c = '#ffd23c') { const m = istanze(new THREE.ConeGeometry(0.07, 0.42, 6).translate(0, 0.21, 0), ctx.M({ c, r: 0.5, glsl: 'luce=col*.8;' }), n, () => {}, { colori: false, cast: false, riceve: false }); P.add(m, 'l'); return (u, x, y, z = 1) => { m.visible = u > 0.01 && u < 0.99; if (m.visible) m.userData.poni((i, o) => { const a = (i / n) * TAU + 0.3, r = 0.22 + 0.5 * u; o.position.set(x + Math.cos(a) * r, y + Math.sin(a) * r, z); o.rotation.z = a - Math.PI / 2; o.scale.setScalar(1.15 * Math.sin(Math.PI * c01(u)) + 0.02); }, false); }; },
    /** Ombra di contatto sul piano: stretta e scura se la cosa tocca, larga e leggera se e' in aria. */
    ombra(q) { const uF = { value: 0.6 }, m = P.add(maglia(piano(), ctx.M({ c: '#000000', alfa: 1, r: 1, env: 0, spec: 0, u: { uF }, glsl: 'float d=length(vU-.5)*2.;col=vec3(.03,.03,.05);luce=vec3(0.);alfa=smoothstep(1.,.15,d)*uF;' }), { cast: false, riceve: false, ordine: 1 }), 's'); if (q.q.ombra) q.q.ombra.visible = false; return (via) => { if (via) { m.visible = false; return; } const h = Math.max(0, B.piede(q) - TERRA); m.visible = q.visible; m.position.set(q.position.x + 0.05, TERRA + 0.1, q.position.z - 0.1); m.scale.set(q.w * q.scale.x * q.corpo.scale.x * (1.12 + 0.2 * h), 0.56, 1); uF.value = 0.85 / (1 + 1.1 * h); }; },
    piede: (q) => q.position.y + q.y1 - (0.5 - fondo(q)) * q.h * q.scale.y * q.corpo.scale.y,
    /** La cosa in piedi sul piano, o a una quota. */
    in(q, x, quota = 0) { q.position.x = x; q.position.y = TERRA + quota - q.y1 + (0.5 - fondo(q)) * q.h * q.corpo.scale.y; return q; },
    /** Schiacciata o allargata, sempre coi piedi dov'erano. */
    forma(q, sx, sy) { q.corpo.scale.set(sx, sy, 1); q.corpo.position.y = q.y1; },
    metti(nome, w, h, z = 0, o) { const q = K.metti(nome, 0, 0, z, w, h, o); q.vivo(0, 0); q.acceso(0); B.O.push(q); q.ombraTerra = B.ombra(q); return q; },
    /** Colora la cosa: tutta, o dal basso fino a `liv`. */
    tinge(q, c, quanto, liv = 1, luce = 0) { const U = q.U; if (!q.q.dati.u) { /* non e' una foto: si accende */ q.livello(liv); q.U.uK.value = Math.min(1, quanto * 1.3); return; } U.uCo.value.set(c); U.uMi.value = quanto; U.uEm.value = luce; const b = q.q.box; U.uLq.value = liv >= 1 ? 1e3 : b.min.y + (b.max.y - b.min.y) * liv; },
    O: [], p,
  };
  return B;
}
/** Due cose una accanto all'altra che stanno nel riquadro: quanto larga puo' essere ognuna. */
const fianco = 1.72;

const SCENE = {
  solleva(B, p, K, su = true) {
    const y0 = su ? 0 : 1.75, y1 = su ? 1.75 : 0;
    if (p.voci?.length) { // uno sale e l'altro scende
      const A = B.metti(p.a, 1.8, 1.9), Z = B.metti(p.voci[0], 1.8, 1.9), f = B.freccia([V(-1.55, su ? -1.2 : 1.4, 0.8), V(-1.55, su ? 1.4 : -1.2, 0.8)]), g = B.freccia([V(1.55, su ? 1.4 : -1.2, 0.8), V(1.55, su ? -1.2 : 1.4, 0.8)]);
      return (k) => { const u = fase(k, 0.08, 0.85); B.in(A, -0.8, lerp(y0 + 0.02, y1, u)); B.in(Z, 0.8, lerp(y1, y0 + 0.02, u)); f(fase(k, 0.05, 0.4)); g(fase(k, 0.05, 0.4)); };
    }
    if (p.verso === 'alterna') { /* su e giu', piu' volte */ const Z = B.metti(p.a, 2.6, 2.1, 0.1), f = B.freccia([V(1.5, -0.1, 0.9), V(1.5, 1.6, 0.9)]), g = B.freccia([V(1.5, -0.1, 0.9), V(1.5, -1.6, 0.9)]); return (k) => { B.in(Z, 0, 0.85 - 0.85 * Math.cos(k * Math.PI * 5)); f(fase(k, 0.02, 0.2)); g(fase(k, 0.02, 0.2)); }; }
    if (su && p.da) { // chi solleva sta sotto e porta su la cosa
      const A = B.metti(p.da, 3.0, 1.75), Z = B.metti(p.a, 2.5, 1.75, 0.1), an = 0.6 * pende(sag(A), sag(Z)), f = B.freccia([V(1.55, -1.3, 0.9), V(1.55, 1.2, 0.9)]); if (an) Z.ruota(an);
      return (k) => { const u = fase(k, 0.1, 0.72); B.in(A, 0, 0.85 * u); Z.position.x = 0; Z.position.y = sopra(A, Z); f(fase(k, 0.05, 0.4)); };
    }
    if (p.da) { // chi spinge giu' sta sopra
      const Z = B.metti(p.a, 2.6, 1.8), A = B.metti(p.da, 2.2, 1.6, 0.05), f = B.freccia([V(1.55, 1.3, 0.9), V(1.55, -1.2, 0.9)]);
      return (k) => { const u = fase(k, 0.1, 0.72), giu = lerp(0.95, 0, u); B.in(Z, 0, giu); A.position.x = 0; A.position.y = sopra(Z, A); f(fase(k, 0.05, 0.4)); };
    }
    const Z = B.metti(p.a, 2.7, 2.3, 0.1), m = p.cosa ? B.nube(p.cosa, 34, 0.42) : null, f = B.freccia([V(1.55, su ? -1.3 : 1.5, 0.9), V(1.55, su ? 1.5 : -1.3, 0.9)]), S = m && materiaDi(p.cosa).modo === 'fuoco' ? B.lampo(11) : null;
    return (k, t) => { const u = fase(k, 0.08, 0.78), q = lerp(y0, y1 * 1, u); B.in(Z, 0, q); f(fase(k, 0.05, 0.4)); const piano = su ? TERRA : TERRA + 1.75 + Z.h * 0.9; S?.(c01((k - 0.02) / 0.3), 0, piano, 1.1);
      m?.((i, r) => { /* la materia sta fra la cosa e il punto da cui la spinge, e riempie lo spazio che si apre */ const bordo = su ? B.piede(Z) : B.piede(Z) + Z.h, alto = su ? Math.max(0.12, bordo - TERRA) : Math.max(0.12, 2.15 - bordo); return [(r[0] - 0.5) * Z.w * 0.95, su ? TERRA + r[1] * alto : bordo + r[1] * alto, 0.15 + r[2] * 0.5, 0.6 + 0.4 * Math.sin(t * 3 + i)]; }, fase(k, 0, 0.18)); };
  },
  abbassa: (B, p, K) => SCENE.solleva(B, p, K, false),
  spinge(B, p) {
    const Z = B.metti(p.a, p.da ? fianco : 2.3, p.da ? 2.2 : 2.5, 0.1), A = p.da ? B.metti(p.da, 1.5, 2.1) : null, m = p.cosa ? B.nube(p.cosa, 30, 0.34) : null, y = TERRA + Z.h + 0.3, f = B.freccia([V(-0.6, Math.min(1.75, y), 0.6), V(1.35, Math.min(1.75, y), 0.6)]), d = A ? tocca(A, Z) : 0;
    return (k, t) => { const u = fase(k, 0.18, 0.75), x = A ? lerp(0.35, 1.0, u) : lerp(-0.35, 0.6, u), arriva = fase(k, 0, 0.18); B.in(Z, x); Z.ruota(-0.07 * Math.sin(Math.PI * c01(u * 1.3)) * (u < 1 ? 1 : 0)); if (A) B.in(A, x - d - 0.45 * (1 - arriva)); f(fase(k, 0.12, 0.45)); m?.((i, r) => { const s = (r[0] + t * 0.55) % 1; return [lerp(-2.0, x - Z.w * 0.4, s), TERRA + 0.25 + r[1] * Math.max(0.8, Z.h - 0.3), 0.3, Math.sin(Math.PI * s)]; }, arriva); };
  },
  tira(B, p) {
    const A = p.da ? B.metti(p.da, fianco, 2.3) : null, Z = B.metti(p.a, A ? 1.75 : 2.3, 2.3, 0.1), d = A ? tocca(A, Z) : 0, y = Math.min(1.8, TERRA + Math.max(A?.h || 0, Z.h) + 0.32), f = B.freccia([V(1.55, y, 0.6), V(-0.4, y, 0.6)]);
    return (k) => { const u = fase(k, 0.12, 0.72), xa = -0.98; if (A) B.in(A, xa); B.in(Z, A ? lerp(1.08, xa + d, u) : lerp(0.7, -0.6, u)); Z.ruota(0.07 * Math.sin(Math.PI * u)); f(fase(k, 0.06, 0.42)); };
  },
  respinge(B, p) {
    const A = B.metti(p.da, fianco, 2.3), Z = B.metti(p.a, 1.75, 2.3, 0.1), d = tocca(A, Z), y = Math.min(1.8, TERRA + Math.max(A.h, Z.h) + 0.32), f = B.freccia([V(-0.6, y, 0.6), V(1.6, y, 0.6)]);
    return (k) => { const u = fase(k, 0.12, 0.7); B.in(A, -1.0); B.in(Z, lerp(-1.0 + d, 1.3, u)); Z.ruota(-0.08 * Math.sin(Math.PI * u)); f(fase(k, 0.08, 0.42)); };
  },
  /** Chi aspira scendendo o butta fuori salendo: la materia sta nello spazio che la cosa apre o chiude sopra (o sotto) di se', ed entra o esce da li'. Non passa attraverso la cosa. */
  pompa(B, p, dentro) {
    const giu = p.verso === 'giu', sopra = giu === dentro /* lo spazio che cresce quando aspira, o che cala quando butta fuori */, A = B.metti(p.da, 2.5, 1.85, 0.05), m = B.nube(p.cosa, 46, 0.3), corsa = 1.45, f = B.freccia(giu ? [V(1.55, 1.3, 0.9), V(1.55, -1.3, 0.9)] : [V(1.55, -1.3, 0.9), V(1.55, 1.3, 0.9)]), w = Math.max(1.3, A.w * 0.9);
    return (k, t) => { const u = fase(k, 0.08, 0.78), q = corsa * (giu ? 1 - u : u); B.in(A, 0, q); f(fase(k, 0.05, 0.4)); const base = B.piede(A), a0 = sopra ? base + A.h * 0.94 : TERRA, a1 = sopra ? TERRA + corsa + A.h + 0.35 : base, alto = Math.max(0.12, a1 - a0), bocca = sopra ? a1 : TERRA + 0.3;
      m((i, r) => { const s = (r[0] + t * 0.45) % 1, e = dentro ? s : 1 - s /* quanto e' gia' dentro lo spazio */, x1 = (r[1] - 0.5) * w, y1 = a0 + 0.1 + r[2] * Math.max(0.05, alto - 0.2); /* i due terzi stanno nello spazio, gli altri arrivano o se ne vanno di lato */ if (i % 3) return [x1 + 0.03 * Math.sin(t * 4 + i), y1, 0.1 + r[2] * 0.4, dentro ? fase(k, 0.05 + 0.3 * r[0], 0.3 + 0.4 * r[0]) : 1 - 0.75 * fase(k, 0.1 + 0.5 * r[0], 0.35 + 0.6 * r[0])]; return [lerp(-1.95, x1 * 0.6 - 0.2, e), lerp(bocca + 0.1 + (r[2] - 0.5) * 0.35, y1, e * e), 0.5, Math.min(1, s * 6, (1 - s) * 4)]; }, dentro ? fase(k, 0, 0.12) : 1); };
  },
  entra(B, p, K, verso = 1) {
    if (!p.a && p.verso) return SCENE.pompa(B, p, verso > 0);
    const A = B.metti(p.da, 3.0, 2.9, -0.35), h = TERRA + A.h * 0.55, X = verso > 0 ? -1.5 : 1.45, c = new THREE.CatmullRomCurve3([V(X, 1.95, 0.7), V(X * 0.72, 1.35, 0.75), V(X * 0.25, h + 0.35, 0.6), V(0, h, 0.35)]);
    if (p.a) { const Z = B.metti(p.a, 1.45, 1.35, 0.5), f = B.freccia([V(X * 1.12, 1.05, 0.9), V(X * 0.75, h + 0.1, 0.95)]), c2 = [V(X * 0.72, TERRA + Z.h / 2 - Z.y1, 0.75), V(0, TERRA + Math.max(Z.h / 2, A.h * 0.36), 0.3)];
      return (k) => { const u = fase(k, 0.1, 0.8), e = verso > 0 ? u : 1 - u; B.in(A, 0.35 * -Math.sign(X)); Z.position.lerpVectors(c2[0], c2[1], e); Z.position.x += 0.35 * -Math.sign(X) * e; Z.position.y += 0.35 * Math.sin(Math.PI * e); /* entra davvero: la parte che ha passato il bordo non si vede piu' */ const s = lerp(1, 0.45, s01(e * 1.05)); Z.scale.setScalar(s); Z.sciolto(0); Z.visible = e < 0.985; f(verso > 0 ? fase(k, 0.05, 0.35) : 0); if (Z.visible === false) Z.ombraTerra(); }; }
    const m = B.nube(p.cosa, 42, 0.3), col = materiaDi(p.cosa).c, f = B.freccia(verso > 0 ? [V(X * 1.15, 1.2, 1), V(X * 0.62, h + 0.35, 1)] : [V(X * 0.62, h + 0.35, 1), V(X * 1.15, 1.3, 1)]);
    return (k, t) => { const u = fase(k, 0.04, 0.55), piena = fase(k, 0.15, 0.85); B.in(A, 0); B.tinge(A, col, 0.42 * (verso > 0 ? piena : 1 - piena), verso > 0 ? piena * 0.75 : 0.75 * (1 - piena * 0.85)); f(fase(k, 0.05, 0.3));
      m((i, r) => { const s = (r[0] + t * 0.3) % 1, q = c.getPoint(verso > 0 ? s : 1 - s), largo = lerp(0.42, 0.12, verso > 0 ? s : 1 - s); return [q.x + (r[1] - 0.5) * 2 * largo, q.y + (r[2] - 0.5) * 2 * largo, q.z, (s < u * 1.6 ? 1 : 0) * Math.min(1, s * 6, (1 - s) * 4)]; }, 1); };
  },
  fuori: (B, p, K) => SCENE.entra(B, p, K, -1),
  comprime(B, p, K) {
    if (!p.a) { // quello che non ha forma, chiuso fra chi preme e un fondo: meno posto, piu' fitto e piu' scuro
      const su = p.verso === 'su', A = B.metti(p.da, 2.5, 1.95, 0.05), m = B.nube(p.cosa, 46, 0.3), L = K.lastra(3.1, 0.2, 0.8), f = B.freccia(su ? [V(1.55, -1.4, 0.9), V(1.55, 0.5, 0.9)] : [V(1.55, 1.7, 0.9), V(1.55, -0.3, 0.9)]), alto = TERRA + A.h + 1.75; L.position.set(0, su ? Math.min(2.1, alto) + 0.1 : TERRA - 0.06, -0.1);
      return (k, t) => { const u = fase(k, 0.08, 0.75), spazio = lerp(Math.min(1.75, 2.1 - TERRA - A.h), 0.5, u), tetto = su ? Math.min(2.1, alto) : 0; if (su) B.in(A, 0, tetto - TERRA - A.h - spazio); else B.in(A, 0, spazio); const y0 = su ? tetto - spazio : TERRA; f(fase(k, 0.05, 0.4)); const w = Math.max(A.w * 0.94, 1.4); m((i, r) => [(r[0] - 0.5) * w * (1 + 0.02 * Math.sin(t * 5 + i)), y0 + 0.12 + r[1] * Math.max(0.05, spazio - 0.24), 0.1 + r[2] * 0.4, lerp(1, 0.78, u)], 1); }; }
    if (p.da) { const Z = B.metti(p.a, 2.6, 1.7), A = B.metti(p.da, 2.4, 1.8, 0.1), f = B.freccia([V(1.55, 1.7, 0.9), V(1.55, -0.4, 0.9)]); return (k) => { const v = fase(k, 0, 0.2), u = fase(k, 0.18, 0.7); B.forma(Z, 1 + 0.18 * u, 1 - 0.4 * u); B.in(Z, 0); A.position.x = 0; A.position.y = sopra(Z, A) + 0.5 * (1 - v); f(fase(k, 0.05, 0.4)); }; }
    const Z = B.metti(p.a, 2.4, 2.6), y = TERRA + Z.h / 2, f = [-1, 1].map((s) => B.freccia([V(s * 1.65, y, 0.9), V(s * 0.95, y, 0.9)])), m = p.cosa ? B.nube(p.cosa, 26, 0.26) : null;
    return (k, t) => { const u = fase(k, 0.1, 0.7); B.forma(Z, 1 - 0.38 * u, 1 + 0.06 * u); B.in(Z, 0); f.forEach((g) => g(fase(k, 0.04, 0.35))); m?.((i, r) => { const a = r[0] * TAU, d = lerp(2, 1.2, (r[1] + t * 0.4) % 1); return [Math.cos(a) * d, y + Math.sin(a) * d, 0.3, 0.8]; }, fase(k, 0, 0.2)); };
  },
  allarga(B, p) {
    const Z = B.metti(p.a || p.da, 2.9, 3.0), y = TERRA + Z.h * 0.45, f = [-1, 1].map((s) => B.freccia([V(s * 1.0, y, 0.9), V(s * 1.6, y, 0.9)])), m = p.cosa ? B.nube(p.cosa, 30, 0.26) : null, A = p.a && p.da ? B.metti(p.da, 1.2, 1.2, 0.6) : null;
    return (k, t) => { const u = fase(k, 0.1, 0.75), s = lerp(0.6, 1, u); B.forma(Z, s, s); B.in(Z, 0); if (A) B.in(A, -1.3); f.forEach((g) => g(fase(k, 0.08, 0.4))); m?.((i, r) => { const a = r[0] * TAU, d = Math.sqrt(r[1]) * 0.42 * s; return [Math.cos(a) * d * Z.w, TERRA + Z.h * s * 0.5 + Math.sin(a) * d * Z.h, 0.5, 0.7 + 0.3 * Math.sin(t * 2 + i)]; }, fase(k, 0.05, 0.3)); };
  },
  scoppia(B, p, K) {
    if (!p.a && !p.da) { /* solo quello che scoppia: il gas fermo, la scintilla, lo scoppio che si allarga */ const m = B.nube(p.cosa, 46, 0.4), F = B.nube({ modo: 'fuoco', c: '#ff6a10' }, 54, 0.5), S = B.lampo(7, '#fff2b0'), L = B.lampo(12), y = -0.15;
      return (k) => { const u = fase(k, 0.24, 0.66), q = 0.25 + 1.2 * (1 - (1 - u) ** 3), via = fase(k, 0.24, 0.42); m((i, r) => { const a = r[0] * TAU, d = Math.sqrt(r[1]) * 1.1; return [Math.cos(a) * d * 1.15, y + Math.sin(a) * d * 0.85, 0.3, 1]; }, 1 - via); S(c01((k - 0.06) / 0.2), 0, y, 1); F((i, r) => { const a = r[0] * TAU, d = Math.sqrt(r[1]) * q; return [Math.cos(a) * d * 1.05, y + Math.sin(a) * d, 0.5 + r[2] * 0.3, 0.55 + 0.6 * u]; }, fase(k, 0.24, 0.34)); L(c01((k - 0.24) / 0.5), 0, y, 1.3); }; }
    if (!p.a) { const A = B.metti(p.da, 2.5, 2.4, -0.2), m = B.nube(p.cosa, 30, 0.34), F = B.nube({ modo: 'fuoco', c: '#ff6a10' }, 44, 0.42), L = B.lampo(12), y = Math.min(1.25, TERRA + A.h + 0.55);
      return (k, t) => { const u = fase(k, 0.18, 0.6), q = 0.3 + 0.75 * (1 - (1 - u) ** 3); B.in(A, 0); const tremo = Math.sin(t * 60) * 0.03 * fase(k, 0.2, 0.3) * (1 - fase(k, 0.5, 0.8)); A.position.x += tremo; B.tinge(A, '#ff9a3c', 0.3 * Math.sin(Math.PI * c01(u)), 1, 0.4); m((i, r) => { const a = r[0] * TAU, d = Math.sqrt(r[1]) * 0.75; return [Math.cos(a) * d * 1.2, y + Math.sin(a) * d * 0.8, 0.4, 1]; }, 1 - fase(k, 0.16, 0.36)); F((i, r) => { const a = r[0] * TAU, d = Math.sqrt(r[1]) * q; return [Math.cos(a) * d * 1.15, y + Math.sin(a) * d, 0.5 + r[2] * 0.3, 0.6 + 0.5 * u]; }, fase(k, 0.16, 0.3)); L(c01((k - 0.16) / 0.55), 0, y, 1.2); }; }
    const X = [0, 1].map(() => B.metti(p.a, 2.9, 2.9, 0, { taglio: true, et: 0 })), A = p.da ? B.metti(p.da, 1.5, 1.4, 0.5) : null, S = K.schegge(26, 1.4), L = B.lampo(10); { const o = X[1].ombraTerra; X[1].ombraTerra = () => o(true); }
    return (k) => { const u = fase(k, 0.2, 0.62), y = TERRA + X[0].h / 2; if (A) { B.in(A, 0, lerp(X[0].h + 0.5, X[0].h * 0.72, fase(k, 0, 0.22))); } X.forEach((q, j) => { const s = j ? 1 : -1; B.in(q, s * 0.48 * u); q.ruota(-s * 0.22 * u); q.taglia([1, 0.12, 0], j ? 0 : null, j ? null : 0, 0.09); }); L(c01((k - 0.18) / 0.4), 0, y + 0.3, 1); S(c01((k - 0.2) / 0.75), y); };
  },
  divide(B, p) {
    const n = Math.min(4, p.quante || 2), X = Array.from({ length: n }, () => B.metti(p.a, 2.9 - 0.3 * (n - 2), 3.0, 0, { taglio: true, et: 0 })), alta = X[0].h > X[0].w * 1.25; X.forEach((q, j) => { if (j) { const o = q.ombraTerra; q.ombraTerra = () => o(true); } });
    const f = alta ? null : [-1, 1].map((s) => B.freccia([V(s * 0.2, 1.75, 0.6), V(s * 1.3, 1.75, 0.6)]));
    return (k) => { const u = fase(k, 0.12, 0.6); X.forEach((q, j) => { const c = j - (n - 1) / 2, h = q.q.box.getSize(V()), L = alta ? h.y : h.x; q.taglia(alta ? [0, 1, 0] : [1, 0, 0], j === 0 ? null : (j / n - 0.5) * L, j === n - 1 ? null : ((j + 1) / n - 0.5) * L); B.in(q, alta ? 0.12 * c * u : c * 0.62 * u * (2 / n), alta ? (j * 0.5) * u : 0); }); f?.forEach((g) => g(fase(k, 0.1, 0.4))); };
  },
  scalda(B, p, K, caldo = true) {
    const col = caldo ? '#ff5a1c' : '#62c4ff', due = p.a && p.da, Z = B.metti(p.a || p.da, due ? 2.0 : 2.8, due ? 2.3 : 2.9, 0.05), A = due ? B.metti(p.da, 1.5, 1.8) : null, m = B.nube(p.a && p.cosa ? p.cosa : { modo: caldo ? 'fuoco' : 'gas', c: caldo ? '#ff8a1c' : '#bfe6ff' }, 34, 0.32);
    return (k, t) => { const u = fase(k, 0.06, 0.7), x = A ? 0.85 : 0; B.in(Z, x); if (A) B.in(A, -1.1); B.tinge(Z, col, (caldo ? 0.72 : 0.62) * u, u >= 1 ? 1 : u * 1.05, caldo ? 0.35 : 0.05); m((i, r) => { const s = (r[0] + t * 0.45) % 1; if (A) return [lerp(-1.1 + A.w * 0.3, x - Z.w * 0.3, s), TERRA + lerp(A.h * 0.5, Z.h * 0.5, s) + (r[1] - 0.5) * lerp(0.5, 1.3, s), 0.5, Math.sin(Math.PI * s)]; return [x + (r[1] - 0.5) * Z.w * 1.05, caldo ? TERRA + s * (Z.h + 0.6) : TERRA + (1 - s) * (Z.h + 0.6), 0.4 * (r[2] > 0.5 ? 1 : -1), Math.sin(Math.PI * s) * 0.9]; }, fase(k, 0, 0.2)); };
  },
  raffredda: (B, p, K) => SCENE.scalda(B, p, K, false),
  attacca(B, p, K, stacca = false) {
    if (!p.da) { const Z = B.metti(p.a, 2.6, 2.4), f = B.freccia([V(1.65, -0.9, 0.8), V(1.65, 1.2, 0.8)]); return (k) => { const u = fase(k, 0.12, 0.7); B.in(Z, 0, 1.2 * u); Z.ruota(0.25 * u); f(fase(k, 0.08, 0.4)); }; }
    const A = B.metti(p.da, 3.3, 3.5, -0.25), Z = B.metti(p.a, 1.5, 1.4, 0.35), yc = TERRA + A.h * 0.55, L = stacca ? null : B.lampo(8);
    if (stacca) { const f = B.freccia([V(1.55, yc, 0.8), V(1.55, TERRA + 0.4, 0.8)]); return (k) => { const u = fase(k, 0.12, 0.8), y0 = TERRA + A.h * 0.78 - Z.h / 2; B.in(A, -0.25); B.in(Z, lerp(0.35, 1.0, u), lerp(y0 - TERRA, 0, u * u)); Z.ruota(0.5 * Math.sin(u * 5) * (1 - u)); f(fase(k, 0.08, 0.4)); }; }
    return (k, t) => { const u = fase(k, 0.04, 0.32), v = fase(k, 0.36, 0.5); B.in(A, 0); /* arriva, tocca, e poi prova a staccarsi ma resta li' */ const tiro = v * Math.max(0, Math.sin(t * 7)) * 0.1; Z.position.set(lerp(-1.35, 0.1, u) + tiro, lerp(TERRA + 0.7, yc, u) - Z.y1 + 0.35 * Math.sin(Math.PI * u) + tiro * 0.6, lerp(0.9, 0.3, u)); Z.ruota(0.12 * v * Math.sin(t * 7)); L(c01((k - 0.28) / 0.3), 0.1, yc, 0.9); };
  },
  stacca: (B, p, K) => SCENE.attacca(B, p, K, true),
  urta(B, p) {
    const Z = B.metti(p.a, 2.6, 3.0), A = B.metti(p.da, 1.55, 1.6, 0.35), L = B.lampo(11), xz = 0.62, pt = xz - Z.w * 0.3, y = Math.min(TERRA + Z.h * 0.55, 0.4);
    return (k, t) => { const u = c01((k - 0.02) / 0.3), v = fase(k, 0.32, 0.6), botta = Math.exp(-Math.max(0, k - 0.32) * 9) * (k > 0.32 ? 1 : 0); B.in(Z, xz + 0.12 * botta); Z.ruota(-0.12 * botta * Math.cos(Math.max(0, k - 0.32) * 40)); A.position.set(lerp(-1.9, pt - A.w * 0.3, u * u) - 0.12 * v, y - A.y1, 0.4); A.corpo.scale.set(1 - 0.22 * botta, 1 + 0.12 * botta, 1); L(c01((k - 0.3) / 0.4), pt, y, 1.1); };
  },
  preme(B, p) {
    if (!p.da) { const Z = B.metti(p.a, 2.9, 2.9), f = B.freccia([V(1.5, 1.75, 1.4), V(0.45, 0.45, 0.9)], 0.11), L = B.lampo(10); return (k) => { const u = Math.sin(Math.PI * c01((k - 0.12) / 0.6)) ** 0.5; B.forma(Z, 1 - 0.09 * u, 1 - 0.09 * u); B.in(Z, 0, 0.12); B.tinge(Z, '#ffc84a', 0.32 * u, 1, 0.5); f(fase(k, 0.02, 0.25)); L(c01((k - 0.2) / 0.5), 0, TERRA + Z.h * 0.55, 1.1); }; }
    const A = B.metti(p.da, 3.1, 1.9), Z = B.metti(p.a, 2.7, 1.7, 0.12), f = [-1.1, 1.1].map((x) => B.freccia([V(x, 2.1, 0.9), V(x, 1.05, 0.9)])), an = 0.6 * pende(sag(A), sag(Z)); if (an) Z.ruota(an);
    return (k) => { const v = fase(k, 0.02, 0.28), u = fase(k, 0.28, 0.5) - 0.6 * fase(k, 0.8, 1); B.in(A, 0); B.forma(Z, 1 + 0.05 * u, 1 - 0.14 * u); Z.position.x = 0; Z.position.y = sopra(A, Z) + 0.75 * (1 - v) - 0.06 * u - (Z.h / 2) * 0.14 * u; f.forEach((g) => g(fase(k, 0.02, 0.3))); };
  },
  gira(B, p) {
    const A = p.da ? B.metti(p.da, 1.9, 1.6) : null, Z = B.metti(p.a, A ? 2.4 : 2.7, A ? 2.1 : 2.7, 0.1), tondo = Z.w / Z.h > 0.66 && Z.w / Z.h < 1.4, r = Math.max(Z.w, Z.h) / 2 + 0.22, m = p.cosa ? B.nube(p.cosa, 26, 0.26) : null;
    const xz = A ? 0.5 : 0, y = A ? 0.85 : 0, giro = tondo ? new THREE.CatmullRomCurve3(Array.from({ length: 13 }, (_, i) => { const a = 2.5 - i * 0.3; return V(xz + Math.cos(a) * r, y + Math.sin(a) * r, 0.7); })) : new THREE.CatmullRomCurve3(Array.from({ length: 13 }, (_, i) => { const a = 3.6 + i * 0.27; return V(xz + Math.cos(a) * (Z.w / 2 + 0.45), y + 0.15 + Math.sin(a) * 0.4, 0.5 - Math.sin(a) * 0.9); })), f = B.freccia(giro);
    const F = A ? K0(B, A, xz, y) : null;
    return (k, t) => { const an = 5.2 * c01((k - 0.06) / 0.94); if (A) B.in(A, -0.85); if (A) A.position.x += 0.012 * Math.sin(t * 40); Z.position.set(xz, y - Z.y1, 0.1); if (tondo) Z.ruota(-an); else { Z.volto(0.75 * Math.sin(an * 1.2)); Z.ruota(0); } if (!A) { const dy = tondo ? 0 : TERRA + Z.h / 2 - y; Z.position.y += dy; } F?.(); f(fase(k, 0.05, 0.4)); m?.((i, q) => { const s = (q[0] + t * 0.5) % 1; return [lerp(-2, xz - r * 0.5, s), y + (q[1] - 0.2) * r, 0.5, Math.sin(Math.PI * s)]; }, fase(k, 0, 0.2)); };
  },
  ferma(B, p, K) {
    const A = B.metti(p.da, 1.65, 2.3), Z = B.metti(p.a, 1.8, 2.3, 0.1), X = K.segno(false, 0.42), L = B.lampo(8), d = tocca(Z, A), y = Math.min(1.75, TERRA + Math.max(A.h, Z.h) + 0.35), f = B.freccia([V(-1.4, y, 0.6), V(-0.3, y, 0.6)]); X.position.set(0.15, y, 0.7);
    return (k) => { const u = c01((k - 0.02) / 0.3), v = Math.max(0, k - 0.32), xa = 1.02; B.in(A, xa); /* ci prova due volte e non passa */ const x1 = xa - d, x = lerp(-1.05, x1, u * u) - (v ? 0.22 * Math.abs(Math.sin(v * 9)) * Math.exp(-v * 3.5) : 0); B.in(Z, x); A.ruota(-0.05 * Math.exp(-v * 9) * (v ? 1 : 0)); L(c01((k - 0.3) / 0.3), x1 + Z.w * 0.45, TERRA + Math.min(A.h, Z.h) * 0.6, 1); f(fase(k, 0, 0.28)); X.nasce(fase(k, 0.34, 0.46)); };
  },
  apre(B, p, K, chiude = false) {
    const A = p.da ? B.metti(p.da, 2.0, 1.9, 0.5) : null, Z = B.metti(p.a, A ? 2.8 : 2.9, 3.2), m = p.cosa ? B.nube(p.cosa, 28, 0.28) : null, x = A ? 0.55 : 0, c = new THREE.CatmullRomCurve3(Array.from({ length: 9 }, (_, i) => { const a = chiude ? 0.2 + (1 - i / 8) * 1.1 : 0.2 + (i / 8) * 1.1; return V(x - Z.w / 2 + Math.cos(a) * (Z.w + 0.15), TERRA + 0.35, 0.6 + Math.sin(a) * 0.3); })), f = B.freccia(c);
    return (k, t) => { const u = fase(k, 0.12, 0.7), e = chiude ? 1 - u : u; B.in(Z, x); if (A) B.in(A, lerp(-1.6, -1.1, fase(k, 0, 0.25))); if (Z.apre) Z.apri(e); else { /* gira sul suo lato, come un battente */ const an = 0.95 * e; Z.volto(an); Z.position.x = x - (Z.w / 2) * (1 - Math.cos(an)); Z.position.z = (Z.w / 2) * Math.sin(an) * 0.8; } f(fase(k, 0.08, 0.4)); m?.((i, r) => { const s = (r[0] + t * 0.45) % 1; return [lerp(-2.1, x, s), TERRA + 0.3 + r[1] * 2, 0.6, Math.sin(Math.PI * s)]; }, fase(k, 0, 0.2)); };
  },
  chiude: (B, p, K) => SCENE.apre(B, p, K, true),
  riempie(B, p, K, vuota = false) {
    const Z = B.metti(p.a, 3.0, 2.7), M = materiaDi(p.cosa), m = B.nube(p.cosa, 36, 0.27), cima = TERRA + Z.h, L = M.modo === 'liquido' ? 0.72 : 0.55;
    return (k, t) => { const u = fase(k, 0.08, 0.85), liv = vuota ? 1 - u : u; B.in(Z, 0); B.tinge(Z, M.c, L * Math.min(1, liv * 6), Math.min(0.92, liv * 0.92), 0.12); m((i, r) => { const s = (r[0] + t * 0.8) % 1; return vuota ? [(r[1] - 0.5) * 0.7 + Z.w * 0.3 + s * 0.7, lerp(TERRA + 0.7, TERRA + 0.05, s), 0.7, Math.sin(Math.PI * s)] : [(r[1] - 0.5) * 0.34, lerp(2.2, cima - 0.25, s), 0.45, Math.min(1, (1 - s) * 5)]; }, 1 - fase(k, 0.85, 1)); };
  },
  svuota: (B, p, K) => SCENE.riempie(B, p, K, true),
  bagna(B, p) {
    const Z = B.metti(p.a, 3.2, 2.5), M = materiaDi(p.cosa || 'acqua'), m = B.nube(p.cosa || 'acqua', 48, 0.26), cima = TERRA + Z.h;
    return (k, t) => { const u = fase(k, 0.1, 0.75); B.in(Z, 0); B.tinge(Z, M.c, 0.5 * u); m((i, r) => { const s = (r[0] + t * 0.9) % 1; return i % 3 ? [(r[1] - 0.5) * Z.w * 0.95, lerp(2.25, cima - r[2] * 0.5, s), 0.4, s > 0.02 ? 1 : 0] : [(r[1] - 0.5) * Z.w * 0.8, TERRA + 0.2 + r[2] * Z.h * 0.7, 0.42, u * 0.8]; }, fase(k, 0, 0.12)); };
  },
  trasferisce(B, p) {
    const A = B.metti(p.da, 2.3, 1.75), Z = B.metti(p.a, 2.3, 1.75, 0.1), M = materiaDi(p.cosa), m = B.nube(p.cosa, 40, 0.22), f = B.freccia([V(-1.55, 0.35, 0.8), V(-1.2, 1.15, 0.8), V(-0.55, 1.45, 0.8)]), yz = 0.35;
    return (k, t) => { const u = fase(k, 0.08, 0.8); B.in(A, -0.72); Z.position.set(0.72, yz + Z.h / 2 - Z.y1 + 0.0, 0.1); B.tinge(A, M.c, 0.72 * (1 - u * 0.85)); B.tinge(Z, M.c, 0.72 * u, u >= 1 ? 1 : 0.05 + u); f(fase(k, 0.05, 0.4)); m((i, r) => { const s = (r[0] + t * 0.45) % 1; return [lerp(-0.72, 0.72, s) + (r[1] - 0.5) * 1.1, lerp(TERRA + A.h * 0.8, yz + Z.h * 0.35, s) + 0.45 * Math.sin(Math.PI * s) + (r[2] - 0.5) * 0.4, 0.6, Math.sin(Math.PI * s)]; }, fase(k, 0.02, 0.15) * (1 - fase(k, 0.85, 1))); };
  },
  percorre(B, p) {
    const A = B.metti(p.da, 3.7, 2.5, -0.1), Z = B.metti(p.a, 1.75, 1.6, 0.25), n = 15, Y = Array.from({ length: n }, (_, i) => { const x = lerp(-0.95, 0.95, i / (n - 1)); return cala(sag(A), sag(Z), x); }), y0 = A.y1 + A.h / 2 + Z.h / 2 - Z.y1, f = B.freccia([V(-0.9, 2.05, 0.7), V(1.0, 2.05, 0.7)]); const liscio = (e) => { let s = 0, w = 0; for (let i = 0; i < n; i++) { const g = Math.exp(-(((i / (n - 1) - e) / 0.12) ** 2)); s += g * Y[i]; w += g; } return s / w; };
    return (k) => { const e = lerp(0.05, 0.95, s01(c01((k - 0.02) / 0.96))), x = lerp(-0.95, 0.95, e); B.in(A, 0); Z.position.x = x; Z.position.y = A.position.y + y0 - liscio(e) + 0.05 * Math.abs(Math.sin(e * 22)); Z.ruota(0.05 * Math.sin(e * 22)); f(fase(k, 0.05, 0.5)); };
  },
  appeso(B, p) {
    const A = B.metti(p.da, 2.6, 1.7, -0.1), Z = B.metti(p.a, 2.5, 2.0, 0.1); { const o = A.ombraTerra; A.ombraTerra = () => o(true); }
    return (k, t) => { const an = 0.09 * Math.sin(t * 1.9) * (0.35 + fase(k, 0.1, 0.4)), ya = 2.15 - A.h / 2; A.position.set(0, ya - A.y1, -0.1); const y = ya - A.h / 2 + 0.12, l = Z.h / 2; Z.position.set(Math.sin(an) * l, y - Math.cos(an) * l - Z.y1, 0.1); Z.ruota(an); };
  },
};
/** Dove comincia davvero la cosa dentro la sua scatola: un filo o una scheggia sotto non la tengono in aria. */
const fondo = (q) => { if (q.fondo === undefined) { const L = (q.q.dati.profilo?.giu || []).filter((v) => v !== null).sort((a, b) => a - b); q.fondo = L.length ? L[Math.floor(L.length * 0.08)] : 0; } return q.fondo; };
const sag = (q) => ({ w: q.w, h: q.h, profilo: q.profilo || q.q.dati.profilo });
/** Il centro di Z quando poggia davvero su A, dove A si trova adesso. */
const sopra = (A, Z) => A.position.y + A.y1 + (A.h / 2) * A.corpo.scale.y + Z.h / 2 - Z.y1 - 0.04 - cala(sag(A), sag(Z), 0) * A.corpo.scale.y;
/** Quanto sono lontani i centri di due cose affiancate quando si toccano: le sagome sono piu' strette delle scatole. */
const tocca = (A, Z) => (A.w + Z.w) * 0.46;
/** Una cinghia fra chi fa girare e la cosa che gira. */
function K0(B, A, x, y) { const f = [0, 1].map(() => B.filo()); return () => f.forEach((g, i) => { const s = i ? 1 : -1; g.metti(1, 0, V(A.position.x + s * A.w * 0.18, A.position.y + A.y1 + A.h * 0.1, 0.3), V(x + s * 0.55, y - 0.1, 0.05)); }); }

export const VISTE = Object.keys(SCENE).filter((e) => e !== 'pompa');
/** La scena di un'azione. `prima`: dove stavano le cose alla fine del passo prima; chi c'era gia' riparte da li', chi arriva entra. */
export function scenaAzione(P, K, p, prima) {
  const B = banco(P, K, p); B.filo = () => P.filo(V(), V(), 0.035); const scena = SCENE[p.esito](B, p, K), con = prima && B.O.some((q) => prima.has(q.nome)) ? prima : null, fine = new Map();
  const fai = (k, t) => { scena(k, t); if (con && k < 0.16) { const e = fase(k, 0, 0.15); for (const q of B.O) { const o = con.get(q.nome); if (o) { q.position.x = lerp(o[0], q.position.x, e); q.position.y = lerp(o[1] + (q.h / 2) * 0 , q.position.y, e); q.scale.multiplyScalar(lerp(Math.min(1.5, o[2] / q.w), 1, e)); } else q.position.x += (q.position.x < 0 ? -2.6 : 2.6) * (1 - e); } } for (const q of B.O) q.ombraTerra(); };
  const f = (k, t) => { for (const q of B.O) q.scale.setScalar(1); fai(k, t); }; f(1, 0); for (const q of B.O) if (!fine.has(q.nome)) fine.set(q.nome, [q.position.x, q.position.y, q.w]);
  return { box: RIQ, el: 5, fai: f, fine };
}
