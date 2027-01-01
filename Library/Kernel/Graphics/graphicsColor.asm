COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) GeoWorks 1989 -- All Rights Reserved


PROJECT:	PC GEOS
MODULE:		KernelGraphics
FILE:		Graphics/graphicsColor.asm

AUTHOR:		Jim DeFrisco

ROUTINES:
	Name			Description
	----			-----------
    GLB GrMapColorIndex		Map an index to its RGB equivalent
    GLB GrMapColorRGB		Map an RGB color to an index
    INT EnterColor		Common entry routine for color palette
				functions
    INT ExitColor		Common exit routine for color palette
				functions
    GLB GrCreatePalette		Create a color mapping table and associate
				it with the current window.	Initialize
				the table entries to the default palette
				for the device.
    GLB GrDestroyPalette	Free any custom palette associated with the
				current window
    GLB GrSetPalette		Set one or more palette entries
    GLB GrGetPalette		Get the current palette
    GLB GrSetPaletteEntry	Set one entry in the current palette
    INT MapRGBScanToDefaultIndex Map a row of RGB values to the default
				palette

    INT MapRGBtoIndex		Take an RGB value and a palette, return a
				closest RGB and a color table index

REVISION HISTORY:
	Name	Date	Description
	----	----	-----------
	jad	12/88	initial version

DESCRIPTION:
	This file contains the application interface for all color
	palette setting and query routines.

	$Id: graphicsColor.asm,v 1.1 97/04/05 01:12:34 newdeal Exp $

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

kcode	segment

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		GrMapColorIndex
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Map an index to its RGB equivalent

CALLED BY:	GLOBAL

PASS:		di	- gstate
			- or di = 0 to get default mapping
		ah	- color index

RETURN:		al	- R component
		bl	- G component
		bh	- B component

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		If (there is a custom palette defined)
		    look up the RGB value in the custom palette;
		else (if the video device is color)
		    query the video driver for the mapping

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		none

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Jim	12/89		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

GrMapColorIndex	proc	far
		uses	ds, es, si, dx
		.enter

		; use common palette entry routine, to lock palette..etc

		call	EnterColor		; 
		push	es			; save window 

		jc	defaultMap		; do default for gstrings
		tst	di			; just call default driver if
		jz	defaultMap		;  want default values
		tst	dx			; if no custom palette
		jz	defaultMap
		mov	si, dx			; es:si -> palette data
haveMapPointer:
		mov	bl, ah
		clr	bh
		mov	dx, bx
		shl	bx, 1
		add	bx, dx			; es:[si][bx] -> pal entry
		mov	al, es:[si][bx].RGB_red	; get red value
		mov	bx, {word} es:[si][bx].RGB_green

		pop	es
		call	ExitColor		; unlock blocks, etc.

		.leave
		ret

		; get defaults
defaultMap:
		LoadVarSeg	es
		mov	si, offset idata:defaultPalette
		jmp	haveMapPointer

GrMapColorIndex	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		GrMapColorRGB
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Map an RGB color to an index

CALLED BY:	GLOBAL

PASS:		di	- gstate
			- or di=0 to get default mapping
		al	- R component
		bl	- G component
		bh	- B component

RETURN:		ah	- index
		al	- R component of closest fit
		bl	- G component of closest fit
		bh	- B component of closest fit

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		If (there is a custom palette defined)
		    do a closest fit for the RGB values stored in the palette
		    return the index that corresponds to the closest value
		else (if the video device is color)
		    query the video driver for the mapping

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		none

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Jim	12/89		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

GrMapColorRGB	proc	far
		uses	ds,es,si,cx
		.enter

		; check for default mapping


		; common entry routine

		call	EnterColor		; get everything setup
		push	ds			; save gstate segment

		jc	useDefault
		tst	di			; check for default 
		jz	useDefault
		tst	dx
		jz	useDefault
		segmov	ds, es
		mov	si, dx			; ds:si -> palette data
havePointer:
		mov	ch, 0xff		; check 'em all
		call	MapRGBtoIndex

		pop	ds
		call	ExitColor		; cleanup before we go

		.leave
		ret

		; query default driver for mapping
		; call driver to get #colors
useDefault:
		LoadVarSeg	ds
		mov	si, offset idata:defaultPalette
		jmp	havePointer
GrMapColorRGB	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		EnterColor
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Common entry routine for color palette functions

CALLED BY:	GLOBAL

PASS:		di	- handle to gstate

RETURN:		carry	- set if passed di = gstring handle, else clear
		
		if normal GState:
		carry 	- clear
		zero	- clear
		dx	- offset in window struct to palette, or 
			- set to 0 if using default palette
		ds	- gstate segment (locked)
		es	- window segment (locked and owned)

		if GString:
		carry	- set
		zero	- set
		dx	- set to 0
		ds	- gstate segment (locked)

		if Path:
		carry	- set
		zero	- clear
		dx	- set to 0
		ds	- gstate segment (locked)

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		if (di = gstring handle)
		   return carry set
		else
		    lock the gstate and associated window;
		    get palette handle from window;
		    if (palette handle == 0)
			return carry clear and dx = 0
		    else
			lock palette block;
			return carry clear and dx = palette segment,
						
KNOWN BUGS/SIDE EFFECTS/IDEAS:
		none

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Jim	12/89		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
		
EnterColor	proc	far
		uses	ax,bx
		.enter

		; lock the gstate

		tst	di			; check for NULL gstate
		jz	done			; treat them the same
		mov	bx, di
		call	NearLockDS		; ds <- seg addr of GState

		; check for a gstring

		clr	dx			; assume no palette
		tst	ds:[GS_gstring]		; check for non-zero handle
		jnz	doGString

		mov	bx, ds:[GS_window]	; get associated window
		tst	bx
		jz	doneOK
		call	NearPLockES		; lock/own the window

		; deal with the palette, if there is one

		mov	bx, es:[W_palette]	; get palette handle
		mov	dx, bx
		tst	dx			; check for null handle
		jz	doneOK
		mov	dx, es:[bx]		; es:dx -> palette
doneOK:
		xor	ax, ax			; clear the zero & carry flags
done:
		.leave
		ret

		; passed handle is to a gstring, don't do anything
doGString:
		test	ds:[GS_pathFlags], mask PF_DEFINING_PATH
		stc				; still have a GString or Path!
		jmp	done

EnterColor	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		ExitColor
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Common exit routine for color palette functions

CALLED BY:	GLOBAL

PASS:		di	- GState handle, or zero
		es	- window segment (locked and owned)
		ds	- gstate segment

RETURN:		nothing

DESTROYED:	ax

PSEUDO CODE/STRATEGY:
		if (custom palette)
		    unlock palette block;
		get window handle from LMemBlockHeader in window;
		unlockV window;
		unlock gstate;

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		none

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Jim	12/89		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
		
ExitColor	proc	far
		uses	bx
		.enter

		; check for null gstate handle (some color funcs support this)

		tst	di			; if NULL, just exit
		jz	exit

		; if this is a gstring, just unlock the gstate

		tst	ds:[GS_gstring]		; check for null handle
		jnz	unlockGS

		; first unlock palette block, if necc.

		tst	ds:[GS_window]		; if zero...
		jz	unlockGS		;  just unlock the GState

		; now unlockV the window structure, unlock the gstate

		mov	bx, es:[W_header].LMBH_handle ; get block handle
		call	NearUnlockV		; release window
unlockGS:
		mov	bx, di			; bx = gstate handle
		call	NearUnlock		; unlock the gstate
exit:
		.leave
		ret

ExitColor	endp

kcode	ends


GraphicsPalette	segment	resource


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		GrCreatePalette
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Create a color mapping table and associate it with the
		current window.  Initialize the table entries to the default
		palette for the device.

CALLED BY:	GLOBAL

PASS:		di	- gstate

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		This function allocates a 256-entry table and associates
		it with the window.  (It becomes a chunk in the window 
		structure).

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		none

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Jim	12/89		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

GrCreatePalette	proc	far
		uses	ds,es,dx,si,bp,ax,bx,cx
		.enter

		; use common routine to get pointer to window

		call	EnterColor		; es -> window
		jc	handleGString		; do the gstring thing

		; if there is already a palette, don't do another

		tst	dx			; should be zero
		jnz	exit			;  if not, then leave

		; use size of palette to calc size of block needed

		push	ds			; save GState segment
		segmov	ds, es, cx
		mov	cx, 256*3		; #bytes we need
		clr	al			; no flags
		call	LMemAlloc
		pop	ds
		jc	exit			; bug out on error

		; store handle and init values to default palette

		push	di
		mov	es:[W_palette], ax	; store chunk handle here
		mov	di, ax
		mov	di, es:[di]		; es:di -> buffer
		push	ds
		LoadVarSeg ds
		mov	si, offset idata:defaultPalette ; ds:si -> Palette
		mov	cx, (256*3)/2		; #words to copy
		rep	movsw
		pop	ds			; restore GState 
		pop	di
exit:
		call	ExitColor

		.leave
		ret

		; handle writing to a graphics string
handleGString:
		jnz	exit			; if Path, do nothing
		push	di
		mov	di, ds:[GS_gstring]	; get gstring block handle
		mov	al, GR_CREATE_PALETTE	; load up code
		clr	cl			; no data to write
		mov	ch, GSSC_FLUSH
		call	GSStoreBytes		; use fast routine
		pop	di
		jmp	exit			; just exit for now
GrCreatePalette	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		GrDestroyPalette
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Free any custom palette associated with the current window

CALLED BY:	GLOBAL

PASS:		di	- gstate

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		if (custom palette is defined for window)
		   free block;
		   unlock all palette entries in driver;
		   dis-associate color table with window;

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		none

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Jim	12/89		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

GrDestroyPalette proc	far
		uses	ds,es,dx,di,ax,bx
		.enter

		; lock the window to get the palette handle

		call	EnterColor		; get everything set up
		jc	handleGString		; do the string thing

		; if there wasn't a palette alloc'd, exit

		tst	dx
		jz	exit

		; everything kosher, free the palette

		clr	ax
		xchg	ax, es:[W_palette]	; get palette handle, set to 0
		push	ds
		segmov	ds, es
		call	LMemFree
		pop	ds
exit:
		call	ExitColor		; cleanup and exit

		.leave
		ret

		; handle writing to a gstring
handleGString:
		jnz	exit			; if a Path, do nothing
		push	di
		mov	di, ds:[GS_gstring]
		mov	al, GR_DESTROY_PALETTE	; load up code
		clr	cl			; no data to write
		mov	ch, GSSC_FLUSH
		call	GSStoreBytes		; use fast routine
		pop	di
		jmp	exit			; just exit for now
GrDestroyPalette endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		GrSetPalette
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set one or more palette entries

CALLED BY:	GLOBAL

PASS:		di	- gstate
		al	- palette entry to start at
		cx	- number of entries to set
		dx:si	- pointer to buffer of cx entries, each of type
			  RGBValue
RETURN:		nothing
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		none

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Jim	12/89		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
if	FULL_EXECUTE_IN_PLACE	

CopyStackCodeXIP	segment resource
GrSetPalette	proc	far
	;
	; Compute size of data at DX:SI.  (RGBValue is 3 bytes.)
	;		
		push	ax		
		mov	ax, cx
		shl	ax, 1				; (#entries x 2)
		add	ax, cx				; + #entries = #bytes
		mov	ss:[TPD_callVector].segment, ax
		pop	ax
		
		mov	ss:[TPD_dataBX], handle GrSetPaletteReal
		mov	ss:[TPD_dataAX], offset GrSetPaletteReal
		GOTO	SysCallMovableXIPWithDXSIBlock
GrSetPalette	endp
CopyStackCodeXIP	ends

else

GrSetPalette	proc	far
	FALL_THRU	GrSetPaletteReal
GrSetPalette	endp

endif



GrSetPaletteReal	proc	far
		uses	ds,es,dx,si,di,cx,bx,ax
		.enter

		; get into the color mood

		mov	bx, dx			; save pointer to data
		call	EnterColor		; lock the things we need
		jc	handleGString		; handle writing to gstring

		; check for valid palette, quit if non

		tst	dx			; check palette handle
		jz	exit			;  no palette, quit

		; setting new values, loop through provided list

		push	ds, di			; save GState
		mov	ds, bx			; ds -> passed buffer
		mov	di, dx			; es:di -> palette
		clr	ah
		add	di, ax
		shl	ax, 1
		add	di, ax			; bx = 3*entry number
		mov	ax, cx
		shl	cx, 1
		add	cx, ax			; cx = #bytes to transfer
		rep	movsb
		pop	ds, di			; restore GState
exit:
		call	ExitColor		; all done, cleanup

		.leave
		ret

		; handle writing to gstring
handleGString:
		jnz	exit
		push	di, ds
		mov	di, ds:[GS_gstring]
		mov	ah, al
		mov	al, GR_SET_PALETTE	; write first part
		mov	bx, cx
		mov	cl, (size OpSetPalette -1) ; 3 bytes of data
		mov	ch, GSSC_DONT_FLUSH	; not done yet
		call	GSStoreBytes
		mov	cx, bx			; restore #entries
		shl	bx, 1			; *3 for #bytes
		add	cx, bx			; cx = #bytes to store
		mov	ds, dx			; ds:si -> bytes to store
		mov	al, GSE_INVALID		; not writing opcode this time
		mov	ah, GSSC_FLUSH		; done with element
		call	GSStore
		pop	di, ds
		jmp	exit

GrSetPaletteReal	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		GrGetPalette
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Get the current palette

CALLED BY:	GLOBAL

PASS:		di	- gstate
		al	- flag, enum of type GetPalType:
				GPT_ACTIVE - to get curr active pal
				GPT_DEFAULT - to get the default palette

RETURN:		bx	- handle to buffer containing palette
				
DESTROYED:	dx

PSEUDO CODE/STRATEGY:
 		if (custom palette associated with window)
		    retreive the current palette entries from the block 
		    associated with the window;
		else
		    query driver for default values;

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		none

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Jim	12/89		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

GGP_MEM_FLAGS equ ((mask HAF_ZERO_INIT or \
		    mask HAF_LOCK or \
		    mask HAF_NO_ERR) shl 8) or \
		   (mask HF_SHARABLE or mask HF_SWAPABLE)

GrGetPalette	proc	far
		uses	ds,es,si,ax,cx
		.enter

		; as usual, call the common routine

		call	EnterColor		; lock things
		jc	exit			; no gstring support here

		; allocate a buffer to put the palette into

		push	ds, es, di		; save GState/Win segments
		segmov	ds, es, cx		; ds -> Window		
		push	ax			; save flags
		mov	ax, (256*3) + 2		; size of block needed
		mov	cx, GGP_MEM_FLAGS
		call	MemAllocFar
		clr	di
		mov	es, ax			; es:di -> buffer
		pop	ax			; restore flags

		; if there is no custom palette, always return the default

		mov	si, dx			; assume we have a palette
		tst	dx
		jz	returnDefault
		cmp	al, GPT_DEFAULT		; if getting default...
		jne	havePointer		; ds:si -> Custom Palette
returnDefault:
		LoadVarSeg ds
		mov	si, offset idata:defaultPalette
havePointer:
		mov	{word} es:[di], 256	; 256 entries
		add	di, 2
		mov	cx, (256*3)/2		; moving this much data
		rep	movsw

		call	MemUnlock		; release block
		pop	ds, es, di
exit:
		call	ExitColor		; all done, cleanup

		.leave
		ret
GrGetPalette	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		GrSetPaletteEntry
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set one entry in the current palette

CALLED BY:	GLOBAL

PASS:		di	- gstate
		ah	- index to set
		al	- R component
		bl	- G component
		bh	- B component

RETURN:		nothing
				
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
 		if (custom palette associated with window)
		    set the appropriate entry in the color table;

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		none

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Jim	12/89		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

GrSetPaletteEntry proc	far
		uses	ds,es,si,ax,bx,cx,dx
		.enter

		; get into the color mood

		call	EnterColor		; lock the things we need
		jc	handleGString		; handle writing to gstring

		; check for valid palette, quit if non

		tst	dx			; check palette handle
		jz	exit			;  no palette, quit

		; set the value

		push	di
		mov	di, dx			; es:di -> palette
		mov	cl, ah			; get index into cx
		clr	ch
		add	di, cx			; add index offset to pointer
		shl	cx, 1			; *2
		add	di, cx			; *3
		mov	es:[di], al		; store red comp
		mov	{word} es:[di+1], bx	; store green&blue comp
		pop	di
exit:
		call	ExitColor		; all done, cleanup

		.leave
		ret

		; handle gstring writing
handleGString:
		jnz	exit			; if a Path, do nothing
		push	di
		mov	di, ds:[GS_gstring]
		mov	dx, bx
		mov	bx, ax
		xchg	bl, bh			; index goes first
		mov	al, GR_SET_PALETTE_ENTRY	; write first part
		mov	cl, (size OpSetPaletteEntry -1) ; 3 bytes of data
		mov	ch, GSSC_FLUSH		; all done
		call	GSStoreBytes
		pop	di
		jmp	exit
GrSetPaletteEntry endp

GraphicsPalette	ends

GraphicsSemiCommon segment resource


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MapRGBtoIndex
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Take an RGB value and a palette, return a closest RGB and 
		a color table index

CALLED BY:	INTERNAL
		GrMapColorRGB

PASS:		ds:si	- pointer to palette data
		al	- R component to match
		bl	- G component to match
		bh	- B component to match
		ch	- max index number to check, or FF to check all

RETURN:		ah	- index
		al	- R component of closest fit
		bl	- G component of closest fit
		bh	- B component of closest fit


DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Do the 3d distance calculation for each entry in the palette
		and record the closest one.  For efficiency sake, we use a
		simplified distance formula:
			dist = (delta-R + delta-G + delta-B +
				 max (delta-R,delta-G,delta-B)) / 2
		Also, since we don't need the exact distance (only for 
		comparisons), we don't do the final divide-by-2.  whoopie.

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		none

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Jim	12/89		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
		
MapRGBtoIndex	proc	far
		uses	si,di,cx,dx
red		local	word
green		local	word
blue		local	word
		.enter

		mov	dl, ch			; set limit on search
		mov	dh, dl
		clr	ah			; make into a word
		mov	red, ax
		mov	al, bl			; get green
		mov	green, ax
		mov	al, bh			; get blue
		mov	blue, ax
		push	si			; save pointer
		cmp	ch, 0ffh		; searching entire palette?
		je	checkDefault
afterCheckDefault:
		mov	di, 0xffff		; di = max distance
		clr	cx			; ch = curr index, cl=max index
		clr	ah

		;  loop through all the values
checkLoop:
		lodsb				; get r component
		sub	ax, red			; calc delta-R
		jns	redPos			; absolute value, of course
		neg	ax
redPos:
		mov	bx, ax			; start accumulation
		mov	dl, al			; save in case max
		lodsb				; next component
		sub	ax, green		; calc delta-G
		jns	greenPos		; absolute value, of course
		neg	ax
greenPos:
		add	bx, ax			; add it to accumulation
		cmp	al, dl			; check for largest component
		jb	skip2nd			;  no, skip this one
		mov	dl, al			;  yes, store for later
skip2nd:
		lodsb				; get b component
		sub	ax, blue		; calc delta-B
		jns	bluePos 		; absolute value, of course
		neg	ax
bluePos:
		add	bx, ax			; bump distance calc
		cmp	al, dl			; check for largest again
		jb	skip3rd			;  nope, continue
		mov	dl, al			;  yep, save it
skip3rd:
		mov	al, dl
		add	bx, ax			; add max

		; done with this entry, check if closer than one we saved

		cmp	bx, di			; check current vs max
		jae	nextOne			;  no, check next entry
		mov	di, bx			;  yes, save value
		mov	cl, ch			;  and save index too
		tst	bx			; check for perfect match
		jz	done			; bail if perfect match
nextOne:
		inc	ch			; on to next index
		jz	done
		cmp	ch, dh 			; check vs #entries
		jbe	checkLoop		; one to next entry

		; all done, get index for closest one and lookup RGB
done:
		pop	si			; restore table pointer
		mov	ah, cl			; return index here
		clr	ch			; make index a word
		mov	bx, cx			; set up offset in bx
		shl	cx, 1
		add	bx, cx			; bx = index * 3
		mov	al, ds:[si][bx]		; get R component
		mov	bx, ds:[si][bx+1]	; get G component
		.leave
		ret

		; If the entire default system palette is being checked, the
		; color cube in its last 216 entries gives the answer, or
		; one of the few other entries in the list of that cube cell.
checkDefault:
		mov	ax, ds
		cmp	ax, segment defaultPalette
		jne	afterCheckDefault
		cmp	si, offset defaultPalette
		jne	afterCheckDefault

		mov	bx, red
		mov	cl, bl
		mov	al, cs:[cubeRed][bx]
		mov	bx, green
		mov	ch, bl
		add	al, cs:[cubeGreen][bx]
		mov	bx, blue
		mov	dl, bl
		add	al, cs:[cubeBlue][bx]	; al <- number of the cell
		mov	bl, al			; bh is 0
		mov	bl, cs:[cubeListOffset][bx]
		tst	bl
		jz	cubeEntry
		call	MapRGBWithList		; al <- index
		jmp	haveCubeIndex
cubeEntry:
		add	al, CUBE_FIRST_INDEX
haveCubeIndex:
		mov	cl, al
		jmp	done

MapRGBtoIndex	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MapRGBWithList
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Closest entry of the default palette for a color whose cell
		of the color cube has a list of other entries to look at

CALLED BY:	INTERNAL
		MapRGBtoIndex, MapRGBScanToDefaultIndex

PASS:		al	- number of the cube cell (0-215)
		bx	- offset of the list in cubeLists (not 0)
		cl	- R component to match
		ch	- G component to match
		dl	- B component to match

RETURN:		al	- index

DESTROYED:	ah, bx, dh

PSEUDO CODE/STRATEGY:
		The distance is the one of MapRGBtoIndex:
			delta-R + delta-G + delta-B + largest delta
		With equal distances the lowest index wins, as in a search
		through the palette from its start: the entries of a list are
		in that order, and all of them come before the cube.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
MapRGBWithList	proc	near
		uses	si, di, bp
		.enter

		lea	si, cs:[cubeLists][bx]	; cs:si <- list
		add	al, CUBE_FIRST_INDEX
		push	ax			; save index of the cube entry

		; bp <- distance to the cube entry

		clr	ah, bh
		mov	bl, cl
		mov	al, cs:[cubeDelta][bx]
		mov	dh, al			; dh <- largest delta
		mov	bp, ax
		mov	bl, ch
		mov	al, cs:[cubeDelta][bx]
		add	bp, ax
		cmp	al, dh
		jbe	cubeBlueDelta
		mov	dh, al
cubeBlueDelta:
		mov	bl, dl
		mov	al, cs:[cubeDelta][bx]
		add	bp, ax
		cmp	al, dh
		jbe	cubeMax
		mov	dh, al
cubeMax:
		mov	al, dh
		add	bp, ax
		inc	bp			; the list wins if equal
		pop	bx			; bl <- best index

		; compare with each entry of the list
entryLoop:
		mov	al, cs:[si]+1
		sub	al, cl
		jnc	redPos
		neg	al
redPos:
		mov	dh, al
		mov	di, ax			; ah is 0
		mov	al, cs:[si]+2
		sub	al, ch
		jnc	greenPos
		neg	al
greenPos:
		add	di, ax
		cmp	al, dh
		jbe	doBlue
		mov	dh, al
doBlue:
		mov	al, cs:[si]+3
		sub	al, dl
		jnc	bluePos
		neg	al
bluePos:
		add	di, ax
		cmp	al, dh
		jbe	haveMax
		mov	dh, al
haveMax:
		mov	al, dh
		add	di, ax			; di <- distance
		cmp	di, bp
		jae	nextEntry
		mov	bp, di
		mov	bl, cs:[si]
nextEntry:
		add	si, 4
		cmp	{byte} cs:[si], CUBE_LIST_END
		jne	entryLoop

		mov	al, bl
		.leave
		ret
MapRGBWithList	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MapRGBScanToDefaultIndex
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Map a row of RGB values to the closest entries of the default
		palette, with the same result as MapRGBtoIndex

CALLED BY:	INTERNAL
		RGBtoSVGA

PASS:		ds:si	- RGBValues
		es:di	- buffer for the indices, may be the same as ds:si
		cx	- number of RGBValues (not 0)

RETURN:		ds:si, es:di - after the last one

DESTROYED:	ax, bx, cx, dx

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
MapRGBScanToDefaultIndex	proc	far
count		local	word	push cx
lastRedGreen	local	word
lastBlueIndex	local	word
		.enter
		cld

		; The last color that needed a list is remembered, as many
		; pictures have areas of one color.  Start with black.

		clr	bx			; bh stays 0
		mov	lastRedGreen, bx
		mov	lastBlueIndex, bx	; index of black is 0
pixelLoop:
		mov	bl, ds:[si].RGB_red
		mov	al, cs:[cubeRed][bx]
		mov	bl, ds:[si].RGB_green
		add	al, cs:[cubeGreen][bx]
		mov	bl, ds:[si].RGB_blue
		add	al, cs:[cubeBlue][bx]	; al <- number of the cell
		mov	bl, al
		mov	bl, cs:[cubeListOffset][bx]
		tst	bl
		jnz	useList
		add	al, CUBE_FIRST_INDEX
storeIndex:
		add	si, size RGBValue
		stosb
		dec	count
		jnz	pixelLoop

		.leave
		ret

useList:
		mov	cx, {word} ds:[si].RGB_red	; cl <- R, ch <- G
		mov	dl, ds:[si].RGB_blue
		cmp	cx, lastRedGreen
		jne	searchList
		mov	dh, lastBlueIndex.high
		cmp	dl, lastBlueIndex.low
		jne	searchList
		mov	al, dh
		jmp	storeIndex
searchList:
		call	MapRGBWithList		; al <- index
		clr	bh
		mov	lastRedGreen, cx
		mov	lastBlueIndex.low, dl
		mov	lastBlueIndex.high, al
		jmp	storeIndex
MapRGBScanToDefaultIndex	endp

;
; Tables for the 6x6x6 color cube at the end of the default palette.  Its
; components are multiples of 0x33, the closest one to N is (N + 0x19) / 0x33:
;
;	#000 - #025	0
;	#026 - #076	1
;	#077 - #127	2
;	#128 - #178	3
;	#179 - #229	4
;	#230 - #255	5
;
; The number of a cell is (red * 6 + green) * 6 + blue.
;
CUBE_FIRST_INDEX	equ	40
CUBE_LIST_END		equ	0xff

cubeRed		label	byte
	byte	26 dup (0)
	byte	51 dup (36)
	byte	51 dup (72)
	byte	51 dup (108)
	byte	51 dup (144)
	byte	26 dup (180)

cubeGreen	label	byte
	byte	26 dup (0)
	byte	51 dup (6)
	byte	51 dup (12)
	byte	51 dup (18)
	byte	51 dup (24)
	byte	26 dup (30)

cubeBlue	label	byte
	byte	26 dup (0)
	byte	51 dup (1)
	byte	51 dup (2)
	byte	51 dup (3)
	byte	51 dup (4)
	byte	26 dup (5)

; distance of a component to the closest one of the cube
cubeDelta	label	byte
	byte	0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
	byte	16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 25, 24, 23, 22, 21, 20
	byte	19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4
	byte	3, 2, 1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12
	byte	13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 25, 24, 23
	byte	22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7
	byte	6, 5, 4, 3, 2, 1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9
	byte	10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25
	byte	25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13, 12, 11, 10
	byte	9, 8, 7, 6, 5, 4, 3, 2, 1, 0, 1, 2, 3, 4, 5, 6
	byte	7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22
	byte	23, 24, 25, 25, 24, 23, 22, 21, 20, 19, 18, 17, 16, 15, 14, 13
	byte	12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0, 1, 2, 3
	byte	4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19
	byte	20, 21, 22, 23, 24, 25, 25, 24, 23, 22, 21, 20, 19, 18, 17, 16
	byte	15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0

;
; The first 32 entries of the default palette (16 colors, 16 greys) are not in
; the cube.  For each cell, cubeListOffset has the offset in cubeLists of a
; list with those entries that are the closest one for at least one color of
; the cell, 0 if there are none.  An entry of a list is index, R, G, B.
;
; If defaultPalette changes, these tables must change too.
;
cubeListOffset	label	byte
	byte	1, 10, 0, 19, 19, 0, 10, 10, 0, 19, 19, 0
	byte	0, 0, 0, 0, 0, 0, 24, 24, 0, 29, 29, 0
	byte	24, 24, 0, 29, 29, 0, 0, 0, 0, 0, 0, 0
	byte	10, 10, 0, 19, 19, 0, 10, 34, 47, 19, 56, 65
	byte	0, 47, 47, 0, 65, 65, 24, 24, 0, 29, 29, 0
	byte	24, 70, 79, 29, 84, 93, 0, 79, 79, 0, 93, 93
	byte	0, 0, 0, 0, 0, 0, 0, 47, 47, 0, 65, 65
	byte	0, 47, 98, 111, 65, 65, 0, 0, 111, 111, 0, 0
	byte	0, 79, 79, 0, 93, 93, 0, 79, 79, 0, 93, 93
	byte	120, 120, 0, 125, 125, 0, 130, 130, 0, 125, 125, 0
	byte	139, 139, 111, 111, 0, 0, 0, 0, 111, 144, 157, 0
	byte	0, 0, 0, 157, 157, 0, 0, 0, 0, 0, 0, 0
	byte	120, 120, 0, 125, 125, 0, 130, 166, 179, 125, 184, 193
	byte	139, 198, 179, 0, 193, 193, 0, 0, 0, 157, 157, 0
	byte	0, 207, 207, 157, 212, 225, 0, 207, 207, 0, 225, 225
	byte	0, 0, 0, 0, 0, 0, 0, 179, 179, 0, 193, 193
	byte	0, 179, 179, 0, 193, 193, 0, 0, 0, 0, 0, 0
	byte	0, 207, 207, 0, 225, 225, 0, 207, 207, 0, 225, 234

cubeLists	label	byte
	byte	0			; offset 0: no list
	byte	0, 0x00, 0x00, 0x00
	byte	17, 0x11, 0x11, 0x11
	byte	CUBE_LIST_END
	byte	17, 0x11, 0x11, 0x11
	byte	18, 0x22, 0x22, 0x22
	byte	CUBE_LIST_END
	byte	1, 0x00, 0x00, 0xaa
	byte	CUBE_LIST_END
	byte	2, 0x00, 0xaa, 0x00
	byte	CUBE_LIST_END
	byte	3, 0x00, 0xaa, 0xaa
	byte	CUBE_LIST_END
	byte	18, 0x22, 0x22, 0x22
	byte	19, 0x33, 0x33, 0x33
	byte	20, 0x44, 0x44, 0x44
	byte	CUBE_LIST_END
	byte	8, 0x55, 0x55, 0x55
	byte	20, 0x44, 0x44, 0x44
	byte	CUBE_LIST_END
	byte	1, 0x00, 0x00, 0xaa
	byte	9, 0x55, 0x55, 0xff
	byte	CUBE_LIST_END
	byte	9, 0x55, 0x55, 0xff
	byte	CUBE_LIST_END
	byte	2, 0x00, 0xaa, 0x00
	byte	10, 0x55, 0xff, 0x55
	byte	CUBE_LIST_END
	byte	10, 0x55, 0xff, 0x55
	byte	CUBE_LIST_END
	byte	3, 0x00, 0xaa, 0xaa
	byte	11, 0x55, 0xff, 0xff
	byte	CUBE_LIST_END
	byte	11, 0x55, 0xff, 0xff
	byte	CUBE_LIST_END
	byte	8, 0x55, 0x55, 0x55
	byte	22, 0x66, 0x66, 0x66
	byte	23, 0x77, 0x77, 0x77
	byte	CUBE_LIST_END
	byte	23, 0x77, 0x77, 0x77
	byte	24, 0x88, 0x88, 0x88
	byte	CUBE_LIST_END
	byte	4, 0xaa, 0x00, 0x00
	byte	CUBE_LIST_END
	byte	5, 0xaa, 0x00, 0xaa
	byte	CUBE_LIST_END
	byte	4, 0xaa, 0x00, 0x00
	byte	6, 0xaa, 0x55, 0x00
	byte	CUBE_LIST_END
	byte	6, 0xaa, 0x55, 0x00
	byte	CUBE_LIST_END
	byte	7, 0xaa, 0xaa, 0xaa
	byte	24, 0x88, 0x88, 0x88
	byte	25, 0x99, 0x99, 0x99
	byte	CUBE_LIST_END
	byte	7, 0xaa, 0xaa, 0xaa
	byte	27, 0xbb, 0xbb, 0xbb
	byte	CUBE_LIST_END
	byte	4, 0xaa, 0x00, 0x00
	byte	6, 0xaa, 0x55, 0x00
	byte	12, 0xff, 0x55, 0x55
	byte	CUBE_LIST_END
	byte	12, 0xff, 0x55, 0x55
	byte	CUBE_LIST_END
	byte	5, 0xaa, 0x00, 0xaa
	byte	13, 0xff, 0x55, 0xff
	byte	CUBE_LIST_END
	byte	13, 0xff, 0x55, 0xff
	byte	CUBE_LIST_END
	byte	6, 0xaa, 0x55, 0x00
	byte	12, 0xff, 0x55, 0x55
	byte	CUBE_LIST_END
	byte	14, 0xff, 0xff, 0x55
	byte	CUBE_LIST_END
	byte	27, 0xbb, 0xbb, 0xbb
	byte	28, 0xcc, 0xcc, 0xcc
	byte	29, 0xdd, 0xdd, 0xdd
	byte	CUBE_LIST_END
	byte	29, 0xdd, 0xdd, 0xdd
	byte	30, 0xee, 0xee, 0xee
	byte	CUBE_LIST_END
	byte	15, 0xff, 0xff, 0xff
	byte	30, 0xee, 0xee, 0xee
	byte	CUBE_LIST_END

GraphicsSemiCommon ends
