// "Perche' il finestrino dell'aereo ha un buco?": solo cio' che appartiene a questo video (tempi, inquadrature, scelte). Tutto il resto e' in lastre.js e spiega.js.
// Codice visivo: aria = granelli azzurri, spinta = frecce bianche, lastra che lavora = arancio, vetro = bordi verde acqua. Nient'altro ha colore.
import { creaMotore, creaVideo, gruppi, THREE, ease, smoothstep, clamp01, lerp } from './spiega.js';
import { creaLastre, creaAria, EVENTI } from './lastre.js';
import { creaCielo, creaParete, creaPareteTagliata, dentroParete, creaTronco, creaChiave } from './aereo.js';
import { creaPeso } from './scala.js';
import { V } from './scienza-mat.js';
import { rng } from './math.js';

const FORO = { x: 0, y: -10.6, r: 0.15 }, FORMA = { w: 27, h: 39, n: 3.6 };
// spinta su 1 cm2: aria in cabina a 8.000 piedi (limite 14 CFR 25.841) meno aria a 11.000 m, atmosfera standard. Pa -> kg per cm2.
export const PA = { cabina: 101325 * (1 - 0.0065 * 2438.4 / 288.15) ** 5.25588, fuori: 101325 * (1 - 0.0065 * 11000 / 288.15) ** 5.25588 }, CHILI = (PA.cabina - PA.fuori) / 98066.5;
export const RARA = PA.fuori / PA.cabina;
const FILE_L = [-15.5, -10.6, -5.7, -0.8, 4.1, 9, 13.9], FILE_M = [-14.4, -13.3, -12.2, -9.0, -7.9, -6.8], UNO = [2, -3];
export const SPEC = {
  forma: FORMA, centro: 'mezzo', esploso: 13, telaio: { largo: 1.7 },
  strati: [{ nome: 'graffi', s: 0.25, dopo: 2.7, sciolta: true }, { nome: 'mezzo', s: 0.45, dopo: 0.78, foro: FORO }, { nome: 'esterna', s: 0.85 }],
  frecce: {
    ogniCella: { strato: 'mezzo', lato: 'dentro', ogni: 1, onda: [UNO[0] + 0.5, UNO[1] + 0.5], lunga: 1.3, grossa: 0.95, stacco: 1.0 },
    largoMezzo: { strato: 'mezzo', lato: 'dentro', righe: FILE_L, colonne: [0.6, -5.4, -10.2], lunga: 5.6, grossa: 3.7, stacco: 4 },
    largoEsterna: { strato: 'esterna', lato: 'dentro', righe: FILE_L.map((y) => y + 1.2), colonne: [0.6, -5.4, -10.2], lunga: 5.6, grossa: 3.7, stacco: 3 },
    ugualiA: { strato: 'mezzo', lato: 'dentro', righe: FILE_M, colonne: [0.23, -2.0, -4.2], lunga: 0.68, grossa: 0.95, stacco: 0.5 },
    ugualiB: { strato: 'mezzo', lato: 'fuori', righe: FILE_M, colonne: [0.23, -2.0, -4.2], lunga: 0.68, grossa: 0.95, stacco: 0.05 },
    premeMacro: { strato: 'mezzo', lato: 'dentro', righe: FILE_M, colonne: [0.23, -2.0, -4.2], lunga: 1.1, grossa: 1.2, stacco: 0.8 },
  },
  crepa: { strato: 'esterna', x: 2.4, y: 3.2, bracci: 11, seme: 5 }, brina: { strato: 'mezzo', faccia: 'dentro', raggio: 1.5 }, appanna: { strato: 'mezzo', faccia: 'dentro' }, griglia: { strato: 'mezzo', faccia: 'dentro', da: UNO }, sagoma: { strato: 'esterna', passo: 1.7, grosso: 0.13 },
  graffio: { strato: 'graffi', punti: [[1.2, -11.2], [2.3, -10.1], [3.3, -9.8], [4.2, -8.8], [5.2, -8.5], [6.0, -7.4], [6.9, -6.9]], largo: 0.034 },
};
export const RIGHE = ["Perché il finestrino | dell'aereo ha un *buco*?", "Non è un vetro solo: | sono *tre lastre*, | una dietro l'altra.", "Quella che *tocchi* tu | serve solo | contro i *graffi*.", "Ma lassù la cabina | è piena d'*aria*, | e *fuori* | ce n'è *molta meno*.", "Quell'aria *spinge*: | più di *mezzo chilo* | su *ogni* | centimetro quadrato.", "Il *buco* sta nella | lastra *di mezzo*, | e lascia | *passare* l'aria.", "Così la pressione | è *uguale* sui due lati, | e quella lastra *riposa*.", "Tutta la *spinta* | arriva sull'ultima, | quella *esterna*.", "E se si *rompe*? | Quella di mezzo è lì, | *pronta* a reggere.", "Dal buco esce | anche l'*umidità*, | così il vetro | si *appanna meno*.", "Ecco a cosa serve | quel *buco*: | tiene a *riposo* | la lastra di *riserva*."];

export async function crea({ voce, base = '.', campioni }) {
  await Promise.all([500, 800].map((p) => document.fonts.load(`${p} 60px Figtree`, 'perché 1,79')));
  const E = creaMotore({ campioni }), { scene, renderer, chiave, cupola, Luce, studio, stage } = E, liv = { uT: { value: 0 }, uDis: { value: 1 }, uSeme: { value: 0 }, uZ: { value: 1e9 }, uA: { value: 0 }, uX: { value: 1e3 } };
  const L = creaLastre(liv, SPEC, rng(41)); scene.add(L.gruppo);
  const cielo = await creaCielo(renderer, base + '/cielo'), parete = creaParete(liv, FORMA), pareteT = creaPareteTagliata(liv, FORMA, L.zB), tronco = creaTronco(liv, FORMA), peso = creaPeso(liv, {}), key = await creaChiave(base + '/chiave.js');
  const evita = dentroParete(FORMA, L.zB), aria = {
    larga: creaAria(liv, L, { dentro: 'mezzo', fuori: 'esterna', zona: [-34, 34], zDentro: 25, zFuori: 25, profondo: 24, passo: 2.5, granello: 0.40, passoGap: 1.25, granelloGap: 0.27, evita, crepa: [2.4, 3.2] }),
    macro: creaAria(liv, L, { dentro: 'mezzo', fuori: 'esterna', zona: [-18, -3.5], zDentro: 6, zFuori: 5, profondo: 6.5, passo: 0.62, granello: 0.088, passoGap: 0.39, granelloGap: 0.08 }) };
  const keyG = new THREE.Group(), post = new THREE.Mesh(new THREE.BoxGeometry(1, 1, 1), new THREE.MeshStandardMaterial({ color: '#e8541a', roughness: 0.4, emissive: '#ff4a08', emissiveIntensity: 0.35 })), pesoG = new THREE.Group(); keyG.add(key); pesoG.add(peso, post); peso.rotation.x = Math.PI / 2; peso.position.z = 1; post.position.z = 0.5; peso.rotation.y = 0; post.castShadow = post.receiveShadow = true; post.userData.tinta = 'griglia'; post.userData.piatta = 0;
  key.scale.setScalar(6.2); key.rotation.set(Math.PI / 2, 0, 0); key.position.set(0, 3.05, 0); // punta nell'origine, impugnatura verso +y
  scene.add(cielo.mesh, parete, pareteT, tronco.gruppo, aria.larga.gruppo, aria.macro.gruppo, keyG, pesoG);
  // ---------------------------------------------------------------- tempi: ogni evento parte dalla parola
  const F = voce.frasi, w = (f, p, n = 0) => { const L = F[f].parole.filter((q) => q[0].toLowerCase().replace(/[^a-zà-ù]/g, '') === p); if (!L[n]) throw new Error(`parola ${p} assente nella frase ${f}`); return L[n][1]; }, inizio = (f) => F[f].inizio, fr = (t) => Math.round(t * 30) / 30;
  const T = [0, inizio(1) - 0.12, inizio(2) - 0.1, inizio(3) - 0.1, w(3, 'fuori') - 0.16, w(4, 'più') - 0.08, w(4, 'ogni') - 0.26, inizio(5) - 0.1, inizio(6) - 0.12, inizio(7) - 0.12, inizio(8) - 0.14, w(8, 'quella') - 0.12, inizio(9) - 0.12, inizio(10) - 0.12, w(10, 'tiene') - 0.12].map(fr), fine = fr(voce.durata), D = (i) => (T[i + 1] ?? fine);
  const h = [FORO.x, FORO.y, 0], sez = { taglio: 0, nascondi: { graffi: 1 } }, apre0 = { m: [1.2, -1.6, 2], az: -13, el: 1, d: 78 };
  const piani = [
    { da: T[0], ambiente: 'cabina', vivo: 0.5, fascia: 0.35, base: { brina: 1, bordi: 0.12 }, cam: [[-0.2, apre0], [0.75, { m: [0.6, -4, 1], az: -12, el: 0, d: 58 }], [w(0, 'buco') + 0.12, { m: h, az: -17, el: 5, d: 6.2 }], [D(0) + 0.2, { m: h, az: -24, el: 7, d: 4.6 }]] },
    { da: T[1], ambiente: 'tre', vivo: 0.6, base: { nascondi: { telaio: 1 }, separa: [0, 0, 0] }, cam: [[T[1], { m: [0, 3, -0.4], az: 30, el: 6, d: 92 }], [w(1, 'tre') + 0.5, { m: [-5, 4.6, -0.6], az: 56, el: 10, d: 150 }], [D(1), { m: [-5, 4.6, -0.6], az: 64, el: 11, d: 146 }]] },
    { da: T[2], ambiente: 'graffio', vivo: 0.6, fascia: 0.45, base: { brina: 1, bordi: 0.12 }, apertura: 0.006, cam: [[T[2], { m: [3.8, -6.6, 3.2], az: -24, el: 10, d: 46 }], [D(2), { m: [4.6, -7.0, 3.2], az: -33, el: 8, d: 30 }]] },
    { da: T[3], ambiente: 'tronco', vivo: 0.6, fascia: 0.5, cam: [[T[3], { m: [-40, 34, 0], az: 66, el: 9, d: 1250, fov: 38 }], [w(3, 'piena') + 0.6, { m: [-30, 26, -10], az: 72, el: 7, d: 1080, fov: 38 }], [D(3) + 0.15, { m: [-20, 24, -90], az: 77, el: 5, d: 640, fov: 38 }]] },
    { da: T[4], ambiente: 'sezione', vivo: 0.5, aria: 'larga', base: { ...sez, dentro: 1, colma: 0, fuori: 0.95 }, cam: [[T[4], { m: [0, 4.6, -0.6], az: 74, el: 6, d: 112 }], [w(4, 'spinge'), { m: [0, 4.2, 0.2], az: 68, el: 7, d: 101 }], [D(4), { m: [0, 4, 0.6], az: 65, el: 7, d: 97 }]] },
    { da: T[5], ambiente: 'peso', vivo: 0.5, su: 'z', apertura: 0.004, base: { nascondi: { graffi: 1, esterna: 1, telaio: 1 }, uno: 1, linee: 1 }, cam: [[T[5], { m: [2.5, -2.5, 2.9], az: 24, el: 9, d: 27 }], [D(5), { m: [2.5, -2.5, 2.6], az: 34, el: 13, d: 23.5 }]] },
    { da: T[6], ambiente: 'griglia', vivo: 0.5, base: { nascondi: { graffi: 1, esterna: 1 }, uno: 1, linee: 1 }, cam: [[T[6], { m: [1.6, -0.6, 0], az: 36, el: 13, d: 42 }], [D(6), { m: [0, 4.4, 0], az: 28, el: 8, d: 108 }]] },
    { da: T[7], ambiente: 'sezione', vivo: 0.4, aria: 'macro', campioni: 8, base: { ...sez, dentro: 1, fuori: RARA, preme: 1, carico: { mezzo: 1 }, frecce: { premeMacro: 1 } }, cam: [[T[7], { m: [0, -9.4, -0.4], az: 58, el: 8, d: 24 }], [w(5, 'mezzo') + 0.1, { m: [0, -10.1, -0.4], az: 66, el: 8, d: 12.5 }], [D(7), { m: [0, -10.2, -0.55], az: 72, el: 7, d: 10.4 }]] },
    { da: T[8], ambiente: 'sezione', vivo: 0.5, aria: 'macro', base: { ...sez, dentro: 1, fuori: RARA, colma: 99, preme: 1, carico: { mezzo: 1 }, frecce: { ugualiA: 0.001 } }, cam: [[T[8], { m: [0, -10.0, -0.1], az: 84, el: 5, d: 12.4 }], [D(8), { m: [0, -10.0, -0.1], az: 97, el: 4, d: 10.8 }]] },
    { da: T[9], ambiente: 'sezione', vivo: 0.5, aria: 'larga', base: { ...sez, dentro: 1, fuori: RARA, colma: 99, sagoma: 0 }, cam: [[T[9], { m: [0, 4, -1.5], az: 92, el: 4, d: 100 }], [D(9), { m: [0, 4, -2.6], az: 105, el: 6, d: 90 }]] },
    { da: T[10], ambiente: 'fuoriVetro', vivo: 0.5, base: { nascondi: { graffi: 1, telaio: 1 }, separa: [0, 0, 1.15], carico: { esterna: 0.55 } }, cam: [[T[10], { m: [3.5, 3.6, -6], az: 230, el: 8, d: 112 }], [D(10), { m: [3.5, 3.4, -6], az: 236, el: 9, d: 102 }]] },
    { da: T[11], ambiente: 'sezione', vivo: 0.5, aria: 'larga', base: { ...sez, dentro: 1, fuori: RARA, colma: 99, volo: 0.12, flette: { esterna: 0 } }, cam: [[T[11], { m: [0, 4, -4], az: 76, el: 6, d: 108 }], [D(11), { m: [0, 4, -1.6], az: 68, el: 7, d: 98 }]] },
    { da: T[12], ambiente: 'cabina', vivo: 0.6, fascia: 0.35, base: { appanna: 1, bordi: 0.12 }, cam: [[T[12], { m: [0.4, -5.4, 0], az: -9, el: 3, d: 46 }], [D(12), { m: [0.4, -1.6, 0], az: -5, el: 2, d: 72 }]] },
    { da: T[13], ambiente: 'tre', vivo: 0.5, base: { nascondi: { telaio: 1 }, separa: [1, 0, 1] }, cam: [[T[13], { m: [-5, 4.6, -0.6], az: 56, el: 10, d: 150 }], [D(13), { m: [0, -5.6, -0.2], az: 24, el: 6, d: 58 }]] },
    { da: T[14], ambiente: 'cabina', vivo: 0.25, fascia: 0.35, torna: true, base: { brina: 1, bordi: 0.12 }, cam: [[T[14], { m: h, az: -24, el: 7, d: 4.8 }], [T[14] + 0.45, { m: h, az: -21, el: 6, d: 7 }], [w(10, 'riserva') + 0.5, { m: [1.1, -1.8, 1.9], az: -13.3, el: 1.1, d: 74 }], [fine, apre0]] },
  ];
  const ant = 0.14, im = (piano, f, parola, evento, durata, args, altro) => ({ piano, f, parola, evento, durata, args, da: fr(w(f, parola, altro.n || 0) - ant), t: w(f, parola, altro.n || 0), ...altro });
  const LAS = ['graffi', 'mezzo', 'esterna', 'telaio'];
  const immagini = [
    im(0, 0, 'finestrino', 'avvicina', 0.5, {}, { da: 0, soggetto: [...LAS, 'parete', 'brina'], copre: 0.4, prima: 'finestrino intero, il forellino ha un fiore di brina attorno', dopo: 'la camera ci va incontro' }),
    im(0, 0, 'buco', 'avvicina', 0.7, {}, { soggetto: ['mezzo', 'graffi', 'brina', 'esterna'], copre: 0.4, prima: 'un puntino', dopo: 'il foro nel vetro, con brina e graffi veri' }),
    im(1, 1, 'tre', 'apreInFila', 1.3, { n: [1, 1, 1] }, { soggetto: LAS, copre: 0.25, prima: 'sembra un vetro solo', dopo: 'tre lastre intere, staccate, contate' }),
    im(2, 2, 'solo', 'graffia', 1.3, { durata: 1.3 }, { soggetto: ['graffi', 'chiave', 'graffio', 'parete', 'mezzo', 'esterna', 'telaio'], copre: 0.4, prima: 'lastra pulita, lato passeggero', dopo: 'una chiave la graffia, e basta', curva: ease.inOutSine }),
    im(3, 3, 'piena', 'accende', 0.8, { tronco: 1 }, { soggetto: ['fusoliera', 'cabina', 'aria'], copre: 0.25, prima: 'cabina tagliata a meta’, vuota', dopo: 'si riempie d’aria fitta; fuori quasi niente' }),
    im(4, 3, 'fuori', 'riempie', 1.0, { dove: 'fuori', da: 0.95, a: RARA }, { soggetto: ['esterna', 'mezzo', 'aria', 'telaio', 'parete'], copre: 0.25, prima: 'aria uguale dai due lati', dopo: 'fuori ne resta meno di un terzo' }),
    im(4, 4, 'spinge', 'spinge', 0.55, { frecce: ['largoMezzo'], preme: 1 }, { soggetto: ['esterna', 'mezzo', 'aria', 'frecce', 'telaio', 'parete'], copre: 0.25, prima: 'aria ferma', dopo: 'preme sulla lastra, che si accende' }),
    im(5, 4, 'mezzo', 'posa', 0.35, {}, { soggetto: ['mezzo', 'griglia', 'peso'], copre: 0.4, prima: 'un centimetro quadrato inciso nel vetro', dopo: 'un peso da mezzo chilo tutto li’ sopra' }),
    im(6, 4, 'ogni', 'accende', 1.05, { griglia: 40 }, { soggetto: ['mezzo', 'griglia', 'telaio', 'frecce'], copre: 0.25, prima: 'uno', dopo: 'tutti: la lastra intera sotto le frecce', curva: ease.inQuad }),
    im(7, 5, 'mezzo', 'indica', 0.35, { r: 0.44 }, { soggetto: ['mezzo', 'esterna', 'aria', 'frecce'], copre: 0.4, prima: 'lastra di mezzo sotto sforzo', dopo: 'il foro sta li’' }),
    im(7, 5, 'passare', 'attraversa', 0.9, {}, { soggetto: ['mezzo', 'aria', 'esterna', 'frecce'], copre: 0.4, prima: 'intercapedine vuota', dopo: 'si riempie dal foro', curva: ease.inOutSine }),
    im(8, 6, 'uguale', 'spinge', 0.75, { frecce: ['ugualiB'] }, { soggetto: ['mezzo', 'frecce', 'aria', 'esterna'], copre: 0.4, prima: 'spinta da un lato solo', dopo: 'spinte uguali: la lastra si spegne' }),
    im(8, 6, 'riposa', 'riposa', 0.5, {}, { soggetto: ['mezzo', 'aria', 'esterna', 'frecce'], copre: 0.4, prima: 'ultimo filo di arancio', dopo: 'vetro limpido e fermo' }),
    im(9, 7, 'spinta', 'carica', 1.2, { strato: 'esterna', da: 0, a: 1, fda: 0, flette: 3.0 }, { soggetto: ['esterna', 'mezzo', 'aria', 'frecce', 'telaio', 'parete', 'sagoma'], copre: 0.25, prima: 'dritta e limpida', dopo: 'accesa, con la pancia in fuori rispetto al tratteggio' }),
    im(10, 8, 'rompe', 'incrina', 0.33, {}, { soggetto: ['esterna', 'mezzo'], copre: 0.25, prima: 'lastra esterna accesa e intera', dopo: 'si spacca; dietro, quella col foro e’ intatta', curva: ease.outQuad }),
    im(11, 8, 'mezzo', 'carica', 0.6, { strato: 'mezzo', a: 1, flette: 0.7 }, { soggetto: ['mezzo', 'esterna', 'aria', 'frecce', 'telaio', 'parete'], copre: 0.25, prima: 'i pezzi volano via e l’aria scappa', dopo: 'quella di mezzo prende la spinta e regge' }),
    im(12, 9, 'esce', 'asciuga', 2.5, { a: 19 }, { soggetto: ['condensa', 'mezzo', 'graffi', 'esterna', 'parete'], copre: 0.4, prima: 'vetro appannato, gocce', dopo: 'il limpido si allarga dal foro', curva: ease.inOutSine }),
    im(13, 10, 'serve', 'chiudeInFila', 1.0, { n: [1, 0, 1] }, { soggetto: LAS, copre: 0.25, prima: 'tre lastre staccate', dopo: 'si richiudono attorno al foro' }),
    im(14, 10, 'riserva', 'allontana', 0.8, {}, { soggetto: [...LAS, 'parete', 'brina'], copre: 0.4, prima: 'il foro da vicino', dopo: 'la prima inquadratura' }),
  ]; for (const x of immagini) x.conta = true;
  // conseguenze dello stesso evento (nessuna parola nuova)
  const seg = (piano, da, durata, evento, args, curva) => ({ piano, da: fr(da), durata, evento, args, curva }), trova = (p, e) => immagini.find((x) => x.piano === p && x.evento === e), ug = trova(8, 'spinge').da, rott = trova(10, 'incrina').da;
  const azioni = [...immagini.filter((x) => EVENTI[x.evento] && x.evento !== 'accende' || x.piano === 6).map((x) => ({ ...x })),
    seg(1, trova(1, 'apreInFila').da + 1.0, 0.4, 'indica', {}),
    seg(4, trova(4, 'spinge').da + 0.12, 0.5, 'carica', { strato: 'mezzo', a: 1, flette: 0.4 }),
    seg(6, trova(6, 'accende').da, 1.05, 'spinge', { frecce: ['ogniCella'] }, ease.inQuad),
    seg(7, trova(7, 'attraversa').da - 0.25, 0.25, 'indica', { r: 0.44 }, (k) => 1 - k), seg(7, trova(7, 'attraversa').da + 0.3, 1.0, 'riempie', { dove: 'intercapedine', a: 6 }, ease.inOutSine), seg(7, trova(7, 'attraversa').da + 0.1, 0.6, 'spinge', { frecce: ['premeMacro'], da: 1, a: 0 }),
    seg(8, T[8] - 0.4, 0.5, 'spinge', { frecce: ['ugualiA'] }), seg(8, ug + 0.1, 1.15, 'carica', { strato: 'mezzo', da: 1, a: 0 }, ease.inOutSine), seg(8, ug, 0.5, 'calma', {}),
    seg(8, w(6, 'riposa') - 0.2, 0.9, 'lampo', { strato: 'mezzo', da: -17, a: -4 }, ease.inOutSine), seg(9, T[9] + 0.1, 0.5, 'spinge', { frecce: ['largoEsterna'] }), seg(9, trova(9, 'carica').da + 0.25, 0.4, 'ricorda', {}),
    seg(10, rott + 0.56, 1.0, 'cede', { durata: 1.0 * 0.5 }, (k) => k), seg(10, rott + 0.05, 0.5, 'carica', { strato: 'esterna', da: 0.55, a: 0.25 }), seg(10, T[10] + 0.05, 0.3, 'indica', { r: 1.5 }), seg(10, rott, 0.6, 'scuote', {}, (k) => k),
    seg(11, T[11], 2.6, 'cedeDa', { da: 0.12, durata: 2.4 }, (k) => k), seg(11, T[11], 0.5, 'carica', { strato: 'esterna', da: 0.25, a: 0 }), seg(11, trova(11, 'carica').da + 0.06, 0.55, 'spinge', { frecce: ['largoMezzo'], preme: 1 }),
    seg(13, T[13] + 0.1, 0.4, 'indica', {}),
  ].sort((a, b) => a.da - b.da);
  const eventi = { ...EVENTI, sorvola() {}, avvicina() {}, allontana() {}, posa() {}, riposa: (S, k) => { S.preme = 0; }, calma: (S, k) => { S.preme = 1 - k; }, scuote: (S, k) => { S.scossa = (1 - k) ** 2; }, cedeDa: (S, k, a) => { S.volo = a.da + 0.7 * a.durata * k; S.fuga = S.volo; } };

  // ---------------------------------------------------------------- ambienti: luce, fondo, chi c'e'
  const vis = (o) => { parete.visible = Boolean(o.parete); pareteT.visible = Boolean(o.pareteT); tronco.gruppo.visible = Boolean(o.tronco); L.gruppo.visible = !o.tronco; cielo.mesh.visible = Boolean(o.cielo); keyG.visible = Boolean(o.chiave); pesoG.visible = Boolean(o.peso); }, dir = (x, y, z) => Luce.dir.set(x, y, z).normalize(), con = (c) => { stage.finish.u.con.value = c; stage.finish.u.gain.value = 1; };
  const vuoto = (p, t, c, o = {}) => { vis(o.vis || {}); scene.environment = studio; scene.environmentIntensity = o.env ?? 0.62; scene.environmentRotation.set(0, (o.gira || 0), 0); chiave.intensity = o.k ?? 1.9; chiave.color.set('#fffaf3'); cupola.intensity = o.c ?? 1.15; cupola.color.set('#dfe8f5'); Luce.morbida = 0.2; Luce.r = o.r ?? Math.min(34, c.d * 0.42); const a = stage.camera.position; Luce.asse.set(a.x - c.m[0], 0, a.z - c.m[2]).normalize().multiplyScalar(0.8); Luce.asse.y = 0.75; Luce.asse.normalize(); con(o.con ?? 1.12); };
  const cabina = (p, t, c, o = {}) => { con(1.06); vis({ parete: 1, cielo: 1, ...o }); scene.environment = cielo.env; scene.environmentIntensity = 0.55; scene.environmentRotation.set(0, 0, 0); chiave.intensity = 1.5; chiave.color.set('#ffeeda'); dir(-0.75, 0.42, -0.5); Luce.morbida = 0.10; Luce.r = Math.max(6, Math.min(36, c.d * 0.5)); cupola.intensity = 0.62; cupola.color.set('#dbe6f5'); Luce.asse.set(-0.15, 0.5, 1).normalize(); const macro = smoothstep(40, 7, c.d); cielo.u.lod.value = 0.5; cielo.u.sfoca.value = macro; cielo.u.k.value = lerp(0.74, 0.40, macro); cielo.u.sat.value = 1.05; cielo.u.sc.value = 2 + 0.22 * (p.torna ? t - fine : t); };
  const ambienti = {
    cabina: (E, p, t, c) => cabina(p, t, c),
    graffio: (E, p, t, c) => { cabina(p, t, c, { chiave: 1 }); cielo.u.sfoca.value = 0.75; cielo.u.k.value = 0.27; chiave.intensity = 2.4; dir(-0.55, 0.55, 0.62); Luce.r = 16; },
    tronco: (E, p, t, c) => { con(1.10); vis({ tronco: 1, cielo: 1 }); scene.environment = studio; scene.environmentIntensity = 0.5; scene.environmentRotation.set(0, 0.6, 0); chiave.intensity = 2.0; chiave.color.set('#fff6ea'); dir(0.75, 0.75, 0.42); Luce.morbida = 0.12; Luce.r = 330; Luce.m.set(-90, 0, 0); cupola.intensity = 1.0; cupola.color.set('#dfe8f5'); Luce.asse.set(0.8, 0.5, 0.2).normalize(); cielo.u.lod.value = 0; cielo.u.sfoca.value = 0.25; cielo.u.k.value = 0.42; cielo.u.sat.value = 1.1; cielo.u.sc.value = 70 - 1.2 * (t - p.da); },
    tre: (E, p, t, c) => { vuoto(p, t, c, { env: 0.75 }); dir(0.75, 0.8, 0.55); },
    fuoriVetro: (E, p, t, c) => { vuoto(p, t, c, { env: 0.75, gira: 0.4 }); dir(-0.35, 0.8, -0.6); },
    sezione: (E, p, t, c) => { vuoto(p, t, c, { vis: { pareteT: p.aria === 'larga' }, k: 2.2, c: 1.0, env: 0.42, con: 1.10, r: Math.max(8, Math.min(48, c.d * 0.55)) }); dir(0.85, 0.75, 0.55); },
    peso: (E, p, t, c) => { vuoto(p, t, c, { vis: { peso: 1 }, k: 2.2, c: 0.9, env: 0.7, r: 12 }); dir(-0.45, -0.55, 0.9); Luce.asse.set(0, -0.3, 1).normalize(); },
    griglia: (E, p, t, c) => { vuoto(p, t, c, { k: 2.0, c: 1.0, env: 0.5 }); dir(-0.4, 0.75, 0.8); },
  };
  piani.forEach((p, i) => { p.piano = i; });
  const scossa = (S, t) => { if (!(S.scossa > 0)) return; const k = S.scossa * 0.55, a = t * 61; stage.camera.position.x += Math.sin(a) * k; stage.camera.position.y += Math.sin(a * 1.31 + 1) * k; stage.camera.updateMatrixWorld(); };
  function applica(S, p, t) {
    liv.uT.value = t; if (L.gruppo.visible) L.posa(S); else liv.uX.value = 1e3; for (const [n, a] of Object.entries(aria)) { a.gruppo.visible = p.aria === n; if (a.gruppo.visible) a.posa(S); } scossa(S, t);
    if (tronco.gruppo.visible) { const e = trova(3, 'accende'), k = ease.inOutSine(clamp01((t - e.da) / e.durata)); tronco.aria(k, smoothstep(0.3, 1, k), t); }
    if (keyG.visible) { const g = trova(2, 'graffia'), k = ease.outCubic(clamp01((t - T[2] + 0.25) / (g.da - T[2] + 0.2))), r = ease.inOutSine(clamp01((t - g.da) / g.durata)), via = ease.inCubic(clamp01((t - g.da - g.durata - 0.05) / 0.5)), cu = L.graffio.userData.curva.getPointAt(clamp01(r)), z = L.per.graffi.z + 0.135; keyG.position.set(cu.x + (1 - k) * 4 + via * 1.5, cu.y + (1 - k) * 2.5, z + (1 - k) * 5 + via * 1.6); keyG.rotation.set(0.72 + 0.015 * Math.sin(r * 40), 0, -0.55 + 0.05 * Math.sin(r * 9), 'ZXY'); }
    if (pesoG.visible) { const e = trova(5, 'posa'), k = clamp01((t - T[5] + 0.12) / (e.da + e.durata * 0.5 - T[5] + 0.12)), q = k * k, dopo = Math.max(0, t - e.da - e.durata * 0.5), rim = 0.10 * Math.exp(-dopo * 9) * Math.abs(Math.sin(dopo * 22)); pesoG.position.set(UNO[0] + 0.5, UNO[1] + 0.5, L.per.mezzo.q.s / 2 + 0.02); peso.position.z = 1 + 9 * (1 - q) + (k >= 1 ? rim : 0); }
  }
  // ---------------------------------------------------------------- testi
  const sotto = gruppi(voce, RIGHE); for (const g of sotto) for (const x of T) if (x > g.da + 0.3 && x < g.a && x > g.a - 0.3 && x > F[g.frase].fine - 0.05) g.a = x; // la scritta non scavalca il taglio
  const giu = (n) => () => L.punto(n, 0, -FORMA.h / 2 - 1.2, 0), conta = trova(1, 'apreInFila').da;
  const etichette = [
    ...['graffi', 'mezzo', 'esterna'].map((n, i) => ({ testo: String(i + 1), da: conta + 0.55 + i * 0.22, a: D(1), punto: giu(n), dy: 3, size: 7 })),
    { testo: 'dentro', da: T[4] + 0.1, a: D(4), fisso: [0.17, 0.635], size: 5.2 }, { testo: 'fuori', da: trova(4, 'riempie').da, a: D(4), fisso: [0.84, 0.635], size: 5.2 },
    { testo: `${CHILI.toFixed(2).replace('.', ',')} kg`, da: trova(5, 'posa').da + 0.12, a: D(5), fisso: [0.25, 0.60], size: 9.5 },
    { testo: 'curva esagerata', da: trova(9, 'carica').da + 0.7, a: D(9), fisso: [0.76, 0.60], size: 5, forte: false },
    { testo: 'riserva', da: w(8, 'pronta') - 0.14, a: D(11), punto: () => L.punto('mezzo', 0, -4, 0), filo: [20, 15], size: 6 },
  ];
  const misure = [{ da: trova(5, 'posa').da + 0.05, a: D(5), punti: () => [L.punto('mezzo', UNO[0], UNO[1] - 0.12, 1), L.punto('mezzo', UNO[0] + 1, UNO[1] - 0.12, 1)], scrivi: (cm, n) => [[n(cm, 0), 1], [' cm', 0]] }];
  const video = creaVideo(E, { liv, frasi: F, sotto, ySotto: 0.196, piani, immagini, azioni, eventi, etichette, misure, ambienti, applica, durata: fine });
  return { ...video, E, L, immagini, piani, azioni, T, fine, SPEC, lastre: { creaLastre, creaAria, EVENTI }, PA };
}
window.__crea = crea;
