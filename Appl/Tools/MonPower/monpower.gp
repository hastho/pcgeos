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
resource MPLCMonikerResource lmem read-only shared
resource MPLMMonikerResource lmem read-only shared
resource MPSCMonikerResource lmem read-only shared
resource MPSMMonikerResource lmem read-only shared
resource MPYCMonikerResource lmem read-only shared
resource MPYMMonikerResource lmem read-only shared
resource MPTCMonikerResource lmem read-only shared
resource MPTMMonikerResource lmem read-only shared
resource MPFixed code fixed read-only shared
