COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		ATI Mach32 Video Driver
FILE:		m32Admin.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	VidSetAcc		set the mode, then set up the Mach32 for it

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial revision

DESCRIPTION:
	The device set routine of the Mach32 driver: VGA16's VidSetVESA,
	with the engine handed back before and set up after it.

	screen0::atiAcceleration = true | false | fill | blt | line | mono
	(default true): "fill", "blt", "line" and "mono" allow one kind of
	operation only, to find which one is wrong on a card.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

VidSegment	Misc

m32IniCategory	char	"screen0",0
m32AccelKey	char	"atiAcceleration",0
m32CursorKey	char	"atiHardwareCursor",0

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		VidSetAcc
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the video mode for the selected device, then set up the
		Mach32 engine for that mode.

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
	call	far ptr M32Release
	call	VidSetVESA
	mov	ss:[m32IniCursor], 0	; screen0::atiHardwareCursor, off
	mov	cx, cs			;  unless the ini file says true
	mov	dx, offset m32CursorKey
	mov	ds, cx
	mov	si, offset m32IniCategory
	call	InitFileReadBoolean
	jc	cursorDone
	mov	ss:[m32IniCursor], al
cursorDone:
	mov	ss:[m32AccelMode], M32ACCEL_HARDWARE
	mov	ss:[m32AccelOps], mask AEO_FILL or mask AEO_BLT or \
				mask AEO_LINE or mask AEO_EXPAND
	mov	cx, cs
	mov	dx, offset m32AccelKey
	mov	ds, cx
	mov	si, offset m32IniCategory
	call	InitFileReadBoolean
	jnc	accelBoolean
	mov	cx, cs
	mov	dx, offset m32AccelKey
	mov	ds, cx
	mov	si, offset m32IniCategory
	segmov	es, dgroup, ax
	mov	di, offset m32IniValue
	mov	bp, INITFILE_DOWNCASE_CHARS or M32_INI_VALUE_SIZE
	call	InitFileReadString
	jc	accelDone		; no key: the default, the engine
	mov	al, mask AEO_FILL
	cmp	es:[m32IniValue], 'f'	; "fill"
	je	accelOne
	mov	al, mask AEO_BLT
	cmp	es:[m32IniValue], 'b'	; "blt"
	je	accelOne
	mov	al, mask AEO_LINE
	cmp	es:[m32IniValue], 'l'	; "line"
	je	accelOne
	mov	al, mask AEO_EXPAND
	cmp	es:[m32IniValue], 'm'	; "mono"
	je	accelOne
	jmp	accelSoftware		; anything else is the safe end
accelOne:
	mov	ss:[m32AccelOps], al
	jmp	accelDone
accelBoolean:
	tst	al
	jnz	accelDone		; true: the default
accelSoftware:
	mov	ss:[m32AccelMode], M32ACCEL_SOFTWARE
accelDone:
	call	far ptr M32Setup
	.leave
	ret
VidSetAcc	endp

VidEnds		Misc
