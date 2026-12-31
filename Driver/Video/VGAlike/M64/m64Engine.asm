COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		ATI Mach64 Video Driver
FILE:		m64Engine.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	M64EngineSetup		reset the engine for the mode, and check it
	M64EngWaitQueue		wait for free FIFO entries
	M64EngWaitIdle		wait until the engine is idle
	M64EngFill		solid rectangle
	M64EngCopy		screen-to-screen copy
	M64EngLine		one Bresenham line
	M64EngExpandStart	start a colour expansion of CPU data
	M64EngHostData		send glyph bytes to the expansion
	AccDrawOptRect		hook: solid rectangles (DrawOptRect)
	AccCalcScanFast		hook: the line address in a known bank
	AccNoteWinRange		hook: note the lines of the current bank
	AccKernFind		hook: binary search of sorted kerning pairs
	AccBltLine, AccBltRect	hooks: BitBLTs
	AccPolyline, AccDrawLine hooks: lines
	AccDrawChar, AccCharsDone hooks: text
	AccDrawSpecialRect	hook: draw masks and mix modes
	AccMonoScan		hook: a line of a monochrome bitmap

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial revision

DESCRIPTION:
	The hooks are the ones of the S3 driver (s3Engine.asm), with the
	Mach64 draw engine below them.  All engine registers are 32 bits
	wide and are written with one 32-bit move through the register
	window at M64_REG_SEGMENT:M64_REG_BASE (m64HW.asm).

	Every operation sets the registers it depends on (colour, mix,
	source, direction), so the routines do not depend on each other,
	except for the characters of one string: m64CharState says that
	the engine still holds the colour and mixes of AccDrawChar.

	Values from XFree86 3.3.6 (mach64init.c, mach64line.c) and the
	Mach64 programmer's guide; ATIPROBE checked them on the 86Box
	Mach64 GX, CT, VT and VT2.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

.386

; the FIFO_STAT threshold for n free entries [XF WaitQueue]
M64Queue	macro	n
		mov	cx, 0x8000 shr n
endm

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64EngineSetup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Reset the engine for the current mode and check that it draws.

CALLED BY:	INTERNAL
		M64Setup

PASS:		the register window open (M64OpenRegs)

RETURN:		cs:[accEngineUsable] set if the engine passed

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The hooks need 64 KiB banks (they turn a bank and an offset
		into x and y) and 8-bit pixels.  The engine works in pixels
		from video RAM address 0 with the pitch in units of 8 pixels.
		mach64ResetEngine and mach64InitEnvironment, then the probe of
		the S3 driver on the last line of video RAM: fill, copy, fill,
		read back.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64EngineSetup	proc	near
		uses	ax, bx, cx, dx, si, di, es
		.enter
		push	eax
		clr	cs:[accEngineUsable]
ifndef	M64_BPP16
		mov	cs:[m64WinPage], 0x7fff		; no bank range known
endif
		clr	cs:[m64CharState]
		clr	cs:[m64LineBatch]
		cmp	cs:[modeInfo].VMI_winGran, 64
		LONG jne done
		cmp	cs:[modeInfo].VMI_winSize, 64
		LONG jne done
		cmp	cs:[modeInfo].VMI_bitsPerPixel, M64_BITS_PER_PIXEL
		LONG jne done
		mov	ax, cs:[modeInfo].VMI_scanSize
		test	ax, (8 shl M64_PIXEL_SHIFT) - 1	; 8 pixels a pitch unit
		LONG jnz done
		mov	cs:[m64Pitch], ax
		;
		; the last line of video RAM, below 32768 lines
		;
		mov	dx, {word} cs:[vesaInfo+VESA_TOTAL_MEM]	; 64 KiB blocks
		clr	ax				; dx:ax = bytes
		cmp	dx, cs:[m64Pitch]		; quotient would overflow
		LONG jae done
		div	cs:[m64Pitch]			; ax = lines of video RAM
		cmp	ax, 0x7fff
		jbe	haveLines
		mov	ax, 0x7fff
haveLines:
		dec	ax
		mov	cs:[m64LastLine], ax
		cmp	ax, cs:[DriverTable].VDI_pageH	; no invisible line ?
		LONG jb	done
		;
		; reset: acknowledge bus errors, engine off and on again
		;
		mov	ax, M64_REG_SEGMENT
		mov	es, ax
		M64In	M64R_BUS_CNTL
		or	eax, BUS_ERR_ACK_HIGH shl 16
		M64Out	M64R_BUS_CNTL
		M64In	M64R_GEN_TEST_CNTL
		and	eax, not GUI_ENGINE_ENABLE
		M64Out	M64R_GEN_TEST_CNTL
		or	eax, GUI_ENGINE_ENABLE
		M64Out	M64R_GEN_TEST_CNTL
		call	M64EngWaitIdle
		LONG jc	done
		;
		; the drawing environment
		;
		mov	eax, M64_DP_PIX_WIDTH		; host data: 1 bit a pixel
		M64Out	M64R_DP_PIX_WIDTH
		mov	eax, M64_DP_CHAIN
		M64Out	M64R_DP_CHAIN_MASK
		mov	eax, 0xFFFFFFFF
		M64Out	M64R_CONTEXT_MASK
		M64Out	M64R_DP_WRITE_MASK
		M64Out	M64R_CLR_CMP_MASK
		xor	eax, eax
		mov	ax, cs:[m64Pitch]
		shl	eax, 22 - 3 - M64_PIXEL_SHIFT	; pixels / 8 in bits 31-22
		M64Out	M64R_DST_OFF_PITCH
		M64Out	M64R_SRC_OFF_PITCH
		xor	eax, eax
		M64Out	M64R_DST_Y_X
		M64Out	M64R_DST_HEIGHT
		M64Out	M64R_DST_BRES_ERR
		M64Out	M64R_DST_BRES_INC
		M64Out	M64R_DST_BRES_DEC
		call	M64EngWaitIdle
		LONG jc	done
		xor	eax, eax
		M64Out	M64R_SRC_Y_X
		M64Out	M64R_SRC_HEIGHT1_WIDTH1
		M64Out	M64R_SRC_Y_X_START
		M64Out	M64R_SRC_HEIGHT2_WIDTH2
		M64Out	M64R_SRC_CNTL
		M64Out	M64R_PAT_CNTL
		M64Out	M64R_CLR_CMP_CLR
		M64Out	M64R_CLR_CMP_CNTL
		M64Out	M64R_DP_BKGD_CLR
		M64Out	M64R_DP_FRGD_CLR
		mov	eax, HOST_BYTE_ALIGN		; each glyph line: a new byte
		M64Out	M64R_HOST_CNTL
		mov	eax, DST_X_LEFT_TO_RIGHT or DST_Y_TOP_TO_BOTTOM
		M64Out	M64R_DST_CNTL
		call	M64EngWaitIdle
		LONG jc	done
		xor	eax, eax
		mov	ax, cs:[m64Pitch]
		M64ByteToPix	ax
		dec	ax
		shl	eax, 16				; right, left = 0
		M64Out	M64R_SC_LEFT_RIGHT
		xor	eax, eax
		mov	ax, cs:[m64LastLine]
		shl	eax, 16				; bottom, top = 0
		M64Out	M64R_SC_TOP_BOTTOM
		mov	eax, (M64_MIX_SRC shl 16) or M64_MIX_DST
		M64Out	M64R_DP_MIX
		mov	eax, FRGD_SRC_FRGD_CLR
		M64Out	M64R_DP_SRC
		;
		; the probe: fill 32 pixels at the start of the last line,
		; copy 16 of them to the right, fill 32 more, read all back
		;
		mov	ax, 0
		mov	bx, cs:[m64LastLine]
		mov	cx, 32
		mov	dx, 1
		mov	si, M64_PROBE_COLOR1
		call	M64EngFill
		LONG jc	done
		mov	ax, 4
		mov	cx, 64
		mov	dx, cs:[m64LastLine]
		mov	si, 16
		mov	di, 1
		call	M64EngCopy
		LONG jc	done
		mov	ax, 32
		mov	bx, cs:[m64LastLine]
		mov	cx, 32
		mov	dx, 1
		mov	si, M64_PROBE_COLOR2
		call	M64EngFill
		jc	done
		; read back: 0-31 colour 1, 32-63 colour 2, 64-79 colour 1
		mov	ax, cs:[m64LastLine]
		clr	dx
		push	ds
		CalcScanLineSrc	ax, dx, ds		; ds:ax -> the line
		mov	si, ax
		mov	cx, 32
		mov	ax, M64_PROBE_COLOR1
		call	M64EngCompare
		jne	readBad
		mov	cx, 32
		mov	ax, M64_PROBE_COLOR2
		call	M64EngCompare
		jne	readBad
		mov	cx, 16
		mov	ax, M64_PROBE_COLOR1
		call	M64EngCompare
readBad:
		pop	ds
		jne	done
		mov	al, cs:[m64AccelOps]
		mov	cs:[accEngineUsable], al
		test	al, mask AEO_EXPAND
		jz	done
		call	M64EngExpandTest
		jnc	done
		andnf	cs:[accEngineUsable], not mask AEO_EXPAND
done:
		pop	eax
		.leave
		ret
M64EngineSetup	endp

; compare cx pixels at ds:si with ax (al): ZF set if all equal
M64EngCompare	proc	near
nextPixel:
ifdef	M64_BPP16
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
M64EngCompare	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64EngWaitQueue
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Wait for free FIFO entries.

CALLED BY:	INTERNAL

PASS:		es	- M64_REG_SEGMENT
		cx	- 8000h shr (entries needed), see M64Queue

RETURN:		carry set if the FIFO did not empty: the engine is given up

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		FIFO_STAT bits 15-0 mark the used entries from the top, so
		the value is at most 8000h shr n when n entries are free [XF].

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64EngWaitQueue	proc	near
		push	eax
		push	bx
		push	dx
		mov	dx, M64_WAIT_LOOPS_HIGH
outer:
		clr	bx
inner:
		M64In	M64R_FIFO_STAT
		cmp	ax, cx
		jbe	free
		dec	bx
		jnz	inner
		dec	dx
		jnz	outer
		clr	cs:[accEngineUsable]		; give up on the engine
		stc
		jmp	done
free:
		clc
done:
		pop	dx
		pop	bx
		pop	eax
		ret
M64EngWaitQueue	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64EngWaitIdle
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Wait until the engine has drawn everything.

CALLED BY:	INTERNAL

PASS:		nothing

RETURN:		carry set if the engine did not become idle: given up

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64EngWaitIdle	proc	near
		push	eax
		push	cx
		push	dx
		push	es
		mov	ax, M64_REG_SEGMENT
		mov	es, ax
		M64Queue 16
		call	M64EngWaitQueue
		jc	done
		mov	dx, M64_WAIT_LOOPS_HIGH
outer:
		clr	cx
inner:
		M64In	M64R_GUI_STAT
		test	al, 1				; GUI_ACTIVE
		jz	done				; (carry clear)
		loop	inner
		dec	dx
		jnz	outer
		clr	cs:[accEngineUsable]
		stc
done:
		pop	es
		pop	dx
		pop	cx
		pop	eax
		ret
M64EngWaitIdle	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64EngFill
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Fill a rectangle with a colour, and wait until it is done.

CALLED BY:	INTERNAL

PASS:		ax, bx	- left, top
		cx, dx	- width, height
		si	- colour

RETURN:		carry set if the engine failed

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64EngFill	proc	near
		push	eax
		push	cx
		push	es
		push	ax
		mov	ax, M64_REG_SEGMENT
		mov	es, ax
		clr	cs:[m64CharState]
		push	cx
		M64Queue 6
		call	M64EngWaitQueue
		pop	cx
		pop	ax
		jc	done
		shl	eax, 16
		mov	ax, bx				; eax = x, y
		push	eax
		xor	eax, eax
		mov	ax, si
		M64Out	M64R_DP_FRGD_CLR
		mov	eax, (M64_MIX_SRC shl 16) or M64_MIX_DST
		M64Out	M64R_DP_MIX
		mov	eax, FRGD_SRC_FRGD_CLR
		M64Out	M64R_DP_SRC
		mov	eax, DST_X_LEFT_TO_RIGHT or DST_Y_TOP_TO_BOTTOM
		M64Out	M64R_DST_CNTL
		pop	eax
		M64Out	M64R_DST_Y_X
		mov	ax, cx
		shl	eax, 16
		mov	ax, dx				; eax = width, height
		M64Out	M64R_DST_HEIGHT_WIDTH
		call	M64EngWaitIdle
done:
		pop	es
		pop	cx
		pop	eax
		ret
M64EngFill	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64EngCopy
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy a rectangle on the screen, and wait until it is done.

CALLED BY:	INTERNAL

PASS:		ax, bx	- source left, top
		cx, dx	- destination left, top
		si, di	- width, height

RETURN:		carry set if the engine failed

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Overlapping rectangles: the engine walks from the far edge
		when the destination is right of or below the source; then
		the coordinates are those of the right or bottom edge [XF].

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64EngCopy	proc	near
		uses	ax, bx, cx, dx, bp, es
		.enter
		push	eax
		clr	bp				; bp = DST_CNTL
		cmp	cx, ax				; destination right of source ?
		jg	rightToLeft
		ornf	bp, DST_X_LEFT_TO_RIGHT
		jmp	checkY
rightToLeft:
		add	ax, si
		dec	ax
		add	cx, si
		dec	cx
checkY:
		cmp	dx, bx				; destination below source ?
		jg	bottomUp
		ornf	bp, DST_Y_TOP_TO_BOTTOM
		jmp	program
bottomUp:
		add	bx, di
		dec	bx
		add	dx, di
		dec	dx
program:
		push	cx
		push	ax
		mov	ax, M64_REG_SEGMENT
		mov	es, ax
		clr	cs:[m64CharState]
		M64Queue 7
		call	M64EngWaitQueue
		pop	ax
		pop	cx
		jc	done
		shl	eax, 16
		mov	ax, bx
		M64Out	M64R_SRC_Y_X
		mov	eax, (M64_MIX_SRC shl 16) or M64_MIX_DST
		M64Out	M64R_DP_MIX
		mov	eax, FRGD_SRC_BLIT
		M64Out	M64R_DP_SRC
		xor	eax, eax
		mov	ax, si
		M64Out	M64R_SRC_WIDTH1
		xor	eax, eax
		mov	ax, bp
		M64Out	M64R_DST_CNTL
		mov	ax, cx
		shl	eax, 16
		mov	ax, dx
		M64Out	M64R_DST_Y_X
		mov	ax, si
		shl	eax, 16
		mov	ax, di
		M64Out	M64R_DST_HEIGHT_WIDTH
		call	M64EngWaitIdle
done:
		pop	eax
		.leave
		ret
M64EngCopy	endp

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
		cmp	bp, M64_ENGINE_MIN_LINES
		jae	useEngine
		mov	ax, cx
		mul	bp				; dx:ax = pixels
		tst	dx
		jnz	useEngine
		cmp	ax, M64_ENGINE_MIN_PIXELS
		jb	software
useEngine:
		mov	dx, cs:[curWinPage]
		tst	dx
		js	software
		mov	ax, di
		div	cs:[m64Pitch]			; ax = y, dx = x
		M64ByteToPix	dx
		mov	bx, ax				; bx = y
		M64LoadColor
		mov	si, ax				; si = colour
		mov	ax, dx				; ax = x
		mov	dx, bp				; dx = height
		call	M64EngFill			; carry from the engine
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
ifndef	M64_BPP16	; the bank fast path: VGA8 only (vidcomOutput.asm)
AccCalcScanFast	proc	near
		push	dx
		mov	dx, cs:[m64WinPage]
		cmp	dx, cs:[curWinPage]
		jne	slow
		cmp	dx, cs:[curWinPageSrc]
		jne	slow
		cmp	bx, cs:[m64WinFirstY]
		jb	slow
		cmp	bx, cs:[m64WinLastY]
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
		sub	ax, cs:[m64WinFirstY]
		mul	cs:[modeInfo].VMI_scanSize
		add	ax, cs:[m64WinFirstOff]		; ax = line offset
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
		cmp	dx, cs:[m64WinPage]
		je	done				; known already
		push	dx
		mov	ax, cs:[modeInfo].VMI_scanSize
		dec	ax				; dx:ax = P*64K + pitch-1
		div	cs:[modeInfo].VMI_scanSize
		mov	cs:[m64WinFirstY], ax
		mul	cs:[modeInfo].VMI_scanSize
		mov	cs:[m64WinFirstOff], ax		; low word: offset in bank
		pop	dx
		push	dx
		inc	dx
		clr	ax				; dx:ax = (P+1) * 64K
		div	cs:[modeInfo].VMI_scanSize
		dec	ax
		mov	cs:[m64WinLastY], ax
		pop	dx
		mov	cs:[m64WinPage], dx
done:
		.leave
		ret
AccNoteWinRange	endp
endif	; not M64_BPP16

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
		call	M64EngCopy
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
		call	M64EngCopy			; carry from the engine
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
		M64EngLine
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Draw one solid line with the engine, the pixels of the GEOS
		line DDA (VidLineDDA).

CALLED BY:	INTERNAL
		AccDrawLine, AccPolyline

PASS:		cx, dx	- first point
		si, di	- last point
		al	- nonzero: leave the first pixel out
		bx	- colour (bl in 256 colours)
		cs:[m64LineBatch] - nonzero: AccPolyline has set colour,
			  mix and source, and waits at the end itself

RETURN:		carry set if the engine failed

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The error term is 2 * minor - major, less 1 when the line runs
		back along the major axis; the diagonal step is taken on an
		error term of 0 or more.  That gives the pixels of the GEOS
		DDA: ATIPROBE drew 162 lines with it and found none wrong.
		The Bresenham registers take signed 32-bit values; the length
		is the number of pixels with DST_LAST_PEL [AP].

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
	; One step along x (cx) or y (dx), in the direction of DST_CNTL.
M64LineStep	macro	reg, dirBit
		local	forward
		inc	reg
		test	ss:[lineCntl], dirBit
		jnz	forward
		sub	reg, 2
forward:
endm

M64EngLine	proc	near
		uses	ax, bx, cx, dx, si, di, es
lineCntl	local	word
lineColor	local	word
lineSkip	local	byte
		.enter
		push	eax
		mov	ss:[lineColor], bx
		mov	ss:[lineSkip], al
		clr	ss:[lineCntl]
		mov	ax, si
		sub	ax, cx			; ax = |x2 - x1|
		jns	xForward
		neg	ax
		jmp	haveX
xForward:
		ornf	ss:[lineCntl], DST_X_LEFT_TO_RIGHT
haveX:
		mov	bx, di
		sub	bx, dx			; bx = |y2 - y1|
		jns	yForward
		neg	bx
		jmp	haveY
yForward:
		ornf	ss:[lineCntl], DST_Y_TOP_TO_BOTTOM
haveY:
		clr	si			; si = 1: the major axis runs back
		cmp	ax, bx
		jae	xMajor
		xchg	ax, bx
		ornf	ss:[lineCntl], DST_Y_MAJOR
		test	ss:[lineCntl], DST_Y_TOP_TO_BOTTOM
		jnz	haveDir
		inc	si
		jmp	haveDir
xMajor:
		test	ss:[lineCntl], DST_X_LEFT_TO_RIGHT
		jnz	haveDir
		inc	si
haveDir:
		; ax = major, bx = minor
		shl	bx, 1			; bx = increment, 2 * minor
		mov	di, bx
		sub	di, ax
		sub	di, si			; di = error term
		mov	si, bx
		sub	si, ax
		sub	si, ax			; si = decrement
		tst	ss:[lineSkip]
		jz	haveStart
		tst	ax			; a single pixel, left out
		LONG jz	done			; (carry clear from tst)
		dec	ax
		; the first step: the major axis, then the minor axis if the
		; error term is 0 or more
		test	ss:[lineCntl], DST_Y_MAJOR
		jnz	firstY
		M64LineStep	cx, DST_X_LEFT_TO_RIGHT
		tst	di
		js	firstInc
		M64LineStep	dx, DST_Y_TOP_TO_BOTTOM
		jmp	firstDec
firstY:
		M64LineStep	dx, DST_Y_TOP_TO_BOTTOM
		tst	di
		js	firstInc
		M64LineStep	cx, DST_X_LEFT_TO_RIGHT
firstDec:
		add	di, si
		jmp	haveStart
firstInc:
		add	di, bx
haveStart:
		inc	ax			; ax = pixels
		push	ax
		push	cx
		mov	ax, M64_REG_SEGMENT
		mov	es, ax
		M64Queue 9
		call	M64EngWaitQueue
		pop	cx
		pop	ax
		LONG jc	done
		tst	cs:[m64LineBatch]
		jnz	program
		clr	cs:[m64CharState]
		push	ax
		xor	eax, eax
		mov	ax, ss:[lineColor]
		M64Out	M64R_DP_FRGD_CLR
		mov	eax, (M64_MIX_SRC shl 16) or M64_MIX_DST
		M64Out	M64R_DP_MIX
		mov	eax, FRGD_SRC_FRGD_CLR
		M64Out	M64R_DP_SRC
		pop	ax
program:
		push	ax
		mov	ax, cx
		shl	eax, 16
		mov	ax, dx
		M64Out	M64R_DST_Y_X
		xor	eax, eax
		mov	ax, ss:[lineCntl]
		or	al, DST_LAST_PEL
		M64Out	M64R_DST_CNTL
		mov	ax, di
		shl	eax, 16
		sar	eax, 16
		M64Out	M64R_DST_BRES_ERR
		mov	ax, bx
		shl	eax, 16
		sar	eax, 16
		M64Out	M64R_DST_BRES_INC
		mov	ax, si
		shl	eax, 16
		sar	eax, 16
		M64Out	M64R_DST_BRES_DEC
		pop	ax
		and	eax, 0xFFFF
		M64Out	M64R_DST_BRES_LNTH	; draws
		tst	cs:[m64LineBatch]
		jnz	done			; (carry clear from tst)
		call	M64EngWaitIdle		; carry from the engine
done:
		pop	eax
		.leave
		ret
M64EngLine	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPolyline
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Draw a polyline with the engine, when it is not clipped
		(see s3Engine.asm).

CALLED BY:	INTERNAL
		VidPolyline (vidcomLine.asm, ifdef ACC_ENGINE)

PASS:		bx:si	- the points, parts end with SEPARATOR, the list
			  with two
		ds	- the GState, es - the window

RETURN:		carry clear if drawn, carry set if the caller must draw it

DESTROYED:	nothing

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
		LONG jne	popSoftware
		test	cs:[driverState], mask VS_DITHER
		LONG jnz	popSoftware
		tst	cs:[curWinPage]
		LONG js	popSoftware
		;
		; colour, mix and source once for all the lines
		;
		push	eax
		mov	ax, M64_REG_SEGMENT
		mov	es, ax
		clr	cs:[m64CharState]
		M64Queue 3
		call	M64EngWaitQueue
		LONG jc	popEaxSoftware
		M64LoadColor
		and	eax, 0xFFFF
		M64Out	M64R_DP_FRGD_CLR
		mov	eax, (M64_MIX_SRC shl 16) or M64_MIX_DST
		M64Out	M64R_DP_MIX
		mov	eax, FRGD_SRC_FRGD_CLR
		M64Out	M64R_DP_SRC
		pop	eax
		pop	bp			; ds:bp = the points
		pop	ds
		mov	cs:[m64LineBatch], 1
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
		call	M64EngLine
		jc	batchFailed
		mov	cx, si
		mov	dx, di
		jmp	lineLoop
partDone:
		add	bp, 2
		cmp	{word} ds:[bp], SEPARATOR
		jne	newPart
		clr	cs:[m64LineBatch]
		call	M64EngWaitIdle
		jc	software
		jmp	done			; (carry clear)
batchFailed:
		clr	cs:[m64LineBatch]
		jmp	software
popEaxSoftware:
		pop	eax
popSoftware:
		pop	ax
		pop	ax
software:
		stc
		jmp	done
popDrawn:
		pop	ax
		pop	ax
		clc
done:
		.leave
		ret
AccPolyline	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccDrawLine
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Draw a solid, unclipped line with the engine.

CALLED BY:	INTERNAL
		VidDrawLine (vidcomLine.asm, ifdef ACC_ENGINE)

PASS:		si	- the rectangle routine of RectSetup
		ss:[lineX1], ss:[lineY1], ss:[lineX2], ss:[lineY2]

RETURN:		carry clear if drawn, carry set if the caller must draw it

DESTROYED:	nothing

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
		M64ColorTo	bx, bl
		clr	al			; draw the first pixel
		mov	cx, ss:[lineX1]
		mov	dx, ss:[lineY1]
		mov	si, ss:[lineX2]
		mov	di, ss:[lineY2]
		call	M64EngLine		; carry from the engine
		jmp	done
software:
		stc
done:
		.leave
		ret
AccDrawLine	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64EngExpandStart
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Start a colour expansion: the engine draws a rectangle from
		1-bit data that the CPU writes to HOST_DATA.

CALLED BY:	INTERNAL
		AccDrawChar, AccMonoScan, M64EngExpandTest

PASS:		ax, bx	- left, top
		cx	- width
		bp	- lines
		dx	- colour of the 1 bits (dl in 256 colours)
		cs:[m64ExpandBg] - colour of the 0 bits
		di	- mixes: low byte for the 1 bits, high byte for the
			  0 bits (M64_MIX_DST leaves the screen alone)

RETURN:		carry set if the engine failed
		es	- M64_REG_SEGMENT

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		DP_SRC: the CPU data selects the foreground (DP_FRGD_CLR) or
		the background (DP_BKGD_CLR).  The host pixel width is 1 bit
		(M64EngineSetup), and with HOST_BYTE_ALIGN each line starts
		on a new byte.  Data byte order: the first byte in memory is
		the left edge, bit 7 first [PG 6.2.2.3].

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64EngExpandStart	proc	near
		push	eax
		push	cx
		push	ax
		mov	ax, M64_REG_SEGMENT
		mov	es, ax
		clr	cs:[m64CharState]
		push	cx
		M64Queue 16				; 7 for this, 9 for data
		call	M64EngWaitQueue
		pop	cx
		pop	ax
		jc	done
		shl	eax, 16
		mov	ax, bx				; eax = x, y
		push	eax
		xor	eax, eax
ifdef	M64_BPP16
		mov	ax, dx
else
		mov	al, dl
endif
		M64Out	M64R_DP_FRGD_CLR
		mov	ax, cs:[m64ExpandBg]
		M64Out	M64R_DP_BKGD_CLR
		mov	ax, di
		and	eax, 0xFF
		shl	eax, 16				; eax = 1-bit mix, 0
		mov	ax, di
		mov	al, ah
		clr	ah				; eax = 1-bit mix, 0-bit mix
		M64Out	M64R_DP_MIX
		mov	eax, (MONO_SRC_HOST_HIGH shl 16) or FRGD_SRC_FRGD_CLR \
				or BKGD_SRC_BKGD_CLR
		M64Out	M64R_DP_SRC
		mov	eax, DST_X_LEFT_TO_RIGHT or DST_Y_TOP_TO_BOTTOM
		M64Out	M64R_DST_CNTL
		pop	eax
		M64Out	M64R_DST_Y_X
		pop	cx
		push	cx
		mov	ax, cx
		shl	eax, 16
		mov	ax, bp				; eax = width, lines
		M64Out	M64R_DST_HEIGHT_WIDTH
		clc
done:
		pop	cx
		pop	eax
		ret
M64EngExpandStart	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64EngHostData
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Send bytes to the colour expansion.

CALLED BY:	INTERNAL
		AccDrawChar, M64EngExpandTest

PASS:		ds:si	- the bytes
		cx	- number of dwords (the engine ignores what is more
			  than it needs [PG 6.2.2.3])
		es	- M64_REG_SEGMENT

RETURN:		carry set if the engine failed
		si	- after the bytes sent

DESTROYED:	cx, di

PSEUDO CODE/STRATEGY:
		HOST_DATA0 to HOST_DATA15 are 16 registers in a row that all
		take the next data, so up to 16 dwords go out with one rep
		movsd once the FIFO has room for them.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64EngHostData	proc	near
		push	ax
		push	bx
		mov	bx, cx
nextGroup:
		mov	ax, bx
		cmp	ax, M64_FIFO_ENTRIES
		jbe	haveGroup
		mov	ax, M64_FIFO_ENTRIES
haveGroup:
		sub	bx, ax
		mov	cx, ax				; cx = 8000h shr ax
		xchg	ax, cx
		mov	ax, 0x8000
		shr	ax, cl
		xchg	ax, cx				; ax = dwords
		call	M64EngWaitQueue
		jc	done
		mov	cx, ax
		mov	di, M64_REG_BASE + M64R_HOST_DATA0
		rep	movsd
		tst	bx
		jnz	nextGroup			; (carry clear from tst)
done:
		pop	bx
		pop	ax
		ret
M64EngHostData	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64EngExpandTest
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Check the colour expansion, or refuse it.

CALLED BY:	INTERNAL
		M64EngineSetup

PASS:		the engine set up and idle

RETURN:		carry clear if the expansion draws the right pixels

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Fill 16 pixels of the last line with colour 2, expand the
		bytes C0h, 01h in colour 1, leaving the 0 bits alone: pixels
		0, 1 and 15 get colour 1, the others keep colour 2.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64EngExpandTest	proc	near
		uses	ax, bx, cx, dx, si, di, bp, ds, es
		.enter
		mov	ax, M64_PROBE_EXPAND_X
		mov	bx, cs:[m64LastLine]
		mov	cx, 16
		mov	dx, 1
		mov	si, M64_PROBE_COLOR2
		call	M64EngFill
		jc	done
		mov	ax, M64_PROBE_EXPAND_X
		mov	bp, 1
		mov	dx, M64_PROBE_COLOR1
		mov	di, M64_MIX_SRC or (M64_MIX_DST shl 8)
		call	M64EngExpandStart
		jc	done
		segmov	ds, cs
		mov	si, offset m64ExpandData
		mov	cx, 1
		call	M64EngHostData
		jc	done
		call	M64EngWaitIdle
		jc	done
		mov	ax, cs:[m64LastLine]
		mov	dx, M64_PROBE_EXPAND_X shl M64_PIXEL_SHIFT
		CalcScanLineSrc	ax, dx, ds	; ds:ax -> the 16 pixels
		mov	si, ax
		mov	ax, 0x8003		; pixels 0, 1, 15: bit n
		mov	cx, 16
check:
		mov	bx, M64_PROBE_COLOR2
		shr	ax, 1
		jnc	compare
		mov	bx, M64_PROBE_COLOR1
compare:
ifdef	M64_BPP16
		cmp	ds:[si], bx
		jne	bad
		inc	si
else
		cmp	ds:[si], bl
		jne	bad
endif
		inc	si
		loop	check
		clc
		jmp	done
bad:
		stc
done:
		.leave
		ret
M64EngExpandTest	endp

m64ExpandData	byte	0xC0, 0x01, 0x00, 0x00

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
		The glyph lines are (width + 7) / 8 bytes, the left edge in
		the first byte, bit 7 first: with HOST_BYTE_ALIGN the engine
		takes the glyph bytes as they are.  The characters of a
		string share colour and mixes: after the first one, only the
		position and the size change.  The engine is not waited for:
		AccCharsDone waits at the end of the string.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccDrawChar	proc	near
		uses	ax, bx, cx, dx, si, di, bp, es
		.enter
		mov	cl, ds:[si].CD_pictureWidth
		clr	ch
		cmp	cx, M64_EXPAND_MAX_WIDTH
		ja	software
		mov	bp, dx			; bp = lines
		M64ColorTo	dx, dl
		tst	cs:[m64CharState]
		jz	fullSetup
ifdef	M64_BPP16
		cmp	dx, cs:[m64CharColor]
else
		cmp	dl, {byte} cs:[m64CharColor]
endif
		jne	fullSetup
		;
		; the same colour: position and size only
		;
		push	eax
		push	cx
		push	ax
		mov	ax, M64_REG_SEGMENT
		mov	es, ax
		M64Queue 2
		call	M64EngWaitQueue
		pop	ax
		pop	cx
		jc	popEax
		shl	eax, 16
		mov	ax, bx
		M64Out	M64R_DST_Y_X
		mov	ax, cx
		shl	eax, 16
		mov	ax, bp
		M64Out	M64R_DST_HEIGHT_WIDTH
		pop	eax
		jmp	sendData
popEax:
		pop	eax
		jmp	done
fullSetup:
		mov	di, M64_MIX_SRC or (M64_MIX_DST shl 8)
		call	M64EngExpandStart	; es = the registers
		jc	done
		mov	cs:[m64CharColor], dx
		mov	cs:[m64CharState], 1
sendData:
		push	eax
		add	cx, 7
		shr	cx, 3			; cx = bytes a line
		mov	ax, bp
		mul	cl			; ax = bytes
		add	ax, 3
		shr	ax, 2
		mov	cx, ax			; cx = dwords
		add	si, offset CD_data
		call	M64EngHostData		; carry from the engine
		pop	eax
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

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccCharsDone	proc	near
		tst	cs:[m64CharState]
		jz	done
		call	M64EngWaitIdle
done:
		ret
AccCharsDone	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccDrawSpecialRect
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Fill DrawSpecialRect's rectangle, a draw mask or a mix mode,
		with the 8x8 mono pattern of the engine.

CALLED BY:	INTERNAL
		DrawSpecialRect (vga8Output.asm, ifdef ACC_ENGINE)

PASS:		as DrawSpecialRect: dx = pixels in a line - 1, cx = line of
		the 8x8 mask, es:di = first pixel, bp = number of lines;
		cs:[currentColor], cs:[modeRoutine], cs:[maskBuffer]

RETURN:		carry clear if the rectangle is drawn, carry set if the
		caller must draw it

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The engine takes the pattern line of screen line y from
		byte y and 7 of PAT_REG0/PAT_REG1, bit 7 at x and 7 = 0, as
		the mask buffer has it.  The mask line cx belongs to the
		first line y0, so pattern byte r gets mask line
		(cx - y0 + r) and 7.  The 1 bits take the mix of the mode,
		the 0 bits leave the screen alone.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccDrawSpecialRect	proc	near
		uses	ax, bx, cx, dx, si, di, bp, es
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
		cmp	ax, M64_ENGINE_MIN_PIXELS
		LONG jb	software
large:
		mov	dx, cs:[curWinPage]
		tst	dx
		LONG js	software
		call	M64GetMix		; al = mix
		LONG jc	software		; GR_INVERT
		push	ax
		mov	ax, di
		div	cs:[m64Pitch]		; ax = y, dx = x
		M64ByteToPix	dx
		mov	bx, ax			; bx = y
		mov	di, dx			; di = x
		pop	ax
		push	eax
		push	edx
		push	ax			; al = mix
		;
		; the pattern, starting with mask line (si - y0) and 7: each
		; ror moves the rows read so far one byte down, so row 0 ends
		; in byte 0
		;
		sub	si, bx
		push	cx
		mov	cx, 4
rows03:
		andnf	si, 7
		mov	al, cs:[maskBuffer][si]
		ror	eax, 8
		inc	si
		loop	rows03
		mov	edx, eax		; edx = rows 0-3
		mov	cx, 4
rows47:
		andnf	si, 7
		mov	al, cs:[maskBuffer][si]
		ror	eax, 8
		inc	si
		loop	rows47
		pop	cx			; eax = rows 4-7
		push	eax
		push	cx
		mov	ax, M64_REG_SEGMENT
		mov	es, ax
		clr	cs:[m64CharState]
		M64Queue 10
		call	M64EngWaitQueue
		pop	cx
		LONG jc	popPattern
		mov	eax, edx
		M64Out	M64R_PAT_REG0
		pop	eax
		M64Out	M64R_PAT_REG1
		mov	eax, PAT_MONO_EN
		M64Out	M64R_PAT_CNTL
		xor	eax, eax
		M64LoadColor
		M64Out	M64R_DP_FRGD_CLR
		pop	ax			; al = mix
		and	eax, 0xFF
		shl	eax, 16
		mov	al, M64_MIX_DST
		M64Out	M64R_DP_MIX
		mov	eax, (MONO_SRC_PATTERN_HIGH shl 16) or \
				FRGD_SRC_FRGD_CLR or BKGD_SRC_BKGD_CLR
		M64Out	M64R_DP_SRC
		mov	eax, DST_X_LEFT_TO_RIGHT or DST_Y_TOP_TO_BOTTOM
		M64Out	M64R_DST_CNTL
		mov	ax, di
		shl	eax, 16
		mov	ax, bx
		M64Out	M64R_DST_Y_X
		mov	ax, cx
		shl	eax, 16
		mov	ax, bp
		M64Out	M64R_DST_HEIGHT_WIDTH
		pop	edx
		pop	eax
		call	M64EngWaitIdle		; carry from the engine
		jmp	done
popPattern:
		pop	eax
		pop	ax
		pop	edx
		pop	eax
software:
		stc
done:
		.leave
		ret
AccDrawSpecialRect	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64GetMix
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Get the engine mix for the current mix mode.

CALLED BY:	INTERNAL
		AccDrawSpecialRect

PASS:		cs:[modeRoutine]

RETURN:		carry clear: al = the engine mix
		carry set: the CPU must draw (GR_INVERT maps through
		NOTtable, which the engine cannot do)

DESTROYED:	nothing (ah)

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64GetMix	proc	near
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
		call	M64MixOfMode
done:
		.leave
		ret
M64GetMix	endp

M64MixOfMode	proc	near			; bx = MixMode
		mov	al, cs:[m64MixTable][bx]
		cmp	al, M64_MIX_SOFTWARE
		je	software
		clc
		ret
software:
		stc
		ret
M64MixOfMode	endp

	; the engine mix for each MixMode, in the order of drawModeTable;
	; the Mach64 mixes have the 8514/A values, as in s3Engine.asm
ifdef	M64_BPP16
	; GR_INVERT is NOT of the pixel in 64K colours (ModeINVERT in
	; vga16Output.asm)
m64MixTable	byte	M64_MIX_0, M64_MIX_SRC, M64_MIX_DST, M64_MIX_AND, \
			M64_MIX_NOT_DST, M64_MIX_XOR, M64_MIX_1, M64_MIX_OR
else
	; GR_INVERT goes through NOTtable in 256 colours: the CPU does it
m64MixTable	byte	M64_MIX_0, M64_MIX_SRC, M64_MIX_DST, M64_MIX_AND, \
			M64_MIX_SOFTWARE, M64_MIX_XOR, M64_MIX_1, M64_MIX_OR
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
		Each dword holds the next 32 pixels: four bytes, each the
		data turned left by the bit of the first pixel.  A draw mask
		stays with the CPU.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccMonoScan	proc	far
		uses	ax, bx, cx, dx, si, bp, es
		.enter
		cmp	cx, M64_MONO_MIN_PIXELS
		LONG jb	software
		cmp	cs:[lineMask], 0xff
		LONG jne software
		mov	ax, cs:[curWinPage]
		tst	ax
		LONG js	software
		clr	bl			; bl = the bit number
findBit:
		shl	dh, 1
		jc	haveBit
		inc	bl
		jmp	findBit
haveBit:
		mov	ax, M64_MIX_SRC or (M64_MIX_SRC shl 8)
		mov	dx, M64_BLACK
		mov	cs:[m64ExpandBg], M64_WHITE
		tst	cs:[bmFilled]
		jz	haveMix
		push	bx
		mov	bl, cs:[currentDrawMode]
		clr	bh
		call	M64MixOfMode		; al = mix
		pop	bx
		LONG jc	software
		mov	ah, M64_MIX_DST
		M64ColorTo	dx, dl
haveMix:
		push	di			; the first pixel
		push	cx			; the pixels
		push	bx			; the bit number
		push	ax			; the mixes
		push	dx			; the colours
		mov	dx, cs:[curWinPage]
		mov	ax, di
		div	cs:[m64Pitch]		; ax = y, dx = x
		M64ByteToPix	dx
		mov	bx, ax			; bx = y
		mov	ax, dx			; ax = x
		pop	dx			; dx = colour of the 1 bits
		pop	di			; di = mixes
		mov	bp, 1			; one line
		call	M64EngExpandStart	; es = the registers
		pop	bx			; bl = the bit number
		pop	bp			; bp = the pixels
		pop	di			; di = the first pixel
		LONG jc	done
		add	di, bp			; di = after the last pixel
ifdef	M64_BPP16
		add	di, bp			; 2 bytes a pixel
endif
		push	di
		push	eax
		mov	cl, bl
		add	bp, 31
		shr	bp, 5			; bp = dwords
		mov	di, 7			; di = FIFO entries used: the
					;  first 9 dwords have room
dwordLoop:
		test	di, M64_FIFO_ENTRIES - 1	; 16 entries used ?
		jnz	haveRoom
		push	cx
		M64Queue 16
		call	M64EngWaitQueue
		pop	cx
		jc	failed
haveRoom:
		mov	ah, ds:[si]
		mov	al, ds:[si+1]
		shl	ax, cl
		mov	bl, ah			; bl = pixels 0-7
		mov	ah, ds:[si+1]
		mov	al, ds:[si+2]
		shl	ax, cl
		mov	bh, ah			; bh = pixels 8-15
		mov	ah, ds:[si+2]
		mov	al, ds:[si+3]
		shl	ax, cl
		mov	dl, ah			; dl = pixels 16-23
		mov	ah, ds:[si+3]
		mov	al, ds:[si+4]
		shl	ax, cl			; ah = pixels 24-31
		mov	al, dl
		shl	eax, 16
		mov	ax, bx
		M64Out	M64R_HOST_DATA0
		add	si, 4
		inc	di
		dec	bp
		jnz	dwordLoop
		pop	eax
		pop	di
		call	M64EngWaitIdle
		clc				; drawn, even if it was slow
		jmp	done
failed:
		pop	eax
		pop	di
		stc
		jmp	done
software:
		stc
done:
		.leave
		ret
AccMonoScan	endp

.186
