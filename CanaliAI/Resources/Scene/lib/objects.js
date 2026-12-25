// Oggetti riconoscibili costruiti in modo procedurale (nessun file, nessuna licenza): ogni frase puo' mostrare cio' di cui parla.
// Un oggetto e' un gruppo di parti con un materiale "vero" (metallo, plastica, vetro...); il look lo reinterpreta.
import { THREE, rng } from './stage.js';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { LineSegments2 } from 'three/addons/lines/LineSegments2.js';
import { LineSegmentsGeometry } from 'three/addons/lines/LineSegmentsGeometry.js';
import { LineMaterial } from 'three/addons/lines/LineMaterial.js';

const TAU = Math.PI * 2;
const V2 = (x, y) => new THREE.Vector2(x, y);

/** Segmenti spessi (px CSS). positions = [x,y,z, x,y,z, ...] a coppie. */
export function fatLines(positions, color, width, k = 1, opacity = 1) {
  const g = new LineSegmentsGeometry(); g.setPositions(positions);
  const m = new LineMaterial({ color: 0xffffff, linewidth: width, transparent: opacity < 1, opacity, fog: true });
  m.color.set(color).multiplyScalar(k);
  const l = new LineSegments2(g, m); l.userData.isLine = true; l.frustumCulled = false;
  return l;
}

/** Costruttore di parti: B.box(...).at(x,y,z).rot(...) aggiunge al gruppo corrente. */
export class Builder {
  constructor(mat, L) { this.mat = mat; this.L = L; this.lines = L.name === 'blueprint' || L.name === 'neon'; this.group = new THREE.Group(); this.n = 0; }
  add(geo, kind, color, wireGeo, angle = 28) {
    const m = new THREE.Mesh(geo, this.mat(kind, color));
    m.castShadow = kind !== 'glass' && kind !== 'glow'; m.receiveShadow = kind !== 'glow';
    if (this.lines && !(this.L.name === 'neon' && (kind === 'glow' || this.noLine))) {
      const e = new THREE.EdgesGeometry(wireGeo || geo, wireGeo ? 1 : angle);
      if (e.attributes.position.count) {
        const { P, name } = this.L;
        const ln = name === 'blueprint' ? fatLines(e.attributes.position.array, kind === 'glow' ? P.a : P.line, kind === 'glass' ? 0.8 : 1.35)
          : fatLines(e.attributes.position.array, this.n % 3 === 2 ? P.b : P.a, 1.2, this.n % 3 === 2 ? 2.4 : 1.7);
        ln.userData.edges = true; m.add(ln);
      }
      if (wireGeo) wireGeo.dispose(); e.dispose();
    }
    this.n++;
    this.group.add(m);
    m.at = (x = 0, y = 0, z = 0) => { m.position.set(x, y, z); return m; };
    m.rot = (x = 0, y = 0, z = 0) => { m.rotation.set(x, y, z); return m; };
    m.sc = (x = 1, y = x, z = x) => { m.scale.set(x, y, z); return m; };
    return m;
  }
  box(w, h, d, kind, color, r = 0.05) {
    if (this.lines) return this.add(new THREE.BoxGeometry(w, h, d), kind, color);
    const rr = Math.min(r * (this.L.name === 'pastel' ? 2 : 1), Math.min(w, h, d) * 0.48);
    return this.add(new RoundedBoxGeometry(w, h, d, 4, rr), kind, color);
  }
  cyl(rt, rb, h, kind, color, seg = 48) { return this.add(new THREE.CylinderGeometry(rt, rb, h, seg), kind, color); }
  sph(r, kind, color, deform) { if (deform) { const g = deform(new THREE.SphereGeometry(r, 96, 64)); return this.add(g, kind, color, this.lines ? deform(new THREE.SphereGeometry(r, 20, 12)) : null); } return this.add(new THREE.SphereGeometry(r, 48, 32), kind, color, this.lines && this.L.name === 'blueprint' ? new THREE.SphereGeometry(r, 14, 9) : this.lines ? new THREE.SphereGeometry(r, 8, 4) : null); }
  tor(R, r, kind, color, arc = TAU) { return this.add(new THREE.TorusGeometry(R, r, 20, 72, arc), kind, color, this.lines ? new THREE.TorusGeometry(R, r, 4, 40, arc) : null); }
  cap(r, l, kind, color) { return this.add(new THREE.CapsuleGeometry(r, l, 12, 32), kind, color, this.lines ? new THREE.CapsuleGeometry(r, l, 3, 10) : null); }
  /** Profilo ruotato. smooth = profilo morbido (frutta, gocce); inside = superficie interna (tazze). */
  lathe(pts, kind, color, { smooth = false, inside = false, seg = 64 } = {}) {
    let p = pts.map(([x, y]) => V2(x, y));
    if (smooth) p = new THREE.SplineCurve(p).getPoints(40).map((v) => V2(Math.max(0.001, v.x), v.y));
    if ((p[0].y > p.at(-1).y) !== inside) p.reverse();   // dal basso in alto = normali verso l'esterno
    return this.add(new THREE.LatheGeometry(p, seg), kind, color, this.lines ? new THREE.LatheGeometry(smooth ? p.filter((_, i) => i % 5 === 0) : p, 14) : null);
  }
  ext(shape, depth, kind, color, bevel = 0.04) {
    const g = new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: !this.lines && bevel > 0, bevelSize: bevel, bevelThickness: bevel, bevelSegments: 4, curveSegments: 24 });
    g.translate(0, 0, -depth / 2);
    return this.add(g, kind, color);
  }
  tube(pts, r, kind, color, closed = false) {
    const c = new THREE.CatmullRomCurve3(pts.map((p) => new THREE.Vector3(...p)), closed), n = Math.max(24, pts.length * 10);
    return this.add(new THREE.TubeGeometry(c, n, r, 12, closed), kind, color, this.lines ? new THREE.TubeGeometry(c, Math.round(n / 2), r, 4, closed) : null);
  }
  poly(geo, kind, color) { return this.add(geo, kind, color, null, 5); }
}

function shape(fn) { const s = new THREE.Shape(); fn(s); return s; }
const poly = (pts) => shape((s) => { pts.forEach(([x, y], i) => (i ? s.lineTo(x, y) : s.moveTo(x, y))); s.closePath(); });
const heartShape = () => shape((s) => { s.moveTo(0, -1.05); s.bezierCurveTo(-0.5, -0.55, -1.15, -0.1, -1.15, 0.45); s.bezierCurveTo(-1.15, 1.05, -0.35, 1.2, 0, 0.62); s.bezierCurveTo(0.35, 1.2, 1.15, 1.05, 1.15, 0.45); s.bezierCurveTo(1.15, -0.1, 0.5, -0.55, 0, -1.05); });
const gearShape = (n, r0, r1, hole) => { const s = new THREE.Shape(); for (let i = 0; i < n; i++) { const a = (i / n) * TAU, w = TAU / n; for (const [f, r] of [[0, r0], [0.22, r0], [0.3, r1], [0.7, r1], [0.78, r0]]) { const x = Math.cos(a + f * w) * r, y = Math.sin(a + f * w) * r; if (i || f) s.lineTo(x, y); else s.moveTo(x, y); } } s.closePath(); const h = new THREE.Path(); h.absarc(0, 0, hole, 0, TAU, true); s.holes.push(h); return s; };
const starShape = (n, R, r) => poly(Array.from({ length: n * 2 }, (_, i) => { const a = Math.PI / 2 + (i * Math.PI) / n, q = i % 2 ? r : R; return [Math.cos(a) * q, Math.sin(a) * q]; }));

// [etichetta italiana, categoria, radici di parole ("=" parola esatta, "~" parola generica: indizio debole, "?" generica ed esatta), costruttore]
export const OBJECTS = {
  phone: ['Telefono', 'tech', 'telefon smartphone cellular iphone =app social whatsapp instagram tiktok notific', (b) => {
    b.box(1.3, 2.6, 0.16, 'metal', '#8d929b', 0.08); b.box(1.2, 2.48, 0.03, 'plastic', '#0b0d12', 0.012).at(0, 0, 0.08);
    ['#ff5a5f', '#ffb400', '#34c759', '#0a84ff', '#af52de', '#ff9f0a', '#5ac8fa', '#ff375f', '#30d158'].forEach((c, i) => b.box(0.27, 0.27, 0.05, 'plastic', c, 0.024).at(-0.36 + (i % 3) * 0.36, 0.62 - Math.floor(i / 3) * 0.4, 0.105));
    b.box(0.9, 0.28, 0.04, 'plastic', '#e8eaee', 0.02).at(0, -0.95, 0.1); b.box(0.32, 0.07, 0.03, 'plastic', '#2a2d33', 0.015).at(0, 1.1, 0.1); }],
  laptop: ['Computer', 'tech', 'computer laptop portatil programm codic softwar =pc internet =web =sito =siti browser ~scriv ~lavor', (b) => {
    b.box(2.5, 0.12, 1.65, 'metal', '#b9bec6', 0.05); b.box(2.5, 1.65, 0.09, 'metal', '#b9bec6', 0.04).at(0, 0.83, -0.96).rot(-0.2);
    b.box(2.34, 1.48, 0.03, 'plastic', '#10141d', 0.01).at(0, 0.84, -0.9).rot(-0.2);
    const g = ['#5ad1ff', '#ffd166', '#7ee787', '#ff7b72', '#d2a8ff'], w = [0.9, 1.3, 0.7, 1.1, 0.5, 1.2, 0.8];
    w.forEach((x, i) => { const y = 1.36 - i * 0.17; b.box(x, 0.065, 0.02, 'plastic', g[i % 5], 0.008).at(-0.95 + x / 2 + (i % 3) * 0.14, y, -0.875 - (y - 0.84) * 0.2); });
    for (let r = 0; r < 4; r++) for (let c = 0; c < 10; c++) b.box(0.17, 0.04, 0.17, 'plastic', '#2b2f38', 0.015).at(-0.95 + c * 0.211, 0.075, -0.52 + r * 0.21);
    b.box(0.75, 0.02, 0.42, 'metal', '#a3a8b0', 0.01).at(0, 0.062, 0.56); }],
  chip: ['Processore', 'tech', 'chip process =gpu =cpu semicondutt transistor silicio hardware =ai intelligen neural algoritm machine model', (b) => {
    b.box(2.5, 0.12, 2.5, 'plastic', '#14603f', 0.03); b.box(1.5, 0.2, 1.5, 'plastic', '#1b1e25', 0.03).at(0, 0.15, 0); b.box(1.05, 0.08, 1.05, 'metal', '#c9ced6', 0.02).at(0, 0.28, 0);
    b.box(0.42, 0.05, 0.42, 'glow', '#5ad1ff', 0.01).at(0, 0.34, 0);
    for (let i = 0; i < 9; i++) { const p = -0.62 + i * 0.155; for (const s of [-1, 1]) { b.box(0.07, 0.05, 0.26, 'gold', '#ffc75a', 0.01).at(p, 0.09, s * 0.88); b.box(0.26, 0.05, 0.07, 'gold', '#ffc75a', 0.01).at(s * 0.88, 0.09, p); } }
    [[-1, -1], [1, 1], [-1, 1]].forEach(([x, z]) => b.cyl(0.09, 0.09, 0.16, 'metal', '#b7bcc4', 24).at(x * 1.08, 0.14, z * 1.08)); b.group.rotation.x = 0.62; }],
  robot: ['Robot', 'tech', 'robot android automat chatgpt chatbot assistent futur', (b) => {
    b.box(1.5, 1.15, 1.1, 'plastic', '#f2f4f7', 0.24).at(0, 0.95); b.box(1.2, 0.62, 0.1, 'plastic', '#12151d', 0.045).at(0, 0.97, 0.54);
    b.sph(0.13, 'glow', '#4fd6ff').at(-0.29, 1, 0.58); b.sph(0.13, 'glow', '#4fd6ff').at(0.29, 1, 0.58); b.cyl(0.035, 0.035, 0.35, 'metal', '#9aa0aa', 16).at(0, 1.68); b.sph(0.11, 'plastic', '#ff5a4f').at(0, 1.9);
    for (const s of [-1, 1]) { b.cyl(0.17, 0.17, 0.16, 'metal', '#9aa0aa', 32).at(s * 0.8, 0.95).rot(0, 0, Math.PI / 2); b.cap(0.15, 0.6, 'plastic', '#dfe3e9').at(s * 0.86, -0.35, 0).rot(0, 0, s * 0.18); }
    b.cyl(0.18, 0.22, 0.2, 'metal', '#9aa0aa', 32).at(0, 0.3); b.box(1.25, 1.05, 0.85, 'plastic', '#f2f4f7', 0.2).at(0, -0.3); b.cyl(0.2, 0.2, 0.06, 'glow', '#ffb03a', 32).at(0, -0.2, 0.44).rot(Math.PI / 2);
    b.cap(0.2, 0.25, 'plastic', '#5b6472').at(-0.32, -1.05); b.cap(0.2, 0.25, 'plastic', '#5b6472').at(0.32, -1.05); }],
  server: ['Server', 'tech', 'server =dati =dato database cloud datacenter archivi memori', (b) => {
    for (let i = 0; i < 4; i++) { const y = -0.95 + i * 0.63; b.box(1.9, 0.55, 1.3, 'metal', '#5b6679', 0.05).at(0, y); for (let k = 0; k < 6; k++) b.box(0.13, 0.34, 0.04, 'plastic', '#171a21', 0.01).at(-0.75 + k * 0.18, y, 0.66); b.sph(0.05, 'glow', '#57e389').at(0.55, y, 0.67); b.sph(0.05, 'glow', '#ffb03a').at(0.73, y, 0.67); } }],
  brain: ['Cervello', 'health', 'cervell mente neuron psicolog pensier memoria ~pensa ~apprend ~impar =sonno sogn emozion ansia stress', (b) => {
    const pink = '#f0a0a4';
    for (const s of [-1, 1]) { const m = b.sph(1, 'plastic', pink, (geo) => { const p = geo.attributes.position, v = new THREE.Vector3();
      for (let i = 0; i < p.count; i++) { v.fromBufferAttribute(p, i); const n = Math.sin(v.x * 7 + 2 * Math.sin(v.y * 6 + s)) * Math.sin(v.y * 8 + 2.2 * Math.sin(v.z * 5)) ; v.multiplyScalar(1 + 0.055 * Math.sign(n) * Math.pow(Math.abs(n), 0.45)); p.setXYZ(i, v.x, v.y, v.z); }
      geo.computeVertexNormals(); return geo; }); m.at(s * 0.44, 0.15, 0).sc(0.62, 0.82, 1.12); }
    b.sph(0.5, 'plastic', '#d98488').at(0, -0.52, -0.55).sc(1.15, 0.7, 0.8); b.cap(0.17, 0.5, 'plastic', '#e8b9a8').at(0, -0.85, -0.25).rot(-0.3); b.group.rotation.y = -0.7; }],
  heart: ['Cuore', 'health', 'cuor amor battit sentiment relazion coppia pression circolaz', (b) => { b.ext(heartShape(), 0.5, 'plastic', '#e0263c', 0.24); }],
  dna: ['DNA', 'health', '=dna genetic =geni gene cellul evoluzion molecol biolog virus batter', (b) => {
    const n = 22, A = [], B2 = []; for (let i = 0; i <= n; i++) { const a = i * 0.48, y = -1.35 + (i / n) * 2.7; A.push([Math.cos(a) * 0.62, y, Math.sin(a) * 0.62]); B2.push([-Math.cos(a) * 0.62, y, -Math.sin(a) * 0.62]); }
    b.tube(A, 0.09, 'plastic', '#2f7de1'); b.tube(B2, 0.09, 'plastic', '#e5484d');
    const cs = ['#ffd166', '#7ee0b5', '#c792ea', '#ff9f6e']; A.forEach((p, i) => { b.cyl(0.045, 0.045, 1.2, 'plastic', cs[i % 4], 12).at(0, p[1], 0).rotation.set(0, -i * 0.48, Math.PI / 2, 'YXZ'); }); }],
  pill: ['Capsula', 'health', 'farmac medicin pillol cura malatt vitamin salut dottor medic ospedal integrat', (b) => {
    b.cap(0.55, 0, 'plastic', '#fff'); b.group.clear(); const h = (c, s) => b.lathe([[0.001, 1.25], ...Array.from({ length: 12 }, (_, i) => { const a = (i + 1) / 12 * Math.PI / 2; return [Math.sin(a) * 0.56, 0.69 + Math.cos(a) * 0.56]; }), [0.56, 0]], 'plastic', c).rot(s < 0 ? Math.PI : 0); h('#e5383b', 1); h('#f7f5f0', -1); b.group.rotation.z = -0.55;
    b.cyl(0.4, 0.4, 0.16, 'plastic', '#f7f5f0').at(0.95, -0.55, 0.45).rot(1.2, 0, 0.2); b.cyl(0.4, 0.4, 0.16, 'plastic', '#ffd166').at(-0.95, 0.6, 0.3).rot(1.4, 0, -0.5); }],
  dumbbell: ['Manubrio', 'health', 'palestr muscol allen fitness =sport forza dimagr =peso calori esercizi', (b) => {
    b.cyl(0.11, 0.11, 2.3, 'metal', '#c5cad2').rot(0, 0, Math.PI / 2); for (const s of [-1, 1]) { [[0.55, 0.62], [0.78, 0.5], [0.97, 0.36]].forEach(([x, r]) => b.cyl(r, r, 0.19, 'matte', '#24272e').at(s * x, 0, 0).rot(0, 0, Math.PI / 2)); b.cyl(0.63, 0.63, 0.04, 'plastic', '#e5383b').at(s * 0.44, 0, 0).rot(0, 0, Math.PI / 2); } b.group.rotation.y = 0.5; b.group.rotation.z = 0.3; }],
  person: ['Persona', 'generic', 'person uomo uomini donna donne =gente umano uman amic famigli bambin =tu nessun tutti', (b) => {
    const c = ['#2f6fdb', '#e76f51', '#2a9d8f']; [[0, 0, 0.25, 1], [-0.85, -0.2, -0.45, 0.8], [0.85, -0.2, -0.45, 0.8]].forEach(([x, y, z, s], i) => { b.sph(0.4 * s, 'plastic', '#f0c8a6').at(x, 0.95 * s + y, z); b.lathe([[0.001, 0.52], [0.24, 0.48], [0.44, 0.25], [0.52, -0.2], [0.55, -1.05], [0.5, -1.12], [0.001, -1.12]].map(([a, q]) => [a * s, q * s]), 'plastic', c[i], { smooth: true }).at(x, y - (1 - s) * 0.92 + 0.0, z); }); }],
  book: ['Libro', 'culture', 'libr legger lettur studi scuol ~scriv ~stori ~impar cultur univers lezion parol lingu', (b) => {
    const cs = [['#8c2f39', 2.2, 0.42, 1.5, 0.12], ['#1d4e6b', 2.0, 0.34, 1.4, -0.16], ['#c98a1b', 1.8, 0.38, 1.3, 0.3]]; let y = -0.75;
    cs.forEach(([c, w, h, d, r]) => { const g = new Builder(b.mat, b.L); g.box(w, 0.06, d, 'plastic', c, 0.02).at(0, h / 2 - 0.03); g.box(w, 0.06, d, 'plastic', c, 0.02).at(0, -h / 2 + 0.03); g.box(0.07, h, d, 'plastic', c, 0.03).at(-w / 2 + 0.03); g.box(w - 0.14, h - 0.1, d - 0.12, 'matte', '#f5efdf', 0.01).at(0.02); g.group.position.y = y + h / 2; g.group.rotation.y = r; b.group.add(g.group); y += h + 0.01; });
    const o = new Builder(b.mat, b.L), pg = (s) => shape((q) => { q.moveTo(0, 0); q.bezierCurveTo(s * 0.35, 0.3, s * 0.8, 0.22, s * 1.15, 0.06); q.lineTo(s * 1.15, 0.0); q.bezierCurveTo(s * 0.8, 0.14, s * 0.35, 0.2, 0, -0.08); }); for (const s of [-1, 1]) o.ext(pg(s), 1.35, 'matte', '#fbf6e9', 0.005); o.group.position.set(0, y + 0.1, 0); o.group.rotation.set(0.35, 0.1, 0); b.group.add(o.group); }],
  clock: ['Orologio', 'time', 'orolog ?ora =ore minut second =tempo ritard puntual sveglia velocita', (b) => {
    b.cyl(1.25, 1.25, 0.3, 'metal', '#c2a15a', 96).rot(Math.PI / 2); b.cyl(1.1, 1.1, 0.04, 'matte', '#fbf8f0', 96).at(0, 0, 0.15).rot(Math.PI / 2); b.tor(1.2, 0.08, 'metal', '#d8b766').at(0, 0, 0.15);
    for (let i = 0; i < 12; i++) { const a = (i / 12) * TAU, l = i % 3 ? 0.12 : 0.24; b.box(i % 3 ? 0.04 : 0.07, l, 0.03, 'plastic', '#20242c', 0.01).at(Math.sin(a) * (1.02 - l / 2), Math.cos(a) * (1.02 - l / 2), 0.185).rot(0, 0, -a); }
    const hand = (l, w, c, z, a) => { const m = b.box(w, l, 0.03, 'plastic', c, 0.01); m.geometry.translate(0, l / 2 - 0.08, 0); if (m.children[0]) m.children[0].position.y = l / 2 - 0.08; return m.at(0, 0, z).rot(0, 0, a); };
    b.group.userData.hands = [hand(0.6, 0.09, '#20242c', 0.21, 1.05), hand(0.88, 0.06, '#20242c', 0.24, -0.6), hand(0.95, 0.025, '#d3213a', 0.27, 2.2)]; b.cyl(0.07, 0.07, 0.1, 'metal', '#d8b766', 24).at(0, 0, 0.25).rot(Math.PI / 2); }],
  hourglass: ['Clessidra', 'time', 'clessidr attes aspett pazien scadenz =anni =anno secol durat eterni', (b) => {
    for (const s of [-1, 1]) { b.cyl(0.85, 0.85, 0.16, 'matte', '#8a5a34').at(0, s * 1.3); b.cyl(0.74, 0.78, 0.08, 'matte', '#a26c40').at(0, s * 1.19); }
    for (let i = 0; i < 3; i++) { const a = i / 3 * TAU + 0.5; b.cyl(0.055, 0.055, 2.5, 'matte', '#8a5a34', 16).at(Math.cos(a) * 0.72, 0, Math.sin(a) * 0.72); }
    b.lathe([[0.001, -0.62], [0.3, -0.78], [0.55, -1.0], [0.57, -1.13], [0.001, -1.13]], 'matte', '#e8b04b'); b.lathe([[0.001, 0.05], [0.12, 0.2], [0.42, 0.48], [0.5, 0.62], [0.001, 0.6]], 'matte', '#e8b04b'); b.cyl(0.02, 0.02, 0.7, 'matte', '#e8b04b', 8).at(0, -0.3);
    b.lathe([[0.6, 1.14], [0.62, 0.85], [0.5, 0.5], [0.12, 0.08], [0.07, 0], [0.12, -0.08], [0.5, -0.5], [0.62, -0.85], [0.6, -1.14]], 'glass', '#dff1ff'); }],
  coins: ['Monete', 'money', 'sold denar =euro dollar monet guadagn ricc =costo ~costa pagar stipend =prezzo prezz econom risparmi invest banc bitcoin cript milionar tasse', (b) => {
    const r = rng(9); [[-0.75, 0.3, 5], [0.15, -0.15, 9], [0.95, 0.35, 3]].forEach(([x, z, n]) => { for (let i = 0; i < n; i++) { b.cyl(0.46, 0.46, 0.13, 'gold', '#ffc75a', 56).at(x + (r() - 0.5) * 0.07, -0.95 + i * 0.142, z + (r() - 0.5) * 0.07); b.noLine = true; b.tor(0.43, 0.02, 'gold', '#ffc75a').at(b.group.children.at(-1).position.x, -0.95 + i * 0.142 + 0.066, b.group.children.at(-1).position.z).rot(Math.PI / 2); b.noLine = false; } });
    b.cyl(0.62, 0.62, 0.12, 'gold', '#ffc75a', 72).at(0.62, -0.42, 0.85).rot(Math.PI / 2 - 0.25, 0, 0.1); b.box(0.09, 0.62, 0.05, 'gold', '#ffc75a', 0.02).at(0.62, -0.4, 0.93).rot(-0.25); }],
  chartup: ['Crescita', 'money', 'cresc aument mercat borsa azion vendit success guadagna percentual statistic business aziend impres', (b) => {
    [0.7, 1.05, 1.0, 1.5, 2.1].forEach((h, i) => b.box(0.36, h, 0.36, 'plastic', i === 4 ? '#22a06b' : '#8fb8e8', 0.04).at(-1 + i * 0.5, h / 2 - 1.2, 0)); b.tube([[-1.15, -0.1, 0.4], [-0.5, 0.35, 0.4], [0, 0.25, 0.4], [0.55, 0.85, 0.4], [1.1, 1.35, 0.4]], 0.055, 'plastic', '#e5383b'); b.poly(new THREE.ConeGeometry(0.17, 0.32, 32), 'plastic', '#e5383b').at(1.2, 1.46, 0.4).rot(0, 0, -0.82); }],
  house: ['Casa', 'city', '=casa =case abitaz affitt mutuo immobil apparta arred cucin =tetto', (b) => {
    b.box(1.9, 1.2, 1.5, 'matte', '#f3e3c8', 0.03).at(0, -0.45); b.ext(poly([[-1.2, 0], [1.2, 0], [0, 1.0]]), 1.8, 'matte', '#b5432e', 0.03).at(0, 0.18, 0); b.box(0.26, 0.7, 0.26, 'matte', '#8a4a38', 0.02).at(0.55, 0.85, -0.2);
    b.box(0.42, 0.78, 0.08, 'plastic', '#2f5d50', 0.02).at(0, -0.65, 0.76); b.sph(0.035, 'gold', '#ffc75a').at(0.13, -0.65, 0.83); for (const s of [-1, 1]) { b.box(0.44, 0.44, 0.06, 'glow', '#ffd98a', 0.02).at(s * 0.6, -0.35, 0.755); b.box(0.5, 0.05, 0.09, 'matte', '#ffffff', 0.01).at(s * 0.6, -0.6, 0.77); b.box(0.04, 0.44, 0.08, 'matte', '#ffffff', 0.01).at(s * 0.6, -0.35, 0.76); } b.box(2.6, 0.12, 2.1, 'matte', '#7fae5a', 0.05).at(0, -1.1); }],
  car: ['Auto', 'transport', '=auto automobil macchin ~guid motor tesla ferrari patent traffic elettric ~strad', (b) => {
    const body = shape((s) => { s.moveTo(-1.45, -0.28); s.lineTo(-1.45, 0.08); s.bezierCurveTo(-1.4, 0.25, -1.1, 0.27, -0.85, 0.3); s.bezierCurveTo(-0.55, 0.62, -0.35, 0.72, 0.0, 0.72); s.bezierCurveTo(0.45, 0.72, 0.65, 0.5, 0.85, 0.28); s.bezierCurveTo(1.2, 0.24, 1.45, 0.15, 1.47, -0.05); s.lineTo(1.45, -0.28); s.closePath(); });
    b.ext(body, 1.05, 'plastic', '#c8102e', 0.09); const win = shape((s) => { s.moveTo(-0.68, 0.32); s.bezierCurveTo(-0.45, 0.58, -0.3, 0.63, 0, 0.63); s.bezierCurveTo(0.35, 0.63, 0.5, 0.48, 0.66, 0.31); s.closePath(); }); b.ext(win, 1.26, 'plastic', '#11151c', 0.005);
    b.box(0.06, 0.4, 1.28, 'plastic', '#c8102e', 0.01).at(0.02, 0.48, 0);
    for (const x of [-0.88, 0.88]) for (const z of [-0.52, 0.52]) { b.cyl(0.33, 0.33, 0.24, 'matte', '#16181c').at(x, -0.32, z).rot(Math.PI / 2); b.cyl(0.19, 0.19, 0.26, 'metal', '#cfd4db', 10).at(x, -0.32, z * 1.02).rot(Math.PI / 2); }
    for (const z of [-0.38, 0.38]) { b.box(0.07, 0.11, 0.24, 'glow', '#fff2c9', 0.02).at(1.53, 0.05, z); b.box(0.07, 0.1, 0.26, 'glow', '#ff3b30', 0.02).at(-1.52, 0.06, z); } b.group.rotation.y = -0.65; }],
  rocket: ['Razzo', 'space', 'razz spazial =nasa spacex lanci =luna =marte astronaut missil decoll', (b) => {
    b.lathe([[0.001, 1.6], [0.12, 1.42], [0.3, 1.05], [0.42, 0.55], [0.46, 0], [0.42, -0.6], [0.34, -0.95], [0.001, -0.96]], 'plastic', '#f1f3f6'); b.lathe([[0.001, 1.62], [0.13, 1.42], [0.31, 1.06], [0.001, 1.06]], 'plastic', '#e5383b'); b.tor(0.2, 0.05, 'metal', '#aab0b9').at(0, 0.38, 0.44); b.sph(0.18, 'plastic', '#1f4e79').at(0, 0.38, 0.4).sc(1, 1, 0.4);
    const fin = shape((s) => { s.moveTo(0, 0.55); s.bezierCurveTo(0.35, 0.3, 0.55, -0.1, 0.55, -0.6); s.lineTo(0, -0.25); s.closePath(); }); for (let i = 0; i < 3; i++) { const m = b.ext(fin, 0.07, 'plastic', '#e5383b', 0.02); const a = i / 3 * TAU + 0.52; m.rot(0, -a, 0).at(Math.cos(a) * 0.36, -0.72, Math.sin(a) * 0.36); }
    b.cyl(0.24, 0.32, 0.2, 'metal', '#6b727d', 40).at(0, -1.03); b.lathe([[0.22, -1.12], [0.25, -1.35], [0.12, -1.75], [0.001, -2.05]].reverse(), 'glow', '#ff9d2e'); b.group.rotation.z = -0.3; }],
  planet: ['Terra', 'space', 'pianet =terra =mondo clima global geograf paes nazion universo ~mondial galass spazio =cosmo saturn giove', (b) => {
    const m = b.sph(1.15, 'plastic', '#2a6fb0'); if (!b.lines && b.L.name !== 'luxury') m.material = earthMaterial(b.L); else if (b.L.name === 'luxury') { m.material = b.mat('plastic', '#101010'); } b.noLine = true;
    b.tor(1.75, 0.035, 'gold', '#ffc75a').rot(1.25, 0.2, 0); b.sph(0.17, 'matte', '#d8d6cf').at(1.55, 0.75, 0.35); b.tor(1.95, 0.02, 'metal', '#c5cad2').rot(1.25, 0.2, 0); }],
  sun: ['Sole', 'space', '=sole solar stella stelle ~calor ~cald estate energia', (b) => { b.sph(0.8, 'glow', '#ffb52e'); for (let i = 0; i < 12; i++) { const a = i / 12 * TAU; b.poly(new THREE.ConeGeometry(0.13, i % 2 ? 0.32 : 0.5, 24), 'plastic', '#ff9d2e').at(Math.cos(a) * 1.15, Math.sin(a) * 1.15, 0).rot(0, 0, a - Math.PI / 2); } }],
  volcano: ['Vulcano', 'nature', 'vulcan erutt eruzion lava terremot etna vesuv islanda', (b) => {
    const r = rng(3), g = new THREE.CylinderGeometry(0.42, 1.55, 1.7, 26, 7, true), p = g.attributes.position; for (let i = 0; i < p.count; i++) { const a = Math.atan2(p.getZ(i), p.getX(i)), k = 1 + 0.07 * Math.sin(a * 5 + p.getY(i) * 3) + 0.04 * Math.sin(a * 11 + 1); p.setX(i, p.getX(i) * k); p.setZ(i, p.getZ(i) * k); } const f = g.toNonIndexed(); f.computeVertexNormals(); b.poly(f, 'matte', '#5a4a42').at(0, -0.35);
    b.cyl(0.4, 0.4, 0.06, 'glow', '#ff6a1f', 32).at(0, 0.42); for (let i = 0; i < 4; i++) { const a = i * 1.7 + 0.8; b.tube([[Math.cos(a) * 0.4, 0.5, Math.sin(a) * 0.4], [Math.cos(a) * 0.72, 0.05, Math.sin(a) * 0.72], [Math.cos(a + 0.1) * 1.08, -0.5, Math.sin(a + 0.1) * 1.08]], 0.06, 'glow', '#ff5a1f'); } for (let i = 0; i < 11; i++) b.sph(0.16 + r() * 0.2, 'matte', i < 3 ? '#8b7f7a' : '#cfc8c4').at((r() - 0.5) * 0.75 + i * 0.03, 0.75 + i * 0.09, (r() - 0.5) * 0.5); }],
  mountain: ['Montagna', 'nature', 'montagn everest alpi scalat vetta ghiacciai trekking rocc sass pietr', (b) => { const mk = (R, H, x, z, s) => { const g = new THREE.ConeGeometry(R, H, 9, 6), p = g.attributes.position; for (let i = 0; i < p.count; i++) { const a = Math.atan2(p.getZ(i), p.getX(i)), k = 1 + 0.13 * Math.sin(a * 3 + s + p.getY(i) * 2) + 0.08 * Math.sin(a * 5 + s * 2); p.setX(i, p.getX(i) * k); p.setZ(i, p.getZ(i) * k); } const f = g.toNonIndexed(); f.computeVertexNormals(); b.poly(f, 'matte', '#66707c').at(x, H / 2 - 1.2, z); const t = new THREE.ConeGeometry(R * 0.36, H * 0.34, 9, 2), q = t.attributes.position; for (let i = 0; i < q.count; i++) { const a = Math.atan2(q.getZ(i), q.getX(i)), k = 1.12 + 0.13 * Math.sin(a * 3 + s + (H / 2 - H * 0.155) * 2) + 0.12 * Math.sin(a * 4 + s); q.setX(i, q.getX(i) * k); q.setZ(i, q.getZ(i) * k); } const tf = t.toNonIndexed(); tf.computeVertexNormals(); b.poly(tf, 'matte', '#fbfdff').at(x, H - 1.2 - H * 0.155, z); }; mk(1.2, 2.5, 0, 0, 1); mk(0.85, 1.6, -0.95, 0.35, 2); mk(0.8, 1.35, 0.95, 0.4, 4); }],
  snowflake: ['Ghiaccio', 'nature', 'freddo fredda freddi ghiaccio gelo gelid gela gelat congel =neve nevic artic antartid polar invern', (b) => { const c = '#9fd8f5'; for (let i = 0; i < 6; i++) { const a = (i / 6) * TAU, d = (r) => [Math.sin(a) * r, Math.cos(a) * r, 0]; b.box(0.15, 1.3, 0.17, 'plastic', c, 0.05).at(...d(0.62)).rot(0, 0, -a); for (const [r, l] of [[0.62, 0.42], [0.95, 0.32]]) for (const e of [-1, 1]) { const q = a + e * 0.96, [x, y] = d(r); b.box(0.12, l, 0.15, 'plastic', '#dff4ff', 0.04).at(x + (Math.sin(q) * l) / 2, y + (Math.cos(q) * l) / 2, 0).rot(0, 0, -q); } } b.cyl(0.26, 0.26, 0.24, 'plastic', '#ffffff', 6).rot(Math.PI / 2); }],
  thermometer: ['Temperatura', 'science', 'temperatur termometr ?gradi celsius febbr', (b) => { b.cap(0.3, 2.0, 'plastic', '#f7f9fb').at(0, 0.45, 0); b.sph(0.52, 'plastic', '#e23b3b').at(0, -0.85, 0); b.cap(0.1, 1.15, 'plastic', '#e23b3b').at(0, 0.05, 0.25); for (let i = 0; i < 5; i++) b.box(i % 2 ? 0.13 : 0.2, 0.05, 0.05, 'plastic', '#33404d', 0.01).at(0.17, 0.15 + i * 0.26, 0.27); b.group.rotation.set(0, -0.25, -0.18); }],
  bee: ['Ape', 'nature', '=ape =api alvear miele vespa vespe insett impollin farfall', (b) => { const e = (x, r, c, z = 1) => b.sph(r, 'plastic', c).at(x, 0, 0).sc(1, 1, z); b.sph(0.72, 'plastic', '#ffc928').sc(1.3, 1, 1); for (const [x, r] of [[-0.42, 0.64], [0.02, 0.73], [0.42, 0.65]]) b.cyl(r, r, 0.17, 'plastic', '#2a2320', 48).at(x, 0, 0).rot(0, 0, Math.PI / 2); e(1.0, 0.44, '#2a2320'); for (const z of [-1, 1]) { b.sph(0.14, 'plastic', '#ffffff').at(1.3, 0.14, z * 0.22); b.sph(0.07, 'plastic', '#111111').at(1.42, 0.15, z * 0.23); b.sph(0.5, 'plastic', '#dff1fb').at(-0.08, 0.86, z * 0.5).sc(0.72, 1.05, 0.14).rotation.x = z * 0.65; b.tube([[1.12, 0.36, z * 0.12], [1.28, 0.68, z * 0.2], [1.5, 0.78, z * 0.26]], 0.035, 'plastic', '#2a2320'); } const s = new THREE.ConeGeometry(0.1, 0.34, 20); b.poly(s, 'plastic', '#2a2320').at(-1.05, 0, 0).rot(0, 0, Math.PI / 2); b.group.rotation.y = -0.6; }],
  asteroid: ['Asteroide', 'space', 'asteroid meteor comet', (b) => { const n = noise3(11), g = new THREE.IcosahedronGeometry(1, 5), p = g.attributes.position, v = new THREE.Vector3(), cr = [[0.5, 0.45, 0.74, 0.42], [-0.62, 0.2, 0.76, 0.34], [0.1, -0.62, 0.78, 0.36], [0.86, -0.3, 0.4, 0.3], [-0.2, 0.86, 0.46, 0.3]].map((c) => [new THREE.Vector3(c[0], c[1], c[2]).normalize(), c[3]]); for (let i = 0; i < p.count; i++) { v.fromBufferAttribute(p, i).normalize(); let k = 0.92 + 0.42 * (n(v.x * 1.6 + 5, v.y * 1.6 + 5, v.z * 1.6 + 5) - 0.5) + 0.1 * (n(v.x * 5 + 9, v.y * 5 + 9, v.z * 5 + 9) - 0.5); for (const [c, r] of cr) { const d = v.distanceTo(c) / r; if (d < 1.25) k += d < 1 ? -0.13 * (1 - d * d) + 0.03 * d : 0.03 * (1.25 - d) * 4; } v.multiplyScalar(k); p.setXYZ(i, v.x * 1.18, v.y, v.z); } g.computeVertexNormals(); b.add(g, 'matte', '#8b7d70', b.lines ? new THREE.IcosahedronGeometry(1, 2) : null); b.group.rotation.set(0.2, 0.3, 0.25); }],
  tree: ['Albero', 'nature', 'alber forest bosc natur ambient piant =verde ecolog amazzon ossigen', (b) => { b.cyl(0.13, 0.24, 1.3, 'matte', '#7a5233', 20).at(0, -0.65); b.tube([[0, -0.3, 0], [0.3, 0.05, 0.05], [0.5, 0.35, 0.05]], 0.07, 'matte', '#7a5233'); [[0, 0.72, 0, 0.78], [-0.55, 0.32, 0.1, 0.52], [0.55, 0.38, 0.05, 0.55], [0.12, 0.3, 0.5, 0.48], [-0.1, 0.36, -0.5, 0.5]].forEach(([x, y, z, r], i) => { b.poly(new THREE.IcosahedronGeometry(r, b.lines ? 1 : 3), 'matte', i % 2 ? '#4f9a48' : '#3b8a3f').at(x, y, z); }); }],
  flower: ['Fiore', 'nature', '=fiore fiori primaver giardin profum ~bellezz', (b) => { b.tube([[0, -1.3, 0], [0.08, -0.6, 0], [0, 0.35, 0]], 0.06, 'matte', '#3b8a3f'); for (let i = 0; i < 9; i++) { const a = i / 9 * TAU; b.sph(0.36, 'plastic', '#f26ca7').at(Math.cos(a) * 0.55, 0.5 + Math.sin(a) * 0.55, 0).sc(1, 0.62, 0.3).rotation.z = a; } b.sph(0.32, 'plastic', '#ffc93c').at(0, 0.5, 0.08).sc(1, 1, 0.6); for (const s of [-1, 1]) b.sph(0.34, 'matte', '#4f9a48').at(s * 0.36, -0.75, 0).sc(1, 0.35, 0.2).rotation.z = s * 0.6; }],
  drop: ['Acqua', 'nature', 'acqua =mare =mari ocean =fiume fiumi piogg =sete oceani lago idrat', (b) => { b.lathe([[0.001, 1.45], [0.12, 1.1], [0.42, 0.5], [0.76, -0.05], [0.88, -0.45], [0.76, -0.92], [0.44, -1.2], [0.001, -1.3]], 'plastic', '#2d9cdb', { smooth: true }); b.noLine = true; b.sph(0.13, 'plastic', '#ffffff').at(-0.38, -0.25, 0.68).sc(0.7, 1.5, 0.4); }],
  flame: ['Fuoco', 'nature', 'fuoc fiamm incend brucia =fire scopp', (b) => { const f = (k) => [[0.001, 1.5], [0.1, 1.15], [0.36, 0.62], [0.52, 0.1], [0.62, -0.35], [0.5, -0.8], [0.001, -1.05]].map(([x, y]) => [x * k, y * k]); b.lathe(f(1), 'plastic', '#ff5a1f', { smooth: true }).sc(1.15, 1, 0.75); b.lathe(f(0.7), 'glow', '#ffc53a', { smooth: true }).at(0, -0.28, 0.22).sc(1.1, 1, 0.75); b.lathe(f(0.6), 'plastic', '#ff7a1f').at(-0.52, -0.42, 0).rot(0, 0, 0.22); b.lathe(f(0.5), 'plastic', '#ff7a1f').at(0.55, -0.5, 0).rot(0, 0, -0.25); }],
  fish: ['Pesce', 'nature', 'pesc squal balen delfin acquari ~mare ~fium', (b) => { b.sph(0.85, 'plastic', '#ff8c42').sc(1.3, 0.85, 0.5); b.ext(poly([[0, 0], [-0.75, 0.62], [-0.5, 0], [-0.75, -0.62]]), 0.08, 'plastic', '#f25c05', 0.03).at(-0.95, 0, 0); b.ext(poly([[-0.4, 0], [0.4, 0], [-0.25, 0.5]]), 0.07, 'plastic', '#f25c05', 0.03).at(0, 0.62, 0); for (const s of [-1, 1]) { b.sph(0.15, 'plastic', '#ffffff').at(0.68, 0.17, s * 0.31); b.sph(0.08, 'plastic', '#111111').at(0.73, 0.18, s * 0.41); } b.box(0.14, 1.12, 0.62, 'plastic', '#fff3e0', 0.06).at(0.22, 0, 0).sc(1, 1.1, 1); b.group.rotation.y = -0.4; }],
  cat: ['Gatto', 'nature', 'gatt felin animal cucciol =cane =cani', (b) => { const c = '#e8923a'; b.lathe([[0.001, 0.5], [0.35, 0.42], [0.55, 0], [0.72, -0.6], [0.7, -0.95], [0.001, -1.05]], 'plastic', c, { smooth: true }).at(0, -0.2); b.sph(0.62, 'plastic', c).at(0, 0.62, 0.12).sc(1.08, 0.92, 0.9); for (const s of [-1, 1]) { b.poly(new THREE.ConeGeometry(0.22, 0.42, 4), 'plastic', c).at(s * 0.4, 1.18, 0.08).rot(0, 0.78, 0); b.sph(0.1, 'plastic', '#15181d').at(s * 0.23, 0.68, 0.64).sc(0.85, 1.15, 0.5); b.sph(0.18, 'plastic', '#fff1de').at(s * 0.25, -1.1, 0.62).sc(1, 0.7, 1.2); } b.sph(0.2, 'plastic', '#fff1de').at(0, 0.45, 0.62).sc(1.2, 0.75, 0.6); b.sph(0.055, 'plastic', '#d8576b').at(0, 0.54, 0.76); b.tube([[0.4, -1.1, -0.4], [1.0, -1.0, -0.2], [1.1, -0.4, -0.1], [0.95, 0.05, -0.1]], 0.1, 'plastic', c); }],
  bulb: ['Idea', 'generic', '=idea idee lampadin invenz invent creativ innov soluzion trucc consigl segret curios scopri', (b) => { b.lathe([[0.001, 1.25], [0.45, 1.13], [0.78, 0.78], [0.86, 0.38], [0.74, 0], [0.48, -0.35], [0.38, -0.62]], 'glass', '#fff3cf', { smooth: true }); b.lathe([[0.38, -0.6], [0.4, -0.66], [0.4, -1.02], [0.3, -1.14], [0.001, -1.18]], 'metal', '#b8bdc6'); for (let i = 0; i < 3; i++) b.tor(0.4, 0.035, 'metal', '#8d929b').at(0, -0.72 - i * 0.12, 0).rot(Math.PI / 2 + 0.06); b.tube([[-0.14, -0.55, 0], [-0.28, 0.2, 0], [-0.12, 0.42, 0], [0, 0.22, 0], [0.12, 0.42, 0], [0.28, 0.2, 0], [0.14, -0.55, 0]], 0.03, 'glow', '#ffb52e'); b.sph(0.2, 'glow', '#ffd98a').at(0, 0.32, 0).sc(1.3, 0.8, 0.6); }],
  battery: ['Batteria', 'tech', 'batteri caric energi corrent =luce elettricit', (b) => { b.cyl(0.62, 0.62, 1.75, 'plastic', '#23272f', 72).at(0, -0.3); b.cyl(0.625, 0.625, 0.62, 'gold', '#d98a3a', 72).at(0, 0.62); b.cyl(0.56, 0.62, 0.08, 'metal', '#c5cad2', 72).at(0, 0.97); b.cyl(0.2, 0.2, 0.16, 'metal', '#c5cad2', 40).at(0, 1.07); b.ext(poly([[0.08, 0.5], [-0.24, -0.06], [-0.03, -0.06], [-0.08, -0.5], [0.24, 0.08], [0.03, 0.08]]), 0.04, 'glow', '#ffd23f', 0.01).at(0, -0.35, 0.64); }],
  atom: ['Atomo', 'science', 'atom fisic quantis nuclear scienz scienti chimic ricerc esperiment teori einstein particell energ', (b) => { const r = rng(4); for (let i = 0; i < 9; i++) { const a = r() * TAU, z = r() * 2 - 1, q = Math.sqrt(1 - z * z) * 0.24; b.sph(0.2, 'plastic', i % 2 ? '#e5383b' : '#2f7de1').at(Math.cos(a) * q, Math.sin(a) * q, z * 0.24); } b.noLine = true; for (let i = 0; i < 3; i++) { const g = new THREE.Group(), m = b.tor(1.25, 0.03, 'metal', '#aab0b9'); const e = b.sph(0.12, 'plastic', '#ffc93c').at(Math.cos(i * 2.1 + 0.6) * 1.25, Math.sin(i * 2.1 + 0.6) * 1.25, 0); g.add(m, e); g.rotation.set(1.15, 0, 0); const h = new THREE.Group(); h.rotation.z = (i * Math.PI) / 3; h.add(g); b.group.add(h); } }],
  flask: ['Laboratorio', 'science', 'laborat provet reazion veleno tossic sostanz formula', (b) => { b.lathe([[0.32, 1.25], [0.28, 1.15], [0.28, 0.45], [0.95, -0.85], [0.92, -1.05], [0.001, -1.08]], 'glass', '#dff1ff'); b.lathe([[0.001, -0.15], [0.52, -0.15], [0.88, -0.85], [0.85, -1.0], [0.001, -1.02]], 'plastic', '#26b58f'); b.tor(0.32, 0.045, 'glass', '#dff1ff').at(0, 1.24, 0).rot(Math.PI / 2); [[0, 0.2, 0.1], [0.14, 0.5, 0.07], [-0.1, 0.8, 0.09], [0.05, 1.5, 0.11], [-0.18, 1.75, 0.07]].forEach(([x, y, r]) => b.sph(r, 'plastic', '#7ee0c0').at(x, y, 0.02)); }],
  magnifier: ['Lente', 'generic', 'cerc indag scopert analis detective =lente domand perche osserv dettagl', (b) => { b.tor(0.8, 0.11, 'metal', '#c5cad2').at(0, 0.4, 0); b.cyl(0.76, 0.76, 0.05, 'glass', '#dff1ff', 64).at(0, 0.4, 0).rot(Math.PI / 2); b.cyl(0.08, 0.08, 0.25, 'metal', '#c5cad2').at(0, -0.6, 0); b.cap(0.15, 0.75, 'plastic', '#7a2e2e').at(0, -1.15, 0); b.group.rotation.z = 0.65; }],
  trophy: ['Trofeo', 'generic', 'vinc vittor premi campion record =gara compet miglior primo olimp classific', (b) => { b.lathe([[0.72, 1.25], [0.68, 1.22], [0.66, 0.7], [0.5, 0.2], [0.18, -0.12], [0.1, -0.3], [0.12, -0.55], [0.42, -0.72], [0.001, -0.74]], 'gold', '#ffc75a').material.side = THREE.DoubleSide; b.box(0.95, 0.42, 0.95, 'plastic', '#2a1d18', 0.04).at(0, -0.95); b.box(0.5, 0.2, 0.03, 'gold', '#ffc75a', 0.01).at(0, -0.95, 0.48); for (const s of [-1, 1]) b.tor(0.34, 0.06, 'gold', '#ffc75a', Math.PI).at(s * 0.66, 0.78, 0).rot(0, 0, s < 0 ? Math.PI / 2 : -Math.PI / 2); b.ext(starShape(5, 0.24, 0.1), 0.05, 'gold', '#ffc75a', 0.02).at(0, 0.72, 0.68); }],
  lock: ['Sicurezza', 'tech', 'sicurezz password lucchett privacy hacker protegg protez ~pericol rischi truff furto', (b) => { b.box(1.7, 1.35, 0.6, 'gold', '#d9a441', 0.12).at(0, -0.45); b.tube([[-0.52, 0.1, 0], [-0.52, 0.75, 0], [-0.36, 1.12, 0], [0, 1.26, 0], [0.36, 1.12, 0], [0.52, 0.75, 0], [0.52, 0.1, 0]], 0.13, 'metal', '#c5cad2'); b.cyl(0.17, 0.17, 0.05, 'plastic', '#16181c').at(0, -0.33, 0.31).rot(Math.PI / 2); b.box(0.12, 0.38, 0.05, 'plastic', '#16181c', 0.02).at(0, -0.58, 0.31); }],
  key: ['Chiave', 'generic', '=chiave chiavi access sblocc', (b) => { b.tor(0.5, 0.13, 'gold', '#ffc75a').at(0, 0.85, 0); b.cyl(0.11, 0.11, 1.9, 'gold', '#ffc75a').at(0, -0.55, 0); b.box(0.45, 0.16, 0.14, 'gold', '#ffc75a', 0.03).at(0.25, -1.3, 0); b.box(0.34, 0.16, 0.14, 'gold', '#ffc75a', 0.03).at(0.2, -1.0, 0); b.tor(0.15, 0.05, 'gold', '#ffc75a').at(0, 0.3, 0).rot(Math.PI / 2); b.group.rotation.z = 0.5; }],
  cup: ['Caffe', 'food', 'caff =bar colazion espress =tazza bevand', (b) => { b.lathe([[0.78, 0.7], [0.72, 0.68], [0.7, 0.2], [0.55, -0.35], [0.36, -0.5], [0.001, -0.5]], 'plastic', '#f7f4ee', { inside: true }); b.lathe([[0.001, -0.5], [0.42, -0.5], [0.6, -0.36], [0.77, 0.2], [0.8, 0.7], [0.75, 0.72], [0.7, 0.62]], 'plastic', '#f7f4ee'); b.cyl(0.72, 0.72, 0.03, 'plastic', '#4a2a18', 64).at(0, 0.52); b.cyl(0.4, 0.4, 0.035, 'plastic', '#c89a6b', 48).at(0.05, 0.525, 0.03); b.tor(0.3, 0.085, 'plastic', '#f7f4ee', Math.PI * 1.15).at(0.72, 0.18, 0).rot(0, 0, -Math.PI / 2 - 0.25); b.lathe([[0.001, -0.62], [0.6, -0.62], [1.2, -0.44], [1.22, -0.5], [0.62, -0.7], [0.001, -0.7]], 'plastic', '#f7f4ee'); b.group.rotation.x = 0.28; }],
  pizza: ['Pizza', 'food', 'pizz =cibo ~mangi ricett cucina pasta formagg ristorant =fame dieta aliment', (b) => { b.cyl(1.35, 1.35, 0.1, 'matte', '#e7b366', 72); b.tor(1.27, 0.14, 'matte', '#d99a4a').at(0, 0.05, 0).rot(Math.PI / 2); b.cyl(1.2, 1.2, 0.05, 'plastic', '#d8432b', 72).at(0, 0.07); const r = rng(8); for (let i = 0; i < 9; i++) { const a = i * 2.4, q = 0.3 + (i / 9) * 0.7; b.cyl(0.21, 0.21, 0.05, 'plastic', '#fff6de', 28).at(Math.cos(a) * q, 0.11, Math.sin(a) * q); } for (let i = 0; i < 6; i++) { const a = i * 1.05 + 0.5, q = 0.72; b.sph(0.16, 'matte', '#3f8f3a').at(Math.cos(a) * q, 0.15, Math.sin(a) * q).sc(1.2, 0.25, 0.7).rotation.y = r() * 3; } b.group.rotation.x = 0.8; }],
  apple: ['Mela', 'food', '=mela =mele frutt =sano nutriz zuccher verdur', (b) => { b.lathe([[0.001, 0.72], [0.16, 0.8], [0.5, 0.95], [0.86, 0.72], [1.0, 0.25], [0.92, -0.35], [0.62, -0.88], [0.3, -0.98], [0.001, -0.86]], 'plastic', '#d62839', { smooth: true }); b.tube([[0, 0.7, 0], [0.04, 1.05, 0], [0.16, 1.3, 0]], 0.05, 'matte', '#6b4423'); b.sph(0.3, 'plastic', '#5fae45').at(0.42, 1.18, 0).sc(1, 0.32, 0.5).rotation.z = 0.35; }],
  pyramid: ['Piramide', 'history', 'piramid egitt farao egizi mummi antic archeolog desert', (b) => { const n = 9; for (let i = 0; i < n; i++) { const w = 2.5 * (1 - i / n) + 0.06; b.box(w, 0.2, w, 'matte', i % 2 ? '#d9b36c' : '#cda55d', 0.015).at(0, -1.0 + i * 0.2, 0); } b.poly(new THREE.ConeGeometry(0.3, 0.34, 4), 'gold', '#ffc75a').at(0, 0.92, 0).rot(0, Math.PI / 4, 0); b.group.rotation.y = 0.6; }],
  temple: ['Tempio', 'history', 'roman =roma grec tempi filosof imper storic guerr politic legg govern museo coloss', (b) => { for (let i = 0; i < 3; i++) b.box(2.7 - i * 0.2, 0.13, 1.9 - i * 0.2, 'matte', '#ddd3bf', 0.02).at(0, -1.12 + i * 0.13); for (let i = 0; i < 5; i++) for (const z of [-0.6, 0.6]) { b.cyl(0.13, 0.16, 1.3, 'matte', '#efe7d6', 14).at(-0.96 + i * 0.48, -0.13, z); b.box(0.38, 0.09, 0.38, 'matte', '#e6dcc8', 0.02).at(-0.96 + i * 0.48, 0.56, z); } b.box(2.4, 0.2, 1.65, 'matte', '#ddd3bf', 0.02).at(0, 0.7); b.ext(poly([[-1.3, 0], [1.3, 0], [0, 0.55]]), 1.7, 'matte', '#e9e0cd', 0.02).at(0, 0.82, 0); b.group.rotation.y = 0.45; b.group.rotation.x = 0.1; }],
  plane: ['Aereo', 'transport', 'aere =volo voli ~viagg ~vacanz aeroport turis volar', (b) => { b.lathe([[0.001, 1.5], [0.16, 1.4], [0.3, 1.05], [0.33, 0.4], [0.32, -0.5], [0.16, -1.25], [0.001, -1.45]], 'plastic', '#f4f6f8').rot(0, 0, -Math.PI / 2); b.ext(poly([[0.35, 0], [-0.25, 0], [-0.85, 1.5], [-0.5, 1.5]]), 0.07, 'plastic', '#d5dae1', 0.02).rot(Math.PI / 2, 0, 0).at(0.1, -0.05, 0.15); b.ext(poly([[0.35, 0], [-0.25, 0], [-0.85, -1.5], [-0.5, -1.5]]), 0.07, 'plastic', '#d5dae1', 0.02).rot(Math.PI / 2, 0, 0).at(0.1, -0.05, -0.15); b.ext(poly([[0, 0], [-0.4, 0], [-0.62, 0.62], [-0.38, 0.62]]), 0.06, 'plastic', '#d3213a', 0.02).at(-0.95, 0.18, 0); for (const s of [-1, 1]) { b.ext(poly([[0, 0], [-0.3, 0], [-0.5, s * 0.55], [-0.3, s * 0.55]]), 0.05, 'plastic', '#d3213a', 0.01).rot(Math.PI / 2).at(-1.0, 0.1, s * 0.1); b.cap(0.12, 0.3, 'metal', '#8d929b').at(0.12, -0.24, s * 0.72).rot(0, 0, Math.PI / 2); } for (let i = 0; i < 7; i++) b.box(0.08, 0.1, 0.68, 'plastic', '#22364d', 0.02).at(0.75 - i * 0.24, 0.08, 0); b.group.rotation.set(0.35, -0.6, 0.22); }],
  ship: ['Nave', 'transport', '=nave navi =barca barche titanic crocier porto naufrag pirat marin', (b) => { b.ext(poly([[-1.4, 0.15], [1.6, 0.25], [1.15, -0.5], [-1.2, -0.5]]), 0.7, 'plastic', '#20304a', 0.06).at(0, -0.4, 0); b.box(2.3, 0.1, 0.72, 'matte', '#c8965a', 0.02).at(0, -0.2, 0); b.box(1.7, 0.32, 0.55, 'plastic', '#f4f6f8', 0.04).at(-0.1, 0.02, 0); b.box(1.25, 0.28, 0.48, 'plastic', '#f4f6f8', 0.04).at(-0.1, 0.32, 0); for (let i = 0; i < 3; i++) { b.cyl(0.14, 0.15, 0.7, 'plastic', '#d3213a', 32).at(-0.55 + i * 0.45, 0.78, 0).rot(0, 0, 0.12); b.cyl(0.145, 0.145, 0.14, 'plastic', '#16181c', 32).at(-0.59 + i * 0.45, 1.1, 0).rot(0, 0, 0.12); } b.box(3.6, 0.06, 1.8, 'glass', '#4aa8d8', 0.02).at(0, -0.72, 0); b.group.rotation.y = -0.5; }],
  camera: ['Video', 'media', 'video youtub fotograf fotocamer film cinem =foto =tv telecamer canal iscri registr', (b) => { b.box(2.1, 1.3, 0.75, 'matte', '#24272e', 0.12).at(0, -0.1); b.box(0.75, 0.35, 0.6, 'matte', '#24272e', 0.08).at(0, 0.68); b.box(2.12, 0.42, 0.7, 'plastic', '#8a5a34', 0.05).at(0, -0.15, 0.05); b.cyl(0.56, 0.6, 0.55, 'metal', '#3b4250', 64).at(0, -0.1, 0.6).rot(Math.PI / 2); b.tor(0.52, 0.06, 'metal', '#c5cad2').at(0, -0.1, 0.88); b.sph(0.46, 'plastic', '#1a2b4a').at(0, -0.1, 0.78).sc(1, 1, 0.35); b.cyl(0.14, 0.14, 0.14, 'metal', '#c5cad2').at(0.75, 0.62, 0); b.cyl(0.11, 0.11, 0.08, 'plastic', '#d3213a').at(0.75, 0.72, 0); b.sph(0.08, 'glow', '#ff3b30').at(-0.8, 0.4, 0.39); }],
  mic: ['Voce', 'media', 'microfon =voce cant podcast parl radio discors', (b) => { b.sph(0.6, 'metal', '#9aa0aa').at(0, 0.75, 0); b.tor(0.6, 0.06, 'metal', '#c5cad2').at(0, 0.7, 0).rot(Math.PI / 2); b.lathe([[0.5, 0.5], [0.42, 0.3], [0.28, -1.2], [0.2, -1.35], [0.001, -1.37]], 'plastic', '#1d2027'); b.cyl(0.345, 0.335, 0.1, 'gold', '#ffc75a').at(0, -0.42); b.group.rotation.z = -0.4; }],
  note: ['Musica', 'media', 'music canzon =nota =note suon chitarr concert artist album', (b) => { const c = '#1f2430'; for (const s of [-1, 1]) { b.sph(0.36, 'plastic', c).at(s * 0.62 - 0.22, -0.95 + (s + 1) * 0.12, 0).sc(1.2, 0.85, 0.7).rotation.z = 0.35; b.box(0.13, 1.9, 0.13, 'plastic', c, 0.04).at(s * 0.62 + 0.12, 0 + (s + 1) * 0.12, 0); } b.ext(poly([[-0.56, 0.72], [0.8, 0.96], [0.8, 1.34], [-0.56, 1.1]]), 0.13, 'plastic', '#d3213a', 0.03).at(0, -0.02, 0); }],
  gamepad: ['Gioco', 'media', 'gioc videogioc =game gaming console playstation nintendo divert', (b) => { b.box(1.7, 0.95, 0.4, 'plastic', '#f0f2f5', 0.19).at(0, 0.1); for (const s of [-1, 1]) { b.cap(0.33, 0.55, 'plastic', '#f0f2f5').at(s * 0.92, -0.25, 0).rot(0, 0, s * 0.4); b.cyl(0.18, 0.18, 0.12, 'matte', '#24272e').at(s * 0.4, -0.12, 0.25).rot(Math.PI / 2); b.sph(0.15, 'matte', '#24272e').at(s * 0.4, -0.12, 0.34).sc(1, 1, 0.5); } b.box(0.42, 0.13, 0.1, 'matte', '#24272e', 0.03).at(-0.78, 0.3, 0.22); b.box(0.13, 0.42, 0.1, 'matte', '#24272e', 0.03).at(-0.78, 0.3, 0.22); [['#e5383b', 0.15, 0], ['#2f7de1', -0.15, 0], ['#ffc93c', 0, 0.15], ['#22a06b', 0, -0.15]].forEach(([c, x, y]) => b.sph(0.085, 'plastic', c).at(0.78 + x, 0.3 + y, 0.23)); b.group.rotation.x = -0.2; }],
  gear: ['Meccanismo', 'generic', 'ingranagg meccan funzion macchinar industri costru ~lavora process sistem metod', (b) => { b.ext(gearShape(12, 0.82, 1.05, 0.3), 0.32, 'metal', '#b8bdc6', 0.03).at(-0.3, 0.3, 0); b.ext(gearShape(9, 0.5, 0.7, 0.18), 0.32, 'gold', '#d98a3a', 0.03).at(0.92, -0.62, 0.02).rot(0, 0, 0.2); b.cyl(0.2, 0.2, 0.5, 'metal', '#5b6472').at(-0.3, 0.3, 0).rot(Math.PI / 2); b.cyl(0.12, 0.12, 0.5, 'metal', '#5b6472').at(0.92, -0.62, 0).rot(Math.PI / 2); b.group.userData.gears = true; b.group.rotation.y = -0.35; }],
  gem: ['Diamante', 'luxury', 'diamant gioiell lusso prezios =oro rubin smerald tesor valor collezion', (b) => { const R = [[0.001, -1.15, 1, 0], [0.62, -0.34, 8, 0.5], [1.12, 0.2, 16, 0], [1.12, 0.27, 16, 0], [0.9, 0.5, 8, 0.5], [0.66, 0.66, 8, 0]], rn = rng(12), pos = [], col = [], tri = (p, q, r) => { const k = 0.55 + Math.pow(rn(), 1.4) * 0.75; for (const v of [p, q, r]) pos.push(...v); for (let i = 0; i < 3; i++) col.push(k * 0.92, k * 0.98, k); };
    const at = ([r, y, n, o], i) => { const a = ((i + o) / n) * TAU; return [Math.sin(a) * r, y, Math.cos(a) * r]; };
    for (let j = 0; j < R.length - 1; j++) { const A = R[j], B = R[j + 1], n = 16; for (let i = 0; i < n; i++) { const p = at(A, (i * A[2]) / n | 0), q = at(A, ((i + 1) * A[2]) / n | 0), r = at(B, (i * B[2]) / n | 0), s = at(B, ((i + 1) * B[2]) / n | 0); if (p.some((v, t) => v !== q[t])) tri(p, q, s); if (r.some((v, t) => v !== s[t])) tri(p, s, r); } }
    for (let i = 1; i < 7; i++) tri(at(R[5], 0), at(R[5], i), at(R[5], i + 1));
    const g = new THREE.BufferGeometry(); g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3)); g.setAttribute('color', new THREE.Float32BufferAttribute(col, 3)); g.setAttribute('uv', new THREE.Float32BufferAttribute(new Float32Array((pos.length / 3) * 2), 2)); g.computeVertexNormals();
    const m = b.poly(g, 'metal', '#bfe6ff'); if (!b.lines) m.material = gemMaterial(b.L); b.group.rotation.x = 0.28; }],
  crown: ['Corona', 'luxury', '=re =regina corona regn princip potere nobil monarch', (b) => { b.lathe([[0.95, -0.7], [1.0, -0.7], [1.0, -0.35], [0.95, -0.35], [0.95, -0.7]], 'gold', '#ffc75a'); for (let i = 0; i < 8; i++) { const a = i / 8 * TAU, m = b.ext(poly([[-0.39, 0], [0.39, 0], [0, 0.95]]), 0.06, 'gold', '#ffc75a', 0.015); m.at(Math.sin(a) * 0.93, -0.4, Math.cos(a) * 0.93).rot(0, a, 0); b.sph(0.1, 'plastic', i % 2 ? '#d3213a' : '#2f7de1').at(Math.sin(a) * 0.95, 0.6, Math.cos(a) * 0.95); b.sph(0.075, 'plastic', i % 2 ? '#2f7de1' : '#d3213a').at(Math.sin(a) * 1.02, -0.52, Math.cos(a) * 1.02); } b.group.rotation.x = 0.22; }],
  target: ['Obiettivo', 'generic', 'obiettiv bersagl traguard focus concentr precis =errore error sbagl', (b) => { [[1.2, '#d3213a'], [0.92, '#f7f4ee'], [0.64, '#d3213a'], [0.36, '#f7f4ee'], [0.15, '#d3213a']].forEach(([r, c], i) => b.cyl(r, r, 0.16 + i * 0.05, 'plastic', c, 72).rot(Math.PI / 2)); b.cyl(0.035, 0.035, 1.3, 'matte', '#8a5a34', 12).at(0.32, 0.34, 0.65).rot(0.95, 0, -0.45); for (let i = 0; i < 3; i++) b.box(0.02, 0.32, 0.22, 'plastic', '#1c4163', 0.005).at(0.58, 0.68, 1.12).rot(0.95, i * 1.05, -0.45); b.group.rotation.y = -0.35; }],
  mail: ['Messaggio', 'media', 'mail messagg letter posta ~comunic comment', (b) => { b.box(2.3, 1.5, 0.16, 'plastic', '#f7f4ee', 0.05); b.ext(poly([[-1.12, 0.72], [1.12, 0.72], [0, -0.18]]), 0.05, 'plastic', '#e4dccb', 0.02).at(0, 0, 0.1); b.cyl(0.2, 0.2, 0.06, 'plastic', '#d3213a').at(0, -0.12, 0.17).rot(Math.PI / 2); b.sph(0.3, 'plastic', '#d3213a').at(1.1, 0.75, 0.12).sc(1, 1, 0.5); }],
  skull: ['Teschio', 'history', 'teschi mort morir scheletr =ossa dinosaur fossil estint estinz uccid mister horror paur fantasm', (b) => { const c = '#efe6d2'; b.sph(0.95, 'matte', c).at(0, 0.4, 0).sc(0.92, 0.95, 1.05); b.box(0.95, 0.7, 0.8, 'matte', c, 0.18).at(0, -0.5, 0.35); for (const s of [-1, 1]) { b.sph(0.26, 'plastic', '#15110e').at(s * 0.36, 0.22, 0.83).sc(1, 1.05, 0.5); b.sph(0.2, 'matte', c).at(s * 0.62, -0.12, 0.62); } b.ext(poly([[-0.13, 0], [0.13, 0], [0, 0.28]]), 0.1, 'plastic', '#15110e', 0.01).at(0, -0.26, 0.86); for (let i = 0; i < 5; i++) b.box(0.15, 0.22, 0.1, 'plastic', '#fbf6e9', 0.03).at(-0.34 + i * 0.17, -0.68, 0.74); b.group.rotation.y = -0.35; }],
  shield: ['Difesa', 'generic', 'difes scudo ?forte immunit battagl', (b) => { const s = (k) => shape((q) => { q.moveTo(0, 1.25 * k); q.bezierCurveTo(0.4 * k, 1.0 * k, 0.75 * k, 0.95 * k, 1.02 * k, 0.95 * k); q.bezierCurveTo(1.05 * k, -0.1 * k, 0.7 * k, -0.85 * k, 0, -1.3 * k); q.bezierCurveTo(-0.7 * k, -0.85 * k, -1.05 * k, -0.1 * k, -1.02 * k, 0.95 * k); q.bezierCurveTo(-0.75 * k, 0.95 * k, -0.4 * k, 1.0 * k, 0, 1.25 * k); }); b.ext(s(1), 0.2, 'metal', '#c5cad2', 0.06); b.ext(s(0.82), 0.28, 'plastic', '#1f5fa8', 0.05); b.ext(poly([[-0.42, 0.05], [-0.28, 0.2], [-0.08, 0], [0.36, 0.46], [0.5, 0.32], [-0.08, -0.28]]), 0.08, 'plastic', '#ffffff', 0.02).at(0, 0, 0.23); }],
  question: ['Domanda', 'generic', 'chiest rispost quiz =cosa =chi dubbi vero fals =mito', (b) => { b.tube([[-0.58, 0.62, 0], [-0.42, 1.08, 0], [0.05, 1.28, 0], [0.52, 1.05, 0], [0.6, 0.6, 0], [0.32, 0.22, 0], [0.03, -0.05, 0], [0, -0.5, 0]], 0.2, 'plastic', '#d3213a'); b.sph(0.2, 'plastic', '#d3213a').at(-0.58, 0.62, 0); b.sph(0.2, 'plastic', '#d3213a').at(0, -0.5, 0); b.sph(0.25, 'plastic', '#d3213a').at(0, -1.1, 0); }],
};

function earthMaterial(L) {
  // continenti procedurali: rumore 3D sulla sfera, con calotte e nuvole
  const W = 512, H = 256, c = document.createElement('canvas'); c.width = W; c.height = H; const g = c.getContext('2d'), im = g.createImageData(W, H);
  const n3 = noise3(11), fb = (x, y, z) => { let a = 0.5, s = 0; for (let i = 0; i < 5; i++) { s += a * n3(x, y, z); x *= 2.1; y *= 2.1; z *= 2.1; a *= 0.5; } return s; };
  const pastel = L.name === 'pastel', sy = L.name === 'synthwave', col = (h) => { const k = new THREE.Color(h); return [k.r, k.g, k.b].map((v) => Math.pow(v, 1 / 2.2) * 255); };
  const sea = col(pastel ? '#8fc7f5' : sy ? '#2a1466' : '#1c5fa3'), sea2 = col(pastel ? '#a9d6f8' : sy ? '#4b1f9e' : '#2f86c4'), land = col(pastel ? '#9ddba4' : sy ? L.P.a : '#4c8a3f'), land2 = col(pastel ? '#ffe3a3' : sy ? L.P.b : '#b59a5b'), white = [250, 252, 255];
  const mix = (p, q, t) => p.map((v, i) => v + (q[i] - v) * t);
  for (let j = 0; j < H; j++) for (let i = 0; i < W; i++) {
    const th = (j / H) * Math.PI, ph = (i / W) * TAU, x = Math.sin(th) * Math.cos(ph), y = Math.cos(th), z = Math.sin(th) * Math.sin(ph);
    const h = fb(x * 1.7 + 3, y * 1.7, z * 1.7), d = fb(x * 4 + 9, y * 4, z * 4); let p = h > 0.5 ? mix(land, land2, Math.min(1, Math.max(0, (d - 0.42) * 5))) : mix(sea, sea2, Math.min(1, Math.max(0, (h - 0.36) * 7)));
    if (Math.abs(y) > 0.86 + (d - 0.5) * 0.2) p = white; if (!pastel && !sy) { const cl = fb(x * 2.6 + 20, y * 5, z * 2.6); p = mix(p, white, Math.min(0.85, Math.max(0, (cl - 0.54) * 7))); }
    im.data.set([p[0], p[1], p[2], 255], (j * W + i) * 4);
  }
  g.putImageData(im, 0, 0); const t = new THREE.CanvasTexture(c); t.colorSpace = THREE.SRGBColorSpace; t.wrapS = THREE.RepeatWrapping;
  return new THREE.MeshStandardMaterial({ map: t, roughness: pastel ? 0.7 : 0.55 });
}
function gemMaterial(L) {
  const lux = L.name === 'luxury';
  return new THREE.MeshPhysicalMaterial({ color: lux ? '#fff6e8' : L.name === 'synthwave' ? L.P.b : L.name === 'pastel' ? '#b9dcff' : '#a9dcff', vertexColors: true, metalness: L.name === 'pastel' ? 0.1 : L.name === 'synthwave' ? 0.15 : 0.35, roughness: 0.08, iridescence: L.name === 'pastel' ? 0.2 : 0.7, iridescenceIOR: 1.6, clearcoat: 1, envMapIntensity: 1.8, side: THREE.DoubleSide });
}
export function noise3(seed) {
  const r = rng(seed), p = new Uint8Array(512), v = new Float32Array(256); for (let i = 0; i < 256; i++) { p[i] = i; v[i] = r(); } for (let i = 255; i > 0; i--) { const j = Math.floor(r() * (i + 1)); [p[i], p[j]] = [p[j], p[i]]; } for (let i = 0; i < 256; i++) p[i + 256] = p[i];
  const f = (t) => t * t * (3 - 2 * t), l = (a, b, t) => a + (b - a) * t;
  return (x, y, z) => { const X = Math.floor(x), Y = Math.floor(y), Z = Math.floor(z), u = f(x - X), w = f(y - Y), q = f(z - Z), h = (i, j, k) => v[p[p[p[(X + i) & 255] + ((Y + j) & 255)] + ((Z + k) & 255)]]; return l(l(l(h(0, 0, 0), h(1, 0, 0), u), l(h(0, 1, 0), h(1, 1, 0), u), w), l(l(h(0, 0, 1), h(1, 0, 1), u), l(h(0, 1, 1), h(1, 1, 1), u), w), q); };
}

// forme astratte del regista (hero): restano valide, ma sono composizioni pulite e non piu' il nodo sfocato
const ABSTRACT = {
  knot: (b) => { b.tor(1.0, 0.2, 'metal', '#d9dde3'); b.tor(0.72, 0.16, 'plastic', '#d3213a').rot(1.2, 0.4, 0); b.tor(0.46, 0.12, 'gold', '#ffc75a').rot(0.4, 1.2, 0); b.sph(0.2, 'plastic', '#1c4163'); },
  sphere: (b) => { b.sph(0.95, 'plastic', '#d3213a'); b.noLine = true; b.tor(1.3, 0.05, 'metal', '#d9dde3').rot(1.2, 0.3, 0); b.sph(0.2, 'gold', '#ffc75a').at(1.12, 0.55, 0.35); },
  crystal: (b) => OBJECTS.gem[3](b),
  cube: (b) => { const c = ['#d3213a', '#1c4163', '#f7f4ee', '#ffc93c']; for (let i = 0; i < 27; i++) b.box(0.66, 0.66, 0.66, i % 5 === 0 ? 'metal' : 'plastic', c[(i * 7 + (i >> 1)) % 4], 0.07).at(((i % 3) - 1) * 0.7, ((Math.floor(i / 3) % 3) - 1) * 0.7, (Math.floor(i / 9) - 1) * 0.7); b.group.rotation.set(0.5, 0.7, 0); },
  torus: (b) => { b.tor(0.95, 0.34, 'plastic', '#d3213a').rot(0.5, 0.2, 0); b.sph(0.36, 'gold', '#ffc75a'); },
  capsule: (b) => OBJECTS.pill[3](b),
};

/** Costruisce un oggetto per nome (o forma astratta), centrato e riportato a `size`. Appoggia la base a y=0 se `ground`. */
export function buildObject(name, mat, L, size = 2.5, ground = false) {
  const b = new Builder(mat, L), def = OBJECTS[name], fn = def ? def[3] : ABSTRACT[name] || OBJECTS.bulb[3];
  fn(b);
  const inner = b.group, box = new THREE.Box3(), tmp = new THREE.Box3(); inner.updateMatrixWorld(true);
  inner.traverse((o) => { if (o.isMesh && !o.userData.isLine) { o.geometry.computeBoundingBox(); box.union(tmp.copy(o.geometry.boundingBox).applyMatrix4(o.matrixWorld)); } });
  const s = box.getSize(new THREE.Vector3()), c = box.getCenter(new THREE.Vector3()), k = size / Math.max(s.x * 1.08, s.y, s.z * 0.8);
  inner.position.sub(c); const g = new THREE.Group(), w = new THREE.Group(); w.scale.setScalar(k); w.add(inner); g.add(w);
  if (ground) w.position.y = (s.y / 2) * k;
  g.userData = { half: (s.y / 2) * k, width: s.x * k, label: def ? def[0] : '', known: Boolean(def), hands: inner.userData.hands };
  return g;
}

// ---- dal testo all'oggetto ----
const norm = (s) => String(s || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9%]+/g, ' ').trim().split(' ').filter(Boolean);
const STEMS = Object.entries(OBJECTS).flatMap(([k, d]) => d[2].split(' ').filter(Boolean).map((s) => (s[0] === '=' ? [s.slice(1), k, true, 6] : s[0] === '?' ? [s.slice(1), k, true, 2] : s[0] === '~' ? [s.slice(1), k, false, 2] : [s, k, false, Math.max(5, s.length)])));
/** [[oggetto, punti]] dal piu' adatto. L'ultimo testo (la frase detta) pesa piu' del titolo: si vede quello che si sente. */
export function scoreObjects(...texts) {
  const score = {};
  texts.forEach((t, i) => norm(t).forEach((w, n) => STEMS.forEach(([s, k, exact, q]) => { if (exact ? w === s : w.startsWith(s)) score[k] = (score[k] || 0) + q * (i === texts.length - 1 ? 1.25 : 1) - Math.min(20, n) * 0.01; })));
  // parole generiche ("persona", "domanda") valgono meno di un oggetto concreto
  for (const k of ['person', 'question', 'gear', 'bulb', 'magnifier']) if (score[k]) score[k] *= 0.45;
  return Object.entries(score).sort((a, b) => b[1] - a[1] || (a[0] < b[0] ? -1 : 1));
}
/** Sotto questi punti la frase non nomina davvero l'oggetto (solo parole generiche). */
export const NAMED = 4.5;
export const findObject = (...texts) => scoreObjects(...texts).map(([k]) => k);
export const categoryOf = (k) => (OBJECTS[k] ? OBJECTS[k][1] : 'generic');
export const byCategory = (c) => Object.keys(OBJECTS).filter((k) => OBJECTS[k][1] === c);
