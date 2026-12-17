# NFS library: backend of the NFS file system driver (Driver/IFS/NfsFS).
# unfs4: platform layer in ps2iop-compat.h (_IOP), features we use.
XCCOMFLAGS += -D_IOP -DUNFS4_FEATURE_OPENDIR -DUNFS4_FEATURE_STAT \
              -DUNFS4_FEATURE_CREATE -DUNFS4_FEATURE_MKDIR \
              -DUNFS4_FEATURE_UNLINK -DUNFS4_FEATURE_RENAME \
              -DUNFS4_FEATURE_TRUNCATE

#include <$(SYSMAKEFILE)>
