// Una cosa poggiata su un'altra la tocca (lib/cs-appoggio.js). Solo conti, senza Chromium. node appoggio.js
const fs = require('fs'), path = require('path'), F = path.join(__dirname, '../../../CanaliAI/Resources/Scene/lib/cs-appoggio.js');
(async () => {
  let male = 0; const ok = (b, t) => { console.log(b ? '  ok ' : '  NO ', t); if (!b) male++; }, { vuoti, cala, salita } = await import('data:text/javascript,' + encodeURIComponent(fs.readFileSync(F, 'utf8')));
  const pr = (su, giu = () => 0) => ({ su: Array.from({ length: 60 }, (_, i) => su((i + 0.5) / 60)), giu: Array.from({ length: 60 }, (_, i) => giu((i + 0.5) / 60)) }), cosa = (w, h, profilo) => ({ w, h, profilo });
  // quanta larghezza della cosa di sopra tocca (o entra di poco), dopo averla calata
  const tocca = (C, B, dx = 0) => { const c = cala(C, B, dx), V = vuoti(C, B, dx); return V.filter((v) => v <= c + 0.02).length / V.length; };
  const slitta = cosa(3.5, 1.6, pr((x) => 0.35 + 0.6 * x)), blocco = cosa(2, 1.5, pr(() => 1, (x) => 0.3 * Math.abs(2 * x - 1))), sega = cosa(1.6, 0.5, pr(() => 1)), punta = cosa(2, 1.6, pr(() => 1, (x) => (Math.abs(x - 0.5) < 0.02 ? 0 : 0.5))), scatola = cosa(3, 1);
  for (const [n, C, B, dx] of [['blocco su slitta inclinata', slitta, blocco, 0], ['di lato', slitta, blocco, 0.8], ['sotto un oggetto pronto, senza sagoma', scatola, blocco, 0], ['sopra un oggetto pronto', slitta, scatola, 0], ['due oggetti pronti', scatola, cosa(1, 1), 0], ['attrezzo sul blocco', blocco, sega, -0.2]]) ok(vuoti(C, B, dx).length && tocca(C, B, dx) >= 0.1, `${n}: tocca su ${(100 * tocca(C, B, dx)).toFixed(0)}% della larghezza`);
  ok(cala(slitta, blocco) > 0.3, `le sagome si toccano piu' in basso delle scatole: ${cala(slitta, blocco).toFixed(2)}`); ok(cala(scatola, punta) <= 1.6 / 8 + 1e-9 && cala(scatola, punta) > 0, 'una punta sola affonda poco'); ok(cala(scatola, cosa(1, 1), 9) === 0, 'chi non sta sopra non si muove');
  const rampa = cosa(3, 2, pr((x) => (x < 0.2 ? 0.1 : x > 0.8 ? 1 : 0.1 + 0.9 * (x - 0.2) / 0.6))); ok(Math.abs(salita(rampa, 0.1) - 0.1) < 0.02 && Math.abs(salita(rampa, 0.5) - 0.55) < 0.02 && salita(rampa, 0.9) > 0.97 && salita(scatola, 0.3) === 0.3 && salita(scatola, 0.3, -1) === 0.7, 'sulla rampa si segue la sua sagoma, non la diagonale');
  console.log(male ? 'APPOGGIO: NO' : 'APPOGGIO: RIUSCITO'); process.exit(male ? 1 : 0);
})();
