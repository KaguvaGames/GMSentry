#!/bin/bash
# Builds the library for iPhones and the simulator (an xcframework) on a Mac, into iOSSourceFromMac/GMSentry.zip.
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; export PATH="$HOME/tools/bin:$PATH"
cd "$ROOT/source/GMSentry_gml/extensions/GMSentry/source" || exit 1
perl "$ROOT/tools/mac/patch_ios_min.pl"
LOG=/tmp/gmsentry_xcframework.log
{ cmake --preset ios-xcframework-native-release && cmake --build out/build/ios-xcframework-native-release --config Release --target package_ios_xcframework; } > $LOG 2>&1 \
    || { echo "XCFRAMEWORK BUILD FAILED"; grep -E "error" $LOG | head -20; tail -5 $LOG; exit 1; }
grep -E "warning:" $LOG | grep -v "has no symbols" | sort -u | head -10
ls -l ../iOSSourceFromMac
unzip -l ../iOSSourceFromMac/GMSentry.zip | tail -30
