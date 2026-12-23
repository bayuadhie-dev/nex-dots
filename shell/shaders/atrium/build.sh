#!/bin/sh
# after changing a shader here: sh build.sh
cd "$(dirname "$0")" || exit 1
t=$(mktemp -d); trap 'rm -r "$t"' EXIT
for f in trace show; do cat common.glsl $f.frag > "$t/$f.frag"; done
cp smooth.frag "$t/"
for f in trace smooth show; do /usr/lib/qt6/bin/qsb --glsl "300 es,150" --hlsl 50 --msl 12 -o $f.frag.qsb "$t/$f.frag" || exit 1; done
