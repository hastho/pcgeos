COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		ATI Mach32 Video Driver
FILE:		m32HW.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	M32Setup		set the Mach32 up for a new video mode
	M32Release		stop using the engine before a mode change
	M32Identify		check for a Mach32
	AccPtrShapeChanged	hardware cursor stubs: the Mach32 driver keeps
	AccPtrHwDraw		 the software pointer
	AccPtrHwErase

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial revision

DESCRIPTION:
	The Mach32 is found as ATIPROBE and XFree86 (mach32Probe) find it:
	the ATI signature in the video BIOS, 8514/A registers that keep a
	value (ERR_TERM), the ATI register ROM_ADDR_1 that keeps one, and
	READ_SRC_X, which only the Mach32 has: it reads back DESTX_DIASTP
	with 11 bits [XF].  The Mach8 has no READ_SRC_X and no 16-bit
	pixels, so it is not taken.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32Identify
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Check for an ATI Mach32.

CALLED BY:	INTERNAL
		M32Setup

PASS:		nothing

RETURN:		cs:[m32Found] nonzero if the chip is a Mach32

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Only reads and writes of registers that hold no state the
		mode needs: ERR_TERM and DESTX_DIASTP are line registers,
		and ROM_ADDR_1 gets its value back.  The engine must be
		idle for the 8514/A registers to read back.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
m32RomSignature	char	" 761295520"

M32Identify	proc	near
		uses	ax, bx, cx, dx, si, di, ds, es
		.enter
		clr	cs:[m32Found]
		mov	ax, ATI_ROM_SEGMENT
		mov	es, ax
		mov	di, ATI_ROM_SIGNATURE
		segmov	ds, cs, ax
		mov	si, offset m32RomSignature
		mov	cx, ATI_ROM_SIGNATURE_LEN
		repe	cmpsb
		jne	done

		mov	bx, 0x5A5A
		mov	dx, M32_ADDR_ERR_TERM
		call	M32TryReg
		jne	done
		mov	bx, 0x2525
		call	M32TryReg
		jne	done

		mov	dx, M32_ADDR_ROM_ADDR_1
		in	ax, dx
		mov	di, ax				; di = the old value
		mov	bx, 0x5555
		call	M32TryReg
		jne	romBack
		mov	bx, 0x2A2A
		call	M32TryReg
romBack:
		pushf
		mov	ax, di
		out	dx, ax
		popf
		jne	done

		;
		; READ_SRC_X gives DESTX_DIASTP back, 11 bits, on the
		; Mach32 only.
		;
		mov	dx, M32_ADDR_DESTX
		mov	ax, 0xAAAA
		out	dx, ax
		call	M32EngWaitIdle
		mov	dx, M32_ADDR_READ_SRC_X
		in	ax, dx
		cmp	ax, 0x02AA
		jne	done
		mov	dx, M32_ADDR_DESTX
		mov	ax, 0x5555
		out	dx, ax
		call	M32EngWaitIdle
		mov	dx, M32_ADDR_READ_SRC_X
		in	ax, dx
		cmp	ax, 0x0555
		jne	done
		mov	cs:[m32Found], 1
done:
		.leave
		ret
M32Identify	endp

	; Write bx to port dx, wait, read it back: ZF set if it kept it.
	; Destroys ax.
M32TryReg	proc	near
		mov	ax, bx
		out	dx, ax
		call	M32EngWaitIdle
		in	ax, dx
		cmp	ax, bx
		ret
M32TryReg	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32Setup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the Mach32 up for the mode that VidSetVESA has just set.

CALLED BY:	EXTERNAL
		VidSetAcc

PASS:		cs:[m32AccelMode], cs:[m32AccelOps] from the ini file

RETURN:		cs:[accEngineUsable] - what the engine may draw

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32Setup	proc	far
		clr	cs:[accEngineUsable]
		clr	cs:[accCursorUsable]
		cmp	cs:[m32AccelMode], M32ACCEL_SOFTWARE
		je	done
		call	M32Identify
		call	M32EngineSetup
done:
		ret
M32Setup	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M32Release
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Stop using the engine before a mode change.

CALLED BY:	EXTERNAL
		VidSetAcc

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M32Release	proc	far
		call	M32EngineRelease
		ret
M32Release	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPtrShapeChanged, AccPtrHwDraw, AccPtrHwErase
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The hardware cursor hooks of the pointer code, called only if
		accCursorUsable is set.  The Mach32 driver never sets it.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccPtrShapeChanged	proc	near
		ret
AccPtrShapeChanged	endp

AccPtrHwDraw	proc	near
		ret
AccPtrHwDraw	endp

AccPtrHwErase	proc	near
		ret
AccPtrHwErase	endp
