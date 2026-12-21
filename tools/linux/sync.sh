#!/bin/bash
# Copies the repo's sources (no build outputs) from this laptop to the Ubuntu VM (~/Github/GMSentry).
# sync.sh core copies only the C++ sources and the tests.
set -e
cd "$(dirname "$0")/../../.."
FROM=GMSentry
[ "$1" = core ] && FROM="GMSentry/tests GMSentry/source/GMSentry_gml/extensions/GMSentry/source/src GMSentry/source/GMSentry_gml/extensions/GMSentry/source/third_party"
tar cf - --exclude=out --exclude='_work*' --exclude='*.dll' --exclude='*.dylib' --exclude='*.so' --exclude='*.zip' \
  --exclude='*.xcframework' --exclude='*.wasm' --exclude=.git $FROM | ssh ubuntuvm 'mkdir -p ~/Github && cd ~/Github && tar xf -' 2>/dev/null
