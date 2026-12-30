##############################################################################
#
# 	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	Tseng ET4000/W32 Driver, 64K colours -- special definitions
# FILE: 	local.mk
#
# DESCRIPTION:
#	The 64K-colour W32 driver is built from the 16-bit VESA driver
#	sources (VGA16) and the sources of the 256-colour driver (W32), so
#	the assembler has to find both.  Only the manager file lives in this
#	directory.
#
#	$(INSTALL_DIR:H) is the parent of the install directory, which is
#	how the VidCom sources are found in a build tree as well as in the
#	source tree.
#
###############################################################################
ASMFLAGS	+= -i

.PATH.asm .PATH.def: ../../VidCom $(INSTALL_DIR:H)/../VidCom \
		     ../W32 $(INSTALL_DIR:H)/W32 \
		     ../VGA16 $(INSTALL_DIR:H)/VGA16

#include	<$(SYSMAKEFILE)>
