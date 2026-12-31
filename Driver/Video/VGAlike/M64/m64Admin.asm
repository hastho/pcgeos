COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		ATI Mach64 Video Driver
FILE:		m64Admin.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	VidSetAcc		set the mode, then set up the Mach64 for it

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial revision

DESCRIPTION:
	The device set routine of the Mach64 driver: VGA8's VidSetVESA,
	with the engine handed back before and set up after it.

	screen0::acceleration = true | false | fill | blt | line | mono
	(default true): "fill", "blt", "line" and "mono" allow one kind of
	operation only, to find which one is wrong on a card.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

VidSegment	Misc

m64IniCategory	char	"screen0",0
m64AccelKey	char	"acceleration",0
m64CursorKey	char	"hardwareCursor",0

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		VidSetAcc
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the video mode for the selected device, then set up the
		Mach64 engine for that mode.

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
	call	far ptr M64Release
	call	VidSetVESA
	call	AccVirtSetMode		; a screen larger than the mode ?
	mov	ss:[m64IniCursor], 0	; screen0::hardwareCursor, off
	mov	cx, cs			;  unless the ini file says true
	mov	dx, offset m64CursorKey
	mov	ds, cx
	mov	si, offset m64IniCategory
	call	InitFileReadBoolean
	jc	cursorDone
	mov	ss:[m64IniCursor], al
cursorDone:
	mov	ss:[m64AccelMode], M64ACCEL_HARDWARE
	mov	ss:[m64AccelOps], mask AEO_FILL or mask AEO_BLT or \
				mask AEO_LINE or mask AEO_EXPAND
	mov	cx, cs
	mov	dx, offset m64AccelKey
	mov	ds, cx
	mov	si, offset m64IniCategory
	call	InitFileReadBoolean
	jnc	accelBoolean
	mov	cx, cs
	mov	dx, offset m64AccelKey
	mov	ds, cx
	mov	si, offset m64IniCategory
	segmov	es, dgroup, ax
	mov	di, offset m64IniValue
	mov	bp, INITFILE_DOWNCASE_CHARS or M64_INI_VALUE_SIZE
	call	InitFileReadString
	jc	accelDone		; no key: the default, the engine
	mov	al, mask AEO_FILL
	cmp	es:[m64IniValue], 'f'	; "fill"
	je	accelOne
	mov	al, mask AEO_BLT
	cmp	es:[m64IniValue], 'b'	; "blt"
	je	accelOne
	mov	al, mask AEO_LINE
	cmp	es:[m64IniValue], 'l'	; "line"
	je	accelOne
	mov	al, mask AEO_EXPAND
	cmp	es:[m64IniValue], 'm'	; "mono"
	je	accelOne
	jmp	accelSoftware		; anything else is the safe end
accelOne:
	mov	ss:[m64AccelOps], al
	jmp	accelDone
accelBoolean:
	tst	al
	jnz	accelDone		; true: the default
accelSoftware:
	mov	ss:[m64AccelMode], M64ACCEL_SOFTWARE
accelDone:
	call	far ptr M64VirtStart	; before the pointer is placed
	call	far ptr M64Setup
	.leave
	ret
VidSetAcc	endp

VidEnds		Misc
