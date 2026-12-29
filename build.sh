#!/bin/zsh
# Builds "Complete Plan.app". Usage: ./build.sh [version]   or   ./build.sh test OUTPUT_DIR [version]
set -e
cd "${0:A:h}"
flags=(); extra=(); id=local.complete-plan; out=build
if [[ $1 == test ]]; then flags=(-D TESTHOOKS); extra=(Tests/TestHooks.swift); id=local.complete-plan.test; out=$2; shift 2; fi
version=${1:-1.0}
app="$out/Complete Plan.app"; work=$(mktemp -d)
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
# The icon is only redrawn when icon.swift changes, and it builds alongside the app.
if [[ ! -f Resources/App.icns || icon.swift -nt Resources/App.icns ]]; then
  ( swiftc icon.swift -o $work/icon && $work/icon $work/App.iconset && iconutil -c icns $work/App.iconset -o Resources/App.icns ) &
fi
opt=(-O); [[ -n $flags ]] && opt=(-Onone)
DEVELOPER_DIR=/Library/Developer/CommandLineTools swiftc $opt -parse-as-library -target arm64-apple-macos13.0 $flags Sources/*.swift Shared/*.swift $extra -o "$app/Contents/MacOS/CompletePlan" 2>$work/log || { grep error $work/log; exit 1; }
wait
cp Resources/App.icns "$app/Contents/Resources/"
cp Resources/plan.json "$app/Contents/Resources/"
[[ -f Shared/runs.json ]] && cp Shared/runs.json "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Complete Plan</string><key>CFBundleDisplayName</key><string>Complete Plan</string>
<key>CFBundleIdentifier</key><string>$id</string><key>CFBundleExecutable</key><string>CompletePlan</string>
<key>CFBundleIconFile</key><string>App</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string><key>CFBundleVersion</key><string>$version</string>
<key>NSLocalNetworkUsageDescription</key><string>Syncs with your iPhone over your own Wi-Fi.</string><key>NSBonjourServices</key><array><string>_completeplan._tcp</string></array>
<key>LSMinimumSystemVersion</key><string>13.0</string><key>NSHighResolutionCapable</key><true/>
<key>LSApplicationCategoryType</key><string>public.app-category.healthcare-fitness</string>
</dict></plist>
P
codesign --force --sign - "$app"; rm -rf $work
echo "Built $app ($version)"
