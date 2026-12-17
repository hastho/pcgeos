##############################################################################
#
#	Copyright (c) blueway.Softworks 2026 -- All Rights Reserved
#
# PROJECT:	PC GEOS
# MODULE:	File Systems
# FILE:		nfsfs.gp
#
# AUTHOR:	OpenCode/Thomas Hass, Dec 2026 (from hostfs.gp)
#
# DESCRIPTION:
#	NFS file system driver: serves NFSv4 exports as GEOS drives.
#	The NFS client is in nfslib.geo, loaded on the first access.
#
##############################################################################
#
name nfsfs.ifsd
type driver, single system
library geos
#
# Desktop-related things
#
longname "NFS IFS Driver"
tokenchars "NFSD"
tokenid 0
#
# Special resource definitions
#
resource Resident fixed code shared read-only
resource Init code shared read-only discard-only
resource DriverExtendedInfo lmem shared read-only
