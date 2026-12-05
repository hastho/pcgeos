jetdirMain.obj \
jetdirMain.eobj: jetdir.def geos.def heap.def geode.def resource.def ec.def \
                driver.def lmem.def system.def localize.def sllang.def \
                sysstats.def timer.def Internal/semInt.def \
                Internal/interrup.def Internal/dos.def file.def \
                fileEnum.def Internal/fileStDr.def Internal/streamDr.def \
                Internal/strDrInt.def

jetdirEC.geo jetdir.geo : geos.ldf stream.ldf 