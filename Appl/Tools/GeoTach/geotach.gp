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

platform geos201
library	geos
library	ui
library	ansic		# 32-bit division and multiplication helpers

resource AppResource ui-object
resource Interface   ui-object
resource GTLCMonikerResource lmem read-only shared
resource GTLMMonikerResource lmem read-only shared
resource GTSCMonikerResource lmem read-only shared
resource GTSMMonikerResource lmem read-only shared
resource GTYCMonikerResource lmem read-only shared
resource GTYMMonikerResource lmem read-only shared
resource GTTCMonikerResource lmem read-only shared
resource GTTMMonikerResource lmem read-only shared
resource GTArtResource lmem read-only shared
resource GTStartStrings lmem read-only shared
