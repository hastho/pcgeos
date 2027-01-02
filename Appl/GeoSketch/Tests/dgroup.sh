#!/bin/sh
# dgroup.sh: check that glue has not overwritten the start of dgroup, see
# local.mk. The argument is the folder with the geodes.
# Author: OpenCode/Thomas Hass. AI-generated (Claude).
cd "${1:-.}" || exit 1
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
result=0
for geode in gsketchec.geo gsketch.geo; do
    cp "$geode" "$tmp/T.GEO" || exit 1
    offset=$(cd "$tmp" && geodump T.GEO | tr -d '\r' |
             sed -n '/^Resource 1:/{n;s/.*@ 0x\([0-9a-f]*\).*/\1/p;}')
    # 18 and 19 are the end of the stack, set by glue
    bad=$(od -An -v -tx1 -w1 -j $((0x$offset)) -N 60 "$tmp/T.GEO" |
          awk 'NR != 19 && NR != 20 && $1 != "00"' | wc -l)
    echo "$geode: $bad bad bytes at the start of dgroup"
    [ "$bad" = 0 ] || result=1
done
exit $result
