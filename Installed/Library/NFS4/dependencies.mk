nfs4.obj \
nfs4.eobj: stdapp.goh object.goh ui.goh Objects/metaC.goh \
                Objects/inputC.goh Objects/clipbrd.goh \
                Objects/uiInputC.goh iacp.goh Objects/winC.goh \
                Objects/gProcC.goh alb.goh Objects/processC.goh \
                Objects/visC.goh Objects/vCompC.goh Objects/vCntC.goh \
                Objects/gAppC.goh Objects/genC.goh Objects/gInterC.goh \
                Objects/gPrimC.goh Objects/gDispC.goh Objects/gTrigC.goh \
                Objects/gViewC.goh Objects/gTextC.goh Objects/vTextC.goh \
                Objects/gCtrlC.goh gcnlist.goh spool.goh \
                Objects/gFSelC.goh Objects/gGlyphC.goh \
                Objects/gDocCtrl.goh Objects/gDocGrpC.goh \
                Objects/gDocC.goh Objects/gContC.goh Objects/gDCtrlC.goh \
                Objects/gEditCC.goh Objects/gBoolGC.goh \
                Objects/gItemGC.goh Objects/gDListC.goh \
                Objects/gItemC.goh Objects/gBoolC.goh \
                Objects/gGadgetC.goh Objects/gToolCC.goh \
                Objects/gValueC.goh Objects/gToolGC.goh \
                Objects/helpCC.goh socket.goh
nfs4.obj \
nfs4.eobj: geos.h heap.h geode.h resource.h ec.h object.h lmem.h \
                graphics.h fontID.h font.h color.h gstring.h timer.h vm.h \
                dbase.h localize.h Ansi/ctype.h timedate.h file.h \
                sllang.h system.h geoworks.h chunkarr.h Objects/helpCC.h \
                disk.h drive.h input.h char.h hwr.h win.h uDialog.h \
                Objects/gInterC.h Objects/Text/tCommon.h stylesh.h \
                driver.h thread.h print.h Internal/spoolInt.h serialDr.h \
                parallDr.h hugearr.h fileEnum.h medium.h sockmisc.h \
                initfile.h Ansi/string.h nfs4.h stdint.h \
                Internal/nfsIni.h ps2iop-compat.h unfs4.h
nfsdir.obj \
nfsdir.eobj: geos.h heap.h timer.h localize.h Ansi/ctype.h timedate.h \
                file.h sllang.h lmem.h Ansi/string.h nfs4.h stdint.h \
                Internal/nfsIni.h ps2iop-compat.h unfs4.h \
                Internal/geosUnicode.h
unfs4.obj \
unfs4.eobj: stdint.h Ansi/stdio.h geos.h ps2iop-compat.h Ansi/string.h \
                unfs4.h
u8shift.obj \
u8shift.eobj: geos.def

nfs4EC.geo nfs4.geo : geos.ldf ansic.ldf socket.ldf 