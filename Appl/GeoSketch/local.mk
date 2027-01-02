#
# Local makefile for GeoSketch
#
# AUTHOR:       OpenCode/Thomas Hass
#
# -zc: string constants go into the code segment, not into dgroup.
#
# -os: ATTENTION, do not remove. goc adds a small routine to each file, and glue
# writes all of them over the header of the geode. Without optimization, the
# default for EC, each has 16 bytes. With 30 files they overwrite the start of
# dgroup, where the kernel keeps the data of the thread, and the EC version
# stops, for example with FSIR_MAY_NOT_BE_LOCKED. With -os each has 5 bytes.
# Tests/dgroup.sh does the check.
#
# The folder name is too long for a permanent name (8 characters).
#
GEODE           = gsketch
XCCOMFLAGS      = -zc -os

#include <$(SYSMAKEFILE)>
