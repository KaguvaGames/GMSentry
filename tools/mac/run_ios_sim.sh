#!/bin/bash
# Builds the demo with its self-test for the iOS SIMULATOR and runs it there. Never touches a real device: it makes a simulator of its own,
# "gmsentry_sim", and removes it again.     bash tools/mac/run_ios_sim.sh [work folder] [autotest|clicks]
# KIND=YYC before it makes native code.
# The pretend server must run on the same Mac (the simulator uses the Mac's network).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; N=GMSentry; B=com.kaguva.gmsentry; W="${1:-/tmp/gmsentry_ios}"; MODE="${2:-autotest}"; OUT="$W/out"; NAME=gmsentry_sim
APP="$W/$N.app"
RT=$(ls -d /Users/Shared/GameMakerStudio2/Cache/runtimes/runtime-* | sort -V | tail -1)
UF=$(dirname "$(ls -t "$HOME/Library/Application Support/GameMakerStudio2"/*/licence.plist | head -1)")
if [ -z "${NOBUILD:-}" ]; then
[ -e "$W" ] && { echo "$W is there already: give an empty place"; exit 1; }
mkdir -p "$W/proj/datafiles" "$OUT"
(cd "$ROOT/source/GMSentry_gml" && tar cf - --exclude=./extensions/GMSentry/source .) | tar xf - -C "$W/proj"
printf "$MODE=1" > "$W/proj/datafiles/demo_switches.txt"
perl -0pi -e 's/"IncludedFiles":\[/"IncludedFiles":[\n    {"\$GMIncludedFile":"","%Name":"demo_switches.txt","CopyToMask":-1,"filePath":"datafiles","name":"demo_switches.txt","resourceType":"GMIncludedFile","resourceVersion":"2.0",},/' "$W/proj/$N.yyp"
(cd "$W" && "$RT/bin/igor/osx/arm64/Igor" -j=4 "--project=$W/proj/$N.yyp" --config=Default "--rp=$RT" "--uf=$UF" "--cache=$W/cache" "--temp=$W/temp" \
    "--of=$W/bin/game.ios" "--tf=$W/bin/$N.ipa" -r=${KIND:-VM} -- ios Package > "$OUT/igor.log" 2>&1)
X="$W/bin/$N"; [ -d "$X/$N.xcodeproj" ] || { echo "NO XCODE PROJECT"; grep -i error "$OUT/igor.log" | head -20; exit 1; }
# Igor leaves Fw/ empty when it runs on the Mac itself (the IDE unzips the framework when it builds remotely)
unzip -q -o "$W/proj/extensions/GMSentry/iOSSourceFromMac/GMSentry.zip" -d "$X/Fw"
(cd "$X" && xcodebuild -jobs 4 -project "$N.xcodeproj" -scheme "$N" -configuration Release -sdk iphonesimulator -destination "generic/platform=iOS Simulator" \
    -derivedDataPath "$W/dd" CODE_SIGNING_ALLOWED=NO IPHONEOS_DEPLOYMENT_TARGET=15.0 build > "$OUT/xcodebuild.log" 2>&1)
grep -q "BUILD SUCCEEDED" "$OUT/xcodebuild.log" || { echo "XCODEBUILD FAILED"; grep -E "error:|Undefined|referenced from" "$OUT/xcodebuild.log" | sort -u | head -20; exit 1; }
cp -R "$W/dd/Build/Products/Release-iphonesimulator/$N.app" "$W/"
# GameMaker 2024.14 doesn't use UIKit scenes, and iOS 27 stops apps linked with its SDK that don't: for this test, say SDK 18
lipo -info "$APP/$N" | grep -q x86_64 && lipo -thin arm64 "$APP/$N" -output "$APP/$N.t" && mv "$APP/$N.t" "$APP/$N"
vtool -set-build-version 7 15.0 18.0 -replace -output "$APP/$N.t" "$APP/$N" 2>/dev/null && mv "$APP/$N.t" "$APP/$N"
chmod +x "$APP/$N"; codesign -f -s - --deep "$APP" 2>/dev/null; echo "build ok"
fi
RTI=$(xcrun simctl list runtimes | grep -E "^iOS " | grep -v unavailable | tail -1 | sed -E 's/.* - (com\.apple\.[^ ]+).*/\1/')
TYPE=$(xcrun simctl list devicetypes | grep -E "^iPhone 17 \(" | head -1 | sed -E 's/.*\((com\.apple\.[^)]+)\).*/\1/')
[ -n "$TYPE" ] || TYPE=$(xcrun simctl list devicetypes | grep -E "^iPhone 1[5-9] \(" | tail -1 | sed -E 's/.*\((com\.apple\.[^)]+)\).*/\1/')
U=$(xcrun simctl create "$NAME" "$TYPE" "$RTI"); trap 'xcrun simctl shutdown "$U" 2>/dev/null; xcrun simctl delete "$U" 2>/dev/null' EXIT
xcrun simctl boot "$U"; xcrun simctl bootstatus "$U" -b > /dev/null 2>&1
xcrun simctl install "$U" "$APP" || { echo "INSTALL FAILED"; exit 1; }
for i in $(seq 1 12); do
    xcrun simctl launch --console-pty "$U" "$B" > "$OUT/run_$i.log" 2>&1 &
    L=$!; S=0
    while kill -0 $L 2>/dev/null && [ $S -lt "${SECONDS_MAX:-150}" ]; do
        sleep 1; S=$((S + 1))
        [ $i = 1 ] && [ ! -s "$OUT/shot.png" ] && grep -qE "press Send now|step feedback" "$OUT/run_$i.log" && xcrun simctl io "$U" screenshot "$OUT/shot.png" > /dev/null 2>&1
        grep -qE "RESULT=|CLICKS=DONE" "$OUT/run_$i.log" && { sleep 3; break; }
    done
    echo "start $i: ${S}s"
    xcrun simctl terminate "$U" "$B" 2>/dev/null; kill $L 2>/dev/null
    grep -qE "RESULT=|CLICKS=DONE" "$OUT/run_$i.log" && break
done
if [ "$MODE" = autotest ]; then D=$(xcrun simctl get_app_container "$U" "$B" data); LOG=$(find "$D" -name gmsentry_autotest_log.txt | head -1); cat "$LOG" || tail -40 "$OUT/run_1.log"; else grep -hE "CLICKS|demo\]" "$OUT"/run_*.log; fi
