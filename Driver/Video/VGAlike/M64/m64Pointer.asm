COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		ATI Mach64 Video Driver
FILE:		m64Pointer.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	M64PtrSetup		set the hardware cursor up after a mode set
	M64PtrOff		switch the hardware cursor off
	M64PtrOut		write a cursor register
	M64PtrDacColors		set the cursor colours of an ATI68860 RAMDAC
	M64PtrLoadMap		write the cursor map into video RAM
	M64PtrUpdate		place the cursor or switch it off
	AccPtrShapeChanged	the application has set a new pointer shape
	AccPtrHwDraw		show the hardware pointer at its position
	AccPtrHwErase		hide the hardware pointer

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial revision

DESCRIPTION:
	The hardware cursor of the Mach64 chips, linked to the VGA8 or VGA16
	pointer as
	the S3 and Mach32 cursors are: the pointer code keeps the position,
	hot spot and nesting bookkeeping and builds the pointer buffers, and
	calls this file instead of drawing into video RAM while
	accCursorUsable is set.

	The cursor map is 64 x 64 pixels, 2 bits a pixel, 16 bytes a line,
	1024 bytes in video RAM [XF mach64curs.c].  Pixel n of a word is in
	bits 2n+1 - 2n: 00 colour 0, 01 colour 1, 10 transparent, 11 the
	screen pixel inverted [XF, 86Box].  The map is the first KiB after
	the screen.  The engine uses only the last line of video RAM
	(m64Engine.asm), and M64PtrSetup keeps two lines free above it.

	The cursor registers are written through I/O, so the cursor does
	not need the register window of the engine.  The GX and CX have an
	external RAMDAC, as XFree86 handles it: with an ATI68860 the cursor
	colours are in the RAMDAC, an IBM RGB514 has a cursor of its own
	and keeps the software pointer here, and the others take the
	colours from CUR_CLR0/1 as the later chips do.

	screen0::hardwareCursor = true switches the hardware cursor on;
	the default is the software pointer.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

.386

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64PtrSetup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the hardware cursor up for the mode just set.

CALLED BY:	INTERNAL
		M64Setup

PASS:		cs:[m64IniCursor], cs:[m64Found], cs:[m64ChipId],
		cs:[vesaInfo], cs:[modeInfo]

RETURN:		cs:[accCursorUsable] set if the hardware cursor draws the
		pointer

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The map is the first KiB after the screen.  It and the two
		lines after it must be in video RAM, so that it stays clear
		of the last line, where the engine tests.  CUR_OFFSET takes
		the map address in units of 8 bytes.  The window must have
		64 KiB granularity.

		Colour 0 is black and colour 1 white: bits 31-8 are red,
		green and blue, bits 7-0 the colour index of 256-colour
		modes [XF], 0Fh = white in the PC/GEOS palette.

		GX and CX: the RAMDAC type is CONFIG_STAT0 bits 11-9 [XF
		mach64.c].  Type 1 (IBM RGB514) has its own cursor, which
		this driver does not program; type 5 (ATI68860) takes the
		cursor colours in the RAMDAC (M64PtrDacColors).

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64PtrSetup	proc	near
		uses	eax, bx, cx, dx
		.enter
		clr	cs:[accCursorUsable]
		tst	cs:[m64IniCursor]
		LONG jz	done
		tst	cs:[m64Found]
		LONG jz	done
		mov	cs:[m64DacType], M64_DAC_INTERNAL
		cmp	cs:[m64ChipId], M64_CHIP_GX	; external RAMDAC
		je	external
		cmp	cs:[m64ChipId], M64_CHIP_CX
		jne	internal
external:
		mov	ax, M64_SIO_CONFIG_STAT0 or (M64_BIO_CONFIG_STAT0 shl 8)
		call	M64PortOf
		in	ax, dx
		mov	cl, 9
		shr	ax, cl
		andnf	al, 7				; CFG_INIT_DAC_TYPE
		cmp	al, M64_DAC_IBMRGB514		; a cursor of its own
		LONG je	done
		mov	cs:[m64DacType], al
internal:
		call	M64PtrOff
		cmp	cs:[modeInfo].VMI_winGran, 64
		LONG jne done
		;
		; The map: the first whole KiB after the screen.
		;
		mov	ax, cs:[DriverTable].VDI_pageH
		mul	cs:[modeInfo].VMI_scanSize	; dx:ax = end of the screen
		add	ax, M64_CURSOR_MAP_SIZE - 1
		adc	dx, 0
		andnf	ax, not (M64_CURSOR_MAP_SIZE - 1)
		mov	cs:[m64MapPage], dx
		mov	cs:[m64MapOffset], ax
		;
		; The map and two lines after it must be in video RAM.
		;
		add	ax, M64_CURSOR_MAP_SIZE
		adc	dx, 0
		add	ax, cs:[modeInfo].VMI_scanSize
		adc	dx, 0
		add	ax, cs:[modeInfo].VMI_scanSize
		adc	dx, 0
		cmp	dx, {word} cs:[vesaInfo+VESA_TOTAL_MEM]	; 64 KiB blocks
		LONG ja	done
		jb	fits
		tst	ax
		LONG jnz done
fits:
		;
		; CUR_OFFSET: the map address / 8, bits 15-0 and 19-16.
		;
		mov	ax, cs:[m64MapOffset]
		shr	ax, 1
		shr	ax, 1
		shr	ax, 1
		mov	dx, cs:[m64MapPage]
		mov	cx, dx
		shl	cx, 13				; page bits 2-0
		or	ax, cx
		mov	cs:[m64CurOffLow], ax
		shr	dx, 1
		shr	dx, 1
		shr	dx, 1
		mov	cs:[m64CurOffHigh], dx

		mov	bx, M64_SIO_CUR_CLR0 or (M64_BIO_CUR_CLR0 shl 8)
		mov	eax, M64_CURSOR_BLACK
		call	M64PtrOut
		mov	bx, M64_SIO_CUR_CLR1 or (M64_BIO_CUR_CLR1 shl 8)
		mov	eax, M64_CURSOR_WHITE
		call	M64PtrOut
		cmp	cs:[m64DacType], M64_DAC_ATI68860
		jne	colorsSet
		call	M64PtrDacColors
colorsSet:
		mov	cs:[accCursorUsable], 1
		tst	cs:[m64MapValid]
		jz	done
		mov	cs:[m64MapDirty], 1		; the mode set lost it
		call	M64PtrUpdate
done:
		.leave
		ret
M64PtrSetup	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64PtrOut, M64PtrOff
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	M64PtrOut writes a cursor register through I/O.  M64PtrOff
		clears HWCURSOR_ENABLE in GEN_TEST_CNTL; the other bits of
		the register drive the EEPROM and are written back as read.

PASS:		M64PtrOut:	bl - sparse index, bh - block I/O offset
				eax - the value

RETURN:		nothing

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64PtrOut	proc	near
		push	dx
		push	ax
		mov	ax, bx
		call	M64PortOf
		pop	ax
		OutEAX
		pop	dx
		ret
M64PtrOut	endp

	; M64PtrDacColors: the cursor colours of an ATI68860 [XF
	; mach64RecolorCursor]: DAC_CNTL bits 1-0 = 1 select the cursor
	; colour registers at DAC_REGS, index 0 colour 0 and index 1 colour
	; 1, red, green and blue.  0FFh is white with a 6-bit and an 8-bit
	; DAC.  DAC_CNTL is put back.  Destroys nothing.
M64PtrDacColors	proc	near
		uses	ax, bx, cx, dx, si
		.enter
		mov	ax, M64_SIO_DAC_CNTL or (M64_BIO_DAC_CNTL shl 8)
		call	M64PortOf
		mov	si, dx				; si = DAC_CNTL
		in	al, dx
		mov	bl, al				; the old bits 7-0
		andnf	al, not M64_DAC_EXT_SEL_MASK
		ornf	al, M64_DAC_EXT_SEL_RS2
		out	dx, al
		mov	ax, M64_SIO_DAC_REGS or (M64_BIO_DAC_REGS shl 8)
		call	M64PortOf
		clr	al
		out	dx, al				; index 0
		inc	dx				; the data port
		mov	cx, 3
black:
		out	dx, al				; colour 0: 0, 0, 0
		loop	black
		mov	al, 0xff
		mov	cx, 3
white:
		out	dx, al				; colour 1: white
		loop	white
		mov	dx, si
		mov	al, bl
		out	dx, al
		.leave
		ret
M64PtrDacColors	endp

M64PtrOff	proc	near
		uses	eax, dx
		.enter
		mov	ax, M64_SIO_GEN_TEST_CNTL or (M64_BIO_GEN_TEST_CNTL shl 8)
		call	M64PortOf
		InEAX
		andnf	al, not M64_HWCURSOR_ENABLE
		OutEAX
		clr	cs:[m64LastEnable]
		.leave
		ret
M64PtrOff	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64PtrLoadMap
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Write the cursor map into video RAM from the pointer buffers.

CALLED BY:	INTERNAL
		M64PtrUpdate

PASS:		cs:[ptrMaskBuffer] - the pointer mask, a byte a pixel (VGA16:
			  a word): 0 opaque, 0FFh transparent
		cs:[ptrMaskBuffer] + size ptrMaskBuffer - the picture: 0
			  black, 0Fh white (low byte)
		cs:[cursorSize] - 16, or 32 for the big pointer

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The whole map is made transparent (0AAAAh), then each shape
		line is written from map column 0, 8 pixels a word.  A pixel
		is (mask bit shl 1) or picture bit: opaque black 00 (colour
		0), opaque white 01 (colour 1), transparent 10, and
		transparent white 11, the screen inverted, as the software
		pointer draws it.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64PtrLoadMap	proc	near
		uses	ax, bx, cx, dx, si, di, bp, ds, es
		.enter
		segmov	ds, cs, ax
		mov	dx, cs:[m64MapPage]
		mov	ax, cs:[m64MapOffset]		; dx:ax = the map
		div	cs:[modeInfo].VMI_scanSize	; ax = line, dx = offset
		call	SetVESAWin			; ax = offset, dx = segment
		mov	es, dx
		mov	di, ax
		push	di
		mov	ax, M64_CURSOR_TRANSPARENT
		mov	cx, M64_CURSOR_MAP_SIZE / 2
		rep	stosw
		pop	di
		mov	si, offset ptrMaskBuffer
		mov	bp, offset ptrMaskBuffer + size ptrMaskBuffer
		mov	cx, cs:[cursorSize]		; lines
lineLoop:
		push	cx
		push	di
		mov	cx, cs:[cursorSize]
		shr	cx, 1
		shr	cx, 1
		shr	cx, 1				; cx = words in a line
wordLoop:
		push	cx
		clr	ax
		mov	cx, 8
pixelLoop:
		shr	ax, 1
		shr	ax, 1
		cmp	{byte} ds:[si], 0		; mask: transparent ?
		jz	picture
		ornf	ah, 0x80
picture:
		test	{byte} ds:[bp], 0x0f		; picture: white ?
		jz	nextPixel
		ornf	ah, 0x40
nextPixel:
		inc	si
		inc	bp
ifdef	M64_BPP16
		inc	si				; VGA16: a word a pixel
		inc	bp
endif
		loop	pixelLoop
		stosw
		pop	cx
		loop	wordLoop
		pop	di
		add	di, M64_CURSOR_ROW_BYTES
		pop	cx
		loop	lineLoop
		.leave
		ret
M64PtrLoadMap	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64PtrUpdate
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Load the map if the shape changed, then place the cursor or
		switch it off.

CALLED BY:	INTERNAL
		AccPtrHwDraw, AccPtrHwErase, M64PtrSetup

PASS:		cs:[cursorX], cs:[cursorY], cs:[cursorHotX], cs:[cursorHotY],
		cs:[cursorSize], cs:[cursorCount], cs:[m64Hidden]

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		As mach64MoveCursor [XF]: x = pointer x - hot spot, y =
		pointer y - hot spot.  Left of the screen, the horizontal
		offset in CUR_HORZ_VERT_OFF skips map columns.  Above the
		screen, CUR_OFFSET moves down by whole map lines (2 units of
		8 bytes a line) and the vertical offset shows as many lines
		fewer.  The cursor is off when the shape is off the screen,
		when EraseCursor hid it, and while a VidHidePtr is open.
		Nothing is written when nothing changed.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64PtrUpdate	proc	near
		uses	eax, bx, cx, dx
		.enter
		tst	cs:[m64MapValid]
		LONG jz	done
		tst	cs:[m64MapDirty]
		jz	place
		clr	cs:[m64MapDirty]
		call	M64PtrLoadMap
		mov	cs:[m64LastEnable], 0xff	; write everything again
place:
		tst	cs:[m64Hidden]
		LONG jnz hide
		tst	cs:[cursorCount]		; a VidHidePtr still open ?
		LONG jnz hide
		clr	cx				; cl = x skip, ch = y skip
		clr	ax
		mov	al, cs:[cursorHotX]
		cbw
		mov	bx, cs:[cursorX]
		sub	bx, cs:[virtX]			; from the first visible pixel
		sub	bx, ax				; bx = x of map column 0
		jns	haveX
		neg	bx
		cmp	bx, cs:[cursorSize]
		LONG jae hide
		mov	cl, bl
		clr	bx
haveX:
		cmp	bx, cs:[modeInfo].VMI_Xres
		LONG jge hide
		clr	ax
		mov	al, cs:[cursorHotY]
		cbw
		mov	dx, cs:[cursorY]
		sub	dx, cs:[virtY]
		sub	dx, ax				; dx = y of map line 0
		jns	haveY
		neg	dx
		cmp	dx, cs:[cursorSize]
		LONG jae hide
		mov	ch, dl
		clr	dx
haveY:
		cmp	dx, cs:[modeInfo].VMI_Yres
		LONG jge hide
		cmp	bx, cs:[m64LastX]
		jne	write
		cmp	dx, cs:[m64LastY]
		jne	write
		cmp	cx, cs:[m64LastSkip]
		jne	write
		cmp	cs:[m64LastEnable], 1
		LONG je	done
write:
		mov	cs:[m64LastX], bx
		mov	cs:[m64LastY], dx
		mov	cs:[m64LastSkip], cx
		;
		; CUR_OFFSET: the map, y skip lines down
		;
		push	bx
		mov	ax, cs:[m64CurOffHigh]
		shl	eax, 16
		mov	al, ch
		clr	ah
		shl	ax, 1				; 2 units a line
		add	ax, cs:[m64CurOffLow]
		mov	bx, M64_SIO_CUR_OFFSET or (M64_BIO_CUR_OFFSET shl 8)
		call	M64PtrOut
		;
		; CUR_HORZ_VERT_OFF: y skip in bits 21-16, x skip in 5-0
		;
		clr	eax
		mov	al, ch
		shl	eax, 16
		mov	al, cl
		mov	bx, M64_SIO_CUR_HORZ_VERT_OFF or \
			    (M64_BIO_CUR_HORZ_VERT_OFF shl 8)
		call	M64PtrOut
		pop	bx
		;
		; CUR_HORZ_VERT_POSN: y in bits 26-16, x in 10-0
		;
		mov	ax, dx
		shl	eax, 16
		mov	ax, bx
		mov	bx, M64_SIO_CUR_HORZ_VERT_POSN or \
			    (M64_BIO_CUR_HORZ_VERT_POSN shl 8)
		call	M64PtrOut
		cmp	cs:[m64LastEnable], 1
		je	done
		mov	cs:[m64LastEnable], 1
		mov	ax, M64_SIO_GEN_TEST_CNTL or (M64_BIO_GEN_TEST_CNTL shl 8)
		call	M64PortOf
		InEAX
		ornf	al, M64_HWCURSOR_ENABLE
		OutEAX
		jmp	done
hide:
		tst	cs:[m64LastEnable]
		jz	done
		call	M64PtrOff
done:
		.leave
		ret
M64PtrUpdate	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPtrShapeChanged, AccPtrHwDraw, AccPtrHwErase
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The hooks of the pointer code, called while accCursorUsable
		is set: a new shape (VidSetPtr), show the pointer
		(DrawCursor), hide it (EraseCursor).

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		A new shape only marks the map out of date; the next
		AccPtrHwDraw writes it.  A shape that does not fit the map
		goes back to the software pointer.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccPtrShapeChanged	proc	near
		uses	ax
		.enter
		mov	ax, cs:[cursorSize]
		test	al, 7				; whole map words ?
		jnz	notFits
		cmp	ax, M64_CURSOR_SIZE
		ja	notFits
		mov	cs:[m64MapValid], 1
		mov	cs:[m64MapDirty], 1
		jmp	done
notFits:
		clr	cs:[m64MapValid]
		clr	cs:[accCursorUsable]
		call	M64PtrOff
done:
		.leave
		ret
AccPtrShapeChanged	endp

AccPtrHwDraw	proc	near
		clr	cs:[m64Hidden]
		GOTO	M64PtrUpdate
AccPtrHwDraw	endp

AccPtrHwErase	proc	near
		mov	cs:[m64Hidden], 1
		GOTO	M64PtrUpdate
AccPtrHwErase	endp

.186
