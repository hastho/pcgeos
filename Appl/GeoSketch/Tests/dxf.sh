#!/bin/sh
# dxf.sh: test the parts of Dxf that have no GEOS calls, on the host.
# AUTHOR: OpenCode/Thomas Hass, AI-generated (Claude)
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
for file in Geom/cadgeom Geom/cadcurve Dxf/dxfread Dxf/dxf; do
    grep -v '^@' $file.goh > "$tmp/$(basename $file).h"
done
{ cat Tests/geomtst.c Tests/dxftst.c
  grep -hv '^@' Geom/cadgeom.goc Geom/cadcurve.goc Dxf/dxfread.goc \
      Dxf/dxfcolor.goc
  cat Tests/dxfmain.c
} > "$tmp/t.c"
gcc -std=gnu89 -Wall -Wextra -fsanitize=address,undefined -I "$tmp" \
    -o "$tmp/t" "$tmp/t.c" -lm && "$tmp/t"
