#!/bin/bash
# Builds the demo for macOS with Igor (VM) and runs it in the logged-in desktop session:  bash tools/mac/run_mac.sh [new work folder] [autotest|clicks]
# The self-test crashes the game for real several times: this starts it again until its log ends. The pretend server must run.
# Igor's last step, signing the .app, fails over SSH (the keychain is locked), but the game data is done by then and the
# runner needs only that.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; N=GMSentry; WORK="${1:-/tmp/gmsentry_mac}"; MODE="${2:-autotest}"
RT=$(ls -d /Users/Shared/GameMakerStudio2/Cache/runtimes/runtime-* | sort -V | tail -1)
UF=$(dirname "$(ls -t "$HOME/Library/Application Support/GameMakerStudio2"/*/licence.plist | head -1)")
BIN="$WORK/bin"; OUT="$WORK/out"; SAVE="$HOME/Library/Application Support/com.yoyogames.macyoyorunner"
if [ -z "${NOBUILD:-}" ]; then
    [ -e "$WORK" ] && { echo "$WORK is there already: give an empty place"; exit 1; }
    mkdir -p "$BIN" "$OUT" "$WORK/proj"
    (cd "$ROOT/source/GMSentry_gml" && tar cf - --exclude=./extensions/GMSentry/source .) | tar xf - -C "$WORK/proj"
    (cd "$WORK" && "$RT/bin/igor/osx/arm64/Igor" -j=4 "--project=$WORK/proj/$N.yyp" --config=Default "--rp=$RT" "--uf=$UF" "--cache=$WORK/cache" "--temp=$WORK/temp" \
        "--of=$BIN/game.ios" "--tf=$BIN/game.zip" -r=VM -- mac PackageZip > "$OUT/igor.log" 2>&1)
    grep -E "^Error :" "$OUT/igor.log" | head -20
    grep -q "^Error : Extension .* does not exist" "$OUT/igor.log" && { echo "BUILD THE LIBRARY FIRST"; exit 1; }
    [ -f "$BIN/assets/game.ios" ] || { echo "COMPILE FAILED"; tail -20 "$OUT/igor.log"; exit 1; }
    cp "$BIN/assets/game.ios" "$BIN/game.ios"; ls "$BIN" | grep dylib
fi
DATA="$BIN/game.ios"
clean() { rm -rf "${SAVE:?}/gmsentry"; rm -f "${SAVE:?}"/gmsentry_autotest_* "${SAVE:?}/demo_clicks.txt"; }
clean
for i in $(seq 1 12); do
    open -n -a "$RT/mac/YoYo Runner.app" --stdout "$OUT/run_$i.log" --stderr "$OUT/run_$i.log" --args -game "$DATA" -$MODE
    sleep 2; S=2
    while pgrep -f "game $DATA" > /dev/null && [ $S -lt "${SECONDS_MAX:-150}" ]; do sleep 1; S=$((S + 1)); done
    pgrep -f "game $DATA" > /dev/null && { echo "start $i: TIMEOUT"; pkill -9 -f "game $DATA"; }
    echo "start $i: ended after ${S}s"
    grep -qE "RESULT=|CLICKS=DONE" "$OUT/run_$i.log" && break
done
if [ "$MODE" = autotest ]; then cat "$SAVE/gmsentry_autotest_log.txt" || tail -30 "$OUT/run_1.log"; else grep -hE "CLICKS|demo\]" "$OUT"/run_*.log; fi
clean
