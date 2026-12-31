COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
MODULE:		Accelerated video drivers
FILE:		vidcomVirtMode.asm

DESCRIPTION:
	The movable part of the virtual screen, see vidcomVirtual.asm: the
	size from the ini file, set together with the video mode.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

VidSegment	Misc

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		AccVirtSetMode
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Make the screen larger than the video mode, if the ini file
		asks for it and the card can do it.

CALLED BY:	INTERNAL
		VidSetAcc, after VidSetVESA

PASS:		ss:[modeInfo], ss:[vesaInfo] and ss:[DriverTable] for the mode

RETURN:		ss:[virtOn]
		ss:[DriverTable], ss:[modeInfo].VMI_scanSize changed

DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
virtIniCategory	char	"screen0",0
virtWidthKey	char	"virtualWidth",0
virtHeightKey	char	"virtualHeight",0

VIRT_MAX_WIDTH	=	1280			; the buffers of the driver
VIRT_MAX_HEIGHT	=	1024

AccVirtSetMode	proc	near
	uses	ax, bx, cx, dx, si, di, ds, es
	.enter

	clr	ax
	mov	ss:[virtOn], al
	mov	ss:[virtX], ax
	mov	ss:[virtY], ax

	segmov	ds, cs, cx
	mov	si, offset virtIniCategory
	mov	dx, offset virtWidthKey
	call	InitFileReadInteger
	LONG jc	done
	mov	ss:[virtWidth], ax
	mov	cx, cs
	mov	dx, offset virtHeightKey
	call	InitFileReadInteger
	LONG jc	done
	mov	ss:[virtHeight], ax

	; at least the size of the mode, and larger in one direction

	mov	bx, ss:[virtWidth]
	cmp	bx, ss:[DriverTable].VDI_pageW
	LONG jb	done
	ja	larger
	cmp	ax, ss:[DriverTable].VDI_pageH
	LONG je	done
larger:
	cmp	ax, ss:[DriverTable].VDI_pageH
	LONG jb	done
	cmp	ax, VIRT_MAX_HEIGHT
	LONG ja	done

	; only widths that every engine knows

	cmp	bx, ss:[DriverTable].VDI_pageW
	je	widthOK
	cmp	bx, 800
	je	widthOK
	cmp	bx, 1024
	je	widthOK
	cmp	bx, VIRT_MAX_WIDTH
	LONG jne done
widthOK:
	; the screen, a line for the test of the engine, and what the driver
	; needs for itself must fit into the video memory

	inc	ax
if	VIRT_PIXEL_SHIFT
	shl	bx, VIRT_PIXEL_SHIFT		; bx = bytes in a line
endif
	mul	bx				; dxax = bytes
	add	ax, VIRT_RESERVED
	adc	dx, 0
	cmp	dx, {word} ss:[vesaInfo+VESA_TOTAL_MEM]	; 64 KiB blocks
	jae	done				; also if it is not known

	call	far ptr AccVirtCheck		; makes the lines longer
	jc	done

	mov	ax, ss:[virtWidth]
	mov	ss:[DriverTable].VDI_pageW, ax
if	VIRT_PIXEL_SHIFT
	shl	ax, VIRT_PIXEL_SHIFT
endif
	mov	ss:[modeInfo].VMI_scanSize, ax
	mov	ss:[DriverTable].VDI_bpScan, ax
	mov	ax, ss:[virtHeight]
	mov	ss:[DriverTable].VDI_pageH, ax
	mov	ss:[DriverTable].VDI_displayType, VIRT_DISPLAY_TYPE
	mov	ss:[virtOn], 1
done:
	.leave
	ret
AccVirtSetMode	endp

VidEnds		Misc
