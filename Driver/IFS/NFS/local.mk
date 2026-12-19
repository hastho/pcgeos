# NFS file system driver (read-only for now).
#
# The GEOS half of Driver/IFS/HostFS. Requests go as HostFsFrame-style
# frames to a worker thread, which runs them in nfs4.geo
# (Library/NFS4) against an NFSv4 server.
#
PROTOCONST	= FS
GEODE		= nfs

#include <$(SYSMAKEFILE)>
