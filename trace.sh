#!/bin/sh
set -eu
p=/recalbox/share/roms/ports/openlf2/runtime
exec /lib/ld-linux-aarch64.so.1 --library-path "$p/libs.aarch64" "$PWD/build/openlf2.aarch64" --installer "$PWD/package/defaults/LF2_v2.0a.exe" --assets-zip "$PWD/assets.zip" --scripts "$PWD/OpenLF2-1.2.0/scripts" --config-dir "$PWD/qa-state" --seed 123 --input-trace "$1"
