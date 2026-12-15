#!/bin/zsh
# Compila e installa PianoTutor sull'iPhone collegato (account Apple gratuito).
# Da rilanciare ogni 7 giorni quando la firma scade.
set -e
cd "$(dirname "$0")"

# 1. Team: quello passato come TEAM=..., altrimenti il Personal Team configurato in Xcode
TEAM="${TEAM:-$(defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier 2>/dev/null \
  | grep -oE 'teamID = [A-Z0-9]{10}' | head -1 | awk '{print $3}')}"
if [[ -z "$TEAM" ]]; then
  echo "❌ Nessun team trovato: aggiungi il tuo Apple ID in Xcode → Impostazioni → Accounts."
  exit 1
fi
echo "✓ Team: $TEAM"

# 2. iPhone collegato
DEVICE=$(xcrun devicectl list devices 2>/dev/null | awk '/iPhone/ && /(available|connected)/ {for(i=1;i<=NF;i++) if($i ~ /^[0-9A-F]{8}-/) print $i}' | head -1)
if [[ -z "$DEVICE" ]]; then
  echo "❌ Nessun iPhone trovato. Collegalo, sbloccalo e tocca 'Autorizza'."
  xcrun devicectl list devices
  exit 1
fi
UDID=$(xcrun devicectl device info details --device "$DEVICE" 2>/dev/null | awk '/udid:/ {print $NF; exit}')
echo "✓ iPhone: $DEVICE ($UDID)"

# 3. Compila e firma (crea certificato e profilo da solo)
command -v xcodegen >/dev/null && xcodegen generate -q
xcodebuild -project PianoTutor.xcodeproj -scheme PianoTutor -configuration Release \
  -destination "id=$UDID" -derivedDataPath build \
  -allowProvisioningUpdates DEVELOPMENT_TEAM="$TEAM" build -quiet

# 4. Installa e avvia
APP=build/Build/Products/Release-iphoneos/PianoTutor.app
xcrun devicectl device install app --device "$DEVICE" "$APP"
xcrun devicectl device process launch --device "$DEVICE" dev.pianotutor.app7f3a \
  || echo "ℹ️  Se non si apre: Impostazioni → Generali → VPN e gestione dispositivi → autorizza lo sviluppatore, poi riapri l'app."
echo "✅ Fatto."
