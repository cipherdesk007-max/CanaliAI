import Foundation

/// Quattro disegni coi dati scritti da noi: servono quando il modello del telefono, dopo le sue prove, non e' riuscito a scriverne uno suo.
/// Girano nella stessa pagina chiusa e passano gli stessi controlli di quelli del laboratorio.
enum ComponentiDiSerie {
    static func programma(_ g: GenereComponente) -> Programmino? {
        guard let c = codici[g] else { return nil }
        var p = Programmino(scopo: "Per i video: \(g.dice)", tipo: .disegno, codice: c, spiegazione: "Un disegno di serie dell'app.", esempi: [])
        p.genere = g.rawValue
        return p
    }
    private static let codici: [GenereComponente: String] = [.grafico: """
    // Un grafico a barre: le barre crescono una dopo l'altra, la piu' alta e' del colore del video.
    function disegna(p, t, d) {
      const n = d.valori.length, m = massimo(d.valori) || 1, passo = 900 / n, largo = Math.min(300, passo - 36), g = Math.min(60, 1500 / (n * 7));
      p.scritta(d.titolo, 540, 110, 84);
      for (let i = 0; i < n; i++) {
        const v = d.valori[i], k = sali(t, i * 0.12, 0.5 + i * 0.12), h = Math.max(14, 700 * Math.abs(v) / m * k), x = 90 + passo * (i + 0.5);
        p.rettangolo(x - largo / 2, 1010 - h, largo, h, v === m ? '#ff5a1f' : '#9aa0a8', 18);
        p.scritta(formatta(v * k, Number.isInteger(v) ? 0 : 1) + (d.unita ? ' ' + d.unita : ''), x, 950 - h, Math.max(48, g));
        p.scritta(d.nomi[i], x, 1080, Math.max(48, g));
      }
    }
    """, .crescita: """
    // Una linea che va dal valore di prima a quello di dopo, col numero che cambia.
    function disegna(p, t, d) {
      const k = sali(t, 0.05, 0.95), su = d.a >= d.da, y0 = su ? 930 : 520, y1 = su ? 520 : 930, dec = Number.isInteger(d.da) && Number.isInteger(d.a) ? 0 : 1, punti = [];
      for (let i = 0; i <= 40; i++) { const u = i / 40 * k; punti.push([vai(u, 150, 930), vai(u * u * (3 - 2 * u), y0, y1)]); }
      const z = punti[40];
      p.scritta(d.titolo, 540, 110, 84);
      p.scritta(formatta(vai(k, d.da, d.a), dec) + (d.unita ? ' ' + d.unita : ''), 540, 320, 150);
      p.rettangolo(130, 1010, 820, 10, '#4a4e57', 5);
      if (k > 0.02) p.linea(punti, '#ff5a1f', 26);
      p.cerchio(z[0], z[1], 34, '#ff5a1f');
      p.scritta('prima', 170, 1080, 52, '#9aa0a8');
      p.scritta('dopo', 910, 1080, 52, '#9aa0a8');
    }
    """, .percento: """
    // Un anello che si riempie fino alla percentuale giusta, col numero in mezzo.
    function disegna(p, t, d) {
      const k = sali(t, 0.05, 0.9), q = Math.min(100, Math.max(0, d.percento));
      p.scritta(d.titolo, 540, 110, 84);
      p.anello(540, 660, 360, 1, '#4a4e57', 90);
      p.anello(540, 660, 360, Math.max(0.01, q / 100 * k), '#ff5a1f', 90);
      p.scritta(formatta(q * k, Number.isInteger(q) ? 0 : 1) + '%', 540, 670, 210);
    }
    """, .sequenza: """
    // I passi compaiono uno alla volta, dall'alto in basso; quello di adesso e' del colore del video.
    function disegna(p, t, d) {
      const n = d.passi.length, passo = 940 / n, ora = Math.min(n - 1, Math.floor(t * n));
      p.scritta(d.titolo, 540, 110, 84);
      for (let i = 0; i < n; i++) {
        const k = i === 0 ? 1 : sali(t, i / n - 0.04, i / n + 0.08); if (k <= 0.01) continue;
        const y = 210 + passo * (i + 0.42), c = i === ora ? '#ff5a1f' : '#9aa0a8';
        p.cerchio(170, y, 66 * k, c);
        if (k > 0.5) { p.scritta(String(i + 1), 170, y, 72); p.scritta(d.passi[i], 280, y, Math.min(76, Math.max(48, 1300 / d.passi[i].length)), '#ffffff', 'sinistra'); }
        if (i < n - 1) { const q = sali(t, (i + 0.6) / n, (i + 1) / n); if (q > 0.05) p.rettangolo(163, y + 78, 14, (passo - 156) * q, '#4a4e57', 7); }
      }
    }
    """]
}
