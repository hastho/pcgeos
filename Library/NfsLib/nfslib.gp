#####################################################################
#
# PROJECT:      PC GEOS
# MODULE:       NfsLib
# FILE:         nfslib.gp
#
# AUTHOR:       OpenCode/Thomas Hass, Dec 2026
#
# DESCRIPTION:
#       Backend of the NFS file system driver (Driver/IFS/NfsFS): an
#       NFSv4.0 client (unfs4) over the GEOS socket library. The
#       driver's worker thread loads it on the first request.
#
#####################################################################
name        nfslib.lib
longname    "NFS Library"
tokenchars  "NFSL"
tokenid     8
type        library, single
library     geos
library     ansic
library     socket
#
# Entry 0 is NfsLibCall (NFSLIB_ENTRY_CALL in nfsfsConstant.def).
#
export      NFSLIBCALL
