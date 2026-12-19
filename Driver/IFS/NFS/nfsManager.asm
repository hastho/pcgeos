COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) blueway.Softworks 2026 -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		File System Drivers
FILE:		nfsManager.asm

AUTHOR:		OpenCode/Thomas Hass, Dec 2026 (from hostfsManager.asm)

DESCRIPTION:
	NFS file system driver.

	A secondary file system driver that manages up to eight drives,
	each serving the export of an NFSv4 server. This is the GEOS half
	of the host file system driver (Driver/IFS/HostFS): every request
	is a NfsFrame, as HostFS sends to the emulator. Here a worker
	thread of this driver gives the frame to nfs4.geo
	(Library/NFS4), which resolves paths, names and GEOS file
	headers against the export and reads or writes the caller's
	memory directly for paths, buffers and extended attributes.

	nfs4.geo uses the socket library, which needs the UI. Thus it
	is loaded only on the first request, by the worker thread; at boot
	this driver only registers its drives.

	This driver only does what has to happen inside GEOS: driver and
	drive registration, current path blocks, calling the kernel back
	during FileEnum, and file-change notifications.

	Changes made on the server by other clients: when the worker had
	no request for a while, it has nfs4 compare the folders GEOS
	shows with what it saw before, and generates FCNT_CREATE,
	FCNT_DELETE and FCNT_CONTENTS for the differences.

	Configuration, in GEOS.INI:
		[system]
		fs = nfs.geo

		[nfs]
		drives = {
		NAS=192.168.1.10:/srv/nfs/geos
		}
	Each line becomes a drive named NAME. The export must allow
	client ports above 1023 ("insecure" for Linux knfsd).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include	nfsGeode.def
include	nfsConstant.def
include	nfsVariable.def

include	nfsEntry.asm
include	nfsCall.asm
include	nfsInit.asm
include	nfsDisk.asm
include	nfsPath.asm
include	nfsIO.asm
