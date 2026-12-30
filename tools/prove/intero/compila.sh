#!/bin/bash
# compila.sh USCITA APP: i due programmi della prova intera. APP = la chat gia' compilata (tools/prove/chat/app.sh). SWC = il comando swiftc.
# I pezzi dell'app stanno in una libreria a parte (Pezzi): se in USCITA c'e' gia' si riusa, e cambiare la prova costa pochi secondi.
set -e
cd "$(dirname "$0")/../../.."; A=CanaliAI; I=tools/prove/intero; O=$1; S="${SWC:-swiftc} -swift-version 5"
mkdir -p "$O/c" "$O/p"; cp $I/chat.swift "$O/c/main.swift"; cp $I/percorso.swift "$O/p/main.swift"
# la domanda "va alla strada nuova?" sta in un file che su Linux non si compila: si prende la sua riga
{ echo '@testable import App'; echo 'extension Indicazioni {'; grep 'var alGiroNuovo: Bool { (30' "$A/Store/AppStore+Giro.swift"; echo '}'; } > "$O/c/strada.swift"
$S -I "$2" -L "$2" -lApp -lFintoCombine -lFintoSwiftUI -o "$O/chat" "$O/c/main.swift" "$O/c/strada.swift" $I/registrato.swift
[ -f "$O/libPezzi.a" ] || $S -emit-module -emit-library -static -parse-as-library -enable-testing -module-name Pezzi -emit-module-path "$O/Pezzi.swiftmodule" -o "$O/libPezzi.a" \
  $A/Agents/Giro/*.swift $A/Agents/{FonteMandata,CopioneMio,CopioneScene,Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,ChatBrain,Storie,Racconti,Curatore,WebFinder,LinkReader,ModelTier}.swift \
  $A/Agents/Fonti/*.swift $A/Agents/Immagini/*.swift $A/Models/{Models,Duello,ImmagineVera}.swift $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift $A/Render/{SpeechEngine,AudioMaster,MusicEngine,SFXEngine,AudioPipeline,ProvaUguali}.swift \
  $A/Store/{Direttore,LavoriInsieme,CodaMac,MacProtocollo}.swift training/distill/Sources/distill/Platform.swift
$S -I "$O" -L "$O" -lPezzi -o "$O/percorso" "$O/p/main.swift" $I/{limiti,registrato}.swift
