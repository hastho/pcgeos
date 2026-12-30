###############################################################################
#
# PROJECT:	GeoAccelerator Pack
# MODULE:	VESA16 -- special definitions
#
#	Built from the VGA16 sources; only the manager file is in this
#	directory.
#
###############################################################################
ASMFLAGS	+= -i

.PATH.asm .PATH.def: ../../VidCom $(INSTALL_DIR:H)/../VidCom \
		     ../VGA16 $(INSTALL_DIR:H)/VGA16

#include	<$(SYSMAKEFILE)>
