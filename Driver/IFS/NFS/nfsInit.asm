COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) blueway.Softworks 2026 -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		File System Drivers
FILE:		nfsInit.asm

AUTHOR:		OpenCode/Thomas Hass, Dec 2026 (from hostfsInit.asm)

ROUTINES:
	Name			Description
	----			-----------
    EXT	NfsInit		DR_INIT: register the drives
    EXT	NfsExit		DR_EXIT

DESCRIPTION:
	Initialization and exit.

	At boot we must not touch the network: the socket library needs
	the UI, which is not loaded yet. So we only create the drives
	listed in GEOS.INI. nfs4.geo connects on the first request.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

Init	segment	resource

nfsKeyStr	char	'nfs', 0
drivesKeyStr	char	'drives', 0


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsInit
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Register ourselves and create a drive for each export
		listed in GEOS.INI.
CALLED BY:	DR_INIT
PASS:		nothing
RETURN:		carry set if we can't run (the driver is unloaded again)
DESTROYED:	ax, bx, cx, dx, si, di, ds, es

PSEUDO CODE/STRATEGY:
	Every valid line of [nfs] drives = { NAME=SERVER:/EXPORT ... }
	becomes a drive. With no drive configured we fail, so we're
	unloaded.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	FR	11/ 6/26	Initial version (HostFS)
	TH	12/17/26	NFS version: no host interface

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsInit	proc	far
		.enter
	;
	; Register ourselves, so the drives have an FSD to point to.
	;
		mov	cx, segment NfsStrategy
		mov	dx, offset NfsStrategy
		mov	ax, FSD_FLAGS
		mov	bx, handle 0
		clr	di			; no private data with disks
		call	FSDRegister
		segmov	ds, dgroup, ax
		mov	ds:[nfsFSD], dx
	;
	; The worker's request semaphore (see NfsWorker), owned by us.
	;
		clr	bx
		call	ThreadAllocSem		; bx <- semaphore
		mov	ax, handle 0
		call	HandleModifyOwner
		mov	ds:[nfsReqSem], bx
	;
	; Create the configured drives.
	;
		segmov	ds, cs, cx
		mov	si, offset nfsKeyStr	; ds:si <- category
		mov	dx, offset drivesKeyStr	; cx:dx <- key
		mov	di, cs
		mov	ax, offset NfsInitDriveCallback
		clr	bx			; bx <- drives so far
		push	bp
		mov	bp, IFCC_INTACT shl offset IFRF_CHAR_CONVERT
		call	InitFileEnumStringSection
		pop	bp
		tst	bx
		jz	noDrives
		clc
done:
		.leave
		ret

noDrives:
		segmov	ds, dgroup, ax
		mov	dx, ds:[nfsFSD]
		call	FSDUnregister
		stc
		jmp	done
NfsInit	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsInitDriveCallback
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Create the drive for one line of [nfs] drives.
CALLED BY:	NfsInit via InitFileEnumStringSection
PASS:		ds:si	= the line ("NAME=SERVER:/EXPORT", null-terminated)
		cx	= its length
		bx	= number of drives created so far
RETURN:		bx	= number of drives created so far
		carry clear (continue), set to stop when the table is full
DESTROYED:	ax, cx, dx, di, si, bp, ds, es

PSEUDO CODE/STRATEGY:
	The name is the text before '=', without spaces around it. Lines
	without '=' or with an empty name are skipped. nfs4.geo skips
	the same lines (NfsReadVolume), so the volume number of a drive,
	its index in our table, is also the index of its line there.

	nfs4.geo checks the server and export only on the first
	request: a bad entry gives a drive that reports
	ERROR_DISK_UNAVAILABLE.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsInitDriveCallback proc far
		cmp	bx, NFS_MAX_DRIVES
		jae	full
		jcxz	done			; empty line
	;
	; es:di <- the name field of our entry.
	;
		mov	ax, size NfsDrive
		mul	bx
		mov	di, ax
		add	di, offset nfsDrives	; dgroup:di <- our entry
		segmov	es, dgroup, ax
		push	di
		add	di, offset HFD_name
	;
	; Copy the name: skip leading spaces, stop at '=', drop trailing
	; spaces. dx counts the chars stored, bp the room left.
	;
skipSpace:
		lodsb
		cmp	al, ' '
		je	skipSpace
		clr	dx
		mov	bp, DRIVE_NAME_MAX_LENGTH - 1
copyName:
		tst	al
		jz	skip			; no '=': not a drive line
		cmp	al, '='
		je	haveName
		tst	bp
		jz	nextChar		; name too long: cut it
		stosb
		inc	dx
		dec	bp
nextChar:
		lodsb
		jmp	copyName
haveName:
trimLoop:
		tst	dx
		jz	skip			; empty name
		cmp	{char}es:[di-1], ' '
		jne	terminate
		dec	di
		dec	dx
		jmp	trimLoop
terminate:
		mov	{char}es:[di], 0
		pop	di
	;
	; Fill in our entry and create the drive.
	;
		segmov	ds, dgroup, ax
		mov	ds:[di].HFD_volume, bx
		mov	ds:[di].HFD_rootId.high, NFS_ROOT_ID_HIGH
		mov	ds:[di].HFD_rootId.low, bx
		push	bx
		mov	al, -1			; next free drive number
		mov	ah, MEDIA_FIXED_DISK
		mov	cx, NFS_DRIVE_STATUS
		mov	dx, ds:[nfsFSD]
		lea	si, ds:[di].HFD_name
		push	di
		call	FSDInitDrive		; dx <- DriveStatusEntry
		pop	di
		pop	bx
		segmov	ds, dgroup, ax
		mov	ds:[di].HFD_dse, dx
		inc	bx
done:
		clc
		ret
skip:
		pop	di
		clc
		ret
full:
		stc
		ret
NfsInitDriveCallback endp

Init	ends


Resident	segment	resource

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsExit
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Finish with the filesystem.
CALLED BY:	DR_EXIT
PASS:		nothing
RETURN:		carry clear
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	ATTENTION: the worker thread and nfs4.geo stay until GEOS
	exits; the server drops the connection then. Stopping the worker
	here needs a "quit" request for it.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsExit	proc	far
		clc
		ret
NfsExit	endp

Resident	ends
