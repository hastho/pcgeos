COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
MODULE:		S3 video driver
FILE:		s3Virtual.asm

ROUTINES:
	Name			Description
	----			-----------
	AccVirtCheck		Make the lines longer, if the chip can
	S3VirtStart		Show the part with the pointer after a mode set
	AccVirtShow		Program the display start address

DESCRIPTION:
	The part of the virtual screen (vidcomVirtual.asm) that knows the S3
	chips.

	The start address counts 4 bytes.  Its bits 15-0 are CR0C and CR0D,
	17-16 are CR31 bits 5-4 and 19-18 are CR51 bits 1-0.  The later chips
	have bits 19-16 in CR69 too, and use the old bits while CR69 is 0, so
	one sequence does for all (XFree86 3.3 s3misc.c does the same).

	The line length is CR13, in units of 8 bytes.  VBE function 06h sets it
	too, but the BIOS of many cards (805, 864) does not have it.

	The 911 and 924 are not supported.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

S3CR_OFFSET		=	0x13	; line length, 8 bytes
S3CR_DISP_START		=	0x0C	; display start address, bits 15-8
S3CR_DISP_START_LO	=	0x0D	;  and bits 7-0
S3CR_EXT_SYS_2		=	0x51	; bits 1-0: display start bits 19-18
S3CR_EXT_SYS_3		=	0x69	; bits 3-0: display start bits 19-16

VIRT_ALIGN		=	8	; the visible part starts at a
					;  multiple of this many pixels
VIRT_ALIGN_DAC		=	32	; the same for chips with an external
					;  RAMDAC that takes 64 or 128 bits

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccVirtCheck
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Make the lines of the screen longer, if this is a chip that can
		show a part of a larger screen.

CALLED BY:	EXTERNAL
	
PASS:		cs:[virtWidth] - new line length
		cs:[modeInfo].VMI_scanSize - the length now

RETURN:		carry set if not; nothing has changed then
		cs:[virtAlign] set

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccVirtCheck	proc	far
		uses	ax, bx, cx, dx
		.enter
		call	S3UnlockRegs
		call	S3IdentifyChip			; bl = family
		jc	failed
		cmp	bl, S3FAM_911			; not tested to work: the
		je	failed				;  picture starts elsewhere,
							;  and the memory size is
							;  not known
		; CR13 must have the line length as the driver knows it, or
		; the BIOS uses it in another way.

		mov	al, S3CR_OFFSET
		call	S3ReadCR
		clr	ah
		shl	ax, 1
		shl	ax, 1
		shl	ax, 1
		cmp	ax, cs:[modeInfo].VMI_scanSize
		jne	failed
		mov	ax, cs:[virtWidth]
		shr	ax, 1
		shr	ax, 1
		shr	ax, 1
		mov	ah, al
		mov	al, S3CR_OFFSET
		call	S3WriteCR

		; The start address has limits with the wide RAMDACs of the
		; 928, 964 and 968; XFree86 s3misc.c lists them.  A multiple
		; of 32 pixels suits all of them.

		mov	cs:[virtAlign], VIRT_ALIGN
		cmp	bl, S3FAM_928
		je	wideDAC
		mov	al, cs:[s3IdRev2]
		andnf	al, 0xF0
		cmp	al, 0xD0			; 964
		je	wideDAC
		cmp	al, 0xE0
		jne	ok
		mov	al, cs:[s3IdChip]
		andnf	al, 0xF0
		cmp	al, 0xF0			; 968 (88F0h)
		jne	ok
wideDAC:
		mov	cs:[virtAlign], VIRT_ALIGN_DAC
ok:
		call	S3RelockRegs
		clc
done:
		.leave
		ret
failed:
		call	S3RelockRegs
		stc
		jmp	done
AccVirtCheck	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3VirtStart
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Show the part of the virtual screen that has the pointer.

CALLED BY:	EXTERNAL
		VidSetAcc, before S3Setup places the hardware pointer

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3VirtStart	proc	far
		uses	ax, dx
		.enter
		tst	cs:[virtOn]
		jz	done
		cmp	cs:[s3IdRev2], 0xC0		; 864 and later: CR69 = 0
		jb	follow				;  selects the old bits
		call	S3UnlockRegs
		mov	ax, S3CR_EXT_SYS_3
		call	S3ReadCR
		andnf	al, 0xF0
		mov	ah, al
		mov	al, S3CR_EXT_SYS_3
		call	S3WriteCR
		call	S3RelockRegs
follow:
		call	AccVirtFollow
done:
		.leave
		ret
S3VirtStart	endp

; VidExit (vidcomInfo.asm, ifdef ACC_EXIT_RELEASE)
AccExitRelease	proc	near
		call	AccVirtStop
		ret
AccExitRelease	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccVirtShow
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Program the display start address.

CALLED BY:	INTERNAL
		AccVirtFollow

PASS:		cs:[virtX], cs:[virtY]

RETURN:		nothing

DESTROYED:	ax, bx, cx, dx

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccVirtShow	proc	near
		mov	ax, cs:[virtY]
		mul	cs:[modeInfo].VMI_scanSize
		add	ax, cs:[virtX]
		adc	dx, 0
		shrdw	dxax				; count of 4 bytes
		shrdw	dxax
		mov	bx, ax				; bx = bits 15-0
		mov	cl, dl				; cl = bits 19-16

		call	S3UnlockRegs
		mov	al, S3CR_MEM_CFG		; CR31 bits 5-4
		call	S3ReadCR
		andnf	al, not 0x30
		mov	ah, cl
		andnf	ah, 0x03
		shl	ah, 1
		shl	ah, 1
		shl	ah, 1
		shl	ah, 1
		ornf	ah, al
		mov	al, S3CR_MEM_CFG
		call	S3WriteCR

		mov	al, S3CR_EXT_SYS_2		; CR51 bits 1-0; the others
		call	S3ReadCR			;  hold the memory bank
		andnf	al, not 0x03
		mov	ah, cl
		shr	ah, 1
		shr	ah, 1
		andnf	ah, 0x03
		ornf	ah, al
		mov	al, S3CR_EXT_SYS_2
		call	S3WriteCR
		call	S3RelockRegs
		mov	al, S3CR_DISP_START
		mov	dx, bx
		call	S3WriteCRWord
		ret
AccVirtShow	endp
