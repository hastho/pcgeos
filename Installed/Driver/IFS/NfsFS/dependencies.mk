nfsfsManager.obj \
nfsfsManager.eobj: nfsfsGeode.def geos.def heap.def geode.def resource.def \
                ec.def lmem.def system.def localize.def sllang.def \
                drive.def disk.def file.def driver.def timedate.def \
                char.def sem.def timer.def initfile.def gcnlist.def \
                Objects/metaC.def object.def chunkarr.def geoworks.def \
                graphics.def fontID.def font.def color.def \
                Internal/semInt.def Internal/interrup.def \
                Internal/fileInt.def fileEnum.def Internal/dos.def \
                Internal/driveInt.def Internal/diskInt.def \
                Internal/fsd.def Internal/heapInt.def sysstats.def \
                thread.def library.def Internal/fsDriver.def \
                nfsfsConstant.def nfsfsVariable.def nfsfsEntry.asm \
                nfsfsCall.asm nfsfsInit.asm nfsfsDisk.asm nfsfsPath.asm \
                nfsfsIO.asm

nfsfsEC.geo nfsfs.geo : geos.ldf 