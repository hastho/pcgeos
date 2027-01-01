ASMTOOLS.obj \
ASMTOOLS.eobj: ASMTOOLS/asmtoolsManager.asm \
                stdapp.def geos.def geode.def resource.def ec.def lmem.def \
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
IMPFILE.obj \
IMPFILE.eobj: giflib.goh
IMPFILE.obj \
IMPFILE.eobj: geos.h heap.h vm.h lmem.h file.h graphics.h fontID.h \
                font.h color.h hugearr.h Ansi/string.h config.h \
                extgraph.h gstring.h gifasm.h
EXPFILE.obj \
EXPFILE.eobj: Objects/winC.goh Objects/metaC.goh object.goh \
                Objects/inputC.goh Objects/uiInputC.goh Objects/visC.goh \
                giflib.goh
EXPFILE.obj \
EXPFILE.eobj: geos.h chunkarr.h object.h geode.h lmem.h Objects/helpCC.h \
                file.h input.h char.h graphics.h fontID.h font.h color.h \
                hwr.h win.h vm.h extgraph.h gstring.h config.h \
                Ansi/string.h heap.h hugearr.h
EXPSTR.obj \
EXPSTR.eobj: Objects/winC.goh Objects/metaC.goh object.goh \
                Objects/inputC.goh Objects/uiInputC.goh Objects/visC.goh \
                giflib.goh
EXPSTR.obj \
EXPSTR.eobj: geos.h chunkarr.h object.h geode.h lmem.h Objects/helpCC.h \
                file.h input.h char.h graphics.h fontID.h font.h color.h \
                hwr.h win.h vm.h extgraph.h gstring.h config.h \
                Ansi/string.h heap.h hugearr.h

giflibEC.geo giflib.geo : geos.ldf ansic.ldf extgraph.ldf 