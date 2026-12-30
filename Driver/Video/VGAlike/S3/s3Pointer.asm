COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		S3 Video Driver
FILE:		s3Pointer.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	S3PtrPackGroup		pack sixteen pointer pixels into A and B words
	S3PtrBuildMap		build the 64x64 two-plane cursor map
	AccPtrShapeChanged	the application has set a new pointer shape
	AccPtrHwDraw		show the hardware pointer at its position
	AccPtrHwErase		hide the hardware pointer
	S3PtrWantState		work out where the pointer should be displayed
	S3PtrUpdateVisible	program the cursor position and enable

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial revision


DESCRIPTION:
	The hardware pointer, and the link between it and the VGA8 software
	pointer.

	vga8Pointer.asm stays the owner of the pointer entry points.  It keeps
	all of the position, hot spot and nesting bookkeeping, and it still
	builds the pointer mask and picture buffers.  Where it would have drawn
	the pointer into video RAM, an "ifdef ACC_HW_POINTER" block calls into
	this file instead, so while the hardware cursor is enabled the software
	draw and erase become no-ops:

			DrawCursor		EraseCursor
		hardware on	AccPtrHwDraw	AccPtrHwErase
		hardware off	software	software

	That keeps three things that a driver-owned pointer entry point would
	have had to reimplement: the hot spot arithmetic, the pointer nesting
	count, and the XOR region that follows the pointer while an object is
	dragged.  It also means that a card this driver does not recognise, or
	screen0::hardwareCursor not set to true, runs the VGA8 pointer as
	VGA8 does.

	A hardware cursor is composed while the screen is scanned, so it never
	touches video RAM.  Nothing has to be hidden while the application
	draws, and nothing has to be saved from under the pointer, which is why
	this driver needs no save-under area for the pointer.

	This file is fixed code (idata).

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

idata	segment

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3PtrPackGroup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Pack sixteen pointer pixels into the two map words.

CALLED BY:	INTERNAL
		S3PtrBuildMap

PASS:		es	- the driver segment
		es:si	- sixteen mask bytes, one per pixel, left to right
		es:bp	- sixteen picture bytes, one per pixel

RETURN:		ax	- the two A bytes of these sixteen pixels, in the order
			  the map holds them: the first eight pixels in al
		dx	- the two B bytes of the same sixteen pixels, likewise
		si	- advanced by sixteen
		bp	- advanced by sixteen

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The pointer buffers that vga8Pointer.asm builds hold one byte
		per pixel: the mask byte is 0 where the pointer is opaque and
		0ffh where it is not, and the picture byte is 0 for black and
		0fh for white.

		The cursor map holds one bit per pixel, most significant bit
		first, so the first pixel of a group lands in bit 15 of the
		word.  Shifting the word left before setting bit 0 fills a group
		in the right order.

		The two planes follow the mapping in s3Constant.def and the
		truth table on p.128 of DB014-B:

			A = 1 where the mask byte is non-zero
				0 opaque, 1 see through
			B = 1 where the picture byte is white
				0 black,  1 white

		That is the polarity the chip's table wants: AND 1 XOR 0 leaves
		the current screen pixel and AND 0 XOR 1 gives the cursor
		foreground colour.  The packing loop below sets the A bit when
		the mask byte is non-zero, so a transparent pixel becomes A=1
		B=0 and a drawn white pixel becomes A=0 B=1.

		That turns the four PC/GEOS mask and image pairs into the four
		S3 cursor operations: transparent, invert, background and
		foreground.

		Every other register is kept, because the caller uses them as
		its own counters and pointers.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3PtrPackGroup	proc	near
		push	cx
		push	bx
		clr	ax			; the A word
		clr	dx			; the B word
		mov	cx, 16			; pixels in one group
packPixel:
		add	ax, ax			; make room for the next pixel
		add	dx, dx
		mov	bl, {byte} es:[si]	; the mask byte
		inc	si
ifdef	S3_BPP16
		inc	si			; VGA16: a word per pixel, 0 or
endif					;  0ffffh, so the low byte will do
		tst	bl
		jz	packPicture		; 0 = opaque: A bit stays clear
		inc	ax
packPicture:
		mov	bl, {byte} es:[bp]	; the picture byte
		inc	bp
ifdef	S3_BPP16
		inc	bp
endif
		test	bl, 0x0f		; 0fh = white: set the B bit
		jz	packStep
		inc	dx
packStep:
		dec	cx
		jnz	packPixel

		; --- the shift loop above leaves the first eight pixels of the
		; group in the high byte of each word.  In the map they belong
		; in the low byte, because a group is four bytes in memory
		; order: the A bits of the first eight pixels, the A bits of
		; the next eight, then the same two for B [BB].  Basebox reads
		; the pair that way, which is the packed pixel order the chip
		; uses elsewhere, so both words are swapped here rather than at
		; every store.

		xchg	ah, al
		xchg	dh, dl
		pop	bx
		pop	cx
		ret
S3PtrPackGroup	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3PtrBuildMap
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Build the cursor map in driver memory, from the pointer buffers
		that vga8Pointer.asm has just prepared.

CALLED BY:	INTERNAL
		AccPtrHwDraw

PASS:		cs:[ptrMaskBuffer] - the pointer mask, one byte per pixel
			   (VGA16: one word per pixel, 0 or 0ffffh)
		cs:[ptrMaskBuffer] + size ptrMaskBuffer - the pointer picture
		cs:[cursorSize] - 16, or 32 for the big pointer

RETURN:		cs:[s3MapBuffer] - the 1024 byte cursor map

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The whole map is made transparent first, then the shape is
		written into the top left of it.  Everything outside the shape
		stays transparent, so one map layout serves both pointer sizes
		and no scaling is needed for the big pointer.

		The map layout is the one described in s3Constant.def: sixteen
		bytes per row, as four groups of "A word, then B word".  A
		transparent group is 0ffffh followed by 0, so a transparent row
		is that pair four times.

		A shape row fills size/16 of the four groups and leaves the rest
		of the row as it was, so the map row is stepped by its full
		sixteen bytes after each shape row.  The source pointers need no
		row arithmetic at all: a shape row is size pixels and each group
		takes sixteen pixels, so the groups of a row cover exactly one
		row of the source buffers.

		Building the map in driver memory rather than straight into
		video RAM means the whole map can be dumped in Swat before it is
		committed, and it can be written again after a mode change
		without the application setting the pointer shape again.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3PtrBuildMap	proc	near
		uses	ax, bx, cx, dx, si, di, bp, es
		.enter

		segmov	es, cs, ax

		; --- transparent everywhere: A bits set, B bits clear.

		mov	di, offset s3MapBuffer
		mov	cx, S3_CURSOR_MAP_SIZE/4
clearMap:
		mov	{word} es:[di], 0ffffh	; S3_MAP_TRANSPARENT_A
		mov	{word} es:[di+2], 0	; S3_MAP_TRANSPARENT_B
		add	di, 4
		dec	cx
		jnz	clearMap

		; --- the shape, in the top left of the map.

		mov	bx, cs:[cursorSize]	; size, and source row stride
		mov	cx, bx			; shape rows left
		mov	si, offset ptrMaskBuffer
		mov	di, offset s3MapBuffer
		mov	bp, offset ptrMaskBuffer + size ptrMaskBuffer
shapeRows:
		push	cx			; shape rows left
		push	di			; start of this map row
		mov	cx, bx
		shr	cx, 4			; 16-pixel groups in this row
shapeGroups:
		call	S3PtrPackGroup		; ax = A word, dx = B word
		mov	{word} es:[di], ax
		mov	{word} es:[di+2], dx
		add	di, 4
		dec	cx
		jnz	shapeGroups
		pop	di
		add	di, S3_CURSOR_ROW_BYTES	; the next map row
		pop	cx
		dec	cx
		jnz	shapeRows

		.leave
		ret
S3PtrBuildMap	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPtrShapeChanged
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The application has set a new pointer shape.

CALLED BY:	EXTERNAL
		VidSetPtr	(vga8Pointer.asm)

PASS:		cs:[cursorSize] - the shape size in pixels

RETURN:		nothing
		cs:[accCursorUsable], cs:[s3MapValid] and cs:[s3MapDirty] updated

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		All this does is record that the map is out of date.  The work is
		done by AccPtrHwDraw, when the pointer is next drawn, so a shape
		set while the pointer is hidden is built once, when it is shown,
		and not at all while it stays hidden.

		VidSetPtr calls this after it has rebuilt the pointer buffers, so
		the map is always built from a complete pair of buffers.

		The shape is checked against the map first: S3PtrBuildMap reads
		it in whole groups of S3_CURSOR_GROUP pixels and has no room for
		more than S3_CURSOR_SIZE of them.  VGA8 only ever uses 16 and 32,
		but a shape that cannot be represented must not be built anyway,
		so on that path the hardware cursor steps aside, switches itself
		off, and the software pointer draws the shape, which is what it
		did before this driver existed.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccPtrShapeChanged	proc	near
		uses	ax, bx
		.enter

		; --- does the shape fit the map ?

		mov	ax, cs:[cursorSize]	; pixels on a side, and the
		mov	bx, ax			; source row stride
		and	bx, S3_CURSOR_GROUP - 1
		jnz	notFits			; not a whole number of groups
		cmp	ax, S3_CURSOR_GROUP
		jb	notFits
		cmp	ax, S3_CURSOR_SIZE
		ja	notFits

		; --- yes, and the hardware passed its checks at the last mode
		; change.  A shape that fits puts the hardware cursor back in
		; charge after a shape that did not fit.

		test	cs:[s3Caps], mask S3CAP_CURSOR
		jz	notFits
		mov	cs:[accCursorUsable], 1
		mov	cs:[s3MapValid], 1
		mov	cs:[s3MapDirty], 1
		jmp	done

		; --- no.  Give the shape to the software pointer and take the
		; hardware cursor off, so the two are never drawn at once.

notFits:
		clr	cs:[s3MapValid]
		clr	cs:[s3MapDirty]
		tst	cs:[accCursorUsable]
		jz	done
		clr	cs:[accCursorUsable]
		call	S3HideCursor
done:
		.leave
		ret
AccPtrShapeChanged	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPtrHwDraw
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Show the hardware pointer at its current position.

CALLED BY:	EXTERNAL
		DrawCursor	(vga8Pointer.asm)

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Rebuild and reload the map when the shape has changed, then let
		S3PtrUpdateVisible place the pointer.  Reloading the map costs
		one memory window switch and a 1024 byte copy, and it happens
		only when the shape changed, not on every pointer move.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccPtrHwDraw	proc	near
		uses	ax, bx, cx, dx, si, di, bp, es
		.enter

		clr	cs:[s3Hidden]
		tst	cs:[s3MapDirty]
		jz	placed
		clr	cs:[s3MapDirty]
		call	S3PtrBuildMap
		call	S3LoadMap
placed:
		call	S3PtrUpdateVisible

		.leave
		ret
AccPtrHwDraw	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPtrHwErase
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Hide the hardware pointer.

CALLED BY:	EXTERNAL
		EraseCursor	(vga8Pointer.asm)

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Record that the pointer is hidden and switch the cursor off.
		Nothing is restored to video RAM, because the hardware cursor was
		never written there.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccPtrHwErase	proc	near
		uses	ax, bx, cx, dx, si, di, bp, es
		.enter

		mov	cs:[s3Hidden], 1
		call	S3PtrUpdateVisible

		.leave
		ret
AccPtrHwErase	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3PtrWantState
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Work out where the pointer should be displayed, and whether it
		should be displayed at all.

CALLED BY:	INTERNAL
		S3PtrUpdateVisible

PASS:		nothing

RETURN:		bx	- cursor origin X, zero or positive
		dx	- cursor origin Y, zero or positive
		cx	- pattern start offsets, ch in Y and cl in X
		ax	- HCF_ENABLE to show the cursor, 0 to hide it

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The visible position of the shape is the pointer position minus
		the hot spot, which is the same arithmetic the software cursor
		uses.  The hot spot is inside the shape, so it is small and
		positive and cbw turns it into a word without surprises.

		Where the shape would fall off the left or the top edge, the
		pattern start offsets move into the map by the same amount and
		the origin is set to the edge: the pattern pixel (patX, patY) is
		displayed at screen pixel (originX, originY).  A normal hot spot
		is inside the shape, so that amount is below the shape width, so
		32, so the six bit hardware fields hold it; a hot spot outside
		the shape would move the offset past them and is treated as the
		shape being off screen, which is what it means.  They are masked
		anyway.

		The cursor is switched off when the shape has left the screen,
		when EraseCursor has hidden the pointer, which covers the
		temporary hiding that CondHidePtr does while something is drawn
		because that leaves the nesting count alone, and while the
		nesting count says a VidHidePtr is still open.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3PtrWantState	proc	near
		; --- origin X, and the pattern X offset if it came out negative.
		; cx is cleared here rather than inside the clipping branch,
		; because clearing a register writes the flags and the jns below
		; has to see the ones the sub set: with the clear in the way, a
		; shape off the left edge looks to it like a shape on screen.

		clr	cx			; cl = pattern X offset,
						;  ch = pattern Y offset
		clr	ax
		mov	al, cs:[cursorHotX]
		cbw
		mov	bx, cs:[cursorX]
		sub	bx, cs:[virtX]		; the hardware counts from the
		sub	bx, ax			;  first visible pixel
		jns	placedX
		neg	bx
		mov	cl, bl
		clr	bx
placedX:

		; --- origin Y, and the pattern Y offset, which is ch.

		clr	ax
		mov	al, cs:[cursorHotY]
		cbw
		mov	dx, cs:[cursorY]
		sub	dx, cs:[virtY]
		sub	dx, ax
		jns	placedY
		neg	dx
		mov	ch, dl
		clr	dx
placedY:

		; --- a shape that has fallen off the top or the left by more
		; than its own size is out of sight, and the amount no longer
		; fits the six bit pattern fields, so it means the same as being
		; off the right or the bottom.  An application that passed a hot
		; spot outside the shape is the only way to reach this.

		mov	ax, cs:[cursorSize]
		cmp	cl, al
		jae	hideIt
		cmp	ch, al
		jae	hideIt

		; --- the hardware fields are six bits wide.

		and	cl, S3_CURSOR_PAT_MASK
		and	ch, S3_CURSOR_PAT_MASK

		; --- should the cursor be on screen at all?  The origins are
		; zero or positive here, so an unsigned compare is enough.

		mov	ax, cs:[modeInfo].VMI_Xres
		cmp	bx, ax
		jae	hideIt
		mov	ax, cs:[modeInfo].VMI_Yres
		cmp	dx, ax
		jae	hideIt
		tst	cs:[s3Hidden]
		jnz	hideIt
		tst	cs:[cursorCount]	; a VidHidePtr still open ?
		jnz	hideIt
		mov	ax, HCF_ENABLE
		jmp	done
hideIt:
		clr	ax
done:
		ret
S3PtrWantState	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3PtrUpdateVisible
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Program the cursor origin, the pattern clipping and the cursor
		enable, for where the pointer is now.

CALLED BY:	INTERNAL
		AccPtrHwDraw
		AccPtrHwErase
		S3Setup

PASS:		cs:[accCursorUsable] - nonzero.  Every caller has tested it
		already: AccPtrHwDraw and AccPtrHwErase are reached only from the
		DrawCursor and EraseCursor guards, which test it, and S3Setup
		calls this after it has set it.

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		S3PtrWantState says what the screen should look like and the
		s3Last* variables say what was written last, so nothing at all is
		written when the pointer has not moved and the screen already
		looks the way it should.  That matters: unlocking the chip is
		something other software could notice, and the driver would
		rather not do it sixty times a second for nothing.

		A move is written as one group, in the order the data book gives:

		    CR46, CR47   X origin, high byte then low byte
		    CR49         Y origin, low byte
		    CR4E, CR4F   pattern offsets
		    CR48         Y origin, high byte

		and CR48 comes last because it is not merely another register:
		"the cursor X, Y position is registered upon writing HWGC ORG Y
		(H)".  That is why the group is written whole whenever any part of
		it changed.  Writing only CR46 and CR47 because only X moved, and
		skipping CR48 because Y is the same as last time, would commit
		nothing: the pointer would keep its old X until Y happened to
		change too.  Six byte writes are cheap next to a pointer that does
		not follow the mouse.

		Visibility is separate.  Only CR45 bit 0 is written here, and only
		when it changed; a show or a hide on its own therefore costs
		two port writes and no position latch at all.  The other seven
		bits of CR45 are written 0 with it: bit 4 is the HWGC 1280
		storage form, which this driver does not use because it changes
		what CR4C and CR4D mean [DS], and bits 7-5 and 3-1 are reserved,
		and " 'R' stands for reserved (write = 0, read = undefined)"
		[DS].  CR45 is never read here either: a read of it resets the
		shared cursor colour stack, which S3ProgramCursor does on
		purpose and nothing else should.

	KNOWN BUGS/SIDE EFFECTS/IDEAS:
		"The cursor position is updated by the hardware once each frame.
		Therefore, the programmer should ensure that the position is
		re-programmed no more than once for each vertical sync period".
		This driver does not enforce that strictly, and the reason is a
		missing facility rather than an oversight: nothing in VGACom,
		VGA8 or the kernel reports a vertical retrace to a driver, so the
		only way to know where in a frame the code is would be to poll the
		CRT status port, and spinning inside a pointer-move call would
		stall the whole system for up to a frame.  Deferring the write
		until the next retrace is worse still: the last move before the
		mouse stops moving would never be applied, and the pointer would
		sit visibly short of where the user left it.

		What the driver does instead is make every latch a coherent one
		(the whole group, CR48 last), so a fast move shows at worst one
		frame of the previous position rather than a torn X/Y mix.  If a
		real Trio64 ever shows flicker during fast motion, the fix is to
		add a retrace source and coalesce here, not to change the order.

		The CR45 fields that are written back are the ones read at the
		last mode change.  If other software changed them while GEOS was
		running, the driver would write the old values back.  A mode
		change or a driver reload refreshes the cached value.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3PtrUpdateVisible	proc	near
		uses	ax, bx, cx, dx
		.enter

		; --- Has anything changed at all?  This is the test that keeps
		; the register locks out of the pointer motion fast path.

		call	S3PtrWantState		; bx, dx, cx, ax
		cmp	bx, cs:[s3LastOriginX]
		jne	movePointer
		cmp	dx, cs:[s3LastOriginY]
		jne	movePointer
		cmp	cl, cs:[s3LastPatX]
		jne	movePointer
		cmp	ch, cs:[s3LastPatY]
		jne	movePointer
		cmp	al, cs:[s3LastEnable]
		je	done

		cmp	cs:[s3CursorKind], S3CK_BT485
		jne	s3Cursor
btPointer:
		call	S3BtSetPointer
		mov	cs:[s3LastOriginX], bx
		mov	cs:[s3LastOriginY], dx
		mov	cs:[s3LastPatX], cl
		mov	cs:[s3LastPatY], ch
		mov	cs:[s3LastEnable], al
		jmp	done
s3Cursor:
		; --- Only the visibility changed.  CR45 is not part of the
		; position latch, so showing or hiding the pointer leaves the
		; position registers alone and commits nothing.

		push	ax			; S3UnlockRegs overwrites ax
		call	S3UnlockRegs
		pop	ax			; wanted enable again
		mov	ah, al			; CR45 takes the enable alone.
		mov	al, S3CR_CURSOR_CFG	; HWGC 1280 and the reserved bits
		call	S3WriteCR		; are written 0, see the CR45
						; block of s3Constant.def
		mov	cs:[s3LastEnable], al
		call	S3RelockRegs
		jmp	done

		; --- The position changed, so write the group in the order the
		; data book gives it: CR46, CR47, CR49, CR4E, CR4F, and CR48 last,
		; because writing CR48 is what commits X and Y.  Half a group is a
		; wrong pointer, not a cheaper one.
		;
		; Register lifetimes below: S3WriteCR keeps ax, bx and cx and
		; destroys dx; S3WriteCRWord keeps ax, bx and cx, takes the value
		; in dx, and destroys it; S3UnlockRegs and S3RelockRegs overwrite
		; ax and dx.  So bx (origin X) and cx (the pattern offsets) can
		; stay in registers, while the wanted enable and the wanted origin
		; Y go on the stack.  Y is pushed twice, because it is needed once
		; for CR49 and again for CR48, and the write in between destroys
		; dx.

movePointer:
		cmp	cs:[s3CursorKind], S3CK_BT485
		je	btPointer
		push	ax			; wanted enable
		push	dx			; wanted origin Y, twice
		push	dx
		call	S3UnlockRegs

		mov	al, S3CR_CURSOR_X	; CR46 high byte, CR47 low byte
		mov	dx, bx
		call	S3WriteCRWord

		pop	dx			; CR49, the low half of Y.  It goes
		mov	ah, dl			; here, before the offsets, because
		mov	al, S3CR_CURSOR_Y_LO	; CR48 completes the pair and CR48
		call	S3WriteCR		; has to be the last write

		mov	ah, cl			; CR4E, pattern X offset
		mov	al, S3CR_CURSOR_PAT_X
		call	S3WriteCR

		mov	ah, ch			; CR4F, pattern Y offset
		mov	al, S3CR_CURSOR_PAT_Y
		call	S3WriteCR

		pop	dx			; CR48, last: this write is what
		mov	cs:[s3LastOriginY], dx	; registers X and Y together
		mov	ah, dh
		mov	al, S3CR_CURSOR_Y
		call	S3WriteCR

		mov	cs:[s3LastOriginX], bx
		mov	cs:[s3LastPatX], cl
		mov	cs:[s3LastPatY], ch

		; --- and the enable, if visibility changed with the move.

		pop	ax
		cmp	al, cs:[s3LastEnable]
		je	relock
		mov	cs:[s3LastEnable], al
		mov	ah, al			; CR45 takes the enable alone.
		mov	al, S3CR_CURSOR_CFG	; HWGC 1280 and the reserved bits
		call	S3WriteCR		; are written 0, see the CR45
						; block of s3Constant.def
relock:
		call	S3RelockRegs
done:
		.leave
		ret
S3PtrUpdateVisible	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3BtSetPointer
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Move the Bt485 cursor and switch it on or off.

CALLED BY:	INTERNAL
		S3PtrUpdateVisible

PASS:		bx, dx	- origin X and Y of the S3 cursor
		cl, ch	- pattern X and Y offsets of the S3 cursor
		al	- 1 to show the cursor, 0 to hide it

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The S3 origin is clipped at the left and top edge, and the
		pattern offsets say by how much.  The Bt485 needs no clipping:
		its position is the lower right corner, the left edge plus 64
		and the top plus 64, so a cursor partly off the screen still
		has a position of 0 or more.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3BtSetPointer	proc	near
		uses	ax, bx, cx, dx, si, di
		.enter

		push	ax			; the enable
		mov	si, bx			; left edge + 64
		mov	al, cl
		clr	ah
		sub	si, ax
		add	si, BT_CURSOR_SIZE
		mov	di, dx			; top + 64
		mov	al, ch
		sub	di, ax
		add	di, BT_CURSOR_SIZE

		call	S3UnlockRegs
		mov	bl, BT_GROUP_POSITION
		call	S3BtGroup
		mov	dx, BT_PORT_RS0		; X low, then X high
		mov	ax, si
		out	dx, al
		inc	dx
		mov	al, ah
		out	dx, al
		mov	dx, BT_PORT_RS2		; Y low, then Y high
		mov	ax, di
		out	dx, al
		inc	dx
		mov	al, ah
		out	dx, al

		pop	ax
		mov	bl, BT_MODE_OFF
		tst	al
		jz	setMode
		mov	bl, BT_MODE_WINDOWS
setMode:
		call	S3BtSetMode		; selects group 0 again
		call	S3RelockRegs

		.leave
		ret
S3BtSetPointer	endp

idata	ends
