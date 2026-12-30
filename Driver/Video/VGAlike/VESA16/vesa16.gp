##############################################################################
#
#	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	VESA 64K-color driver, no host interface
# FILE:		vesa16.gp
#
# Parameters file for: vesa16.geo
#
# The geode name is what the [screen 0] driver= key in geos.ini selects,
# so "driver = vesa16.geo" loads this driver.
#
##############################################################################
#
# Specify permanent name first
#
name	vesa16.drvr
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
longname	"VESA 64K-color Driver"
tokenchars	"VIDD"
tokenid		0
#
# Define resources other than standard discardable code
#
resource VideoDevices   lmem, shared, read-only, conforming
