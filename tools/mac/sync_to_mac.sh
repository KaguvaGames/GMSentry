#!/bin/bash
# Copies the repo's sources (no build outputs) from this laptop to the Mac mini (~/Github/GMSentry).
set -e
cd "$(dirname "$0")/../../.."
tar cf - --exclude=out --exclude='_work*' --exclude='*.dll' --exclude='*.dylib' --exclude='*.so' --exclude='*.zip' \
  --exclude='*.xcframework' --exclude=code_gen --exclude='CMakePresets.json' --exclude='GMSentry/source/GMSentry_gml/extensions/GMSentry/source/cmake' --exclude=.git GMSentry \
  | ssh macmini 'mkdir -p ~/Github && cd ~/Github && tar xf -'
