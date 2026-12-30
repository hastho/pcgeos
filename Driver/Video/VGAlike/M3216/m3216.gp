##############################################################################
#
#	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	ATI Mach32 Video Driver, 64K colours
# FILE:		m3216.gp
#
# Parameters file for: m3216.geo
#
# "driver = m3216.geo" in [screen 0] loads this driver.
#
##############################################################################
#
# Specify permanent name first
#
name	m3216.drvr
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
longname	"ATI Mach32 64K-color Driver"
tokenchars	"VIDD"
tokenid		0
#
# declare our extended info block specially
#
#
resource VideoDevices   lmem, shared, read-only, conforming
