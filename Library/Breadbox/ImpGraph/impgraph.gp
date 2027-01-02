name impgraph.lib

longname "Graphics Import Library"

type library, single

tokenchars "MIMD"
tokenid 16431

library geos
library ansic
ifdef PRODUCT_FJPEG
library fjpeg
library ijgjpeg
else
library ijgjpeg
endif
library pnglib
# webplib and svglib are loaded when they are needed, see implib.h

export MIMEDRVGRAPHIC
export MIMEDRVINFO
export MIMEDRVTEXT

incminor

export MIMEDRVGRAPHICEX


