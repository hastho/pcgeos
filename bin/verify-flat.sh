#!/bin/bash
#
# verify-flat.sh - verify the classic flat deployment invariant.
#
# The fork's classic contract for an assembled target:
#   - plain directories (system, userdata, world)
#   - ENSEMBLE.BAT boots the loader directly
#   - exactly one INI file: the user-editable GEOS.INI
#   - no INI layered includes ([paths] ini = ...)
#   - no NET.INI or GFS.INI
#   - no GFS image files in the tree
#
# Usage: verify-flat.sh [target-dir]
#        default: \$LOCAL_ROOT/gbuild/localpc/ensemble
#
# Exit: 0 = invariant holds, 1 = violation (reported)
#
# Author: OpenCode/Thomas Hass
#

set -u

TARGET="${1:-${LOCAL_ROOT:-$HOME}/gbuild/localpc/ensemble}"
FAILED=0

ok()
{
    echo "PASS: $*"
}

bad()
{
    echo "FAIL: $*"
    FAILED=1
}

[ -d "$TARGET" ] || { echo "ERROR: target dir '$TARGET' not found"; exit 1; }

# Launcher and loader must be present (DOS names: case-insensitive).
have_file()
{
    find "$TARGET" -maxdepth 1 -type f -iname "$1" | grep -q .
}

have_file "ENSEMBLE.BAT" && ok "ENSEMBLE.BAT present" \
    || bad "ENSEMBLE.BAT missing"
have_file "loader.exe" && ok "loader.exe present" \
    || bad "loader.exe missing"

# The boot must call the loader, not a setup or activation flow.
if have_file "ENSEMBLE.BAT"
then
    grep -qis "loader" "$TARGET/ENSEMBLE.BAT" \
        && ok "ENSEMBLE.BAT runs the loader" \
        || bad "ENSEMBLE.BAT does not run the loader"
    grep -qis "gsetup\|setup\|activate" "$TARGET/ENSEMBLE.BAT" \
        && bad "ENSEMBLE.BAT calls a setup/activation flow" \
        || ok "ENSEMBLE.BAT has no setup/activation call"
fi

# Plain directories (DOS names: case-insensitive).
for d in system userdata world
do
    if find "$TARGET" -maxdepth 1 -type d -iname "$d" | grep -q .
    then
        ok "$d/ is a plain directory"
    else
        bad "$d/ missing (image layout?)"
    fi
done

# Exactly one INI at the target root: the editable GEOS.INI.
ini_count=$(find "$TARGET" -maxdepth 1 -iname "*.ini" | wc -l)
if [ "$ini_count" = "1" ] && have_file "geos.ini"
then
    ok "exactly one root INI (geos.ini)"
else
    bad "expected exactly one root INI (geos.ini), found $ini_count"
fi
GEOS_INI=$(find "$TARGET" -maxdepth 1 -iname "geos.ini" | head -1)

# No layered INI includes in geos.ini.
if [ -n "$GEOS_INI" ]
then
    if grep -qiE "^[[:space:]]*ini[[:space:]]*=" "$GEOS_INI"
    then
        bad "geos.ini contains a [paths] ini include (layered INI)"
    else
        ok "geos.ini has no INI include"
    fi
else
    bad "geos.ini missing"
fi

# No NET.INI or GFS.INI anywhere in the shipped tree.
for f in NET.INI GFS.INI
do
    found=$(find "$TARGET" -iname "$f" | head -1)
    [ -z "$found" ] && ok "$f absent" || bad "$f found: $found"
done

# No GFS image artifacts.
gfs_files=$(find "$TARGET" -iname "*.gfs" | head -3)
[ -z "$gfs_files" ] && ok "no GFS image files" \
    || bad "GFS image files present: $gfs_files"

echo ""
if [ "$FAILED" = 0 ]
then
    echo "FLAT INVARIANT HOLDS: $TARGET"
    exit 0
fi
echo "FLAT INVARIANT VIOLATED: $TARGET"
exit 1
