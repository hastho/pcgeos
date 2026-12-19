#####################################################################
#
# PROJECT:      PC GEOS
# MODULE:       NFS4
# FILE:         nfs4.gp
#
# AUTHOR:       OpenCode/Thomas Hass, Dec 2026
#
# DESCRIPTION:
#       Backend of the NFS file system driver (Driver/IFS/NFS): an
#       NFSv4.0 client (unfs4) over the GEOS socket library. The
#       driver's worker thread loads it on the first request.
#
#####################################################################
name        nfs4.lib
longname    "NFS 4 Client Library"
tokenchars  "NFSL"
tokenid     8
type        library, single
library     geos
library     ansic
library     socket
#
# Entry 0 is Nfs4Call (NFS4_ENTRY_CALL in nfsConstant.def).
#
export      NFS4CALL
