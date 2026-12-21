#!/bin/bash
# Copies the repo (with extgen's generated CMake files, without build outputs) from this laptop to the Windows PC
# (WIN_DIR, C:\lxt\\gmsentry unless set). Run tools/mac/pull_generated.sh first after an extgen run.
set -e
cd "$(dirname "$0")/../../.."
tar cf - --exclude=out --exclude='_work*' --exclude='*.dll' --exclude='*.dylib' --exclude='*.so' --exclude='*.zip' \
  --exclude='*.xcframework' --exclude=.git GMSentry \
  | ssh windowspc "cd /d ${WIN_DIR:-C:\\lxt\\gmsentry} && tar xf -"
