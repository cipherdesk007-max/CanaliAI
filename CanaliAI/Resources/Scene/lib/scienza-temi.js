// I soggetti dei temi piu' chiesti: ognuno ha parti nominate e un processo vero. Qui solo l'elenco; le forme stanno nei file accanto.
import { cuore } from './scienza-cuore.js';
import { ala } from './scienza-ala.js';
import { nave } from './scienza-nave.js';
import { uragano } from './scienza-tempesta.js';
export const TEMI = {
  cuore: { parole: ['cuore', 'battito'], m: 0.12, crea: cuore },
  ala: { parole: ['ala', 'ali', 'volare'], m: 4, crea: ala },
  nave: { parole: ['nave', 'galleggiare'], m: 300, crea: nave },
  uragano: { parole: ['uragano', 'ciclone'], m: 5e5, crea: uragano },
};
