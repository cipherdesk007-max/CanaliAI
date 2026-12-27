// "disegno": un componente che l'AI si e' fatta nel laboratorio (grafico, schema, animazione, effetto). Qui arrivano solo i suoi fotogrammi, immagini PNG trasparenti:
// il programmino non entra mai in questa pagina. Diventano una lastra intagliata con un po' di spessore, nei colori del video.
import { THREE, V, maglia } from './scienza-mat.js';
import { CAMERA, STUDI, scheda } from './catalogo-base.js';
export const TETTO_DISEGNI = 3, TETTO_FOTOGRAMMI = 48, PESO_DISEGNO = 3.2e6, EV_DISEGNO = 'forma';
export function schedaDisegno(c) {
  const parti = {}; for (const p of c.parti) parti[p.id] = { dice: p.dice, eventi: { ...CAMERA, [EV_DISEGNO]: {} }, parole: p.parole };
  return scheda({ dice: c.dice, parole: c.parole, tinta_su: 'la cosa importante del disegno', parti, ancore: [], piani: ['medio'], ambienti: { vuoto: STUDI }, non_sa: ['persone'], scheda_visiva: { semplificato: ['disegno fatto apposta: forme semplici, non una cosa vera'], fonti: [], controllata: null } });
}
export const EV_DISEGNI = { [EV_DISEGNO]: (S, k, a, p) => { S.pr[p + ' ' + EV_DISEGNO] = k; } };
/** Apre i fotogrammi. Tutti della stessa misura. */
export async function caricaDisegni(c) {
  const Q = {}; for (const [id, d] of Object.entries(c.disegni)) { Q[id] = await Promise.all(d.fotogrammi.map(async (u) => { const x = new Image(); x.src = u; await x.decode(); return x; })); if (Q[id].some((x) => x.width !== Q[id][0].width || x.height !== Q[id][0].height)) throw new Error('fotogrammi di misure diverse'); }
  return Q;
}
const STRATI = 9, SPESSO = 0.08, LARGO = 3.2;
export function disegnato(ctx, c, Q) {
  const g = new THREE.Group(), T = {}, uDiT = { value: ctx.tinta };
  for (const p of c.parti) {
    const F = Q[p.id], w = F[0].width, h = F[0].height, tela = document.createElement('canvas'); tela.width = w; tela.height = h; const x = tela.getContext('2d'), t = new THREE.CanvasTexture(tela); t.colorSpace = THREE.SRGBColorSpace; t.anisotropy = 8; t.generateMipmaps = true; t.minFilter = THREE.LinearMipmapLinearFilter;
    // quasi tutto grigio, un solo colore forte: quello del video, dove il disegno ne ha uno
    const mat = (k) => ctx.M({ c: '#ffffff', r: 0.5, spec: 0.3, env: 0.4, u: { uDiF: { value: t }, uDiT, uDiZ: { value: k } }, lati: 2, glsl: 'vec4 f=texture2D(uDiF,vU);if(f.a<.45)discard;vec3 q=f.rgb/max(f.a,.01);float a=max(q.r,max(q.g,q.b)),b=min(q.r,min(q.g,q.b)),l=dot(q,vec3(.3,.55,.15)),s=smoothstep(.25,.6,(a-b)/max(a,.02))*smoothstep(.02,.08,a);col=mix(vec3(l)*vec3(.97,.99,1.02),uDiT*(.55+.6*a),s);col*=mix(.22,1.,uDiZ);luce=col*mix(.05,.55,uDiZ);col*=.6;rug=.5;' });
    const G = new THREE.Group(), alto = LARGO * h / w, geo = new THREE.PlaneGeometry(LARGO, alto), fronte = mat(1), lato = mat(0); for (let i = 0; i < STRATI; i++) { const m = maglia(geo, i === STRATI - 1 ? fronte : lato, { cast: false }); m.position.z = SPESSO * (i / (STRATI - 1) - 0.5); m.userData.tinta = p.id; G.add(m); }
    G.visible = false; g.add(G); let ora = -1;
    T[p.id] = { g: G, alto, tex: t, metti(k) { const y = Math.min(1, Math.max(0, k)) * (F.length - 1); if (Math.abs(y - ora) < 1e-4) return; ora = y; const i = Math.min(F.length - 1, Math.floor(y + 1e-6)), r = y - i; x.globalCompositeOperation = 'source-over'; x.clearRect(0, 0, w, h); x.globalAlpha = 1 - (r > 0.02 ? r : 0); x.drawImage(F[i], 0, 0); if (r > 0.02 && i + 1 < F.length) { x.globalCompositeOperation = 'lighter'; x.globalAlpha = r; x.drawImage(F[i + 1], 0, 0); } x.globalAlpha = 1; t.needsUpdate = true; } };
  }
  const primo = c.parti[0].id; let ora = primo; const scatola = (p) => { const a = (T[p] || T[ora]).alto; return new THREE.Box3(V(-LARGO / 2, -a / 2, -SPESSO), V(LARGO / 2, a / 2, SPESSO)); };
  return {
    gruppo: g, tinte: Object.fromEntries(c.parti.map((p) => [p.id, [p.id]])), giri: [-16, 16], luci: { k: 1.0, env: 0.9 },
    posa(S, t, v) { let id = v.parti[0]; v.parti.forEach((p, i) => { if (T[p] && (p + ' ' + EV_DISEGNO in S.pr || !i)) id = p; }); ora = T[id] ? id : primo; for (const k in T) T[k].g.visible = k === ora; const c1 = ora + ' ' + EV_DISEGNO, atteso = v.parti.some((p, i) => p === ora && v.eventi[i] === EV_DISEGNO); T[ora].metti(c1 in S.pr ? S.pr[c1] : atteso ? 0 : 1); },
    scatola, centraSu: () => null, ancora: (p) => V(0, scatola(p).max.y, SPESSO), vista: ({ lato }) => ({ az: { davanti: -5, tre_quarti: 11, fianco: 15, dietro: -11, alto: 7, basso: -8 }[lato] ?? 6, el: { alto: 10, basso: -6 }[lato] ?? 3, riempie: [1.06, 0.7] }),
    libera() { for (const k in T) T[k].tex.dispose(); },
  };
}
/** `immagine` = il controllo delle immagini di cs-creato.js (tipo, peso, lati). */
export function guastiDisegno(c, immagine) {
  const E = [], D = c.disegni, n = D && typeof D === 'object' && !Array.isArray(D) ? Object.keys(D) : []; if (!n.length || n.length > TETTO_DISEGNI || c.parti.length !== n.length || c.parti.some((p) => !Object.hasOwn(D, p.id))) return ['disegni e parti diversi'];
  for (const k of n) { const F = D[k].fotogrammi; if (!Array.isArray(F) || F.length < 2 || F.length > TETTO_FOTOGRAMMI || F.reduce((a, x) => a + (typeof x === 'string' ? x.length : 1e9), 0) > PESO_DISEGNO || !F.every((x) => immagine(x, 4e5, 'data:image/png'))) E.push('fotogrammi di ' + k); }
  return E;
}
