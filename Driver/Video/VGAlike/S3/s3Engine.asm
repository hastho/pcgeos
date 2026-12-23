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
	S3DrawOptRect		DrawOptRect through the engine
	S3BltLine		one line part of a BitBLT through the engine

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

RETURN:		cs:[s3EngineUsable] nonzero if the drawing hooks may use the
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

		clr	cs:[s3EngineUsable]
		clr	cs:[s3EngSaved]
		andnf	cs:[s3Caps], not mask S3CAP_ENGINE

		cmp	cs:[s3AccelMode], S3ACCEL_SOFTWARE
		LONG je	done

		; --- 2.  the window geometry the hooks need

		cmp	cs:[modeInfo].VMI_winGran, 64
		LONG jne done
		cmp	cs:[modeInfo].VMI_winSize, 64
		LONG jne done
		cmp	cs:[modeInfo].VMI_bitsPerPixel, 8
		LONG jne done

		; --- 3.  family and engine width

		call	S3UnlockRegs
		mov	al, S3CR_ID_REV			; CR30
		call	S3ReadCR
		mov	cs:[s3EngChipId], al
		andnf	al, 0xF0
		mov	bl, S3FAM_911
		cmp	al, 0x80
		je	haveFamily
		mov	bl, S3FAM_801
		cmp	al, 0xA0
		je	haveFamily
		mov	bl, S3FAM_928
		cmp	al, 0x90
		je	haveFamily
		cmp	al, 0xB0
		je	haveFamily
		mov	bl, S3FAM_LATER			; 864, 964, Trio
		cmp	al, 0xC0
		LONG jb	refuse				; not an S3 chip we know
		cmp	al, 0xE0
		LONG ja	refuse
haveFamily:
		mov	cs:[s3EngFamily], bl

		mov	ax, cs:[modeInfo].VMI_scanSize
		mov	cs:[s3EngPitch], ax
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
		test	cl, 0x30			; not an 8-bit engine set-up ?
		jnz	refuseFar
		andnf	cl, not 0xC1
		ornf	ah, cl
		call	S3WriteCR

		; CR50 = 0 means 1024, or 2048 when CR31 bit 1 is set

		tst	ah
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
		cmp	cs:[s3EngPitch], 1024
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
		cmp	ax, cs:[modeInfo].VMI_Yres	; no invisible line ?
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
		mov	al, S3_PROBE_COLOR1
		call	S3EngCompare
		jne	readBad
		mov	cx, 32
		mov	al, S3_PROBE_COLOR2
		call	S3EngCompare
		jne	readBad
		mov	cx, 16
		mov	al, S3_PROBE_COLOR1
		call	S3EngCompare
readBad:
		pop	ds
		jne	refuse

		ornf	cs:[s3Caps], mask S3CAP_ENGINE
		ornf	cs:[s3Status], mask S3CAP_ENGINE
		cmp	cs:[s3AccelMode], S3ACCEL_HARDWARE
		jne	relock
		mov	al, cs:[s3AccelOps]
		mov	cs:[s3EngineUsable], al
		test	al, mask S3EO_LINE
		jz	relock
		call	S3EngLineTest
		jnc	relock
		andnf	cs:[s3EngineUsable], not mask S3EO_LINE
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

SYNOPSIS:	Compare cx bytes at ds:si with al.

CALLED BY:	INTERNAL
		S3EngineSetup

PASS:		ds:si	- bytes
		cx	- count
		al	- expected value

RETURN:		ZF set if all bytes are equal to al
		si	- after the bytes

DESTROYED:	cx

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3EngCompare	proc	near
nextByte:
		cmp	ds:[si], al
		jne	done
		inc	si
		loop	nextByte
		cmp	al, al				; ZF = equal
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

		clr	cs:[s3EngineUsable]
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
		clr	cs:[s3EngineUsable]		; give up on the engine
		stc
		jmp	done
idle:
		pop	cx
		clc
done:
		.leave
		ret
S3EngWait	endp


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
		S3DrawOptRect
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Fill DrawOptRect's rectangle with the engine.

CALLED BY:	INTERNAL
		DrawOptRect (vga8Output.asm, ifdef S3_ENGINE)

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
S3DrawOptRect	proc	near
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
		mov	bx, ax				; bx = y
		mov	al, cs:[currentColor]
		clr	ah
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
S3DrawOptRect	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3BltLine
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy one clipped line part of a BitBLT with the engine.

CALLED BY:	INTERNAL
		BltSimpleLine (vga8Raster.asm, ifdef S3_ENGINE), from the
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
S3BltLine	proc	far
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
S3BltLine	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3BltRect
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy a whole BitBLT with one engine command, if the mask
		region of the window is one rectangle.

CALLED BY:	INTERNAL
		VidBitBlt (vidcomRaster.asm, ifdef S3_ENGINE), from the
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
S3BltRect	proc	far
		uses	ax, bx, cx, dx, si, di, bp
		.enter
		test	cs:[s3EngineUsable], mask S3EO_BLT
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
S3BltRect	endp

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
		mov	ax, S3_PROBE_COLOR2 shl 8	; draw the first pixel
		call	S3EngLine
		pushf
		mov	dx, S3_ADDR_MULTIFUNC	; S3EngLine left it idle
		mov	ax, S3_MF_SCISSORS_T
		out	dx, ax
		popf
		jc	done

		mov	ax, cs:[s3EngLastLine]
		mov	dx, S3_PROBE_LINE_X
		CalcScanLineSrc	ax, dx, ds	; ds:ax -> (96, L)
		mov	si, ax
		cmp	{byte} ds:[si], S3_PROBE_COLOR1
		jne	bad
		cmp	{byte} ds:[si+2], S3_PROBE_COLOR2
		jne	bad
		mov	al, ds:[si+1]
		cmp	al, S3_PROBE_COLOR2
		je	good				; the data book
		cmp	al, S3_PROBE_COLOR1
		jne	bad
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
		S3DrawLine, S3EngLineTest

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
lineColor	local	byte
lineSkip	local	byte
		.enter
		mov	ss:[lineColor], ah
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
		call	S3EngWait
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
		mov	al, ss:[lineColor]
		clr	ah
		out	dx, ax
		mov	dx, S3_ADDR_FRGD_MIX
		mov	ax, S3_FSS_FRGDCOL or S3_MIX_SRC
		out	dx, ax
		mov	dx, S3_ADDR_GE_CMD
		mov	ax, ss:[lineCmd]
		out	dx, ax
		call	S3EngWait		; carry from the engine
		jmp	done
popMajor:
		pop	ax
		stc
done:
		.leave
		ret
S3EngLine	endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3DrawLine
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Draw a whole solid 1-pixel line with the engine, if it can.

CALLED BY:	INTERNAL
		VidDrawLine and VidPolyline (vidcomLine.asm, ifdef
		S3_ENGINE), from the movable VideoLine resource, so this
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
S3DrawLine	proc	far
		uses	ax, cx, dx, si, di
		.enter
		test	cs:[s3EngineUsable], mask S3EO_LINE
		jz	software
		cmp	si, offset DrawSimpleRect	; clipped: the DDA
		jne	software
		cmp	cs:[rectRoutine], DRAW_OPT_RECT	; mask or mix mode
		jne	software
		test	cs:[driverState], mask VS_DITHER
		jnz	software
		tst	cs:[curWinPage]
		js	software
		mov	ah, cs:[currentColor]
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
S3DrawLine	endp

idata	ends
