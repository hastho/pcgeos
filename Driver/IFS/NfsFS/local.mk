# NFS file system driver (read-only for now).
#
# The GEOS half of Driver/IFS/HostFS. Requests go as HostFsFrame-style
# frames to a worker thread, which runs them in nfslib.geo
# (Library/NfsLib) against an NFSv4 server.
#
PROTOCONST	= FS
GEODE		= nfsfs

#include <$(SYSMAKEFILE)>
