##############################################################################
#
# PROJECT:	GeoAccelerator Pack
# FILE:		prefacc.gp
#
# DESCRIPTION:	Preferences module: settings of the accelerated video drivers
#		and limits of the monitor.
#
##############################################################################

name     prefacc.lib
longname "Accelerator Module"
tokenchars "PREF"
tokenid    0
type     library, single, c-api

# The pack also runs on GeoWorks Ensemble 2.01.
platform geos201

library	geos
library	ui
library	config
library	ansic

resource Interface   ui-object read-only shared
resource PAMonikers  lmem read-only shared
resource PAHCMonikerResource lmem read-only shared
resource PALCMonikerResource lmem read-only shared
resource PALMMonikerResource lmem read-only shared
resource PAStrings   lmem read-only shared

# Preferences calls these two by number: they must be the first ones
export PAGETUI
export PAGETMODULEINFO

export PADialogClass
export PARateTextClass
