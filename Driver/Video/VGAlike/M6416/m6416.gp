##############################################################################
#
#	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	ATI Mach64 Video Driver, 64K colours
# FILE:		m6416.gp
#
# Parameters file for: m6416.geo
#
# "driver = m6416.geo" in [screen 0] loads this driver.
#
##############################################################################
#
# Specify permanent name first
#
name	m6416.drvr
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
longname	"ATI Mach64 64K-color Driver"
tokenchars	"VIDD"
tokenid		0
#
# declare our extended info block specially
#
#
resource VideoDevices   lmem, shared, read-only, conforming
