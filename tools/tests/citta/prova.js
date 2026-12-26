// Pagina di prova dei luoghi: ?l=<JSON di s.luogo>&w=orizz. Stesso stage del video, senza testi.
import { THREE, createStage } from '../../../CanaliAI/Resources/Scene/lib/stage.js';
import { creaLuogo, montaRegia, pulisciLuogo } from '../../../CanaliAI/Resources/Scene/lib/citta-luogo.js';
const q = new URLSearchParams(location.search), l = pulisciLuogo(window.__luogo || JSON.parse(q.get('l') || '{"tipo":"terrazze"}')), durata = Number(q.get('d')) || 6;
const stage = createStage({ exposure: 0.86, samples: Number(q.get('n')) || 4, shutter: 0.5, finish: { grain: 0.018, vignette: 0.2, aberration: 0.0006, sat: 1.06, contrast: 1.05 } });
const t0 = performance.now(), W = creaLuogo(l, { renderer: stage.renderer, seme: Number(l.seme) || 7 }); stage.scene.add(W.gruppo); stage.scene.environment = W.cielo.env; stage.scene.environmentIntensity = W.cielo.envK;
const mano = montaRegia(l, W, { orizz: innerWidth > innerHeight, durata }), cam = stage.camera;
const update = (t) => { const m = mano(t, t); cam.position.copy(m.pos); cam.near = m.near; cam.far = m.far; cam.fov = m.fov; cam.lookAt(m.mira); cam.updateProjectionMatrix(); if (innerHeight > innerWidth) cam.setViewOffset(innerWidth, innerHeight, 0, 0.05 * innerHeight, innerWidth, innerHeight); stage.accum.dof.aperture = m.lente; stage.accum.dof.focus = m.d; };
window.__W = W; window.__cam = cam; window.__stage = stage; window.__posa = null;
window.seek = (t) => { stage.renderFrame(t, (x) => { update(x); if (window.__posa) window.__posa(cam); }, [0, durata]); stage.flush(); };
window.__info = () => { let tri = 0, istz = 0, tex = stage.renderer.info.memory.textures; W.gruppo.traverse((o) => { if (!o.isMesh) return; const g = o.geometry, n = (g.index ? g.index.count : g.attributes.position.count) / 3; tri += n * (o.isInstancedMesh ? o.count : 1); if (o.isInstancedMesh) istz += o.count; }); return { triangoli: Math.round(tri), istanze: istz, texture: tex, chiamate: stage.renderer.info.render.calls, prep: Math.round(window.__prep) }; };
window.__prep = performance.now() - t0; window.__ready = true;
window.__pesi = () => { const m = {}; W.gruppo.traverse((o) => { if (!o.isMesh) return; const g = o.geometry, n = (g.index ? g.index.count : g.attributes.position.count) / 3, k = Math.round(n); m[k] = (m[k] || 0) + (o.isInstancedMesh ? o.count : 1); }); return Object.entries(m).map(([k, c]) => [Number(k), c, Math.round(k * c / 1000)]).sort((a, b) => b[2] - a[2]).slice(0, 14).map((x) => x.join('x')).join('  '); };
