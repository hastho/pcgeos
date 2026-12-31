COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
MODULE:		S3 video driver
FILE:		s3Virtual.asm

ROUTINES:
	Name			Description
	----			-----------
	S3VirtCheck		Make the lines longer, if the chip can
	S3VirtStart		Show the part with the pointer after a mode set
	S3VirtStop		Set the start back to 0 before DOS gets the screen
	S3VirtFollow		Move the visible part after the pointer
	S3VirtShow		Program the display start address
	S3VirtSetMode		Make the screen larger than the video mode

DESCRIPTION:
	The virtual screen: GEOS draws on a screen that is larger than the
	video mode, and the monitor shows the part around the pointer.

		[screen 0]
		virtualWidth = 1024
		virtualHeight = 768

	The whole virtual screen is in video memory, with longer lines (CR13).  To the rest of the driver it is an ordinary screen:
	VDI_pageW, VDI_pageH and VMI_scanSize have its size.  VMI_Xres and
	VMI_Yres stay the size of the video mode, the visible part.  Moving
	the visible part changes the display start address only; nothing is
	drawn or copied.

	The start address counts 4 bytes.  Its bits 15-0 are CR0C and CR0D,
	17-16 are CR31 bits 5-4 and 19-18 are CR51 bits 1-0.  The later chips
	have bits 19-16 in CR69 too, and use the old bits while CR69 is 0, so
	one sequence does for all (XFree86 3.3 s3misc.c does the same).

	The line length is CR13, in units of 8 bytes.  VBE function 06h sets it
	too, but the BIOS of many cards (805, 864) does not have it.

	If anything is missing (another chip, a 911 or 924, too little memory),
	the screen has the size of the video mode.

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
		S3VirtCheck
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Make the lines of the screen longer, if this is a chip that can
		show a part of a larger screen.

CALLED BY:	EXTERNAL
		S3VirtSetMode

PASS:		cs:[virtWidth] - new line length
		cs:[modeInfo].VMI_scanSize - the length now

RETURN:		carry set if not; nothing has changed then
		cs:[virtAlign] set

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3VirtCheck	proc	far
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
S3VirtCheck	endp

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
		call	S3VirtFollow
done:
		.leave
		ret
S3VirtStart	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3VirtStop
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the display start back to 0 before DOS gets the screen.

CALLED BY:	EXTERNAL
		VidExit (through AccExitRelease), VidSuspend

PASS:		nothing

RETURN:		cs:[virtOn] = 0, until the next VidSetAcc

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Not every BIOS does this when it sets the text mode.  Those of
		the SPEA Mirage (801) and V7 Mercury (928) leave bits 19-16 of
		the start, so with the lower part of the screen visible the
		text came from the wrong place: DOS was running, but nothing
		could be read.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3VirtStop	proc	far
		uses	ax, bx, cx, dx
		.enter
		tst	cs:[virtOn]
		jz	done
		clr	ax
		mov	cs:[virtOn], al
		mov	cs:[virtX], ax
		mov	cs:[virtY], ax
		call	S3VirtShow
done:
		.leave
		ret
S3VirtStop	endp

; VidExit (vidcomInfo.asm, ifdef ACC_EXIT_RELEASE)
AccExitRelease	proc	near
		call	S3VirtStop
		ret
AccExitRelease	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3VirtFollow
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Move the visible part of the virtual screen if the pointer is
		outside it.

CALLED BY:	INTERNAL
		VidMovePtr, S3VirtStart

PASS:		cs:[cursorX], cs:[cursorY]

RETURN:		cs:[virtX], cs:[virtY]

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3VirtFollow	proc	near
		uses	ax, bx, cx, dx, si
		.enter
		tst	cs:[virtOn]
		jz	done

		mov	ax, cs:[virtX]
		mov	bx, cs:[cursorX]
		mov	cx, cs:[modeInfo].VMI_Xres
		mov	dx, cs:[DriverTable].VDI_pageW
		mov	si, cs:[virtAlign]
		call	S3VirtPlace
		push	ax

		mov	ax, cs:[virtY]
		mov	bx, cs:[cursorY]
		mov	cx, cs:[modeInfo].VMI_Yres
		mov	dx, cs:[DriverTable].VDI_pageH
		mov	si, 1
		call	S3VirtPlace
		pop	bx

		cmp	ax, cs:[virtY]
		jne	show
		cmp	bx, cs:[virtX]
		je	done
show:
		mov	cs:[virtX], bx
		mov	cs:[virtY], ax
		call	S3VirtShow
done:
		.leave
		ret
S3VirtFollow	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3VirtPlace
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find where the visible part starts, in one direction.

CALLED BY:	INTERNAL
		S3VirtFollow

PASS:		ax	- start of the visible part now
		bx	- position of the pointer
		cx	- size of the visible part
		dx	- size of the virtual screen
		si	- the start must be a multiple of this (a power of 2)

RETURN:		ax	- start with which the pointer is visible

DESTROYED:	bx, cx, dx, si

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3VirtPlace	proc	near
		tst	bx
		jns	onScreen
		clr	bx
onScreen:
		sub	dx, cx				; dx = the last start
		neg	si				; si = mask of the multiple
		cmp	bx, ax
		jae	notBefore
		mov	ax, bx				; pointer at the first pixel
		andnf	ax, si
		jmp	limit
notBefore:
		sub	bx, cx
		inc	bx				; pointer at the last pixel
		cmp	bx, ax				; signed: bx can be negative
		jle	limit
		sub	bx, si				; the next multiple
		dec	bx
		andnf	bx, si
		mov	ax, bx
limit:
		cmp	ax, dx
		jbe	done
		mov	ax, dx
done:
		ret
S3VirtPlace	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3VirtShow
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Program the display start address.

CALLED BY:	INTERNAL
		S3VirtFollow

PASS:		cs:[virtX], cs:[virtY]

RETURN:		nothing

DESTROYED:	ax, bx, cx, dx

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3VirtShow	proc	near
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
S3VirtShow	endp
