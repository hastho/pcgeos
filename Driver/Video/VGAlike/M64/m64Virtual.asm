COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
MODULE:		ATI Mach64 video driver
FILE:		m64Virtual.asm

ROUTINES:
	Name			Description
	----			-----------
	AccVirtCheck		Make the lines longer, if the chip can
	M64VirtStart		Show the part with the pointer after a mode set
	AccVirtShow		Program the display start address

DESCRIPTION:
	The part of the virtual screen (vidcomVirtual.asm) that knows the
	Mach64, in 256 and 64K colors.

	One register does it all: CRTC_OFF_PITCH has the line length in bits
	31-22, in units of 8 pixels, and the start in bits 19-0, in units of 8
	bytes [XF mach64AdjustFrame].  In the multiplexed modes of an external
	RAMDAC the line length counts 16 pixels [XF mach64init.c].  The
	register is written through I/O, so this does not need the register
	window of the engine.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

.386

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccVirtCheck
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Make the lines of the screen longer, if this is a chip that can
		show a part of a larger screen.

CALLED BY:	EXTERNAL
		AccVirtSetMode

PASS:		cs:[virtWidth] - new line length, pixels
		cs:[modeInfo].VMI_scanSize - the length now, bytes

RETURN:		carry set if not; nothing has changed then
		cs:[virtAlign] set

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccVirtCheck	proc	far
		uses	eax, bx, cx, dx
		.enter
		call	M64Identify
		jc	done
		;
		; The BIOS must have set the mode with the registers of the
		; Mach64; those of the VGA would not see a change.
		;
		mov	ax, M64_SIO_CRTC_GEN_CNTL or (M64_BIO_CRTC_GEN_CNTL shl 8)
		call	M64PortOf
		InEAX
		shr	eax, 16
		test	ax, M64_CRTC_EXT_DISP_EN
		jz	failed
		;
		; The line length now tells the unit: 8 pixels, or 16.
		;
		mov	ax, M64_SIO_CRTC_OFF_PITCH or (M64_BIO_CRTC_OFF_PITCH shl 8)
		call	M64PortOf
		InEAX
		shr	eax, 22
		mov	bx, cs:[modeInfo].VMI_scanSize
		M64ByteToPix	bx			; bx = pixels in a line
		mov	cl, 3
		shr	bx, 3
		cmp	ax, bx
		je	haveUnit
		inc	cl
		shr	bx, 1
		cmp	ax, bx
		jne	failed
haveUnit:
		mov	ax, 1
		shl	ax, cl
		mov	cs:[virtAlign], ax		; whole units of 8 bytes
		mov	ax, cs:[virtWidth]
		shr	ax, cl
		shl	eax, 22				; start = 0
		OutEAX
		clc
done:
		.leave
		ret
failed:
		stc
		jmp	done
AccVirtCheck	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		M64VirtStart
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Show the part of the virtual screen that has the pointer.

CALLED BY:	EXTERNAL
		VidSetAcc, before M64Setup places the hardware pointer

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
M64VirtStart	proc	far
		call	AccVirtFollow
		ret
M64VirtStart	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccVirtShow
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Program the display start address.

CALLED BY:	INTERNAL
		AccVirtFollow, AccVirtStop

PASS:		cs:[virtX], cs:[virtY]

RETURN:		nothing

DESTROYED:	ax, bx, cx, dx

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccVirtShow	proc	near
		push	eax
		push	ebx
		mov	ax, cs:[virtY]
		mul	cs:[modeInfo].VMI_scanSize	; dx:ax = bytes
		mov	bx, cs:[virtX]
		M64PixToByte	bx
		add	bx, ax
		adc	dx, 0
		xchg	ax, bx
		mov	bx, dx
		shl	ebx, 16
		mov	bx, ax
		shr	ebx, 3				; units of 8 bytes
		mov	ax, M64_SIO_CRTC_OFF_PITCH or (M64_BIO_CRTC_OFF_PITCH shl 8)
		call	M64PortOf
		InEAX
		and	eax, 0xFFF00000			; keep the line length
		or	eax, ebx
		OutEAX
		pop	ebx
		pop	eax
		ret
AccVirtShow	endp

.186
