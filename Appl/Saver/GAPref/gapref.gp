##############################################################################
#
# PROJECT:	GeoAccelerator Pack
# FILE:		gapref.gp
#
# DESCRIPTION:	Options of the GeoAccelerator screen saver, for Preferences.
#
##############################################################################

name     gapref.lib
# Lights Out shows this name on the button
longname "GeoAccelerator Options"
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

# Preferences calls this one by number: it must be the first one
export GPGETUI

export GPInteractionClass
