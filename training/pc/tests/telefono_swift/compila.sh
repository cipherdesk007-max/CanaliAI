#!/bin/bash
# Compila "telefono-finto" con il codice vero dell'app. Serve swiftc (Mac con Xcode, o Swift per Linux). Uso: compila.sh uscita
set -e
QUI="$(cd "$(dirname "$0")" && pwd)"; A="$QUI/../../../../CanaliAI"
${SWIFTC:-swiftc} -swift-version 5 -O "$QUI/main.swift" "$A/Store/MacProtocollo.swift" "$A/Models/Models.swift" "$A/Models/Duello.swift" "$A/Models/ImmagineVera.swift" "$A/Agents/Curatore.swift" "$A/Agents/RuleBook.swift" "$A/Agents/ScriptParser.swift" "$A/Agents/LLMEngine.swift" "$QUI/../../../distill/Sources/distill/Platform.swift" \
  "$A/Store/CodaMac.swift" "$A/Render/AudioMaster.swift" "$A/Render/MusicEngine.swift" "$A/Render/SFXEngine.swift" "$A/Render/SpeechEngine.swift" "$A/Render/AudioPipeline.swift" "$A/Voice/ItalianTextNormalizer.swift" -o "$1"
