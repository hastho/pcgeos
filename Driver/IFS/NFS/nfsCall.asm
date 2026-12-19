COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) blueway.Softworks 2026 -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		File System Drivers
FILE:		nfsCall.asm

ROUTINES:
	Name			Description
	----			-----------
    INT	NfsInitFrame		Clear a frame and set its function
    INT	NfsCallFrame		Have nfs4.geo execute a frame
    INT	NfsWorker		The worker thread
    INT	NfsPollChanges	Notify about changes made on the server
    INT	NfsCurDirId		ID of the thread's current directory
    INT	NfsFindDrive		Our table entry for a DriveStatusEntry
    INT	NfsPrepDisk		Store disk context in a frame
    INT	NfsPrepPath		Store a path and its context in a frame
    INT	NfsSendNotifications	Generate the notifications a frame asks for
    INT	NfsNotifyOpenClose	FCNT_OPEN / FCNT_CLOSE, if enabled

AUTHOR:		OpenCode/Thomas Hass, Dec 2026 (from hostfsCall.asm)

DESCRIPTION:
	Talking to nfs4.geo.

	A request is a NfsFrame on the caller's stack. Callers do:
		lea	di, ss:[frame]
		mov	ax, HFF_xxx
		call	NfsInitFrame
		...fill in inputs...
		call	NfsCallFrame		; carry/ax = result
		...read outputs from ss:[di]...

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

Resident	segment	resource

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsInitFrame
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Clear a request frame and set its function.
CALLED BY:	INTERNAL
PASS:		ss:di	= NfsFrame
		ax	= NfsFunction
RETURN:		frame cleared, HFF_func set
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsInitFrame	proc	near
		uses	ax, cx, di, es
		.enter
		push	ax
		segmov	es, ss
		mov	cx, size NfsFrame
		clr	al
		rep	stosb
		pop	ax
		.leave
		mov	ss:[di].HFF_func, ax
		ret
NfsInitFrame	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsCallFrame
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Have nfs4.geo execute a request frame.
CALLED BY:	INTERNAL
PASS:		ss:di	= NfsFrame, inputs filled in
RETURN:		carry clear if successful (outputs in the frame)
		carry set on error:
			ax	= FileError
DESTROYED:	ax, bx, cx, dx, si

PSEUDO CODE/STRATEGY:
	The worker thread executes the frame; we wait for it. It is
	created on the first request. Requests are serialized: there is
	one connection per export, and nfs4.geo is not reentrant.

	ATTENTION: the worker may load geodes (nfs4.geo, the socket
	library and its drivers) while we wait. If our caller is itself
	loading a geode from an NFS drive and holds the kernel's geode
	lock, this deadlocks. Not an issue until geodes run from NFS
	drives; loading nfs4.geo at UI startup would avoid most of it.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsCallFrame	proc	near
		uses	ds, bp
		.enter
		segmov	ds, dgroup, ax
		PSem	ds, nfsCallSem, TRASH_AX_BX
		tst	ds:[nfsWorker]
		jnz	haveWorker
	;
	; First request: start the worker.
	;
		push	di
		mov	al, PRIORITY_STANDARD
		mov	cx, segment NfsWorker
		mov	dx, offset NfsWorker
		mov	di, NFS_WORKER_STACK
		mov	bp, handle 0
		call	ThreadCreate		; bx <- thread
		pop	di
		mov	ax, ERROR_INSUFFICIENT_MEMORY
		jc	failed
		mov	ds:[nfsWorker], bx
haveWorker:
	;
	; Hand the frame over and wait until the worker is done with it.
	;
		mov	ds:[nfsFrame].segment, ss
		mov	ds:[nfsFrame].offset, di
		mov	bx, ds:[nfsReqSem]
		call	ThreadVSem
		PSem	ds, nfsDoneSem, TRASH_AX_BX
		VSem	ds, nfsCallSem, TRASH_AX_BX
		mov	ax, ss:[di].HFF_result
		tst	ax
		jnz	error
		clc
done:
		.leave
		ret

failed:
		VSem	ds, nfsCallSem
error:
		stc
		jmp	done
NfsCallFrame	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsWorker
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The worker thread: load nfs4.geo, then execute each
		frame that NfsCallFrame hands over.
CALLED BY:	ThreadCreate
PASS:		ds	= dgroup
RETURN:		never
DESTROYED:	everything

PSEUDO CODE/STRATEGY:
	If nfs4.geo can't be loaded, every request fails with
	ERROR_DISK_UNAVAILABLE. Without a request for
	NFS_POLL_INTERVAL, look for changes made on the server.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
EC <LocalDefNLString	nfs4Name, <"EC NFS 4 Client Library", 0>		>
NEC<LocalDefNLString	nfs4Name, <"NFS 4 Client Library", 0>		>

NfsWorker	proc	far
	;
	; Load nfs4.geo from SP_SYSTEM.
	;
		call	FilePushDir
		mov	ax, SP_SYSTEM
		call	FileSetStandardPath
		jc	loaded
		clr	ax, bx			; any protocol
		segmov	ds, cs, si
		mov	si, offset nfs4Name
		call	GeodeUseLibrary		; bx <- library
		jc	loaded
		mov	ax, NFS4_ENTRY_CALL
		call	ProcGetLibraryEntry	; bx:ax <- Nfs4Call
		segmov	ds, dgroup, cx
		mov	ds:[nfsLibEntry].offset, ax
		mov	ds:[nfsLibEntry].segment, bx
loaded:
		call	FilePopDir

requestLoop:
		segmov	ds, dgroup, ax
		mov	bx, ds:[nfsReqSem]
		mov	cx, NFS_POLL_INTERVAL
		call	ThreadPTimedSem		; ax <- SemaphoreError
		cmp	ax, SE_TIMEOUT
		jne	haveRequest
		call	NfsPollChanges
		jmp	requestLoop
haveRequest:
		les	di, ds:[nfsFrame]
		mov	es:[di].HFF_result, ERROR_DISK_UNAVAILABLE
		tst	ds:[nfsLibEntry].segment
		jz	finished
	;
	; Nfs4Call(frame), Pascal convention: it clears HFF_result if
	; successful.
	;
		push	es, di
		pushdw	ds:[nfsLibEntry]
		call	PROCCALLFIXEDORMOVABLE_PASCAL
		segmov	ds, dgroup, ax
finished:
		VSem	ds, nfsDoneSem, TRASH_AX_BX
		jmp	requestLoop
NfsWorker	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsPollChanges
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Collect the changes nfs4 found on the server for each
		drive GEOS uses, and notify about each of them.
CALLED BY:	NfsWorker, when it had no request for a while
PASS:		nothing
RETURN:		nothing
DESTROYED:	ax, bx, cx, dx, si, di, ds, es

PSEUDO CODE/STRATEGY:
	We are the worker, so we call nfs4 directly. HFF_POLL_CHANGES
	returns one change at a time, ERROR_NO_MORE_FILES at the end.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsPollChanges proc	near
frame		local	NfsFrame
		.enter
		segmov	ds, dgroup, ax
		tst	ds:[nfsLibEntry].segment
		jz	done
		mov	bx, offset nfsDrives
		mov	cx, NFS_MAX_DRIVES
driveLoop:
		tst	ds:[bx].HFD_dse
		jz	nextDrive
		tst	ds:[bx].HFD_disk	; GEOS hasn't used it yet:
		jz	nextDrive		;  nothing is watched there
pollLoop:
		lea	di, ss:[frame]
		mov	ax, HFF_POLL_CHANGES
		call	NfsInitFrame
		mov	ax, ds:[bx].HFD_volume
		mov	ss:[di].HFF_volume, ax
		mov	ax, ds:[bx].HFD_disk
		mov	ss:[di].HFF_disk, ax
		push	bx, cx
		push	ss, di
		pushdw	ds:[nfsLibEntry]
		call	PROCCALLFIXEDORMOVABLE_PASCAL
		pop	bx, cx
		segmov	ds, dgroup, ax
		lea	di, ss:[frame]
		tst	ss:[di].HFF_result
		jnz	nextDrive
		call	NfsSendNotifications
		jmp	pollLoop
nextDrive:
		add	bx, size NfsDrive
		loop	driveLoop
done:
		.leave
		ret
NfsPollChanges endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsCurDirId
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Fetch the ID of the thread's current directory and
		its DirPathInfo.
CALLED BY:	INTERNAL
PASS:		nothing (only meaningful if the current path is on our
		drive, which the kernel guarantees for relative paths)
RETURN:		dx:ax	= directory ID
		cx	= DirPathInfo
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsCurDirId	proc	near
		uses	bx, ds
		.enter
		mov	bx, ss:[TPD_curPath]
		call	MemLock
		mov	ds, ax
		mov	cx, ds:[FP_pathInfo]
		mov	ax, ({NfsPathPrivate}ds:[FP_private]).HFPP_dirId.low
		mov	dx, ({NfsPathPrivate}ds:[FP_private]).HFPP_dirId.high
		call	MemUnlock
		.leave
		ret
NfsCurDirId	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsPrepDisk
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Store the volume, disk handle and drive status in a
		frame (the latter two for FEA_DISK and FEA_DRIVE_STATUS).
CALLED BY:	INTERNAL
PASS:		ss:di	= NfsFrame
		es:si	= DiskDesc
RETURN:		HFF_volume, HFF_disk, HFF_driveStatus set
		(HFF_volume = -1 if the drive isn't ours: nfs4 fails)
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsPrepDisk	proc	near
		uses	ax, bx, ds
		.enter
		mov	ss:[di].HFF_disk, si
		mov	bx, es:[si].DD_drive
		mov	ax, es:[bx].DSE_status
		mov	ss:[di].HFF_driveStatus, ax
		mov	ax, -1
		call	NfsFindDrive		; ds:bx <- our entry
		jc	haveVolume
		mov	ds:[bx].HFD_disk, si	; for change notifications
		mov	ax, ds:[bx].HFD_volume
haveVolume:
		mov	ss:[di].HFF_volume, ax
		.leave
		ret
NfsPrepDisk	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFindDrive
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find our table entry for a drive.
CALLED BY:	INTERNAL
PASS:		bx	= DriveStatusEntry offset
RETURN:		carry clear if found:
			ds:bx	= NfsDrive
		carry set if not one of ours
DESTROYED:	nothing else

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFindDrive	proc	near
		uses	ax, cx
		.enter
		segmov	ds, dgroup, ax
		mov	ax, bx
		mov	bx, offset nfsDrives
		mov	cx, NFS_MAX_DRIVES
findLoop:
		tst	ds:[bx].HFD_dse
		jz	next
		cmp	ds:[bx].HFD_dse, ax
		je	found
next:
		add	bx, size NfsDrive
		loop	findLoop
		stc
		jmp	done
found:
		clc
done:
		.leave
		ret
NfsFindDrive	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsPrepPath
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Store a path and its context in a frame.
CALLED BY:	INTERNAL
PASS:		ss:di	= NfsFrame
		ds:dx	= path (absolute if it starts with a backslash,
			  else relative to the thread's current directory)
		es:si	= DiskDesc
RETURN:		HFF_ds, HFF_dx, HFF_dirId, HFF_pathInfo, HFF_disk,
		HFF_driveStatus set
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsPrepPath	proc	near
		uses	ax, bx, cx, dx
		.enter
		mov	ss:[di].HFF_ds, ds
		mov	ss:[di].HFF_dx, dx
		call	NfsPrepDisk
		mov	bx, dx
		push	ds:[bx]			; first character
		call	NfsCurDirId		; dx:ax <- dir, cx <- path info
		mov	ss:[di].HFF_pathInfo, cx
		pop	bx
		cmp	bl, C_BACKSLASH
		je	done			; absolute: HFF_dirId stays 0
		mov	ss:[di].HFF_dirId.low, ax
		mov	ss:[di].HFF_dirId.high, dx
done:
		.leave
		ret
NfsPrepPath	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsSendNotifications
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Generate the file-change notifications nfs4 asked for.
CALLED BY:	INTERNAL, after a successful NfsCallFrame
PASS:		ss:di	= NfsFrame (HFF_disk set by NfsPrepDisk)
RETURN:		nothing
DESTROYED:	nothing (flags preserved)

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsSendNotifications	proc	near
		uses	ax, bx, cx, dx, si, ds
		.enter
		pushf
		mov	si, ss:[di].HFF_disk	; si <- disk handle
		segmov	ds, ss			; ds:bx <- name, if any
		mov	ax, ss:[di].HFF_notifyType
		tst	ax
		jz	second
		dec	ax
		mov	cx, ss:[di].HFF_notifyId.high
		mov	dx, ss:[di].HFF_notifyId.low
		lea	bx, ss:[di].HFF_notifyName
		call	FSDGenerateNotify
second:
		mov	ax, ss:[di].HFF_notify2Type
		tst	ax
		jz	done
		dec	ax
		mov	cx, ss:[di].HFF_notify2Id.high
		mov	dx, ss:[di].HFF_notify2Id.low
		lea	bx, ss:[di].HFF_notifyName
		call	FSDGenerateNotify
done:
		popf
		.leave
		ret
NfsSendNotifications	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsNotifyOpenClose
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Generate FCNT_OPEN or FCNT_CLOSE if someone asked for them.
CALLED BY:	NfsAllocOp, NfsHandleOp
PASS:		ax	= FCNT_OPEN or FCNT_CLOSE
		cx:dx	= file ID
		si	= disk handle
RETURN:		nothing
DESTROYED:	nothing (flags preserved)

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsNotifyOpenClose	proc	near
		uses	ax, bx, cx, dx
		.enter
		pushf
		call	FSDCheckOpenCloseNotifyEnabled
		jnc	done
		call	FSDGenerateNotify	; no name needed
done:
		popf
		.leave
		ret
NfsNotifyOpenClose	endp

Resident	ends
