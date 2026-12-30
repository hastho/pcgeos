##############################################################################
#
#	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	ATI Mach64 Video Driver
# FILE:		m64.gp
#
# Parameters file for: m64.geo
#
# "driver = m64.geo" in [screen 0] loads this driver.
#
##############################################################################
#
# Specify permanent name first
#
name	m64.drvr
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
longname	"ATI Mach64 256-color Driver"
tokenchars	"VIDD"
tokenid		0
#
# declare our extended info block specially
#
#
resource VideoDevices   lmem, shared, read-only, conforming
