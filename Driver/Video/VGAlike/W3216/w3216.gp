##############################################################################
#
#	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	Tseng ET4000/W32 Video Driver, 64K colours
# FILE:		w3216.gp
#
# Parameters file for: w3216.geo
#
# "driver = w3216.geo" in [screen 0] loads this driver.
#
##############################################################################
#
# Specify permanent name first
#
name	w3216.drvr
#
# Specify geode type
#
type	driver, single, system
#
# Import kernel routine definitions
#
platform gpc12
library	geos
#
# Desktop-related things
#
longname	"Tseng W32 64K-color Driver"
tokenchars	"VIDD"
tokenid		0
#
# declare our extended info block specially
#
#
resource VideoDevices   lmem, shared, read-only, conforming
