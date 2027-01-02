#!/bin/sh
# geom.sh: test Geom/cadgeom.goc and cadcurve.goc on the host with gcc.
# AUTHOR: OpenCode/Thomas Hass, AI-generated (Claude)
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
grep -v '^@' Geom/cadgeom.goh > "$tmp/cadgeom.h"
grep -v '^@' Geom/cadcurve.goh > "$tmp/cadcurve.h"
{ cat Tests/geomtst.c; grep -hv '^@' Geom/cadgeom.goc Geom/cadcurve.goc; cat Tests/geommain.c
} > "$tmp/t.c"
gcc -std=gnu89 -Wall -Wextra -I "$tmp" -o "$tmp/t" "$tmp/t.c" -lm && "$tmp/t"
