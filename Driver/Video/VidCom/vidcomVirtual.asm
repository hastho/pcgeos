COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
MODULE:		Accelerated video drivers
FILE:		vidcomVirtual.asm

ROUTINES:
	Name			Description
	----			-----------
	AccVirtStop		Set the start back to 0 before DOS gets the screen
	AccVirtFollow		Move the visible part after the pointer
	AccVirtPlace		Find where the visible part starts

DESCRIPTION:
	The virtual screen: GEOS draws on a screen that is larger than the
	video mode, and the monitor shows the part around the pointer.

		[screen 0]
		virtualWidth = 1024
		virtualHeight = 768

	The whole virtual screen is in video memory, with longer lines.  To
	the rest of the driver it is an ordinary screen: VDI_pageW, VDI_pageH
	and VMI_scanSize have its size.  VMI_Xres and VMI_Yres stay the size
	of the video mode, the visible part.  Moving the visible part changes
	the display start address only; nothing is drawn or copied.

	This file and vidcomVirtMode.asm are shared by the drivers that define
	ACC_VIRTUAL.  A driver adds the part that knows the chip:

		AccVirtCheck	make the lines longer, if the chip can
		AccVirtShow	program the display start address

	and the constants VIRT_PIXEL_SHIFT (bytes = pixels shl it) and
	VIRT_RESERVED (bytes of video memory it needs besides the screen).

	If anything is missing (another chip, too little memory), the screen
	has the size of the video mode.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccVirtStop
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
AccVirtStop	proc	far
		uses	ax, bx, cx, dx
		.enter
		tst	cs:[virtOn]
		jz	done
		clr	ax
		mov	cs:[virtOn], al
		mov	cs:[virtX], ax
		mov	cs:[virtY], ax
		call	AccVirtShow
done:
		.leave
		ret
AccVirtStop	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccVirtFollow
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Move the visible part of the virtual screen if the pointer is
		outside it.

CALLED BY:	INTERNAL
		VidMovePtr, VidSetAcc through the chip part

PASS:		cs:[cursorX], cs:[cursorY]

RETURN:		cs:[virtX], cs:[virtY]

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccVirtFollow	proc	near
		uses	ax, bx, cx, dx, si
		.enter
		tst	cs:[virtOn]
		jz	done

		mov	ax, cs:[virtX]
		mov	bx, cs:[cursorX]
		mov	cx, cs:[modeInfo].VMI_Xres
		mov	dx, cs:[DriverTable].VDI_pageW
		mov	si, cs:[virtAlign]
		call	AccVirtPlace
		push	ax

		mov	ax, cs:[virtY]
		mov	bx, cs:[cursorY]
		mov	cx, cs:[modeInfo].VMI_Yres
		mov	dx, cs:[DriverTable].VDI_pageH
		mov	si, 1
		call	AccVirtPlace
		pop	bx

		cmp	ax, cs:[virtY]
		jne	show
		cmp	bx, cs:[virtX]
		je	done
show:
		mov	cs:[virtX], bx
		mov	cs:[virtY], ax
		call	AccVirtShow
done:
		.leave
		ret
AccVirtFollow	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccVirtPlace
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find where the visible part starts, in one direction.

CALLED BY:	INTERNAL
		AccVirtFollow

PASS:		ax	- start of the visible part now
		bx	- position of the pointer
		cx	- size of the visible part
		dx	- size of the virtual screen
		si	- the start must be a multiple of this (a power of 2)

RETURN:		ax	- start with which the pointer is visible

DESTROYED:	bx, cx, dx, si

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
AccVirtPlace	proc	near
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
AccVirtPlace	endp
