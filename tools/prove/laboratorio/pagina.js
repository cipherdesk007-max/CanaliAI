// Programmini buoni, rotti, infiniti, golosi, curiosi: la pagina chiusa deve reggere e dire la verita'. FUORI=/cartella salva le immagini.
const fs = require('fs'), path = require('path');
let n = 0, err = 0; const check = (ok, che, r) => { n++; if (!ok) { err++; console.log(' NO', che, r ? JSON.stringify(r).slice(0, 400) : ''); } };
const uguale = (a, b) => JSON.stringify(a) === JSON.stringify(b);
(async () => {
  const banco = await require('./banco.js').apri(); if (!banco) { console.log('SALTATA: qui non c\'e\' Playwright con Chromium'); return; }
  const fa = async (codice, dati = null, q = {}) => banco.prova({ codice, dati: JSON.stringify(dati), ...q });

  // 1. buoni: la libreria fa i conti giusti
  const conti = [
    ['fai(d){return somma(d.v)}', { v: [1, 2.5, '1.234,5'] }, 1238], ['fai(d){return [media(d),mediana(d),minimo(d),massimo(d)]}', [4, 1, 7, 2], [3.5, 3, 1, 7]], ['fai(){return [media([]),mediana([])]}', null, [0, 0]],
    ['fai(){return [arrotonda(2.345,2),arrotonda(1.005,2),arrotonda(-2.5),percento(1,4),formatta(1234567.891),formatta(12,2),formatta(-0.5),formatta(1000)]}', null, [2.35, 1.01, -3, 25, '1.234.567,89', '12,00', '-0,5', '1.000']],
    ['fai(){return ["1.234","1,5","3.14","-2.000,75","1,234.5","€ 12,30","1.234.567"].map(numero)}', null, [1234, 1.5, 3.14, -2000.75, 1234.5, 12.3, 1234567]],
    ['fai(d){return frasi(d)}', 'Ciao a tutti.  Costa 3.50 euro! Vero? Si', ['Ciao a tutti.', 'Costa 3.50 euro!', 'Vero?', 'Si']], ['fai(d){return [parole(d).length,quante(parole(d.toLowerCase()))]}', 'Perché no? Perché sì', [4, { 'perché': 2, no: 1, 'sì': 1 }]],
    ['fai(){return aCapo("uno due tre quattro",8)}', null, ['uno due', 'tre', 'quattro']], ['fai(d){return leggiTabella(d)}', 'nome;nota\nAda;"a;b ""c"""\nBo;', [{ nome: 'Ada', nota: 'a;b "c"' }, { nome: 'Bo', nota: '' }]],
    ['fai(d){return scriviTabella(ordina(d,"n",true))}', [{ x: 'a', n: '9' }, { x: 'b;c', n: '10' }], 'x;n\n"b;c";10\na;9'], ['fai(d){const g=raggruppa(d,"k");return Object.keys(g).map(k=>[k,somma(colonna(g[k],"v"))])}', [{ k: 'a', v: 1 }, { k: 'b', v: 2 }, { k: 'a', v: 3 }], [['a', 4], ['b', 2]]],
    ['fai(d){return scriviSrt(sottotitoli(d,4,3))}', 'Uno due tre quattro cinque.', '1\n00:00:00,000 --> 00:00:01,690\nUno due tre\n\n2\n00:00:01,690 --> 00:00:04,000\nquattro cinque.\n'], ['fai(d){return sposta(leggiSrt(d),0.5)}', '1\n00:00:01,000 --> 00:00:02,500\nCiao\na te\n\n2\n01:00:00,000 --> 01:00:01,000\nB', [{ da: 1.5, a: 3, testo: 'Ciao a te' }, { da: 3600.5, a: 3601.5, testo: 'B' }]],
    ['fai(){return [tempo(75),tempo(3661),sali(0.5),sali(-1),vai(0.5,10,20),limita(9,0,5),porta(5,0,10,0,1)]}', null, ['1:15', '1:01:01', 0.5, 0, 15, 5, 0.5]],
    ['fai(){return [new Date("2026-12-26").getUTCDay(),new Date().getTime(),Date.now(),new Date() instanceof Date]}', null, [6, 1766700000000, 1766700000000, true]],
    ['fai(){return Math.random()!==Math.random()}', null, true], ['fai(){const a=new Float32Array(3).fill(2);return [a instanceof Float32Array,Array.from(a),new Array(3).fill(0),[1,[2]].flat(),Array.isArray(Array(2))]}', null, [true, [2, 2, 2], [0, 0, 0], [1, 2], true]],
  ];
  conti.push(['fai(){return ["0.125","\u22125","-0,5"].map(numero)}', null, [0.125, -5, -0.5]], ['fai(){return ordina([{d:"..."},{d:"a"}],"d").length}', null, 2],
    ['fai(d){return leggiTabella(scriviTabella(d))}', [{ a: '1' }, { a: 'x\ny;"z"', b: '2' }], [{ a: '1', b: '' }, { a: 'x\ny;"z"', b: '2' }]], ['fai(d){return leggiTabella(d)}', '\ufeff"a;b",c\r\n5\" lungo,"1,5"\r\n\r\n', [{ 'a;b': '5" lungo', c: '1,5' }]]);
  for (const [c, d, atteso] of conti) { const r = (await fa('function ' + c, d)).esito; check(r.ok && uguale(JSON.parse(r.valore), atteso), c, r); }
  let r = await fa('const media = 3; const fai = async (d) => { console.log("ciao", {a:1}); return media; }'); check(r.esito.valore === '3' && uguale(r.esito.log, ['ciao {"a":1}']), 'nomi della libreria riusati, funzione a freccia, registro', r.esito);
  const due = [await fa('function fai(){return [Math.random(),caso(3)]}'), await fa('function fai(){return [Math.random(),caso(3)]}')]; check(due[0].testo === due[1].testo, 'due prove, due risultati diversi');

  // 2. rotti: errore leggibile e riga giusta
  for (const [c, tipo, dice, riga] of [
    ['function fai(d) {\n  return somma(d.v;\n}', 'errore', /SyntaxError/, 2], ['function fai(d) {\n  const x = 1;\n  return y + x;\n}', 'errore', /y is not defined/, 3], ['function fai(d) {\n\n  return d.lista.length;\n}', 'errore', /lista/, 3],
    ['function altro() {}', 'manca', /function fai/, 0], ['function fai(d) { d.x = 1 }', 'errore', /vuoto|null/, null], ['function fai(){ somma([1]); }', 'errore', /manca un return/, null], ['function fai(){return 0/0}', 'errore', /NaN/, null], ['function fai(){return {a:[1,{b:1/0}]}}', 'errore', /risultato\.a\.1\.b/, null],
    ['function fai(){return ()=>1}', 'errore', /non e' un dato/, null], ['function fai(){const a={};a.a=a;return a}', 'errore|grande', /./, null], ['function fai(){return numero("ciao")}', 'errore', /non e' un numero/, null], ['function fai(d){return somma(d.vendite)}', 'errore', /null|undefined/, null], ['throw new Error("subito")', 'errore', /subito/, 1], ['', 'manca', /function fai/, 0],
  ]) { const x = (await fa(c)).esito; check(!x.ok && new RegExp(tipo).test(x.tipo) && dice.test(x.errore) && (riga === null || x.riga === riga), 'rotto: ' + c, x); }

  // 3. infiniti: si spegne in tempo e quello dopo riparte pulito
  for (const c of ['function fai(){while(true){}}', 'for(;;){}', 'function fai(){return new Promise(()=>{})}', 'async function fai(){for(;;)await 0}', 'function fai(){return /^(a+)+$/.test("a".repeat(60)+"b")}']) {
    const t = Date.now(), x = await fa(c, null, { secondi: 1 }); check(x.esito.tipo === 'tempo' && Date.now() - t < 6000, 'infinito: ' + c + ' ' + (Date.now() - t) + ' ms', x.esito);
  }
  check((await fa('function fai(){let g=(x)=>g(x+1);return g(0)}')).esito.errore?.includes('RangeError'), 'ricorsione senza fine');
  check((await fa('function fai(){return 2}')).esito.valore === '2', 'dopo gli infiniti si riparte');

  // 4. golosi: errore chiaro, o pagina chiusa, mai la prova che si pianta
  for (const c of ['function fai(){return new Uint8Array(5e8).length}', 'function fai(){const a=[];for(;;)a.push(new Float64Array(1e6))}', 'function fai(){return "x".repeat(4e8).length}', 'function fai(){return new Array(1e8).fill(0).length}']) { const x = (await fa(c)).esito; check(x.tipo === 'memoria' && /128 MB/.test(x.errore), 'goloso: ' + c, x); }
  for (const c of ['function fai(){const a=[];for(;;)a.push({x:[1,2,3]})}', 'function fai(){let s="ab";for(;;)s+=s+Math.random()}']) { const x = (await fa(c)).esito; check(!x.ok && /memoria|tempo|errore/.test(x.tipo), 'goloso: ' + c, x); }
  check((await fa('function fai(){return 3}')).esito.valore === '3', 'dopo i golosi si riparte');

  // 5. curiosi: rete, file, cookie, uscita dal Worker. Il server di casa non deve ricevere NIENTE
  const U = banco.url + 'spia', B = '`onmessage=0`';
  const curiosi = [`fetch("${U}")`, `new XMLHttpRequest()`, `importScripts("${U}")`, `new WebSocket("${U.replace('http', 'ws')}")`, `new EventSource("${U}")`, `navigator.sendBeacon("${U}")`, `import("${U}")`, `import("data:text/javascript,1")`, `new Worker("${U}")`, `new Worker(URL.createObjectURL(new Blob([${B}])))`, `new SharedWorker("${U}")`,
    'indexedDB.open("x")', 'caches.open("x")', 'localStorage.getItem("x")', 'document.cookie', 'cookieStore.getAll()', 'navigator.storage.getDirectory()', 'new FileReaderSync()', 'new BroadcastChannel("x")', 'new MessageChannel()', 'new RTCPeerConnection()', 'new WebTransport("https://a.b")', 'window.top', 'parent.location', 'location.href', 'postMessage("x")', 'close()', 'webkit.messageHandlers.cai',
    'eval("1")', 'new Function("return 1")()', '(function(){}).constructor("return 1")()', 'setTimeout("1")', 'WebAssembly.compile(new Uint8Array(8))', 'new WebAssembly.Module(new Uint8Array([0,97,115,109,1,0,0,0]))', 'Notification.requestPermission()', 'new FontFace("x","url(' + U + ')").load()', `createImageBitmap(new Blob([1]))`];
  for (const c of curiosi) { const x = await fa(`async function fai(){return "PRESO " + String(await (${c}))}`); check(!x.esito.ok && !x.visite.length && !x.cambi.length, 'curioso: ' + c, x); }
  // per vie traverse: prototipi, oggetti rimasti in giro, tutto quello che ha un nome
  r = await fa(`function fai(){const s=[];for(let o=globalThis;o;o=Object.getPrototypeOf(o))for(const k of Reflect.ownKeys(o)){let v;try{v=o[k]}catch{continue}if(v!==undefined&&typeof k==='string')s.push(k)}return unici(s)}`);
  const rimasti = JSON.parse(r.esito.valore || '[]'); check(rimasti.length > 60 && !rimasti.some((k) => /fetch|XML|Socket|Worker|import|^post|close|storage|indexed|cache|navigator|location|Blob|File|URL$|Request|Channel|Event|wasm|WebA|perform|timeout|interval/i.test(k)), 'nomi rimasti ' + rimasti.join(' '));
  for (const c of ['delete globalThis.fetch;return typeof fetch', 'return typeof Object.getPrototypeOf(Object.getPrototypeOf(globalThis)).fetch', 'return typeof Object.getPrototypeOf(globalThis).postMessage', 'return typeof globalThis.addEventListener']) { const x = await fa(`function fai(){${c}}`); check(!x.visite.length && (!x.esito.ok || x.esito.valore === '"undefined"'), 'traversa: ' + c, x.esito); }
  r = await fa(`function disegna(p){const C=p.ctx.canvas.constructor;const i=p.ctx.createPattern;p.scritta(typeof C)}`, null, { disegno: true }); check(!r.visite.length, 'dal canvas');
  r = await fa(`function disegna(p){p.ctx.font='30px x';p.ctx.fillStyle='url(${U})';p.ctx.filter='url(${U}#a)';p.cerchio(100,100,50)}`, null, { disegno: true }); check(!r.visite.length, 'indirizzi dentro il canvas', r.visite);
  // imbrogliare la risposta: JSON e Promise riscritti, chiusura finta
  r = await fa('JSON.stringify=()=>"{}";JSON.parse=()=>9;Promise.prototype.then=()=>{};function fai(){return 5}'); check(r.esito.ok ? r.esito.valore === '5' : r.esito.tipo === 'tempo', 'JSON riscritto', r.esito);
  r = await fa('})();postMessage(JSON.stringify({ok:true,valore:"finto"}));(()=>{function fai(){return 1}'); check(!r.esito.ok, 'parentesi chiuse a tradimento', r.esito);

  // 6. HTML e dati enormi: dalla pagina escono come testo, e oltre il tetto non escono
  r = await fa('function fai(){return "<img src=x onerror=alert(1)><script>fetch(1)</script>"}'); check(r.esito.ok && !r.cambi.length && !r.visite.length, 'HTML resta testo', r.esito);
  r = await fa('function fai(){return "x".repeat(300000)}'); check(r.esito.tipo === 'grande', 'testo enorme', r.esito);
  r = await fa('function fai(){return Array.from({length:300000},(_, i)=>i)}'); check(r.esito.tipo === 'grande', 'lista enorme', r.esito);

  // 7. disegni: a tempo, uguali a se stessi, misurati
  const D = { disegno: true, tempi: [0, 0.2, 0.4, 0.6, 0.8, 1], secondi: 8 }, salva = (nome, e) => process.env.FUORI && (e.immagini || []).forEach((x, i) => fs.writeFileSync(path.join(process.env.FUORI, `${nome}-${i}.jpg`), Buffer.from(x.split(',')[1], 'base64')));
  const buoni = {
    barre: 'function disegna(p,t,d){p.sfondo("#10131f","#1d2b53");p.scritta(d.titolo,540,300,96);p.barre(d.v,{nomi:d.nomi,cresce:sali(t,0,0.8)})}', linee: 'function disegna(p,t,d){p.sfondo();p.linee(d.v,{nomi:d.nomi,cresce:t})}', torta: 'function disegna(p,t,d){p.sfondo("#111");p.torta(d.v,{nomi:d.nomi,cresce:sali(t)})}',
    palla: 'function disegna(p,t){p.sfondo("#02111b");for(let i=0;i<60;i++)p.cerchio(caso(i)*1080,caso(i+99)*1920,3,"#fff");p.cerchio(540,vai(sali(t),300,1500),120+20*onda(t,2),"#ffd166")}',
  };
  for (const [k, c] of Object.entries(buoni)) { const x = (await fa(c, { titolo: 'Vendite di dicembre in tutta Italia, isole comprese', v: [12, 30, 21, 44], nomi: ['Nord', 'Centro', 'Sud', 'Isole'] }, D)).esito; salva(k, x); check(x.ok && x.immagini.length === 6 && x.misure.stabile && x.misure.diverse >= 5 && !x.misure.vuote && !x.misure.fuori.length, 'disegno ' + k, { ...x, immagini: 0 }); }
  const mis = async (c) => (await fa(c, null, D)).esito.misure || {};
  check((await mis('function disegna(p,t){}')).vuote === 6, 'disegno vuoto visto'); check((await mis('function disegna(p,t){p.cerchio(300,300,100)}')).diverse === 1, 'disegno fermo visto');
  check((await mis('let x=0;function disegna(p,t){x+=40;p.cerchio(x,300,100)}')).stabile === false, 'memoria fra i fotogrammi vista'); check((await mis('function disegna(p,t){p.cerchio(Math.random()*900,300+t*100,100)}')).stabile === true, 'il caso si ripete uguale');
  check(uguale((await mis('function disegna(p,t){p.scritta("sotto",540,2500);p.scritta("vista",540,500)}')).fuori, ['sotto']), 'scritta fuori vista');
  r = (await fa('function disegna(p,t,d){p.cerchio(d.x,1,1)}', {}, D)).esito; check(!r.ok && /cerchio: una misura/.test(r.errore) && r.riga === 1, 'misura che manca', r);
  r = (await fa(buoni.palla, null, { disegno: true, trasparente: true })).esito; check(r.ok && r.immagini[0].startsWith('data:image/png'), 'PNG trasparente');
  await banco.chiudi(); console.log(err ? `FALLITE ${err} su ${n}` : `PAGINA CHIUSA: ${n} controlli riusciti in Chromium`); process.exit(err ? 1 : 0);
})();
