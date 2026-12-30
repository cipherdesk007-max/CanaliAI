// Quello che succede a una figura creata e che la figura da sola non sa dire: si riempie, si svuota, qualcosa la preme, ci scorre dentro, sale, scende, galleggia.
// Frecce piene, uguali per foto e oggetti 3D, piu' uno specchio d'acqua. Tutto dipende solo dai dati e dal tempo.
import { THREE, V, istanze } from './scienza-mat.js';
import { clamp01, lerp, smoothstep } from './math.js';

/** Stessi elenchi in Creato.swift (una prova li confronta). */
/** Quanto schermo prende una parte: al massimo circa meta' (da vicinissimo quasi tutto), e di tutta la cosa resta dentro abbastanza da riconoscerla (`w`, `h`: quanto e' grande la parte rispetto al tutto). */
export const diParte = (w, h, piano, evento) => { const fa = evento && !['accende', 'avvicina', 'allontana', 'sorvola'].includes(evento), [a, b] = piano === 'macro' ? [0.95, 0.7] /* da vicinissimo e' vicino davvero, anche se la parte e' larga come le ali */ : fa ? [0.66, 0.52] : [0.56, 0.44]; /* una parte piccola che fa qualcosa si guarda da piu' vicino, sempre entro circa meta' schermo */ return [Math.max(fa ? 0.58 : 0.12, Math.min(a, 1.45 * w)), Math.max(fa ? 0.48 : 0.1, Math.min(b, 1.1 * h))]; };
export const FLUSSI = { insieme: ['solleva', 'cade', 'galleggia', 'spinge', 'allinea', 'scorre', 'orbita', 'gonfia', 'stringe'], parte: ['riempie', 'svuota', 'scorre', 'spinge'] };
/** "Ricoperta di lastre bianche": il colore lo dice la frase. */
const COLORI = [[/\bbianc\w+/, '#fbf7ee'], [/\bner[oaie]\b/, '#23252c'], [/\bross[oaie]\b/, '#e02a30'], [/\bverd[ei]\b/, '#35b34a'], [/\b(giall\w+|dorat\w+|oro)\b/, '#f5bd22'], [/\b(azzurr\w+|celest\w+)\b/, '#4cb8f5'], [/\bblu\b/, '#2459e0'], [/\b(grigi\w*|argent\w+)\b/, '#b9c0ca'], [/\bmarron\w*/, '#8a5a35']];
/** Di che colore e' quello che entra, esce o scorre: lo dice la frase. Acqua azzurra e sangue rosso, non della tinta del video. */
const ACQUA = '#1fb4f5', FLUIDI = [[/\b(acqua|mare|oceano|pioggia|onde)\b/, ACQUA], [/\bsangue\b/, '#ea2338'], [/\b(lava|magma)\b/, '#ff5a12'], [/\b(benzina|gasolio|petrolio|olio)\b/, '#f0a818'], [/\blatte\b/, '#fff6e6'], [/\b(aria|gas|vapore|ossigeno|fumo|vento)\b/, '#e9f6ff']];
export const fluidoDi = (frase, evento) => { const t = String(frase).toLowerCase(), aria = /\b(l'aria|il gas|il vapore|l'ossigeno|il fumo) (esce|escono|fuoriesce)\b/.test(t) && evento === 'libera'; return evento === 'galleggia' ? ACQUA : evento === 'ricopre' ? (COLORI.find(([r]) => r.test(t)) || FLUIDI.find(([r]) => r.test(t)))?.[1] : aria ? '#e9f6ff' : FLUIDI.find(([r]) => r.test(t))?.[1]; };
/** Quello che non ha una forma (onde, segnale, luce, suono, calore) e' un'onda che fa quello che la frase dice: parte dalla cosa, le arriva, ci passa dentro, ci rimbalza sopra, ne esce piu' debole. */
export const ondaDi = (frase) => { const t = String(frase).toLowerCase(); if (!/\b(ond[ae]|segnal[ei]|wi-?fi|radio|luce|raggi\w*|suon[oi]|rumor[ei]|energia|calore|radiazion[ei]|vibrazion[ei]|impuls[oi])\b/.test(t)) return undefined;
  const debole = /\b(debol\w+|indebol\w+|assorb\w+|attenu\w+|perd\w+)\b/.test(t); return { modo: /\b(rifle\w+|rimbalz\w+|respin\w+)\b/.test(t) ? 'rimbalza' : debole || /\b(attravers\w+|pass\w+|penetr\w+)\b/.test(t) ? 'passa' : /\b(ricev\w+|arriv\w+|cattur\w+|raccogli\w+|colpi\w+)\b/.test(t) ? 'arriva' : 'parte', debole }; };
/** Dove sta il mare all'inizio di ogni piano: chi galleggia sta in superficie, chi e' sceso resta sott'acqua finche' una frase non dice che risale. Vale da un atto all'altro. null = niente mare. */
export function mari(piani, testi, guarda = () => undefined) {
  const M = {}, base = (n) => n.replace(/_dentro$/, ''); for (const p of piani) { p.mare = M[base(p.sogg)] || null; p.fl = {}; for (const I of p.imm) { p.fl[I.parte + ' ' + I.evento] = fluidoDi(testi[I.frase], I.evento); if (I.evento === 'spinge' || I.evento === 'scorre') { const t = String(testi[I.frase]).toLowerCase(); p.verso = /* "mentre avanza": lui va avanti, chi va in alto o indietro e' un altro */ I.evento === 'scorre' && I.parte === 'insieme' && /\bavanz(a|ano)\b/.test(t) ? undefined : /\b(avanti e indietro|va e viene|vanno e vengono)\b/.test(t) ? 'vaevieni' : /\b(peso|verso (il basso|terra))\b/.test(t) ? 'giu' : /\bverso l'alto\b/.test(t) ? 'su' : /\bverso (l'esterno|fuori)\b/.test(t) ? 'fuori' : /\b(verso (l'interno|dentro)|(all')?indietro|verso dietro)\b/.test(t) ? 'dentro' : undefined; } /* una figura disegnata va dalla parte dove guarda; se non si sa, viene verso di noi senza frecce: mai all'indietro */ if (I.evento === 'scorre' && I.parte === 'insieme' && p.verso === undefined) { const g = guarda(I.sogg); if (g !== undefined) p.verso = g < 0 ? 'dentro' : g > 0 ? undefined : 'incontro'; } if (I.evento === 'propaga') p.onda = ondaDi(testi[I.frase]); const b = base(I.sogg); if (!b.startsWith('creato_') || I.parte !== 'insieme') continue; if (!M[b] && fluidoDi(testi[I.frase], I.evento) !== ACQUA) continue; if (I.evento === 'galleggia' || I.evento === 'solleva') M[b] = 'sopra'; if (I.evento === 'cade' || I.evento === 'spinge') M[b] = 'sotto'; } }
}
/** Da che parte guarda una figura disegnata: -1 sinistra, 1 destra, 0 non si sa. Lo dicono i pezzi che l'occhio ha gia' trovato nel disegno (`zone`): chi sta davanti e chi sta dietro. Nessuna domanda in piu'. Non e' una figura: undefined. */
const DAVANTI = /^(test[ae]|muso|musi|becc[oh]\w*|occhi\w*|nas[oi]|antenn\w*|prua|far[oi]|proboscide|bocca|cofano)(_|$)/, DIETRO = /^(cod[ae]|poppa|timone|elica|scia|sella|baule)(_|$)/;
export function guardaDi(foto) { if (!foto) return undefined; const m = (re) => { const L = Object.entries(foto.zone || {}).filter(([k]) => re.test(k)).map(([, z]) => (z[0] + z[2]) / 2); return L.length ? L.reduce((a, b) => a + b, 0) / L.length : undefined; }, a = m(DAVANTI), b = m(DIETRO), d = a !== undefined && b !== undefined ? a - b : a !== undefined ? a - 0.5 : b !== undefined ? 0.5 - b : 0; return Math.abs(d) < 0.12 ? 0 : Math.sign(d); }
/** "Di notte guardano le stelle": la frase dice che e' buio, e il posto si fa notte anche se di solito e' giorno. */
export const diNotte = (t) => /\b(di notte|nella notte|la notte|notte fonda|notturn[oaie]|al buio)\b/i.test(t || '') && !/\b(giorn[oi]|non|senza|domani|ieri)\b/i.test(t || '');
/** Un serbatoio si disegna solo se e' un serbatoio: un recipiente fatto dall'uomo, e la frase dice quale liquido o gas ci entra o ne esce. Una sala piena di gente, un seme, uno stomaco no. Stesse regole in RegiaRacconto.swift (`Scala.cavo`, `Scala.contenuto`): una prova le confronta. */
const RECIPIENTI = "cass[ae](?!_(?:armonic|toracic|acustic|di_risonanza))|serbato\\w*|vasc\\w*|cistern\\w*|caldai\\w*|tanic\\w*|bott[ei]|bottigli\\w*|baril\\w*|bidon\\w*|bombol\\w*|contenitor\\w*|recipient\\w*", FLUIDI_DETTI = 'acqua|mare|pioggia|sangue|lava|magma|benzina|gasolio|petrolio|olio|latte|aria|gas|vapore|ossigeno|fumo';
export const cavo = (id) => new RegExp(`^(?:${RECIPIENTI})(?:_|$)`).test(id);
export const contenuto = (frase) => { const t = String(frase).toLowerCase().replace(/\u2019/g, "'"), m = /(?<![\p{L}])(?:riemp|svuot)\p{L}*\s+(?:(?!(?:il|lo|la|i|gli|le|un|uno|una)\s)\p{L}+\s+){0,2}?(?:di\s+|d'|del\s+|dell'|dello\s+|della\s+|con\s+(?:l'|il\s+|la\s+)?)(\p{L}+)/u.exec(t); return m ? new RegExp(`^(?:${FLUIDI_DETTI})$`).test(m[1]) : new RegExp(`(?<!\\p{L})(?:${FLUIDI_DETTI})(?!\\p{L})`, 'u').test(t); };
/** "Piccole casse spostano l'acqua verso prua": chi si raddrizza lo fa con l'acqua che passa da un serbatoio all'altro. Solo se la frase nomina il serbatoio: un pesce che tiene l'equilibrio nell'acqua non ne ha. */
export const travasa = (frase) => contenuto(frase) && String(frase).toLowerCase().split(/[^\p{L}]+/u).some(cavo);
/** Di che colore e' quello che riempie: se la frase dice "di che cosa", quello, e non il primo liquido nominato. */
const colma = (frase, evento) => { const t = String(frase).toLowerCase().replace(/\u2019/g, "'"), m = /(?<![\p{L}])(?:riemp|svuot)\p{L}*\s+(?:(?!(?:il|lo|la|i|gli|le|un|uno|una)\s)\p{L}+\s+){0,2}?(?:di\s+|d'|del\s+|dell'|dello\s+|della\s+|con\s+(?:l'|il\s+|la\s+)?)(\p{L}+)/u.exec(t); return fluidoDi(m ? m[1] : t, evento); };
/** Un livello che sale e' un liquido o un gas: "si riempie di animali", "di suono", "di gente" no, e li' la parte si illumina e basta. */
export const coloreDi = (frase, evento) => (/^(riempie|svuota)$/.test(evento) ? (contenuto(frase) ? colma(frase, evento) : undefined) : fluidoDi(frase, evento));
/** I recipienti: le parti di una figura creata che nel video si riempiono o si svuotano. Quanto sono piene e di che cosa all'inizio di ogni piano (`p.vasche`, `p.dentro`), e se il nome e' al plurale (allora se ne vedono due, ai due capi). Il contenuto resta quello finche' una frase non ne dice un altro. */
export function vasche(piani, testi) {
  const V = {}, L = {}, D = {}, vale = (I) => /^(riempie|svuota)$/.test(I.evento) && I.sogg.startsWith('creato_') && I.parte !== 'insieme' && cavo(I.parte), tutto = Object.values(testi).join(' ').toLowerCase(), detto = (I) => (contenuto(testi[I.frase]) && colma(testi[I.frase], I.evento)) || null;
  for (const p of piani) for (const I of p.imm) if (vale(I) && !V[I.sogg]?.[I.parte] && detto(I)) { const n = I.parte.split('_')[0]; (V[I.sogg] ||= {})[I.parte] = { due: new RegExp(`(^|[^a-z])(le|i|gli|due|delle|dei|degli|dalle|dai|dagli|alle|ai|agli|nelle|nei|negli) (?:\\w+ )?${n}([^a-z]|$)`).test(tutto) }; (D[I.sogg] ||= {})[I.parte] = detto(I); }
  for (const p of piani) for (const I of p.imm) if (vale(I) && V[I.sogg]?.[I.parte] && L[I.sogg]?.[I.parte] === undefined) (L[I.sogg] ||= {})[I.parte] = I.evento === 'svuota' ? 1 : 0;
  for (const p of piani) { p.vasche = { ...L[p.sogg] }; p.dentro = {}; for (const I of p.imm) if (I.parte in (L[I.sogg] || {})) { if (vale(I)) { D[I.sogg][I.parte] = detto(I) || D[I.sogg][I.parte]; L[I.sogg][I.parte] = I.evento === 'svuota' ? 0 : 1; } p.dentro[I.parte] = D[I.sogg][I.parte]; } } return V;
}
/** Il moto che si vede in questo piano: quello rimasto da un piano di prima non conta piu', lo dice `mare`. */
const suoi = (S, v) => Object.entries(S.pr).filter(([q, k]) => /^insieme (solleva|cade|galleggia|allinea|scorre|orbita|gonfia|stringe)$/.test(q) && k > 0 && (!v?.eventi || v.eventi.some((e, i) => 'insieme ' + e === q && v.parti[i] === 'insieme')));
/** Quanto e' pieno. */
export const pieno = (e, k) => (e === 'svuota' ? 1 - k : k);
/** `premetti` di una figura: chi si svuota prima si vede pieno, anche se nessuna frase l'ha riempito. */
export const conPieno = (f) => Object.assign(f, { pieno: (S, p) => { delete S.pr[p + ' svuota']; S.pr[p + ' riempie'] = 1; } });
/** Di quanto e' spostata tutta la figura. Si parte da ferma; chi e' sceso e poi risale riparte da dove era arrivato. */
export function sposta(S, t, alta, v, livella) {
  const U = suoi(S, v), u = U.at(-1), culla = v?.mare ? { y: 0.05 * Math.sin(t * 1.5), gira: 0.015 * Math.sin(t * 1.1) } : { y: 0, gira: 0 }; if (!u) return culla;
  // si inclina avanti e indietro: chi cerca l'equilibrio finisce dritto, chi viene guidato resta puntato
  if (u[0].endsWith('allinea')) return { y: culla.y, gira: culla.gira + 0.24 * Math.sin(6.2832 * (livella ? 1 : 0.8) * u[1]) };
  { // la cosa intera va avanti o indietro, gira su se stessa, si gonfia, si restringe
    const e = u[0].split(' ')[1], k = u[1], x = smoothstep(0, 1, k); if (e === 'scorre' && v?.verso === 'incontro') return { ...culla, y: culla.y + 0.05 * Math.sin(k * 12.566), scala: lerp(0.66, 1.1, x) }; if (e === 'scorre') return { ...culla, x: v?.verso === 'vaevieni' ? 0.34 * Math.sin(12.566 * k) : (v?.verso === 'dentro' ? -1 : 1) * lerp(-0.34, 0.34, x) };
    if (e === 'orbita') return { ...culla, ruota: 6.2832 * x }; if (e === 'gonfia') return { ...culla, scala: lerp(0.68, 1.12, x) }; if (e === 'stringe') return { ...culla, scala: lerp(1.06, 0.7, x) }; }
  const e = u[0].split(' ')[1], k = u[1], a = Math.min(1.2, Math.max(0.6, 0.5 * alta)), x = smoothstep(0, 1, k), p = U.at(-2)?.[0].split(' ')[1], da = p === 'cade' ? -a : p === 'solleva' ? a : 0;
  if (e === 'galleggia') { const on = smoothstep(0, 0.35, k); return { y: lerp(da || -0.2 * a * on, 0.12 * a, x) + 0.06 * on * Math.sin(t * 1.9), gira: 0.03 * on * Math.sin(t * 1.3 + 0.6) }; }
  return { y: lerp(da, e === 'solleva' ? a : -a, x), gira: (e === 'solleva' ? 0.05 : -0.05) * Math.sin(Math.PI * x) };
}

const FRECCIA = () => new THREE.LatheGeometry([[0, -0.5], [0.105, -0.5], [0.12, -0.48], [0.12, 0.02], [0.28, 0.02], [0.29, 0.05], [0, 0.5]].map(([x, y]) => new THREE.Vector2(x, y)), 26);
const ACQUA_V = 'varying vec2 w;void main(){w=position.xy;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}';
const ACQUA_F = 'varying vec2 w;uniform float uT,uK,uFo;uniform vec3 uTi;void main(){float o=.055*sin(w.x*2.1+uT*1.7)+.03*sin(w.x*4.7-uT*2.3),d=o-w.y;if(uFo>.5){/* in fondo: scurisce verso il basso, con la luce che cala da sopra */float h=clamp((w.y+8.)/6.,0.,1.),ra=.5+.5*sin((w.x+w.y*.35)*2.6+uT*.5);gl_FragColor=vec4(mix(uTi*.16,uTi*.95,h)+vec3(.10)*ra*h*h,uK*mix(.42,.27,h));return;}if(d<0.)discard;float riga=1.-smoothstep(.0,.06,d);vec3 c=mix(uTi*(1.05-.13*min(d,6.)),vec3(1.),.75*riga+.10*exp(-d*3.));gl_FragColor=vec4(c,uK*max(riga*.95,.30+.05*min(d,6.)));}';

/** Onde viste di profilo: archi che viaggiano da una parte all'altra della cosa. */
const ARCO = () => new THREE.TorusGeometry(1, 0.075, 12, 44, 1.5).rotateZ(-0.75).translate(-1, 0, 0);
export function onde(ctx, g) {
  const mat = ctx.M({ c: '#ffffff', r: 0.3, lacca: 0.5, u: { uOn: { value: ctx.tinta } }, glsl: 'col=uOn;luce=col*.6;' }), F = istanze(ARCO(), mat, 16, () => {}, { colori: false, cast: false }), G = new THREE.Group(), z0 = V(0, 0, 1); F.userData.tinta = 'processo'; G.add(F); g.add(G); F.visible = false;
  return (b, k, t, az, onda) => {
    F.visible = Boolean(onda && k > 0.002); if (!F.visible) return; const a = az * Math.PI / 180, c = b.getCenter(V()), s = b.getSize(V()), lar = Math.abs(Math.cos(a)) * s.x + Math.abs(Math.sin(a)) * s.z, fondo = Math.abs(Math.sin(a)) * s.x + Math.abs(Math.cos(a)) * s.z; G.position.copy(c); G.rotation.y = a;
    const m = 0.5 * lar, via = Math.max(0.9, 0.5 * lar), gr = Math.min(0.8, Math.max(0.4, 0.36 * s.y)), vivo = smoothstep(0, 0.15, k), { modo, debole } = onda;
    F.userData.poni((i, o) => {
      const r = (t * 0.32 + i / (modo === 'passa' ? 11 : 6)) % 1, orlo = smoothstep(0, 0.14, r) * smoothstep(1, 0.86, r); let x = 0, y = 0, z = 0, verso = 1, l = gr;
      if (i >= (modo === 'passa' ? 11 : 12)) { o.position.set(0, 0, 0); o.scale.setScalar(1e-5); return; }
      if (modo === 'passa') { x = lerp(-m - via, m + via, r); z = fondo / 2 + 0.12; l *= x > 0 ? (debole ? 0.42 : 0.72) : 1; } // dopo l'ostacolo e' piu' piccola
      else if (modo === 'rimbalza') { const torna = i >= 6; x = torna ? lerp(-m - 0.08, -m - via * 1.15, r) : lerp(-m - via * 1.15, -m - 0.08, r); y = (torna ? -0.34 : 0.34) * Math.min(1.6, s.y); verso = torna ? -1 : 1; }
      else if (modo === 'arriva') { const d = i >= 6 ? 1 : -1; x = d * lerp(m + via * 1.1, 0.3 * m, r); verso = -d; z = fondo / 2 + 0.12; }
      else { const d = i >= 6 ? 1 : -1; x = d * lerp(0.35 * m, m + via * 1.1, r); verso = d; l *= lerp(0.7, 1.25, r); z = fondo / 2 + 0.12; }
      o.position.set(x, y, z); o.quaternion.setFromAxisAngle(z0, verso > 0 ? 0 : Math.PI); o.scale.setScalar(Math.max(1e-5, l * orlo * vivo));
    }, false);
  };
}

/** I pezzi nascono qui, `fai` li mette dove servono. `box(parte)` = dov'e' la parte adesso, `az` = da che parte guarda la camera, `larga` = scatola di tutta la figura. */
export function flussi(ctx, g) {
  const N = 10, uFr = { value: ctx.tinta }, dentro = ctx.tinta.clone(), mat = ctx.M({ c: '#ffffff', r: 0.34, lacca: 0.5, u: { uFr }, glsl: 'col=uFr*.9;luce=col*.42;' }), F = istanze(FRECCIA(), mat, N, () => {}, { colori: false, cast: false }), G = new THREE.Group(); F.userData.tinta = 'processo'; G.add(F); g.add(G);
  const uA = { uT: { value: 0 }, uK: { value: 0 }, uTi: { value: ctx.tinta }, uFo: { value: 0 } }, mare = new THREE.Mesh(new THREE.PlaneGeometry(26, 9), new THREE.ShaderMaterial({ transparent: true, depthWrite: false, uniforms: uA, vertexShader: ACQUA_V, fragmentShader: ACQUA_F })); mare.geometry.translate(0, -4.35, 0); mare.renderOrder = 9; mare.userData.tinta = 'processo'; mare.userData.velo = true; mare.visible = false; g.add(mare);
  // in verticale una freccia non passa mai sopra i sottotitoli: si ritira prima di arrivarci
  const base = mat.onBeforeCompile, chiave = mat.customProgramCacheKey?.bind(mat); mat.onBeforeCompile = (sh, r) => { base?.call(mat, sh, r); sh.vertexShader = sh.vertexShader.replace('#include <project_vertex>', '#include <project_vertex>\n#ifdef USE_INSTANCING\nif(projectionMatrix[0][0]>projectionMatrix[1][1]){mat4 mI=projectionMatrix*modelViewMatrix*instanceMatrix;vec4 c0=mI*vec4(0.,0.,0.,1.),c1=mI*vec4(0.,.5,0.,1.),c2=mI*vec4(0.,-.5,0.,1.);gl_Position=mix(c0,gl_Position,smoothstep(.585,.545,max(c1.y/c1.w,c2.y/c2.w)));}\n#endif'); }; mat.customProgramCacheKey = () => (chiave ? chiave() : '') + '|cima';
  const su = V(0, 1, 0), d = V(), q = V();
  /** Il mare non si muove: e' la figura che scende sotto la riga dell'acqua, o che la raggiunge. */
  const colAcqua = new THREE.Color(ACQUA), acqua = (S, box, t, a, v, c0) => {
    const u = suoi(S, v).at(-1), e = u?.[0].split(' ')[1], k = u?.[1] ?? 0; if (!v?.mare && e !== 'galleggia' && !(e === 'cade' && ctx.fluido?.('insieme cade') === ACQUA)) return;
    if (v?.vasca) return; if (/_dentro$/.test(ctx.nome || '') && v?.mare !== 'sotto') return; // lo spaccato si guarda da vicino: la riga del mare gli passerebbe sopra
    const T = box('insieme'), ts = T.getSize(V()), tc = T.getCenter(V()), f = Math.abs(Math.sin(a)) * ts.x + Math.abs(Math.cos(a)) * ts.z, alto = Math.min(1.2, Math.max(0.6, 0.5 * ts.y)), riga = -0.08 * ts.y;
    const [y, velo] = e === 'galleggia' ? [riga, v?.mare ? 1 : smoothstep(0, 0.3, k)] : e === 'solleva' && v?.mare === 'sotto' ? [alto + riga, 1] : v?.mare === 'sotto' ? [9, 1] : [riga, 1];
    mare.visible = true; uA.uTi.value = colAcqua; uA.uT.value = t; uA.uK.value = velo * (v?.immerso ? 0.6 : 1); mare.scale.setScalar(v?.mare === 'sotto' ? 1.7 : 1); uA.uFo.value = v?.mare === 'sotto' && e !== 'solleva' ? 1 : 0; mare.rotation.y = a; mare.position.set(tc.x + Math.sin(a) * (f / 2 + 0.2), c0 + (y === 9 ? 5 : y), tc.z + Math.cos(a) * (f / 2 + 0.2));
  };
  return (S, box, t, az = 0, v = null, c0 = 0) => {
    mare.visible = false; acqua(S, box, t, az * Math.PI / 180, v, c0);
    const u = Object.entries(S.pr).filter(([k, q]) => /(solleva|cade|spinge|scorre|riempie|svuota|allinea|orbita)$/.test(k) && q > 0.002 && (!k.startsWith('insieme ') || !v?.eventi || v.eventi.some((e, i) => 'insieme ' + e === k && v.parti[i] === 'insieme'))).at(-1), acq = u && (v?.fl ? v.fl[u[0]] : ctx.fluido?.(u[0])); F.visible = Boolean(u); if (!u) return;
    const [p, e] = u[0].split(' '), k = u[1], fl = !/^(solleva|cade)$/.test(e) && (acq || ctx.fluido?.(u[0])); uFr.value = fl ? dentro.set(fl) : ctx.tinta; const b = box(p), c = b.getCenter(V()), s = b.getSize(V()), T = box('insieme'), tc = T.getCenter(V()), ts = T.getSize(V()), a = az * Math.PI / 180, vivo = smoothstep(0, 0.12, k);
    // si lavora di fronte a chi guarda: x a destra, z verso la camera
    const lar = Math.abs(Math.cos(a)) * s.x + Math.abs(Math.sin(a)) * s.z, fondo = Math.abs(Math.sin(a)) * s.x + Math.abs(Math.cos(a)) * s.z, grande = Math.min(1.25, Math.max(0.6, 0.45 * Math.max(lar, s.y))); G.position.copy(c); G.rotation.y = a; const zf = fondo / 2 + 0.16;
    const metti = (o, x, y, z, vx, vy, l, vis) => { o.position.set(x, y, z); o.quaternion.setFromUnitVectors(su, d.set(vx, vy, 0).normalize()); const m = Math.max(1e-4, vis); o.scale.set(l * 0.8 * m, l * m, l * 0.8 * m); }, via = (o) => { o.position.set(0, 0, 0); o.scale.setScalar(1e-5); };
    const verso = v?.verso, vasca = v?.vasca; F.userData.poni((i, o) => {
      if (e === 'solleva' || e === 'cade') { // due file sotto la figura, nel verso del movimento: sopra ci sono i sottotitoli
        if (i >= 6) return via(o); const v = e === 'solleva' ? 1 : -1, lato = i % 2 ? 1 : -1, r = (t * 0.5 + (i >> 1) / 3) % 1, l = 0.72; return metti(o, lato * Math.min(0.32 * lar, 1.05), -lerp(0.5 * s.y + 0.4, 0.5 * s.y + 1.9, v > 0 ? 1 - r : r), zf + 0.3, 0, v, l, vivo * smoothstep(0, 0.2, r) * smoothstep(1, 0.75, r));
      }
      if (e === 'allinea') { // l'acqua che va da un capo all'altro e torna: la figura si inclina e si rimette dritta
        const g = Math.sin(6.2832 * (acq ? 1 : 0.8) * k); if (!acq) { if (i >= 2) return via(o); const x = i ? 1 : -1, su = g * x >= 0 ? 1 : -1; return metti(o, x * (0.5 * lar - 0.12), su * (0.2 * s.y + 0.55), zf, 0, su, 0.85, vivo * Math.max(0.45, Math.min(1, Math.abs(g) * 1.6))); } // guidata: una freccia per capo, dalla parte dove quel capo va
        if (i >= 4) return via(o); const r = ((i + 0.5) / 4 + 0.1 * g + 1) % 1; return metti(o, lerp(-0.42, 0.42, r) * lar, vasca ? -0.5 * s.y - 0.3 : -0.12 * s.y, zf, vasca ? (Math.cos(6.2832 * k) > 0 ? -1 : 1) /* verso il capo che si sta riempiendo */ : g < -0.05 && k < 0.97 ? -1 : 1, 0, 0.9, vivo * (vasca ? smoothstep(1, 0.93, k) * smoothstep(0.05, 0.3, Math.abs(Math.cos(6.2832 * k))) : Math.max(k > 0.97 ? 0.85 : 0.35, Math.min(1, Math.abs(g) * 2))));
      }
      if (e === 'spinge' && (verso === 'giu' || verso === 'su')) { // un peso: le frecce scendono da sopra seguendo la figura, e dalla base vanno a terra. Verso l'alto il contrario
        const su = verso === 'su' ? 1 : -1; if (i >= 8) return via(o); if (i >= 5) return metti(o, (i - 6) * 0.3 * lar, -0.5 * s.y - 0.42 + su * lerp(-0.35, 0, smoothstep(0.3, 1, k)), zf + 0.3, 0, su, 0.55, vivo * smoothstep(0.25, 0.6, k));  const x = (i - 2) / 2.4, y = 0.5 * s.y * (1 - 0.55 * Math.abs(x)), l = 0.72, batte = 0.09 * Math.sin(t * 5 + i * 0.4) * smoothstep(0.7, 1, k); return metti(o, x * 0.5 * lar, y - 0.05 - su * lerp(0.8, 0, smoothstep(0, 0.75, k)) + batte, zf + 0.3, 0, su, l, vivo);
      }
      if (e === 'spinge') { // tutto attorno, e preme davvero: avanza, tocca, torna un poco
        const n = p === 'insieme' ? 10 : 6; if (i >= n) return via(o); const an = (i + 0.5) / n * 6.2832, x = Math.cos(an), y = Math.sin(an), R = 1 / Math.max(1e-3, (Math.abs(x / (lar / 2)) ** 2.4 + Math.abs(y / (s.y / 2)) ** 2.4) ** (1 / 2.4)), l = Math.min(0.95, grande * (p === 'insieme' ? 1 : 0.75)), batte = 0.09 * Math.sin(t * 5 + i * 0.4) * smoothstep(0.7, 1, k), r = R + l * 0.56 + lerp(0.75, 0, smoothstep(0, 0.75, k)) + batte;
        return metti(o, x * r, y * r, p === 'insieme' ? zf + 0.3 : zf, verso === 'fuori' ? x : -x, verso === 'fuori' ? y : -y, l, vivo);
      }
      if (p === 'insieme' && e === 'scorre' && verso !== 'giu' && verso !== 'su') { // la cosa intera si sposta: le frecce sotto dicono da che parte
        if (i >= 3 || verso === 'incontro') return via(o); const m = verso === 'vaevieni' ? (Math.cos(12.566 * k) < 0 ? -1 : 1) : verso === 'dentro' ? -1 : 1, r = (t * 0.6 + i / 3) % 1; return metti(o, m * lerp(-0.45, 0.45, r) * Math.max(lar, 1.6), -0.5 * s.y - 0.42, zf + 0.2, m, 0, 0.62, vivo * smoothstep(0, 0.2, r) * smoothstep(1, 0.8, r));
      }
      if (e === 'orbita') { // gira su se stessa: tre frecce le corrono attorno
        if (i >= 3 || p !== 'insieme') return via(o); const an = -(t * 1.7 + i * 2.0944), R = 0.5 * Math.min(lar, s.y) + 0.42, rx = Math.max(R, Math.min(1.75, 0.5 * lar + 0.35)), ry = Math.max(R, Math.min(1.7, 0.5 * s.y + 0.35)); return metti(o, Math.cos(an) * rx, Math.sin(an) * ry, zf + 0.25, Math.sin(an) * rx, -Math.cos(an) * ry, 0.6, vivo);
      }
      if (e === 'scorre') { // attraversa la parte e va verso fuori, dalla parte dove la parte sporge
        if (i >= 6) return via(o); if (verso === 'giu' || verso === 'su') { // "spingono l'aria verso il basso": la direzione la dice la frase
          const w = verso === 'su' ? 1 : -1, r = (t * 0.55 + (i % 2) / 2 + (i >> 1) * 0.17) % 1, l = grande * 0.62; return metti(o, ((i >> 1) - 1) * 0.36 * Math.max(lar, 1.2), w * lerp(-0.25 * s.y, 0.5 * s.y + 0.95, r), zf + 0.3, 0, w, l, vivo * smoothstep(0, 0.18, r) * smoothstep(1, 0.8, r)); }
        q.copy(c).sub(tc); const fx = q.x * Math.cos(a) - q.z * Math.sin(a), v = (fx < -0.12 * ts.x ? -1 : 1) * (verso === 'dentro' ? -1 : 1), r = (t * 0.55 + i / 6) % 1, riga = [0, 0.8, -0.8][i % 3], l = grande * 0.7;
        return metti(o, v * lerp(-0.55 * lar - 0.1, 0.55 * lar + 0.75, r), riga * Math.min(0.5 * s.y, 0.55), zf, v, 0, l, vivo * smoothstep(0, 0.18, r) * smoothstep(1, 0.8, r));
      }
      if (i >= 3) return via(o); // riempie, svuota: dal basso, finche' il livello si muove
      const v = e === 'riempie' ? 1 : -1, r = (t * 0.75 + i / 3) % 1, l = Math.min(0.75, grande * 0.7), y0 = -s.y / 2 - l * 0.55; return metti(o, (i - 1) * Math.min(lar * 0.32, 0.95), y0 - (v > 0 ? lerp(0.6, 0, r) : lerp(0, 0.6, r)), zf * 0.6, 0, v, l, vivo * smoothstep(1, 0.86, k) * smoothstep(0, 0.2, r) * smoothstep(1, 0.8, r));
    }, false);
  };
}
