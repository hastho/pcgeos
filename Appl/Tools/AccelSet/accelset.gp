##############################################################################
#
# PROJECT:	GeoAccelerator Pack
# FILE:		accelset.gp
#
# DESCRIPTION:	Settings of the accelerated video drivers and limits of the
#		monitor, separate from Preferences.
#
##############################################################################

name     accelset.app
longname "Accelerator Settings"
tokenchars "ACCS"
tokenid    0
type     appl, process, single
class    ASProcessClass
appobj   ASApp

# The pack also runs on GeoWorks Ensemble 2.01.
platform geos201

library	geos
library	ui
library	ansic

resource AppResource ui-object
resource Interface   ui-object
resource ASStrings   lmem read-only shared

export ASRateTextClass
