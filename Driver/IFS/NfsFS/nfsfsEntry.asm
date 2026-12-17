COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) blueway.Softworks 2026 -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		File System Drivers
FILE:		nfsfsEntry.asm

ROUTINES:
	Name			Description
	----			-----------
    GLB	NfsFSStrategy		Entry point
    INT	NfsFSEntryCallFunction	Call a routine from the function table
    EXT	NfsFSDoNothing		Successful no-op
    EXT	NfsFSUnsupported	Unsupported function
    EXT	NfsFSTestDevice	Device is always present

DESCRIPTION:
	Driver table, function table and strategy routine.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

idata	segment

DriverTable	FSDriverInfoStruct <
	<				; FSDIS_common
	    <NfsFSStrategy>,		; DIS_strategy, all else default.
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
DefFSFunction NfsFSInit,		DR_INIT
DefFSFunction NfsFSExit,		DR_EXIT
DefFSFunction NfsFSDoNothing,		DR_SUSPEND
DefFSFunction NfsFSDoNothing,		DR_UNSUSPEND
DefFSFunction NfsFSTestDevice,		DRE_TEST_DEVICE
DefFSFunction NfsFSDoNothing,		DRE_SET_DEVICE
DefFSFunction NfsFSDiskID,		DR_FS_DISK_ID
DefFSFunction NfsFSDiskInit,		DR_FS_DISK_INIT
DefFSFunction NfsFSDoNothing,		DR_FS_DISK_LOCK
DefFSFunction NfsFSDoNothing,		DR_FS_DISK_UNLOCK
DefFSFunction NfsFSUnsupported,	DR_FS_DISK_FORMAT
DefFSFunction NfsFSDiskFindFree,	DR_FS_DISK_FIND_FREE
DefFSFunction NfsFSDiskInfo,		DR_FS_DISK_INFO
DefFSFunction NfsFSUnsupported,	DR_FS_DISK_RENAME
DefFSFunction NfsFSUnsupported,	DR_FS_DISK_COPY
DefFSFunction NfsFSDiskSave,		DR_FS_DISK_SAVE
DefFSFunction NfsFSDoNothing,		DR_FS_DISK_RESTORE
DefFSFunction NfsFSDoNothing,		DR_FS_CHECK_NET_PATH
DefFSFunction NfsFSCurPathSet,		DR_FS_CUR_PATH_SET
DefFSFunction NfsFSCurPathGetID,	DR_FS_CUR_PATH_GET_ID
DefFSFunction NfsFSDoNothing,		DR_FS_CUR_PATH_DELETE
DefFSFunction NfsFSDoNothing,		DR_FS_CUR_PATH_COPY
DefFSFunction NfsFSHandleOp,		DR_FS_HANDLE_OP
DefFSFunction NfsFSAllocOp,		DR_FS_ALLOC_OP
DefFSFunction NfsFSPathOp,		DR_FS_PATH_OP
DefFSFunction NfsFSCompareFiles,	DR_FS_COMPARE_FILES
DefFSFunction NfsFSFileEnum,		DR_FS_FILE_ENUM
DefFSFunction NfsFSDoNothing,		DR_FS_DRIVE_LOCK
DefFSFunction NfsFSDoNothing,		DR_FS_DRIVE_UNLOCK
if	DBCS_PCGEOS
DefFSFunction NfsFSDoNothing,		DR_FS_CONVERT_STRING
endif
CheckHack <($-fsFunctions)/2 eq FSFunction>


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFSStrategy
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Perform a function on our drive for the kernel.
CALLED BY:	Kernel
PASS:		di	= function to perform
		other args as appropriate
RETURN:		various and sundry.
DESTROYED:	?

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFSStrategy	proc	far
EC <		cmp	di, FSFunction					>
EC <		ERROR_AE	INVALID_FS_FUNCTION			>
EC <		test	di, 1						>
EC <		ERROR_NZ	INVALID_FS_FUNCTION			>
		shl	di			; *2 to get dwords
		add	di, offset fsFunctions
		FALL_THRU_ECN	NfsFSEntryCallFunction
NfsFSStrategy	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFSEntryCallFunction
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Call the function whose fptr is pointed to by cs:di.
CALLED BY:	NfsFSStrategy
PASS:		cs:di	= fptr.fptr.far
RETURN:		whatever
DESTROYED:	bp destroyed by this function before target function called

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFSEntryCallFunction proc ecnear
		.enter
		push	ss:[TPD_callVector].offset, ss:[TPD_dataAX], \
			ss:[TPD_dataBX]
		pushdw	cs:[di]
		call	PROCCALLFIXEDORMOVABLE_PASCAL
		pop	ss:[TPD_callVector].offset, ss:[TPD_dataAX], \
			ss:[TPD_dataBX]
		.leave
		ret
NfsFSEntryCallFunction endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		NfsFSDoNothing / NfsFSUnsupported / NfsFSTestDevice
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Trivial functions.
RETURN:		NfsFSDoNothing:	carry clear
		NfsFSUnsupported:	carry set, ax = ERROR_UNSUPPORTED_FUNCTION
		NfsFSTestDevice:	carry clear, ax = DP_PRESENT
DESTROYED:	nothing else

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
NfsFSDoNothing	proc	far
		clc
		ret
NfsFSDoNothing	endp

NfsFSUnsupported proc	far
		mov	ax, ERROR_UNSUPPORTED_FUNCTION
		stc
		ret
NfsFSUnsupported endp

NfsFSTestDevice proc	far
		mov	ax, DP_PRESENT
		clc
		ret
NfsFSTestDevice endp

Resident	ends
