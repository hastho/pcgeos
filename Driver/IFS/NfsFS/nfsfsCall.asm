COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) blueway.Softworks 2026 -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		File System Drivers
FILE:		nfsfsCall.asm

ROUTINES:
	Name			Description
	----			-----------
    INT	NfsFsInitFrame		Clear a frame and set its function
    INT	NfsFsCallFrame		Have nfslib.geo execute a frame
    INT	NfsFsWorker		The worker thread
    INT	NfsFsPollChanges	Notify about changes made on the server
    INT	NfsFsCurDirId		ID of the thread's current directory
    INT	NfsFsFindDrive		Our table entry for a DriveStatusEntry
    INT	NfsFsPrepDisk		Store disk context in a frame
    INT	NfsFsPrepPath		Store a path and its context in a frame
    INT	NfsFsSendNotifications	Generate the notifications a frame asks for
    INT	NfsFsNotifyOpenClose	FCNT_OPEN / FCNT_CLOSE, if enabled

AUTHOR:		OpenCode/Thomas Hass, Dec 2026 (from hostfsCall.asm)

DESCRIPTION:
	Talking to nfslib.geo.

	A request is a NfsFsFrame on the caller's stack. Callers do:
		lea	di, ss:[frame]
		mov	ax, HFF_xxx
		call	NfsFsInitFrame
		...fill in inputs...
		call	NfsFsCallFrame		; carry/ax = result
		...read outputs from ss:[di]...

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

Resident	segment	resource

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsInitFrame
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Clear a request frame and set its function.
CALLED BY:	INTERNAL
PASS:		ss:di	= NfsFsFrame
		ax	= NfsFsFunction
RETURN:		frame cleared, HFF_func set
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFsInitFrame	proc	near
		uses	ax, cx, di, es
		.enter
		push	ax
		segmov	es, ss
		mov	cx, size NfsFsFrame
		clr	al
		rep	stosb
		pop	ax
		.leave
		mov	ss:[di].HFF_func, ax
		ret
NfsFsInitFrame	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsCallFrame
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Have nfslib.geo execute a request frame.
CALLED BY:	INTERNAL
PASS:		ss:di	= NfsFsFrame, inputs filled in
RETURN:		carry clear if successful (outputs in the frame)
		carry set on error:
			ax	= FileError
DESTROYED:	ax, bx, cx, dx, si

PSEUDO CODE/STRATEGY:
	The worker thread executes the frame; we wait for it. It is
	created on the first request. Requests are serialized: there is
	one connection per export, and nfslib.geo is not reentrant.

	ATTENTION: the worker may load geodes (nfslib.geo, the socket
	library and its drivers) while we wait. If our caller is itself
	loading a geode from an NFS drive and holds the kernel's geode
	lock, this deadlocks. Not an issue until geodes run from NFS
	drives; loading nfslib.geo at UI startup would avoid most of it.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFsCallFrame	proc	near
		uses	ds, bp
		.enter
		segmov	ds, dgroup, ax
		PSem	ds, nfsfsCallSem, TRASH_AX_BX
		tst	ds:[nfsfsWorker]
		jnz	haveWorker
	;
	; First request: start the worker.
	;
		push	di
		mov	al, PRIORITY_STANDARD
		mov	cx, segment NfsFsWorker
		mov	dx, offset NfsFsWorker
		mov	di, NFSFS_WORKER_STACK
		mov	bp, handle 0
		call	ThreadCreate		; bx <- thread
		pop	di
		mov	ax, ERROR_INSUFFICIENT_MEMORY
		jc	failed
		mov	ds:[nfsfsWorker], bx
haveWorker:
	;
	; Hand the frame over and wait until the worker is done with it.
	;
		mov	ds:[nfsfsFrame].segment, ss
		mov	ds:[nfsfsFrame].offset, di
		mov	bx, ds:[nfsfsReqSem]
		call	ThreadVSem
		PSem	ds, nfsfsDoneSem, TRASH_AX_BX
		VSem	ds, nfsfsCallSem, TRASH_AX_BX
		mov	ax, ss:[di].HFF_result
		tst	ax
		jnz	error
		clc
done:
		.leave
		ret

failed:
		VSem	ds, nfsfsCallSem
error:
		stc
		jmp	done
NfsFsCallFrame	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsWorker
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The worker thread: load nfslib.geo, then execute each
		frame that NfsFsCallFrame hands over.
CALLED BY:	ThreadCreate
PASS:		ds	= dgroup
RETURN:		never
DESTROYED:	everything

PSEUDO CODE/STRATEGY:
	If nfslib.geo can't be loaded, every request fails with
	ERROR_DISK_UNAVAILABLE. Without a request for
	NFSFS_POLL_INTERVAL, look for changes made on the server.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
EC <LocalDefNLString	nfslibName, <"EC NFS Library", 0>		>
NEC<LocalDefNLString	nfslibName, <"NFS Library", 0>		>

NfsFsWorker	proc	far
	;
	; Load nfslib.geo from SP_SYSTEM.
	;
		call	FilePushDir
		mov	ax, SP_SYSTEM
		call	FileSetStandardPath
		jc	loaded
		clr	ax, bx			; any protocol
		segmov	ds, cs, si
		mov	si, offset nfslibName
		call	GeodeUseLibrary		; bx <- library
		jc	loaded
		mov	ax, NFSLIB_ENTRY_CALL
		call	ProcGetLibraryEntry	; bx:ax <- NfsLibCall
		segmov	ds, dgroup, cx
		mov	ds:[nfsfsLibEntry].offset, ax
		mov	ds:[nfsfsLibEntry].segment, bx
loaded:
		call	FilePopDir

requestLoop:
		segmov	ds, dgroup, ax
		mov	bx, ds:[nfsfsReqSem]
		mov	cx, NFSFS_POLL_INTERVAL
		call	ThreadPTimedSem		; ax <- SemaphoreError
		cmp	ax, SE_TIMEOUT
		jne	haveRequest
		call	NfsFsPollChanges
		jmp	requestLoop
haveRequest:
		les	di, ds:[nfsfsFrame]
		mov	es:[di].HFF_result, ERROR_DISK_UNAVAILABLE
		tst	ds:[nfsfsLibEntry].segment
		jz	finished
	;
	; NfsLibCall(frame), Pascal convention: it clears HFF_result if
	; successful.
	;
		push	es, di
		pushdw	ds:[nfsfsLibEntry]
		call	PROCCALLFIXEDORMOVABLE_PASCAL
		segmov	ds, dgroup, ax
finished:
		VSem	ds, nfsfsDoneSem, TRASH_AX_BX
		jmp	requestLoop
NfsFsWorker	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsPollChanges
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Collect the changes nfslib found on the server for each
		drive GEOS uses, and notify about each of them.
CALLED BY:	NfsFsWorker, when it had no request for a while
PASS:		nothing
RETURN:		nothing
DESTROYED:	ax, bx, cx, dx, si, di, ds, es

PSEUDO CODE/STRATEGY:
	We are the worker, so we call nfslib directly. HFF_POLL_CHANGES
	returns one change at a time, ERROR_NO_MORE_FILES at the end.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFsPollChanges proc	near
frame		local	NfsFsFrame
		.enter
		segmov	ds, dgroup, ax
		tst	ds:[nfsfsLibEntry].segment
		jz	done
		mov	bx, offset nfsfsDrives
		mov	cx, NFSFS_MAX_DRIVES
driveLoop:
		tst	ds:[bx].HFD_dse
		jz	nextDrive
		tst	ds:[bx].HFD_disk	; GEOS hasn't used it yet:
		jz	nextDrive		;  nothing is watched there
pollLoop:
		lea	di, ss:[frame]
		mov	ax, HFF_POLL_CHANGES
		call	NfsFsInitFrame
		mov	ax, ds:[bx].HFD_volume
		mov	ss:[di].HFF_volume, ax
		mov	ax, ds:[bx].HFD_disk
		mov	ss:[di].HFF_disk, ax
		push	bx, cx
		push	ss, di
		pushdw	ds:[nfsfsLibEntry]
		call	PROCCALLFIXEDORMOVABLE_PASCAL
		pop	bx, cx
		segmov	ds, dgroup, ax
		lea	di, ss:[frame]
		tst	ss:[di].HFF_result
		jnz	nextDrive
		call	NfsFsSendNotifications
		jmp	pollLoop
nextDrive:
		add	bx, size NfsFsDrive
		loop	driveLoop
done:
		.leave
		ret
NfsFsPollChanges endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsCurDirId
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
NfsFsCurDirId	proc	near
		uses	bx, ds
		.enter
		mov	bx, ss:[TPD_curPath]
		call	MemLock
		mov	ds, ax
		mov	cx, ds:[FP_pathInfo]
		mov	ax, ({NfsFsPathPrivate}ds:[FP_private]).HFPP_dirId.low
		mov	dx, ({NfsFsPathPrivate}ds:[FP_private]).HFPP_dirId.high
		call	MemUnlock
		.leave
		ret
NfsFsCurDirId	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsPrepDisk
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Store the volume, disk handle and drive status in a
		frame (the latter two for FEA_DISK and FEA_DRIVE_STATUS).
CALLED BY:	INTERNAL
PASS:		ss:di	= NfsFsFrame
		es:si	= DiskDesc
RETURN:		HFF_volume, HFF_disk, HFF_driveStatus set
		(HFF_volume = -1 if the drive isn't ours: nfslib fails)
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFsPrepDisk	proc	near
		uses	ax, bx, ds
		.enter
		mov	ss:[di].HFF_disk, si
		mov	bx, es:[si].DD_drive
		mov	ax, es:[bx].DSE_status
		mov	ss:[di].HFF_driveStatus, ax
		mov	ax, -1
		call	NfsFsFindDrive		; ds:bx <- our entry
		jc	haveVolume
		mov	ds:[bx].HFD_disk, si	; for change notifications
		mov	ax, ds:[bx].HFD_volume
haveVolume:
		mov	ss:[di].HFF_volume, ax
		.leave
		ret
NfsFsPrepDisk	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsFindDrive
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find our table entry for a drive.
CALLED BY:	INTERNAL
PASS:		bx	= DriveStatusEntry offset
RETURN:		carry clear if found:
			ds:bx	= NfsFsDrive
		carry set if not one of ours
DESTROYED:	nothing else

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFsFindDrive	proc	near
		uses	ax, cx
		.enter
		segmov	ds, dgroup, ax
		mov	ax, bx
		mov	bx, offset nfsfsDrives
		mov	cx, NFSFS_MAX_DRIVES
findLoop:
		tst	ds:[bx].HFD_dse
		jz	next
		cmp	ds:[bx].HFD_dse, ax
		je	found
next:
		add	bx, size NfsFsDrive
		loop	findLoop
		stc
		jmp	done
found:
		clc
done:
		.leave
		ret
NfsFsFindDrive	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsPrepPath
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Store a path and its context in a frame.
CALLED BY:	INTERNAL
PASS:		ss:di	= NfsFsFrame
		ds:dx	= path (absolute if it starts with a backslash,
			  else relative to the thread's current directory)
		es:si	= DiskDesc
RETURN:		HFF_ds, HFF_dx, HFF_dirId, HFF_pathInfo, HFF_disk,
		HFF_driveStatus set
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFsPrepPath	proc	near
		uses	ax, bx, cx, dx
		.enter
		mov	ss:[di].HFF_ds, ds
		mov	ss:[di].HFF_dx, dx
		call	NfsFsPrepDisk
		mov	bx, dx
		push	ds:[bx]			; first character
		call	NfsFsCurDirId		; dx:ax <- dir, cx <- path info
		mov	ss:[di].HFF_pathInfo, cx
		pop	bx
		cmp	bl, C_BACKSLASH
		je	done			; absolute: HFF_dirId stays 0
		mov	ss:[di].HFF_dirId.low, ax
		mov	ss:[di].HFF_dirId.high, dx
done:
		.leave
		ret
NfsFsPrepPath	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsSendNotifications
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Generate the file-change notifications nfslib asked for.
CALLED BY:	INTERNAL, after a successful NfsFsCallFrame
PASS:		ss:di	= NfsFsFrame (HFF_disk set by NfsFsPrepDisk)
RETURN:		nothing
DESTROYED:	nothing (flags preserved)

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFsSendNotifications	proc	near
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
NfsFsSendNotifications	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsNotifyOpenClose
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Generate FCNT_OPEN or FCNT_CLOSE if someone asked for them.
CALLED BY:	NfsFSAllocOp, NfsFSHandleOp
PASS:		ax	= FCNT_OPEN or FCNT_CLOSE
		cx:dx	= file ID
		si	= disk handle
RETURN:		nothing
DESTROYED:	nothing (flags preserved)

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFsNotifyOpenClose	proc	near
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
NfsFsNotifyOpenClose	endp

Resident	ends
