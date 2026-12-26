// Il browser dell'AI: script iniettato in ogni pagina (fine del documento, solo frame principale) in un
// "content world" isolato: gli script del sito non vedono e non possono chiamare window.__cai.
// Fa tre cose: elenca gli elementi veri della pagina, muove la freccia ed esegue UN'azione alla volta,
// e blocca gli invii non confermati. Le regole valgono qui e di nuovo in Swift (BrowserPilot, AgentBrowser).
(() => {
  if (window.__cai) return;

  const VERSION = 3;
  let acting = true;        // prudente: guardia attiva finche' Swift non risponde a "ready"
  let banner = false;
  let run = 0;              // cambia a ogni stop(): le azioni in corso si accorgono e si fermano
  let allowUntil = 0;       // un solo invio confermato, valido 4 secondi
  let codaFino = 0;         // dopo un'azione dell'AI: fin qui un invio e' roba sua anche se intanto guida l'utente
  const CODA = 15000;       // come CodaAI.invio in Swift
  let dirty = false;        // l'agente ha scritto in un campo che non e' una ricerca
  let nextId = 1;
  let ids = new WeakMap();
  const byId = new Map();

  const sleep = ms => new Promise(r => setTimeout(r, ms));
  const squash = s => String(s || '').replace(/\s+/g, ' ').trim();
  const fold = s => squash(s).toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
  const tell = m => { try { window.webkit.messageHandlers.cai.postMessage(m); } catch (_) {} };

  // ---------------------------------------------------------------- elementi

  const SELECTOR = 'a[href],button,input:not([type=hidden]),textarea,select,summary,[role=button],[role=link],' +
    '[role=textbox],[role=searchbox],[role=combobox],[role=checkbox],[role=menuitem],[role=tab],[role=option],[contenteditable=""],[contenteditable=true],[onclick]';

  function* walkRoots(root) {            // documento + shadow root aperte
    yield root;
    for (const e of root.querySelectorAll('*')) if (e.shadowRoot) yield* walkRoots(e.shadowRoot);
  }
  function queryAll(sel) {
    const out = [];
    for (const r of walkRoots(document)) out.push(...r.querySelectorAll(sel));
    return out;
  }
  function closest(e, sel) {
    while (e) {
      const c = e.closest && e.closest(sel);
      if (c) return c;
      const r = e.getRootNode();
      e = r && r.host;
    }
    return null;
  }
  function contains(a, b) {              // come contains(), ma passa anche dalle shadow root
    while (b) { if (a === b || a.contains(b)) return true; const r = b.getRootNode(); b = r && r.host; }
    return false;
  }
  function hitTest(x, y) {
    let e = document.elementFromPoint(x, y);
    while (e && e.shadowRoot) { const i = e.shadowRoot.elementFromPoint(x, y); if (!i || i === e) break; e = i; }
    return e;
  }
  function rectOf(e) {                   // i link su piu' righe: il primo pezzo, cosi' la freccia ci cade sopra
    const rs = [...e.getClientRects()].filter(r => r.width > 2 && r.height > 2);
    return rs[0] || e.getBoundingClientRect();
  }
  function shown(e) {
    const s = getComputedStyle(e);
    if (s.display === 'none' || s.visibility !== 'visible' || s.pointerEvents === 'none') return false;
    if (e.checkVisibility && !e.checkVisibility({ opacityProperty: true, visibilityProperty: true, checkOpacity: true, checkVisibilityCSS: true })) return false;
    const r = rectOf(e);
    return r.width > 2 && r.height > 2;
  }
  const inView = r => r.bottom > 0 && r.top < innerHeight && r.right > 0 && r.left < innerWidth;
  function uncovered(e) {
    const r = rectOf(e);
    const x = Math.min(innerWidth - 1, Math.max(0, r.left + r.width / 2));
    const y = Math.min(innerHeight - 1, Math.max(0, r.top + r.height / 2));
    const h = hitTest(x, y);
    return !!h && (contains(e, h) || contains(h, e) || (e.labels && [...e.labels].some(l => l.contains(h))));
  }

  const isField = e => e.matches('input:not([type=button]):not([type=submit]):not([type=reset]):not([type=image]):not([type=checkbox]):not([type=radio]),textarea,[contenteditable=""],[contenteditable=true],[role=textbox],[role=searchbox]');
  const isCheck = e => e.matches('input[type=checkbox],input[type=radio],[role=checkbox]');

  function labelText(e) {
    const by = e.getAttribute('aria-labelledby');
    const ref = by ? by.split(/\s+/).map(i => { const n = e.getRootNode().getElementById?.(i); return n ? n.textContent : ''; }).join(' ') : '';
    const labels = e.labels ? [...e.labels].map(l => l.innerText).join(' ') : '';
    return { ref, labels };
  }
  // icone senza testo: il nome si ricava da <title> dell'svg o da classi e id ("btn-search", "icon_trash")
  const ICONS = [['cerca', /search|magnif|lens|cerca/], ['menu', /hamburger|menu|navbar-?toggle/], ['chiudi', /close|dismiss|chiudi/], ['carrello', /cart|basket|bag|carrello/],
    ['elimina', /trash|delete|remove|bin|elimina/], ['condividi', /share|condividi/], ['mi piace', /like|heart|favou?rite/], ['invia', /send|submit|invia/], ['accedi', /login|signin|account|user|profil/],
    ['successivo', /next|forward|arrow-?right|chevron-?right|successiv/], ['precedente', /prev|back|arrow-?left|chevron-?left|precedent/], ['filtri', /filter|filtr/], ['altro', /more|dots|ellipsis|kebab/], ['scarica', /download|scarica/]];
  function iconName(e) {
    const t = e.querySelector && e.querySelector('svg title');
    if (t && squash(t.textContent)) return squash(t.textContent);
    if (squash(e.innerText)) return '';
    const parts = [e, ...e.querySelectorAll('svg,i,span,use,img')].slice(0, 6)
      .map(x => [x.getAttribute('class'), x.id, x.getAttribute('data-icon'), x.getAttribute('href'), x.getAttribute('data-testid')].join(' ')).join(' ')
      .replace(/([a-z])([A-Z])/g, '$1-$2').toLowerCase();
    const words = parts.split(/[^a-z-]+|-(?=btn|icon|button)|(?<=btn|icon|button)-/).filter(Boolean);
    const hit = ICONS.find(([, re]) => words.some(w => new RegExp('(?:^|-)(?:' + re.source + ')(?:$|-|s$)').test(w)));
    return hit ? 'icona ' + hit[0] : '';
  }
  function label(e) {
    const { ref, labels } = labelText(e);
    const own = isField(e) || isCheck(e) || e.tagName === 'SELECT' ? '' : (e.innerText || (e.tagName === 'INPUT' ? e.value : ''));
    const img = e.querySelector && e.querySelector('img[alt]');
    // il testo che si VEDE viene prima di aria-label: l'utente deve leggere quello che c'e' davvero
    const t = own || labels || ref || e.getAttribute('aria-label') || e.placeholder || e.title || (img && img.alt) || (isField(e) || isCheck(e) ? '' : iconName(e)) || e.getAttribute('name') || '';
    return squash(t).slice(0, 80);
  }
  /** Tutto quello che l'elemento "dice": un aria-label innocuo non nasconde un testo pericoloso (e viceversa). */
  function allWords(e) {
    const { ref, labels } = labelText(e);
    return [e.tagName === 'SELECT' ? '' : e.innerText, isField(e) ? '' : e.value, ref, labels, e.getAttribute('aria-label'), e.title, isField(e) || isCheck(e) || e.tagName === 'SELECT' ? '' : iconName(e).replace(/^icona /, '')]
      .map(fold).filter(Boolean);
  }

  // ---------------------------------------------------------------- rischio

  const SENSITIVE = new RegExp('(?:^|[^a-z0-9])(?:' + [
    'acquist\\w*', 'compra(?:re|lo|la|li|ora|mi)?', 'paga(?:re|menti|mento|lo)?', 'ordina(?:re|lo)?(?!\\s+(?:per|by|in))', 'buy', 'pay(?:ments?)?', 'purchase',
    'checkout', 'alla cassa', 'carrello', 'cart', 'basket', 'prenota\\w*', 'book (?:now|it)', 'dona(?:re|zione|zioni|ora)?', 'donate', 'abbonat\\w*', 'offerta vincolante',
    'accedi', 'accesso', 'entra', 'log ?-?in', 'sign ?-?in', 'log ?-?out', 'esci', 'disconnett\\w*', 'registra\\w*', 'iscriv\\w*', 'sign ?-?up', 'crea(?: un)? account',
    'subscribe', 'unsubscribe', 'disiscriv\\w*', 'join', 'invia\\w*', 'spedisc\\w*', 'manda', 'send', 'submit', 'pubblica(?:re|lo)?', 'publish', 'commenta', 'reply', 'rispondi',
    'condivid\\w*', 'share', 'like', 'mi piace', 'segui', 'follow', 'elimina\\w*', 'cancella\\w*', 'rimuovi\\w*', 'delete', 'remove', 'conferm\\w*', 'confirm\\w*',
    'carica (?:un|il|file|foto|video|immagin\\w*)', 'upload', 'approva', 'firma', 'autorizz\\w*', 'authori[sz]e', 'allow', 'installa', 'vota', 'salva', 'save', 'continua con (?:google|apple|facebook)', 'continue with',
    // ordini, soldi e conti: quello che non si annulla con un tocco
    "ordine(?! (?:alfabetico|crescente|decrescente|di |per ))", 'order(?! (?:by|status|history|tracking|details))', 'proced(?:i|ere)', 'proceed', 'conclud(?:i|ere)', 'finalizza\\w*', 'finali[sz]e', 'disdi\\w*', 'recedi',
    'svuota\\w*', 'empty (?:the |your |my )?(?:cart|trash|bin|all)', 'clear all', 'erase', 'wipe', 'disattiva\\w*', 'deactivate', 'disable', 'chiudi (?:il |questo |l\\W ?)?(?:mio )?(?:account|conto|profilo|canale)', 'close (?:my |your |the )?account', 'sospendi', 'revoca\\w*', 'revoke',
    'trasferi\\w*', 'transfer', 'bonific\\w*', 'prelev\\w*', 'withdraw\\w*', 'versa(?:re|mento)?', 'deposit\\w*', 'ricarica (?:il |la )?(?:conto|carta|credito|saldo)', 'investi(?:re)?', 'scommett\\w*', 'scommessa', 'place (?:a |your |my )?bet', 'riscatta\\w*', 'redeem',
    'abbonament\\w*', 'subscription', 'rinnov\\w*', 'renew', 'upgrade', 'prova gratuita', 'free trial', 'start (?:your |my )?trial', '(?:rent|hire) (?:now|it)', 'noleggia\\w*', 'annulla (?:l\\W ?|il |la )?(?:ordine|abbonamento|prenotazione|viaggio|volo)', 'cancel (?:my |your |the )?(?:order|booking|subscription|membership|plan)',
  ].join('|') + ')(?![a-z0-9])|^(?:post|posta|tweet|book|completa|complete|finish|termina|fine|reset|ripristina)$');
  // pagina con un totale da pagare: ogni bottone che non serve solo a muoversi puo' concludere l'ordine
  const MONEY = '(?:(?:€|eur|euro|\\$|usd|£|gbp|chf) ?\\d[\\d.,]*|\\d[\\d.,]* ?(?:€|eur|euro|\\$|usd|£|gbp|chf))';
  const TO_PAY = new RegExp('(?:^|[^a-z])(?:sub)?(?:total[ei]?|totale? (?:ordine|da pagare)|da pagare|importo|amount(?: due)?|saldo dovuto)(?![a-z]).{0,50}?' + MONEY);
  const HARMLESS = /^(?:x|×|menu|apri menu|chiudi(?: menu)?|close|indietro|back|torna.*|cerca|search|filtr\w*|filters?|ordina (?:per|in) .*|mostra.*|show.*|vedi.*|view.*|leggi.*|read.*|dettagli.*|details|espandi|expand|riduci|collapse|altro|more|aiuto|help|info.*|precedente|previous|home|lingua|language|annulla|cancel|rifiuta.*|reject.*|no,? grazie|no thanks|modifica|edit)$/;
  let payCache = [0, false];
  function payPage() {                   // si rilegge al massimo due volte al secondo: la domanda arriva per ogni elemento
    if (Date.now() - payCache[0] > 500) payCache = [Date.now(), TO_PAY.test(fold([...walkRoots(document)].map(r => r.body ? r.body.innerText : [...r.children].map(c => c.innerText || '').join(' ')).join(' ').slice(0, 60000)))];
    return payCache[1];
  }
  const CONSENT = /(?:^|[^a-z0-9])(?:accett\w*|accept\w*|acconsent\w*|consent\w*|i agree|agree|sono d'accordo|ho letto)(?![a-z0-9])/;
  const HREF_RISK = /(?:^|[\/?&=_.-])(?:logout|signout|delete|remove|unsubscribe|checkout|add-?to-?cart|cart|buy|pay|payment|pagamento|login|signin|signup|register|upload|vote|purchase)(?=$|[\/?&=.])/i;
  const SECRET_NAME = /(?:^|[^a-z])(?:pass(?:word|wd|code|phrase)?|pwd|psw|cvv|cvc|csc|cc|card ?(?:number|num|no|holder|expiry)?|credit ?card|numero (?:di |della )?carta|carta di credito|iban|otp|pin|codice di (?:sicurezza|verifica)|security code|scadenza carta|codice fiscale|ssn|token)(?![a-z])/;
  const SEARCHY = /(?:^|[^a-z])(?:q|query|search|cerca|ricerca|cerca in|find|trova|keywords?|s)(?![a-z])/;

  const nameWords = s => fold(String(s || '').replace(/([a-z])([A-Z])/g, '$1 $2').replace(/[_\-\[\].]+/g, ' '));

  function secret(e) {
    const t = (e.getAttribute('type') || '').toLowerCase();
    const ac = (e.getAttribute('autocomplete') || '').toLowerCase();
    if (t === 'password' || /(?:^|\s)cc-|one-time-code|password/.test(ac)) return true;
    // "mostra password" trasforma il campo in type=text: valgono anche nomi ed etichette
    if (!isField(e) && e.tagName !== 'SELECT') return false;
    const { ref, labels } = labelText(e);
    return [e.name, e.id, e.placeholder, e.getAttribute('aria-label'), ref, labels].some(s => SECRET_NAME.test(nameWords(s)));
  }
  function searchField(e) {
    if (secret(e)) return false;
    if ((e.type || '') === 'search' || e.getAttribute('role') === 'searchbox' || e.getAttribute('enterkeyhint') === 'search') return true;
    if (/^(?:email|tel|file|password)$/.test(e.type || '')) return false;
    return [e.name, e.id, e.placeholder, e.getAttribute('aria-label')].some(s => SEARCHY.test(nameWords(s)));
  }
  const fieldsOf = f => [...f.elements].filter(e => e.matches('input:not([type=hidden]),textarea,select') && (isField(e) || e.tagName === 'SELECT'));
  /** Ricerca = GET, pochi campi, almeno uno "cerca", niente email/telefono/segreti. Solo questa parte senza conferma. */
  function searchForm(f) {
    if ((f.getAttribute('method') || 'get').toLowerCase() !== 'get') return false;
    const text = fieldsOf(f).filter(isField);
    if (!text.length || text.length > 2 || f.querySelector('[type=file]')) return false;
    if (text.some(e => secret(e) || /^(?:email|tel)$/.test(e.type) || e.tagName === 'TEXTAREA')) return false;
    return text.some(searchField) || closest(f, '[role=search]') !== null;
  }

  function risk(e) {
    if ((e.getAttribute('type') || '').toLowerCase() === 'file') return 'file';
    if (secret(e)) return 'segreto';
    if (isField(e) || e.tagName === 'SELECT') return '';
    const words = allWords(e);
    let link = closest(e, 'a[href]');
    if (link && /^(?:#|javascript:|$)/i.test((link.getAttribute('href') || '').trim()) && words.some(w => w.split(' ').length <= 5 && !HARMLESS.test(w)) && payPage()) link = null;   // un bottone travestito da link
    const form = e.form || closest(e, 'form');
    if (isCheck(e)) return words.some(w => CONSENT.test(w)) ? 'consenso' : '';
    const submits = form && e.matches('button:not([type]),button[type=submit],input[type=submit],input[type=image],button[type=""]');
    if (submits && !searchForm(form)) return 'invio_modulo';
    const method = (e.getAttribute('data-method') || (link && link.getAttribute('data-method')) || 'get').toLowerCase();
    if (method !== 'get') return 'azione_sensibile';
    if (link) {
      // i titoli lunghi degli articoli parlano di "pagare" o "comprare" senza farlo: contano solo le etichette corte
      if (words.some(w => w.split(' ').length <= 5 && SENSITIVE.test(w))) return 'azione_sensibile';
      const h = link.getAttribute('href') || '';
      if (!h.startsWith('#') && HREF_RISK.test(h)) return 'azione_sensibile';
      if (words.some(w => w.split(' ').length <= 5 && CONSENT.test(w))) return 'consenso';
      return '';
    }
    if (words.some(w => SENSITIVE.test(w))) return 'azione_sensibile';
    if (words.some(w => CONSENT.test(w))) return 'consenso';
    if (!e.matches('summary,[role=tab]') && words.some(w => !HARMLESS.test(w)) && payPage()) return 'azione_sensibile';
    // moduli senza <form> o con bottoni "finti": se l'agente ha scritto qualcosa, il bottone potrebbe inviarlo
    if (dirty && !(form && searchForm(form))) return 'invio_modulo';
    return '';
  }
  function enterRisk(e) {
    const f = e.form || closest(e, 'form');
    if (f) return searchForm(f) ? '' : 'invio_modulo';
    return searchField(e) && e.tagName !== 'TEXTAREA' ? '' : 'invio_modulo';
  }
  /** Quello che partirebbe con l'invio, per la domanda all'utente. I campi segreti non si leggono mai. */
  function details(e) {
    const f = e.form || closest(e, 'form');
    const list = f ? fieldsOf(f) : (dirty ? queryAll('input,textarea').filter(isField) : []);
    return list.filter(x => secret(x) || squash(x.value)).slice(0, 8).map(x =>
      (label(x) || 'campo') + ': ' + (secret(x) ? '(riservato)' : squash(x.tagName === 'SELECT' ? x.selectedOptions[0]?.text : x.value).slice(0, 60))).join('\n');
  }

  // ---------------------------------------------------------------- foto della pagina per il modello

  function idFor(e) {
    let i = ids.get(e);
    if (!i) { i = nextId++; ids.set(e, i); byId.set(i, new WeakRef(e)); }
    return i;
  }
  const invalid = new WeakSet();         // campi che la pagina ha rifiutato (evento "invalid"), finche' non cambiano
  addEventListener('invalid', ev => { if (ev.target) invalid.add(ev.target); }, true);
  addEventListener('input', ev => { if (ev.target) invalid.delete(ev.target); }, true);
  const looks = new Map();               // id -> aspetto, per ritrovare un elemento ricreato dalla pagina (React, Wikipedia…)
  const look = e => kind(e).split(' ')[0] + '|' + label(e) + '|' + (e.getAttribute('name') || '') + '|' + (e.getAttribute('href') || '');
  function find(id) {
    const r = byId.get(id), e = r && r.deref();
    if (e && e.isConnected) return e;
    const twins = looks.has(id) ? queryAll(SELECTOR).filter(x => shown(x) && look(x) === looks.get(id)) : [];
    if (twins.length !== 1) return null;  // solo se non c'e' dubbio
    ids.set(twins[0], id); byId.set(id, new WeakRef(twins[0]));
    return twins[0];
  }

  function kind(e) {
    if (e.tagName === 'SELECT') return 'scelta';
    if (isCheck(e)) return 'casella' + (e.checked || e.getAttribute('aria-checked') === 'true' ? ' (attiva)' : '');
    if (isField(e)) return 'campo';
    return closest(e, 'a[href]') ? 'link' : 'bottone';
  }
  function shortHref(a) {
    try {
      const u = new URL(a.href, location.href);
      if (!/^https?:$/.test(u.protocol)) return '';
      const s = u.host === location.host ? u.pathname + u.search + u.hash : u.host + u.pathname;
      return s.length > 60 ? s.slice(0, 57) + '...' : s;
    } catch (_) { return ''; }
  }

  function scroller() {
    const d = document.scrollingElement || document.documentElement;
    if (d.scrollHeight > innerHeight + 4) return d;
    let e = hitTest(innerWidth / 2, innerHeight / 2);
    while (e && e !== document.documentElement) {
      if (e.scrollHeight > e.clientHeight + 4 && /auto|scroll/.test(getComputedStyle(e).overflowY)) return e;
      e = e.parentElement;
    }
    return d;
  }
  const moreBelow = s => s.scrollTop + s.clientHeight < s.scrollHeight - 4;

  const BLOCKS = 'h1,h2,h3,h4,h5,p,li,td,th,dt,dd,blockquote,pre,figcaption,caption,div,span,article,section';
  const SKIP = 'nav,header,footer,aside,form,button,select,script,style,noscript,[aria-hidden=true],[role=navigation]';
  const ownText = e => [...e.childNodes].some(n => n.nodeType === 3 && n.data.trim().length > 1);

  function viewText(max) {
    const out = [], taken = new Set();
    let size = 0;
    for (const e of queryAll(BLOCKS)) {
      if (size >= max) break;
      if (!ownText(e) && !/^(?:P|LI|H\d)$/.test(e.tagName)) continue;
      const r = e.getBoundingClientRect();
      if (!inView(r) || r.width < 3 || r.height < 3) continue;
      if (closest(e, SKIP) && !/^H\d$/.test(e.tagName)) continue;
      let p = e, dup = false;
      while ((p = p.parentElement)) if (taken.has(p)) { dup = true; break; }
      if (dup || !shown(e)) continue;
      const t = squash(e.innerText);
      if (t.length < 2) continue;
      taken.add(e);
      const line = (/^H\d$/.test(e.tagName) ? '# ' : '') + t.slice(0, 400);
      out.push(line); size += line.length + 1;
    }
    return out.join('\n').slice(0, max);
  }

  /** Etichette uguali o generiche ("Scopri", "Aggiungi"): il titolo del riquadro in cui stanno dice quale e' quale. */
  function context(e, l) {
    let p = e.parentElement;
    for (let i = 0; p && i < 6 && p !== document.body; i++, p = p.parentElement) {
      const h = p.querySelector('h1,h2,h3,h4,h5,h6,[role=heading],strong,th,td,figcaption');
      const t = h && !h.contains(e) ? squash(h.innerText) : '';
      if (t && t !== l) return t.slice(0, 50);
    }
    return '';
  }
  const GENERIC = /^(?:scopri(?: di piu)?|leggi(?: tutto| di piu)?|dettagli|vedi(?: tutto)?|apri|vai|aggiungi(?: al carrello)?|modifica|altro|continua|read more|more|view|details|open|add(?: to cart)?|buy)$/;

  /** Riquadri che si toccano ma non sono ne' link ne' bottoni (div con "cursor: pointer"): si cercano con una griglia di punti. */
  function tappables() {
    const out = new Set();
    for (let y = 12; y < innerHeight; y += 24) for (let x = 16; x < innerWidth; x += 36) {
      let e = hitTest(x, y);
      if (!e || e === host || getComputedStyle(e).cursor !== 'pointer') continue;
      while (e.parentElement && e.parentElement !== document.body && getComputedStyle(e.parentElement).cursor === 'pointer') e = e.parentElement;
      if (e === document.body || e === document.documentElement || out.has(e)) continue;
      if (closest(e, SELECTOR + ',label') || [...e.querySelectorAll(SELECTOR)].some(shown)) continue;
      out.add(e);
      if (out.size >= 20) return out;
    }
    return out;
  }

  /** "Dimostra che sei una persona": lo fa l'utente. Solo se la pagina e' TUTTA quel controllo, non per un riquadro in un modulo. */
  function humanCheck(text) {
    const t = fold(document.title + ' ' + (document.body ? document.body.innerText : '').slice(0, 1500));
    if (t.length > 900) return false;
    return /just a moment|un attimo\.\.\.|verif\w+ (?:that )?you are (?:a )?human|are you (?:a )?(?:human|robot)|non (?:sono|sei) un robot|sei (?:una persona|umano)|unusual traffic|traffico insolito|attention required|checking your browser|select all squares|bots use duckduckgo/.test(t)
      || (!text && !!document.querySelector('iframe[src*="recaptcha/"],iframe[src*="hcaptcha.com"],iframe[src*="challenges.cloudflare.com"],iframe[src*="captcha-delivery"]'));
  }

  function snapshot(o) {
    o = o || {};
    const maxEls = o.maxEls || 40, maxText = o.maxText || 1200;
    const words = fold(o.task).split(/[^a-z0-9]+/).filter(w => w.length >= 4);
    const seen = new Set(), rows = [];
    let far = 0;
    const list = queryAll(SELECTOR), extra = [...tappables()], same = new Map();
    if (extra.length) list.push(...extra), list.sort((x, y) => x.compareDocumentPosition(y) & 4 ? -1 : 1);
    for (const e of list) {
      if (!shown(e)) continue;
      const off = e.disabled || e.getAttribute('aria-disabled') === 'true';
      if (off && (isField(e) || isCheck(e) || !inView(rectOf(e)))) continue;
      const l = label(e);
      if (!/[\p{L}\p{N}]/u.test(l)) continue;              // solo icona: il modello non saprebbe cos'e'
      const r = rectOf(e), visible = inView(r);
      const hits = words.filter(w => fold(l).includes(w)).length;
      if (visible ? !uncovered(e) : !(hits && r.top >= innerHeight && far < 10)) continue;
      const a = closest(e, 'a[href]');
      if (a && a !== e) continue;                           // basta il link che lo contiene
      const href = a ? shortHref(a) : '';
      const about = !isField(e) && !isCheck(e) && (GENERIC.test(fold(l)) || same.has(l)) ? context(e, l) : '';
      same.set(l, 1);
      const key = kind(e) + '|' + l + '|' + (isField(e) || isCheck(e) ? idFor(e) : href + '|' + about);
      if (seen.has(key)) continue;
      seen.add(key);
      if (!visible) far++;
      rows.push({ e, l, href, about, off, url: a ? a.href : '', score: (isField(e) ? 50 : 0) + hits * 10 + (a ? 0 : 3) + (visible ? 1 : 0), n: rows.length });
    }
    rows.sort((x, y) => y.score - x.score || x.n - y.n);
    // si scelgono i piu' utili, ma si elencano nell'ordine della pagina: "il secondo risultato" deve essere il secondo
    const els = rows.slice(0, maxEls).sort((x, y) => x.n - y.n).map(({ e, l, href, url, about, off }) => {
      const id = idFor(e), k = risk(e);
      looks.set(id, look(e));
      let line = `[${id}] ${kind(e)} "${l}"`;
      if (isField(e) && !secret(e) && squash(e.value)) line += ` = "${squash(e.value).slice(0, 40)}"`;
      if (e.tagName === 'SELECT') {
        // elenchi lunghi (paesi, anni): quella scelta e quelle che c'entrano col compito vengono prima
        const all = [...e.options], hit = x => x.selected ? 2 : words.some(w => fold(x.text).includes(w)) ? 1 : 0;
        const some = all.length > 8 ? all.map((x, i) => [x, i]).sort((p, q) => hit(q[0]) - hit(p[0]) || p[1] - q[1]).slice(0, 8).map(p => p[0]) : all;
        line += ` (${some.map(x => squash(x.text).slice(0, 24) + (x.selected ? '*' : '')).join(' | ')}${all.length > 8 ? ' | altre ' + (all.length - 8) : ''})`;
      }
      if (about) line += ` di "${about}"`;
      const ex = e.getAttribute('aria-expanded') || (e.tagName === 'SUMMARY' && e.parentElement ? String(!!e.parentElement.open) : '');
      if (ex) line += ex === 'true' ? ' (aperto)' : ' (chiuso)';
      if (e.getAttribute('aria-selected') === 'true' || (e.getAttribute('aria-current') || 'false') !== 'false') line += ' (attivo)';
      if (off) line += ' (spento: prima compila il resto)';
      if (isField(e) && !secret(e) && e.required && !squash(e.value)) line += ' (obbligatorio)';
      if (invalid.has(e) || e.getAttribute('aria-invalid') === 'true') line += ` (errore: ${squash(e.validationMessage || 'valore non accettato').slice(0, 60)})`;
      if (href) line += ` ->${href}`;
      if (k) line += ` !${k}`;
      return { id, r: kind(e), t: l, h: url, k, line };
    });
    const s = scroller();
    const text = viewText(maxText);
    return { url: location.href, title: squash(document.title).slice(0, 120), scroll: Math.round(s.scrollTop), more: moreBelow(s), text, els, umano: humanCheck(text) };
  }

  function fullText(n) {
    const root = document.querySelector('#mw-content-text') || document.querySelector('article') || document.querySelector('main,[role=main]') || document.body;
    if (!root) return '';
    const out = [];
    let size = 0;
    for (const e of root.querySelectorAll('h1,h2,h3,h4,p,li,td,dd,pre,blockquote')) {
      if (size >= n) break;
      if (!e.getClientRects().length) continue;            // nascosto: l'utente non lo vede, il modello nemmeno
      if (e.parentElement.closest('p,li,td,dd,blockquote') || e.closest('nav,footer,aside,form,script,style')) continue;
      const t = squash(e.innerText);
      if (t.length > 1) { out.push(t); size += t.length + 1; }
    }
    const t = out.join('\n');
    return (t.length > 80 ? t : squash(root.innerText)).slice(0, n);
  }

  // ---------------------------------------------------------------- freccia e avviso (stili via CSSOM: la CSP del sito non li blocca)

  let fermo = false;         // in pausa: la freccia resta dov'era, ferma
  let host, arrow, ring, pill, breath, alone, battito, frase = '', pos = { x: innerWidth * 0.5, y: innerHeight * 0.6 };
  /** I siti fatti per il computer sono larghi 980 punti e sul telefono si vedono rimpiccioliti: la freccia si ingrandisce, se no non si vede. */
  const scala = () => Math.max(1, Math.min(3, innerWidth / Math.max(320, Math.min(screen.width || innerWidth, innerWidth))));
  function put(e, css) { for (const k in css) e.style.setProperty(k, css[k]); return e; }
  function overlay() {
    if (host && host.isConnected) return;
    host = put(document.createElement('div'), { all: 'initial', position: 'fixed', left: '0', top: '0', width: '0', height: '0', 'z-index': '2147483647', 'pointer-events': 'none' });
    host.setAttribute('aria-hidden', 'true');
    host.setAttribute('data-canaliai', '');
    const root = host.attachShadow({ mode: 'closed' });
    const NS = 'http://www.w3.org/2000/svg';
    arrow = put(document.createElementNS(NS, 'svg'), { position: 'fixed', left: '0', top: '0', width: '30px', height: '30px', 'pointer-events': 'none', filter: 'drop-shadow(0 2px 3px rgba(0,0,0,.55))', 'z-index': '3' });
    arrow.setAttribute('viewBox', '0 0 24 24');
    const path = document.createElementNS(NS, 'path');
    path.setAttribute('d', 'M2 1 L2 19 L7 14.6 L10.2 22 L13.6 20.5 L10.4 13.3 L17 13 Z');
    put(path, { fill: '#fff', stroke: '#111', 'stroke-width': '1.4', 'stroke-linejoin': 'round' });
    arrow.append(path);
    // mentre il modello pensa la freccia "respira" e un cerchio le batte attorno: si vede sempre che il lavoro va avanti
    try { breath = path.animate([{ transform: 'translate(0,0)' }, { transform: 'translate(3px,4px)' }], { duration: 800, direction: 'alternate', iterations: Infinity, easing: 'ease-in-out' }); } catch (_) {}
    // il cerchio sta in un contenitore fermo: chi batte e' quello dentro, se no l'animazione lo trascinerebbe lontano dalla freccia
    alone = put(document.createElement('div'), { position: 'fixed', left: '0', top: '0', width: '0', height: '0', 'pointer-events': 'none', 'z-index': '2' });
    const giro = put(document.createElement('div'), { position: 'absolute', left: '-22px', top: '-22px', width: '44px', height: '44px', 'border-radius': '50%', 'box-sizing': 'border-box', border: '3px solid #ff3d8b', opacity: '.5' });
    alone.append(giro);
    try { battito = giro.animate([{ transform: 'scale(.35)', opacity: .75 }, { transform: 'scale(1)', opacity: 0 }], { duration: 1300, iterations: Infinity, easing: 'ease-out' }); } catch (_) {}
    ring = put(document.createElement('div'), { position: 'fixed', 'box-sizing': 'border-box', border: '3px solid #ff3d8b', 'border-radius': '8px', opacity: '0', 'pointer-events': 'none', transition: 'opacity .2s' });
    pill = put(document.createElement('div'), { position: 'fixed', left: '50%', bottom: '10px', transform: 'translateX(-50%)', background: 'rgba(17,17,17,.88)', color: '#fff', font: '600 12px -apple-system,system-ui,sans-serif', padding: '6px 12px', 'border-radius': '999px', 'white-space': 'nowrap' });
    root.append(ring, pill, alone, arrow);
    document.documentElement.append(host);
    place(); aspetto();
  }
  function aspetto() {       // chi guida si legge anche qui; ferma = niente respiro
    pill.textContent = fermo ? 'In pausa: guidi tu' : '● ' + (frase || 'L\'AI sta usando il browser');
    for (const a of [breath, battito]) if (a) fermo || !banner ? a.pause() : a.play();
    alone.style.setProperty('display', fermo ? 'none' : 'block');
    if (fermo) ring.style.setProperty('opacity', '0');
    host.style.setProperty('display', banner ? 'block' : 'none');
  }
  /** Le finestre <dialog> stanno sopra a tutto, anche allo z-index massimo: la freccia va nello stesso piano, per ultima. */
  let above = null;
  function onTop() {
    const d = [...document.querySelectorAll('dialog[open],[popover]')].filter(x => { try { return x !== host && (x.matches(':modal') || x.matches(':popover-open')); } catch (_) { return false; } }).pop() || null;
    if (!host.showPopover || (d === above && (!d || host.matches(':popover-open')))) return;
    above = d;
    try {
      if (host.matches(':popover-open')) host.hidePopover();
      if (d) { host.setAttribute('popover', 'manual'); host.showPopover(); } else host.removeAttribute('popover');
    } catch (_) {}
  }
  const place = () => {
    const k = scala();
    arrow.style.setProperty('transform', `translate(${pos.x}px,${pos.y}px) scale(${k})`);
    arrow.style.setProperty('transform-origin', '0 0');
    alone.style.setProperty('transform', `translate(${pos.x}px,${pos.y}px) scale(${k})`);
    alone.style.setProperty('transform-origin', '0 0');
    pill.style.setProperty('transform', `translateX(-50%) scale(${k})`);
    pill.style.setProperty('transform-origin', '50% 100%');
  };
  /** La riga "sto facendo...": la stessa del pannello, scritta anche in fondo alla pagina. */
  function dico(t) { frase = squash(t).slice(0, 70); if (host) aspetto(); return true; }

  async function moveTo(x, y, me) {      // setTimeout e non requestAnimationFrame: va avanti anche se il pannello e' chiuso
    overlay(); onTop();
    const from = { ...pos }, dist = Math.hypot(x - from.x, y - from.y);
    const ms = document.hidden ? 1 : Math.min(700, 220 + dist * 0.8), start = Date.now();
    for (;;) {
      if (me !== run) throw new Error('fermato');
      const t = Math.min(1, (Date.now() - start) / ms), k = t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2;
      pos = { x: from.x + (x - from.x) * k, y: from.y + (y - from.y) * k };
      place();
      if (t >= 1) return;
      await sleep(16);
    }
  }
  function mark(r) {
    put(ring, { left: r.left - 4 + 'px', top: r.top - 4 + 'px', width: r.width + 8 + 'px', height: r.height + 8 + 'px', opacity: '1' });
    setTimeout(() => ring.style.setProperty('opacity', '0'), 1200);
  }
  /** Tre punte accanto alla freccia nel verso in cui la pagina scorre. */
  function segno(su) {
    const k = scala(), d = put(document.createElement('div'), { position: 'fixed', left: pos.x + 22 * k + 'px', top: pos.y - 24 * k + 'px', color: '#ff3d8b', font: `900 ${Math.round(20 * k)}px/${Math.round(16 * k)}px -apple-system,system-ui,sans-serif`, 'text-shadow': '0 0 3px #000', 'white-space': 'pre', 'pointer-events': 'none' });
    d.textContent = su ? '▲\n▲\n▲' : '▼\n▼\n▼';
    ring.parentNode.append(d);
    try { d.animate([{ transform: `translateY(${su ? 14 * k : -14 * k}px)`, opacity: 0 }, { opacity: 1, offset: 0.3 }, { transform: `translateY(${su ? -22 * k : 22 * k}px)`, opacity: 0 }], { duration: 800 }); } catch (_) {}
    setTimeout(() => d.remove(), 800);
  }
  function ripple() {
    const d = put(document.createElement('div'), { position: 'fixed', left: pos.x - 18 + 'px', top: pos.y - 18 + 'px', width: '36px', height: '36px', 'border-radius': '50%', background: 'rgba(255,61,139,.55)', border: '2px solid #ff3d8b', 'box-sizing': 'border-box', 'pointer-events': 'none' }), k = scala();
    ring.parentNode.append(d);
    try { d.animate([{ transform: `scale(${.3 * k})`, opacity: 1 }, { transform: `scale(${1.8 * k})`, opacity: 0 }], { duration: 650 }); } catch (_) {}
    setTimeout(() => d.remove(), 650);
  }

  // ---------------------------------------------------------------- azioni

  const no = (err, extra) => Object.assign({ ok: false, err }, extra);

  async function reach(e, me) {
    const r0 = rectOf(e);
    if (r0.top < 60 || r0.bottom > innerHeight - 40) {
      overlay(); segno(r0.top < 60);
      e.scrollIntoView({ block: 'center', behavior: 'smooth' });
      let last = NaN;
      for (let i = 0; i < 15; i++) {      // aspetta che lo scorrimento si fermi
        await sleep(80);
        if (me !== run) throw new Error('fermato');
        const y = rectOf(e).top;
        if (Math.abs(y - last) < 0.5) break;
        last = y;
      }
      if (!inView(rectOf(e))) { e.scrollIntoView({ block: 'center', behavior: 'instant' }); await sleep(60); }
    }
    const r = rectOf(e);
    await moveTo(r.left + r.width / 2, r.top + r.height / 2, me);
    mark(rectOf(e));
    await sleep(180);
    if (me !== run) throw new Error('fermato');
  }

  function press(e) {
    const o = { bubbles: true, cancelable: true, composed: true, clientX: pos.x, clientY: pos.y, view: window };
    const P = (t, b) => e.dispatchEvent(new PointerEvent(t, { ...o, pointerType: 'touch', isPrimary: true, buttons: b }));
    // i menu che si aprono passandoci sopra
    P('pointerover', 0); e.dispatchEvent(new MouseEvent('mouseover', o)); e.dispatchEvent(new MouseEvent('mouseenter', { ...o, bubbles: false })); e.dispatchEvent(new MouseEvent('mousemove', o));
    P('pointerdown', 1); e.dispatchEvent(new MouseEvent('mousedown', { ...o, buttons: 1 }));
    P('pointerup', 0); e.dispatchEvent(new MouseEvent('mouseup', o));
    const a = closest(e, 'a[href]');
    if (a && a.target && a.target !== '_self') a.setAttribute('target', '_self');   // una sola pagina, sempre quella che vedi
    e.click();
  }

  function setValue(e, v) {
    if (e.isContentEditable) { e.textContent = v; return; }
    const proto = e.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
    Object.getOwnPropertyDescriptor(proto, 'value').set.call(e, v);
  }
  const key = (e, t, k) => e.dispatchEvent(new KeyboardEvent(t, { key: k, code: k === 'Enter' ? 'Enter' : '', keyCode: k === 'Enter' ? 13 : 0, bubbles: true, cancelable: true, composed: true }));

  /** Scrive e restituisce il campo vivo: alcune pagine lo sostituiscono al primo tasto, e allora si ricomincia su quello nuovo. */
  async function type(e, id, text, me) {
    const pause = Math.max(8, Math.min(55, 3500 / text.length));
    e.focus({ preventScroll: true });
    setValue(e, '');
    let v = '', swaps = 0;
    const chars = [...text];
    for (let i = 0; i <= chars.length; i++) {
      if (me !== run) throw new Error('fermato');
      if (!e.isConnected) {
        e = find(id);
        if (!e || ++swaps > 3 || risk(e)) throw new Error('il campo e\' cambiato mentre scrivevo');
        e.focus({ preventScroll: true });
        setValue(e, ''); v = ''; i = 0;
      }
      if (i === chars.length) break;
      const c = chars[i];
      key(e, 'keydown', c);
      v += c; setValue(e, v);
      e.dispatchEvent(new InputEvent('input', { bubbles: true, composed: true, data: c, inputType: 'insertText' }));
      key(e, 'keyup', c);
      if (!document.hidden) await sleep(pause);   // pagina non in vista: iOS rallenta i timer, si scrive subito
    }
    e.dispatchEvent(new Event('change', { bubbles: true }));
    if (!searchField(e)) dirty = true;
    return e;
  }

  function later(me, confirmed, f) {     // dopo il ritorno a Swift: se la pagina cambia, la risposta e' gia' arrivata
    setTimeout(() => {
      if (me !== run) return;
      codaFino = Date.now() + CODA;
      if (confirmed) { allowUntil = Date.now() + 4000; dirty = false; }
      try { f(); } catch (_) {}
    }, 40);
  }

  async function act(a) {
    const me = run, confirmed = a.confermato === true;
    if (!acting) return no('fermato');       // guida l'utente: un comando arrivato in ritardo non fa niente
    try {
      if (a.azione === 'scorri') {
        const s = scroller(), before = s.scrollTop, up = a.dir === 'su';
        await moveTo(innerWidth * (0.35 + 0.3 * Math.random()), innerHeight * (up ? 0.35 : 0.65), me);
        segno(up);
        s.scrollBy({ top: s.clientHeight * 0.8 * (up ? -1 : 1), behavior: 'smooth' });
        await sleep(600);
        if (me !== run) return no('fermato');
        if (Math.abs(s.scrollTop - before) < 4) s.scrollBy({ top: s.clientHeight * 0.8 * (up ? -1 : 1), behavior: 'instant' });
        return Math.abs(s.scrollTop - before) < 4 ? no(up ? 'sei gia\' in cima' : 'sei gia\' in fondo') : { ok: true };
      }
      let e = find(a.id);
      if (!e || !shown(e)) return no('elemento non piu\' nella pagina');
      codaFino = Date.now() + CODA;          // anche solo scrivere puo' far partire qualcosa in ritardo
      const l = label(e);
      if (e.disabled || e.getAttribute('aria-disabled') === 'true') return no('e\' spento: prima compila i campi che servono', { etichetta: l });
      // la pagina non puo' cambiare il bottone tra la domanda all'utente e il clic
      if (confirmed && a.etichetta !== undefined && a.etichetta !== l) return no('il bottone e\' cambiato dopo la conferma');
      await reach(e, me);
      const k = risk(e);
      if (k === 'file') return no('i file non si caricano dal browser', { risk: k });
      if (k === 'segreto') return no('campo riservato: lo compila l\'utente', { risk: k, etichetta: l });

      if (a.azione === 'clicca') {
        if (!uncovered(e)) return no('coperto da un altro elemento (chiudi prima il riquadro sopra)');
        if (k && !confirmed) return no('serve la conferma dell\'utente', { risk: k, etichetta: l, dettagli: details(e) });
        ripple();
        if (isField(e)) { e.focus({ preventScroll: true }); return { ok: true, etichetta: l }; }
        if (e.tagName === 'SELECT') return no('per una scelta usa scrivi con il testo dell\'opzione');
        later(me, confirmed, () => press(e));
        return { ok: true, attendi: true, etichetta: l };
      }
      if (a.azione === 'scrivi') {
        const text = String(a.testo || '').slice(0, 300);
        if (e.tagName === 'SELECT') {
          const o = [...e.options].find(x => fold(x.text) === fold(text)) || [...e.options].find(x => fold(text) && fold(x.text).includes(fold(text)));
          if (!o) return no('opzione non trovata; ci sono: ' + [...e.options].slice(0, 12).map(x => squash(x.text).slice(0, 24)).join(', '));
          e.value = o.value;
          e.dispatchEvent(new Event('input', { bubbles: true })); e.dispatchEvent(new Event('change', { bubbles: true }));
          dirty = true;
          return { ok: true, etichetta: l };
        }
        if (!isField(e)) return no('non e\' un campo di testo');
        if (e.readOnly) return no('campo di sola lettura');
        ripple();
        e = await type(e, a.id, text, me);
        if (!a.invio) return { ok: true, etichetta: l };
        const er = enterRisk(e);
        if (er) return no('serve la conferma dell\'utente', { risk: er, scritto: true, etichetta: l, dettagli: details(e) || l + ': ' + text.slice(0, 60) });
        later(me, false, () => submitFrom(e));
        return { ok: true, attendi: true, etichetta: l };
      }
      if (a.azione === 'invia') {          // solo da Swift, dopo la conferma di uno "scrivi" con invio
        if (!isField(e)) return no('non e\' un campo di testo');
        if (enterRisk(e) && !confirmed) return no('serve la conferma dell\'utente', { risk: 'invio_modulo', etichetta: l, dettagli: details(e) });
        later(me, confirmed, () => submitFrom(e));
        return { ok: true, attendi: true, etichetta: l };
      }
      return no('azione sconosciuta');
    } catch (x) { return no(String(x && x.message || x).slice(0, 120)); }
  }
  function submitFrom(e) {
    const go = key(e, 'keydown', 'Enter');
    key(e, 'keyup', 'Enter');
    const f = e.form || closest(e, 'form');
    if (go && f) f.requestSubmit();
  }

  // ---------------------------------------------------------------- guardia sugli invii

  addEventListener('submit', ev => {
    // l'utente ha preso la guida ma non ha ancora scelto niente qui: questo invio viene da un clic dell'AI
    if (!acting && Date.now() >= codaFino) return;
    const f = ev.target;
    if (f && f.tagName === 'FORM' && searchForm(f)) return;
    if (Date.now() < allowUntil) { allowUntil = 0; return; }
    ev.preventDefault(); ev.stopImmediatePropagation();
    tell({ kind: 'submitBlocked', action: String(f && f.action || '').slice(0, 200) });
  }, true);

  // ---------------------------------------------------------------- comandi per Swift

  function setActing(on, x, y, inPausa) {
    acting = !!on; fermo = !on && !!inPausa; banner = !!on || fermo;
    if (typeof x === 'number' && typeof y === 'number' && x >= 0) pos = { x: Math.min(x, innerWidth - 10), y: Math.min(y, innerHeight - 10) };
    if (banner || host) { overlay(); onTop(); place(); aspetto(); }
    return true;
  }
  function stop() { run++; allowUntil = 0; frena(); setActing(false); return true; }
  /** L'utente ha toccato: tutto quello che non e' ancora partito non parte, la freccia resta dov'era. */
  function pausa() {
    const mostra = banner;
    run++; allowUntil = 0; frena(); setActing(false, undefined, undefined, mostra);
    return true;
  }
  function frena() { try { const s = scroller(); s.scrollTo({ top: s.scrollTop, behavior: 'instant' }); } catch (_) {} }
  /** L'AI riprende: i numeri degli elementi di prima non valgono piu', si rilegge tutto da capo. */
  function riparti(riquadro) {
    if (riquadro) dirty = true;          // ha scritto dentro un iframe: da qui non si vede cosa
    ids = new WeakMap(); byId.clear(); looks.clear();
    // quello che ha scritto l'utente puo' partire con un bottone qualunque: serve la conferma, come per quello scritto dall'AI
    for (const e of scritti) if (inSospeso(e) && !searchField(e)) dirty = true;
    scritti.clear();
    run++;
    return true;
  }

  // ---------------------------------------------------------------- l'utente: solo eventi veri (isTrusted), mai quelli fatti qui sopra

  const scritti = new Set();             // campi scritti dall'utente e non ancora inviati
  const inSospeso = e => e.isConnected && shown(e) && !!squash(e.isContentEditable ? e.textContent : e.value);
  const bersaglio = ev => (ev.composedPath && ev.composedPath()[0]) || ev.target;
  let ultimoTocco = 0;
  let toccoPausa = 0;                    // quando un tocco ha fermato l'AI: il clic di quello stesso tocco non e' una scelta
  let gesto = true;
  function tocco(ev) {
    if (!ev.isTrusted) return;
    const guidava = acting && banner;    // `acting` da solo e' anche la guardia prudente di una pagina appena aperta
    if (guidava) { pausa(); toccoPausa = Date.now(); gesto = false; }
    else if ((ev.type === 'pointerdown' || ev.type === 'keydown') && Date.now() - toccoPausa > 60) gesto = true;
    if (!guidava && Date.now() - ultimoTocco < 200) return;
    ultimoTocco = Date.now();
    tell({ kind: 'tocco' });
  }
  for (const t of ['pointerdown', 'pointerup', 'touchstart', 'touchmove', 'touchend', 'wheel', 'keydown']) addEventListener(t, tocco, { capture: true, passive: true });

  const racconta = cosa => tell({ kind: 'utente', cosa: cosa.slice(0, 80) });
  /** L'utente ha premuto qualcosa lui: da qui gli invii sono suoi. Toccare il vuoto o entrare in un campo non basta. */
  function scelta() { if (!gesto) return; codaFino = 0; tell({ kind: 'scelta' }); }
  addEventListener('click', ev => {
    if (!ev.isTrusted || acting) return;
    const t = bersaglio(ev), e = t && t.closest ? closest(t, SELECTOR) : null;
    if (e ? !isField(e) && e.tagName !== 'SELECT' : t && t.nodeType === 1 && getComputedStyle(t).cursor === 'pointer') scelta();
    if (e && !isField(e) && !isCheck(e) && label(e)) racconta('ha toccato "' + label(e).slice(0, 50) + '"');
  }, true);
  addEventListener('input', ev => {
    const e = bersaglio(ev);
    if (!ev.isTrusted || acting || !e || !e.matches || !isField(e)) return;
    if (inSospeso(e)) scritti.add(e); else scritti.delete(e);
  }, true);
  addEventListener('change', ev => {
    const e = bersaglio(ev);
    if (!ev.isTrusted || acting || !e || !e.matches || !(isField(e) || isCheck(e) || e.tagName === 'SELECT')) return;
    if (!isField(e)) scelta();
    racconta(secret(e) ? 'ha compilato un campo riservato' : (isField(e) ? 'ha scritto in "' : 'ha cambiato "') + label(e).slice(0, 50) + '"');
  }, true);
  const inviato = f => { for (const e of [...scritti]) if (!f || (e.form || closest(e, 'form')) === f) scritti.delete(e); };
  addEventListener('submit', ev => { if (!acting) inviato(ev.target); }, true);
  addEventListener('keydown', ev => {    // Invio in una casella senza modulo (ricerche fatte dal sito)
    const e = bersaglio(ev);
    if (!ev.isTrusted || ev.key !== 'Enter' || ev.isComposing || acting || !e || e.tagName === 'TEXTAREA' || e.isContentEditable) return;
    if (e.matches && e.matches('input,select,button,a[href],[role=button]')) scelta();
    scritti.delete(e);
  }, true);

  /** Cosa impedisce all'AI di ripartire da sola su questa pagina. */
  function stato() {
    let qui = document.activeElement;
    while (qui && qui.shadowRoot && qui.shadowRoot.activeElement) qui = qui.shadowRoot.activeElement;
    const campi = queryAll('input:not([type=hidden]),select,textarea');
    const chiave = e => /(?:^|\s)(?:username|webauthn)(?:\s|$)/i.test(e.getAttribute('autocomplete') || '');
    const cassa = 'iframe[src*="js.stripe.com"],iframe[src*="paypal.com"],iframe[src*="braintree"],iframe[src*="adyen.com"],iframe[src*="accounts.google.com/"],iframe[src*="appleid.apple.com"],iframe[src*="idmsa.apple.com"]';
    const pieno = v => v.webkitDisplayingFullscreen === true || v.webkitPresentationMode === 'fullscreen';
    return {
      scritto: [...scritti].some(inSospeso),
      riservata: campi.some(e => (secret(e) || chiave(e)) && shown(e)) || queryAll(cassa).some(shown),
      video: !!(document.fullscreenElement || document.webkitFullscreenElement) || queryAll('video').some(pieno),
      // il cursore e' in un riquadro: cosa ci scrive non si vede, con la tastiera aperta Swift lo conta come scritto
      riquadro: !!qui && /^I?FRAME$/.test(qui.tagName),
      // un filmato in pagina, o il lettore di YouTube messo dentro un altro sito: di quello non si fa la miniatura
      lettore: queryAll('video,iframe[src*="youtube"],iframe[src*="youtu.be"],iframe[data-src*="youtube"]').some(e => { const r = e.getBoundingClientRect(); return r.width > 40 && r.height > 40 && r.bottom > 0 && r.top < innerHeight; }),
    };
  }

  function idle(quiet, max) {
    return new Promise(done => {
      const start = Date.now();
      let last = Date.now();
      const mo = new MutationObserver(() => { last = Date.now(); });
      mo.observe(document.documentElement, { childList: true, subtree: true, characterData: true });
      const t = setInterval(() => {
        const now = Date.now();
        if ((document.readyState === 'complete' && now - last >= quiet) || now - start >= max) { clearInterval(t); mo.disconnect(); done(true); }
      }, 80);
    });
  }

  window.__cai = { version: VERSION, snapshot, act, fullText, idle, setActing, dico, stop, pausa, riparti, stato, where: () => pos };
  tell({ kind: 'ready' });
})();
