##############################################################################
#
#	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	S3 Video Driver, 64K colours
# FILE:		s316.gp
#
# Parameters file for: s316.geo
#
# The geode name is what the [screen 0] driver= key in geos.ini selects,
# so "driver = s316.geo" loads this driver.
#
##############################################################################
#
# Specify permanent name first
#
name	s316.drvr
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
longname	"S3 SVGA 64K-color Driver"
tokenchars	"VIDD"
tokenid		0
#
# Define resources other than standard discardable code
#
resource VideoDevices   lmem, shared, read-only, conforming
