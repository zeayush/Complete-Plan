#!/bin/zsh
# Builds the iPhone app and installs it on your paired iPhone, by cable or over the same Wi-Fi.
# "--fresh" asks Apple for a new 7-day permission instead of reusing the current one.
set -e
cd "${0:A:h}"; export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
work="$HOME/Library/Caches/Complete Plan phone build"; mkdir -p "$work"
team=$(defaults export com.apple.dt.Xcode - | /usr/bin/python3 -c 'import plistlib,sys
t=[x["teamID"] for l in plistlib.loads(sys.stdin.buffer.read()).get("IDEProvisioningTeamByIdentifier",{}).values() for x in l]; print(t[0] if t else "")')
[[ -n $team ]] || { echo "Sign in to Xcode first: Settings > Apple Accounts."; exit 2; }
xcrun devicectl list devices --json-output "$work/devices.json" >/dev/null 2>&1 || true
phone=$(/usr/bin/python3 - "$work/devices.json" <<'P'
import json,sys
for d in json.load(open(sys.argv[1]))["result"]["devices"]:
    h,c=d["hardwareProperties"],d["connectionProperties"]
    if h.get("reality")=="physical" and h.get("deviceType")=="iPhone" and c.get("pairingState")=="paired" and c.get("tunnelState")!="unavailable": print(h["udid"], d["deviceProperties"].get("developerModeStatus")); break
P
)
[[ -n $phone ]] || { echo "Your iPhone wasn't found. Unlock it, and connect it by cable or to the same Wi-Fi."; exit 3; }
[[ $phone == *disabled ]] && { echo "Turn on Developer Mode on the iPhone: Settings > Privacy & Security > Developer Mode."; exit 3; }
phone=${phone%% *}
app="$work/build/Build/Products/Release-iphoneos/Complete Plan.app"; id=$(sed -nE 's/.*PRODUCT_BUNDLE_IDENTIFIER = ([^;]+);.*/\1/p' "Complete Plan.xcodeproj/project.pbxproj" | head -1)
if [[ $1 == --fresh ]]; then   # sets aside this app's own permission files, so Xcode fetches a new one
  mkdir -p "$work/old"
  for p in "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"/*.mobileprovision(N); do
    [[ $(security cms -D -i "$p" 2>/dev/null | plutil -extract Entitlements.application-identifier raw - 2>/dev/null) == *.$id ]] && mv "$p" "$work/old/"
  done
fi
xcodebuild -project "Complete Plan.xcodeproj" -scheme "Complete Plan" -configuration Release -destination "id=$phone" -destination-timeout 600 -derivedDataPath "$work/build" \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration DEVELOPMENT_TEAM=$team build > "$work/log.txt" 2>&1 || { echo "The build failed:"; grep -E "error:" "$work/log.txt" | sort -u | head -8; exit 4; }
xcrun devicectl device install app --device "$phone" "$app" > "$work/install.txt" 2>&1 || { echo "The install failed:"; tail -8 "$work/install.txt"; exit 5; }
ends=$(security cms -D -i "$app/embedded.mobileprovision" 2>/dev/null | plutil -extract ExpirationDate raw -)
until=$(date -j -u -f "%Y-%m-%dT%H:%M:%SZ" "$ends" +%s); echo $until > "$work/expires.txt"
echo "Installed on your iPhone. It opens until $(date -r $until '+%a %d %b, %H:%M')."
