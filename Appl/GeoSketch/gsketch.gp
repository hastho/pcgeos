##############################################################################
#
# PROJECT:      GeoSketch
# MODULE:       GeoSketch
# FILE:         gsketch.gp
#
# AUTHOR:       OpenCode/Thomas Hass
#
# DESCRIPTION:  Geode definitions for GeoSketch.
#
##############################################################################
#
# Permanent name
#
name gsketch.app
#
# Long name
#
longname "GeoSketch"
#
# DB Token
#
tokenchars "GSKN"
tokenid 16431
#
# Specify geode type
#
type    appl, process, single
#
# Specify class name for process
#
class   CadProcessClass
#
# Specify application object
#
appobj  CadApp
#
# Rough non-discardable memory use. The EC kernel prints the real value.
#
heapspace 8000
#
# GrObj needs a deep stack, GeoDraw uses 3000 in Esp.
#
stack 5000
#
# Import library routine definitions
#
# Any new libraries must be added at the end or unrelocated class info
# in existing documents will be invalidated.
#
library geos
library ui
library ansic
library grobj
library ruler
library spool
library text
library color
#
# Define resources other than standard discardable code
#
resource AppResource ui-object
resource IconResource lmem read-only shared
resource Interface ui-object
resource MenuResource ui-object
resource ToolbarResource ui-object
resource DialogResource ui-object
resource SettingsResource ui-object
resource DocGroupResource object
resource SpeedResource object
resource DocumentTemplate object read-only shared
resource DisplayTemplate ui-object read-only shared
resource BodyTemplate object read-only shared
resource LayerControlUI ui-object read-only shared
resource LayerControlToolUI ui-object read-only shared
resource StringResource lmem read-only shared
#
# Our classes
#
# Classes stored in a document. Add new classes only at the end of the list.
#
export CadBodyClass
export CadRulerClass
export CadUnitsRulerClass
#
# Other classes
#
export CadDocumentClass
export CadLayerControlClass
export CadCoordinateClass
export CadPointFieldClass
export CadViewClass
export CadToolClass
export CadSpeedClass
