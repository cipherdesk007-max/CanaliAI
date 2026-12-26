// node scatta.js cartella nome '<json luogo>' [tempi] [WxH] [campioni] : fotogrammi veri e tempi, un processo di Chrome solo suo.
const fs = require('fs'), { execSync } = require('child_process'), path = require('path'), { chromium } = require(process.env.PLAYWRIGHT || '/opt/node-tools/node_modules/playwright');
(async () => {
  const [, , out, nome, js, tempi = '0,2,4,5.9', dim = '540x960', n = '4', durata = '6'] = process.argv, [w, h] = dim.split('x').map(Number), S = path.resolve(__dirname, '../../../CanaliAI/Resources/Scene'), b = path.join(process.env.PACCHETTO || path.resolve(out, '..'), 'prova.bundle.js');
  if (!process.env.FERMO || !fs.existsSync(b)) execSync(`npx -y esbuild@0.24 ${path.join(__dirname, 'prova.js')} --bundle --format=iife --minify --log-level=error --target=safari16 --alias:three=${S}/vendor/three/build/three.module.min.js --alias:three/addons=${S}/vendor/three/examples/jsm --outfile=${b}`, { stdio: 'inherit' });
  const pag = path.join(path.dirname(b), 'prova.html'); fs.writeFileSync(pag, '<!doctype html><meta charset=utf-8><meta name=viewport content="width=device-width"><title>Prova luoghi</title><style>html,body{margin:0;height:100%;overflow:hidden;background:#111}canvas{display:block}</style><body><script src="prova.bundle.js"></script>');
  if (process.argv.includes('--solo')) return;
  const br = await chromium.launch({ executablePath: process.env.CHROME || '/opt/pw-browsers/chromium-1243/real/chrome-linux64/chrome', args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
  const p = await br.newPage({ viewport: { width: w, height: h } }); p.on('console', (m) => { if (['error', 'warning'].includes(m.type())) console.log(m.text().slice(0, 1800)); }); p.on('pageerror', (e) => console.log('ERR', e.stack.slice(0, 600)));
  await p.addInitScript((s) => { window.__luogo = s; }, JSON.parse(js)); await p.goto(`file://${pag}?n=${n}&d=${durata}`); const t1 = Date.now(); await p.waitForFunction('window.__ready===true', null, { timeout: 200000 }); console.log('caricata in', Date.now() - t1);
  if (process.env.POSA) await p.evaluate((s) => { window.__posa = new Function('cam', s); }, process.env.POSA);
  const f = []; for (const [i, t] of tempi.split(',').entries()) { const ms = await p.evaluate((t) => { const a = performance.now(); window.seek(t); return Math.round(performance.now() - a); }, Number(t)); const d = path.join(out, `${nome}-${i}.png`); await p.screenshot({ path: d, timeout: 120000 }); f.push(ms); }
  console.log(nome, 'ms', f.join(' '), JSON.stringify(await p.evaluate('window.__info()'))); if (process.env.PESI) console.log(await p.evaluate('window.__pesi()')); await br.close();
})().catch((e) => { console.error(String(e).slice(0, 800)); process.exit(1); });
