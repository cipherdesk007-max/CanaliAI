// La pagina del lettore (LettoreYouTube.pagina) in un browser vero, con un video vero fatto da noi e un "YouTube" finto con la stessa API.
// Non e' una prova su YouTube vero ne' su iOS: controlla la nostra pagina, chi la guida, la freccia e le misure dei fotogrammi.
// uso: node lettore.js <programma prova> <cartella di lavoro>
const { chromium } = require('playwright'), http = require('http'), fs = require('fs'), path = require('path'), { execFileSync: fai } = require('child_process')
const [prova, dir] = process.argv.slice(2), durate = [2, 1.5, 3, 1, 2.5, 2]
let male = 0, n = 0
const dico = (ok, cosa, extra) => { n++; if (!ok) male++; console.log(ok ? 'ok ' : 'NO ', cosa, ok ? '' : JSON.stringify(extra)) }
const attimo = ms => new Promise(r => setTimeout(r, ms))

// il filmato: sei scene di colori diversi, ognuna con un quadrato che si muove
const colori = ['0x1d6b2f', '0xd8c48a', '0x203a7a', '0xb03030', '0x101014', '0x7a4fa0'], film = path.join(dir, 'film.webm')
const ingressi = durate.flatMap((d, i) => ['-f', 'lavfi', '-i', `color=${colori[i]}:s=640x360:r=25:d=${d}`]), quadri = durate.flatMap((d) => ['-f', 'lavfi', '-i', `color=white:s=80x80:r=25:d=${d}`])
fai('ffmpeg', ['-y', '-loglevel', 'error', ...ingressi, ...quadri, '-filter_complex',
  durate.map((_, i) => `[${i}][${i + durate.length}]overlay=x='mod(t*220+${i * 60}\\,560)':y=${60 + i * 30}[v${i}]`).join(';') + ';' + durate.map((_, i) => `[v${i}]`).join('') + `concat=n=${durate.length}:v=1[v]`,
  '-map', '[v]', '-c:v', 'libvpx', '-deadline', 'realtime', '-cpu-used', '8', '-b:v', '1M', film])

const dentro = `<!doctype html><body style="margin:0;background:#000"><video src="/film.webm" muted playsinline style="width:100%;height:100vh"></video><script>
const v=document.querySelector('video'),q=new URLSearchParams(location.search),m=q.get('modo');let pub=m==='pubblicita',st=-1;
const di=x=>parent.postMessage(x,'*');if(m==='nero'||m==='segni')v.style.filter='brightness(0)';
if(m==='segni'){const e=(s,t)=>{const d=document.createElement('div');d.style='position:fixed;color:#fff;font:bold 14px sans-serif;'+s;d.textContent=t;document.body.append(d);return d};e('right:8px;bottom:'+((innerHeight-innerWidth*9/16)/2+4)+'px','YouTube');const t=e('left:8px;top:'+((innerHeight-innerWidth*9/16)/2+6)+'px','Il titolo del video di prova');setTimeout(()=>t.remove(),4000)}
let dal=0;
const va=()=>{ if(m==='dito'&&!navigator.userActivation.isActive){di({bloccato:1});return}
  if(pub){st=1;setTimeout(()=>{pub=false;v.play()},2500)}else v.play()};
onclick=()=>va();onmessage=e=>{const c=e.data;c.f==='play'?va():c.f==='pause'?v.pause():c.f==='seek'&&(v.currentTime=c.t)};
v.onplay=()=>st=1;v.onpause=()=>st=2;v.onended=()=>st=0;
m==='errore'?di({errore:150}):v.onloadedmetadata=()=>di({pronto:1});if(v.readyState>0)di({pronto:1});
setInterval(()=>di({st,t:v.currentTime,d:m==='tardi'&&(!v.currentTime||(dal=dal||Date.now())+1200>Date.now())?0:v.duration||0}),60)</script>`
const api = porta => `(()=>{const modo=new URLSearchParams(document.currentScript.src.split('?')[1]).get('modo');window.YT={Player:function(id,o){
  const f=document.createElement('iframe');f.id=id;f.allow='autoplay';f.src='http://localhost:${porta}/dentro?modo='+modo;document.getElementById(id).replaceWith(f);let s={st:-1,t:0,d:0},ult=-1;window.__chiesto=o;
  addEventListener('message',e=>{const m=e.data;if(m.pronto)o.events.onReady({});if(m.errore)o.events.onError({data:m.errore});if(m.bloccato)o.events.onAutoplayBlocked({});if('st'in m){s=m;if(m.st!==ult){ult=m.st;o.events.onStateChange({data:m.st})}}});
  const c=(f1,t)=>f.contentWindow.postMessage({f:f1,t},'*');
  this.getPlayerState=()=>s.st;this.getCurrentTime=()=>s.t;this.getDuration=()=>s.d;this.isMuted=()=>true;this.mute=()=>{};this.playVideo=()=>c('play');this.pauseVideo=()=>c('pause');this.seekTo=t=>c('seek',t)}};onYouTubeIframeAPIReady()})()`

;(async () => {
  const s = http.createServer((q, r) => {
    const u = new URL(q.url, 'http://x'), modo = u.searchParams.get('modo') || 'bene'
    if (u.pathname === '/film.webm') {
      const b = fs.readFileSync(film), g = /bytes=(\d+)-(\d*)/.exec(q.headers.range || ''), a = g ? +g[1] : 0, z = g && g[2] ? +g[2] : b.length - 1
      r.writeHead(g ? 206 : 200, { 'content-type': 'video/webm', 'accept-ranges': 'bytes', 'content-length': z - a + 1, ...(g ? { 'content-range': `bytes ${a}-${z}/${b.length}` } : {}) }); return r.end(b.subarray(a, z + 1))
    }
    if (u.pathname === '/dentro') { r.writeHead(200, { 'content-type': 'text/html' }); return r.end(dentro) }
    if (u.pathname === '/api') { r.writeHead(200, { 'content-type': 'text/javascript' }); return r.end(api(s.address().port)) }
    if (u.pathname === '/lettore') { r.writeHead(200, { 'content-type': 'text/html' }); return r.end(fai(prova, ['lettore', `http://127.0.0.1:${s.address().port}/api?modo=${modo}`, `http://127.0.0.1:${s.address().port}`])) }
    r.writeHead(404); r.end()
  })
  await new Promise(r => s.listen(0, '0.0.0.0', r))
  const b = await chromium.launch({ args: ['--mute-audio'] })
  const agente = fs.readFileSync(path.join(__dirname, '../../../CanaliAI/Resources/browser-agent.js'), 'utf8')
  const apri = async modo => {
    const p = await b.newPage({ viewport: { width: 390, height: 480 } })
    await p.addInitScript(() => { window.webkit = { messageHandlers: { cai: { postMessage() {} } } } })
    await p.goto(`http://127.0.0.1:${s.address().port}/lettore?modo=${modo}`)
    await p.evaluate(agente)
    return p
  }
  const leggi = p => p.evaluate(() => JSON.parse(window.__lettore.leggi()))
  // guarda come fa l'app: solo quando va e il tempo avanza
  const guarda = async (p, secondi) => {
    const foto = []; let ult = -1, attese = 0; const fine = Date.now() + secondi * 1000
    while (Date.now() < fine) {
      const x = await leggi(p)
      if (x.stato === 0 || x.errore) break
      if (x.stato !== 1 || Math.abs(x.t - ult) < 0.05) { attese++; await attimo(60); continue }
      ult = x.t
      foto.push([x.t, await p.screenshot({ clip: { x: 0, y: (432 - 390 * 9 / 16) / 2, width: 390, height: 219 }, type: 'jpeg', quality: 70 })])
      await attimo(60)
    }
    return { foto, attese, durata: (await leggi(p)).durata }
  }
  const misura = (nome, g) => {
    const f = path.join(dir, nome + '.bin'), parti = [], uno = 160 * 90 * 3
    const tutti = fai('ffmpeg', ['-loglevel', 'error', '-f', 'image2pipe', '-c:v', 'mjpeg', '-i', 'pipe:0', '-fps_mode', 'passthrough', '-vf', 'scale=160:90', '-f', 'rawvideo', '-pix_fmt', 'rgb24', 'pipe:1'], { input: Buffer.concat(g.foto.map(x => x[1])), maxBuffer: 1 << 28 })
    if (tutti.length !== uno * g.foto.length) throw new Error('fotogrammi persi')
    g.foto.forEach(([t], i) => { const k = Buffer.alloc(8); k.writeDoubleLE(t); parti.push(k, tutti.subarray(i * uno, (i + 1) * uno)) })
    fs.writeFileSync(f, Buffer.concat(parti)); return JSON.parse(fai(prova, ['misura', f, String(g.durata)]))
  }
  const tot = durate.reduce((a, c) => a + c, 0)

  let p = await apri('bene')
  await p.evaluate(() => window.__cai.setActing(true, 350, 456, false))
  await attimo(400)
  const c = await p.evaluate(() => ({ o: window.__chiesto.playerVars, id: window.__chiesto.videoId, l: document.getElementById('l').getBoundingClientRect().bottom, sopra: [...document.querySelectorAll('*')].filter(e => !['HTML', 'BODY', 'HEAD', 'SCRIPT'].includes(e.tagName) && e.id !== 'l').map(e => e.getBoundingClientRect()).filter(r => r.width && r.height && r.top < 432 && r.width < 390).length }))
  dico(c.id === 'b4WIIO9cBXI' && c.o.mute === 1 && c.o.playsinline === 1 && c.o.controls === 1 && c.o.origin.startsWith('http'), 'lettore chiesto muto, nella pagina, coi suoi comandi', c)
  dico(c.l <= 432 && c.sopra === 0, 'niente sopra al lettore: freccia e avviso nella striscia sotto', c)
  let g = await guarda(p, 25), v = misura('bene', g)
  console.log('   ', g.foto.length, 'immagini; inquadrature viste:', v.pezzi.map(x => x.secondi.toFixed(1)).join(' '), '| vere:', durate.join(' '))
  dico(v.esito === 'bene' && Math.abs(v.pezzi.length - durate.length) <= 1 && Math.abs(v.visti - tot) < 2, 'il video parte da solo (muto) e le scene si contano', { v, tot })
  dico(v.pezzi.length === durate.length && v.pezzi.every((x, i) => Math.abs(x.secondi - durate[i]) < 0.7), 'durate delle inquadrature entro 0,7 s', v.pezzi)
  await p.close()

  p = await apri('pubblicita'); g = await guarda(p, 6)
  dico(g.attese > 8 && g.foto.length > 3 && g.foto[0][0] < 1, 'durante la pubblicita\' aspetta e non guarda, poi parte dall\'inizio', [g.attese, g.foto.length, g.foto[0]?.[0]]); await p.close()

  p = await apri('dito'); await attimo(700)
  let x = await leggi(p); dico(x.fermo && x.stato !== 1, 'non parte da solo: si sa e si puo\' chiedere un tocco', x)
  await p.evaluate(() => { document.getElementById('l').click(); window.__lettore.vai() }); await attimo(400)
  x = await leggi(p); dico(x.stato !== 1, 'un tocco fatto dal JavaScript non conta (era il motivo di prima)', x)
  await p.mouse.click(195, 200); await attimo(500)
  x = await leggi(p); dico(x.stato === 1 && !x.fermo, 'col dito dell\'utente parte', x)
  await p.evaluate(() => window.__lettore.pausa()); await attimo(300); const a = await leggi(p); await attimo(300); const a2 = await leggi(p)
  dico(a.stato === 2 && a.t === a2.t, 'la pausa ferma davvero', [a, a2])
  await p.evaluate(() => window.__lettore.a(6)); await p.mouse.click(195, 200); await attimo(400); x = await leggi(p); dico(x.t > 5.9, 'va al punto chiesto', x); await p.close()

  p = await apri('errore'); await attimo(500); x = await leggi(p); dico(x.errore === 150, 'il proprietario non lo permette: si sa', x); await p.close()

  p = await apri('nero'); g = await guarda(p, 7); v = misura('nero', g)
  dico(v.esito === 'nero' && v.pezzi.length === 0, 'riquadro nero riconosciuto, nessuna scena inventata', v)

  p = await apri('segni'); g = await guarda(p, 16); v = misura('segni', g)
  dico(v.esito === 'nero' && v.pezzi.length === 0, 'riquadro nero col marchio fisso e il titolo che sparisce: riconosciuto', v); await p.close()

  p = await apri('tardi'); let primo = await leggi(p); while (primo.stato !== 1) { await attimo(40); primo = await leggi(p) }
  await attimo(1600); x = await leggi(p); dico(primo.durata === 0 && Math.abs(x.durata - tot) < 1, 'la durata arriva dopo la partenza: rileggendola si sa', [primo, x]); await p.close()
  await b.close(); s.close()
  console.log(male ? `${male} NON riuscite su ${n}` : `LETTORE IN CHROMIUM: ${n} prove riuscite (video nostro, YouTube finto)`)
  process.exit(male ? 1 : 0)
})()
