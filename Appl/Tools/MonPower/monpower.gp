##############################################################################
#
# PROJECT:	GeoAccelerator Pack
# FILE:		monpower.gp
#
# DESCRIPTION:	Puts the monitor to sleep (DPMS) when nobody uses the computer.
#		Has no window; started with execOnStartup.
#
##############################################################################

name     monpower.app
longname "Monitor Power"
tokenchars "MPWR"
tokenid    0
type     appl, process, single
class    MPProcessClass
appobj   MPApp
heapspace 200

# The pack also runs on GeoWorks Ensemble 2.01.
platform geos201

library	geos
library	ui

resource AppResource ui-object
resource MPFixed code fixed read-only shared
