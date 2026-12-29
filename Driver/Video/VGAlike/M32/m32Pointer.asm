COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		ATI Mach32 Video Driver
FILE:		m32Pointer.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	M32PtrSetup		set the hardware cursor up after a mode set
	M32PtrOff		switch the hardware cursor off
	AccPtrShapeChanged	the application has set a new pointer shape
	AccPtrHwDraw		show the hardware pointer at its position
	AccPtrHwErase		hide the hardware pointer

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial revision

DESCRIPTION:
	The hardware cursor of the Mach32, linked to the VGA16 pointer as
	the S3 cursor is (s3Pointer.asm): vga16Pointer.asm keeps the
	position, hot spot and nesting bookkeeping and builds the pointer
	buffers, and calls this file instead of drawing into video RAM
	while accCursorUsable is set.

	The cursor map is 64 x 64 pixels, 2 bits a pixel, 16 bytes a line,
	1024 bytes in video RAM [XF].  Pixel n of a word is in bits
	2n+1 - 2n: 00 colour 0, 01 colour 1, 10 transparent, 11 the screen
	pixel inverted [XF, 86Box].  The map is the first KiB after the
	screen and the two lines below it that the engine uses
	(m32Engine.asm).  The shape starts at column 8 of the map, as in
	XFree86: the horizontal position must be even, and an odd position
	then skips one transparent map column.

	The map is written straight into video RAM through the window, so
	the driver keeps no copy.  After a mode set it is built again from
	the pointer buffers.

	screen0::atiHardwareCursor = true switches the hardware cursor on;
	the default is the software pointer, as with the S3 driver.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32PtrSetup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the hardware cursor up for the mode just set.

CALLED BY:	INTERNAL
		M32Setup

PASS:		cs:[m32IniCursor], cs:[m32Found], cs:[vesaInfo], cs:[modeInfo]

RETURN:		cs:[accCursorUsable] set if the hardware cursor draws the
		pointer

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The map is the first KiB after the screen and the two
		lines below it that the engine uses.  86Box shows the
		cursor only from the first MiB unless the pitch is 1024
		pixels, as it limits the engine, so the end of video RAM
		(XFree86) would not do at 800x600 and 640x480.  The
		window must have 64 KiB granularity.
		Colour 0 is black and colour 1 white: in 64K colours the
		low byte of the colour is in CURSOR_COLOR_0/1 and the high
		byte in EXT_CURSOR_COLOR_0/1 [XF, 86Box].

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32PtrSetup	proc	near
		uses	ax, cx, dx
		.enter
		clr	cs:[accCursorUsable]
		tst	cs:[m32IniCursor]
		LONG jz	done
		tst	cs:[m32Found]
		LONG jz	done
		call	M32PtrOff
		cmp	cs:[modeInfo].VMI_winGran, 64
		LONG jne done
		;
		; The map is the first KiB after the lines that the screen
		; and the engine use (Yres + 2), and it must be in video RAM.
		; A KiB boundary never splits it between two windows.
		;
		mov	ax, cs:[modeInfo].VMI_Yres
		add	ax, 2
		mul	cs:[modeInfo].VMI_scanSize	; dx:ax = end of the lines
		add	ax, M32_CURSOR_MAP_SIZE - 1	; up to a whole KiB
		adc	dx, 0
		andnf	ax, not (M32_CURSOR_MAP_SIZE - 1)
		cmp	dx, {word} cs:[vesaInfo+VESA_TOTAL_MEM]	; 64 KiB blocks
		LONG jae done				; the map is past the end
		mov	cs:[m32MapPage], dx
		mov	cs:[m32MapOffset], ax
		;
		; The map address in 4-byte units: bits 15-0 and 19-16.
		;
		shr	ax, 1
		shr	ax, 1
		mov	cx, dx
		andnf	cx, 3
		ror	cx, 1				; bits 1-0 to bits 15-14
		ror	cx, 1
		or	ax, cx
		mov	cs:[m32MapLow], ax
		shr	dx, 1
		shr	dx, 1
		mov	cs:[m32MapHigh], dx

		mov	dx, M32_ADDR_CURSOR_COLOR
		mov	ax, M32_CURSOR_COLORS
		out	dx, ax
ifdef	M32_BPP16
		mov	dx, M32_ADDR_EXT_CURSOR_COLOR_0
		clr	ax				; black
		out	dx, ax
		mov	dx, M32_ADDR_EXT_CURSOR_COLOR_1
		dec	ax				; white
		out	dx, ax
endif
		mov	cs:[accCursorUsable], 1
		tst	cs:[m32MapValid]
		jz	done
		mov	cs:[m32MapDirty], 1		; the mode set lost it
		call	M32PtrUpdate
done:
		.leave
		ret
M32PtrSetup	endp

	; Switch the hardware cursor off.  Destroys nothing.
M32PtrOff	proc	near
		uses	ax, dx
		.enter
		mov	dx, M32_ADDR_CURSOR_OFFSET_HI
		clr	ax
		out	dx, ax
		mov	cs:[m32LastEnable], al
		.leave
		ret
M32PtrOff	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32PtrLoadMap
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Write the cursor map into video RAM from the pointer buffers.

CALLED BY:	INTERNAL
		M32PtrUpdate

PASS:		cs:[ptrMaskBuffer] - the pointer mask, one word a pixel:
			  0 opaque, 0ffffh transparent
		cs:[ptrMaskBuffer] + size ptrMaskBuffer - the picture, one
			  word a pixel: 0 black, 0fh white (low byte)
		cs:[cursorSize] - 16, or 32 for the big pointer

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The whole map is made transparent (0AAAAh), then each shape
		line is written from map column 8 on, 8 pixels a word.  A
		pixel is (mask bit shl 1) or picture bit: opaque black 00
		(colour 0), opaque white 01 (colour 1), transparent 10, and
		transparent white 11, the screen inverted, as the software
		pointer draws it.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32PtrLoadMap	proc	near
		uses	ax, bx, cx, dx, si, di, bp, ds, es
		.enter
		segmov	ds, cs, ax
		mov	dx, cs:[m32MapPage]
		mov	ax, cs:[m32MapOffset]		; dx:ax = the map
		div	cs:[modeInfo].VMI_scanSize	; ax = line, dx = offset
		call	SetVESAWin			; ax = offset, dx = segment
		mov	es, dx
		mov	di, ax
		push	di
		mov	ax, M32_CURSOR_TRANSPARENT
		mov	cx, M32_CURSOR_MAP_SIZE / 2
		rep	stosw
		pop	di
		add	di, M32_CURSOR_SHAPE_X / 4	; column 8: 2 bytes on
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
		add	si, 2
		add	bp, 2
		loop	pixelLoop
		stosw
		pop	cx
		loop	wordLoop
		pop	di
		add	di, M32_CURSOR_ROW_BYTES
		pop	cx
		loop	lineLoop
		.leave
		ret
M32PtrLoadMap	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32PtrUpdate
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Load the map if the shape changed, then place the cursor or
		switch it off.

CALLED BY:	INTERNAL
		AccPtrHwDraw, AccPtrHwErase, M32PtrSetup

PASS:		cs:[cursorX], cs:[cursorY], cs:[cursorHotX], cs:[cursorHotY],
		cs:[cursorSize], cs:[cursorCount], cs:[m32Hidden]

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		As mach32MoveCursor [XF]: x = pointer x - hot spot - 8, y =
		pointer y - hot spot.  Left of the screen, or at an odd x,
		HORZ_CURSOR_OFFSET skips map columns and x moves right by
		as much.  Above the screen, the map address moves down by
		whole map lines and VERT_CURSOR_OFFSET cuts as many lines
		off the bottom.  The cursor is off when the shape is off the
		screen, when EraseCursor hid it, and while a VidHidePtr is
		open.  Nothing is written when nothing changed.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32PtrUpdate	proc	near
		uses	ax, bx, cx, dx
		.enter
		tst	cs:[m32MapValid]
		LONG jz	done
		tst	cs:[m32MapDirty]
		jz	place
		clr	cs:[m32MapDirty]
		call	M32PtrLoadMap
		mov	cs:[m32LastEnable], 0xff	; write everything again
place:
		tst	cs:[m32Hidden]
		LONG jnz hide
		tst	cs:[cursorCount]		; a VidHidePtr still open ?
		LONG jnz hide
		clr	cx				; cl = x skip, ch = y skip
		clr	ax
		mov	al, cs:[cursorHotX]
		cbw
		mov	bx, cs:[cursorX]
		sub	bx, ax
		sub	bx, M32_CURSOR_SHAPE_X		; bx = x of map column 0
		jns	haveX
		cmp	bx, -M32_CURSOR_SIZE
		LONG jle hide
		mov	cl, bl
		neg	cl
		clr	bx
haveX:
		test	bl, 1				; odd: skip one more column
		jz	evenX
		inc	bx
		inc	cl
evenX:
		cmp	bx, cs:[modeInfo].VMI_Xres
		LONG jge hide
		clr	ax
		mov	al, cs:[cursorHotY]
		cbw
		mov	dx, cs:[cursorY]
		sub	dx, ax				; dx = y of map line 0
		jns	haveY
		neg	dx
		cmp	dx, cs:[cursorSize]
		jae	hide
		mov	ch, dl
		clr	dx
haveY:
		cmp	dx, cs:[modeInfo].VMI_Yres
		jge	hide
		cmp	bx, cs:[m32LastX]
		jne	write
		cmp	dx, cs:[m32LastY]
		jne	write
		cmp	cx, cs:[m32LastSkip]
		jne	write
		cmp	cs:[m32LastEnable], 1
		je	done
write:
		mov	cs:[m32LastX], bx
		mov	cs:[m32LastY], dx
		mov	cs:[m32LastSkip], cx
		mov	cs:[m32LastEnable], 1
		mov	ax, dx
		mov	dx, M32_ADDR_VERT_CURSOR_POSN
		out	dx, ax
		mov	ax, bx
		mov	dx, M32_ADDR_HORZ_CURSOR_POSN
		out	dx, ax
		mov	ax, cx				; al = x skip, ah = y skip
		mov	dx, M32_ADDR_HORZ_CURSOR_OFFSET
		out	dx, ax
		mov	al, ch				; the address: y skip lines
		clr	ah				;  down, 16 bytes = 4 units
		shl	ax, 1				;  a line
		shl	ax, 1
		add	ax, cs:[m32MapLow]
		mov	dx, M32_ADDR_CURSOR_OFFSET_LO
		out	dx, ax
		mov	ax, cs:[m32MapHigh]
		ornf	ax, M32_CURSOR_ENABLE
		mov	dx, M32_ADDR_CURSOR_OFFSET_HI
		out	dx, ax
		jmp	done
hide:
		tst	cs:[m32LastEnable]
		jz	done
		call	M32PtrOff
done:
		.leave
		ret
M32PtrUpdate	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPtrShapeChanged, AccPtrHwDraw, AccPtrHwErase
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The hooks of vga16Pointer.asm, called while accCursorUsable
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
		cmp	ax, M32_CURSOR_SIZE - M32_CURSOR_SHAPE_X
		ja	notFits
		mov	cs:[m32MapValid], 1
		mov	cs:[m32MapDirty], 1
		jmp	done
notFits:
		clr	cs:[m32MapValid]
		clr	cs:[accCursorUsable]
		call	M32PtrOff
done:
		.leave
		ret
AccPtrShapeChanged	endp

AccPtrHwDraw	proc	near
		clr	cs:[m32Hidden]
		GOTO	M32PtrUpdate
AccPtrHwDraw	endp

AccPtrHwErase	proc	near
		mov	cs:[m32Hidden], 1
		GOTO	M32PtrUpdate
AccPtrHwErase	endp
