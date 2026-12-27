#!/bin/bash
# Crea CanaliAI.ipa firmato con il tuo Team (per installarlo con Apple Configurator, Sideloadly o AltStore).
# Per l'uso normale basta premere ▶ in Xcode: questo script serve solo se vuoi proprio il file .ipa.
set -e
cd "$(dirname "$0")"
[ -f Local.xcconfig ] || ./setup.sh
XCODEV=$(xcodebuild -version | head -1 | awk '{print $2}')
XV=$(echo "$XCODEV" | cut -d. -f1); XM=$(echo "$XCODEV." | cut -d. -f2)
if [ "${XV:-0}" -eq 26 ] && [ "${XM:-0}" -lt 4 ]; then echo "Hai Xcode $XCODEV: aggiorna Xcode almeno alla 26.4, poi rilancia ./build-ipa.sh"; exit 1; fi
if [ "${XV:-0}" -lt 26 ]; then xcodegen generate --spec project-lite.yml >/dev/null; else
  rm -rf CanaliAI/Resources/AdattatoreIncluso   # lo generavano le versioni di prima: non va piu' nell'app
  ./tools/voce_inclusa.sh
  xcodegen generate >/dev/null
fi
TEAM=$(grep DEVELOPMENT_TEAM Local.xcconfig | cut -d= -f2 | tr -d ' ')
[ -n "$TEAM" ] || { echo "Imposta DEVELOPMENT_TEAM in Local.xcconfig (vedi setup.sh)"; exit 1; }
rm -rf build/CanaliAI.xcarchive build/ipa
xcodebuild -project CanaliAI.xcodeproj -scheme CanaliAI -configuration Release \
  -destination 'generic/platform=iOS' -archivePath build/CanaliAI.xcarchive \
  -allowProvisioningUpdates -skipMacroValidation archive
cat > build/ExportOptions.plist <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>debugging</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>automatic</string>
</dict></plist>
PL
xcodebuild -exportArchive -archivePath build/CanaliAI.xcarchive -exportPath build/ipa \
  -exportOptionsPlist build/ExportOptions.plist -allowProvisioningUpdates
echo "IPA pronto: $(pwd)/build/ipa/CanaliAI.ipa"
open build/ipa
