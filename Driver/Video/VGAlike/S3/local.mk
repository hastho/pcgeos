##############################################################################
#
# 	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	S3 Driver -- special definitions
# FILE: 	local.mk
#
# DESCRIPTION:
#	The S3 driver is built from the 8-bit VESA driver sources (VGA8), so
#	the assembler has to find the VGA8 sources and headers.  Only the
#	S3-specific files live in this directory.
#
#	$(INSTALL_DIR:H) is the parent of the install directory, which is
#	how the VidCom sources are found in a build tree as well as in the
#	source tree.
#
###############################################################################
ASMFLAGS	+= -i

.PATH.asm .PATH.def: ../../VidCom $(INSTALL_DIR:H)/../VidCom \
		     ../VGA8 $(INSTALL_DIR:H)/VGA8

#include	<$(SYSMAKEFILE)>
