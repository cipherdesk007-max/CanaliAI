// I soggetti dei temi piu' chiesti: ognuno ha parti nominate e un processo vero. Qui solo l'elenco; le forme stanno nei file accanto.
import { cuore } from './scienza-cuore.js';
import { ala } from './scienza-ala.js';
import { nave } from './scienza-nave.js';
import { uragano } from './scienza-tempesta.js';
import { diamante } from './scienza-diamante.js';
import { dinosauro } from './scienza-dinosauro.js';
import { goccia, vetroAppannato } from './scienza-altri.js';
import { chip, disco, server, computer } from './scienza-informatica.js';
import { vulcano, muscolo, uovo, mongolfiera } from './scienza-casa.js';
/** Una parte fatta di gruppi diventa l'elenco delle sue maglie: la tinta e i conti lavorano sulle maglie. */
const piatti = (f) => (p, K) => { const o = f(p, K); for (const k in o.pezzi) o.pezzi[k] = o.pezzi[k].flatMap((m) => { const L = []; m.traverse((q) => q.isMesh && L.push(q)); return L; }); return o; };
export const TEMI = {
  cuore: { parole: ['cuore', 'battito'], m: 0.12, crea: piatti(cuore) },
  ala: { parole: ['ala', 'ali', 'volare'], m: 4, crea: piatti(ala) },
  nave: { parole: ['nave', 'galleggiare'], m: 300, crea: piatti(nave) },
  uragano: { parole: ['uragano', 'ciclone'], m: 5e5, crea: piatti(uragano) },
  diamante: { parole: ['diamante', 'gemma'], m: 0.01, crea: piatti(diamante) },
  dinosauro: { parole: ['dinosauro', 'tirannosauro'], m: 12, crea: piatti(dinosauro) },
  vulcano: { parole: ['vulcano', 'eruzione'], m: 1e4, crea: piatti(vulcano) },
  muscolo: { parole: ['muscolo', 'muscoli'], m: 0.2, crea: piatti(muscolo) },
  uovo: { parole: ['uovo', 'uova'], m: 0.2, crea: piatti(uovo) },
  mongolfiera: { parole: ['mongolfiera'], m: 25, crea: piatti(mongolfiera) },
  goccia: { parole: ['goccia', 'arcobaleno'], m: 0.002, crea: piatti(goccia) },
  processore: { parole: ['processore', 'chip'], m: 0.04, crea: piatti(chip) },
  disco_rigido: { parole: ['disco'], m: 0.14, crea: piatti(disco) },
  server: { parole: ['server'], m: 2, crea: piatti(server) },
  computer: { parole: ['computer'], m: 0.33, crea: piatti(computer) },
  vetro_appannato: { parole: ['vetro', 'appannato'], m: 1, crea: piatti(vetroAppannato) },
};
