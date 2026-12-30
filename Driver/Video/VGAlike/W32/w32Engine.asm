COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		Tseng ET4000/W32 Video Driver
FILE:		w32Engine.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	W32EngineSetup		reset the engine for the mode, and check it
	W32EngWaitIdle		wait until the engine is idle
	W32EngFill		solid rectangle
	W32EngCopy		screen-to-screen copy
	AccDrawOptRect		hook: solid rectangles (DrawOptRect)
	AccCalcScanFast		hook: the line address in a known bank
	AccNoteWinRange		hook: note the lines of the current bank
	AccKernFind		hook: binary search of sorted kerning pairs
	AccBltLine, AccBltRect	hooks: BitBLTs
	AccPolyline, AccDrawLine stubs: the DDA draws lines
	AccDrawChar, AccCharsDone stubs: the CPU draws text
	AccDrawSpecialRect	stub: the CPU draws draw masks and mix modes
	AccMonoScan		stub: the CPU draws monochrome bitmaps

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial revision

DESCRIPTION:
	The hooks are the ones of the S3 driver (s3Engine.asm), with the
	W32 accelerator below the fill and BitBLT hooks.  The accelerator
	works in bytes from video RAM address 0: an operation is a
	source, a destination, x and y counts and a raster operation, and
	writing the last byte of the destination address starts it [XF].

	A solid fill copies a colour from the scratch area at the end of
	video RAM, 8 bytes that the source wrap repeats; the CPU writes
	them through MMU aperture 0, which points there.  A copy has the
	screen as its source, from the far end when the rectangles overlap.

	XFree86 3.3.6 keeps colour expansion off on all W32 chips ("until
	it's fixed"), and has lines only on the W32p, so text, mono bitmaps
	and lines stay with the CPU.  Every operation waits until the
	engine is idle, so that the CPU may draw at once.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32EngineSetup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Reset the engine for the current mode and check that it draws.

CALLED BY:	INTERNAL
		W32Setup

PASS:		the registers open (W32OpenRegs), cs:[w32IsW32p]

RETURN:		cs:[accEngineUsable] set if the engine passed

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The hooks need 64 KiB banks (they turn a bank and an offset
		into x and y).  The scratch area is the last KiB of video RAM
		[XF]; the probe line is the last whole line below it, and it
		must be below the screen.  tseng_init_acl, then the probe of
		the S3 driver on that line: fill, copy, fill, read back.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32EngineSetup	proc	near
		uses	ax, bx, cx, dx, si, di, es
		.enter
		clr	cs:[accEngineUsable]
		clr	cs:[w32ColorValid]
ifndef	W32_BPP16
		mov	cs:[w32WinPage], 0x7fff		; no bank range known
endif
		cmp	cs:[modeInfo].VMI_winGran, 64
		LONG jne done
		cmp	cs:[modeInfo].VMI_winSize, 64
		LONG jne done
		cmp	cs:[modeInfo].VMI_bitsPerPixel, W32_BITS_PER_PIXEL
		LONG jne done
		mov	ax, cs:[modeInfo].VMI_scanSize
		cmp	ax, W32_MAX_X_BYTES
		LONG ja	done
		mov	cs:[w32Pitch], ax
		;
		; the scratch area: the last KiB of video RAM
		;
		mov	dx, {word} cs:[vesaInfo+VESA_TOTAL_MEM]	; 64 KiB blocks
		tst	dx
		LONG jz	done
		dec	dx
		mov	ax, 0x10000 - W32_SCRATCH_SIZE	; dx:ax = scratch
		mov	{word} cs:[w32Scratch], ax
		mov	{word} cs:[w32Scratch+2], dx
		cmp	dx, cs:[w32Pitch]		; quotient would overflow
		LONG jae done
		div	cs:[w32Pitch]			; ax = whole lines below it
		cmp	ax, 0x7fff
		jbe	haveLines
		mov	ax, 0x7fff
haveLines:
		dec	ax
		mov	cs:[w32LastLine], ax
		cmp	ax, cs:[modeInfo].VMI_Yres	; no invisible line ?
		LONG jb	done
		;
		; reset [XF tseng_terminate_acl, tseng_init_acl]
		;
		mov	ax, W32_REG_SEGMENT
		mov	es, ax
		test	{byte} es:[W32_REG_BASE + W32R_STATUS], W32_STATUS_BUSY
		jz	idle
		W32Out8	W32R_SUSPEND, 0x00
		W32Out8	W32R_SUSPEND, 0x01
		call	W32EngWaitIdle
		W32Out8	W32R_SUSPEND, 0x00
		W32Out8	W32R_SUSPEND, 0x10
		call	W32EngWaitIdle
		W32Out8	W32R_SUSPEND, 0x00
idle:
		W32Out8	W32R_INT_STATUS, W32_INT_CLEAR
		W32Out8	W32R_INT_MASK, W32_INT_DEADLOCK
		W32Out8	W32R_INT_STATUS, 0
		W32Out8	W32R_STATUS, 0
		W32Out8	W32R_RELOAD, 0
		W32Out8	W32R_SYNC, 1
		W32Out8	W32R_ROUTING, 0
		tst	cs:[w32IsW32p]
		jz	w32i
		W32Out16 W32R_NQ_X, 0
		W32Out16 W32R_NQ_Y, 0
		W32Out8	W32R_PIX_DEPTH, W32P_PIX_DEPTH_VALUE
		W32Out8	W32R_OSR, W32P_OSR_START
		jmp	common
w32i:
		W32Out16 W32R_X_POS, 0
		W32Out16 W32R_Y_POS, 0
		W32Out8	W32R_OSR, 0
		W32Out8	W32R_VBS, 0
common:
		mov	ax, cs:[w32Pitch]
		dec	ax
		W32Out16 W32R_DST_YOFF, ax
		W32Out8	W32R_XY_DIR, 0
		W32Out8	W32R_MMU_CONTROL, W32_MMU_LINEAR
		mov	ax, {word} cs:[w32Scratch]
		W32Out16 W32R_MMU_BASE0, ax
		mov	ax, {word} cs:[w32Scratch+2]
		W32Out16 W32R_MMU_BASE0+2, ax
		call	W32EngWaitIdle
		LONG jc	done
		;
		; the probe: fill 32 pixels at the start of the last line,
		; copy 16 of them to the right, fill 32 more, read all back
		;
		mov	ax, 0
		mov	bx, cs:[w32LastLine]
		mov	cx, 32
		mov	dx, 1
		mov	si, W32_PROBE_COLOR1
		call	W32EngFill
		LONG jc	done
		mov	ax, 4
		mov	cx, 64
		mov	dx, cs:[w32LastLine]
		mov	bx, dx
		mov	si, 16
		mov	di, 1
		call	W32EngCopy
		jc	done
		mov	ax, 32
		mov	bx, cs:[w32LastLine]
		mov	cx, 32
		mov	dx, 1
		mov	si, W32_PROBE_COLOR2
		call	W32EngFill
		jc	done
		; read back: 0-31 colour 1, 32-63 colour 2, 64-79 colour 1
		mov	ax, cs:[w32LastLine]
		clr	dx
		push	ds
		CalcScanLineSrc	ax, dx, ds		; ds:ax -> the line
		mov	si, ax
		mov	cx, 32
		mov	ax, W32_PROBE_COLOR1
		call	W32EngCompare
		jne	readBad
		mov	cx, 32
		mov	ax, W32_PROBE_COLOR2
		call	W32EngCompare
		jne	readBad
		mov	cx, 16
		mov	ax, W32_PROBE_COLOR1
		call	W32EngCompare
readBad:
		pop	ds
		jne	done
		mov	al, cs:[w32AccelOps]
		mov	cs:[accEngineUsable], al
done:
		.leave
		ret
W32EngineSetup	endp

; compare cx pixels at ds:si with ax (al): ZF set if all equal
W32EngCompare	proc	near
nextPixel:
ifdef	W32_BPP16
		cmp	ds:[si], ax
		jne	done
		inc	si
else
		cmp	ds:[si], al
		jne	done
endif
		inc	si
		loop	nextPixel
		cmp	al, al				; ZF = equal
done:
		ret
W32EngCompare	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32EngWaitIdle
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Wait until the engine has drawn everything.

CALLED BY:	INTERNAL

PASS:		nothing

RETURN:		carry set if the engine did not become idle: given up

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Accelerator status bit 1 is set while the engine works, bit 2
		while an XY block runs [XF WAIT_ACL, 86].

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32EngWaitIdle	proc	near
		push	cx
		push	dx
		push	es
		mov	cx, W32_REG_SEGMENT
		mov	es, cx
		mov	dx, W32_WAIT_LOOPS_HIGH
outer:
		clr	cx
inner:
		test	{byte} es:[W32_REG_BASE + W32R_STATUS], W32_STATUS_BUSY
		jz	done				; (carry clear)
		loop	inner
		dec	dx
		jnz	outer
		clr	cs:[accEngineUsable]		; give up on the engine
		stc
done:
		pop	es
		pop	dx
		pop	cx
		ret
W32EngWaitIdle	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32EngAddr
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The video RAM address of a pixel.

CALLED BY:	INTERNAL

PASS:		ax, bx	- x, y

RETURN:		dx:ax	- address of the first byte of the pixel

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32EngAddr	proc	near
		push	cx
		mov	cx, ax
		W32PixToByte cx				; cx = x in bytes
		mov	ax, bx
		mul	cs:[w32Pitch]			; dx:ax = y * pitch
		add	ax, cx
		adc	dx, 0
		pop	cx
		ret
W32EngAddr	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32EngStart
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the counts, write the destination address, which starts
		the operation, and wait until it is done.

CALLED BY:	INTERNAL
		W32EngFill, W32EngCopy

PASS:		es	- W32_REG_SEGMENT
		cx	- width in pixels, di - height in lines
		dx:ax	- destination address

RETURN:		carry set if the engine failed

DESTROYED:	ax, cx, dx

PSEUDO CODE/STRATEGY:
		The x count is in bytes: the W32p counts (width - 1) pixels
		with its pixel depth, the W32 and W32i width bytes - 1
		[XF SET_XY].

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32EngStart	proc	near
		push	ax
		tst	cs:[w32IsW32p]
		jz	countW32
		dec	cx
		W32PixToByte cx
		jmp	haveCount
countW32:
		W32PixToByte cx
		dec	cx
haveCount:
		W32Out16 W32R_X_COUNT, cx
		mov	cx, di
		dec	cx
		W32Out16 W32R_Y_COUNT, cx
		pop	ax
		W32Out16 W32R_DST_ADDR, ax
		W32Out16 W32R_DST_ADDR+2, dx		; byte A3h starts it
		tst	cs:[w32IsW32p]
		jnz	started
		W32Out8	W32R_OSR, W32_OSR_START
started:
		call	W32EngWaitIdle
		ret
W32EngStart	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32EngFill
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Fill a rectangle with a colour, and wait until it is done.

CALLED BY:	INTERNAL

PASS:		ax, bx	- left, top
		cx, dx	- width, height
		si	- colour

RETURN:		carry set if the engine failed

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The colour is 8 bytes in the scratch area, written through
		MMU aperture 0 only when it changed; the source wrap repeats
		them [XF SET_FG_COLOR].  The engine is idle here: every
		operation waits at its end.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32EngFill	proc	near
		uses	ax, bx, cx, dx, di, es
		.enter
		push	cx
		push	ax
		mov	di, dx				; di = height
		;
		; the colour
		;
		tst	cs:[w32ColorValid]
		jz	newColor
		cmp	si, cs:[w32Color]
		je	haveColor
newColor:
		mov	cs:[w32Color], si
		mov	cs:[w32ColorValid], 1
		mov	ax, W32_MMU0_SEGMENT
		mov	es, ax
		mov	ax, si
ifndef	W32_BPP16
		mov	ah, al
endif
		mov	es:[0], ax
		mov	es:[2], ax
		mov	es:[4], ax
		mov	es:[6], ax
haveColor:
		mov	ax, W32_REG_SEGMENT
		mov	es, ax
		W32Out8	W32R_FG_ROP, W32_ROP_SRC
		W32Out8	W32R_ROUTING, 0
		mov	ax, {word} cs:[w32Scratch]
		W32Out16 W32R_SRC_ADDR, ax
		mov	ax, {word} cs:[w32Scratch+2]
		W32Out16 W32R_SRC_ADDR+2, ax
		W32Out16 W32R_SRC_YOFF, W32_COLOR_YOFF
		mov	al, W32_SRC_WRAP_COLOR
		tst	cs:[w32IsW32p]
		jz	haveWrap
		mov	al, W32P_SRC_WRAP_COLOR
haveWrap:
		W32Out8	W32R_SRC_WRAP, al
		W32Out8	W32R_XY_DIR, 0
		pop	ax
		call	W32EngAddr			; dx:ax = destination
		pop	cx
		call	W32EngStart
		.leave
		ret
W32EngFill	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32EngCopy
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy a rectangle on the screen, and wait until it is done.

CALLED BY:	INTERNAL

PASS:		ax, bx	- source left, top
		cx, dx	- destination left, top
		si, di	- width, height

RETURN:		carry set if the engine failed

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Overlapping rectangles: the engine walks bottom to top when
		the destination is below the source, and right to left when
		it is on the same lines and right of it.  Then the addresses
		are those of the last line, and of the last byte of a line
		[XF TsengSubsequentScreenToScreenCopy; WP].

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32EngCopy	proc	near
		uses	ax, bx, cx, dx, si, di, bp, es
		.enter
		clr	bp				; bp = XY direction
		cmp	dx, bx				; destination below source ?
		jg	bottomUp
		jl	program
		cmp	cx, ax				; same lines: right of it ?
		jle	program
		ornf	bp, W32_DIR_X_DOWN
		add	ax, si
		dec	ax
		add	cx, si
		dec	cx
		jmp	program
bottomUp:
		ornf	bp, W32_DIR_Y_DOWN
		add	bx, di
		dec	bx
		add	dx, di
		dec	dx
program:
		push	cx				; destination x, y
		push	dx
		call	W32EngAddr			; dx:ax = source
		test	bp, W32_DIR_X_DOWN
		jz	haveSource
		add	ax, (1 shl W32_PIXEL_SHIFT) - 1	; last byte of the pixel
		adc	dx, 0
haveSource:
		mov	cx, W32_REG_SEGMENT
		mov	es, cx
		W32Out8	W32R_FG_ROP, W32_ROP_SRC
		W32Out8	W32R_ROUTING, 0
		W32Out8	W32R_SRC_WRAP, W32_SRC_WRAP_NONE
		mov	cx, cs:[w32Pitch]
		dec	cx
		W32Out16 W32R_SRC_YOFF, cx
		mov	cx, bp
		W32Out8	W32R_XY_DIR, cl
		W32Out16 W32R_SRC_ADDR, ax
		W32Out16 W32R_SRC_ADDR+2, dx
		pop	bx				; destination y
		pop	ax				; destination x
		call	W32EngAddr			; dx:ax = destination
		test	bp, W32_DIR_X_DOWN
		jz	haveDest
		add	ax, (1 shl W32_PIXEL_SHIFT) - 1
		adc	dx, 0
haveDest:
		mov	cx, si				; width, di = height
		call	W32EngStart
		.leave
		ret
W32EngCopy	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccDrawOptRect
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Fill DrawOptRect's rectangle with the engine.

CALLED BY:	INTERNAL
		DrawOptRect (vga8Output.asm, ifdef ACC_ENGINE)

PASS:		as DrawOptRect: es:di = first pixel, dx = width - 1,
		bp = lines, cs:[currentColor]

RETURN:		carry clear if drawn, carry set if the CPU must draw it

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccDrawOptRect	proc	near
		uses	ax, bx, cx, dx, si
		.enter
		mov	cx, dx
		inc	cx				; cx = width
		cmp	bp, W32_ENGINE_MIN_LINES
		jae	useEngine
		mov	ax, cx
		mul	bp				; dx:ax = pixels
		tst	dx
		jnz	useEngine
		cmp	ax, W32_ENGINE_MIN_PIXELS
		jb	software
useEngine:
		mov	dx, cs:[curWinPage]
		tst	dx
		js	software
		mov	ax, di
		div	cs:[w32Pitch]			; ax = y, dx = x
		W32ByteToPix	dx
		mov	bx, ax				; bx = y
		W32LoadColor
		mov	si, ax				; si = colour
		mov	ax, dx				; ax = x
		mov	dx, bp				; dx = height
		call	W32EngFill			; carry from the engine
		jmp	done
software:
		stc
done:
		.leave
		ret
AccDrawOptRect	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccCalcScanFast
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The address of a line in the bank that is set, without the
		bank calculation (see s3Engine.asm).

CALLED BY:	INTERNAL
		vidcomOutput.asm, ifdef ACC_ENGINE

PASS:		bx	- line
		ax	- byte offset in the line

RETURN:		carry clear: es:bx = the address
		carry set: the caller calculates it

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
ifndef	W32_BPP16	; the bank fast path: VGA8 only (vidcomOutput.asm)
AccCalcScanFast	proc	near
		push	dx
		mov	dx, cs:[w32WinPage]
		cmp	dx, cs:[curWinPage]
		jne	slow
		cmp	dx, cs:[curWinPageSrc]
		jne	slow
		cmp	bx, cs:[w32WinFirstY]
		jb	slow
		cmp	bx, cs:[w32WinLastY]
		ja	slow
		push	bx
		mov	bl, cs:[writeWindow]
		clr	bh
		shl	bx, 1
		cmp	dx, cs:[winBankSet][bx]
		jne	slowPop
		mov	bl, cs:[readWindow]
		shl	bx, 1
		cmp	dx, cs:[winBankSet][bx]
slowPop:
		pop	bx
		jne	slow
		push	ax
		mov	ax, bx
		sub	ax, cs:[w32WinFirstY]
		mul	cs:[modeInfo].VMI_scanSize
		add	ax, cs:[w32WinFirstOff]		; ax = line offset
		pop	bx				; bx = byte offset
		xchg	ax, bx				; ax = byte offset
		add	bx, ax				; bx = address
		mov	es, cs:[writeSegment]
		pop	dx
		clc
		ret
slow:
		pop	dx
		stc
		ret
AccCalcScanFast	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccNoteWinRange
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Note the lines that lie wholly in the bank that is set.

CALLED BY:	INTERNAL
		vidcomOutput.asm, ifdef ACC_ENGINE

PASS:		cs:[curWinPage], cs:[curWinPageSrc]

RETURN:		nothing

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccNoteWinRange	proc	near
		uses	ax, dx
		.enter
		tst	cs:[accEngineUsable]
		jz	done
		mov	dx, cs:[curWinPage]
		tst	dx
		js	done
		cmp	dx, cs:[curWinPageSrc]
		jne	done
		cmp	dx, cs:[w32WinPage]
		je	done				; known already
		push	dx
		mov	ax, cs:[modeInfo].VMI_scanSize
		dec	ax				; dx:ax = P*64K + pitch-1
		div	cs:[modeInfo].VMI_scanSize
		mov	cs:[w32WinFirstY], ax
		mul	cs:[modeInfo].VMI_scanSize
		mov	cs:[w32WinFirstOff], ax		; low word: offset in bank
		pop	dx
		push	dx
		inc	dx
		clr	ax				; dx:ax = (P+1) * 64K
		div	cs:[modeInfo].VMI_scanSize
		dec	ax
		mov	cs:[w32WinLastY], ax
		pop	dx
		mov	cs:[w32WinPage], dx
done:
		.leave
		ret
AccNoteWinRange	endp
endif	; not W32_BPP16

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccKernFind
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	repne scasw over the kerning pairs, as a binary search when
		the kernel sorted them (see s3Engine.asm).

CALLED BY:	INTERNAL
		vidcomChars.asm, ifdef ACC_ENGINE

PASS:		es:di	- the pairs, cx = number, ax = the pair to find

RETURN:		as repne scasw: Z set and di after the pair if found

DESTROYED:	cx, di

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccKernFind	proc	near
		jcxz	notFound
		test	es:[FB_flags], ACC_FBF_KERN_SORTED
		jnz	binary
		repne	scasw
		ret
binary:
		push	bx, si
		mov	bx, cx
		shl	bx, 1
		add	bx, di			; bx = end of the pairs
		push	bx
search:
		cmp	di, bx			; first pair >= ax is at di
		jae	searched
		mov	si, bx
		sub	si, di
		shr	si, 1
		andnf	si, not 1
		add	si, di			; si = middle pair
		cmp	es:[si], ax
		jae	goLeft
		lea	di, [si+2]
		jmp	search
goLeft:
		mov	bx, si
		jmp	search
searched:
		pop	bx
		cmp	di, bx
		jae	notFoundPop
		cmp	es:[di], ax
		jne	notFoundPop
		lea	di, [di+2]		; Z still set
		pop	bx, si
		ret
notFoundPop:
		pop	bx, si
notFound:
		test	sp, sp			; Z clear: not found
		ret
AccKernFind	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccBltLine
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy one line of a BitBLT with the engine.

CALLED BY:	INTERNAL
		BltSimpleLine (vidcomRaster.asm, ifdef ACC_ENGINE)

PASS:		bp	- destination line
		ss:[bmLeft], ss:[bmRight], ss:[d_x1], ss:[d_x1src],
		ss:[d_y1], ss:[d_y2]

RETURN:		carry set if the engine failed

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccBltLine	proc	far
		uses	ax, bx, cx, dx, si, di
		.enter
		mov	cx, ss:[bmLeft]			; destination x
		mov	si, ss:[bmRight]
		sub	si, cx
		inc	si				; width
		mov	ax, cx
		sub	ax, ss:[d_x1]
		add	ax, ss:[d_x1src]		; source x
		mov	dx, bp				; destination y
		mov	bx, bp
		sub	bx, ss:[d_y2]
		add	bx, ss:[d_y1]			; source y
		mov	di, 1
		call	W32EngCopy
		.leave
		ret
AccBltLine	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccBltRect
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy the whole BitBLT rectangle at once, when the window
		mask is one rectangle (see s3Engine.asm).

CALLED BY:	INTERNAL
		vidcomRaster.asm, ifdef ACC_ENGINE

PASS:		ds	- the window; ss:[d_x1src], ss:[d_y1], ss:[d_x1],
		ss:[d_y2], ss:[d_dx], ss:[d_dy]

RETURN:		carry clear if done, carry set if the caller must do it

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccBltRect	proc	far
		uses	ax, bx, cx, dx, si, di, bp
		.enter
		test	cs:[accEngineUsable], mask AEO_BLT
		jz	software
		mov	al, ds:[W_grFlags]
		and	al, mask WGF_MASK_SIMPLE or mask WGF_MASK_NULL
		cmp	al, mask WGF_MASK_SIMPLE
		jne	software			; not one rectangle
		mov	ax, ss:[d_x1src]
		mov	bx, ss:[d_y1]
		mov	cx, ss:[d_x1]
		mov	dx, ss:[d_y2]
		mov	si, ss:[d_dx]			; width
		mov	di, ss:[d_dy]			; height
		mov	bp, ds:[W_maskRect].R_left	; columns left of the mask
		sub	bp, cx
		jle	leftDone
		add	ax, bp
		add	cx, bp
		sub	si, bp
leftDone:
		mov	bp, ds:[W_maskRect].R_top	; lines above the mask
		sub	bp, dx
		jle	topDone
		add	bx, bp
		add	dx, bp
		sub	di, bp
topDone:
		mov	bp, ds:[W_maskRect].R_right	; widest that fits
		sub	bp, cx
		inc	bp
		cmp	si, bp
		jle	rightDone
		mov	si, bp
rightDone:
		mov	bp, ds:[W_maskRect].R_bottom	; highest that fits
		sub	bp, dx
		inc	bp
		cmp	di, bp
		jle	bottomDone
		mov	di, bp
bottomDone:
		tst	si
		jle	nothing
		tst	di
		jle	nothing
		tst	ax				; source left of the screen
		js	software
		tst	bx				; source above the screen
		js	software
		call	W32EngCopy			; carry from the engine
		jmp	done
nothing:
		clc					; all of it is clipped
		jmp	done
software:
		stc
done:
		.leave
		ret
AccBltRect	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPolyline, AccDrawLine, AccDrawChar, AccCharsDone,
		AccDrawSpecialRect, AccMonoScan
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The hooks the W32 engine does not take: carry set, the CPU
		draws.  AccDrawChar, AccDrawSpecialRect and AccMonoScan are
		called only with AEO_EXPAND, which the driver never sets.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccPolyline	proc	far
		stc
		ret
AccPolyline	endp

AccDrawLine	proc	far
		stc
		ret
AccDrawLine	endp

AccDrawChar	proc	near
		stc
		ret
AccDrawChar	endp

AccCharsDone	proc	near
		ret
AccCharsDone	endp

AccDrawSpecialRect	proc	near
		stc
		ret
AccDrawSpecialRect	endp

AccMonoScan	proc	far
		stc
		ret
AccMonoScan	endp
