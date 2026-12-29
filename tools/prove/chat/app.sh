#!/bin/bash
# Prepara in $1 la chat vera (con lavori su YouTube, piano, gestione e autopilota) attorno ad app, browser e modello finti.
# La usano chat/prova.sh, link/prova.sh e manager/chat.sh: tutte.sh la compila una volta sola (APP=cartella). SWC = il comando swiftc.
set -e
cd "$(dirname "$0")/../../.."; O=$1; F=tools/prove/chat/finti; A=CanaliAI; S="${SWC:-swiftc} -swift-version 5"
[ -f "$O/libApp.a" ] && [ -f "$O/App.swiftmodule" ] && exit 0      # la libreria senza il suo modulo (cartella pulita a meta') non serve a nessuno: si rifa'
# Su Mac Foundation importa il vero Combine: con un modulo finto dello stesso nome si crea un giro (e -module-alias non basta).
# Quindi i finti hanno nomi nostri, e nelle copie dei sorgenti si cambiano solo gli import.
mkdir -p $O/src
copia() { for f in "$@"; do sed -E 's/^((@_exported )?import )(SwiftUI|Combine)$/\1Finto\3/; s/canImport\((SwiftUI|Combine)\)/canImport(Finto\1)/' "$f" > "$O/src/$(basename "$f")"; done; }
# Su Mac il vero Combine si vede comunque attraverso Foundation: un import con il nome preciso vince sull'altro.
precisi() { [ "$(uname)" = Darwin ] || return 0; grep -lE '^import Finto(SwiftUI|Combine)$' "$O"/src/*.swift | while read -r f; do sed '1,/^import Finto/s/^import Finto.*/&; import protocol FintoSwiftUI.ObservableObject; import struct FintoSwiftUI.Published; import class FintoSwiftUI.AnyCancellable/' "$f" > "$f.x" && mv "$f.x" "$f"; done; }
for m in SwiftUI Combine; do copia $F/$m.swift; $S -emit-module -emit-library -static -parse-as-library -module-name Finto$m -I $O -emit-module-path $O/Finto$m.swiftmodule -o $O/libFinto$m.a $O/src/$m.swift; rm $O/src/$m.swift; done
# gli indirizzi fissi di YouTubeAPI vanno al server finto
sed 's#"https://www.googleapis.com/#"\\(YouTubeExtra.base)/#' $A/YouTube/YouTubeAPI.swift > $O/YouTubeAPI.swift
# le funzioni vere di AppStore, tolte dai file che non si compilano su Linux
funz() { awk -v f="    $2" 'index($0,f)==1{s=1} s{print} s&&(/^    }$/||(index($0,f)==1&&/}$/)){exit}' "$1"; }
{ echo 'import Foundation'; echo '@MainActor extension AppStore {'; echo '    static var inCorso: Set<UUID> = []'; echo '    var quotaSottotitoli: Date? { get { nil } set {} }'
  for f in 'func caricaDaSolo' 'func uploadPending' 'func refreshStats' 'func runAutopilot' 'func stopAutopilot'; do funz $A/Store/AppStore.swift "$f"; done | sed 's/func runAutopilot(/func runAutopilotVero(/'
  for f in 'func modifica' 'func finisciPubblicazione' 'private func tolta'; do funz "$A/Store/AppStore+Extra.swift" "$f"; done
  echo '}'; } > $O/Vere.swift
copia $F/App.swift $A/Store/{Archivio,StorageCleaner,Migrazione,Cartella,ChatStore,RulesStore,RegoleChat,AppStore+Regole,AppStore+Tendenze,ChatCoda,ChatGestione,Gestione,Conversazioni,ChatMediaActions,LavoriStore,Sottotitoli,Diario,MediaScena,MemoriaCanale,StorieStore,UscitaChat,RifaiStore,IstruzioniChat,ImmagineBrowser,NumeriStore,Raffica,ImparaStore,ImparaChat,ImparaLaboratorio,ChatCopione,ChatMigliora,ChatTasti,PulisciTutto,ComponentiStore,TutorialChat}.swift \
  $(ls $A/Agents/*.swift | grep -vE '/(AgentBrowser|BrowserPausa|MLXEngine|FastGeneration|ModelTier)\.swift') $A/Agents/Fonti/*.swift $A/Agents/Immagini/*.swift $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift \
  $A/YouTube/{YouTubeExtra,YouTubeGestione,Profilo,Quota,Pubblicazione,Originalita,RipresaCaricamento,SchedaVideo,Rifacimento,LavoriYouTube,Partner,PartnerDati,NumeriYouTube}.swift \
  $A/Models/{Models,Duello,ImmagineVera}.swift training/distill/Sources/distill/Platform.swift
# quello che legge e impara (SapereStore): browser e voce li mettono le prove
copia $A/Store/{SapereStore,SapereChat}.swift
precisi
$S -emit-module -emit-library -static -parse-as-library -enable-testing -module-name App -I $O -emit-module-path $O/App.swiftmodule -o $O/libApp.a $O/{Vere,YouTubeAPI}.swift $O/src/*.swift
echo "app compilata"
