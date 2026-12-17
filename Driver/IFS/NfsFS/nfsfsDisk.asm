COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) blueway.Softworks 2026 -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		File System Drivers
FILE:		nfsfsDisk.asm

ROUTINES:
	Name			Description
	----			-----------
    EXT	NfsFSDiskID		DR_FS_DISK_ID
    EXT	NfsFSDiskInit		DR_FS_DISK_INIT
    EXT	NfsFSDiskInfo		DR_FS_DISK_INFO
    EXT	NfsFSDiskFindFree	DR_FS_DISK_FIND_FREE
    EXT	NfsFSDiskSave		DR_FS_DISK_SAVE
    INT	NfsFsGetVolumeName	Copy the volume name

DESCRIPTION:
	Each of our drives holds one always present "disk".

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

Resident	segment	resource

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFsGetVolumeName
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy a drive's name as volume name, space-padded to
		VOLUME_NAME_LENGTH.
CALLED BY:	NfsFSDiskInit, NfsFSDiskInfo
PASS:		es:di	= buffer for VOLUME_NAME_LENGTH chars
		bx	= DriveStatusEntry offset
RETURN:		es:di	= after the name
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFsGetVolumeName proc near
		uses	ax, bx, cx, si, ds
		.enter
		call	NfsFsFindDrive		; ds:bx <- our entry
		lea	si, ds:[bx].HFD_name
		jnc	haveName
		segmov	ds, cs
		mov	si, offset unknownName
haveName:
		mov	cx, VOLUME_NAME_LENGTH
copyLoop:
		lodsb
		tst	al
		jnz	storeIt
		dec	si			; stay on the null
		mov	al, ' '
storeIt:
		stosb
		loop	copyLoop
		.leave
		ret
NfsFsGetVolumeName endp

unknownName	char	0


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFSDiskID
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Identify the disk in one of our drives.
CALLED BY:	DR_FS_DISK_ID
PASS:		es:si	= DriveStatusEntry
RETURN:		carry clear
			cx:dx	= 32-bit disk ID (the root directory ID)
			al	= DiskFlags
			ah	= MediaType
		carry set if the drive isn't ours
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFSDiskID	proc	far
		uses	bx, ds
		.enter
		mov	bx, si
		call	NfsFsFindDrive		; ds:bx <- our entry
		jc	done
		mov	cx, ds:[bx].HFD_rootId.high
		mov	dx, ds:[bx].HFD_rootId.low
	; ATTENTION: read-only for now; add DF_WRITABLE with write support.
		mov	ax, mask DF_ALWAYS_VALID or \
				(MEDIA_FIXED_DISK shl 8)
		clc
done:
		.leave
		ret
NfsFSDiskID	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFSDiskInit
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Fill in the volume label of a new DiskDesc.
CALLED BY:	DR_FS_DISK_INIT
PASS:		es:si	= DiskDesc
RETURN:		carry clear
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFSDiskInit	proc	far
		uses	bx, di
		.enter
		mov	bx, es:[si].DD_drive
		lea	di, es:[si].DD_volumeLabel
		call	NfsFsGetVolumeName
		clc
		.leave
		ret
NfsFSDiskInit	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFSDiskInfo
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Return information about the disk.
CALLED BY:	DR_FS_DISK_INFO
PASS:		bx:cx	= DiskInfoStruct to fill
		es:si	= DiskDesc
RETURN:		carry set on error (ax = FileError)
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFSDiskInfo	proc	far
frame		local	NfsFsFrame
		uses	bx, cx, dx, si, di, es
		.enter
		push	bx, cx			; DiskInfoStruct
		lea	di, ss:[frame]
		mov	ax, HFF_DISK_INFO
		call	NfsFsInitFrame
		call	NfsFsPrepDisk
		mov	ax, es:[si].DD_drive
		push	ax
		call	NfsFsCallFrame
		pop	dx			; dx <- DriveStatusEntry
		pop	es, bx			; es:bx <- DiskInfoStruct
		jc	done
		mov	es:[bx].DIS_blockSize, 512
		mov	ax, ss:[di].HFF_ax
		mov	es:[bx].DIS_freeSpace.low, ax
		mov	ax, ss:[di].HFF_dx
		mov	es:[bx].DIS_freeSpace.high, ax
		mov	ax, ss:[di].HFF_bx
		mov	es:[bx].DIS_totalSpace.low, ax
		mov	ax, ss:[di].HFF_cx
		mov	es:[bx].DIS_totalSpace.high, ax
		lea	di, es:[bx].DIS_name
		mov	bx, dx
		call	NfsFsGetVolumeName
		mov	{char}es:[di], 0
		clc
done:
		.leave
		ret
NfsFSDiskInfo	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFSDiskFindFree
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Return the free space on the disk.
CALLED BY:	DR_FS_DISK_FIND_FREE
PASS:		es:si	= DiskDesc
RETURN:		carry clear: dx:ax = bytes free
		carry set: ax = FileError
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFSDiskFindFree proc	far
frame		local	NfsFsFrame
		uses	bx, cx, si, di
		.enter
		lea	di, ss:[frame]
		mov	ax, HFF_DISK_INFO
		call	NfsFsInitFrame
		call	NfsFsPrepDisk
		call	NfsFsCallFrame
		jc	done
		mov	ax, ss:[di].HFF_ax
		mov	dx, ss:[di].HFF_dx
done:
		.leave
		ret
NfsFSDiskFindFree endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFSDiskSave
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Nothing to save: there is only one disk.
CALLED BY:	DR_FS_DISK_SAVE
RETURN:		cx = 0, carry clear
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFSDiskSave	proc	far
		clr	cx			; clears carry
		ret
NfsFSDiskSave	endp

Resident	ends
