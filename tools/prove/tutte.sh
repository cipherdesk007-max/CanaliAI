#!/bin/bash
# Tutte le prove della logica in Swift, una alla volta (senza telefono e senza rete). Su Linux: SWC="percorso/swiftc ..." tools/prove/tutte.sh
cd "$(dirname "$0")/../.."; SWC="${SWC:-swiftc} -swift-version 5"
# il disco del Mac non distingue le maiuscole: Schema.swift e schema.swift scriverebbero lo stesso file .o. Tutto insieme, un file solo
[ "$(uname)" = Darwin ] && SWC+=" -wmo"
export SWC SWIFTC="$SWC"
# SOLO="fresco giro/prova" = solo quelle, per dividere il lavoro; APP=cartella = la chat gia' compilata
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; male=(); fatte=" "
giro() { local n=$1; shift; [[ -n $SOLO && " $SOLO " != *" $n "* ]] && return; fatte+="$n "; echo "== $n"; if "$@" > "$T/uscita" 2>&1; then tail -1 "$T/uscita"; else male+=("$n"); grep -E "error:|^ *NO |^KO" "$T/uscita" | head -20; tail -5 "$T/uscita"; fi; }
sola() { local s=() d=(); for a in "$@"; do [[ $a == *.swift ]] && s+=("$a") || d+=("$a"); done; $SWC "${s[@]}" -o "$T/sola" && "$T/sola" "${d[@]}"; }
giro modelli sola CanaliAI/Agents/ModelTier.swift CanaliAI/Agents/AINostra.swift tools/prove/main.swift
giro fresco env HOME="$T" CFFIXED_USER_HOME="$T" bash -c "\$SWC CanaliAI/Agents/{ModelTier,FastGeneration,LLMEngine}.swift CanaliAI/Store/{Ritmo,RitmoVivo,DiarioCalore,PrimoPiano,PermessoGPU}.swift training/distill/Sources/distill/Platform.swift tools/prove/fresco/main.swift -o $T/fresco && $T/fresco"
giro browser sola CanaliAI/Agents/{BrowserPilot,BrowserCompiti,Iniezioni}.swift tools/prove/browser/{main,ostili,misurate}.swift tools/prove/misurate
giro pausa sola CanaliAI/Agents/{BrowserPilot,BrowserCompiti,Iniezioni,BrowserPausa}.swift tools/prove/pausa/main.swift
giro memoria sola CanaliAI/Agents/Curatore.swift tools/prove/memoria/main.swift
giro pulizia sola CanaliAI/Store/StorageCleaner.swift tools/prove/pulizia/main.swift
giro specchio bash tools/prove/specchio/prova.sh
giro pittore-modello sola CanaliAI/Agents/Pittore/SegnoChiusura.swift CanaliAI/Store/{ScaricoModello,PittoreModello,StorageCleaner}.swift tools/prove/pittore-modello/main.swift CanaliAI/Store
giro scultore-modello sola CanaliAI/Store/{ScaricoModello,PittoreModello,ScultoreModello,StorageCleaner}.swift tools/prove/scultore-modello/main.swift CanaliAI/Resources/Licenze-disegno
giro scarica-tutto sola CanaliAI/Store/ScaricaTutto.swift tools/prove/scarica-tutto/main.swift
giro scultore-macchie sola CanaliAI/Agents/Scultore3D/{ScultoreMacchie,ScultoreFoto}.swift tools/prove/scultore-macchie/main.swift
giro adattatori env HOME="$T/prova-adattatori" CFFIXED_USER_HOME="$T/prova-adattatori" bash -c "mkdir -p $T/prova-adattatori; \$SWC CanaliAI/Agents/ModelTier.swift CanaliAI/Agents/AINostra.swift CanaliAI/Store/{StorageCleaner,ModelloIncluso,AdapterStore}.swift tools/prove/adattatori/main.swift -o $T/adattatori && $T/adattatori"
giro aggiornamento bash tools/prove/aggiornamento/prova.sh
giro inclusi bash tools/prove/inclusi/prova.sh
giro primo-piano sola CanaliAI/Store/{PrimoPiano,PermessoGPU,VitaApp}.swift tools/prove/primo-piano/main.swift
giro finestrella sola CanaliAI/Store/{PrimoPiano,PermessoGPU,FinestrellaLogica}.swift tools/prove/finestrella/main.swift
giro animatico sola CanaliAI/Render/Animatico.swift tools/prove/animatico/main.swift tools/prove/giro/contratto
giro insieme bash tools/prove/insieme/prova.sh
# la chat vera e tutto quello che comanda, compilati una volta sola e provati da cinque parti
mkdir "$T/app"; giro app bash tools/prove/chat/app.sh "$T/app"
[ -f "$T/app/libApp.a" ] && export APP="$T/app"
for p in chat/prova.sh giro/prova.sh regole/prova.sh impara/prova.sh sapere/prova.sh link/prova.sh manager/run.sh manager/chat.sh canale/prova.sh immagine-web/prova.sh caricamenti/prova.sh fonti/prova.sh sottofondo/prova.sh lingue/run.sh youtube/run.sh tendenze/prova.sh istruisci/prova.sh; do giro "${p%.sh}" bash tools/prove/$p; done
giro numeri sola CanaliAI/Agents/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,ChatBrain,Storie,Racconti,Curatore,WebFinder,LinkReader}.swift CanaliAI/Agents/Fonti/*.swift CanaliAI/Models/{Models,Duello,ImmagineVera}.swift CanaliAI/Voice/VoiceDisclosure.swift training/distill/Sources/distill/Platform.swift tools/prove/numeri/main.swift tools/prove/numeri/scambi.json
giro guarda bash tools/prove/guarda/prova.sh
# le pagine vogliono Playwright: dove manca (il Mac di GitHub) si salta e si dice
if [ -d "${PLAYWRIGHT:-/opt/node-tools/node_modules/playwright}" ]; then
giro pagina node tools/prove/pagina/prova.js
giro sapere/pagina node tools/prove/sapere/pagina.js
else fatte+="pagina sapere/pagina "; echo "pagina, sapere/pagina: SALTATE (manca Playwright)"; fi
giro scena-nuova bash tools/prove/scena-nuova/prova.sh
giro rilievo bash tools/prove/scena-nuova/prova.sh rilievo "$T/rilievo"
giro consegna bash tools/prove/consegna/prova.sh
# dalla frase in chat al file MP4: dove manca qualcosa dice SALTATA e che cosa manca
giro intero bash tools/prove/intero/prova.sh
giro laboratorio bash tools/prove/laboratorio/prova.sh
giro telefono bash tools/telefono/copione.sh
giro storie bash tools/tests/storie/run.sh
giro agenti bash tools/tests/run_agents.sh
# un nome sbagliato in SOLO non deve sembrare una prova riuscita
for n in $SOLO; do [[ $fatte == *" $n "* ]] || male+=("$n: non esiste, non ho provato niente"); done
[ ${#male[@]} = 0 ] && echo "TUTTE LE PROVE RIUSCITE" || { echo "FALLITE: ${male[*]}"; exit 1; }
