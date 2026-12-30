##############################################################################
#
# PROJECT:	GeoAccelerator Pack
# FILE:		geoaccel.gp
#
# DESCRIPTION:	Screen saver: the logo of the pack glides over the screen.
#
##############################################################################

name geoaccel.app
type appl, process, single
longname "GeoAccelerator"

# Preferences lists files with this token as screen savers.
tokenchars "SSAV"
tokenid 0

# The pack also runs on GeoWorks Ensemble 2.01.
platform geos201

library saver
library ui
library ansic
library geos

class	GAProcessClass
appobj	GAApp
export	GAApplicationClass

resource AppResource ui-object
