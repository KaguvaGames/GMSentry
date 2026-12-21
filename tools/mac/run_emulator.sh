#!/bin/bash
# Android: runs an APK of the demo (tools/windows/apk.ps1 -Mode autotest) in an emulator that is already open, again after every crash.
#     ADB="adb -s emulator-5554" bash tools/mac/run_emulator.sh <apk> <new output folder>
# The pretend server must run on the same computer: the emulator reaches it through adb reverse.
set -u
ADB="${ADB:-adb}"; A=com.kaguva.gmsentry; O="$2"; mkdir -p "$O"
$ADB uninstall $A > /dev/null 2>&1; $ADB install -r "$1" 2>&1 | tail -1
$ADB reverse tcp:18990 tcp:${HOST_PORT:-18990} > /dev/null
for i in $(seq 1 12); do
    $ADB logcat -c; $ADB shell am start -W -n $A/$A.RunnerActivity | grep -E "Error"
    sleep 3; S=3
    while $ADB shell pidof $A > /dev/null && [ $S -lt "${SECONDS_MAX:-150}" ]; do
        sleep 2; S=$((S + 2))
        [ $i = 1 ] && [ $S = 11 ] && $ADB exec-out screencap -p > "$O/shot.png"
        $ADB logcat -d | grep -qE "RESULT=|CLICKS=DONE" && break
    done
    sleep 1; $ADB logcat -d > "$O/run_$i.log"; echo "start $i: ${S}s"
    grep -qE "RESULT=|CLICKS=DONE" "$O/run_$i.log" && break
    $ADB shell am force-stop $A; sleep 1
done
grep -hE "GMSentry autotest|CLICKS|GMSentry demo|UnsatisfiedLink|dlopen failed" "$O"/run_*.log | sed 's/^.*GMSentry autotest\] //'
$ADB shell am force-stop $A; $ADB uninstall $A > /dev/null; $ADB reverse --remove tcp:18990
