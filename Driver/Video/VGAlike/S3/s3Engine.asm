COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		S3 Video Driver
FILE:		s3Engine.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	S3EngineSetup		identify the engine family, prepare and test it
	S3EngineRelease		give CR40 and ADVFUNC_CNTL back before a mode set
	S3EngWait		wait until the engine is idle
	S3EngFill		solid rectangle fill
	S3EngCopy		screen-to-screen copy
	AccDrawOptRect		DrawOptRect through the engine
	AccBltLine		one line part of a BitBLT through the engine

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

DESCRIPTION:
	The 2D engine of the S3 chips from the 86C911 to the Trio64.

	All of these chips have the same engine interface: the 8514/A register
	set at I/O addresses (index shl 12) or 2E8h, written as 16-bit words.
	XFree86 3.3.6 (xc/programs/Xserver/hw/xfree86/accel/s3) drove the
	86C911, 924, 801, 805, 928, 864, 964 and the Trio chips with one
	drawing core.  Only the set-up is different:

	    chip	CR30	engine pitch		CR40 for the engine
	    86C911/924	8xh	always 1024 pixels	(CR40 and F2h) or 09h
	    86C801/805	Axh	CR50 bits 7-6		(CR40 and F6h) or 01h
	    86C928	9xh,Bxh	CR50 bits 7-6, bit 0	(CR40 and F6h) or 01h
	    864 ... Trio Cxh-Exh	CR50 bits 7-6, bit 0	CR40 or 01h

	CR40 bit 0 switches on the access to the engine registers.  Without
	it the chip ignores them: the XFree86 server sets the bit on every
	chip (s3init.c, s3Port40), and 86Box drops every write to the engine
	while the bit is clear (vid_s3.c, enable_8514).

	The video mode stays the VESA BIOS mode.  The engine must use the same
	line pitch as the display: this file does not change the display, it
	only selects the engine width that matches VMI_scanSize, or refuses.

	A request in geos.ini is not a capability.  S3CAP_ENGINE is set only
	after a fill and a copy in invisible video RAM have been read back
	correctly.  Each drawing routine waits until the engine is idle before
	it returns, so the CPU never draws into video RAM that the engine is
	still writing.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

idata	segment

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3EngineSetup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find out whether the 2D engine can draw in the current mode,
		and switch it on if geos.ini asks for it.

CALLED BY:	INTERNAL
		S3Setup

PASS:		cs:[modeInfo], cs:[vesaInfo] - filled by VidSetVESA
		cs:[s3AccelMode]	- what geos.ini asks for

RETURN:		cs:[accEngineUsable] nonzero if the drawing hooks may use the
		engine; S3CAP_ENGINE in s3Caps and s3Status if it passed

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		1.  Nothing at all if the ini file asks for software.
		2.  The window must be 64 KiB with 64 KiB granularity, because
		    the hooks compute the screen position from the window page
		    and the offset.
		3.  Identify the family from CR30 and find the engine width
		    that matches VMI_scanSize.
		4.  CR40, CR50 and ADVFUNC_CNTL as the XFree86 server sets them,
		    reset the engine, set the clip rectangle to all of video RAM.
		5.  Fill and copy in the last line of video RAM and read the
		    result back through the memory window.  Only a correct
		    result sets S3CAP_ENGINE.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3EngineSetup	proc	near
		uses	ax, bx, cx, dx, si, di, es
		.enter

		clr	cs:[accEngineUsable]
		mov	cs:[s3WinPage], 0x7fff	; no bank range known
		clr	cs:[s3CharState]
		clr	cs:[s3EngSaved]
		andnf	cs:[s3Caps], not mask S3CAP_ENGINE

		cmp	cs:[s3AccelMode], S3ACCEL_SOFTWARE
		LONG je	done

		; --- 2.  the window geometry the hooks need

		cmp	cs:[modeInfo].VMI_winGran, 64
		LONG jne done
		cmp	cs:[modeInfo].VMI_winSize, 64
		LONG jne done
		cmp	cs:[modeInfo].VMI_bitsPerPixel, S3_BITS_PER_PIXEL
		LONG jne done

		; --- 3.  family and engine width

		call	S3UnlockRegs
		call	S3IdentifyChip			; bl = family
		LONG jc	refuse				; not an S3 chip we know
		mov	cs:[s3EngFamily], bl

		mov	ax, cs:[modeInfo].VMI_scanSize
		mov	cs:[s3EngPitch], ax
ifdef	S3_BPP16
		shr	ax, 1				; ax = the width in pixels
		cmp	bl, S3FAM_911			; the 911/924 engine has no
		LONG je	refuse				;  2-byte pixels
endif
		cmp	bl, S3FAM_911
		jne	widthCode

		; The 911 and 924 engine knows a pitch of 1024 pixels only.

		cmp	ax, 1024
		LONG jne refuse
		jmp	setSysCfg

widthCode:
		; CR50 bits 7-6 and 0 code the engine width; bits 5-4 are the
		; pixel length, which is 00b (8 bits) in an 8-bit mode.

		mov	si, offset s3EngWidthTable
findWidth:
		mov	cx, cs:[si]
		jcxz	refuseFar			; not a width the engine has
		cmp	cx, ax
		je	foundWidth
		add	si, 3
		jmp	findWidth
refuseFar:
		jmp	refuse
foundWidth:
		mov	ah, cs:[si+2]			; CR50 width bits
		test	ah, 0x01			; 1152 or 1600: not on 801/805
		jz	widthOK
		cmp	bl, S3FAM_801
		je	refuseFar
widthOK:
		mov	al, S3CR_EXT_SYS_1		; CR50
		push	ax
		call	S3ReadCR
		mov	cs:[s3EngSaved50], al
		mov	cl, al
		pop	ax
ifdef	S3_BPP16
		andnf	cl, not S3_CR50_PIXEL_MASK	; 2-byte pixels for the engine
		ornf	cl, S3_CR50_PIXEL_LENGTH
else
		test	cl, S3_CR50_PIXEL_MASK		; not an 8-bit engine set-up ?
		jnz	refuseFar
endif
		andnf	cl, not 0xC1
		ornf	ah, cl
		call	S3WriteCR

		; width 0 means 1024, or 2048 when CR31 bit 1 is set

		test	ah, 0xC1			; CR50 bits 7-6 and 0
		jnz	setSysCfg
		mov	al, S3CR_MEM_CFG		; CR31
		call	S3ReadCR
		test	al, 0x02
		jnz	refuseFar

		; --- 4.  CR40 bit 0 opens the engine registers

setSysCfg:
		mov	al, S3CR_SYS_CFG		; CR40
		call	S3ReadCR
		mov	cs:[s3EngSaved40], al
		mov	ah, al
		cmp	cs:[s3EngFamily], S3FAM_911
		jne	notOld
		andnf	ah, 0xF2			; 911/924: bit 3 too, the
		ornf	ah, 0x09			;  write FIFO
		jmp	writeSysCfg
notOld:
		cmp	cs:[s3EngFamily], S3FAM_LATER
		je	laterSysCfg
		andnf	ah, 0xF6
laterSysCfg:
		ornf	ah, 0x01
writeSysCfg:
		mov	al, S3CR_SYS_CFG
		call	S3WriteCR
		mov	cs:[s3EngSaved], 1

		; ADVFUNC_CNTL: bit 0 enhanced functions, bit 2 for a width of
		; 1024 (s3init.c writes 7 for 1024 and 3 for the others)

		mov	ax, 0x0003
		cmp	cs:[s3EngPitch], 1024 shl S3_PIXEL_SHIFT
		jne	writeAdvFunc
		mov	ax, 0x0007
writeAdvFunc:
		mov	dx, S3_ADDR_ADVFUNC_CNTL
		out	dx, ax

		; reset the engine, then enable it

		mov	dx, S3_ADDR_SUBSYS_CNTL
		mov	ax, S3_SUBSYS_RESET
		out	dx, ax
		mov	ax, S3_SUBSYS_ENABLE
		out	dx, ax

		; --- the last line of video RAM: the probe draws there, and
		; the clip rectangle must reach it

		mov	dx, {word} cs:[vesaInfo+VESA_TOTAL_MEM]	; 64 KiB blocks
		clr	ax				; dx:ax = bytes
		cmp	dx, cs:[s3EngPitch]		; quotient would overflow
		LONG jae refuse
		div	cs:[s3EngPitch]			; ax = lines of video RAM
		mov	bx, 2048			; the engine's Y range
		cmp	cs:[s3EngFamily], S3FAM_911
		jne	haveLimit
		mov	bx, 1024
haveLimit:
		cmp	ax, bx
		jbe	haveLines
		mov	ax, bx
haveLines:
		dec	ax
		mov	cs:[s3EngLastLine], ax
		cmp	ax, cs:[DriverTable].VDI_pageH	; no invisible line ?
		LONG jb	refuse

		call	S3EngWait
		LONG jc	refuse
		mov	dx, S3_ADDR_MULTIFUNC
		mov	ax, S3_MF_SCISSORS_T
		out	dx, ax
		mov	ax, S3_MF_SCISSORS_L
		out	dx, ax
		mov	ax, cs:[s3EngLastLine]
		ornf	ax, S3_MF_SCISSORS_B
		out	dx, ax
		mov	ax, cs:[s3EngPitch]
		S3ByteToPix	ax
		dec	ax
		ornf	ax, S3_MF_SCISSORS_R
		out	dx, ax
		mov	ax, S3_MF_PIX_CNTL		; mix select: foreground
		out	dx, ax
		mov	dx, S3_ADDR_WRT_MASK
		mov	ax, 0xFFFF
		out	dx, ax
		mov	dx, S3_ADDR_RD_MASK
		out	dx, ax

		; --- 5.  the probe: fill 32 pixels at the start of the last
		; line, copy 16 of them to the right, read all back

		mov	ax, 0
		mov	bx, cs:[s3EngLastLine]
		mov	cx, 32
		mov	dx, 1
		mov	si, S3_PROBE_COLOR1
		call	S3EngFill
		jc	refuse
		mov	ax, 4
		mov	cx, 64
		mov	dx, cs:[s3EngLastLine]
		mov	si, 16
		mov	di, 1
		call	S3EngCopy
		jc	refuse
		mov	ax, 32
		mov	bx, cs:[s3EngLastLine]
		mov	cx, 32
		mov	dx, 1
		mov	si, S3_PROBE_COLOR2
		call	S3EngFill
		jc	refuse

		; read back: 0-31 color 1, 32-63 color 2, 64-79 color 1

		mov	ax, cs:[s3EngLastLine]
		clr	dx
		push	ds
		CalcScanLineSrc	ax, dx, ds		; ds:ax -> the line
		mov	si, ax
		mov	cx, 32
		mov	ax, S3_PROBE_COLOR1
		call	S3EngCompare
		jne	readBad
		mov	cx, 32
		mov	ax, S3_PROBE_COLOR2
		call	S3EngCompare
		jne	readBad
		mov	cx, 16
		mov	ax, S3_PROBE_COLOR1
		call	S3EngCompare
readBad:
		pop	ds
		jne	refuse

		ornf	cs:[s3Caps], mask S3CAP_ENGINE
		ornf	cs:[s3Status], mask S3CAP_ENGINE
		cmp	cs:[s3AccelMode], S3ACCEL_HARDWARE
		jne	relock
		mov	al, cs:[s3AccelOps]
		mov	cs:[accEngineUsable], al
		test	al, mask AEO_LINE
		jz	lineOK
		call	S3EngLineTest
		jnc	lineOK
		andnf	cs:[accEngineUsable], not mask AEO_LINE
lineOK:
		test	cs:[accEngineUsable], mask AEO_EXPAND
		jz	relock
		call	S3EngExpandTest
		jnc	relock
		andnf	cs:[accEngineUsable], not mask AEO_EXPAND
		jmp	relock

refuse:
		call	S3EngineRelease
relock:
		call	S3RelockRegs
done:
		.leave
		ret
S3EngineSetup	endp

	; engine width, CR50 bits 7-6 and 0, from the XFree86 server's table
s3EngWidthTable	label	byte
		word	640
		byte	0x40
		word	800
		byte	0x80
		word	1024
		byte	0x00
		word	1152
		byte	0x01
		word	1280
		byte	0xC0
		word	1600
		byte	0x81
		word	0


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3EngCompare
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Compare cx pixels at ds:si with al (ax with 2-byte pixels).

CALLED BY:	INTERNAL
		S3EngineSetup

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
S3EngCompare	proc	near
ifdef	S3_BPP16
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
S3EngCompare	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3EngineRelease
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Stop using the engine and give back what S3EngineSetup changed.

CALLED BY:	INTERNAL
		S3EngineSetup, S3ReleaseChip

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Wait until the engine is idle, then put back CR50 and CR40.
		ADVFUNC_CNTL goes to 0 on the chips before the 864, as the
		XFree86 server leaves it; on the later chips the cursor code
		owns it (S3ReleaseEnhanced).

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3EngineRelease	proc	near
		uses	ax, dx
		.enter

		clr	cs:[accEngineUsable]
		tst	cs:[s3EngSaved]
		jz	done
		clr	cs:[s3EngSaved]

		call	S3EngWait
		call	S3UnlockRegs
		cmp	cs:[s3EngFamily], S3FAM_LATER
		je	restore
		mov	dx, S3_ADDR_ADVFUNC_CNTL
		clr	ax
		out	dx, ax
restore:
		cmp	cs:[s3EngFamily], S3FAM_911
		je	restore40
		mov	al, S3CR_EXT_SYS_1		; CR50
		mov	ah, cs:[s3EngSaved50]
		call	S3WriteCR
restore40:
		mov	al, S3CR_SYS_CFG		; CR40
		mov	ah, cs:[s3EngSaved40]
		call	S3WriteCR
		call	S3RelockRegs
done:
		.leave
		ret
S3EngineRelease	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3EngWait
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Wait until the engine is idle.

CALLED BY:	INTERNAL

PASS:		nothing

RETURN:		carry set if the engine did not become idle; the engine is
		then switched off for the drawing hooks

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		GP_STAT bit 9 is set while a command runs (XFree86 GPBUSY,
		DB014-B p.216).  The wait has a limit, so a chip that never
		answers costs one slow call and then the software path.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3EngWait	proc	near
		tst	cs:[s3CharState]
		jnz	endChars
		GOTO	S3EngWaitIdle
endChars:
		;
		; AccDrawChar left PIX_CNTL on CPU data: give it back before
		; another operation uses the engine.
		;
		clr	cs:[s3CharState]
		call	S3EngWaitIdle
		jc	done
		push	ax, dx
		mov	dx, S3_ADDR_MULTIFUNC
		mov	ax, S3_MF_PIX_CNTL
		out	dx, ax
		pop	ax, dx
		clc
done:
		ret
S3EngWait	endp

S3EngWaitIdle	proc	near
		uses	ax, cx, dx
		.enter
		mov	dx, S3_ADDR_GE_CMD
		mov	cx, S3_WAIT_LOOPS_HIGH
outer:
		push	cx
		clr	cx
inner:
		in	ax, dx
		test	ax, GE_BUSY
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
S3EngWaitIdle	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3EngFill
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
S3EngFill	proc	near
		uses	ax, dx, di
		.enter
		mov	di, dx				; di = height
		push	ax
		call	S3EngWait
		pop	ax
		jc	done
		mov	dx, S3_ADDR_CUR_X
		out	dx, ax
		mov	dx, S3_ADDR_CUR_Y
		mov	ax, bx
		out	dx, ax
		mov	dx, S3_ADDR_FRGD_COLOR
		mov	ax, si
		out	dx, ax
		mov	dx, S3_ADDR_FRGD_MIX
		mov	ax, S3_FSS_FRGDCOL or S3_MIX_SRC
		out	dx, ax
		mov	dx, S3_ADDR_MAJ_AXIS_PCNT
		mov	ax, cx
		dec	ax
		out	dx, ax
		mov	ax, di
		dec	ax
		; MIN_AXIS_PCNT is index 0 of MULTIFUNC_CNTL
		mov	dx, S3_ADDR_MULTIFUNC
		out	dx, ax
		mov	dx, S3_ADDR_GE_CMD
		mov	ax, S3_CMD_RECT_FILL
		out	dx, ax
		call	S3EngWait
done:
		.leave
		ret
S3EngFill	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3EngCopy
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
S3EngCopy	proc	near
		uses	ax, bx, cx, dx, bp
		.enter
		push	ax
		call	S3EngWait
		pop	ax
		jc	done

		mov	bp, S3_CMD_BITBLT_BASE
		cmp	cx, ax				; destination right of source ?
		jg	rightToLeft
		ornf	bp, S3_CMD_INC_X
		jmp	checkY
rightToLeft:
		add	ax, si
		dec	ax
		add	cx, si
		dec	cx
checkY:
		cmp	dx, bx				; destination below source ?
		jg	bottomUp
		ornf	bp, S3_CMD_INC_Y
		jmp	program
bottomUp:
		add	bx, di
		dec	bx
		add	dx, di
		dec	dx
program:
		push	dx
		mov	dx, S3_ADDR_CUR_X
		out	dx, ax
		mov	dx, S3_ADDR_CUR_Y
		mov	ax, bx
		out	dx, ax
		mov	dx, S3_ADDR_DESTX
		mov	ax, cx
		out	dx, ax
		pop	ax
		mov	dx, S3_ADDR_DESTY
		out	dx, ax
		mov	dx, S3_ADDR_FRGD_MIX
		mov	ax, S3_FSS_BITBLT or S3_MIX_SRC
		out	dx, ax
		mov	dx, S3_ADDR_MAJ_AXIS_PCNT
		mov	ax, si
		dec	ax
		out	dx, ax
		mov	ax, di
		dec	ax
		; MIN_AXIS_PCNT is index 0 of MULTIFUNC_CNTL
		mov	dx, S3_ADDR_MULTIFUNC
		out	dx, ax
		mov	dx, S3_ADDR_GE_CMD
		mov	ax, bp
		out	dx, ax
		call	S3EngWait
done:
		.leave
		ret
S3EngCopy	endp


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
		The window is 64 KiB with 64 KiB granularity (S3EngineSetup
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
		cmp	ax, S3_ENGINE_MIN_PIXELS
		jb	software
useEngine:
		mov	dx, cs:[curWinPage]
		tst	dx
		js	software
		mov	ax, di
		div	cs:[s3EngPitch]			; ax = y, dx = x
		S3ByteToPix	dx
		mov	bx, ax				; bx = y
		S3LoadColor
		mov	si, ax				; si = colour
		mov	ax, dx				; ax = x
		mov	dx, bp				; dx = height
		call	S3EngFill			; carry from the engine
		jmp	done
software:
		stc
done:
		.leave
		ret
AccDrawOptRect	endp


ifndef	S3_BPP16	; the bank fast path: VGA8 only (vidcomOutput.asm)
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
		mov	dx, cs:[s3WinPage]
		cmp	dx, cs:[curWinPage]
		jne	slow
		cmp	dx, cs:[curWinPageSrc]
		jne	slow
		cmp	bx, cs:[s3WinFirstY]
		jb	slow
		cmp	bx, cs:[s3WinLastY]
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
		sub	ax, cs:[s3WinFirstY]
		mul	cs:[modeInfo].VMI_scanSize
		add	ax, cs:[s3WinFirstOff]		; ax = line offset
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

RETURN:		s3WinPage, s3WinFirstY, s3WinLastY, s3WinFirstOff

DESTROYED:	nothing (flags)

PSEUDO CODE/STRATEGY:
		Only with the engine on: S3EngineSetup checked that the window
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
		cmp	dx, cs:[s3WinPage]
		je	done				; known already
		push	dx
		mov	ax, cs:[modeInfo].VMI_scanSize
		dec	ax				; dx:ax = P*64K + pitch-1
		div	cs:[modeInfo].VMI_scanSize
		mov	cs:[s3WinFirstY], ax
		mul	cs:[modeInfo].VMI_scanSize
		mov	cs:[s3WinFirstOff], ax		; low word: offset in bank
		pop	dx
		push	dx
		inc	dx
		clr	ax				; dx:ax = (P+1) * 64K
		div	cs:[modeInfo].VMI_scanSize
		dec	ax
		mov	cs:[s3WinLastY], ax
		pop	dx
		mov	cs:[s3WinPage], dx
done:
		.leave
		ret
AccNoteWinRange	endp
endif	; not S3_BPP16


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
		test	es:[FB_flags], S3_FBF_KERN_SORTED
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
		of its clipping.  S3EngCopy sets the X direction.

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
		call	S3EngCopy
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
		call	S3EngCopy			; carry from the engine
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
		S3EngLineTest
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find out when the line engine takes the diagonal step.

CALLED BY:	INTERNAL
		S3EngineSetup

PASS:		the engine set up and idle; cs:[s3EngLastLine]

RETURN:		carry clear and cs:[s3EngLineBias] set if the line engine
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
S3EngLineTest	proc	near
		uses	ax, bx, cx, dx, si, di, ds
		.enter
		mov	ax, S3_PROBE_LINE_X
		mov	bx, cs:[s3EngLastLine]
		mov	cx, 8
		mov	dx, 1
		mov	si, S3_PROBE_COLOR1
		call	S3EngFill
		jc	done

		mov	dx, S3_ADDR_MULTIFUNC	; S3EngFill left it idle
		mov	ax, cs:[s3EngLastLine]
		ornf	ax, S3_MF_SCISSORS_T
		out	dx, ax
		mov	cs:[s3EngLineBias], 0
		mov	cx, S3_PROBE_LINE_X
		mov	dx, cs:[s3EngLastLine]
		mov	di, dx
		dec	dx
		mov	si, S3_PROBE_LINE_X + 2
ifdef	S3_BPP16
		mov	bx, S3_PROBE_COLOR2
		clr	ax				; draw the first pixel
else
		mov	ax, S3_PROBE_COLOR2 shl 8	; draw the first pixel
endif
		call	S3EngLine
		pushf
		mov	dx, S3_ADDR_MULTIFUNC	; S3EngLine left it idle
		mov	ax, S3_MF_SCISSORS_T
		out	dx, ax
		popf
		jc	done

		mov	ax, cs:[s3EngLastLine]
		mov	dx, S3_PROBE_LINE_X shl S3_PIXEL_SHIFT
		CalcScanLineSrc	ax, dx, ds	; ds:ax -> (96, L)
		mov	si, ax
ifdef	S3_BPP16
		cmp	{word} ds:[si], S3_PROBE_COLOR1
		jne	bad
		cmp	{word} ds:[si+4], S3_PROBE_COLOR2
		jne	bad
		mov	ax, ds:[si+2]
		cmp	ax, S3_PROBE_COLOR2
		je	good				; the data book
		cmp	ax, S3_PROBE_COLOR1
		jne	bad
else
		cmp	{byte} ds:[si], S3_PROBE_COLOR1
		jne	bad
		cmp	{byte} ds:[si+2], S3_PROBE_COLOR2
		jne	bad
		mov	al, ds:[si+1]
		cmp	al, S3_PROBE_COLOR2
		je	good				; the data book
		cmp	al, S3_PROBE_COLOR1
		jne	bad
endif
		mov	cs:[s3EngLineBias], 1		; 86Box
good:
		clc
		jmp	done
bad:
		stc
done:
		.leave
		ret
S3EngLineTest	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3EngLine
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Draw a solid line with one engine command, with the pixels
		that VidLineDDA sets.

CALLED BY:	INTERNAL
		AccDrawLine, S3EngLineTest

PASS:		cx, dx		- first end point
		si, di		- last end point
		al		- 1 to leave out the first pixel, 0 to draw it
		ah		- colour
		cs:[s3EngLineBias]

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
		With s3EngLineBias the engine takes the diagonal step on e >=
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
S3LineStep	macro	reg, incBit
		local	forward
		inc	reg
		test	ss:[lineCmd], incBit
		jnz	forward
		sub	reg, 2
forward:
endm

S3EngLine	proc	near
		uses	ax, bx, cx, dx, si, di
lineCmd		local	word
ifdef	S3_BPP16
lineColor	local	word
else
lineColor	local	byte
endif
lineSkip	local	byte
		.enter
ifdef	S3_BPP16
		mov	ss:[lineColor], bx
else
		mov	ss:[lineColor], ah
endif
		mov	ss:[lineSkip], al
		mov	ss:[lineCmd], S3_CMD_LINE_BASE

		mov	ax, si
		sub	ax, cx			; ax = |x2 - x1|
		jns	xForward
		neg	ax
		jmp	haveX
xForward:
		ornf	ss:[lineCmd], S3_CMD_INC_X
haveX:
		mov	bx, di
		sub	bx, dx			; bx = |y2 - y1|
		jns	yForward
		neg	bx
		jmp	haveY
yForward:
		ornf	ss:[lineCmd], S3_CMD_INC_Y
haveY:
		clr	si			; si = 1: the major axis runs back
		cmp	ax, bx
		jae	xMajor
		xchg	ax, bx
		ornf	ss:[lineCmd], S3_CMD_YMAJAXIS
		test	ss:[lineCmd], S3_CMD_INC_Y
		jnz	haveDir
		inc	si
		jmp	haveDir
xMajor:
		test	ss:[lineCmd], S3_CMD_INC_X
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

		test	ss:[lineCmd], S3_CMD_YMAJAXIS
		jnz	firstY
		S3LineStep	cx, S3_CMD_INC_X
		tst	di
		js	firstAxial
		S3LineStep	dx, S3_CMD_INC_Y
		jmp	firstDiag
firstY:
		S3LineStep	dx, S3_CMD_INC_Y
		tst	di
		js	firstAxial
		S3LineStep	cx, S3_CMD_INC_X
firstDiag:
		add	di, si
		jmp	haveStart
firstAxial:
		add	di, bx
haveStart:
		tst	cs:[s3EngLineBias]
		jz	haveErr
		add	di, ax
haveErr:
		push	ax			; major = pixels - 1
		push	dx
		push	cx
		tst	cs:[s3LineBatch]
		jz	waitIdle
		mov	dx, S3_ADDR_GE_CMD	; a batch: 7 free FIFO entries
		mov	cx, 0xffff
fifo7:
		in	ax, dx
		test	ax, GE_FIFO_7_FREE
		loopnz	fifo7
		jmp	waited			; (carry clear from test)
waitIdle:
		call	S3EngWait
waited:
		pop	ax
		pop	cx
		jc	popMajor
		mov	dx, S3_ADDR_CUR_X
		out	dx, ax
		mov	dx, S3_ADDR_CUR_Y
		mov	ax, cx
		out	dx, ax
		mov	dx, S3_ADDR_ERR_TERM
		mov	ax, di
		out	dx, ax
		mov	dx, S3_ADDR_AXSTP
		mov	ax, bx
		out	dx, ax
		mov	dx, S3_ADDR_DIASTP
		mov	ax, si
		out	dx, ax
		tst	cs:[s3LineBatch]
		jnz	command

		mov	dx, S3_ADDR_GE_CMD	; wait for 4 free FIFO entries
		mov	cx, 0xffff
fifo:
		in	ax, dx
		test	ax, GE_FIFO_4_FREE
		loopnz	fifo

		pop	ax
		mov	dx, S3_ADDR_MAJ_AXIS_PCNT
		out	dx, ax
		mov	dx, S3_ADDR_FRGD_COLOR
ifdef	S3_BPP16
		mov	ax, ss:[lineColor]
else
		mov	al, ss:[lineColor]
		clr	ah
endif
		out	dx, ax
		mov	dx, S3_ADDR_FRGD_MIX
		mov	ax, S3_FSS_FRGDCOL or S3_MIX_SRC
		out	dx, ax
		mov	dx, S3_ADDR_GE_CMD
		mov	ax, ss:[lineCmd]
		out	dx, ax
		call	S3EngWait		; carry from the engine
		jmp	done
command:
		pop	ax
		mov	dx, S3_ADDR_MAJ_AXIS_PCNT
		out	dx, ax
		mov	dx, S3_ADDR_GE_CMD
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
S3EngLine	endp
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
		jg	popSoftware		; no point at all
		mov	si, offset GS_lineAttr
		call	RectSetupFar		; si = rectangle routine
		pop	es
		pop	ds
		jc	popDrawn		; all clipped away
		cmp	si, offset DrawSimpleRect
		jne	popSoftware
		cmp	cs:[rectRoutine], DRAW_OPT_RECT
		jne	popSoftware
		test	cs:[driverState], mask VS_DITHER
		jnz	popSoftware
		tst	cs:[curWinPage]
		js	popSoftware
		call	S3EngWait
		jc	popSoftware
		mov	dx, S3_ADDR_FRGD_COLOR
		S3LoadColor
		out	dx, ax
		mov	dx, S3_ADDR_FRGD_MIX
		mov	ax, S3_FSS_FRGDCOL or S3_MIX_SRC
		out	dx, ax
		pop	bp			; ds:bp = the points
		pop	ds
		mov	cs:[s3LineBatch], 1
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
		call	S3EngLine
		jc	batchFailed
		mov	cx, si
		mov	dx, di
		jmp	lineLoop
partDone:
		add	bp, 2
		cmp	{word} ds:[bp], SEPARATOR
		jne	newPart
		clr	cs:[s3LineBatch]
		call	S3EngWait
		jc	software
		jmp	done			; (carry clear)
batchFailed:
		clr	cs:[s3LineBatch]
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
ifdef	S3_BPP16
		mov	bx, cs:[currentColor]
else
		mov	ah, cs:[currentColor]
endif
		mov	cx, ss:[lineX1]
		mov	dx, ss:[lineY1]
		mov	si, ss:[lineX2]
		mov	di, ss:[lineY2]
		call	S3EngLine		; carry from the engine
		jmp	done
software:
		stc
done:
		.leave
		ret
AccDrawLine	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3EngExpandStart
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Start a colour expansion: the engine draws a rectangle whose
		pixels the CPU selects with one bit each.

CALLED BY:	INTERNAL
		AccDrawChar, AccDrawSpecialRect, AccMonoScan, S3EngExpandTest

PASS:		ax, bx	- left, top
		cx, bp	- width, height (both at least 1)
		dl, dh	- foreground colour, background colour
		di	- low byte: foreground mix (S3_FSS_FRGDCOL or a mix);
			  high byte: background mix from the background
			  colour, 0 to leave the screen alone

RETURN:		carry set if the engine did not become idle; else the
		caller writes ((width + 15) / 16) words of data for each
		line to S3_ADDR_PIX_TRANS, and then calls S3EngExpandEnd

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		XFree86 s3 image stipple: PIX_CNTL selects the mix by the
		CPU data, a 1 bit takes FRGD_MIX, a 0 bit BKGD_MIX, which
		leaves the screen alone.  The command waits for the data;
		each line starts with a new word.  s3ExpandCmd has the byte
		order that S3EngExpandTest found.  At most 8 writes go into
		the FIFO of the 86C911 between two waits.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3EngExpandStart	proc	near
		uses	ax, dx
		.enter
		push	ax
		call	S3EngWait
		pop	ax
		jc	done
		push	dx
		mov	dx, S3_ADDR_CUR_X
		out	dx, ax
		mov	dx, S3_ADDR_CUR_Y
		mov	ax, bx
		out	dx, ax
		pop	ax
		push	ax
ifndef	S3_BPP16
		clr	ah				; 16 bits: ax = the colour
endif
		mov	dx, S3_ADDR_FRGD_COLOR
		out	dx, ax
		mov	dx, S3_ADDR_FRGD_MIX
		mov	ax, di
		clr	ah
		out	dx, ax
		pop	ax			; ah = background colour
		mov	dx, S3_ADDR_BKGD_COLOR
ifdef	S3_BPP16
		mov	ax, cs:[s3ExpandBg]	; 16 bits: in a variable
else
		mov	al, ah
		clr	ah
endif
		out	dx, ax
		mov	dx, S3_ADDR_BKGD_MIX
		mov	ax, di
		mov	al, ah
		clr	ah
		tst	al
		jnz	haveBkgd
		mov	al, S3_MIX_DST
haveBkgd:
		out	dx, ax
		call	S3EngWait
		jc	done
		mov	dx, S3_ADDR_MULTIFUNC
		mov	ax, S3_MF_PIX_CNTL_CPU
		out	dx, ax
		mov	ax, bp
		dec	ax			; MIN_AXIS_PCNT is index 0
		out	dx, ax
		mov	dx, S3_ADDR_MAJ_AXIS_PCNT
		mov	ax, cx
		dec	ax
		out	dx, ax
		mov	dx, S3_ADDR_GE_CMD
		mov	ax, cs:[s3ExpandCmd]
		out	dx, ax
		clc
done:
		.leave
		ret
S3EngExpandStart	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3EngExpandEnd
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Finish a colour expansion: wait for the engine, and select
		the foreground mix for every pixel again, which the other
		engine commands expect.

CALLED BY:	INTERNAL

PASS:		nothing

RETURN:		carry set if the engine did not become idle

DESTROYED:	nothing

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3EngExpandEnd	proc	near
		uses	ax, dx
		.enter
		call	S3EngWait
		pushf
		mov	dx, S3_ADDR_MULTIFUNC
		mov	ax, S3_MF_PIX_CNTL
		out	dx, ax
		popf
		.leave
		ret
S3EngExpandEnd	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3EngExpandTest
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Check the colour expansion, or refuse it.

CALLED BY:	INTERNAL
		S3EngineSetup

PASS:		the engine set up and idle

RETURN:		carry clear and cs:[s3ExpandCmd] set if an expansion draws
		the right pixels in one of the two byte orders

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Fill 16 pixels of the last line with colour 2, expand the
		word 01C0h in colour 1 (al = C0h is written first).  The
		order of the glyph bytes, first byte = left and bit 7
		first, gives colour 1 at pixels 0, 1 and 15.  Anything
		else: no expansion, the CPU draws.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3EngExpandTest	proc	near
		uses	ax, bx, cx, dx, si, di, bp, ds
		.enter
		mov	cs:[s3ExpandCmd], S3_CMD_EXPAND or S3_CMD_BYTSEQ
		mov	ax, S3_PROBE_EXPAND_X
		mov	bx, cs:[s3EngLastLine]
		mov	cx, 16
		mov	dx, 1
		mov	si, S3_PROBE_COLOR2
		call	S3EngFill
		jc	done
		mov	ax, S3_PROBE_EXPAND_X
		mov	bp, 1
ifdef	S3_BPP16
		mov	dx, S3_PROBE_COLOR1
else
		mov	dl, S3_PROBE_COLOR1
endif
		mov	di, S3_FSS_FRGDCOL or S3_MIX_SRC
		call	S3EngExpandStart
		jc	done
		mov	dx, S3_ADDR_PIX_TRANS
		mov	ax, 0x01C0		; al first: pixels 0, 1 and 15
		out	dx, ax
		call	S3EngExpandEnd
		jc	done
		mov	ax, cs:[s3EngLastLine]
		mov	dx, S3_PROBE_EXPAND_X shl S3_PIXEL_SHIFT
		CalcScanLineSrc	ax, dx, ds	; ds:ax -> the 16 pixels
		mov	si, ax
		mov	ax, 0x8003		; pixels 0, 1, 15: bit 15 - n
		mov	cx, 16
ifdef	S3_BPP16
check:
		mov	bx, S3_PROBE_COLOR2
		shr	ax, 1
		jnc	compare
		mov	bx, S3_PROBE_COLOR1
compare:
		cmp	ds:[si], bx
		jne	bad
		inc	si
		inc	si
		loop	check
else
check:
		mov	bl, S3_PROBE_COLOR2
		shr	ax, 1
		jnc	compare
		mov	bl, S3_PROBE_COLOR1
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
S3EngExpandTest	endp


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
		is the left edge, bit 7 first: the same bits the engine
		wants, a word per 16 pixels.  A line of one byte goes out
		as one word with a byte that the engine does not use.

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
		cmp	cx, S3_EXPAND_MAX_WIDTH
		ja	software
		mov	bp, dx			; bp = lines
ifdef	S3_BPP16
		mov	dx, cs:[currentColor]
else
		mov	dl, cs:[currentColor]
endif
		;
		; The characters of a string share colour and mixes: after
		; the first one, only position, size and command change.
		;
		tst	cs:[s3CharState]
		jz	fullSetup
ifdef	S3_BPP16
		cmp	dx, cs:[s3CharColor]
else
		cmp	dl, cs:[s3CharColor]
endif
		jne	fullSetup
		call	S3EngWaitIdle
		jc	done
		push	dx
		mov	dx, S3_ADDR_CUR_X
		out	dx, ax
		mov	dx, S3_ADDR_CUR_Y
		mov	ax, bx
		out	dx, ax
		mov	dx, S3_ADDR_MULTIFUNC
		mov	ax, bp
		dec	ax			; MIN_AXIS_PCNT is index 0
		out	dx, ax
		mov	dx, S3_ADDR_MAJ_AXIS_PCNT
		mov	ax, cx
		dec	ax
		out	dx, ax
		mov	dx, S3_ADDR_GE_CMD
		mov	ax, cs:[s3ExpandCmd]
		out	dx, ax
		pop	dx
		jmp	sendData
fullSetup:
		mov	di, S3_FSS_FRGDCOL or S3_MIX_SRC
		call	S3EngExpandStart
		jc	done
ifdef	S3_BPP16
		mov	cs:[s3CharColor], dx
else
		mov	cs:[s3CharColor], dl
endif
		mov	cs:[s3CharState], 1
sendData:
		add	si, offset CD_data
		mov	dx, S3_ADDR_PIX_TRANS
		cmp	cx, 8
		jbe	oneByte
		cmp	cx, 16
		jbe	twoBytes
		cmp	cx, 24
		jbe	threeBytes
fourBytes:
		lodsw
		out	dx, ax
		lodsw
		out	dx, ax
		dec	bp
		jnz	fourBytes
		jmp	finish
threeBytes:
		lodsw
		out	dx, ax
		lodsb
		out	dx, ax
		dec	bp
		jnz	threeBytes
		jmp	finish
twoBytes:
		lodsw
		out	dx, ax
		dec	bp
		jnz	twoBytes
		jmp	finish
oneByte:
		lodsb
		out	dx, ax
		dec	bp
		jnz	oneByte
finish:
		clc				; PIX_CNTL stays: see s3CharState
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
		AccDrawChar no longer waits after each character.  So that
		CPU drawing after the string comes after the engine's, wait
		here once.  PIX_CNTL and the colour stay for the next string.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccCharsDone	proc	near
		tst	cs:[s3CharState]
		jz	done
		call	S3EngWaitIdle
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
		a pixel whose x is a multiple of 8.  Turned left by x and 7
		it starts at the left edge, and as the pattern repeats every
		8 pixels, the same byte fills both halves of every data word
		of the line.  The engine mixes as the CPU would, except
		GR_INVERT, which maps through NOTtable (s3.dox).

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccDrawSpecialRect	proc	near
		uses	ax, bx, cx, dx, si, di, bp
		.enter
		test	cs:[driverState], mask VS_DITHER
		jnz	software
		mov	si, cx			; si = mask line
		inc	dx			; dx = width
		mov	cx, dx
		mov	ax, dx
		mul	bp			; dx:ax = pixels
		tst	dx
		jnz	large
		cmp	ax, S3_ENGINE_MIN_PIXELS
		jb	software
large:
		mov	dx, cs:[curWinPage]
		tst	dx
		js	software
		call	S3GetMix		; ax = mix
		jc	software		; GR_INVERT
		push	ax
		mov	ax, di
		div	cs:[s3EngPitch]		; ax = y, dx = x
		S3ByteToPix	dx
		mov	bx, ax			; bx = y
		mov	ax, dx			; ax = x
		pop	di			; di = mix
ifdef	S3_BPP16
		mov	dx, cs:[currentColor]
else
		mov	dl, cs:[currentColor]
endif
		call	S3EngExpandStart	; cx = width, bp = lines
		jc	done
		xchg	ax, cx			; cl = x, ax = width
		andnf	cl, 7
		add	ax, 15
		shr	ax, 1
		shr	ax, 1
		shr	ax, 1
		shr	ax, 1
		mov	bx, ax			; bx = data words in a line
		mov	dx, S3_ADDR_PIX_TRANS
lineLoop:
		mov	al, cs:[maskBuffer][si]
		rol	al, cl			; bit 7 = the left edge
		mov	ah, al
		mov	di, bx
wordLoop:
		out	dx, ax
		dec	di
		jnz	wordLoop
		inc	si
		andnf	si, 7
		dec	bp
		jnz	lineLoop
		call	S3EngExpandEnd
		jmp	done
software:
		stc
done:
		.leave
		ret
AccDrawSpecialRect	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3GetMix
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Get the engine foreground mix for the current mix mode.

CALLED BY:	INTERNAL
		AccDrawSpecialRect, AccMonoScan

PASS:		cs:[modeRoutine]

RETURN:		carry clear: ax = S3_FSS_FRGDCOL or the engine mix
		carry set: the CPU must draw (GR_INVERT maps through
		NOTtable, which the engine cannot do)

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The rectangle routines take the mix from modeRoutine, which
		the XOR region code sets without currentDrawMode.  The
		bitmap code uses other mix routines, so AccMonoScan passes
		currentDrawMode to S3MixOfMode.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3GetMix	proc	near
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
		call	S3MixOfMode
done:
		.leave
		ret
S3GetMix	endp

S3MixOfMode	proc	near			; bx = MixMode
		mov	al, cs:[s3MixTable][bx]
		cmp	al, S3_MIX_SOFTWARE
		je	software
		clr	ah
		ornf	ax, S3_FSS_FRGDCOL
		clc
		ret
software:
		stc
		ret
S3MixOfMode	endp

	; the engine mix for each MixMode, as drawModeTable lists them;
	; 0: the CPU draws (GR_INVERT maps each colour through NOTtable,
	; which no engine mix can do; engine mix 0, NOT screen, is not it)
ifdef	S3_BPP16
	; GR_INVERT is NOT of the pixel in 64K colours (ModeINVERT in
	; vga16Output.asm): the engine mix 0, not the current [DS]
s3MixTable	byte	0x01, 0x07, 0x03, 0x0C, 0x00, 0x05, 0x02, 0x0B
else
	; GR_INVERT goes through NOTtable in 256 colours: the CPU does it
s3MixTable	byte	0x01, 0x07, 0x03, 0x0C, S3_MIX_SOFTWARE, 0x05, 0x02, 0x0B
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
		cmp	cx, S3_MONO_MIN_PIXELS
		jb	software
		cmp	cs:[lineMask], 0xff
		jne	software
		clr	bl			; bl = the bit number
findBit:
		shl	dh, 1
		jc	haveBit
		inc	bl
		jmp	findBit
haveBit:
		mov	ax, S3_FSS_FRGDCOL or S3_MIX_SRC or \
				(S3_MIX_SRC shl 8)
ifdef	S3_BPP16
		clr	dx				; black on white
		mov	cs:[s3ExpandBg], 0xffff
else
		mov	dx, C_BLACK or (C_WHITE shl 8)
endif
		tst	cs:[bmFilled]
		jz	haveMix
		push	bx
		mov	bl, cs:[currentDrawMode]
		clr	bh
		call	S3MixOfMode		; ax = mix
		pop	bx
		jc	software
ifdef	S3_BPP16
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
		div	cs:[s3EngPitch]		; ax = y, dx = x
		S3ByteToPix	dx
		mov	bx, ax			; bx = y
		mov	ax, dx			; ax = x
		pop	dx			; dl, dh = colours
		mov	di, bp			; di = mixes
		mov	bp, 1			; one line
		call	S3EngExpandStart
		pop	bx			; bl = the bit number
		pop	bp			; bp = the pixels
		pop	di			; di = the first pixel
		jc	done
		add	di, bp			; di = after the last pixel
ifdef	S3_BPP16
		add	di, bp			; 2 bytes a pixel
endif
		mov	cl, bl
		add	bp, 15
		shr	bp, 1
		shr	bp, 1
		shr	bp, 1
		shr	bp, 1			; bp = data words
		mov	dx, S3_ADDR_PIX_TRANS
wordLoop:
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
		call	S3EngExpandEnd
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
