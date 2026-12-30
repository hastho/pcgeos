##############################################################################
#
# 	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	Tseng ET4000/W32 Driver -- special definitions
# FILE: 	local.mk
#
# DESCRIPTION:
#	The W32 driver is built from the 8-bit VESA driver sources
#	(VGA8), so the assembler has to find the VGA8 sources and headers.
#
###############################################################################

ASMFLAGS	+= -i

.PATH.asm .PATH.def: ../../VidCom $(INSTALL_DIR:H)/../VidCom \
		     ../VGA8 $(INSTALL_DIR:H)/VGA8

#include	<$(SYSMAKEFILE)>
