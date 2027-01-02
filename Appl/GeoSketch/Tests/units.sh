#!/bin/sh
# units.sh: test Units/cadunits.goc and Input/cadpoint.goc on the host with
# gcc. They have no GEOS calls, thus they only need the types. The expected
# values come from 128 bit integers and from the C library.
# AUTHOR: OpenCode/Thomas Hass, AI-generated (Claude)
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
grep -v '^@' Units/cadunits.goh > "$tmp/cadunits.h"
grep -v '^@' Geom/cadgeom.goh > "$tmp/cadgeom.h"
grep '^#define CADF_' Tools/cadtool.goh > "$tmp/cadtool.h"
grep -v '^@' Input/cadpoint.goh > "$tmp/cadpoint.h"
{ cat Tests/unitstst.c; grep -hv '^@' Units/cadunits.goc Input/cadpoint.goc
} > "$tmp/t.c"
gcc -std=gnu89 -Wall -Wextra -Wno-unused-function -fsanitize=undefined,address \
    -I "$tmp" -o "$tmp/t" "$tmp/t.c" -lm && "$tmp/t"
