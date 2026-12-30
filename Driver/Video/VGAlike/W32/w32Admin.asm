COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		Tseng ET4000/W32 Video Driver
FILE:		w32Admin.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	VidSetAcc		set the mode, then set up the engine

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial revision

DESCRIPTION:
	The device set routine of the W32 driver: VidSetVESA, with the
	engine stopped before and set up after it.

	screen0::acceleration = true | false | fill | blt (default
	true): "fill" and "blt" allow one kind of operation only, to find
	which one is wrong on a card.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

VidSegment	Misc

w32IniCategory	char	"screen0",0
w32AccelKey	char	"acceleration",0

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		VidSetAcc
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the video mode for the selected device, then set up the
		W32 engine for that mode.

CALLED BY:	EXTERNAL
		VidSetDevice
		VidUnsuspend

PASS:		ds	- dgroup, as VidSetDevice leaves it
		ss:[vesaMode] - the mode for the selected device

RETURN:		nothing

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
VidSetAcc	proc	near
	uses	ax, bx, cx, dx, ds, si, es, di, bp
	.enter
	call	far ptr W32Release
	call	VidSetVESA
	mov	ss:[w32AccelMode], W32ACCEL_HARDWARE
	mov	ss:[w32AccelOps], mask AEO_FILL or mask AEO_BLT
	mov	cx, cs
	mov	dx, offset w32AccelKey
	mov	ds, cx
	mov	si, offset w32IniCategory
	call	InitFileReadBoolean
	jnc	accelBoolean
	mov	cx, cs
	mov	dx, offset w32AccelKey
	mov	ds, cx
	mov	si, offset w32IniCategory
	segmov	es, dgroup, ax
	mov	di, offset w32IniValue
	mov	bp, INITFILE_DOWNCASE_CHARS or W32_INI_VALUE_SIZE
	call	InitFileReadString
	jc	accelDone		; no key: the default, the engine
	mov	al, mask AEO_FILL
	cmp	es:[w32IniValue], 'f'	; "fill"
	je	accelOne
	mov	al, mask AEO_BLT
	cmp	es:[w32IniValue], 'b'	; "blt"
	je	accelOne
	jmp	accelSoftware		; anything else is the safe end
accelOne:
	mov	ss:[w32AccelOps], al
	jmp	accelDone
accelBoolean:
	tst	al
	jnz	accelDone		; true: the default
accelSoftware:
	mov	ss:[w32AccelMode], W32ACCEL_SOFTWARE
accelDone:
	call	far ptr W32Setup
	.leave
	ret
VidSetAcc	endp

VidEnds		Misc
