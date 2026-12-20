jetdirMain.obj \
jetdirMain.eobj: jetdir.def geos.def heap.def geode.def resource.def ec.def \
                driver.def lmem.def system.def localize.def sllang.def \
                sysstats.def timer.def thread.def sem.def file.def \
                chunkarr.def graphics.def fontID.def font.def color.def \
                initfile.def Internal/heapInt.def Internal/semInt.def \
                Internal/threadIn.def Internal/interrup.def \
                Internal/dos.def fileEnum.def Internal/fileStDr.def \
                Internal/streamDr.def Internal/strDrInt.def \
                Internal/spoolInt.def print.def Internal/serialDr.def \
                Internal/parallDr.def socket.def sockmisc.def

jetdirEC.geo jetdir.geo : geos.ldf socket.ldf stream.ldf 