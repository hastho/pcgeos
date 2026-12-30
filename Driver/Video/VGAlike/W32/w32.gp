##############################################################################
#
#	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	Tseng ET4000/W32 Video Driver
# FILE:		w32.gp
#
# Parameters file for: w32.geo
#
# "driver = w32.geo" in [screen 0] loads this driver.
#
##############################################################################
#
# Specify permanent name first
#
name	w32.drvr
#
# Specify geode type
#
type	driver, single, system
#
# Import kernel routine definitions
#
platform geos201
library	geos
#
# Desktop-related things
#
longname	"Tseng W32 256-color Driver"
tokenchars	"VIDD"
tokenid		0
#
# declare our extended info block specially
#
#
resource VideoDevices   lmem, shared, read-only, conforming
