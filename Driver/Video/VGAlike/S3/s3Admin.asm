COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		S3 Video Driver
FILE:		s3Admin.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	VidSetAcc		set the video mode, then the S3 hardware for it

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial revision


DESCRIPTION:
	The device set routine.

	VidSetDevice and VidUnsuspend call whatever the vidSetRoutines table
	names, and for this driver that is VidSetAcc (see vga8Tables.asm, where
	the table entry is chosen under ifdef ACC_HW_POINTER).  It does what
	VGA8's VidSetVESA does, and then lets S3Setup work out which S3
	hardware the new mode can use.

	Nothing here is S3 specific except the ini options and the call to
	S3Setup, and VidTestDevice still uses VGA8's VidTestVESA: the driver
	offers the same VESA modes as VGA8, so a card that is not an S3 is
	detected and driven as the VESA card it is.  S3 features are switched on
	only after the chip has been identified.

	Both ini keys are in the "screen0" category, next to the
	bigMousePointer key that VidSetVESA reads.  GEOS ignores spaces
	in category names, so that is the [screen 0] section with the
	driver= key; a separate [screen0] section is not read.  A missing
	key means the default.  screen0::acceleration is stored as
	s3AccelMode, which selects the engine operations.  See the
	acceleration policy block of s3Constant.def and s3.dox.

	This file is in the VideoMisc resource, like vga8Admin.asm.  Fixed code
	is reached with a far call, and driver variables are reached through ss,
	which points at dgroup in movable code.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

VidSegment	Misc

s3IniCategory	char	"screen0",0
s3HwCursorKey	char	"hardwareCursor",0
s3AccelKey	char	"acceleration",0

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		VidSetAcc
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the video mode for the selected device, then set up the S3
		hardware for that mode.

CALLED BY:	EXTERNAL
		VidSetDevice
		VidUnsuspend

PASS:		ds	- dgroup, as VidSetDevice leaves it
		ss:[vesaMode] - the mode for the selected device

RETURN:		nothing
		cs:[s3Caps], cs:[s3Status] and cs:[accCursorUsable] say what the
		hardware can do, and what the driver has switched on

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		1.  S3ReleaseChip, in fixed code: if a previous mode left the
		    cursor on and CR40 and ADVFUNC_CNTL switched on, hand them
		    back first.  VidSetVESA is about to change the mode while the
		    cursor hardware is reading a map that the new mode will
		    reassign.  On the first call, and after any refusal, this
		    does nothing at all.
		2.  VidSetVESA, unchanged: it sets the VESA mode, reads the
		    controller and mode information blocks, works out the memory
		    windows and loads the palette.
		3.  The two ini options.  They are read after the mode is set so
		    that VidSetVESA runs with the registers it was given, and
		    before S3Setup so that it can act on them.
		4.  S3Setup, in fixed code, which identifies the chip, switches
		    on Enhanced mode, reserves the video RAM it needs and programs
		    the cursor.

		The routine is entered through the same table as VidSetVESA and
		keeps the same register discipline, because VidUnsuspend calls it
		and expects nothing to be destroyed.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
VidSetAcc	proc	near
	uses	ax, bx, cx, dx, ds, si, es
	.enter

	; --- hand the chip back to the BIOS before the mode changes

	call	far ptr S3ReleaseChip

	; --- the mode, and everything the 8-bit VESA driver does with it

	call	VidSetVESA
ifdef	ACC_VIRTUAL
	call	S3VirtSetMode
endif

	; --- screen0::hardwareCursor, off unless the ini file says
	; otherwise.  The 86C928 path programs a Bt485 RAMDAC, and a 928 card
	; with a different RAMDAC would get a wrong pointer (s3.dox 7.7).

	mov	ss:[s3IniCursor], 0
	mov	cx, cs
	mov	dx, offset s3HwCursorKey
	mov	ds, cx
	mov	si, offset s3IniCategory
	call	InitFileReadBoolean
	jc	cursorDefault
	mov	ss:[s3IniCursor], al
cursorDefault:

	; --- screen0::acceleration, the engine unless the ini file says
	; otherwise: the user chose the S3 driver for its engine, and the
	; engine is used only if the chip passes the check in S3EngineSetup.
	; Read as a boolean first, because true and false are how the key is
	; written most of the time; a value that is not a boolean is then read
	; as text, which is what makes "diagnostic" available.  A value the
	; driver does not know selects software drawing, the safe end.  What
	; comes out is a request, not a capability: see the acceleration policy
	; block of s3Constant.def.

	mov	ss:[s3AccelMode], S3ACCEL_HARDWARE
	mov	ss:[s3AccelOps], mask AEO_FILL or mask AEO_BLT or \
				mask AEO_LINE or mask AEO_EXPAND
	mov	cx, cs
	mov	dx, offset s3AccelKey
	mov	ds, cx
	mov	si, offset s3IniCategory
	call	InitFileReadBoolean
	jnc	accelBoolean

	; No key, or a value that is not a boolean.  InitFileReadString takes
	; the buffer in es:di and its size in bp, and leaves both alone, the
	; way Driver/Task/NonTS/nontsStart.asm uses it; downcasing the value
	; here means the test below is one comparison per word.

	mov	cx, cs
	mov	dx, offset s3AccelKey
	mov	ds, cx
	mov	si, offset s3IniCategory
	segmov	es, dgroup, ax
	mov	di, offset s3IniValue
	mov	bp, INITFILE_DOWNCASE_CHARS or S3_INI_VALUE_SIZE
	call	InitFileReadString
	jc	accelDone		; no key: the default, the engine
	cmp	es:[s3IniValue], 'd'	; "diagnostic"
	je	accelDiagnostic
	cmp	es:[s3IniValue], 'f'	; "fill": only fills on the engine
	je	accelFill
	cmp	es:[s3IniValue], 'b'	; "blt": only BitBLTs on the engine
	je	accelBlt
	cmp	es:[s3IniValue], 'l'	; "line": only lines on the engine
	je	accelLine
	cmp	es:[s3IniValue], 'm'	; "mono": only 1-bit data (text)
	je	accelMono
	cmp	es:[s3IniValue], 'e'	; "emulated", the spelling the Basebox
	je	accelDiagnostic		; notes use for the same mode
	jmp	accelSoftware		; anything else is the safe end

accelDiagnostic:
	mov	ss:[s3AccelMode], S3ACCEL_DIAGNOSTIC
	jmp	accelDone

accelFill:
	mov	ss:[s3AccelOps], mask AEO_FILL
	jmp	accelDone
accelBlt:
	mov	ss:[s3AccelOps], mask AEO_BLT
	jmp	accelDone
accelLine:
	mov	ss:[s3AccelOps], mask AEO_LINE
	jmp	accelDone
accelMono:
	mov	ss:[s3AccelOps], mask AEO_EXPAND
	jmp	accelDone

accelBoolean:
	tst	al
	jnz	accelDone	; true: the default
accelSoftware:
	mov	ss:[s3AccelMode], S3ACCEL_SOFTWARE
accelDone:

	; --- the S3 hardware for the mode we now have

ifdef	ACC_VIRTUAL
	call	far ptr S3VirtStart
endif
	call	far ptr S3Setup

	.leave
	ret
VidSetAcc	endp

ifdef	ACC_VIRTUAL

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3VirtSetMode
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Make the screen larger than the video mode, if the ini file
		asks for it and the card can do it.

CALLED BY:	INTERNAL
		VidSetAcc, after VidSetVESA

PASS:		ss:[modeInfo], ss:[vesaInfo] and ss:[DriverTable] for the mode

RETURN:		ss:[virtOn]
		ss:[DriverTable], ss:[modeInfo].VMI_scanSize changed

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
s3VirtWidthKey	char	"virtualWidth",0
s3VirtHeightKey	char	"virtualHeight",0

VIRT_MAX_WIDTH	=	1280			; the buffers of the driver
VIRT_MAX_HEIGHT	=	1024

S3VirtSetMode	proc	near
	uses	ax, bx, cx, dx, si, di, ds, es
	.enter

	clr	ax
	mov	ss:[virtOn], al
	mov	ss:[virtX], ax
	mov	ss:[virtY], ax

	segmov	ds, cs, cx
	mov	si, offset s3IniCategory
	mov	dx, offset s3VirtWidthKey
	call	InitFileReadInteger
	LONG jc	done
	mov	ss:[virtWidth], ax
	mov	cx, cs
	mov	dx, offset s3VirtHeightKey
	call	InitFileReadInteger
	LONG jc	done
	mov	ss:[virtHeight], ax

	; at least the size of the mode, and larger in one direction

	mov	bx, ss:[virtWidth]
	cmp	bx, ss:[DriverTable].VDI_pageW
	LONG jb	done
	ja	larger
	cmp	ax, ss:[DriverTable].VDI_pageH
	LONG je	done
larger:
	cmp	ax, ss:[DriverTable].VDI_pageH
	LONG jb	done
	cmp	ax, VIRT_MAX_HEIGHT
	LONG ja	done

	; only widths that every engine knows

	cmp	bx, ss:[DriverTable].VDI_pageW
	je	widthOK
	cmp	bx, 800
	je	widthOK
	cmp	bx, 1024
	je	widthOK
	cmp	bx, VIRT_MAX_WIDTH
	LONG jne done
widthOK:
	; the screen, a line for the test of the engine, and the blocks of
	; S3CheckMemory must fit into the video memory

	inc	ax
	mul	bx				; dxax = bytes
	add	ax, S3_CURSOR_MAP_SIZE + S3_SCRATCH_SIZE + S3_RESERVED_ALIGN
	adc	dx, 0
	cmp	dx, {word} ss:[vesaInfo+VESA_TOTAL_MEM]	; 64 KiB blocks
	jae	done				; also if it is not known

	call	far ptr S3VirtCheck		; makes the lines longer
	jc	done

	mov	ax, ss:[virtWidth]
	mov	ss:[modeInfo].VMI_scanSize, ax
	mov	ss:[DriverTable].VDI_bpScan, ax
	mov	ss:[DriverTable].VDI_pageW, ax
	mov	ax, ss:[virtHeight]
	mov	ss:[DriverTable].VDI_pageH, ax
	mov	ss:[DriverTable].VDI_displayType, SVGA8_DISPLAY_TYPE
	mov	ss:[virtOn], 1
done:
	.leave
	ret
S3VirtSetMode	endp

endif	; ACC_VIRTUAL

VidEnds		Misc
