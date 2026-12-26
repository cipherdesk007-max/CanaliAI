#!/bin/bash
# Quanto lavoro chiede l'app al modello: conta.sh COMMIT_DI_PRIMA   (senza commit: solo adesso). Con CHAT=1 anche i messaggi di chat (lento).
# SWC = il comando swiftc; TOKENIZER = tokenizer.json di Qwen3.5 e PYTHON = un python col pacchetto tokenizers (se no i token sono stimati).
set -e
QUI=$(cd "$(dirname "$0")" && pwd); QUA=$(cd "$QUI/../../.." && pwd); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# la catena simulata deve essere quella vera: stesso ordine di chiamate della squadra in AppStore.createProject
vera=$(awk '/func createProject\(/{s=1} s{print} s&&/^    }$/{exit}' "$QUA/CanaliAI/Store/AppStore.swift" | grep -oE 'team\.[a-z][A-Za-z]*\(' | grep -v researcher | tr -d '\n')
detta='team.ideas(team.outliner(team.chapterWriter(team.direct(team.screenwriter(team.critic(team.ritocca(team.director(team.qa(team.copertinista('
[ "$vera" = "$detta" ] || { echo "createProject e' cambiata, aggiorna conta/main.swift: $vera"; exit 1; }
conta() { # cartella nome opzioni
  local A=$1/CanaliAI
  ${SWC:-swiftc} -swift-version 5 $3 $A/Agents/{Agents,RuleBook,ScriptParser,LookPicker,LLMEngine,Research,Grounding,ScheduleStudy,Curatore,WebFinder,LinkReader,TestoCopertina,Traduttore}.swift $A/Agents/Fonti/*.swift \
    $A/Models/{Models,Duello,ImmagineVera}.swift $A/Store/{Diario,Sottotitoli}.swift $A/Render/{AudioPipeline,AudioMaster,MusicEngine,SFXEngine,SpeechEngine,Doppiaggio}.swift $A/Voice/{VoiceDisclosure,ItalianTextNormalizer}.swift \
    $1/training/distill/Sources/distill/Platform.swift $QUI/conta/{main,finto}.swift -o $T/$2 && $T/$2 $T/$2.json
  [ -z "$CHAT" ] || bash $QUI/conta/chat.sh $1 $T/$2-chat.json
}
f=()
if [ -n "$1" ]; then mkdir $T/base; git -C "$QUA" archive "$1" | tar x -C $T/base; conta $T/base prima "-D PRIMA"; f+=(prima); fi
conta "$QUA" dopo ""; f+=(dopo)
${PYTHON:-python3} $QUI/conta.py $(for x in "${f[@]}"; do echo $T/$x.json; done)
[ -z "$CHAT" ] || ${PYTHON:-python3} $QUI/conta.py -chat $(for x in "${f[@]}"; do echo $T/$x-chat.json; done)
