ZUTIL.obj \
ZUTIL.eobj: zutil.h zlib.h zconf.h geos.h file.h ec.h resource.h \
                Ansi/string.h Ansi/stdlib.h timer.h
INFFAST.obj \
INFFAST.eobj: zutil.h zlib.h zconf.h geos.h file.h ec.h resource.h \
                Ansi/string.h Ansi/stdlib.h inftrees.h infblock.h \
                infcodes.h infutil.h heap.h inffast.h zlib386.h
INFLATE.obj \
INFLATE.eobj: zutil.h zlib.h zconf.h geos.h file.h ec.h resource.h \
                Ansi/string.h Ansi/stdlib.h infblock.h inftrees.h \
                infcodes.h infutil.h heap.h
ADLER32.obj \
ADLER32.eobj: zlib.h zconf.h geos.h file.h ec.h zlib386.h
INFBLOCK.obj \
INFBLOCK.eobj: zutil.h zlib.h zconf.h geos.h file.h ec.h resource.h \
                Ansi/string.h Ansi/stdlib.h infblock.h inftrees.h \
                infcodes.h infutil.h heap.h
COMPRESS.obj \
COMPRESS.eobj: zlib.h zconf.h geos.h file.h ec.h
CRC32.obj \
CRC32.eobj: zlib.h zconf.h geos.h file.h ec.h
UNCOMPR.obj \
UNCOMPR.eobj: zlib.h zconf.h geos.h file.h ec.h
INFCODES.obj \
INFCODES.eobj: zutil.h zlib.h zconf.h geos.h file.h ec.h resource.h \
                Ansi/string.h Ansi/stdlib.h inftrees.h infblock.h \
                infcodes.h infutil.h heap.h inffast.h
DEFLATE.obj \
DEFLATE.eobj: deflate.h zutil.h zlib.h zconf.h geos.h file.h ec.h \
                resource.h Ansi/string.h Ansi/stdlib.h
TREES.obj \
TREES.eobj: deflate.h zutil.h zlib.h zconf.h geos.h file.h ec.h \
                resource.h Ansi/string.h Ansi/stdlib.h trees.h
INFTREES.obj \
INFTREES.eobj: zutil.h zlib.h zconf.h geos.h file.h ec.h resource.h \
                Ansi/string.h Ansi/stdlib.h inftrees.h inffixed.h
INFUTIL.obj \
INFUTIL.eobj: zutil.h zlib.h zconf.h geos.h file.h ec.h resource.h \
                Ansi/string.h Ansi/stdlib.h infblock.h inftrees.h \
                infcodes.h infutil.h heap.h
GZIO.obj \
GZIO.eobj: Ansi/stdio.h geos.h zutil.h zlib.h zconf.h file.h ec.h \
                resource.h Ansi/string.h Ansi/stdlib.h
zlib386.obj \
zlib386.eobj: stdapp.def geos.def geode.def resource.def ec.def lmem.def \
                object.def graphics.def fontID.def font.def color.def \
                gstring.def text.def char.def heap.def ui.def file.def \
                vm.def win.def input.def hwr.def localize.def sllang.def \
                Objects/processC.def Objects/metaC.def chunkarr.def \
                geoworks.def gcnlist.def timedate.def \
                Objects/Text/tCommon.def stylesh.def iacp.def \
                Objects/uiInputC.def Objects/visC.def Objects/vCompC.def \
                Objects/vCntC.def Internal/vUtils.def Objects/genC.def \
                disk.def drive.def uDialog.def Objects/gInterC.def \
                token.def Objects/clipbrd.def Objects/gSysC.def \
                Objects/gProcC.def alb.def Objects/gFieldC.def \
                Objects/gScreenC.def Objects/gFSelC.def \
                Objects/gViewC.def Objects/gContC.def Objects/gCtrlC.def \
                Objects/gDocC.def Objects/gDocCtrl.def \
                Objects/gDocGrpC.def Objects/gEditCC.def \
                Objects/gViewCC.def Objects/gToolCC.def \
                Objects/gPageCC.def Objects/gPenICC.def \
                Objects/gGlyphC.def Objects/gTrigC.def \
                Objects/gBoolGC.def Objects/gItemGC.def \
                Objects/gDListC.def Objects/gItemC.def Objects/gBoolC.def \
                Objects/gDispC.def Objects/gDCtrlC.def Objects/gPrimC.def \
                Objects/gAppC.def Objects/gTextC.def Objects/gGadgetC.def \
                Objects/gValueC.def Objects/gToolGC.def \
                Internal/gUtils.def Objects/helpCC.def Objects/eMenuC.def \
                Objects/emomC.def Objects/emTrigC.def Internal/uProcC.def \
                product.def

zlibEC.geo zlib.geo : geos.ldf ansic.ldf 