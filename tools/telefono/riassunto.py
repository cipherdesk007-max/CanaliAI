#!/usr/bin/env python3
"""Riassunto della prova sul telefono simulato, per la pagina di GitHub. Esce con 1 se qualcosa non va o non e' stato provato."""
import glob, os, sys

ATTESI = ["Aggiornamento con i dati vecchi", "Dati dopo l'aggiornamento", "Primo avvio", "Schermata Canali", "Guida YouTube", "Impostazioni di un canale", "Schermata Video", "Schermata Agenti",
          "Schermata Impostazioni", "Chip e prestazioni", "Versione 3.0", "Mappamondo apre il browser", "Browser si chiude",
          "Freccia che legge una pagina", "Chat: stato", "Chat: aiuto", "Chat: suggerimento toccato", "Chat: messaggio lungo", "Domanda: voce coi tasti", "Domanda: vai avanti coi tasti", "Video completo",
          "Video pronto nell'editor", "App dietro e riaperta", "Finestrella: si apre da sola", "Finestrella: tasto Riduci", "Prova la finestrella", "Chiusa a meta' e riaperta", "Short spiegato: scheda", "Short spiegato: video", "Schema: scheda", "Rifallo meglio", "Pulisci tutto, scritto in chat", "Video mai pubblicati: Tienili",
          "Durata", "Risoluzione", "Audio", "Fotogrammi non neri", "Fotogrammi diversi",
          "Spiegato: Durata", "Spiegato: Risoluzione", "Spiegato: Audio", "Spiegato: Fotogrammi non neri", "Spiegato: Fotogrammi diversi"]

def riassunto(dir_, esito=""):
    """esito: come GitHub ha visto il passo Prova (success, failure, cancelled, skipped); vuoto = non si sa."""
    righe = []
    f = os.path.join(dir_, "esiti.tsv")
    if os.path.exists(f):
        for r in open(f, encoding="utf-8", errors="replace"):
            c = (r.rstrip("\n").split("\t") + [""] * 4)[:4]
            righe.append(c)
    fatti = {c[1] for c in righe if c[0] in ("OK", "NO")}
    righe += [["SALTATO", n, "mai arrivato in fondo", "0"] for n in ATTESI if n not in fatti]
    crash = [os.path.basename(p) for p in sorted(glob.glob(os.path.join(dir_, "crash", "*"))) if os.path.basename(p).startswith("CanaliAI")]
    if crash: righe.append(["NO", "Chiusure improvvise", ", ".join(crash), "0"])
    if esito in ("failure", "cancelled"):   # skipped = non compila: i passi sono gia' SALTATO
        log = os.path.join(dir_, "prova.log")
        # "file.swift:12: error: -[Prova test] : motivo" -> "motivo"
        perche = [r.split("error:", 1)[1].split("] : ", 1)[-1].strip() for r in open(log, encoding="utf-8", errors="replace")
                  if "error:" in r and not r.startswith("ESITO")] if os.path.exists(log) else []
        righe.append(["NO", "Esito di XCTest", (f"{esito}: " + "; ".join(dict.fromkeys(perche)))[:900] if perche else f"{esito}, senza spiegazioni in prova.log", "0"])
    errori = os.path.join(dir_, "errori-compilazione.txt")
    compila = open(errori, encoding="utf-8", errors="replace").read().strip() if os.path.exists(errori) else ""
    male = [c for c in righe if c[0] in ("NO", "SALTATO")]
    ok = sum(c[0] == "OK" for c in righe)
    tel = os.path.join(dir_, "telefono.txt")
    out = ["## Prova sul telefono simulato: " + ("tutto a posto" if not male and not compila else "ci sono problemi"), "",
           open(tel, encoding="utf-8").read().strip() if os.path.exists(tel) else "", "",
           f"{ok} passi riusciti, {len(male)} no.", "", "| Esito | Passo | Cosa e' successo | Secondi |", "|---|---|---|---|"]
    out += ["| {} | {} | {} | {} |".format(*(x.replace("|", "/") for x in c)) for c in righe]
    if compila: out += ["", "### Errori di compilazione", "```", compila[:5000], "```"]
    out += ["", "Schermate, video, fotogrammi e registro sono negli artefatti (prova-telefono).", "",
            "Il simulatore NON prova: il modello AI (MLX) sul chip vero, la voce naturale, la memoria concessa da iOS, il calore, "
            "LiveContainer, il cavo USB e la pubblicazione su YouTube."]
    return "\n".join(out) + "\n", bool(male or compila)

if __name__ == "__main__":
    testo, male = riassunto(sys.argv[1], os.environ.get("ESITO", ""))
    print(testo)
    p = os.environ.get("GITHUB_STEP_SUMMARY")
    if p: open(p, "a", encoding="utf-8").write(testo)
    sys.exit(1 if male else 0)
