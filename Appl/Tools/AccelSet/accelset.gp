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
resource ASLCMonikerResource lmem read-only shared
resource ASLMMonikerResource lmem read-only shared
resource ASSCMonikerResource lmem read-only shared
resource ASSMMonikerResource lmem read-only shared
resource ASYCMonikerResource lmem read-only shared
resource ASYMMonikerResource lmem read-only shared
resource ASTCMonikerResource lmem read-only shared
resource ASTMMonikerResource lmem read-only shared
resource Interface   ui-object
resource ASStrings   lmem read-only shared

export ASRateTextClass
