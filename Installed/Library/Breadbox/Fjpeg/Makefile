#
# THIS FILE HAS BEEN GENERATED AUTOMATICALLY.
#
# If you edit it, you will lose your changes, should it be regenerated.
#
GEODE           = fjpeg
CODE            = main.c init.c decode.c
ASMTOOLS        = asmtoolsManager.asm
UI_TO_RDFS      =
OBJS            = main.obj init.obj decode.obj
COMMON          = intern.h fjpeg.h
MODULES         = ASMTOOLS
CMODULES        = code
SRCS            = $(CODE) $(ASMTOOLS) $(COMMON)
LOBJS           =
LIBOBJ          = $(DEVEL_DIR)/Include/$(GEODE).ldf
LIBNAME         = fjpeg

SYSMAKEFILE     = geode.mk

#include <geos.mk>
#include <gpath.mk>

#if exists(local.mk)
#include "local.mk"
#else
#include <$(SYSMAKEFILE)>
#endif

#if exists($(DEPFILE))
#include "$(DEPFILE)"
#endif
