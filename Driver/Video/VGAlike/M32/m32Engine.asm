COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		ATI Mach32 Video Driver
FILE:		m32Engine.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	M32EngineSetup		prepare and test the engine for the mode
	M32EngineRelease	stop using the engine before a mode set
	M32EngWait		wait until the engine is idle
	M32EngFill		solid rectangle fill
	M32EngCopy		screen-to-screen copy
	M32EngLine		solid line with the pixels of VidLineDDA
	M32EngExpandStart	start a colour expansion of host data
	AccDrawOptRect		DrawOptRect through the engine
	AccBltLine, AccBltRect	BitBLTs through the engine
	AccPolyline, AccDrawLine lines through the engine
	AccDrawChar		text through the engine
	AccDrawSpecialRect	draw masks and mix modes through the engine
	AccMonoScan		monochrome bitmaps through the engine

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

DESCRIPTION:
	The draw engine of the ATI Mach32 (68800).

	The Mach32 has the 8514/A register set at I/O addresses (index shl
	12) or 2E8h, and ATI extensions at (index shl 12) or 2EEh [XF].
	Fills, copies and lines use the 8514/A commands, the same as the S3
	driver (s3Engine.asm, from which this file comes).  The colour
	expansion of host data uses the ATI extension DP_CONFIG: the 8514/A
	expansion (PIX_CNTL = CPU data) draws nothing in 86Box, and the
	host data of DP_CONFIG is one bit stream for the whole rectangle:
	a line does not start with a new data word [AP].

	The video mode is a VESA mode of ATI's VVESA.COM: the Mach32 BIOS
	has no VESA functions.  In the 64K-colour modes the display uses
	the accelerator CRTC, and the engine and the VESA window share the
	video RAM [AP].  The engine is used only after a fill and a copy in
	invisible video RAM read back correctly through the window.

	Sources: see m32Constant.def.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

idata	segment

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32EngineSetup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find out whether the engine can draw in the current mode,
		and switch it on if geos.ini asks for it.

CALLED BY:	INTERNAL
		M32Setup

PASS:		cs:[modeInfo], cs:[vesaInfo] - filled by VidSetVESA
		cs:[m32AccelMode], cs:[m32AccelOps] - what geos.ini asks for
		cs:[m32Found]	- nonzero if M32Identify found a Mach32

RETURN:		cs:[accEngineUsable] nonzero if the drawing hooks may use the
		engine

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		1.  Nothing at all if the ini file asks for software.
		2.  The window must be 64 KiB with 64 KiB granularity, because
		    the hooks compute the screen position from the window page
		    and the offset.
		3.  The engine pixel size (R_EXT_GE_CONFIG bits 5-4) must be
		    the pixel size of the mode.
		4.  Engine offset 0, engine pitch = the line in pixels / 8, the
		    clip rectangle all of video RAM, as mach32init.c [XF].
		5.  Fill and copy in the last line of video RAM and read the
		    result back through the memory window.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32EngineSetup	proc	near
		uses	ax, bx, cx, dx, si, di, ds
		.enter

		clr	cs:[accEngineUsable]
ifndef	M32_BPP16
		mov	cs:[m32WinPage], 0x7fff	; no bank range known
endif
		clr	cs:[m32CharState]

		cmp	cs:[m32AccelMode], M32ACCEL_SOFTWARE
		LONG je	done
		tst	cs:[m32Found]
		LONG jz	done
		cmp	cs:[modeInfo].VMI_winGran, 64
		LONG jne done
		cmp	cs:[modeInfo].VMI_winSize, 64
		LONG jne done
		cmp	cs:[modeInfo].VMI_bitsPerPixel, M32_BITS_PER_PIXEL
		LONG jne done

		mov	dx, M32_ADDR_R_EXT_GE_CONFIG
		in	ax, dx
		andnf	ax, M32_GE_PIXEL_WIDTH_MASK
		cmp	ax, M32_GE_PIXEL_WIDTH
		LONG jne done

		;
		; The pitch: a multiple of 8 pixels that the engine can
		; reach (11-bit coordinates).
		;
		mov	ax, cs:[modeInfo].VMI_scanSize
		mov	cs:[m32Pitch], ax
		M32ByteToPix	ax
		test	ax, 7
		LONG jnz done
		cmp	ax, M32_COORD_LIMIT
		LONG ja	done
		mov	di, ax				; di = pixels in a line

		;
		; The engine draws the screen and two lines below it, where
		; the tests draw (the line test needs two).  The video RAM
		; must have them, and the engine must reach them.  86Box
		; reaches only the first MiB with a pitch other than 1024
		; pixels [AP], so the driver uses no more.
		;
		mov	dx, {word} cs:[vesaInfo+VESA_TOTAL_MEM]	; 64 KiB blocks
		clr	ax				; dx:ax = bytes
		cmp	dx, cs:[m32Pitch]		; quotient would overflow
		LONG jae done
		div	cs:[m32Pitch]			; ax = lines of video RAM
		mov	bx, cs:[modeInfo].VMI_Yres
		inc	bx				; bx = the second line below
		cmp	ax, bx				; not two invisible lines ?
		LONG jbe done
		cmp	bx, M32_COORD_LIMIT
		LONG jae done
		mov	cs:[m32LastLine], bx

		call	M32EngWaitIdle
		LONG jc	done
		mov	dx, M32_ADDR_GE_OFFSET_LO
		clr	ax
		out	dx, ax
		mov	dx, M32_ADDR_GE_OFFSET_HI
		out	dx, ax
		mov	dx, M32_ADDR_EXT_SCISSOR_L
		out	dx, ax
		mov	dx, M32_ADDR_EXT_SCISSOR_T
		out	dx, ax
		mov	dx, M32_ADDR_GE_PITCH
		mov	ax, di
		shr	ax, 1
		shr	ax, 1
		shr	ax, 1
		out	dx, ax
		mov	dx, M32_ADDR_EXT_SCISSOR_R
		mov	ax, di
		dec	ax
		out	dx, ax
		mov	dx, M32_ADDR_EXT_SCISSOR_B
		mov	ax, cs:[m32LastLine]
		out	dx, ax
		mov	dx, M32_ADDR_MULTIFUNC
		mov	ax, M32_MF_PIX_CNTL		; mix select: foreground
		out	dx, ax
		mov	dx, M32_ADDR_WRT_MASK
		mov	ax, 0xFFFF
		out	dx, ax
		mov	dx, M32_ADDR_RD_MASK
		out	dx, ax

		;
		; Fill pixels 0-31 of the last line with colour 1, copy
		; pixels 4-19 to 64-79, fill pixels 32-63 with colour 2: the
		; line must read 32 x colour 1, 32 x colour 2, 16 x colour 1.
		;
		mov	ax, 0
		mov	bx, cs:[m32LastLine]
		mov	cx, 32
		mov	dx, 1
		mov	si, M32_PROBE_COLOR1
		call	M32EngFill
		LONG jc	done
		mov	ax, 4
		mov	cx, 64
		mov	dx, cs:[m32LastLine]
		mov	si, 16
		mov	di, 1
		call	M32EngCopy
		LONG jc	done
		mov	ax, 32
		mov	bx, cs:[m32LastLine]
		mov	cx, 32
		mov	dx, 1
		mov	si, M32_PROBE_COLOR2
		call	M32EngFill
		LONG jc	done

		mov	ax, cs:[m32LastLine]
		clr	dx
		push	ds
		CalcScanLineSrc	ax, dx, ds		; ds:ax -> the line
		mov	si, ax
		mov	cx, 32
		mov	ax, M32_PROBE_COLOR1
		call	M32EngCompare
		jne	readBad
		mov	cx, 32
		mov	ax, M32_PROBE_COLOR2
		call	M32EngCompare
		jne	readBad
		mov	cx, 16
		mov	ax, M32_PROBE_COLOR1
		call	M32EngCompare
readBad:
		pop	ds
		jne	done

		cmp	cs:[m32AccelMode], M32ACCEL_HARDWARE
		jne	done
		mov	al, cs:[m32AccelOps]
		mov	cs:[accEngineUsable], al
		test	al, mask AEO_LINE
		jz	lineOK
		call	M32EngLineTest
		jnc	lineOK
		andnf	cs:[accEngineUsable], not mask AEO_LINE
lineOK:
		test	cs:[accEngineUsable], mask AEO_EXPAND
		jz	done
		call	M32EngExpandTest
		jnc	done
		andnf	cs:[accEngineUsable], not mask AEO_EXPAND
done:
		.leave
		ret
M32EngineSetup	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32EngCompare
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Compare cx pixels at ds:si with al (ax with 2-byte pixels).

CALLED BY:	INTERNAL
		M32EngineSetup

PASS:		ds:si	- pixels
		cx	- count
		al	- expected value (ax with 2-byte pixels)

RETURN:		ZF set if all pixels are equal to it
		si	- after the bytes

DESTROYED:	cx

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32EngCompare	proc	near
ifdef	M32_BPP16
nextPixel:
		cmp	ds:[si], ax			; 2-byte pixels
		jne	done
		inc	si
		inc	si
		loop	nextPixel
		cmp	ax, ax				; ZF = equal
else
nextByte:
		cmp	ds:[si], al
		jne	done
		inc	si
		loop	nextByte
		cmp	al, al				; ZF = equal
endif
done:
		ret
M32EngCompare	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32EngineRelease
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Stop using the engine before a mode set.

CALLED BY:	INTERNAL
		M32Release

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Wait until the engine is idle.  The set-up changes only
		engine registers that each mode set of the BIOS sets again,
		so nothing needs to be put back.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32EngineRelease	proc	near
		tst	cs:[accEngineUsable]
		jz	done
		clr	cs:[accEngineUsable]
		clr	cs:[m32CharState]
		call	M32EngWaitIdle
done:
		ret
M32EngineRelease	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32EngWait
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Wait until the engine is idle.

CALLED BY:	INTERNAL

PASS:		nothing

RETURN:		carry set if the engine did not become idle; the engine is
		then switched off for the drawing hooks

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		M32EngWait is for the commands that change colour and
		mixes: it also forgets the colour of AccDrawChar.
		GP_STAT bit 9 is set while a command runs, bit 0 while the
		FIFO holds entries (XFree86 WaitIdleEmpty [XF]).  The wait
		has a limit, so a chip that never answers costs one slow
		call and then the software path.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32EngWait	proc	near
		mov	cs:[m32CharState], 0
		FALL_THRU	M32EngWaitIdle
M32EngWait	endp

M32EngWaitIdle	proc	near
		uses	ax, cx, dx
		.enter
		mov	dx, M32_ADDR_GE_CMD
		mov	cx, M32_WAIT_LOOPS_HIGH
outer:
		push	cx
		clr	cx
inner:
		in	ax, dx
		test	ax, M32_GE_BUSY
		jz	idle
		loop	inner
		pop	cx
		loop	outer
		clr	cs:[accEngineUsable]		; give up on the engine
		stc
		jmp	done
idle:
		pop	cx
		clc
done:
		.leave
		ret
M32EngWaitIdle	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32EngFill
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Fill a rectangle with one colour.

CALLED BY:	INTERNAL

PASS:		ax, bx	- left, top
		cx, dx	- width, height (both at least 1)
		si	- colour (low byte)

RETURN:		carry set if the engine did not become idle

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		XFree86 s3frect.c: FRGD_MIX = foreground colour source, mix
		"new", then CMD_RECT, increasing X and Y, draw, across the
		plane, write.  The command starts when CMD is written, so it is
		written last.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32EngFill	proc	near
		uses	ax, dx, di
		.enter
		mov	di, dx				; di = height
		push	ax
		call	M32EngWait
		pop	ax
		jc	done
		mov	dx, M32_ADDR_CUR_X
		out	dx, ax
		mov	dx, M32_ADDR_CUR_Y
		mov	ax, bx
		out	dx, ax
		mov	dx, M32_ADDR_FRGD_COLOR
		mov	ax, si
		out	dx, ax
		mov	dx, M32_ADDR_FRGD_MIX
		mov	ax, M32_FSS_FRGDCOL or M32_MIX_SRC
		out	dx, ax
		mov	dx, M32_ADDR_MAJ_AXIS_PCNT
		mov	ax, cx
		dec	ax
		out	dx, ax
		mov	ax, di
		dec	ax
		; MIN_AXIS_PCNT is index 0 of MULTIFUNC_CNTL
		mov	dx, M32_ADDR_MULTIFUNC
		out	dx, ax
		mov	dx, M32_ADDR_GE_CMD
		mov	ax, M32_CMD_RECT_FILL
		out	dx, ax
		call	M32EngWait
done:
		.leave
		ret
M32EngFill	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32EngCopy
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy a rectangle of the screen to another place of the screen.

CALLED BY:	INTERNAL

PASS:		ax, bx	- source left, top
		cx, dx	- destination left, top
		si, di	- width, height (both at least 1)

RETURN:		carry set if the engine did not become idle

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		XFree86 s3blt.c: the direction bits follow the overlap.  When
		the destination is to the right of the source the copy runs
		from right to left and starts at the right edge, and the same
		for Y.  Then source and destination overlap safely.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32EngCopy	proc	near
		uses	ax, bx, cx, dx, bp
		.enter
		push	ax
		call	M32EngWait
		pop	ax
		jc	done

		mov	bp, M32_CMD_BITBLT_BASE
		cmp	cx, ax				; destination right of source ?
		jg	rightToLeft
		ornf	bp, M32_CMD_INC_X
		jmp	checkY
rightToLeft:
		add	ax, si
		dec	ax
		add	cx, si
		dec	cx
checkY:
		cmp	dx, bx				; destination below source ?
		jg	bottomUp
		ornf	bp, M32_CMD_INC_Y
		jmp	program
bottomUp:
		add	bx, di
		dec	bx
		add	dx, di
		dec	dx
program:
		push	dx
		mov	dx, M32_ADDR_CUR_X
		out	dx, ax
		mov	dx, M32_ADDR_CUR_Y
		mov	ax, bx
		out	dx, ax
		mov	dx, M32_ADDR_DESTX
		mov	ax, cx
		out	dx, ax
		pop	ax
		mov	dx, M32_ADDR_DESTY
		out	dx, ax
		mov	dx, M32_ADDR_FRGD_MIX
		mov	ax, M32_FSS_BITBLT or M32_MIX_SRC
		out	dx, ax
		mov	dx, M32_ADDR_MAJ_AXIS_PCNT
		mov	ax, si
		dec	ax
		out	dx, ax
		mov	ax, di
		dec	ax
		; MIN_AXIS_PCNT is index 0 of MULTIFUNC_CNTL
		mov	dx, M32_ADDR_MULTIFUNC
		out	dx, ax
		mov	dx, M32_ADDR_GE_CMD
		mov	ax, bp
		out	dx, ax
		call	M32EngWait
done:
		.leave
		ret
M32EngCopy	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccDrawOptRect
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Fill DrawOptRect's rectangle with the engine.

CALLED BY:	INTERNAL
		DrawOptRect (vga8Output.asm, ifdef ACC_ENGINE)

PASS:		as DrawOptRect: dx = bytes in a line - 1, es:di = first
		byte, bp = number of lines; solid colour cs:[currentColor]

RETURN:		carry clear if the rectangle is drawn, carry set if the
		caller must draw it

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The window is 64 KiB with 64 KiB granularity (M32EngineSetup
		checked it), so curWinPage:di is the byte address in video RAM,
		and one divide by the pitch gives Y and X.  Small rectangles
		stay with the CPU, which needs no port writes for them.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccDrawOptRect	proc	near
		uses	ax, bx, cx, dx, si
		.enter
		mov	cx, dx
		inc	cx				; cx = width
		mov	ax, cx
		mul	bp				; dx:ax = pixels
		tst	dx
		jnz	useEngine
		cmp	ax, M32_ENGINE_MIN_PIXELS
		jb	software
useEngine:
		mov	dx, cs:[curWinPage]
		tst	dx
		js	software
		mov	ax, di
		div	cs:[m32Pitch]			; ax = y, dx = x
		M32ByteToPix	dx
		mov	bx, ax				; bx = y
		M32LoadColor
		mov	si, ax				; si = colour
		mov	ax, dx				; ax = x
		mov	dx, bp				; dx = height
		call	M32EngFill			; carry from the engine
		jmp	done
software:
		stc
done:
		.leave
		ret
AccDrawOptRect	endp


ifndef	M32_BPP16	; the bank fast path: VGA8 only (vidcomOutput.asm)
COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccCalcScanFast
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find the address of a rectangle's first line without
		setting the windows, if the line is in the bank that is set

CALLED BY:	DrawSimpleRect

PASS:		bx	= scan line
		ax	= byte offset in the line

RETURN:		carry clear:	bx = offset in the window
				es = write window segment
		carry set:	nothing changed, use CalcScanLineBoth

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		CalcScanLineBoth calls SetVESAWinSrc and SetVESAWin for each
		rectangle: polygons and ellipses come as one rectangle per
		line.  If the line lies wholly in the bank that both windows
		show, those calls change nothing, so the address is computed
		here from the line range that AccNoteWinRange stored.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccCalcScanFast	proc	near
		push	dx
		mov	dx, cs:[m32WinPage]
		cmp	dx, cs:[curWinPage]
		jne	slow
		cmp	dx, cs:[curWinPageSrc]
		jne	slow
		cmp	bx, cs:[m32WinFirstY]
		jb	slow
		cmp	bx, cs:[m32WinLastY]
		ja	slow
		;
		; The blit code moves a window without changing curWinPage:
		; check the banks that are really set.
		;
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
		sub	ax, cs:[m32WinFirstY]
		mul	cs:[modeInfo].VMI_scanSize
		add	ax, cs:[m32WinFirstOff]		; ax = line offset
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

SYNOPSIS:	Store the lines that lie wholly in the bank just set

CALLED BY:	DrawSimpleRect, after CalcScanLineBoth

PASS:		curWinPage, curWinPageSrc set

RETURN:		m32WinPage, m32WinFirstY, m32WinLastY, m32WinFirstOff

DESTROYED:	nothing (flags)

PSEUDO CODE/STRATEGY:
		Only with the engine on: M32EngineSetup checked that the window
		is 64 KiB with 64 KiB granularity, so bank P holds the bytes
		P * 64K to P * 64K + 0xFFFF of video RAM.
			first = (P * 64K + pitch - 1) / pitch
			last  = (P + 1) * 64K / pitch - 1

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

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
		cmp	dx, cs:[m32WinPage]
		je	done				; known already
		push	dx
		mov	ax, cs:[modeInfo].VMI_scanSize
		dec	ax				; dx:ax = P*64K + pitch-1
		div	cs:[modeInfo].VMI_scanSize
		mov	cs:[m32WinFirstY], ax
		mul	cs:[modeInfo].VMI_scanSize
		mov	cs:[m32WinFirstOff], ax		; low word: offset in bank
		pop	dx
		push	dx
		inc	dx
		clr	ax				; dx:ax = (P+1) * 64K
		div	cs:[modeInfo].VMI_scanSize
		dec	ax
		mov	cs:[m32WinLastY], ax
		pop	dx
		mov	cs:[m32WinPage], dx
done:
		.leave
		ret
AccNoteWinRange	endp
endif	; not M32_BPP16


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccKernFind
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find a kerning pair: REPNE SCASW, or a binary search if
		the kernel sorted the pairs

CALLED BY:	KernChar

PASS:		es - seg addr of font
		es:di - kerning pair table
		cx - number of pairs
		ax - pair (ah = left character, al = right character)

RETURN:		Z set:		found, es:di = just after the pair
		Z clear:	not found

DESTROYED:	cx

PSEUDO CODE/STRATEGY:
		The same search as KernPairFind in the kernel: the first
		pair >= ax, so that of two equal pairs the first one wins.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccKernFind	proc	near
		jcxz	notFound
		test	es:[FB_flags], M32_FBF_KERN_SORTED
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

SYNOPSIS:	Copy one clipped line part of a BitBLT with the engine.

CALLED BY:	INTERNAL
		BltSimpleLine (vga8Raster.asm, ifdef ACC_ENGINE), from the
		movable VideoBlt resource, so this routine is far

PASS:		bp		- destination line
		ss:[bmLeft], ss:[bmRight] - destination columns, inclusive
		ss:[d_x1], ss:[d_x1src]	  - destination and source left
		ss:[d_y2], ss:[d_y1]	  - destination and source top

RETURN:		carry clear if the line part is copied, carry set if the
		caller must copy it

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		BltQuick walks the lines in the order that is safe for the
		overlap and clips each line, so a one-line copy here keeps all
		of its clipping.  M32EngCopy sets the X direction.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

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
		call	M32EngCopy
		.leave
		ret
AccBltLine	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccBltRect
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy a whole BitBLT with one engine command, if the mask
		region of the window is one rectangle.

CALLED BY:	INTERNAL
		VidBitBlt (vidcomRaster.asm, ifdef ACC_ENGINE), from the
		movable VideoBlt resource, so this routine is far

PASS:		ds		- Window
		ss:[d_x1src], ss:[d_y1]	- source left, top
		ss:[d_x1], ss:[d_y2]	- destination left, top
		ss:[d_dx], ss:[d_dy]	- width, height

RETURN:		carry clear if the BitBLT is done, carry set if the caller
		must do it with BltQuick (which may still give the lines to
		the engine one by one)

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		With WGF_MASK_SIMPLE the mask region is W_maskRect (as in
		vidcomChars.asm).  The destination is clipped to it, and the
		source moves by the same amount.  Only the destination is
		clipped; the source is read as it is, as BltQuick does.  A
		view scroll copies more lines than the window shows and
		relies on this clipping.  Other mask regions go to BltQuick.

		This also saves the buffer that BltQuickBuffer allocates and
		frees for each BitBLT.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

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
		call	M32EngCopy			; carry from the engine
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
		M32EngLineTest
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find out when the line engine takes the diagonal step.

CALLED BY:	INTERNAL
		M32EngineSetup

PASS:		the engine set up and idle; cs:[m32LastLine]

RETURN:		carry clear and cs:[m32EngLineBias] set if the line engine
		draws one of the two known ways, carry set if it does not

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The data book takes the diagonal step when the error term is
		0 or more [DS].  86Box takes it when the error term is the
		line length (MAJ_AXIS_PCNT) or more (vid_s3.c, vid_8514a.c).
		The two give different pixels for the same registers.

		Only the last line of video RAM is certain to be invisible.
		So the test line runs from (96, L-1) to (98, L), with the
		top of the clip rectangle at L, which leaves only its pixels
		on line L.  Error term 2 * 1 - 2 = 0:
		-   data book: (97, L-1) is skipped, (97, L) and (98, L) set;
		-   86Box:     (97, L-1) (clipped) and (98, L) set.
		(96, L) is never drawn and keeps the colour of the fill.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32EngLineTest	proc	near
		uses	ax, bx, cx, dx, si, di, ds
		.enter
		mov	ax, M32_PROBE_LINE_X
		mov	bx, cs:[m32LastLine]
		mov	cx, 8
		mov	dx, 1
		mov	si, M32_PROBE_COLOR1
		call	M32EngFill
		jc	done

		mov	dx, M32_ADDR_EXT_SCISSOR_T	; M32EngFill left it idle
		mov	ax, cs:[m32LastLine]
		out	dx, ax
		mov	cs:[m32EngLineBias], 0
		mov	cx, M32_PROBE_LINE_X
		mov	dx, cs:[m32LastLine]
		mov	di, dx
		dec	dx
		mov	si, M32_PROBE_LINE_X + 2
ifdef	M32_BPP16
		mov	bx, M32_PROBE_COLOR2
		clr	ax				; draw the first pixel
else
		mov	ax, M32_PROBE_COLOR2 shl 8	; draw the first pixel
endif
		call	M32EngLine
		pushf
		mov	dx, M32_ADDR_EXT_SCISSOR_T	; M32EngLine left it idle
		clr	ax
		out	dx, ax
		popf
		jc	done

		mov	ax, cs:[m32LastLine]
		mov	dx, M32_PROBE_LINE_X shl M32_PIXEL_SHIFT
		CalcScanLineSrc	ax, dx, ds	; ds:ax -> (96, L)
		mov	si, ax
ifdef	M32_BPP16
		cmp	{word} ds:[si], M32_PROBE_COLOR1
		jne	bad
		cmp	{word} ds:[si+4], M32_PROBE_COLOR2
		jne	bad
		mov	ax, ds:[si+2]
		cmp	ax, M32_PROBE_COLOR2
		je	good				; the data book
		cmp	ax, M32_PROBE_COLOR1
		jne	bad
else
		cmp	{byte} ds:[si], M32_PROBE_COLOR1
		jne	bad
		cmp	{byte} ds:[si+2], M32_PROBE_COLOR2
		jne	bad
		mov	al, ds:[si+1]
		cmp	al, M32_PROBE_COLOR2
		je	good				; the data book
		cmp	al, M32_PROBE_COLOR1
		jne	bad
endif
		mov	cs:[m32EngLineBias], 1		; 86Box
good:
		clc
		jmp	done
bad:
		stc
done:
		.leave
		ret
M32EngLineTest	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32EngLine
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Draw a solid line with one engine command, with the pixels
		that VidLineDDA sets.

CALLED BY:	INTERNAL
		AccDrawLine, M32EngLineTest

PASS:		cx, dx		- first end point
		si, di		- last end point
		al		- 1 to leave out the first pixel, 0 to draw it
		ah		- colour
		cs:[m32EngLineBias]

RETURN:		carry set if the engine failed

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The pixels must be those of VidLineDDA:
		-   the major axis is x, unless |dy| > |dx| (DDA_X wins a tie);
		-   error term e = 2 * minor - major, one less when the line
		    runs backwards along the major axis: DDA_X and DDA_Y then
		    take the diagonal step on "> 0" instead of ">= 0";
		-   axial step 2 * minor, diagonal step 2 * (minor - major);
		-   the diagonal step on e >= 0 [DS].
		To leave out the first pixel, this routine takes the first
		step itself and starts the engine at the second pixel.  So it
		needs no LASTPIX, which 86Box does not have.
		With m32EngLineBias the engine takes the diagonal step on e >=
		MAJ_AXIS_PCNT, so the routine adds MAJ_AXIS_PCNT to e.

		Ten register writes: the first five when the engine is idle,
		the last four when four FIFO entries are free (the 86C911 has
		eight).  The routine waits for the engine before it returns.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
	; One step along x (cx) or y (dx), in the direction of the command.
M32LineStep	macro	reg, incBit
		local	forward
		inc	reg
		test	ss:[lineCmd], incBit
		jnz	forward
		sub	reg, 2
forward:
endm

M32EngLine	proc	near
		uses	ax, bx, cx, dx, si, di
lineCmd		local	word
ifdef	M32_BPP16
lineColor	local	word
else
lineColor	local	byte
endif
lineSkip	local	byte
		.enter
ifdef	M32_BPP16
		mov	ss:[lineColor], bx
else
		mov	ss:[lineColor], ah
endif
		mov	ss:[lineSkip], al
		mov	ss:[lineCmd], M32_CMD_LINE_BASE

		mov	ax, si
		sub	ax, cx			; ax = |x2 - x1|
		jns	xForward
		neg	ax
		jmp	haveX
xForward:
		ornf	ss:[lineCmd], M32_CMD_INC_X
haveX:
		mov	bx, di
		sub	bx, dx			; bx = |y2 - y1|
		jns	yForward
		neg	bx
		jmp	haveY
yForward:
		ornf	ss:[lineCmd], M32_CMD_INC_Y
haveY:
		clr	si			; si = 1: the major axis runs back
		cmp	ax, bx
		jae	xMajor
		xchg	ax, bx
		ornf	ss:[lineCmd], M32_CMD_YMAJAXIS
		test	ss:[lineCmd], M32_CMD_INC_Y
		jnz	haveDir
		inc	si
		jmp	haveDir
xMajor:
		test	ss:[lineCmd], M32_CMD_INC_X
		jnz	haveDir
		inc	si
haveDir:
		; ax = major, bx = minor

		shl	bx, 1			; bx = axial step
		mov	di, bx
		sub	di, ax
		sub	di, si			; di = error term
		mov	si, bx
		sub	si, ax
		sub	si, ax			; si = diagonal step

		tst	ss:[lineSkip]
		jz	haveStart
		tst	ax			; a single pixel, left out
		LONG jz	done			; (carry clear from tst)
		dec	ax

		; the first step: the major axis, then the minor axis if the
		; error term is 0 or more

		test	ss:[lineCmd], M32_CMD_YMAJAXIS
		jnz	firstY
		M32LineStep	cx, M32_CMD_INC_X
		tst	di
		js	firstAxial
		M32LineStep	dx, M32_CMD_INC_Y
		jmp	firstDiag
firstY:
		M32LineStep	dx, M32_CMD_INC_Y
		tst	di
		js	firstAxial
		M32LineStep	cx, M32_CMD_INC_X
firstDiag:
		add	di, si
		jmp	haveStart
firstAxial:
		add	di, bx
haveStart:
		tst	cs:[m32EngLineBias]
		jz	haveErr
		add	di, ax
haveErr:
		push	ax			; major = pixels - 1
		push	dx
		push	cx
		tst	cs:[m32LineBatch]
		jz	waitIdle
		mov	dx, M32_ADDR_GE_CMD	; a batch: 7 free FIFO entries
		mov	cx, 0xffff
fifo7:
		in	ax, dx
		test	ax, GE_FIFO_7_FREE
		loopnz	fifo7
		jmp	waited			; (carry clear from test)
waitIdle:
		call	M32EngWait
waited:
		pop	ax
		pop	cx
		jc	popMajor
		mov	dx, M32_ADDR_CUR_X
		out	dx, ax
		mov	dx, M32_ADDR_CUR_Y
		mov	ax, cx
		out	dx, ax
		mov	dx, M32_ADDR_ERR_TERM
		mov	ax, di
		out	dx, ax
		mov	dx, M32_ADDR_AXSTP
		mov	ax, bx
		out	dx, ax
		mov	dx, M32_ADDR_DIASTP
		mov	ax, si
		out	dx, ax
		tst	cs:[m32LineBatch]
		jnz	command

		mov	dx, M32_ADDR_GE_CMD	; wait for 4 free FIFO entries
		mov	cx, 0xffff
fifo:
		in	ax, dx
		test	ax, GE_FIFO_4_FREE
		loopnz	fifo

		pop	ax
		mov	dx, M32_ADDR_MAJ_AXIS_PCNT
		out	dx, ax
		mov	dx, M32_ADDR_FRGD_COLOR
ifdef	M32_BPP16
		mov	ax, ss:[lineColor]
else
		mov	al, ss:[lineColor]
		clr	ah
endif
		out	dx, ax
		mov	dx, M32_ADDR_FRGD_MIX
		mov	ax, M32_FSS_FRGDCOL or M32_MIX_SRC
		out	dx, ax
		mov	dx, M32_ADDR_GE_CMD
		mov	ax, ss:[lineCmd]
		out	dx, ax
		call	M32EngWait		; carry from the engine
		jmp	done
command:
		pop	ax
		mov	dx, M32_ADDR_MAJ_AXIS_PCNT
		out	dx, ax
		mov	dx, M32_ADDR_GE_CMD
		mov	ax, ss:[lineCmd]
		out	dx, ax
		clc
		jmp	done
popMajor:
		pop	ax
		stc
done:
		.leave
		ret
M32EngLine	endp
COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPolyline
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Draw a whole polyline of a 1-pixel pen with the engine, if
		no part of it needs clipping.

CALLED BY:	INTERNAL
		VidPolyline (vidcomLine.asm, ifdef ACC_ENGINE), from the
		movable VideoLine resource, so this routine is far

PASS:		bx:si	- points in separator format
		ds	- GState
		es	- window

RETURN:		carry clear if drawn (RectSetup may have hidden the
		pointer); carry set if the caller must draw it

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		One RectSetup for the bounds of all the points: inside the
		clip rectangle (DrawSimpleRect), a solid colour in copy mode
		(DrawOptRect), the engine draws every segment whole, also
		the first pixel the CPU would leave out, which copy mode
		writes again unchanged.  Between the lines only a check for
		7 free FIFO entries; one wait at the end.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccPolyline	proc	far
		uses	ax, bx, cx, dx, si, di, bp, ds, es
		.enter
		test	cs:[accEngineUsable], mask AEO_LINE
		LONG jz	software
		push	bx			; the points
		push	si
		push	ds
		mov	ds, bx
		mov	ax, 0x7fff		; ax, bx = left, top
		mov	bx, ax
		mov	cx, 0x8000		; cx, dx = right, bottom
		mov	dx, cx
boundsLoop:
		mov	di, ds:[si]
		cmp	di, SEPARATOR
		jne	boundsPoint
		inc	si
		inc	si
		cmp	{word} ds:[si], SEPARATOR
		je	haveBounds
		jmp	boundsLoop
boundsPoint:
		cmp	di, ax
		jge	10$
		mov	ax, di
10$:
		cmp	di, cx
		jle	20$
		mov	cx, di
20$:
		mov	di, ds:[si+2]
		cmp	di, bx
		jge	30$
		mov	bx, di
30$:
		cmp	di, dx
		jle	40$
		mov	dx, di
40$:
		add	si, 4
		jmp	boundsLoop
haveBounds:
		pop	ds
		cmp	ax, cx
		LONG jg	popSoftware		; no point at all
		mov	si, offset GS_lineAttr
		call	RectSetupFar		; si = rectangle routine
		pop	es
		pop	ds
		LONG jc	popDrawn		; all clipped away
		cmp	si, offset DrawSimpleRect
		LONG jne	popSoftware
		cmp	cs:[rectRoutine], DRAW_OPT_RECT
		jne	popSoftware
		test	cs:[driverState], mask VS_DITHER
		jnz	popSoftware
		tst	cs:[curWinPage]
		js	popSoftware
		call	M32EngWait
		jc	popSoftware
		mov	dx, M32_ADDR_FRGD_COLOR
		M32LoadColor
		out	dx, ax
		mov	dx, M32_ADDR_FRGD_MIX
		mov	ax, M32_FSS_FRGDCOL or M32_MIX_SRC
		out	dx, ax
		pop	bp			; ds:bp = the points
		pop	ds
		mov	cs:[m32LineBatch], 1
newPart:
		mov	cx, ds:[bp]		; cx, dx = first point
		mov	dx, ds:[bp+2]
		add	bp, 4
lineLoop:
		mov	si, ds:[bp]
		cmp	si, SEPARATOR
		je	partDone
		mov	di, ds:[bp+2]		; si, di = next point
		add	bp, 4
		clr	al			; draw the first pixel
		call	M32EngLine
		jc	batchFailed
		mov	cx, si
		mov	dx, di
		jmp	lineLoop
partDone:
		add	bp, 2
		cmp	{word} ds:[bp], SEPARATOR
		jne	newPart
		clr	cs:[m32LineBatch]
		call	M32EngWait
		jc	software
		jmp	done			; (carry clear)
batchFailed:
		clr	cs:[m32LineBatch]
		jmp	software
popDrawn:
		pop	ax
		pop	ax
		clc
		jmp	done
popSoftware:
		pop	ax
		pop	ax
software:
		stc
done:
		.leave
		ret
AccPolyline	endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccDrawLine
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Draw a whole solid 1-pixel line with the engine, if it can.

CALLED BY:	INTERNAL
		VidDrawLine and VidPolyline (vidcomLine.asm, ifdef
		ACC_ENGINE), from the movable VideoLine resource, so this
		routine is far

PASS:		ss:[lineX1], ss:[lineY1] - first end point (screen)
		ss:[lineX2], ss:[lineY2] - last end point (screen)
		al		- 1 to leave out the first pixel, 0 to draw it
		si		- rectangle routine that RectSetup returned

RETURN:		carry clear if the line is drawn, carry set if the caller
		must draw it with VidLineDDA

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Only a line that RectSetup found totally inside the clip
		rectangle (DrawSimpleRect), drawn with a solid colour in copy
		mode (DrawOptRect, no dither).  Everything else goes back to
		the DDA, which clips each run.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccDrawLine	proc	far
		uses	ax, bx, cx, dx, si, di
		.enter
		test	cs:[accEngineUsable], mask AEO_LINE
		jz	software
		cmp	si, offset DrawSimpleRect	; clipped: the DDA
		jne	software
		cmp	cs:[rectRoutine], DRAW_OPT_RECT	; mask or mix mode
		jne	software
		test	cs:[driverState], mask VS_DITHER
		jnz	software
		tst	cs:[curWinPage]
		js	software
ifdef	M32_BPP16
		mov	bx, cs:[currentColor]
else
		mov	ah, cs:[currentColor]
endif
		mov	cx, ss:[lineX1]
		mov	dx, ss:[lineY1]
		mov	si, ss:[lineX2]
		mov	di, ss:[lineY2]
		call	M32EngLine		; carry from the engine
		jmp	done
software:
		stc
done:
		.leave
		ret
AccDrawLine	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32EngExpandStart
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Start a colour expansion: the engine draws a rectangle whose
		pixels the CPU selects with one bit each.

CALLED BY:	INTERNAL
		AccDrawChar, AccDrawSpecialRect, AccMonoScan, M32EngExpandTest

PASS:		ax, bx	- left, top
		cx, bp	- width, height (both at least 1)
		dx	- 64K colours: the foreground colour, the background
			  colour in cs:[m32ExpandBg]
			  256 colours: dl foreground, dh background colour
		di	- low byte: foreground mix (bits 4-0 count);
			  high byte: background mix from the background
			  colour, 0 to leave the screen alone

RETURN:		carry set if the engine did not become idle; else the
		caller writes (width * height + 15) / 16 words of data to
		M32_ADDR_PIX_TRANS, and then waits for the engine

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		DP_CONFIG: foreground from FRGD_COLOR, background from
		BKGD_COLOR, the mono source host data, 16-bit data, the low
		byte first, bit 7 first.  This is 3251h, the value of ATI's
		own drivers [AP].  The data bits are one stream: a line
		does not start with a new word.  Writing DEST_Y_END starts
		the command.  Eleven writes after the engine is idle.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32EngExpandStart	proc	near
		uses	ax, dx
		.enter
		push	ax
		call	M32EngWait
		pop	ax
		jc	done
		push	ax				; left
		push	dx				; colours
		mov	dx, M32_ADDR_DP_CONFIG
		mov	ax, M32_DP_EXPAND
		out	dx, ax
		mov	dx, M32_ADDR_ALU_FG_FN
		mov	ax, di
		andnf	ax, M32_MIX_MASK
		out	dx, ax
		mov	dx, M32_ADDR_ALU_BG_FN
		mov	ax, di
		mov	al, ah
		clr	ah
		tst	al
		jnz	haveBkgd
		mov	al, M32_MIX_DST
haveBkgd:
		out	dx, ax
		pop	ax				; colours
		push	ax
ifndef	M32_BPP16
		clr	ah
endif
		mov	dx, M32_ADDR_FRGD_COLOR
		out	dx, ax
		pop	ax
ifdef	M32_BPP16
		mov	ax, cs:[m32ExpandBg]
else
		mov	al, ah
		clr	ah
endif
		mov	dx, M32_ADDR_BKGD_COLOR
		out	dx, ax
		pop	ax				; left
		call	M32EngExpandPlace
		clc
done:
		.leave
		ret
M32EngExpandStart	endp

	; The rectangle of an expansion: ax, bx = left, top, cx, bp = width,
	; height.  Five writes; the last starts the command.  Destroys ax, dx.
M32EngExpandPlace	proc	near
		mov	dx, M32_ADDR_CUR_X
		out	dx, ax
		mov	dx, M32_ADDR_DEST_X_START
		out	dx, ax
		add	ax, cx
		mov	dx, M32_ADDR_DEST_X_END
		out	dx, ax
		mov	dx, M32_ADDR_CUR_Y
		mov	ax, bx
		out	dx, ax
		add	ax, bp
		mov	dx, M32_ADDR_DEST_Y_END
		out	dx, ax
		ret
M32EngExpandPlace	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32EngHostData
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Send the data words of an expansion.

CALLED BY:	INTERNAL
		AccDrawChar, M32EngExpandTest

PASS:		ds:si	- the data
		cx	- number of words, at least 1

RETURN:		ds:si	- after the data

DESTROYED:	cx

PSEUDO CODE/STRATEGY:
		REP OUTSW in groups of 16 words, each when the FIFO is
		empty (EXT_FIFO_STATUS bit 0 clear: 16 entries free [XF]).

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32EngHostData	proc	near
		uses	ax, dx
		.enter
next:
		call	M32EngWaitFifo16
		mov	ax, cx
		cmp	cx, M32_FIFO_ENTRIES
		jbe	haveCount
		mov	cx, M32_FIFO_ENTRIES
haveCount:
		sub	ax, cx				; ax = the rest
		mov	dx, M32_ADDR_PIX_TRANS
		rep	outsw
		mov	cx, ax
		jcxz	done
		jmp	next
done:
		.leave
		ret
M32EngHostData	endp

	; Wait until the FIFO is empty, with a limit.  Destroys nothing.
M32EngWaitFifo16	proc	near
		uses	ax, cx, dx
		.enter
		mov	dx, M32_ADDR_EXT_FIFO_STATUS
		clr	cx
waitFifo:
		in	ax, dx
		test	ax, M32_FIFO_16_FREE
		loopnz	waitFifo
		.leave
		ret
M32EngWaitFifo16	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32EngExpandTest
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Check the colour expansion, or refuse it.

CALLED BY:	INTERNAL
		M32EngineSetup

PASS:		the engine set up and idle

RETURN:		carry clear if an expansion draws the right pixels

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Fill 16 pixels of the last line with colour 2, expand the
		word 01C0h in colour 1 (C0h is the first byte).  First
		byte = left edge and bit 7 first give colour 1 at pixels
		0, 1 and 15.  Anything else: no expansion, the CPU draws.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32EngExpandTest	proc	near
		uses	ax, bx, cx, dx, si, di, bp, ds
		.enter
		mov	ax, M32_PROBE_EXPAND_X
		mov	bx, cs:[m32LastLine]
		mov	cx, 16
		mov	dx, 1
		mov	si, M32_PROBE_COLOR2
		call	M32EngFill
		jc	done
		mov	ax, M32_PROBE_EXPAND_X
		mov	bp, 1
ifdef	M32_BPP16
		mov	dx, M32_PROBE_COLOR1
else
		mov	dl, M32_PROBE_COLOR1
endif
		mov	di, M32_MIX_SRC
		call	M32EngExpandStart
		jc	done
		mov	dx, M32_ADDR_PIX_TRANS
		mov	ax, 0x01C0		; al first: pixels 0, 1 and 15
		out	dx, ax
		call	M32EngWait
		jc	done
		mov	ax, cs:[m32LastLine]
		mov	dx, M32_PROBE_EXPAND_X shl M32_PIXEL_SHIFT
		CalcScanLineSrc	ax, dx, ds	; ds:ax -> the 16 pixels
		mov	si, ax
		mov	ax, 0x8003		; pixels 0, 1, 15: bit n
		mov	cx, 16
ifdef	M32_BPP16
check:
		mov	bx, M32_PROBE_COLOR2
		shr	ax, 1
		jnc	compare
		mov	bx, M32_PROBE_COLOR1
compare:
		cmp	ds:[si], bx
		jne	bad
		inc	si
		inc	si
		loop	check
else
check:
		mov	bl, M32_PROBE_COLOR2
		shr	ax, 1
		jnc	compare
		mov	bl, M32_PROBE_COLOR1
compare:
		cmp	ds:[si], bl
		jne	bad
		inc	si
		loop	check
endif
		clc
		jmp	done
bad:
		stc
done:
		.leave
		ret
M32EngExpandTest	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccDrawChar
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Draw an unclipped character with the engine.

CALLED BY:	INTERNAL
		FastCharCommon (vga8GenChar.asm, ifdef ACC_ENGINE)

PASS:		ax	- left
		bx	- top
		dx	- number of lines
		ds:si	- CharData of the character
		cs:[currentColor] - the text colour (GR_COPY)

RETURN:		carry clear if the character is drawn, carry set if the
		caller must draw it

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The glyph lines are (width + 7) / 8 bytes, the first byte
		is the left edge, bit 7 first.  The engine draws the glyph
		with its width rounded up to whole bytes; then its bit
		stream is the glyph data as it is, and REP OUTSW sends it.
		The background mix leaves the screen alone, so the extra
		pixels change nothing where their bits are 0; the CPU
		drawers draw all 8 bits of a byte too (DrawOneDataByte).

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccDrawChar	proc	near
		uses	ax, bx, cx, dx, si, di, bp
		.enter
		mov	cl, ds:[si].CD_pictureWidth
		clr	ch
		cmp	cx, M32_EXPAND_MAX_WIDTH
		ja	software
		add	cx, 7
		andnf	cx, not 7		; cx = whole bytes, in pixels
		mov	bp, dx			; bp = lines
ifdef	M32_BPP16
		mov	dx, cs:[currentColor]
else
		mov	dl, cs:[currentColor]
endif
		;
		; The characters of a string share colour and mixes: after
		; the first one, only the rectangle changes.
		;
		tst	cs:[m32CharState]
		jz	fullSetup
ifdef	M32_BPP16
		cmp	dx, cs:[m32CharColor]
else
		cmp	dl, cs:[m32CharColor]
endif
		jne	fullSetup
		call	M32EngWaitFifo16
		call	M32EngExpandPlace
		jmp	sendData
fullSetup:
		mov	di, M32_MIX_SRC		; the background: no change
		call	M32EngExpandStart
		jc	done
ifdef	M32_BPP16
		mov	cs:[m32CharColor], dx
else
		mov	cs:[m32CharColor], dl
endif
		mov	cs:[m32CharState], 1
sendData:
		mov	ax, cx
		shr	ax, 1
		shr	ax, 1
		shr	ax, 1			; ax = bytes in a line
		mul	bp			; ax = bytes
		inc	ax
		shr	ax, 1
		mov	cx, ax			; cx = data words
		add	si, offset CD_data
		call	M32EngHostData
		clc				; the next one waits
		jmp	done
software:
		stc
done:
		.leave
		ret
AccDrawChar	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccCharsDone
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Wait for the engine at the end of a string

CALLED BY:	PutStringLow

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing (flags)

PSEUDO CODE/STRATEGY:
		AccDrawChar does not wait after each character.  So that
		CPU drawing after the string comes after the engine's, wait
		here once.  The colour and mixes stay for the next string.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccCharsDone	proc	near
		tst	cs:[m32CharState]
		jz	done
		call	M32EngWaitIdle
done:
		ret
AccCharsDone	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccDrawSpecialRect
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Fill DrawSpecialRect's rectangle, a draw mask or a mix
		mode, with a colour expansion of the engine.

CALLED BY:	INTERNAL
		DrawSpecialRect (vga8Output.asm, ifdef ACC_ENGINE)

PASS:		as DrawSpecialRect: dx = pixels in a line - 1, cx = line of
		the 8x8 mask, es:di = first pixel, bp = number of lines;
		cs:[currentColor], cs:[modeRoutine], cs:[maskBuffer]

RETURN:		carry clear if the rectangle is drawn, carry set if the
		caller must draw it

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The mask is aligned to the screen: bit 7 of a mask byte is
		a pixel whose x is a multiple of 8.  The engine draws from
		the multiple of 16 at or left of the rectangle, a multiple
		of 16 pixels wide, and the clip rectangle cuts it to the
		rectangle.  Then each line is whole words, and each word
		is the mask byte of the line twice, as the bit stream of
		DP_CONFIG needs.  The engine mixes as the CPU would, except
		GR_INVERT in 256 colours, which maps through NOTtable.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccDrawSpecialRect	proc	near
		uses	ax, bx, cx, dx, si, di, bp
		.enter
		test	cs:[driverState], mask VS_DITHER
		LONG jnz software
		mov	si, cx			; si = mask line
		inc	dx			; dx = width
		mov	cx, dx
		mov	ax, dx
		mul	bp			; dx:ax = pixels
		tst	dx
		jnz	large
		cmp	ax, M32_ENGINE_MIN_PIXELS
		LONG jb	software
large:
		mov	dx, cs:[curWinPage]
		tst	dx
		LONG js	software
		call	M32GetMix		; ax = mix
		LONG jc	software		; GR_INVERT in 256 colours
		push	ax
		mov	ax, di
		div	cs:[m32Pitch]		; ax = y, dx = x
		M32ByteToPix	dx
		mov	bx, ax			; bx = y
		mov	ax, dx			; ax = x
		pop	di			; di = mix
		;
		; Clip to the rectangle; the FIFO keeps this after the
		; commands that are still waiting in it.
		;
		mov	dx, M32_ADDR_EXT_SCISSOR_L
		out	dx, ax
		add	cx, ax			; cx = right + 1
		push	ax
		mov	ax, cx
		dec	ax
		mov	dx, M32_ADDR_EXT_SCISSOR_R
		out	dx, ax
		pop	ax			; ax = left
		andnf	ax, not 15		; ax = left, a multiple of 16
		sub	cx, ax
		add	cx, 15
		andnf	cx, not 15		; cx = width, a multiple of 16
ifdef	M32_BPP16
		mov	dx, cs:[currentColor]
else
		mov	dl, cs:[currentColor]
endif
		call	M32EngExpandStart	; cx = width, bp = lines
		jc	restore
		shr	cx, 1
		shr	cx, 1
		shr	cx, 1
		shr	cx, 1
		mov	bx, cx			; bx = data words in a line
		clr	cx			; cx = words since the last wait
		mov	dx, M32_ADDR_PIX_TRANS
lineLoop:
		mov	al, cs:[maskBuffer][si]
		mov	ah, al
		mov	di, bx
wordLoop:
		test	cl, M32_FIFO_ENTRIES - 1
		jnz	send
		call	M32EngWaitFifo16
send:
		out	dx, ax
		inc	cx
		dec	di
		jnz	wordLoop
		inc	si
		andnf	si, 7
		dec	bp
		jnz	lineLoop
restore:
		pushf
		call	M32EngWait
		mov	dx, M32_ADDR_EXT_SCISSOR_L
		clr	ax
		out	dx, ax
		mov	dx, M32_ADDR_EXT_SCISSOR_R
		mov	ax, cs:[m32Pitch]
		M32ByteToPix	ax
		dec	ax
		out	dx, ax
		popf
		jmp	done
software:
		stc
done:
		.leave
		ret
AccDrawSpecialRect	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32GetMix
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Get the engine foreground mix for the current mix mode.

CALLED BY:	INTERNAL
		AccDrawSpecialRect, AccMonoScan

PASS:		cs:[modeRoutine]

RETURN:		carry clear: ax = M32_FSS_FRGDCOL or the engine mix
		carry set: the CPU must draw (GR_INVERT maps through
		NOTtable, which the engine cannot do)

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The rectangle routines take the mix from modeRoutine, which
		the XOR region code sets without currentDrawMode.  The
		bitmap code uses other mix routines, so AccMonoScan passes
		currentDrawMode to M32MixOfMode.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32GetMix	proc	near
		uses	bx
		.enter
		mov	ax, cs:[modeRoutine]	; its index in drawModeTable
		clr	bx
findMode:
		cmp	ax, cs:[drawModeTable][bx]
		je	haveMode
		inc	bx
		inc	bx
		cmp	bx, 16			; 8 modes
		jb	findMode
		stc
		jmp	done
haveMode:
		shr	bx, 1
		call	M32MixOfMode
done:
		.leave
		ret
M32GetMix	endp

M32MixOfMode	proc	near			; bx = MixMode
		mov	al, cs:[m32MixTable][bx]
		cmp	al, M32_MIX_SOFTWARE
		je	software
		clr	ah
		ornf	ax, M32_FSS_FRGDCOL
		clc
		ret
software:
		stc
		ret
M32MixOfMode	endp

	; the engine mix for each MixMode, as drawModeTable lists them;
	; 0: the CPU draws (GR_INVERT maps each colour through NOTtable,
	; which no engine mix can do; engine mix 0, NOT screen, is not it)
ifdef	M32_BPP16
	; GR_INVERT is NOT of the pixel in 64K colours (ModeINVERT in
	; vga16Output.asm): the engine mix 0, not the current [DS]
m32MixTable	byte	0x01, 0x07, 0x03, 0x0C, 0x00, 0x05, 0x02, 0x0B
else
	; GR_INVERT goes through NOTtable in 256 colours: the CPU does it
m32MixTable	byte	0x01, 0x07, 0x03, 0x0C, M32_MIX_SOFTWARE, 0x05, 0x02, 0x0B
endif


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccMonoScan
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Draw one scan line of a monochrome bitmap with a colour
		expansion of the engine.

CALLED BY:	INTERNAL
		fillPutCommon (vga8Raster.asm, ifdef ACC_ENGINE), from the
		movable VideoBitmap resource, so this routine is far

PASS:		ds:si	- the data byte of the first pixel
		dh	- the bit of the first pixel in it
		cx	- number of pixels
		es:di	- the first pixel; the line does not leave the window
		cs:[bmFilled]	- 0: 1 bits black, 0 bits white
				  1: 1 bits in the current colour and
				     mix (currentDrawMode)
		cs:[lineMask]	- the draw mask of this line

RETURN:		carry clear if drawn: di = after the last pixel
		carry set if the caller must draw the line

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Each data word holds two bytes, each the next 8 pixels from
		the first: the data turned left by the bit of the first
		pixel.  A draw mask stays with the CPU.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccMonoScan	proc	far
		uses	ax, bx, cx, dx, si, bp
		.enter
		cmp	cx, M32_MONO_MIN_PIXELS
		LONG jb	software
		cmp	cs:[lineMask], 0xff
		LONG jne	software
		clr	bl			; bl = the bit number
findBit:
		shl	dh, 1
		jc	haveBit
		inc	bl
		jmp	findBit
haveBit:
		mov	ax, M32_FSS_FRGDCOL or M32_MIX_SRC or \
				(M32_MIX_SRC shl 8)
ifdef	M32_BPP16
		clr	dx				; black on white
		mov	cs:[m32ExpandBg], 0xffff
else
		mov	dx, C_BLACK or (C_WHITE shl 8)
endif
		tst	cs:[bmFilled]
		jz	haveMix
		push	bx
		mov	bl, cs:[currentDrawMode]
		clr	bh
		call	M32MixOfMode		; ax = mix
		pop	bx
		jc	software
ifdef	M32_BPP16
		mov	dx, cs:[currentColor]
else
		mov	dl, cs:[currentColor]
endif
haveMix:
		push	di			; the first pixel
		push	cx			; the pixels
		push	bx			; the bit number
		push	dx			; the colours
		xchg	ax, bp			; bp = mixes
		mov	dx, cs:[curWinPage]
		tst	dx
		js	noPosition
		mov	ax, di
		div	cs:[m32Pitch]		; ax = y, dx = x
		M32ByteToPix	dx
		mov	bx, ax			; bx = y
		mov	ax, dx			; ax = x
		pop	dx			; dl, dh = colours
		mov	di, bp			; di = mixes
		mov	bp, 1			; one line
		call	M32EngExpandStart
		pop	bx			; bl = the bit number
		pop	bp			; bp = the pixels
		pop	di			; di = the first pixel
		jc	done
		add	di, bp			; di = after the last pixel
ifdef	M32_BPP16
		add	di, bp			; 2 bytes a pixel
endif
		mov	cl, bl
		add	bp, 15
		shr	bp, 1
		shr	bp, 1
		shr	bp, 1
		shr	bp, 1			; bp = data words
		call	M32EngWaitFifo16
		mov	dx, M32_ADDR_PIX_TRANS
wordLoop:
		test	bp, M32_FIFO_ENTRIES - 1
		jnz	send
		call	M32EngWaitFifo16
send:
		mov	ah, ds:[si]
		mov	al, ds:[si+1]
		shl	ax, cl
		mov	ch, ah			; ch = the first 8 pixels
		mov	ah, ds:[si+1]
		mov	al, ds:[si+2]
		shl	ax, cl
		mov	al, ch			; ah = the next 8 pixels
		out	dx, ax
		inc	si
		inc	si
		dec	bp
		jnz	wordLoop
		call	M32EngWait
		clc				; drawn, even if it was slow
		jmp	done
noPosition:
		pop	dx
		pop	bx
		pop	cx
		pop	di
software:
		stc
done:
		.leave
		ret
AccMonoScan	endp

idata	ends
