// "Perche' il finestrino dell'aereo ha un buco?": solo cio' che appartiene a questo video (tempi, inquadrature, scelte). Tutto il resto e' in lastre.js e spiega.js.
import { creaMotore, creaVideo, gruppi, THREE, ease, smoothstep, clamp01, lerp } from './spiega.js';
import { creaLastre, EVENTI, FORTE } from './lastre.js';
import { creaCielo, creaParete, creaFusoliera, creaChiave, SOLE } from './aereo.js';
import { V } from './scienza-mat.js';
import { rng } from './math.js';

const FORO = { x: 0, y: -13.4, r: 0.15 }, FORMA = { w: 27, h: 39, n: 3.6 };
// spinta su 1 cm2: aria in cabina a 8.000 piedi (limite 14 CFR 25.841) meno aria a 11.000 m, atmosfera standard. Pa -> kg per cm2.
export const PA = { cabina: 101325 * (1 - 0.0065 * 2438.4 / 288.15) ** 5.25588, fuori: 101325 * (1 - 0.0065 * 11000 / 288.15) ** 5.25588 }, CHILI = (PA.cabina - PA.fuori) / 98066.5;
export const RARA = PA.fuori / PA.cabina;
export const SPEC = {
  forma: FORMA, centro: 'mezzo', esploso: 9, telaio: { largo: 1.7 },
  strati: [{ nome: 'graffi', s: 0.25, dopo: 2.7, sciolta: true, tinta: '#e4e9ee' }, { nome: 'mezzo', s: 0.45, dopo: 0.78, foro: FORO }, { nome: 'esterna', s: 0.85 }],
  aria: { dentro: 'mezzo', fuori: 'esterna', y0: -19.6, y1: 19.6, zDentro: 7, zFuori: 7, veli: 5, profondo: 7, zona: [-19, -2.5] },
  frecce: {
    unaSola: { strato: 'esterna', lato: 'dentro', righe: [-3.5], colonne: [0.5], lunga: 2.3, grossa: 1.5, stacco: 2.2 }, ogniCella: { strato: 'esterna', lato: 'dentro', ogni: 1, onda: [0.5, -3.5], lunga: 1.25, grossa: 0.95, stacco: 1.0 },
    sullEsterna: { strato: 'esterna', lato: 'dentro', righe: [-18, -16, -14, -12, -10, -8, -6], colonne: [0.36, -3.2, -6.6], lunga: 1.75, grossa: 1.4, stacco: 1.4 },
    ugualiA: { strato: 'mezzo', lato: 'dentro', righe: [-17.4, -16, -14.6, -12.2, -10.8, -9.4], colonne: [0.23, -2.2, -4.6], lunga: 0.68, grossa: 0.95, stacco: 0.5 },
    ugualiB: { strato: 'mezzo', lato: 'fuori', righe: [-17.4, -16, -14.6, -12.2, -10.8, -9.4], colonne: [0.23, -2.2, -4.6], lunga: 0.68, grossa: 0.95, stacco: 0.05 },
    gapEsterna: { strato: 'esterna', lato: 'dentro', righe: [-17.4, -16, -14.6, -13.2, -11.8, -10.4, -9], colonne: [0.23, -2.2, -4.6], lunga: 0.68, grossa: 0.95, stacco: 0.05 },
    sulMezzo: { strato: 'mezzo', lato: 'dentro', righe: [-18, -16.2, -14.7, -12.1, -10.3, -8.5, -6.7], colonne: [0.33, -3.0, -6.2], lunga: 1.6, grossa: 1.35, stacco: 1.2 },
  },
  crepa: { strato: 'esterna', x: 2.2, y: -11.6, raggio: 26, bracci: 13, faccia: 'fuori' }, brina: { strato: 'mezzo', faccia: 'dentro' }, griglia: { strato: 'esterna', faccia: 'dentro', da: [0, -4] },
  graffio: { strato: 'graffi', punti: [[-2.9, 2.7], [-1.9, 3.5], [-0.9, 3.6], [0.1, 4.4], [1.0, 4.5], [1.9, 5.3]], largo: 0.10 },
};

export const RIGHE = ["Perché il finestrino | dell'aereo ha un *buco*?", "Non è un vetro solo: | sono *tre lastre*, | una dietro l'altra.", "Quella che tocchi tu | serve solo | contro i *graffi*.", "Ma lassù la cabina | è piena d'*aria*, | e fuori | ce n'è *molta meno*.", "Quell'aria *spinge*: | più di *mezzo chilo* | su ogni | centimetro quadrato.", "Il buco sta nella | lastra *di mezzo*, | e lascia | *passare* l'aria.", "Così la pressione | è *uguale* sui due lati, | e quella lastra *riposa*.", "Tutta la *spinta* | arriva sull'ultima, | quella *esterna*.", "E se si *rompe*? | Quella di mezzo è lì, | *pronta* a reggere.", "Dal buco esce | anche l'*umidità*, | così il vetro | si appanna meno.", "Ecco a cosa serve | quel *buco*: | tiene a riposo | la lastra di *riserva*."];

export async function crea({ voce, base = '.', campioni }) {
  await Promise.all([400, 700].map((p) => document.fonts.load(`${p} 60px Figtree`, 'perché 1,79')));
  const E = creaMotore({ campioni }), { scene, renderer, chiave, cupola, Luce, studio, stage } = E, liv = { uT: { value: 0 }, uDis: { value: 1 }, uSeme: { value: 0 }, uZ: { value: 1e9 }, uA: { value: 0 }, uX: { value: 1e3 } };
  const L = creaLastre(liv, SPEC, rng(41)); scene.add(L.gruppo);
  const cielo = await creaCielo(renderer, base + '/cielo'), parete = creaParete(liv, FORMA), fus = creaFusoliera(liv, FORMA), key = await creaChiave(base + '/chiave.js'); scene.add(cielo.mesh, parete, fus.gruppo); const keyG = new THREE.Group(); keyG.add(key); scene.add(keyG);
  key.scale.setScalar(6.2); key.rotation.set(Math.PI / 2, 0, 0); key.position.set(0, 3.05, 0); // punta nell'origine, impugnatura verso +y

  // riflesso della chiave nella lastra: si capisce che c'e' una superficie
  const specchio = new THREE.Group(), spInt = new THREE.Group(), km = key.clone(true); km.traverse((o) => { if (o.isMesh) { o.material = o.material.clone(); o.material.transparent = true; o.material.opacity = 0.20; o.castShadow = false; o.renderOrder = 8; o.userData.tinta = 'graffi'; } }); spInt.add(km); specchio.add(spInt); specchio.scale.z = -1; specchio.position.z = 2 * (L.per.graffi.z + 0.125); scene.add(specchio); key.traverse((o) => { if (o.isMesh) o.material.envMapIntensity = 2.4; });
  // ---------------------------------------------------------------- tempi: ogni evento parte dalla parola
  const F = voce.frasi, w = (f, p, n = 0) => { const L = F[f].parole.filter((q) => q[0].toLowerCase().replace(/[^a-zà-ù]/g, '') === p); if (!L[n]) throw new Error(`parola ${p} assente nella frase ${f}`); return L[n][1]; }, inizio = (f) => F[f].inizio, fr = (t) => Math.round(t * 30) / 30;
  const T = [0, inizio(1) - 0.12, inizio(2) - 0.1, inizio(3) - 0.1, w(3, 'fuori') - 0.32, w(4, 'più') - 0.1, inizio(5) - 0.1, inizio(6) - 0.12, inizio(7) - 0.12, inizio(8) - 0.12, w(8, 'quella') - 0.12, inizio(9) - 0.12, inizio(10) - 0.12, w(10, 'tiene') - 0.12].map(fr), fine = fr(voce.durata), D = (i) => (T[i + 1] ?? fine);
  const h = [FORO.x, FORO.y, 0], sez = { taglio: 0, nascondi: { graffi: 1 } };
  const piani = [
    { da: T[0], ambiente: 'cabina', vivo: 0.9, campioni: 8, cam: [[-0.25, { m: [0.4, -0.2, 2], az: -13, el: 2, d: 101 }], [0.95, { m: [0, 0, 0], az: -11, el: 3, d: 60 }], [w(0, 'buco') + 0.2, { m: h, az: -10, el: -9, d: 4.0 }], [D(0) + 0.2, { m: h, az: -7, el: -11, d: 2.1 }]] },
    { da: T[1], ambiente: 'vuoto', vivo: 0.5, base: { separa: [0, 0, 0] }, cam: [[T[1], { m: [0, 0, 0], az: 16, el: 5, d: 92 }], [w(1, 'tre') + 0.1, { m: [0, 0, -1], az: 49, el: 8, d: 100 }], [D(1), { m: [0, 0, -1], az: 56, el: 9, d: 104 }]] },
    { da: T[2], ambiente: 'graffio', vivo: 0.6, campioni: 8, cam: [[T[2], { m: [0.4, 5.0, 3.4], az: -24, el: 8, d: 30 }], [D(2), { m: [0.5, 4.9, 3.4], az: -32, el: 6, d: 23 }]] },
    { da: T[3], ambiente: 'fuori', vivo: 0.9, cam: [[T[3], { m: [-190, 6, -45], az: 111, el: 8, d: 420, fov: 38, rol: -3 }], [D(3), { m: [-190, 2, -35], az: 116, el: 5, d: 300, fov: 38, rol: 0 }]] },
    { da: T[4], ambiente: 'sezione', vivo: 0.5, base: { ...sez, nascondi: { graffi: 1, mezzo: 1 }, dentro: 1, intercap: 1, colma: 99, fuori: 0.95 }, cam: [[T[4], { m: [0, -12, -0.8], az: 74, el: 9, d: 24 }], [D(4), { m: [0, -12, -0.4], az: 66, el: 7, d: 21 }]] },
    { da: T[5], ambiente: 'centimetri', vivo: 0.4, base: { nascondi: { graffi: 1, mezzo: 1 }, uno: 1 }, cam: [[T[5], { m: [0.72, -3.45, 0], az: 30, el: 15, d: 11.6 }], [w(4, 'ogni') - 0.1, { m: [0.72, -3.4, 0], az: 46, el: 15, d: 9.8 }], [D(5), { m: [0, -0.4, -1], az: 30, el: 8, d: 88 }]] },
    { da: T[6], ambiente: 'sezione', vivo: 0.3, campioni: 8, base: { ...sez, dentro: 1, fuori: RARA }, cam: [[T[6], { m: [0, -11.4, 0], az: 56, el: 8, d: 25 }], [w(5, 'mezzo') + 0.1, { m: [0, -13.4, -0.15], az: 66, el: 8, d: 11 }], [D(6), { m: [0, -13.3, -0.5], az: 76, el: 7, d: 9.2 }]] },
    { da: T[7], ambiente: 'sezione', vivo: 0.5, base: { ...sez, dentro: 1, fuori: RARA, colma: 99, carico: { mezzo: 0.85 }, flette: { mezzo: 0.0 } }, cam: [[T[7], { m: [0, -13.3, -0.1], az: 82, el: 6, d: 12.5 }], [D(7), { m: [0, -13.3, -0.1], az: 96, el: 5, d: 10.5 }]] },
    { da: T[8], ambiente: 'sezione', vivo: 0.5, base: { ...sez, dentro: 1, fuori: RARA, colma: 99, frecce: { gapEsterna: 0 } }, cam: [[T[8], { m: [0, -13, -0.7], az: 100, el: 6, d: 13 }], [D(8), { m: [0, -12.4, -1.0], az: 112, el: 8, d: 19 }]] },
    { da: T[9], ambiente: 'vuoto', vivo: 0.6, base: { nascondi: { graffi: 1 }, carico: {} }, cam: [[T[9], { m: [1, -9.5, -1.4], az: 200, el: 7, d: 40 }], [D(9), { m: [1.6, -10.6, -1.4], az: 194, el: 5, d: 31 }]] },
    { da: T[10], ambiente: 'sezione', vivo: 0.5, base: { ...sez, dentro: 1, fuori: RARA, colma: 99, carico: { esterna: 0.5 } }, cam: [[T[10], { m: [0, -12, -1.3], az: 73, el: 8, d: 19 }], [D(10), { m: [0, -12.2, -0.7], az: 64, el: 8, d: 15 }]] },
    { da: T[11], ambiente: 'cabina', vivo: 0.7, base: { brina: 1 }, cam: [[T[11], { m: [0, -9.6, 0], az: -10, el: 7, d: 36 }], [D(11), { m: [0, -4, 0], az: -4, el: 3, d: 66 }]] },
    { da: T[12], ambiente: 'vuoto', vivo: 0.5, base: { separa: [1, 0, 1], carico: {} }, cam: [[T[12], { m: [0, -3, -1], az: 50, el: 9, d: 84 }], [D(12), { m: [0, -1, -1], az: 22, el: 6, d: 92 }]] },
    { da: T[13], ambiente: 'cabina', vivo: 0.25, cam: [[T[13], { m: h, az: -7, el: -10, d: 2.4 }], [T[13] + 0.5, { m: h, az: -8, el: -9, d: 4.2 }], [w(10, 'riserva') + 0.55, { m: [0.4, -0.2, 2], az: -13, el: 2, d: 87 }], [fine, { m: [0.33, -0.17, 1.6], az: -12.7, el: 2.2, d: 92 }]] },
  ];
  const ant = 0.14, im = (piano, f, parola, evento, durata, args, altro) => ({ piano, f, parola, evento, durata, args, da: fr(w(f, parola, altro.n || 0) - ant), t: w(f, parola, altro.n || 0), ...altro });
  const immagini = [
    im(0, 0, 'finestrino', 'avvicina', 0.5, {}, { da: 0, soggetto: ['graffi', 'mezzo', 'esterna', 'parete', 'telaio'], copre: 0.4, prima: 'finestrino intero, camera già in corsa', dopo: 'la lastra riempie lo schermo' }),
    im(0, 0, 'buco', 'avvicina', 0.8, {}, { soggetto: ['mezzo', 'graffi'], copre: 0.4, prima: 'un puntino', dopo: 'il foro è enorme' }),
    im(1, 1, 'vetro', 'sorvola', 0.9, {}, { soggetto: ['graffi', 'mezzo', 'esterna', 'telaio'], copre: 0.25, prima: 'sembra un vetro solo', dopo: 'di lato si vede lo spessore' }),
    im(1, 1, 'tre', 'apre', 1.5, { a: 1 }, { soggetto: ['graffi', 'mezzo', 'esterna', 'telaio'], copre: 0.25, prima: 'un blocco', dopo: 'tre lastre staccate' }),
    im(2, 2, 'tocchi', 'avvicina', 0.6, { chiave: 1 }, { soggetto: ['graffi', 'chiave'], copre: 0.4, prima: 'lastra pulita', dopo: 'una chiave la tocca' }),
    im(2, 2, 'solo', 'graffia', 1.45, {}, { soggetto: ['graffi', 'chiave', 'graffio'], copre: 0.4, prima: 'nessun segno', dopo: 'un graffio lungo, solo lì', curva: ease.inOutSine }),
    im(3, 3, 'lassù', 'sorvola', 1, {}, { soggetto: ['fusoliera', 'finestrini'], copre: 0.25, prima: 'aereo lontano', dopo: 'la fila di finestrini vicina' }),
    im(3, 3, 'piena', 'accende', 0.75, { finestrini: 1 }, { soggetto: ['fusoliera', 'finestrini'], copre: 0.25, prima: 'finestrini spenti', dopo: 'dietro ogni finestrino c’è aria' }),
    im(4, 3, 'fuori', 'riempie', 1.15, { dove: 'fuori', da: 0.95, a: RARA }, { soggetto: ['esterna', 'aria', 'telaio'], copre: 0.4, prima: 'aria uguale dai due lati', dopo: 'fuori ne resta meno di un terzo' }),
    im(4, 4, 'spinge', 'spinge', 0.6, { frecce: ['sullEsterna'], preme: 1 }, { soggetto: ['esterna', 'aria', 'frecce'], copre: 0.4, prima: 'aria ferma', dopo: 'preme sulla lastra' }),
    im(5, 4, 'mezzo', 'accende', 0.45, { uno: 1 }, { soggetto: ['esterna', 'griglia'], copre: 0.4, prima: 'un centimetro quadrato vuoto', dopo: 'una freccia lo preme: 0,54 kg' }),
    im(5, 4, 'ogni', 'accende', 1.25, { griglia: 40 }, { soggetto: ['esterna', 'griglia', 'telaio'], copre: 0.4, prima: 'uno', dopo: 'tutti', curva: ease.inCubic }),
    im(6, 5, 'mezzo', 'confronta', 0.6, { spegne: ['esterna'] }, { soggetto: ['mezzo', 'esterna', 'aria'], copre: 0.4, prima: 'due lastre', dopo: 'il foro è in quella di mezzo' }),
    im(6, 5, 'passare', 'attraversa', 1.0, {}, { soggetto: ['mezzo', 'aria', 'esterna'], copre: 0.4, prima: 'intercapedine vuota', dopo: 'si riempie dal foro', curva: ease.inOutSine }),
    im(7, 6, 'uguale', 'spinge', 0.6, { frecce: ['ugualiA', 'ugualiB'] }, { soggetto: ['mezzo', 'frecce', 'aria', 'esterna'], copre: 0.4, prima: 'nessuna freccia', dopo: 'frecce uguali sui due lati' }),
    im(7, 6, 'riposa', 'carica', 0.7, { strato: 'mezzo', da: 0.85, a: 0 }, { soggetto: ['mezzo', 'aria', 'esterna', 'frecce'], copre: 0.4, prima: 'lastra accesa dallo sforzo', dopo: 'torna grigia: riposa' }),
    im(8, 7, 'spinta', 'carica', 1.1, { strato: 'esterna', da: 0, a: 1, fda: 0, flette: 1.3 }, { soggetto: ['esterna', 'mezzo', 'aria', 'frecce'], copre: 0.4, prima: 'dritta e grigia', dopo: 'accesa e piegata in fuori' }),
    im(9, 8, 'rompe', 'incrina', 0.55, {}, { soggetto: ['esterna', 'crepa', 'telaio', 'mezzo'], copre: 0.4, prima: 'lastra intera', dopo: 'crepa da parte a parte', curva: ease.outCubic }),
    im(10, 8, 'mezzo', 'carica', 0.7, { strato: 'mezzo', a: 1, flette: 0.55 }, { soggetto: ['mezzo', 'esterna', 'aria', 'frecce'], copre: 0.4, prima: 'l’esterna si apre, l’aria scappa', dopo: 'quella di mezzo prende la spinta e regge' }),
    im(11, 9, 'esce', 'asciuga', 3.0, { a: 36 }, { soggetto: ['brina', 'mezzo', 'graffi', 'esterna'], copre: 0.4, prima: 'vetro appannato', dopo: 'si rivedono le nuvole', curva: ease.inOutSine }),
    im(12, 10, 'serve', 'chiude', 1.1, {}, { soggetto: ['graffi', 'mezzo', 'esterna', 'telaio'], copre: 0.25, prima: 'lastre staccate', dopo: 'di nuovo un finestrino' }),
    im(13, 10, 'riserva', 'allontana', 1.0, {}, { soggetto: ['graffi', 'mezzo', 'esterna', 'parete', 'telaio'], copre: 0.4, prima: 'il foro enorme', dopo: 'la prima inquadratura' }),
  ];
  // le azioni di appoggio preparano l'immagine dello stesso piano: non si contano come immagini
  const appoggio = ['1vetro', '2tocchi', '3lassù', '6mezzo']; for (const x of immagini) x.conta = !appoggio.includes(x.piano + x.parola);
  // azioni in piu': conseguenze dello stesso evento (nessuna parola nuova)
  const seg = (piano, da, durata, evento, args, curva) => ({ piano, da: fr(da), durata, evento, args, curva }), da = (i) => immagini[i].da, trova = (p, e) => immagini.find((x) => x.piano === p && x.evento === e);
  const azioni = [...immagini.filter((x) => EVENTI[x.evento] && !(x.evento === 'accende' && x.args.finestrini) && x.evento !== 'apre' && x.evento !== 'chiude').map((x) => ({ ...x })),
    seg(1, trova(1, 'apre').da, 1.55, 'apreInFila', { n: [1, 1, 1] }), seg(12, trova(12, 'chiude').da - 0.1, 1.25, 'chiudeInFila', { n: [1, 0, 1] }),
    seg(4, trova(4, 'spinge').da + 0.12, 0.6, 'carica', { strato: 'esterna', a: 0.35, flette: 0.35 }),
    seg(6, trova(6, 'attraversa').da + 0.35, 1.55, 'riempie', { dove: 'intercapedine', a: 7 }, ease.inOutSine),
    seg(5, trova(5, 'accende').da + 0.02, 0.4, 'spinge', { frecce: ['unaSola'] }), seg(5, w(4, 'ogni') - 0.1, 0.35, 'spinge', { frecce: ['unaSola'], da: 1, a: 0 }), seg(5, w(4, 'ogni') - 0.14, 1.25, 'spinge', { frecce: ['ogniCella'] }, ease.inCubic),
    seg(8, T[8] + 0.05, 0.6, 'spinge', { frecce: ['gapEsterna'] }),
    seg(10, T[10] + 0.02, 0.95, 'cede', { cala: 0.55 }, ease.outCubic), seg(10, T[10] + 0.02, 0.6, 'carica', { strato: 'esterna', da: 0.5, a: 0 }), seg(10, trova(10, 'carica').da + 0.1, 0.6, 'spinge', { frecce: ['sulMezzo'], preme: 1 }),
  ].sort((a, b) => a.da - b.da);
  const eventi = { ...EVENTI, chiudeInFila: (S, k, a) => { S.separa = a.n.map((v, i) => v * (1 - ease.inOutCubic(clamp01(k * 1.4 - 0.2 * i)))); }, sorvola() {}, avvicina() {}, allontana() {} };

  // ---------------------------------------------------------------- ambienti: luce, fondo, chi c'e'
  const scala = (k) => { Luce.kC = k; }, vis = (o) => { parete.visible = Boolean(o.parete); fus.gruppo.visible = Boolean(o.fus); L.gruppo.visible = !o.fus; cielo.mesh.visible = Boolean(o.cielo); keyG.visible = specchio.visible = Boolean(o.chiave); }, dir = (x, y, z) => Luce.dir.set(x, y, z).normalize();
  const vuoto = (E, p, t, c, o = {}) => { vis({}); scene.environment = studio; scene.environmentIntensity = o.env ?? 0.62; scene.environmentRotation.set(0, (o.gira || 0), 0); chiave.intensity = o.k ?? 1.9; chiave.color.set('#fffaf3'); cupola.intensity = o.c ?? 1.15; cupola.color.set('#dfe8f5'); Luce.morbida = 0.2; Luce.r = o.r ?? Math.min(34, c.d * 0.42); const a = stage.camera.position; Luce.asse.set(a.x - c.m[0], 0, a.z - c.m[2]).normalize().multiplyScalar(0.8); Luce.asse.y = 0.75; Luce.asse.normalize(); stage.finish.u.gain.value = 1; stage.finish.u.con.value = o.con ?? 1.12; };
  const ambienti = {
    cabina: (E, p, t, c) => { stage.finish.u.con.value = 1.24; vis({ parete: 1, cielo: 1 }); scene.environment = cielo.env; scene.environmentIntensity = 0.30; scene.environmentRotation.set(0, 0, 0); chiave.intensity = 3.6; chiave.color.set('#ffd9ad'); dir(SOLE.x - 0.12, SOLE.y + 0.28, SOLE.z); Luce.morbida = 0.05; Luce.r = Math.max(6, Math.min(36, c.d * 0.5)); cupola.intensity = 1.05; cupola.color.set('#cfe0f7'); Luce.asse.set(0, 0.35, 1).normalize(); const macro = smoothstep(30, 5, c.d); cielo.u.lod.value = 0.7; cielo.u.sfoca.value = macro; cielo.u.k.value = lerp(0.38, 0.36, macro); cielo.u.sat.value = 1.22; cielo.u.sc.value = -19 + 0.22 * (p.da > 5 && p.piano !== 0 ? 0 : t); if (p.torna) cielo.u.sc.value = -19 + 0.22 * (t - fine); },
    graffio: (E, p, t, c) => { ambienti.cabina(E, p, t, c); vis({ cielo: 1, chiave: 1, parete: 1 }); cielo.u.sfoca.value = 1; cielo.u.k.value = 0.19; cielo.u.sc.value = -3; scene.environment = studio; scene.environmentIntensity = 0.5; chiave.intensity = 3.0; chiave.color.set('#fff3e2'); dir(-0.35, 0.12, 1); Luce.morbida = 0.15; Luce.r = 16; },
    fuori: (E, p, t, c) => { stage.finish.u.con.value = 1.2; vis({ fus: 1, cielo: 1 }); scene.environment = cielo.env; scene.environmentIntensity = 0.55; scene.environmentRotation.set(0, 0, 0); chiave.intensity = 2.5; chiave.color.set('#ffeeda'); dir(SOLE.x, SOLE.y + 0.12, SOLE.z); Luce.morbida = 0.01; Luce.r = 420; Luce.m.set(-250, 0, -60); cupola.intensity = 0.55; cupola.color.set('#d6e4f8'); Luce.asse.set(0, 0.7, -0.7).normalize(); cielo.u.lod.value = 0; cielo.u.sfoca.value = 0; cielo.u.k.value = 0.62; cielo.u.sat.value = 1.05; cielo.u.sc.value = -1.1 * (t - p.da); },
    vuoto: (E, p, t, c) => { vuoto(E, p, t, c); dir(0.75, 0.8, 0.55); if (c.m && stage.camera.position.z < 0) { dir(0.25, 0.95, -0.22); } },
    sezione: (E, p, t, c) => { vuoto(E, p, t, c, { k: 2.1, c: 1.0, env: 0.26, con: 1.26, r: Math.max(8, c.d * 0.8) }); dir(0.85, 0.75, 0.55); },
    centimetri: (E, p, t, c) => { vuoto(E, p, t, c, { k: 1.8, c: 1.0, env: 0.42, con: 1.2 }); dir(-0.4, 0.75, 0.8); },
  };
  piani.forEach((p, i) => { p.piano = i; }); piani[13].torna = true;
  function applica(S, p, t) {
    liv.uT.value = t; L.posa(S); if (fus.gruppo.visible) { const e = trova(3, 'accende'); fus.accesi(ease.inOutSine(clamp01((t - e.da) / e.durata))); }
    if (keyG.visible) { const a = trova(2, 'avvicina'), g = trova(2, 'graffia'), k = ease.outCubic(clamp01((t - T[2] + 0.35) / (a.t - T[2] + 0.3))), r = ease.inOutSine(clamp01((t - g.da) / g.durata)), via = ease.inCubic(clamp01((t - g.da - g.durata - 0.05) / 0.5)), cu = L.graffio.userData.curva.getPointAt(clamp01(r)), z = L.per.graffi.z + 0.135; keyG.position.set(cu.x + (1 - k) * 5 + via * 1.5, cu.y + (1 - k) * 2.5, z + (1 - k) * 5 + via * 1.6); keyG.rotation.set(0.75 + 0.015 * Math.sin(r * 40), 0, -0.62 + 0.05 * Math.sin(r * 9), 'ZXY'); spInt.position.copy(keyG.position); spInt.rotation.copy(keyG.rotation); }
  }
  // ---------------------------------------------------------------- testi
  const sotto = gruppi(voce, RIGHE); for (const g of sotto) for (const x of T) if (x > g.da + 0.3 && x < g.a && x > g.a - 0.3 && x > F[g.frase].fine - 0.05) g.a = x; // la scritta non scavalca il taglio
  const Pt = (n, x, y, f) => () => L.punto(n, x, y, f);
  const etichette = [
    { testo: 'dentro', da: T[4] + 0.15, a: D(4), fisso: [0.17, 0.625] }, { testo: 'fuori', da: trova(4, 'riempie').da, a: D(4), fisso: [0.85, 0.625] },
    { testo: `${(CHILI).toFixed(2).replace('.', ',')} kg`, da: trova(5, 'accende').da + 0.2, a: w(4, 'ogni') + 0.02, punto: () => V(0.5, -3.5, L.per.esterna.z + 0.45 + 2.5), dx: 0, dy: -13.5 },
    { testo: 'piega esagerata', da: trova(8, 'carica').da + 0.7, a: D(8), fisso: [0.53, 0.62], size: 3.5, forte: false },
    { testo: 'riserva', da: w(8, 'pronta') - 0.14, a: D(10), punto: () => V(0, -11.6, -0.1), filo: [-17, 11] },
  ];
  const misure = [{ da: trova(5, 'accende').da + 0.05, a: w(4, 'ogni') + 0.02, punti: () => [L.punto('esterna', 1.12, -4.0, 1), L.punto('esterna', 1.12, -3.0, 1)], scrivi: (cm, n) => [[n(cm, 0), 1], [' cm', 0]] }];
  const video = creaVideo(E, { liv, frasi: F, sotto, ySotto: 0.196, piani, immagini, azioni, eventi, etichette, misure, ambienti, applica, durata: fine });
  return { ...video, E, L, immagini, piani, azioni, T, fine, SPEC, lastre: { creaLastre, EVENTI }, PA };
}
window.__crea = crea;
