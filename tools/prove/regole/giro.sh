#!/bin/bash
# Le regole dentro il giro degli Short: Agents/Giro compilato sopra l'app di chat/app.sh. $1 = cartella di lavoro, $2 = cartella dell'app.
set -e
cd "$(dirname "$0")/../../.."; O=$1; APP=$2; mkdir -p $O/giro
for f in CanaliAI/Agents/Giro/*.swift; do { cat "$f"; echo; } | awk '/^import Foundation/&&!d{print; print "@testable import App"; d=1; next} {print}' > $O/giro/$(basename $f); done
for f in CanaliAI/Render/{SpeechEngine,AudioMaster,MusicEngine,SFXEngine,AudioPipeline}.swift; do { echo "@testable import App"; cat $f; } > $O/giro/$(basename $f); done
{ echo 'import Foundation'; echo '@testable import App'; awk '/^extension RegoleVive \{/{s=1} s{print}' CanaliAI/Store/AppStore+Giro.swift; } > $O/giro/Collega.swift
${SWC:-swiftc} -swift-version 5 -I $APP -L $APP -lApp -lFintoCombine -lFintoSwiftUI -parse-as-library -module-name ProvaGiro -o $O/provagiro $O/giro/*.swift tools/prove/regole/giro.swift 2>&1 | grep -E "error" || true
$O/provagiro
