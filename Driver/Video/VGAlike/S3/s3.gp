##############################################################################
#
#	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	S3 Video Driver
# FILE:		s3.gp
#
# Parameters file for: s3.geo
#
# The geode name is what the [screen 0] driver= key in geos.ini selects,
# so "driver = s3.geo" loads this driver.
#
##############################################################################
#
# Specify permanent name first
#
name	s3.drvr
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
longname	"S3 SVGA 256-color Driver"
tokenchars	"VIDD"
tokenid		0
#
# declare our extended info block specially
#
resource VideoDevices   lmem, shared, read-only, conforming
