#####################################################################
#
# PROJECT:      PC GEOS
# MODULE:       NfsProbe
# FILE:         nfsprobe.gp
#
# AUTHOR:       Thomas Hass, Dec 2026
#
# DESCRIPTION:
#       NFSv4.0 probe: unfs4 over the GEOS socket library.
#
#####################################################################
name        nfsprobe.app
longname    "NFS Probe"
tokenchars  "NFSP"
tokenid     8
type        appl, process, single
class       NfsProbeProcessClass
appobj      NfsProbeApp
heapspace   4800
library     geos
library     ui
library     socket
library     ansic
resource    AppResource     ui-object
resource    Interface       ui-object
