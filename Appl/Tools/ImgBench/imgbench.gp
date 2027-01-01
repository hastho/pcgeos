##############################################################################
#
# PROJECT:	Image Bench
# FILE:		imgbench.gp
#
# DESCRIPTION:	Times the image decoding libraries and checks the pixels.
#
##############################################################################

name     imgbench.app
longname "Image Bench"
tokenchars "IMGB"
tokenid    0
type     appl, process, single
class    IBProcessClass
appobj   IBApp
heapspace 12000
stack    12000

library	geos
library	ui
library	ansic
library	ijgjpeg
library	fjpeg
library	pnglib
library	giflib

resource AppResource ui-object
resource Interface   ui-object
