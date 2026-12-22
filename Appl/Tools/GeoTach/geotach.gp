##############################################################################
#
# PROJECT:	GeoTach
# FILE:		geotach.gp
#
# DESCRIPTION:	Graphics benchmark modelled on application sessions: word
#		processing, CAD / draw, spreadsheet and paint.
#
##############################################################################

name     geotach.app
longname "GeoTach"
tokenchars "GTCH"
tokenid    0
type     appl, process, single
class    GTProcessClass
appobj   GTApp
heapspace 3500

library	geos
library	ui
library	ansic		# 32-bit division and multiplication helpers

resource AppResource ui-object
resource Interface   ui-object
