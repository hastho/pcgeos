# NFS library: backend of the NFS file system driver (Driver/IFS/NfsFS).
# unfs4: platform layer in ps2iop-compat.h (_IOP), read-only features.
XCCOMFLAGS += -D_IOP -DUNFS4_FEATURE_OPENDIR -DUNFS4_FEATURE_STAT

#include <$(SYSMAKEFILE)>
