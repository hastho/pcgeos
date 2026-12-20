##############################################################################
#
#
# PROJECT:	PC GEOS
# MODULE:	JetDirect port driver
# FILE:		jetdir.gp
#
# AUTHOR:	Thomas Hass, Dec 2026
#
#
# Parameters file for: jetdir.geo
#
##############################################################################
#
# Specify permanent name first
#
name	jetdir.drvr
#
# Specify geode type
#
type	driver, single
#
# Import kernel routine definitions
#
library	geos
library	socket
driver	stream
#
# Desktop-related things
#
longname	"JetDirect Port Driver"
tokenchars	"STRD"
tokenid		0
#
# Define resources other than standard discardable code
#
resource Resident fixed code read-only shared
resource JetdirectCode code read-only shared
#
# Exported routines
#
export JetdirectStrategy
