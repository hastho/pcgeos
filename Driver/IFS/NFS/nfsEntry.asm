COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) blueway.Softworks 2026 -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		File System Drivers
FILE:		nfsEntry.asm

ROUTINES:
	Name			Description
	----			-----------
    GLB	NfsStrategy		Entry point
    INT	NfsEntryCallFunction	Call a routine from the function table
    EXT	NfsDoNothing		Successful no-op
    EXT	NfsUnsupported	Unsupported function
    EXT	NfsTestDevice	Device is always present

DESCRIPTION:
	Driver table, function table and strategy routine.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

idata	segment

DriverTable	FSDriverInfoStruct <
	<				; FSDIS_common
	    <NfsStrategy>,		; DIS_strategy, all else default.
	    DriverExtendedInfo
	>,
	FSD_FLAGS,
	0,				; FDIS_altStrat
	<
	    0,
	    0
	>				; FDIS_altProto
>
public DriverTable

idata	ends


Resident	segment	resource

DefFSFunction	macro	routine, constant
.assert ($-fsFunctions) eq constant*2, <Routine for constant in the wrong slot>
.assert (type routine eq far)
		fptr	routine
		endm

fsFunctions	label	fptr.far
DefFSFunction NfsInit,		DR_INIT
DefFSFunction NfsExit,		DR_EXIT
DefFSFunction NfsDoNothing,		DR_SUSPEND
DefFSFunction NfsDoNothing,		DR_UNSUSPEND
DefFSFunction NfsTestDevice,		DRE_TEST_DEVICE
DefFSFunction NfsDoNothing,		DRE_SET_DEVICE
DefFSFunction NfsDiskID,		DR_FS_DISK_ID
DefFSFunction NfsDiskInit,		DR_FS_DISK_INIT
DefFSFunction NfsDoNothing,		DR_FS_DISK_LOCK
DefFSFunction NfsDoNothing,		DR_FS_DISK_UNLOCK
DefFSFunction NfsUnsupported,	DR_FS_DISK_FORMAT
DefFSFunction NfsDiskFindFree,	DR_FS_DISK_FIND_FREE
DefFSFunction NfsDiskInfo,		DR_FS_DISK_INFO
DefFSFunction NfsUnsupported,	DR_FS_DISK_RENAME
DefFSFunction NfsUnsupported,	DR_FS_DISK_COPY
DefFSFunction NfsDiskSave,		DR_FS_DISK_SAVE
DefFSFunction NfsDoNothing,		DR_FS_DISK_RESTORE
DefFSFunction NfsDoNothing,		DR_FS_CHECK_NET_PATH
DefFSFunction NfsCurPathSet,		DR_FS_CUR_PATH_SET
DefFSFunction NfsCurPathGetID,	DR_FS_CUR_PATH_GET_ID
DefFSFunction NfsDoNothing,		DR_FS_CUR_PATH_DELETE
DefFSFunction NfsDoNothing,		DR_FS_CUR_PATH_COPY
DefFSFunction NfsHandleOp,		DR_FS_HANDLE_OP
DefFSFunction NfsAllocOp,		DR_FS_ALLOC_OP
DefFSFunction NfsPathOp,		DR_FS_PATH_OP
DefFSFunction NfsCompareFiles,	DR_FS_COMPARE_FILES
DefFSFunction NfsFileEnum,		DR_FS_FILE_ENUM
DefFSFunction NfsDoNothing,		DR_FS_DRIVE_LOCK
DefFSFunction NfsDoNothing,		DR_FS_DRIVE_UNLOCK
if	DBCS_PCGEOS
DefFSFunction NfsDoNothing,		DR_FS_CONVERT_STRING
endif
CheckHack <($-fsFunctions)/2 eq FSFunction>


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsStrategy
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Perform a function on our drive for the kernel.
CALLED BY:	Kernel
PASS:		di	= function to perform
		other args as appropriate
RETURN:		various and sundry.
DESTROYED:	?

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsStrategy	proc	far
EC <		cmp	di, FSFunction					>
EC <		ERROR_AE	INVALID_FS_FUNCTION			>
EC <		test	di, 1						>
EC <		ERROR_NZ	INVALID_FS_FUNCTION			>
		shl	di			; *2 to get dwords
		add	di, offset fsFunctions
		FALL_THRU_ECN	NfsEntryCallFunction
NfsStrategy	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsEntryCallFunction
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Call the function whose fptr is pointed to by cs:di.
CALLED BY:	NfsStrategy
PASS:		cs:di	= fptr.fptr.far
RETURN:		whatever
DESTROYED:	bp destroyed by this function before target function called

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsEntryCallFunction proc ecnear
		.enter
		push	ss:[TPD_callVector].offset, ss:[TPD_dataAX], \
			ss:[TPD_dataBX]
		pushdw	cs:[di]
		call	PROCCALLFIXEDORMOVABLE_PASCAL
		pop	ss:[TPD_callVector].offset, ss:[TPD_dataAX], \
			ss:[TPD_dataBX]
		.leave
		ret
NfsEntryCallFunction endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsDoNothing / NfsUnsupported / NfsTestDevice
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Trivial functions.
RETURN:		NfsDoNothing:	carry clear
		NfsUnsupported:	carry set, ax = ERROR_UNSUPPORTED_FUNCTION
		NfsTestDevice:	carry clear, ax = DP_PRESENT
DESTROYED:	nothing else

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsDoNothing	proc	far
		clc
		ret
NfsDoNothing	endp

NfsUnsupported proc	far
		mov	ax, ERROR_UNSUPPORTED_FUNCTION
		stc
		ret
NfsUnsupported endp

NfsTestDevice proc	far
		mov	ax, DP_PRESENT
		clc
		ret
NfsTestDevice endp

Resident	ends
