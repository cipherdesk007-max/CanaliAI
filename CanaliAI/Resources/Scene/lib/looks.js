// I "look": identita' visiva di un video (set, luci, materiali, fondo, caratteri, movimento). Solo dati + materiali.
// Il look e' scelto dall'app (spec.look); se manca o non esiste si usa DEFAULT_LOOK, che NON e' il neon.
import { THREE } from './stage.js';

export const DEFAULT_LOOK = 'documentary';

const SANS = '-apple-system, "SF Pro Display", "Helvetica Neue", Inter, Arial, sans-serif';
const T = { aces: 'ACESFilmicToneMapping', agx: 'AgXToneMapping', neutral: 'NeutralToneMapping' };

// variants: a = accento principale, b = secondario, bg/top = orizzonte e cielo/fondo alto, floor = pavimento.
// caption: plate = piastra dietro ai sottotitoli (sempre presente: la leggibilita' non dipende dalla scena).
export const LOOKS = {
  neon: {
    variants: [
      { bg: '#0a0d1c', top: '#04050a', floor: '#0a0c14', a: '#2de2ff', b: '#ff2d95' },
      { bg: '#0f0a20', top: '#05040b', floor: '#0b0912', a: '#9d6bff', b: '#2dffb3' },
      { bg: '#160b0a', top: '#070404', floor: '#110a09', a: '#ffb02d', b: '#ff3d5a' },
    ],
    tone: T.aces, exposure: 1.0, env: 'night', envIntensity: 0.9, bloom: { strength: 0.28, radius: 0.55, threshold: 1.0 },
    key: { color: '#cfe0ff', k: 1.5, pos: [4, 7, 5] }, hemi: { sky: '#26305a', ground: '#05060c', k: 0.5 }, rim: 46,
    fog: 0.035, lens: 0.06, grain: 0.03, vignette: 0.35, aberration: 0.0016, sat: 1.05, contrast: 1.03,
    energy: 1.15, shake: 0.004, enter: 'pop', transition: 'flash', shutter: 0.5, dark: true,
    css: { font: SANS, weight: 800, upper: true, spacing: '.05em', size: 1, color: '#ffffff', anim: 'flicker', align: 'left',
      shadow: '0 0 .5vmin rgba(0,0,0,.9), 0 .3vmin 2vmin rgba(0,0,0,.85)', plate: 'rgba(5,7,14,.78)', radius: '1.4vmin', cap: '#ffffff', capWeight: 800, capUpper: true, on: 'a' },
  },
  cinematic: {
    variants: [
      { bg: '#1d2b30', top: '#070c0f', floor: '#59666b', a: '#ffb066', b: '#5fb4c9' },
      { bg: '#33231a', top: '#0c0806', floor: '#5b4c40', a: '#ffd08a', b: '#c8643c' },
      { bg: '#232838', top: '#080a12', floor: '#4c4f5c', a: '#ffdcb0', b: '#7a97e6' },
    ],
    tone: T.agx, exposure: 1.5, env: 'windows', envIntensity: 0.5, bloom: { strength: 0.16, radius: 0.7, threshold: 1.1 },
    key: { color: '#ffdcb8', k: 5.0, pos: [5.5, 6, 2.5] }, hemi: { sky: '#6fa3b8', ground: '#1c2226', k: 1.0 }, rim: 30,
    fog: 0.03, lens: 0.12, grain: 0.035, vignette: 0.5, aberration: 0.001, sat: 1.12, contrast: 1.2,
    energy: 0.6, shake: 0.006, enter: 'fade', transition: 'dip', shutter: 0.5, dark: true, bars: true,
    css: { font: '"Avenir Next Condensed", "Avenir Next", "Oswald", "Roboto Condensed", ' + SANS, weight: 600, upper: true, spacing: '.16em', size: .95, color: '#f6ecdc', anim: 'tracking', align: 'left',
      shadow: '0 .2vmin 1.6vmin rgba(0,0,0,.9)', plate: 'rgba(0,0,0,.66)', radius: '.4vmin', cap: '#fff6e6', capWeight: 700, capUpper: false, on: 'a' },
  },
  documentary: {
    variants: [
      { bg: '#e9e4db', top: '#f4f0e9', floor: '#e4ded3', a: '#d3213a', b: '#1c4163' },
      { bg: '#ced8de', top: '#e0e7eb', floor: '#c0cbd2', a: '#0a6c9a', b: '#f0a03c' },
      { bg: '#e8e2cf', top: '#f3eedf', floor: '#e2dbc6', a: '#22694a', b: '#d85f2a' },
    ],
    tone: T.neutral, exposure: 0.95, env: 'studio', envIntensity: 0.55, bloom: null,
    key: { color: '#fff4e4', k: 2.5, pos: [4.5, 8, 5] }, hemi: { sky: '#ffffff', ground: '#cfc6b8', k: 0.95 }, rim: 0,
    fog: 0.0, lens: 0.05, grain: 0.02, vignette: 0.14, aberration: 0, sat: 1.05, contrast: 1.05,
    energy: 0.75, shake: 0.0012, enter: 'rise', transition: 'slide', shutter: 0.35, dark: false,
    css: { font: '"Helvetica Neue", ' + SANS, weight: 800, upper: false, spacing: '-.02em', size: 1.28, color: '#16181c', anim: 'slide', align: 'left', rule: true,
      shadow: 'none', plate: '#16181c', radius: '0', cap: '#ffffff', capWeight: 700, capUpper: false, on: 'light' },
  },
  pastel: {
    variants: [
      { bg: '#ffd3d6', top: '#ffe6e4', floor: '#ffc9cd', a: '#ff6f86', b: '#6cc3bb' },
      { bg: '#c6e0ff', top: '#e2efff', floor: '#b9d8fc', a: '#4a80ee', b: '#ffab73' },
      { bg: '#ffe3b5', top: '#fff1d6', floor: '#ffdca3', a: '#f2894b', b: '#8a7be0' },
      { bg: '#cdeed8', top: '#e6f8ea', floor: '#bfe8cd', a: '#3fa97c', b: '#f58fb4' },
    ],
    tone: T.neutral, exposure: 1.0, env: 'studio', envIntensity: 0.5, bloom: null,
    key: { color: '#fff2e2', k: 2.1, pos: [4, 7, 5.5] }, hemi: { sky: '#ffffff', ground: '#ffd9d0', k: 1.15 }, rim: 0,
    fog: 0, lens: 0.05, grain: 0.008, vignette: 0.05, aberration: 0, sat: 1.12, contrast: 1.0,
    energy: 1.0, shake: 0, enter: 'bounce', transition: 'iris', shutter: 0.35, dark: false,
    css: { font: 'ui-rounded, "SF Pro Rounded", "Arial Rounded MT Bold", "Avenir Next", Nunito, Quicksand, ' + SANS, weight: 800, upper: false, spacing: '-.01em', size: 1.25, color: '#3b2f4a', anim: 'pop', align: 'center',
      shadow: 'none', plate: '#ffffff', radius: '5vmin', cap: '#3b2f4a', capWeight: 800, capUpper: false, on: 'dark' },
  },
  synthwave: {
    variants: [
      { bg: '#ff5a8e', top: '#1b0b45', floor: '#12062b', a: '#ff3fb0', b: '#27e3ff', sun: ['#ffe14d', '#ff2f86'] },
      { bg: '#ff8a4a', top: '#2a0d4e', floor: '#170630', a: '#ff9d2e', b: '#c04bff', sun: ['#fff07a', '#ff4b3e'] },
      { bg: '#7a5cff', top: '#080a35', floor: '#070822', a: '#39f0d0', b: '#ff4fd0', sun: ['#ffd1f4', '#8d3bff'] },
    ],
    tone: T.neutral, exposure: 0.98, env: 'sunset', envIntensity: 1.0, bloom: { strength: 0.2, radius: 0.6, threshold: 0.95 },
    key: { color: '#ffd2b8', k: 1.6, pos: [-3, 6, 6] }, hemi: { sky: '#8a5cff', ground: '#ff4f9a', k: 0.8 }, rim: 30,
    fog: 0.018, lens: 0.04, grain: 0.035, vignette: 0.25, aberration: 0.004, sat: 1.1, contrast: 1.04, scan: 0.07,
    energy: 1.1, shake: 0.002, enter: 'pop', transition: 'glitch', shutter: 0.5, dark: true,
    css: { font: '"Futura", "Avenir Next Condensed", "Jost", "Outfit", ' + SANS, weight: 800, upper: true, spacing: '.02em', size: 1.2, color: '#ffffff', anim: 'skew', align: 'center', italic: true,
      shadow: '.35vmin .35vmin 0 var(--a), .7vmin .7vmin 0 rgba(20,5,50,.9), 0 0 2vmin rgba(20,5,50,.7)', plate: 'rgba(20,6,48,.86)', radius: '.6vmin', cap: '#ffffff', capWeight: 800, capUpper: true, on: 'b' },
  },
  nature: {
    variants: [
      { bg: '#f2dcb4', top: '#2f7fc4', floor: '#6f8f3c', a: '#ffd257', b: '#2f6b3c', sunCol: '#ffd9a0' },
      { bg: '#d7ebf2', top: '#3f8fd0', floor: '#5c9a45', a: '#ffe27a', b: '#1f6f8b', sunCol: '#fff4dc' },
      { bg: '#c9d6cb', top: '#8fae9f', floor: '#4a6f45', a: '#f3e3a0', b: '#33594a', sunCol: '#eef0dc' },
    ],
    tone: T.aces, exposure: 0.92, env: 'sky', envIntensity: 0.75, bloom: { strength: 0.1, radius: 0.7, threshold: 1.2 },
    key: { color: '#ffe0b0', k: 3.6, pos: [6, 5.5, 3] }, hemi: { sky: '#bcdcf5', ground: '#5a6a35', k: 1.0 }, rim: 0,
    fog: 0.016, lens: 0.07, grain: 0.02, vignette: 0.22, aberration: 0, sat: 1.12, contrast: 1.04,
    energy: 0.65, shake: 0.004, enter: 'grow', transition: 'none', shutter: 0.5, dark: false,
    css: { font: '"Avenir Next", Montserrat, Nunito, ' + SANS, weight: 700, upper: false, spacing: '0', size: 1.25, color: '#ffffff', anim: 'fadeup', align: 'left',
      shadow: '0 .2vmin .8vmin rgba(12,32,20,.85), 0 .4vmin 3vmin rgba(12,32,20,.75)', plate: 'rgba(16,38,26,.82)', radius: '2vmin', cap: '#ffffff', capWeight: 700, capUpper: false, on: 'a' },
  },
  blueprint: {
    variants: [
      { bg: '#12407e', top: '#0f3568', floor: '#12407e', a: '#ffd34d', b: '#7fd4ff', line: '#eef6ff' },
      { bg: '#f1eee4', top: '#f7f5ee', floor: '#f1eee4', a: '#e0491f', b: '#2a7fb8', line: '#1b2f4b', paper: true },
      { bg: '#0f3a3d', top: '#0b2d30', floor: '#0f3a3d', a: '#ff9f5a', b: '#7fe3c8', line: '#eafff8' },
    ],
    tone: null, exposure: 1.0, env: 'studio', envIntensity: 0.2, bloom: null,
    key: { color: '#ffffff', k: 1.0, pos: [4, 7, 5] }, hemi: { sky: '#ffffff', ground: '#ffffff', k: 1 }, rim: 0,
    fog: 0, lens: 0, grain: 0.02, vignette: 0.12, aberration: 0, sat: 1, contrast: 1,
    energy: 0.8, shake: 0, enter: 'draw', transition: 'scan', shutter: 0.25, dark: true,
    css: { font: 'Menlo, "SF Mono", "DejaVu Sans Mono", monospace', weight: 700, upper: true, spacing: '0', size: .92, color: 'line', anim: 'type', align: 'left', box: true,
      shadow: 'none', plate: 'bg', radius: '0', cap: 'line', capWeight: 700, capUpper: false, on: 'a', border: 'line' },
  },
  luxury: {
    variants: [
      { bg: '#0c2a21', top: '#040a08', floor: '#070b0a', a: '#e8c069', b: '#f3ead6', wall: '#0f4334' },
      { bg: '#2c0b14', top: '#0a0305', floor: '#0c0506', a: '#efc27e', b: '#f7e8dc', wall: '#561426' },
      { bg: '#0d1730', top: '#03050c', floor: '#06080f', a: '#ead3a0', b: '#eef1f7', wall: '#182c5c' },
    ],
    tone: T.aces, exposure: 1.05, env: 'softbox', envIntensity: 0.95, bloom: { strength: 0.12, radius: 0.5, threshold: 1.15 },
    key: { color: '#ffe8c4', k: 3.4, pos: [3, 7, 5] }, hemi: { sky: '#ffeacc', ground: '#201a12', k: 0.6 }, rim: 22,
    fog: 0.02, lens: 0.1, grain: 0.022, vignette: 0.45, aberration: 0, sat: 1.0, contrast: 1.07,
    energy: 0.5, shake: 0, enter: 'fade', transition: 'shine', shutter: 0.5, dark: true,
    css: { font: 'Didot, "Bodoni 72", "Playfair Display", "Libre Baskerville", "DejaVu Serif", Georgia, serif', weight: 500, upper: false, spacing: '.01em', size: 1.3, color: '#f6ead0', anim: 'fadeup', align: 'center', rule: true,
      shadow: '0 .2vmin 1.4vmin rgba(0,0,0,.9)', plate: 'rgba(8,8,8,.8)', radius: '0', cap: '#fbf3e2', capWeight: 600, capUpper: false, on: 'a', capFont: 'Georgia, "DejaVu Serif", serif' },
  },
};

// sinonimi tollerati (il modello o un vecchio file possono scrivere altro)
const ALIAS = { cyberpunk: 'neon', futuristico: 'neon', cinema: 'cinematic', film: 'cinematic', dark: 'cinematic', mistero: 'cinematic',
  documentario: 'documentary', news: 'documentary', clean: 'documentary', realistic: 'documentary', minimal: 'pastel', pastello: 'pastel', soft: 'pastel', clay: 'pastel',
  retro: 'synthwave', '80s': 'synthwave', vaporwave: 'synthwave', natura: 'nature', organic: 'nature', tecnico: 'blueprint', schema: 'blueprint', tech: 'blueprint',
  lusso: 'luxury', oro: 'luxury', gold: 'luxury', premium: 'luxury', elegante: 'luxury' };

const lum = (hex) => { const c = new THREE.Color(hex); return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b; };
export const contrast = (x, y) => { const p = lum(x), q = lum(y); return (Math.max(p, q) + 0.05) / (Math.min(p, q) + 0.05); };
const isHex = (s) => typeof s === 'string' && /^#[0-9a-f]{6}$/i.test(s);

export function resolveLook(spec) {
  const q = new URLSearchParams(location.search).get('look');
  const raw = String(q || spec.look || '').toLowerCase().trim();
  const name = LOOKS[raw] ? raw : ALIAS[raw] || DEFAULT_LOOK;
  const base = LOOKS[name], n = base.variants.length;
  const v = Number.isInteger(spec.variant) ? spec.variant : Math.abs(Math.floor(Number(spec.seed) || 0));
  const variant = ((v % n) + n) % n;
  const P = { ...base.variants[variant] };
  // colori del marchio: cambiano solo gli accenti, mai il set (altrimenti tutti i look tornano uguali)
  if (spec.brandPalette && spec.palette) { if (isHex(spec.palette.a)) P.a = spec.palette.a; if (isHex(spec.palette.b)) P.b = spec.palette.b; }
  const css = { ...base.css }, pick = (c) => (P[c] ? P[c] : c);
  for (const k of ['color', 'cap', 'plate', 'border']) if (css[k]) css[k] = pick(css[k]);
  // colore della parola attiva: deve staccare dalla piastra almeno 4.5:1
  const m = /rgba?\((\d+),\s*(\d+),\s*(\d+)/.exec(css.plate);
  css.plateHex = m ? '#' + [1, 2, 3].map((i) => (+m[i]).toString(16).padStart(2, '0')).join('') : css.plate;
  const cand = css.on === 'light' ? ['#ffd23f'] : [P[css.on] || P.a, P.a, P.b];
  css.onHex = [...cand, new THREE.Color(P.a).lerp(new THREE.Color(css.on === 'dark' ? 0x000000 : 0xffffff), 0.4).getHexString().replace(/^/, '#'), '#' + new THREE.Color(P.a).lerp(new THREE.Color(css.on === 'dark' ? 0x000000 : 0xffffff), 0.7).getHexString(), css.cap]
    .find((c) => contrast(c, css.plateHex) >= 4.5) || css.cap;
  return { ...base, name, variant, P, css };
}

/** Fabbrica dei materiali: gli oggetti chiedono (tipo, colore vero); il look decide come renderli. */
export function makeMaterials(L) {
  const cache = new Map(), C = (x) => new THREE.Color(x), P = L.P;
  const std = (o) => new THREE.MeshStandardMaterial(o), phy = (o) => new THREE.MeshPhysicalMaterial(o);
  const glow = (hex, k) => new THREE.MeshBasicMaterial({ color: C(hex).multiplyScalar(k), fog: false });
  const real = (kind, c) => {
    switch (kind) {
      case 'metal': return std({ color: c, metalness: 1, roughness: 0.28, envMapIntensity: L.dark ? 1.4 : 1.7 });
      case 'gold': return std({ color: '#ffcb62', metalness: 1, roughness: 0.27, envMapIntensity: L.dark ? 1.5 : 1.9 });
      case 'glass': return phy({ color: c, metalness: 0, roughness: 0.05, transparent: true, opacity: 0.32, depthWrite: false, envMapIntensity: 1.8, side: THREE.DoubleSide });
      case 'glow': return glow(c, L.dark ? 1.7 : 1.0);
      case 'matte': return std({ color: c, roughness: 0.85 });
      default: return phy({ color: c, roughness: 0.38, clearcoat: 0.5, clearcoatRoughness: 0.25 });
    }
  };
  const make = {
    documentary: real, cinematic: real, nature: real,
    pastel(kind, hex) {
      const c = C(hex), h = {}; c.getHSL(h);
      const p = h.s < 0.15 ? (h.l < 0.35 ? C('#6b5b86') : C('#fffaf4')) : C().setHSL(h.h, Math.min(0.8, 0.35 + h.s * 0.5), 0.6 + h.l * 0.22);
      if (kind === 'glass') return std({ color: p, roughness: 0.3, transparent: true, opacity: 0.45, depthWrite: false });
      if (kind === 'gold') return std({ color: '#ffcf70', roughness: 0.6 });
      return phy({ color: p, roughness: 0.62, sheen: 0.6, sheenRoughness: 0.5, sheenColor: C('#ffffff') });
    },
    neon(kind, hex) {
      if (kind === 'glow') return glow(P.a, 2.2);
      const c = C(hex).lerp(C('#0b0e1c'), 0.72);
      if (kind === 'glass') return phy({ color: P.a, roughness: 0.08, transparent: true, opacity: 0.18, depthWrite: false, side: THREE.DoubleSide });
      return phy({ color: c, metalness: 0.55, roughness: 0.28, clearcoat: 1, clearcoatRoughness: 0.2 });
    },
    synthwave(kind, hex) {
      const h = {}; C(hex).getHSL(h);
      if (kind === 'glow') return glow(P.b, 1.5);
      if (kind === 'glass') return phy({ color: P.b, roughness: 0.05, transparent: true, opacity: 0.35, depthWrite: false, side: THREE.DoubleSide });
      if (kind === 'matte' || h.l < 0.25) return std({ color: C(P.top).lerp(C(P.a), 0.22), metalness: 0.6, roughness: 0.3 });
      return std({ color: h.s > 0.5 ? C('#ffffff').lerp(C(P.a), 0.45) : '#f3ecff', metalness: 1, roughness: 0.1 });
    },
    luxury(kind, hex) {
      const h = {}; C(hex).getHSL(h);
      const gold = () => std({ color: P.a, metalness: 1, roughness: 0.22 });
      if (kind === 'glow') return glow(P.a, 1.4);
      if (kind === 'metal' || kind === 'gold') return gold();
      if (kind === 'glass') return phy({ color: '#fff6e6', roughness: 0.03, transparent: true, opacity: 0.28, depthWrite: false, envMapIntensity: 2.5, side: THREE.DoubleSide });
      if (h.l > 0.68 && h.s < 0.5) return phy({ color: P.b, roughness: 0.22, clearcoat: 1 });
      if (h.s > 0.45 && h.l > 0.3) return gold();
      return phy({ color: '#1c1a1e', roughness: 0.2, clearcoat: 1, clearcoatRoughness: 0.05, metalness: 0.2 });
    },
    blueprint(kind) {
      const bg = C(P.bg);
      if (kind === 'glass') return new THREE.MeshBasicMaterial({ color: P.b, transparent: true, opacity: 0.12, depthWrite: false, side: THREE.DoubleSide });
      if (kind === 'glow') return new THREE.MeshBasicMaterial({ color: C(P.bg).lerp(C(P.a), 0.75), polygonOffset: true, polygonOffsetFactor: 2, polygonOffsetUnits: 2 });
      const k = kind === 'metal' || kind === 'gold' ? 0.16 : 0.07;
      return new THREE.MeshBasicMaterial({ color: bg.lerp(C(P.line), k), polygonOffset: true, polygonOffsetFactor: 2, polygonOffsetUnits: 2 });
    },
  }[L.name];
  const mat = (kind, color = '#cccccc') => {
    const key = kind + color;
    if (!cache.has(key)) { const m = make(kind, color); m.userData.shared = true; cache.set(key, m); }
    return cache.get(key);
  };
  mat.glow = glow;
  return mat;
}
