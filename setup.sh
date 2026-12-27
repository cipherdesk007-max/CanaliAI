#!/bin/bash
# CanaliAI: prepara e apre il progetto su Mac.  Uso:  ./setup.sh
set -e
cd "$(dirname "$0")"

echo "== YT Manager AI · preparazione progetto =="
DEV=$(xcode-select -p 2>/dev/null || true)
if [ ! -d "$DEV/Platforms/iPhoneOS.platform" ]; then
  XCODE=$(ls -d /Applications/Xcode*.app 2>/dev/null | sort | tail -1)
  if [ -n "$XCODE" ]; then
    echo "Xcode c'e' ($XCODE) ma il Terminale usa: ${DEV:-niente}"
    echo "Lo imposto ora (chiede la password del Mac)..."
    sudo xcode-select -s "$XCODE/Contents/Developer"
    sudo xcodebuild -license accept
    xcodebuild -runFirstLaunch
  else
    echo "Xcode non e' installato."
    echo "  1. Installa Xcode dall'App Store (gratis, ~15 GB): https://apps.apple.com/app/xcode/id497799835"
    echo "  2. Aprilo una volta e lascia che installi i componenti."
    echo "  3. Rilancia ./setup.sh"
    open "macappstore://apps.apple.com/app/xcode/id497799835" 2>/dev/null || true
    exit 1
  fi
fi
XCODEV=$(xcodebuild -version | head -1 | awk '{print $2}')
XV=$(echo "$XCODEV" | cut -d. -f1); XM=$(echo "$XCODEV." | cut -d. -f2)
SPEC=project.yml
if [ "${XV:-0}" -lt 16 ]; then
  echo "Hai Xcode $XV: serve almeno Xcode 16 (macOS 15) per la versione lite, o Xcode 26.4 per quella completa."; exit 1
elif [ "${XV:-0}" -eq 26 ] && [ "${XM:-0}" -lt 4 ]; then
  # MLX (project.yml) chiede gli strumenti Swift 6.3: meglio dirlo adesso che dopo aver scaricato 400 MB
  echo "Hai Xcode $XCODEV: aggiorna Xcode almeno alla 26.4 (App Store), poi rilancia ./setup.sh"; exit 1
elif [ "${XV:-0}" -lt 26 ]; then
  SPEC=project-lite.yml
  echo "Xcode $XV: preparo la VERSIONE LITE (senza MLX)."
  echo "  E' senza AI: capisce solo i comandi semplici."
  echo "  Per la versione completa serve Xcode 26.4 o piu' nuovo oppure la compilazione su GitHub Actions."
fi
if ! command -v xcodegen >/dev/null; then
  if ! command -v brew >/dev/null; then
    echo "Installo Homebrew (serve per XcodeGen)..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    eval "$(/opt/homebrew/bin/brew shellenv 2>/dev/null || /usr/local/bin/brew shellenv)"
  fi
  brew install xcodegen
fi

if [ ! -f Local.xcconfig ]; then
  echo
  echo "Team ID Apple: in Xcode > Settings > Accounts aggiungi il tuo Apple ID,"
  echo "poi clicca il team: il Team ID e' il codice di 10 caratteri (es. AB12CD34EF)."
  echo "Lascialo vuoto se preferisci sceglierlo dopo in Xcode (Signing & Capabilities)."
  read -r -p "Team ID: " TEAM
  read -r -p "Hai l'Apple Developer Program a pagamento (99 EUR/anno)? [s/N]: " PAID
  # Un bundle ID deve essere unico in tutto l'App Store: aggiungiamo un suffisso casuale.
  SUFFIX=$(LC_ALL=C tr -dc 'a-z0-9' </dev/urandom | head -c 6)
  BUNDLE="com.canaliai.app.$SUFFIX"
  cat > Local.xcconfig <<CFG
// Generato da setup.sh: impostazioni personali, non condividerle.
DEVELOPMENT_TEAM = $TEAM
PRODUCT_BUNDLE_IDENTIFIER = $BUNDLE
CFG
  if [[ "$PAID" =~ ^[sSyY] ]]; then
    # piu' memoria per i modelli da 8B; con l'Apple ID gratuito questa capacita' non e' permessa
    echo "CODE_SIGN_ENTITLEMENTS = CanaliAI/CanaliAI-paid.entitlements" >> Local.xcconfig
  fi
  echo "Bundle ID: $BUNDLE"
fi
BUNDLE=$(grep PRODUCT_BUNDLE_IDENTIFIER Local.xcconfig | cut -d= -f2 | tr -d ' ')

rm -rf CanaliAI/Resources/AdattatoreIncluso   # lo generavano le versioni di prima: non va piu' nell'app
# la voce naturale (400 MB, si scarica qui una volta sola) va dentro l'app: la versione lite non la usa
if [ "$SPEC" = project.yml ]; then
  ./tools/voce_inclusa.sh
fi
xcodegen generate --spec "$SPEC"
if [ "$SPEC" = project.yml ]; then
  echo "Scarico i pacchetti Swift (MLX, Hugging Face): la prima volta qualche minuto..."
  xcodebuild -resolvePackageDependencies -project CanaliAI.xcodeproj -scheme CanaliAI >/dev/null
fi

cat <<MSG

Fatto. Ora:
  1. Collega l'iPhone col cavo, sbloccalo e accetta "Autorizza questo computer".
  2. Sull'iPhone: Impostazioni > Privacy e sicurezza > Modalita' sviluppatore > attiva (si riavvia).
  3. In Xcode scegli il tuo iPhone in alto e premi ▶ (Cmd+R).
     Se Xcode chiede di fidarsi della macro "MLXHuggingFace", clicca "Trust & Enable".
  4. Al primo avvio, sull'iPhone: Impostazioni > Generali > VPN e gestione dispositivi > autorizza il tuo Apple ID.

Per YouTube, in Google Cloud crea un ID client OAuth di tipo iOS con questo bundle ID:
  $BUNDLE

MSG
open CanaliAI.xcodeproj
