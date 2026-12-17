COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) blueway.Softworks 2026 -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		File System Drivers
FILE:		nfsfsManager.asm

AUTHOR:		OpenCode/Thomas Hass, Dec 2026 (from hostfsManager.asm)

DESCRIPTION:
	NFS file system driver.

	A secondary file system driver that manages up to eight drives,
	each serving the export of an NFSv4 server. This is the GEOS half
	of the host file system driver (Driver/IFS/HostFS): every request
	is a NfsFsFrame, as HostFS sends to the emulator. Here a worker
	thread of this driver gives the frame to nfslib.geo
	(Library/NfsLib), which resolves paths, names and GEOS file
	headers against the export and reads or writes the caller's
	memory directly for paths, buffers and extended attributes.

	nfslib.geo uses the socket library, which needs the UI. Thus it
	is loaded only on the first request, by the worker thread; at boot
	this driver only registers its drives.

	This driver only does what has to happen inside GEOS: driver and
	drive registration, current path blocks, calling the kernel back
	during FileEnum, and file-change notifications.

	ATTENTION: read-only for now. All functions that change the
	export fail (ERROR_WRITE_PROTECTED), and changes made on the
	server are not reported to GEOS.

	Configuration, in GEOS.INI:
		[system]
		fs = nfsfs.geo

		[nfsfs]
		drives = {
		NAS=192.168.1.10:/srv/nfs/geos
		}
	Each line becomes a drive named NAME. The export must allow
	client ports above 1023 ("insecure" for Linux knfsd).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include	nfsfsGeode.def
include	nfsfsConstant.def
include	nfsfsVariable.def

include	nfsfsEntry.asm
include	nfsfsCall.asm
include	nfsfsInit.asm
include	nfsfsDisk.asm
include	nfsfsPath.asm
include	nfsfsIO.asm
