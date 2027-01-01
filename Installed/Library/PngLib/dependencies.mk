pngexp.obj \
pngexp.eobj: extgraph.h geos.h gstring.h graphics.h fontID.h font.h \
                color.h pnglib.h Ansi/stdio.h Ansi/stdlib.h Ansi/string.h \
                vm.h lmem.h hugearr.h zlib.h zconf.h file.h ec.h heap.h \
                htmldrv.h product.h math.h timedate.h htmlfstr.h \
                awatcher.h htmlprog.h common.h
pngimp.obj \
pngimp.eobj: pnglib.h geos.h Ansi/stdio.h Ansi/stdlib.h Ansi/string.h \
                graphics.h fontID.h font.h color.h vm.h lmem.h hugearr.h \
                zlib.h zconf.h file.h ec.h heap.h htmldrv.h product.h \
                math.h timedate.h htmlfstr.h awatcher.h htmlprog.h \
                common.h
common.obj \
common.eobj: common.h geos.h
png386.obj \
png386.eobj: stdapp.def geos.def geode.def resource.def ec.def lmem.def \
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

pnglibEC.geo pnglib.geo : geos.ldf ansic.ldf zlib.ldf extgraph.ldf 