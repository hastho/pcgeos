COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		Tseng ET4000/W32 Video Driver
FILE:		w32HW.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	W32Setup		set the W32 up for a new video mode
	W32Release		stop using the engine before a mode change
	W32Identify		find the ET4000/W32 and its type
	W32OpenRegs		switch the memory-mapped registers on
	W32CloseRegs		put CRTC 36h back
	AccPtrShapeChanged	hardware cursor stubs: the W32 driver keeps
	AccPtrHwDraw		 the software pointer
	AccPtrHwErase

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial revision

DESCRIPTION:
	The W32 engine registers are reached only through memory.  Without
	a linear frame buffer, which a real mode driver cannot use, they
	are at BFF00, with the three MMU apertures at B8000-BDFFF: CRTC 36h
	bit 3 switches them on while GR06 maps 64 KiB at A0000 [XF, 86].
	The VESA BIOSes of the 86Box cards already set bit 3 in their
	VESA modes [WP]; the driver sets it when it is clear and puts it
	back before the next mode set.

	The chip is found as XFree86 finds it: the ET4000 key, a writable
	CRTC 33h, a writable segment register 3CBh, then the type from
	IMA port 217Ah index ECh.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32Unlock
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find the CRTC port and give the ET4000 key, which opens the
		extended registers.

CALLED BY:	INTERNAL
		W32Identify, W32OpenRegs

PASS:		nothing

RETURN:		dx, cs:[w32Crtc] - CRTC index port

DESTROYED:	al

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32Unlock	proc	near
		mov	dx, 0x3CC			; miscellaneous output
		in	al, dx
		mov	dx, 0x3B4
		test	al, 1
		jz	havePort
		mov	dx, 0x3D4
havePort:
		mov	cs:[w32Crtc], dx
		push	dx
		mov	al, W32_KEY_VALUE
		mov	dx, W32_KEY_PORT
		out	dx, al
		pop	dx
		push	dx
		add	dx, W32_MODE_PORT - 0x3D4	; 3D8h or 3B8h
		mov	al, W32_MODE_KEY
		out	dx, al
		pop	dx
		ret
W32Unlock	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32Identify
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find an ET4000/W32 and its type.

CALLED BY:	INTERNAL
		W32Setup

PASS:		nothing

RETURN:		carry set if there is no W32
		cs:[w32Type], cs:[w32IsW32p]

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Each test register gets its old value back [XF ET4000Probe].

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32Identify	proc	near
		uses	ax, bx, dx
		.enter
		mov	cs:[w32Type], 0xff
		clr	cs:[w32IsW32p]
		call	W32Unlock
		;
		; CRTC 33h must be writable: an ET4000
		;
		mov	al, CRTC_EXT_TEST
		out	dx, al
		inc	dx
		in	al, dx
		mov	ah, al				; ah = old value
		xor	al, 0x0F
		out	dx, al
		in	al, dx
		mov	bl, ah
		xor	bl, 0x0F
		xchg	al, ah
		out	dx, al				; the old value back
		cmp	ah, bl
		jne	notFound
		;
		; 3CBh must be writable: a W32
		;
		mov	dx, W32_SEGMENT_HIGH
		in	al, dx
		mov	ah, al
		mov	al, 0x33
		out	dx, al
		in	al, dx
		xchg	al, ah
		out	dx, al
		cmp	ah, 0x33
		jne	notFound
		;
		; the type
		;
		mov	dx, W32_IMA_INDEX
		mov	al, W32_IMA_TYPE
		out	dx, al
		inc	dx
		in	al, dx
		shr	al, 1
		shr	al, 1
		shr	al, 1
		shr	al, 1
		mov	cs:[w32Type], al
		cmp	al, W32_TYPE_W32P_B
		je	w32p
		cmp	al, W32_TYPE_W32P_C
		je	w32p
		cmp	al, W32_TYPE_W32P_D
		jne	found
w32p:
		mov	cs:[w32IsW32p], 1
found:
		clc
		jmp	done
notFound:
		stc
done:
		.leave
		ret
W32Identify	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32OpenRegs
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Switch the MMU apertures and the engine registers on.

CALLED BY:	INTERNAL
		W32Setup

PASS:		the VESA mode set

RETURN:		carry set if the registers cannot be reached: GR06 does not
		map 64 KiB at A0000

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32OpenRegs	proc	near
		uses	ax, dx
		.enter
		clr	cs:[w32MmuSet]
		mov	dx, GC_INDEX
		mov	al, GC_MISC
		out	dx, al
		inc	dx
		in	al, dx
		andnf	al, GC_MISC_MAP_MASK
		cmp	al, GC_MISC_MAP_64K
		jne	fail
		call	W32Unlock
		mov	al, CRTC_VSCONF1
		out	dx, al
		inc	dx
		in	al, dx
		test	al, VSCONF1_MMU
		jnz	open				; the BIOS set it
		ornf	al, VSCONF1_MMU
		out	dx, al
		mov	cs:[w32MmuSet], 1
open:
		clc
		jmp	done
fail:
		stc
done:
		.leave
		ret
W32OpenRegs	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32CloseRegs
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Clear CRTC 36h bit 3 again if the driver set it.

CALLED BY:	INTERNAL
		W32Setup, W32Release

PASS:		cs:[w32MmuSet]

RETURN:		nothing

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32CloseRegs	proc	near
		uses	ax, dx
		.enter
		tst	cs:[w32MmuSet]
		jz	done
		clr	cs:[w32MmuSet]
		mov	dx, cs:[w32Crtc]
		mov	al, CRTC_VSCONF1
		out	dx, al
		inc	dx
		in	al, dx
		andnf	al, not VSCONF1_MMU
		out	dx, al
done:
		.leave
		ret
W32CloseRegs	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32Setup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the W32 up for the mode that VidSetVESA has just set.

CALLED BY:	EXTERNAL
		VidSetAcc

PASS:		cs:[w32AccelMode], cs:[w32AccelOps] from the ini file

RETURN:		cs:[accEngineUsable] - what the engine may draw

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32Setup	proc	far
		clr	cs:[accEngineUsable]
		clr	cs:[accCursorUsable]
		cmp	cs:[w32AccelMode], W32ACCEL_SOFTWARE
		je	done
		call	W32Identify
		jc	done
		call	W32OpenRegs
		jc	done
		call	W32EngineSetup
		tst	cs:[accEngineUsable]
		jnz	done
		call	W32CloseRegs			; no engine: CRTC 36h back
done:
		ret
W32Setup	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		W32Release
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Stop using the engine before a mode change.

CALLED BY:	EXTERNAL
		VidSetAcc

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		At exit the BIOS text mode sets CRTC 36h itself.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
W32Release	proc	far
		tst	cs:[accEngineUsable]
		jz	close
		call	W32EngWaitIdle
		clr	cs:[accEngineUsable]
close:
		call	W32CloseRegs
		ret
W32Release	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPtrShapeChanged, AccPtrHwDraw, AccPtrHwErase
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The hardware cursor layer that the pointer code calls when
		accCursorUsable is set.  The W32 driver never sets it.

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
