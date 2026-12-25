// Injected at documentEnd in every frame=main. window.__cai API.
(() => {
  if (window.__cai) return;
  const SENS = /(acquist|compra|paga|pagamento|checkout|ordina|buy|pay|purchase|order|accedi|login|log in|sign in|registr|sign up|invia|send|pubblica|post|publish|elimina|cancella|delete|remove|iscriviti|subscribe|conferma|confirm|carrello|cart)/i;
  let els = [];
  const vis = e => { const r = e.getBoundingClientRect(), s = getComputedStyle(e);
    return r.width > 2 && r.height > 2 && s.visibility !== 'hidden' && s.display !== 'none' && r.bottom > 0 && r.top < innerHeight * 3; };
  const label = e => (e.getAttribute('aria-label') || e.innerText || e.value || e.placeholder || e.title || e.alt || e.name || '').replace(/\s+/g,' ').trim().slice(0,80);
  function risk(e) {
    const t = (e.type||'').toLowerCase(), ac = (e.autocomplete||'').toLowerCase();
    if (t === 'password' || /cc-|card|cvc|iban/.test(ac + ' ' + (e.name||''))) return 'segreto';
    if (t === 'file') return 'upload';
    const inForm = !!e.closest('form');
    if (t === 'submit' && (e.form || inForm)) return 'invio';
    if (SENS.test(label(e))) return 'sensibile';
    return '';
  }
  function snapshot() {
    els = [...document.querySelectorAll('a[href],button,input:not([type=hidden]),textarea,select,[role=button],[role=link],[contenteditable=true]')].filter(vis).slice(0,60);
    const lines = els.map((e,i) => { const r = risk(e);
      return `[${i}] ${e.tagName.toLowerCase()}${e.type?':'+e.type:''} "${label(e)}"${r?' !'+r:''}`; });
    const text = (document.querySelector('main,article')||document.body).innerText.replace(/\n{2,}/g,'\n').slice(0,1500);
    return JSON.stringify({url: location.href, title: document.title, elements: lines, text});
  }
  function point(i) { const e = els[i]; if (!e) return null; e.scrollIntoView({block:'center'});
    const r = e.getBoundingClientRect(); return {x:(r.left+r.width/2)/innerWidth, y:(r.top+r.height/2)/innerHeight, risk: risk(e)}; }
  function click(i, confirmed) { const e = els[i]; if (!e) return 'nessun elemento';
    const r = risk(e); if (r && !confirmed) return 'CONFERMA:' + r;
    if (r === 'segreto' || r === 'upload') return 'VIETATO';
    e.click(); return 'ok'; }
  function type(i, text, confirmed) { const e = els[i]; if (!e) return 'nessun elemento';
    const r = risk(e); if (r === 'segreto') return 'VIETATO'; e.focus();
    const set = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(e), 'value')?.set; set ? set.call(e, text) : (e.value = text);
    e.dispatchEvent(new Event('input',{bubbles:true})); e.dispatchEvent(new Event('change',{bubbles:true})); return 'ok'; }
  // block programmatic + user-less submits while agent acts: Swift sets __cai.acting
  document.addEventListener('submit', ev => { if (window.__cai.acting && !window.__cai.allowSubmit) { ev.preventDefault(); ev.stopImmediatePropagation();
    window.webkit?.messageHandlers?.cai?.postMessage({kind:'submitBlocked', action: ev.target.action}); } }, true);
  window.__cai = { snapshot, point, click, type, acting:false, allowSubmit:false };
})();
