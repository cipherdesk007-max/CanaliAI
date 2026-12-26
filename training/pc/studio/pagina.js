// Dentro la pagina della scena, sul Mac: disegna i fotogrammi uno per uno e li manda al programma.
//   scena 3D (canvas WebGL) + testi (HTML) -> un fotogramma solo -> colori video BT.709 (NV12) sulla scheda grafica
//   -> codificatore H.264 del Mac (WebCodecs), oppure fotogrammi grezzi a ffmpeg se WebCodecs non va.
// I testi sono HTML sopra il canvas: si fotografano con un SVG che contiene la stessa pagina, e solo quando cambiano.
// Ogni fotogramma dipende solo dal suo istante: rifare un pezzo dopo un'interruzione da' lo stesso risultato.
(() => {
'use strict';
const manda = (tipo, dati) => window.__canaliai(JSON.stringify({ tipo, ...dati }));
const b64 = (u8) => { if (u8.toBase64) return u8.toBase64(); let s = ''; for (let i = 0; i < u8.length; i += 32768) s += String.fromCharCode.apply(null, u8.subarray(i, i + 32768)); return btoa(s); };
const FPS = 30, $ = (id) => document.getElementById(id), dorme = () => new Promise((r) => { const c = new MessageChannel(); c.port1.onmessage = () => { c.port1.close(); r(); }; c.port2.postMessage(0); });

// ------------------------------------------------------------------ testi
const ser = new XMLSerializer(), attr = (s) => String(s || '').replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
let testa = '', ultimoSvg = '', img = null;
/** Ridisegna il livello dei testi solo se e' cambiato. true = cambiato. Il disegno e' vettoriale: nitido alla misura finale. */
async function testi(cx) {
  if (window.__video) return false;                       // giro nuovo (scena.json): le scritte le disegna gia' la scena nel suo canvas
  const de = document.documentElement, w = innerWidth, h = innerHeight;
  if (!testa) testa = `<style>${document.querySelector('style').textContent.replace(/&/g, '&amp;').replace(/</g, '&lt;')} html, body { background: none !important; }</style>`;
  const dentro = ['scrim', 'labels', 'title', 'big', 'caption'].map((i) => $(i)).filter((e) => e && e.style.opacity !== '0' && e.childNodes.length + (e.id === 'scrim')).map((e) => ser.serializeToString(e)).join('');
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}"><foreignObject width="100%" height="100%"><html xmlns="http://www.w3.org/1999/xhtml" lang="it" style="${attr(de.getAttribute('style'))}"><head>${testa}</head><body class="${attr(document.body.className)}" style="position:relative;width:${w}px;height:${h}px">${dentro}</body></html></foreignObject></svg>`;
  if (svg === ultimoSvg) return false;
  const nuova = new Image(); nuova.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg); await nuova.decode();
  img = nuova; ultimoSvg = svg; cx.clearRect(0, 0, cx.canvas.width, cx.canvas.height); cx.drawImage(img, 0, 0, cx.canvas.width, cx.canvas.height); return true;
}

// ------------------------------------------------------------------ unione e colori
const VS = '#version 300 es\nin vec2 p; void main(){ gl_Position = vec4(p, 0., 1.); }';
// riga 0 = in alto. Prima passata: scena + testi + barra. Seconda: Y a gruppi di 4 pixel, poi U e V intercalati a meta' misura.
const FS1 = `#version 300 es
precision highp float; uniform sampler2D scena, testi; uniform vec2 dim; uniform vec4 barra; uniform vec2 lunga; out vec4 o;
void main(){ ivec2 q = ivec2(gl_FragCoord.xy); vec3 c = texelFetch(scena, q, 0).rgb; vec4 t = texelFetch(testi, q, 0); c = t.rgb + c * (1. - t.a);
  if (gl_FragCoord.x < lunga.x && gl_FragCoord.y < lunga.y) c = mix(c, barra.rgb, barra.a); o = vec4(c, 1.); }`;
const FS2 = `#version 300 es
precision highp float; uniform sampler2D f; uniform int H; out vec4 o;
float Y(ivec2 p){ return (16. + 219. * dot(texelFetch(f, p, 0).rgb, vec3(.2126, .7152, .0722))) / 255.; }
vec2 C(ivec2 p){ p *= 2; vec3 c = (texelFetch(f, p, 0).rgb + texelFetch(f, p + ivec2(1, 0), 0).rgb + texelFetch(f, p + ivec2(0, 1), 0).rgb + texelFetch(f, p + ivec2(1, 1), 0).rgb) * .25;
  float y = dot(c, vec3(.2126, .7152, .0722)); return (128. + 224. * vec2((c.b - y) / 1.8556, (c.r - y) / 1.5748)) / 255.; }
void main(){ ivec2 q = ivec2(gl_FragCoord.xy); if (q.y < H) { q.x *= 4; o = vec4(Y(q), Y(q + ivec2(1, 0)), Y(q + ivec2(2, 0)), Y(q + ivec2(3, 0))); }
  else { q = ivec2(q.x * 2, q.y - H); o = vec4(C(q), C(q + ivec2(1, 0))); } }`;

function unione(W, H) {
  const cv = document.createElement('canvas'); cv.width = W; cv.height = H;
  const g = cv.getContext('webgl2', { antialias: false, alpha: false, preserveDrawingBuffer: true, powerPreference: 'high-performance' }); if (!g) throw new Error('WebGL 2 non disponibile');
  const prog = (fs) => { const p = g.createProgram(); for (const [t, s] of [[g.VERTEX_SHADER, VS], [g.FRAGMENT_SHADER, fs]]) { const x = g.createShader(t); g.shaderSource(x, s); g.compileShader(x); if (!g.getShaderParameter(x, g.COMPILE_STATUS)) throw new Error(g.getShaderInfoLog(x)); g.attachShader(p, x); } g.bindAttribLocation(p, 0, 'p'); g.linkProgram(p); return p; };
  const tex = () => { const t = g.createTexture(); g.bindTexture(g.TEXTURE_2D, t); for (const [k, v] of [[g.TEXTURE_MIN_FILTER, g.NEAREST], [g.TEXTURE_MAG_FILTER, g.NEAREST], [g.TEXTURE_WRAP_S, g.CLAMP_TO_EDGE], [g.TEXTURE_WRAP_T, g.CLAMP_TO_EDGE]]) g.texParameteri(g.TEXTURE_2D, k, v); return t; };
  const p1 = prog(FS1), p2 = prog(FS2), tS = tex(), tT = tex(), tU = tex(); g.texImage2D(g.TEXTURE_2D, 0, g.RGBA8, W, H, 0, g.RGBA, g.UNSIGNED_BYTE, null);
  const tN = tex(), w4 = W / 4, h2 = H * 1.5; g.texImage2D(g.TEXTURE_2D, 0, g.RGBA8, w4, h2, 0, g.RGBA, g.UNSIGNED_BYTE, null);
  const fbo = (t) => { const f = g.createFramebuffer(); g.bindFramebuffer(g.FRAMEBUFFER, f); g.framebufferTexture2D(g.FRAMEBUFFER, g.COLOR_ATTACHMENT0, g.TEXTURE_2D, t, 0); return f; }, fU = fbo(tU), fN = fbo(tN);
  g.bindBuffer(g.ARRAY_BUFFER, g.createBuffer()); g.bufferData(g.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), g.STATIC_DRAW); g.enableVertexAttribArray(0); g.vertexAttribPointer(0, 2, g.FLOAT, false, 0, 0);
  g.pixelStorei(g.UNPACK_COLORSPACE_CONVERSION_WEBGL, g.NONE); const u = (p, n) => g.getUniformLocation(p, n), byte = w4 * h2 * 4;
  const libere = [], prendi = () => libere.pop() || (() => { const b = g.createBuffer(); g.bindBuffer(g.PIXEL_PACK_BUFFER, b); g.bufferData(g.PIXEL_PACK_BUFFER, byte, g.STREAM_READ); g.bindBuffer(g.PIXEL_PACK_BUFFER, null); return b; })();
  let primoTesto = true;
  return {
    /** Unisce e avvia la lettura; il risultato si ritira dopo con `ritira`, cosi' scheda grafica e codificatore lavorano insieme. */
    avvia(scena, testiCv, cambiati, barra, lunga) {
      if (g.isContextLost()) throw new Error('scheda grafica persa');
      g.activeTexture(g.TEXTURE0); g.bindTexture(g.TEXTURE_2D, tS); g.pixelStorei(g.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false); g.texImage2D(g.TEXTURE_2D, 0, g.RGBA8, g.RGBA, g.UNSIGNED_BYTE, scena);
      g.activeTexture(g.TEXTURE1); g.bindTexture(g.TEXTURE_2D, tT); if (cambiati || primoTesto) { g.pixelStorei(g.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true); g.texImage2D(g.TEXTURE_2D, 0, g.RGBA8, g.RGBA, g.UNSIGNED_BYTE, testiCv); primoTesto = false; }
      g.useProgram(p1); g.uniform1i(u(p1, 'scena'), 0); g.uniform1i(u(p1, 'testi'), 1); g.uniform4fv(u(p1, 'barra'), barra); g.uniform2fv(u(p1, 'lunga'), lunga); g.bindFramebuffer(g.FRAMEBUFFER, fU); g.viewport(0, 0, W, H); g.drawArrays(g.TRIANGLES, 0, 3);
      g.activeTexture(g.TEXTURE0); g.bindTexture(g.TEXTURE_2D, tU); g.useProgram(p2); g.uniform1i(u(p2, 'f'), 0); g.uniform1i(u(p2, 'H'), H); g.bindFramebuffer(g.FRAMEBUFFER, fN); g.viewport(0, 0, w4, h2); g.drawArrays(g.TRIANGLES, 0, 3);
      const b = prendi(); g.bindBuffer(g.PIXEL_PACK_BUFFER, b); g.readPixels(0, 0, w4, h2, g.RGBA, g.UNSIGNED_BYTE, 0); g.bindBuffer(g.PIXEL_PACK_BUFFER, null); const s = g.fenceSync(g.SYNC_GPU_COMMANDS_COMPLETE, 0); g.flush(); return { b, s };
    },
    async ritira({ b, s }) {
      for (;;) { const r = g.clientWaitSync(s, 0, 0); if (r === g.ALREADY_SIGNALED || r === g.CONDITION_SATISFIED) break; if (r === g.WAIT_FAILED || g.isContextLost()) throw new Error('scheda grafica persa'); await dorme(); }
      g.deleteSync(s); const x = new Uint8Array(byte); g.bindBuffer(g.PIXEL_PACK_BUFFER, b); g.getBufferSubData(g.PIXEL_PACK_BUFFER, 0, x); g.bindBuffer(g.PIXEL_PACK_BUFFER, null); libere.push(b); return x;
    },
  };
}

// ------------------------------------------------------------------ fotogrammi
let M = null;
const colore = (s) => { const m = String(s).match(/[\d.]+/g).map(Number); return [m[0] / 255, m[1] / 255, m[2] / 255, m[3] ?? 1]; };
function motore() {
  if (M) return M;
  const scena = document.querySelector('canvas'), W = scena.width, H = scena.height, t = document.createElement('canvas'); t.width = W; t.height = H;
  if (W % 4 || H % 2) throw new Error(`misure non valide ${W}x${H}`);
  return M = { scena, W, H, gs: scena.getContext('webgl2'), cx: t.getContext('2d'), u: unione(W, H), pr: $('progress') };   // `pr` manca negli Short del giro nuovo: niente barra
}
async function fotogramma(i) {
  const m = motore(); window.seek(i / FPS); if (m.gs && m.gs.isContextLost()) throw new Error('scheda grafica persa');      // three.js non lo dice: disegnerebbe nero
  const cambiati = await testi(m.cx); if (!m.pr) return m.u.avvia(m.scena, m.cx.canvas, cambiati, [0, 0, 0, 0], [0, 0]);
  const r = m.pr.getBoundingClientRect(), k = m.W / innerWidth;
  return m.u.avvia(m.scena, m.cx.canvas, cambiati, m.barra ??= colore(getComputedStyle(m.pr).backgroundColor), [r.width * k, r.height * k]);
}
const CODEC = { codec: 'avc1.640028', framerate: FPS, bitrate: 12e6, bitrateMode: 'variable', latencyMode: 'quality', avc: { format: 'annexb' } };
const SPAZIO = { primaries: 'bt709', transfer: 'bt709', matrix: 'bt709', fullRange: false };

/** Disegna i fotogrammi [da, a) e li manda come pezzo H.264 autonomo (via = 'codec') o come NV12 grezzi (via = 'grezzo'). */
async function pezzo(da, a, via) {
  const m = motore(), { W, H } = m, coda = []; let inviati = 0, enc = null, errore = null, t0 = performance.now(), ultimo = t0;
  if (via === 'codec') {
    enc = new VideoEncoder({ output: (c) => { const u = new Uint8Array(c.byteLength); c.copyTo(u); manda('dati', { b: b64(u) }); }, error: (e) => { errore = e; } });
    enc.configure({ ...CODEC, width: W, height: H, hardwareAcceleration: window.__accelera || 'no-preference' });
  }
  const scarica = async () => {
    const [i, f] = coda.shift(), x = await m.u.ritira(f); if (errore) throw errore;
    if (window.__impronte) manda('impronta', { i, h: Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256', x)).slice(0, 8), (v) => v.toString(16).padStart(2, '0')).join('') });
    if (enc) { while (enc.encodeQueueSize > 6) { await dorme(); if (errore) throw errore; } const v = new VideoFrame(x, { format: 'NV12', codedWidth: W, codedHeight: H, timestamp: Math.round(i * 1e6 / FPS), duration: Math.round(1e6 / FPS), colorSpace: SPAZIO }); enc.encode(v, { keyFrame: (i - da) % 60 === 0 }); v.close(); } else { while (++inviati - (window.__scritti || 0) > 8) { inviati--; await dorme(); } manda('dati', { b: b64(x) }); }
  };
  for (let i = da; i < a; i++) { coda.push([i, await fotogramma(i)]); if (coda.length > 2) await scarica(); const o = performance.now(); if (o - ultimo > 700) { ultimo = o; manda('passo', { i }); } }
  while (coda.length) await scarica();
  if (enc) { await enc.flush(); enc.close(); if (errore) throw errore; }
  return (performance.now() - t0) / (a - da);
}
/** Un fotogramma in JPEG (miniatura e anteprima), largo `w` pixel. */
async function foto(i, w, q) {
  const m = motore(); window.seek(i / FPS); await testi(m.cx); const c = document.createElement('canvas'); c.width = w; c.height = Math.round(w * m.H / m.W); const x = c.getContext('2d');
  x.drawImage(m.scena, 0, 0, c.width, c.height); x.drawImage(m.cx.canvas, 0, 0, c.width, c.height); if (!m.pr) return c.toDataURL('image/jpeg', q).split(',')[1]; const r = m.pr.getBoundingClientRect(), k = c.width / innerWidth; x.fillStyle = getComputedStyle(m.pr).backgroundColor; x.fillRect(0, 0, r.width * k, r.height * k);
  return c.toDataURL('image/jpeg', q).split(',')[1];
}
async function capacita() {
  const c = document.createElement('canvas').getContext('webgl2'), d = c && c.getExtension('WEBGL_debug_renderer_info'), out = { grafica: c ? c.getParameter(d ? d.UNMASKED_RENDERER_WEBGL : c.RENDERER) : null, codec: {} };
  for (const h of ['prefer-hardware', 'no-preference']) { try { out.codec[h] = (await VideoEncoder.isConfigSupported({ ...CODEC, width: 1080, height: 1920, hardwareAcceleration: h })).supported; } catch (e) { out.codec[h] = false; } } return out;
}
window.__mac = { pezzo, foto, capacita };
})();
