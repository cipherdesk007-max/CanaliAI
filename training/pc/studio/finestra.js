// La sezione "Video" della finestra di CanaliAI PC. La carica innesto.py in fondo a gui.html: usa i suoi stili e i suoi comandi.
(() => {
  const E = (t, p = {}, ...f) => { const e = document.createElement(t); for (const [k, v] of Object.entries(p)) k in e ? (e[k] = v) : e.setAttribute(k, v); e.append(...f.filter((x) => x != null)); return e; };
  const nav = document.querySelector("nav"), prima = nav.querySelector("button"), tab = E("button", { textContent: "Video", role: "tab" }); tab.dataset.t = "video"; tab.setAttribute("aria-selected", "false"); nav.append(tab);
  const casa = E("div", { id: "t-video", hidden: true }); document.getElementById("t-oggi").parentNode.insertBefore(casa, document.getElementById("t-oggi").nextSibling);
  const q = { chi: E("section", { hidden: true }), stato: E("p", { className: "fase" }), sotto: E("p", { className: "dim" }), coda: E("div"), velo: E("p", { className: "dim" }), numeri: E("div", { className: "numeri" }), pezzi: E("div"), testi: E("p", { className: "dim" }), spento: E("input", { type: "checkbox" }), testiSpenti: E("input", { type: "checkbox" }) };
  const manda = (nome, dati = {}) => comando("studio_" + nome, dati).then(giro), bottone = (testo, nome, dati, cls = "") => E("button", { textContent: testo, className: cls, onclick: () => manda(nome, dati) });
  q.prepara = bottone("Prepara il Mac", "prepara", {}, "pri"); q.ferma = bottone("Ferma lo scaricamento", "ferma_scarico"); q.misura = bottone("Misura di nuovo", "misura");
  q.spento.onchange = () => manda("preferenza", { nome: "spento", valore: q.spento.checked }); q.testiSpenti.onchange = () => manda("preferenza", { nome: "testi_spenti", valore: q.testiSpenti.checked });
  casa.append(
    E("section", {}, q.stato, q.sotto, E("div", { className: "bottoni" }, q.prepara, q.ferma)),
    q.chi,
    E("section", {}, E("h2", { textContent: "Video in coda" }), q.coda),
    E("section", {}, E("h2", { textContent: "Velocità" }), q.velo, q.numeri, E("div", { className: "bottoni" }, q.misura)),
    E("section", {}, E("h2", { textContent: "Da scaricare una volta sola" }), E("p", { className: "dim", textContent: "Dopo lo scaricamento il Mac lavora senza internet." }), q.pezzi),
    E("section", {}, E("h2", { textContent: "Testi" }), q.testi, E("label", { className: "riga" }, q.testiSpenti, E("span", { textContent: "Fai scrivere i testi all'iPhone" })), E("label", { className: "riga" }, q.spento, E("span", { textContent: "Non usare questo Mac per i video" }))));
  nav.addEventListener("click", (e) => { const b = e.target.closest("button"); if (!b) return; if (b === tab) { nav.querySelectorAll("button").forEach((x) => { x.setAttribute("aria-selected", x === tab); const d = document.getElementById("t-" + x.dataset.t); if (d) d.hidden = x !== tab; }); giro(); } else { casa.hidden = true; tab.setAttribute("aria-selected", "false"); } });

  const maiuscola = (t) => (t ? t[0].toUpperCase() + t.slice(1) : "");
  const tempo = (s) => s == null ? "" : s < 90 ? `${Math.round(s)} secondi` : durata(s / 60);
  const ora = (s) => new Date(Date.now() + s * 1000).toLocaleTimeString("it-IT", { hour: "2-digit", minute: "2-digit" });
  const quanti = (n) => (n === 1 ? "un video" : `${n} video`);
  // la riga in alto, sempre visibile da tutte le schede: cosa fa il Mac per l'iPhone, a che punto e', quanti ne restano
  const adesso = E("button", { className: "link", hidden: true, title: "Apri la scheda Video", onclick: () => tab.click() }); adesso.style.cssText = "flex-basis:100%;font-size:14px"; document.querySelector("header").append(adesso);
  const NOMI = { in_coda: "Aspetta il suo turno", copione: "Scrivo il testo", rilettura: "Rileggo una scheda", voce: "Registro la voce", audio: "Compongo musica ed effetti", immagini: "Disegno le scene", unione: "Unisco video e audio", consegna: "Lo mando all'iPhone" };
  function riga(j) {
    const attivo = j.stato === "corso", aperto = attivo || j.stato === "attesa" || j.stato === "pronto", t = E("div", { className: "testo" }, E("div", { className: "nome", textContent: j.titolo }));
    if (aperto) {
      t.append(E("div", { className: "dim piccolo", textContent: [j.stato === "pronto" ? (j.dettaglio || "Finito: collega l'iPhone") : j.stato === "attesa" && j.turno != null ? (j.turno === 0 ? "Tocca a questo" : `In fila: prima ${j.turno === 1 ? "ce n'è un altro" : `ce ne sono ${j.turno}`}`) : NOMI[j.fase] || j.scritta, j.stato === "attesa" && j.fine_s ? `pronto verso le ${ora(j.fine_s)}` : null, attivo && j.progresso != null ? Math.round(j.progresso * 100) + "%" : null, attivo && j.mancano_s ? "manca circa " + tempo(j.mancano_s) : null].filter(Boolean).join(" · ") }));
      if (attivo) t.append(E("progress", { max: 1, value: j.progresso || 0 }));
    } else t.append(E("div", { className: j.stato === "errore" ? "err piccolo" : "dim piccolo", textContent: j.stato === "errore" ? `Non riuscito, lo fa l'iPhone. ${maiuscola(j.dettaglio)}` : j.stato === "consegnato" ? `Nell'iPhone${j.secondi ? ", fatto in " + tempo(j.secondi) : ""}` : `Annullato, ${j.dettaglio || "lo fa l'iPhone"}` }));
    const b = E("div", { className: "bottoni" }); if (j.guarda) b.append(bottone("Guarda", "guarda", { id: j.id })); if (aperto && j.stato !== "pronto") b.append(bottone("Ferma", "annulla", { id: j.id })); if (b.childNodes.length) t.append(b);
    const r = E("div", { className: "riga" }, t); if (j.foto) { const i = E("img", { src: `/studio/foto?id=${j.id}&t=${Math.floor(Date.now() / 5000)}`, alt: "Anteprima di " + j.titolo }); i.style.cssText = "width:72px;max-height:128px;object-fit:contain;border-radius:6px;flex:none"; r.prepend(i); } return r;
  }
  function pezzo(p, d) {
    const t = E("div", { className: "testo" }, E("div", { className: "nome", textContent: p.titolo + (d.testo.modello === p.nome ? " (in uso)" : "") })), s = p.pronto ? "Pronto" : p.fase === "scarico" ? `${p.fatti_mb} di ${p.totale_mb} MB${p.mancano_s ? ", circa " + tempo(p.mancano_s) : ""}` : p.fase === "errore" ? p.errore : p.fase === "in coda" ? "In coda" : p.mb ? `${p.mb > 999 ? cifre(p.mb / 1000) + " GB" : p.mb + " MB"}` : p.nome === "chrome" ? "Circa 200 MB" : "Piccolo";
    t.append(E("div", { className: p.fase === "errore" ? "err piccolo" : "dim piccolo", textContent: s })); if (p.fase === "scarico") t.append(E("progress", { max: 1, value: p.progresso || 0 }));
    const b = E("div", { className: "bottoni" }); if (!p.pronto && !["scarico", "in coda"].includes(p.fase)) b.append(bottone(p.fase ? "Riprova" : "Scarica", "scarica", { nome: p.nome }));
    if (p.pronto && p.nome.startsWith("testo")) { if (d.testo.modello !== p.nome) b.append(bottone("Usa questo", "modello", { nome: p.nome })); b.append(bottone("Togli", "togli", { nome: p.nome })); } if (b.childNodes.length) t.append(b); return E("div", { className: "riga" }, t);
  }
  const VEL = { testo4b: "Qwen3.5 4B", testo9b: "Qwen3.5 9B" }; let vecchio = "";
  function mostra(d) {
    const m = d.misura, corso = d.coda.find((j) => j.stato === "corso");
    const passo = corso ? [NOMI[corso.fase] || "Lavoro", corso.progresso != null ? Math.round(corso.progresso * 100) + "%" : null, corso.mancano_s ? "manca circa " + tempo(corso.mancano_s) : null].filter(Boolean).join(" · ") : "";
    const poi = d.da_fare > 1 ? `Da fare: ${quanti(d.da_fare)}${d.fine_s ? `, tutto pronto verso le ${ora(d.fine_s)}` : ""}. ` : "", mando = d.da_mandare ? (d.collegato ? `Sto mandando ${quanti(d.da_mandare)} all'iPhone. ` : `${maiuscola(quanti(d.da_mandare))} da mandare: collega l'iPhone col cavo. `) : "";
    adesso.hidden = !corso && !d.da_fare && !d.da_mandare; adesso.textContent = corso ? `${corso.tipo === "video" ? `Faccio «${corso.titolo}»` : corso.tipo === "revisione" ? "Rileggo una scheda per l'iPhone" : "Scrivo un testo"} · ${passo}${d.da_fare > 1 ? (d.da_fare > 2 ? ` · poi altri ${d.da_fare - 1}` : " · poi un altro") : ""}` : mando || poi;
    q.stato.textContent = corso ? (corso.tipo === "video" ? `Faccio «${corso.titolo}»` : corso.tipo === "revisione" ? "Rileggo una scheda per l'iPhone" : "Scrivo un testo per l'iPhone") : d.da_mandare ? "Video finiti" : d.lavoro ? d.lavoro.titolo : d.atti.pronto ? "Pronto a disegnare insieme al telefono" : "Fa tutto l'iPhone";
    q.libero = !d.fermo && !corso && !d.da_mandare && !d.lavoro;
    q.sotto.textContent = d.fermo ? d.fermo : corso ? `${passo}. ${poi}${mando}Lascia l'iPhone collegato: puoi bloccarlo, ma non chiudere l'app. Se chiudi questa finestra mi fermo.` : d.da_mandare ? mando : d.lavoro ? "Ci vuole qualche minuto." : d.atti.pronto ? "Gli Short li disegnano insieme telefono e Mac; i video lunghi si disegnano solo col Mac collegato." : d.atti.motivo || "";
    q.prepara.hidden = d.scarica || !d.pezzi.some((p) => !p.pronto && p.nome !== "testo9b"); q.ferma.hidden = !d.scarica;
    q.velo.textContent = !m ? "Ancora da misurare: succede da solo quando l'iPhone è collegato." : m.errore ? m.errore : m.software ? "Attenzione: la scheda grafica non si usa, quindi il Mac è lento." : `${m.grafica ? `Scheda grafica: ${m.grafica}. ` : ""}${m.strada ? `Strada scelta: ${m.strada}.` : ""}`;
    q.numeri.replaceChildren(...(m && m.ms_fotogramma ? [numero(cifre(m.reale || m.secondi_per_secondo), "secondi di lavoro per ogni secondo di video"), numero(Math.round(m.ms_fotogramma), "millesimi a fotogramma")] : []));
    q.testi.textContent = d.testo.pronto ? `Li scrive l'iPhone. Se nell'app accendi «Testi più curati col Mac», li scrive ${VEL[d.testo.modello]}, con le stesse istruzioni e gli stessi controlli dell'iPhone.${Object.entries(d.testo.misure).map(([k, v]) => ` ${VEL[k]}: risponde alla domanda di prova in ${tempo(v.secondi)}.`).join("")}` : `Li scrive l'iPhone: ${d.testo.motivo}.`;
    q.spento.checked = Boolean(d.preferenze.spento); q.testiSpenti.checked = Boolean(d.preferenze.testi_spenti);
    const f = JSON.stringify([d.coda, d.pezzi, d.testo.modello, Math.floor(Date.now() / 5000)]); if (f === vecchio) return; vecchio = f;
    q.codaVuota = d.coda.length ? null : E("p", { className: "dim", textContent: "Nessun video. Quando ne crei uno sull'iPhone collegato, lo vedi qui." });
    q.coda.replaceChildren(...(q.codaVuota ? [q.codaVuota] : d.coda.map(riga))); q.pezzi.replaceChildren(...d.pezzi.map((p) => pezzo(p, d)));
  }
  // telefono e Mac insieme: chi disegna cosa, e i video che si stanno dividendo
  function insieme(x) {
    q.chi.hidden = !x.coda.length; if (!x.coda.length) return;
    const voce = (nome, cosa) => E("div", { className: "riga" }, E("div", { className: "testo" }, E("div", { className: "nome", textContent: nome }), E("div", { className: "dim piccolo", textContent: cosa })));
    q.chi.replaceChildren(E("h2", { textContent: "Chi fa cosa" }), voce("Telefono", x.telefono), voce("Mac", x.mac + (x.manca ? ", manca circa " + tempo(x.manca) : "")),
      ...x.coda.map((v) => { const t = voce(v.titolo, v.frase); t.firstChild.append(E("progress", { max: v.atti || 1, value: v.fatti })); return t; }));
    const v = x.coda[0], lavora = x.mac.startsWith("disegna");
    // niente video interi in lavorazione: il titolo dice che cosa si sta disegnando insieme
    if (q.libero) { q.stato.textContent = lavora ? `Disegno «${v.titolo}» insieme al telefono` : v.fatti >= v.atti ? `«${v.titolo}» è disegnato` : `«${v.titolo}»: tocca al telefono`; q.sotto.textContent = "Lascia l'iPhone collegato. Se lo stacchi va avanti da solo."; }
    if (q.codaVuota) q.codaVuota.textContent = "Nessun video intero da fare qui: questo si disegna insieme al telefono, vedi sopra.";
    if (adesso.hidden && x.mac !== "libero") { adesso.hidden = false; adesso.textContent = `Insieme al telefono: ${x.mac}`; }
  }
  async function giro() { try { const r = await fetch("/studio/stato", { cache: "no-store" }); if (r.ok) { const d = await r.json(); mostra(d); insieme(d.insieme); } } catch (e) { q.stato.textContent = "Il programma è chiuso."; } }
  giro(); setInterval(giro, 2000);
})();
