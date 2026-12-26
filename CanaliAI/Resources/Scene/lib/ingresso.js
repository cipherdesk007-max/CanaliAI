// Ingresso unico della pagina: con window.__scena parte la strada nuova (scena.json), altrimenti quella di sempre (window.__spec). Una sola delle due viene eseguita.
if (typeof window !== 'undefined' && window.__scena) import('./scena.js').then((m) => m.parti()).catch((e) => { (window.__errors ||= []).push(String(e && e.stack || e)); window.__video ||= { esito: () => JSON.stringify({ ok: false, versione: 1, impronta: '', errori: [{ livello: 'blocca', codice: 'errore_pagina', dove: '', messaggio: String(e) }] }) }; window.__ready = true; });
else import('./main.js');
