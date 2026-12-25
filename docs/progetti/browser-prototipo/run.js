const { chromium } = require('/opt/node-tools/node_modules/playwright');
(async () => { const b = await chromium.launch(); const p = await b.newPage({viewport:{width:430,height:932}});
 await p.goto('file://' + process.argv[2] + '/test.html'); await p.addScriptTag({path: process.argv[2] + '/agent.js'});
 console.log(JSON.parse(await p.evaluate('__cai.snapshot()')).elements.join('\n'));
 console.log('click buy ->', await p.evaluate('__cai.click(4)'), '| point', JSON.stringify(await p.evaluate('__cai.point(4)')));
 console.log('type pw ->', await p.evaluate('__cai.type(2,"x")'), '| type q ->', await p.evaluate('__cai.type(1,"gatti")'));
 console.log('click more ->', await p.evaluate('__cai.click(5)'), await p.title());
 await p.evaluate('__cai.acting=true'); await p.evaluate("document.getElementById('f').requestSubmit()"); console.log('url after blocked submit', p.url().endsWith('test.html'));
 await b.close(); })();
