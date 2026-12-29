COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		ATI Mach64 Video Driver
FILE:		m64HW.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	M64Setup		set the Mach64 up for a new video mode
	M64Release		give the register window back before a mode
				change and at exit
	M64Identify		find the Mach64 and its I/O registers
	AccPtrShapeChanged	hardware cursor stubs: the Mach64 driver keeps
	AccPtrHwDraw		 the VGA8 software pointer
	AccPtrHwErase

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial revision

DESCRIPTION:
	The Mach64 has two kinds of registers.  A few, such as CONFIG_CNTL,
	are reached through I/O ports; the draw engine registers are reached
	only through memory.  Without a linear aperture, which a real mode
	driver cannot use, the memory registers are in the last KiB of the
	VGA aperture: CONFIG_CNTL bit 2 switches them on, and GR06 has to map
	128 KiB at A0000h [XL Table 2-9].  The driver does both after each
	mode set and puts the old values back before the next mode set and
	at exit.

	The I/O registers are found as XFree86 and ATIPROBE find them:
	the I/O BAR of a PCI card (block I/O), or one of the three sparse
	I/O bases of ISA and VLB cards; SCRATCH_REG0 must keep two test
	patterns [XF].

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

.386

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64PortOf
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Get the port of a Mach64 I/O register.

CALLED BY:	INTERNAL

PASS:		al	- sparse index
		ah	- block I/O byte offset
		cs:[m64IoBase], cs:[m64BlockIO]

RETURN:		dx	- the port

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64PortOf	proc	near
		push	ax
		tst	cs:[m64BlockIO]
		jz	sparse
		mov	al, ah
		clr	ah
		jmp	addBase
sparse:
		clr	ah
		shl	ax, 10
addBase:
		add	ax, cs:[m64IoBase]
		mov	dx, ax
		pop	ax
		ret
M64PortOf	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64TryBase
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Check for a Mach64 at an I/O base.

CALLED BY:	INTERNAL
		M64Identify

PASS:		cs:[m64IoBase], cs:[m64BlockIO] - the base to try

RETURN:		carry clear if SCRATCH_REG0 keeps 55555555h and AAAAAAAAh

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64TryBase	proc	near
		push	eax
		push	ebx
		push	dx
		mov	ax, M64_SIO_SCRATCH_REG0 or (M64_BIO_SCRATCH_REG0 shl 8)
		call	M64PortOf
		InEAX
		mov	ebx, eax			; the old value
		mov	eax, 0x55555555
		OutEAX
		InEAX
		cmp	eax, 0x55555555
		jne	bad
		mov	eax, 0xAAAAAAAA
		OutEAX
		InEAX
		cmp	eax, 0xAAAAAAAA
		jne	bad
		mov	eax, ebx
		OutEAX
		clc
		jmp	done
bad:
		mov	eax, ebx
		OutEAX
		stc
done:
		pop	dx
		pop	ebx
		pop	eax
		ret
M64TryBase	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64Identify
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find the Mach64 I/O registers, once.

CALLED BY:	INTERNAL
		M64Setup

PASS:		nothing

RETURN:		carry clear if a Mach64 answered: cs:[m64IoBase],
		cs:[m64BlockIO] and cs:[m64ChipId] set

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The PCI BIOS (INT 1Ah B101h, B109h) gives the I/O BAR of the
		first ATI display device on bus 0.  Then the sparse bases.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64Identify	proc	near
		uses	ax, bx, cx, dx, si, di
		.enter
		tst	cs:[m64Found]
		LONG jnz found
		;
		; PCI: a BIOS that answers B101h with "PC" in dx
		;
		mov	ax, 0xB101
		clr	di
		push	bp
		int	0x1A
		pop	bp
		jc	sparseBases
		tst	ah
		jnz	sparseBases
		cmp	dx, 0x4350
		jne	sparseBases
		clr	bx				; bh = bus 0, bl = devfn
nextDevice:
		mov	ax, 0xB109
		clr	di				; vendor
		push	bp
		int	0x1A
		pop	bp
		cmp	cx, 0x1002
		jne	notAti
		mov	ax, 0xB109
		mov	di, 0x0A			; class, subclass
		push	bp
		int	0x1A
		pop	bp
		cmp	ch, 3				; display controller
		jne	notAti
		mov	ax, 0xB109
		mov	di, 0x14			; BAR1: the I/O registers
		push	bp
		int	0x1A
		pop	bp
		test	cl, 1
		jz	notAti
		andnf	cx, 0xFFFC
		mov	cs:[m64IoBase], cx
		mov	cs:[m64BlockIO], 1
		call	M64TryBase
		jnc	haveBase
notAti:
		add	bl, 8				; the next device
		jnz	nextDevice
sparseBases:
		mov	cs:[m64BlockIO], 0
		mov	si, offset m64SparseBases
nextBase:
		mov	ax, cs:[si]
		tst	ax
		jz	notFound
		mov	cs:[m64IoBase], ax
		call	M64TryBase
		jnc	haveBase
		inc	si
		inc	si
		jmp	nextBase
notFound:
		stc
		jmp	done
haveBase:
		mov	ax, M64_SIO_CONFIG_CHIP_ID or (M64_BIO_CONFIG_CHIP_ID shl 8)
		call	M64PortOf
		in	ax, dx
		mov	cs:[m64ChipId], ax
		mov	cs:[m64Found], 1
found:
		clc
done:
		.leave
		ret
M64Identify	endp

m64SparseBases	word	0x2EC, 0x1CC, 0x1C8, 0

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64OpenRegs
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Switch on the register window at B000:FC00 and check it.

CALLED BY:	INTERNAL
		M64Setup

PASS:		a Mach64 found (M64Identify)

RETURN:		carry clear if CONFIG_CHIP_ID reads the same through the
		window as through I/O; the old CONFIG_CNTL and GR06 saved

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64OpenRegs	proc	near
		uses	ax, dx, es
		.enter
		mov	ax, M64_SIO_CONFIG_CNTL or (M64_BIO_CONFIG_CNTL shl 8)
		call	M64PortOf
		in	ax, dx
		mov	cs:[m64CfgCntl], ax
		ornf	ax, CFG_MEM_VGA_AP_EN
		out	dx, ax				; the low word: bits 15-0
		mov	dx, GC_INDEX
		mov	al, GC_MISC
		out	dx, al
		inc	dx
		in	al, dx
		mov	cs:[m64Gr06], al
		andnf	al, not GC_MISC_MAP_MASK	; 128 KiB at A0000h
		out	dx, al
		mov	cs:[m64CfgSaved], 1
		mov	ax, M64_REG_SEGMENT
		mov	es, ax
		mov	ax, es:[M64_REG_BASE + M64R_CONFIG_CHIP_ID]
		cmp	ax, cs:[m64ChipId]
		je	done				; (carry clear)
		call	M64CloseRegs
		stc
done:
		.leave
		ret
M64OpenRegs	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64CloseRegs
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Put CONFIG_CNTL and GR06 back as they were.

CALLED BY:	INTERNAL
		M64OpenRegs, M64Release

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64CloseRegs	proc	near
		uses	ax, dx
		.enter
		tst	cs:[m64CfgSaved]
		jz	done
		clr	cs:[m64CfgSaved]
		mov	ax, M64_SIO_CONFIG_CNTL or (M64_BIO_CONFIG_CNTL shl 8)
		call	M64PortOf
		mov	ax, cs:[m64CfgCntl]
		out	dx, ax
		mov	dx, GC_INDEX
		mov	al, GC_MISC
		out	dx, al
		inc	dx
		mov	al, cs:[m64Gr06]
		out	dx, al
done:
		.leave
		ret
M64CloseRegs	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64Setup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the Mach64 up for the mode that VidSetVESA has just set.

CALLED BY:	EXTERNAL
		VidSetAcc

PASS:		cs:[m64AccelMode], cs:[m64AccelOps] from the ini file

RETURN:		cs:[accEngineUsable] - what the engine may draw

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64Setup	proc	far
		clr	cs:[accEngineUsable]
		clr	cs:[accCursorUsable]
		cmp	cs:[m64AccelMode], M64ACCEL_SOFTWARE
		je	done
		call	M64Identify
		jc	done
		call	M64OpenRegs
		jc	done
		call	M64EngineSetup
		tst	cs:[accEngineUsable]
		jnz	done
		call	M64CloseRegs			; no engine: no window
done:
		ret
M64Setup	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64Release
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Stop using the engine and close the register window, before
		a mode change and at exit.

CALLED BY:	EXTERNAL
		VidSetAcc, VidExit (AccExitHook)

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64Release	proc	far
		tst	cs:[accEngineUsable]
		jz	close
		call	M64EngWaitIdle
		clr	cs:[accEngineUsable]
close:
		call	M64CloseRegs
		ret
M64Release	endp

; VidExit (vidcomInfo.asm, ifdef ACC_EXIT_RELEASE): before the BIOS
; sets the text mode again
AccExitRelease	proc	near
		call	M64Release
		ret
AccExitRelease	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccPtrShapeChanged, AccPtrHwDraw, AccPtrHwErase
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The hardware cursor layer that vga8Pointer.asm calls when
		accCursorUsable is set.  The Mach64 driver never sets it.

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

.186
