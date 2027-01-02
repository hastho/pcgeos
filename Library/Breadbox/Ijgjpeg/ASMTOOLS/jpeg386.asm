COMMENT @----------------------------------------------------------------------

PROJECT:	IJGJPEG library, GeoAccelerator Pack
FILE:		jpeg386.asm

ROUTINES:
	JPEG_IDCT_IFAST		inverse DCT of one block
	JPEG_HUFF_BLOCK		Huffman decoding of one block
	JPEG_YCC_RGB_ROW	YCbCr -> RGB, one line
	JPEG_YCC_RGB_ROW2	the same, chroma at half the width
	JPEG_FANCY_H2V2_ROW	2:1 enlargement with a triangle filter
	JPEG_FANCY_H2V1_ROW	the same, one input line
	JPEG_DOUBLE_ROW		2:1 enlargement, each sample twice
	JPEG_FS_DITHER_ROW	Floyd-Steinberg dithering of one component

DESCRIPTION:
	The inner loops of the JPEG decoder.  The C compiler makes code for
	the 8086 from 32-bit expressions: a far call for each product, and a
	loop that shifts one bit at a time.  Each routine gives exactly the
	same results as the C code that it replaces; that C code stays in
	the source files (without JPEG_386_ASM, see jinclude.h).

	The code uses the instructions of the 386, but only the 16-bit
	registers and not FS and GS, because GEOS 2 does not save the rest
	when it switches threads.

	All routines are called from C (Pascal convention).

-----------------------------------------------------------------------------@

.386

; offsets in the C structures; jdct386.h checks them when the C code compiles

BitreadState	struct		; bitread_working_state (jdhuff.h)
    BS_next		fptr.byte	; next byte of the source
    BS_bytes		word		; number of bytes left there
    BS_marker		word		; not 0: a marker follows
    BS_buffer		dword		; the last BS_bits bits are valid
    BS_bits		word
BitreadState	ends

DERIVED_TBL_LOOK	equ	178	; d_derived_tbl.look

; layout of the table for color conversion (JDCOLOR.C)

YCC_CR_R		equ	0	; word[256]: Cr -> R
YCC_CR_G_LOW		equ	512	; Cr -> G, 16.16 fixed point
YCC_CR_G_HIGH		equ	1024
YCC_CB_B		equ	1536	; Cb -> B
YCC_CB_G_LOW		equ	2048	; Cb -> G, with the rounding
YCC_CB_G_HIGH		equ	2560
YCC_LIMIT		equ	3072+256	; byte[-256..511]: limit to 0..255

PART_SIZE			equ	64	; samples in a stack buffer

	SetGeosConvention

; routines in jdhuff.c
global	JPEG_FILL_BIT_BUFFER:far
global	JPEG_HUFF_DECODE:far

JpegCoreCode	segment	public 'CODE'

	SetGeosConvention

global	JPEG_IDCT_IFAST:far
global	JPEG_HUFF_BLOCK:far
global	JPEG_YCC_RGB_ROW:far
global	JPEG_YCC_RGB_ROW2:far
global	JPEG_FANCY_H2V2_ROW:far
global	JPEG_FANCY_H2V1_ROW:far
global	JPEG_DOUBLE_ROW:far
global	JPEG_FS_DITHER_ROW:far


;----------------------------------------------------------------------------
;		inverse DCT (jidctfst.c)
;----------------------------------------------------------------------------

; ax = (ax * const) >> 8; destroys dx

MulC	macro	const
	mov	dx, const
	imul	dx
	mov	al, ah
	mov	ah, dl
endm

; imul reg, es:[di+offs]; Esp does not know this form of the instruction

MUL_ax	equ	45h			; the byte after the opcode
MUL_cx	equ	4dh
MUL_dx	equ	55h
MUL_bx	equ	5dh

MulTable macro	reg, offs
	.inst	byte	26h, 0fh, 0afh, MUL_&reg, offs
endm

; Even part.  Pass: ax, bx, cx, dx = terms 0, 4, 2, 6.  Return: t0...t3.

IdctEven macro
	xchg	bx, cx			; cx = 4, bx = 2
	sub	bx, dx			; bx = 2 - 6
	add	dx, dx
	add	dx, bx			; dx = tmp13 = 2 + 6
	mov	t13, dx
	mov	t0, ax
	add	ax, cx			; tmp10 = 0 + 4
	sub	t0, cx			; tmp11 = 0 - 4
	mov	cx, ax
	add	cx, t13
	sub	ax, t13
	xchg	t0, cx			; t0 = tmp10 + tmp13, cx = tmp11
	mov	t3, ax			; t3 = tmp10 - tmp13
	mov	ax, bx
	MulC	362
	sub	ax, t13			; tmp12
	mov	dx, cx
	add	cx, ax
	sub	dx, ax
	mov	t1, cx
	mov	t2, dx
endm

; Odd part.  Pass: ax, dx, bx, cx = terms 1, 7, 5, 3.
; Return: bx = tmp7, cx = tmp5, ax = tmp4, t6.

IdctOdd macro
	sub	bx, cx			; z10 = 5 - 3
	add	cx, cx
	add	cx, bx			; z13 = 5 + 3
	mov	z10, bx
	sub	ax, dx			; z12 = 1 - 7
	add	dx, dx
	add	dx, ax			; z11 = 1 + 7
	mov	z12, ax
	mov	bx, dx
	add	bx, cx			; tmp7
	sub	dx, cx
	mov	ax, dx
	MulC	362
	mov	cx, ax			; tmp11
	mov	ax, z10
	add	ax, z12
	MulC	473
	mov	z5, ax
	mov	ax, z10
	MulC	-669
	add	ax, z5			; tmp12
	sub	ax, bx
	mov	t6, ax			; tmp6 = tmp12 - tmp7
	sub	cx, ax			; tmp5 = tmp11 - tmp6
	mov	ax, z12
	MulC	277
	sub	ax, z5			; tmp10
	add	ax, cx			; tmp4 = tmp10 + tmp5
endm

; The same for terms 4...7 = 0.  Pass: ax, bx = terms 0, 2.

IdctEvenLow macro
	mov	cx, ax
	add	ax, bx
	mov	t0, ax
	mov	ax, cx
	sub	ax, bx
	mov	t3, ax
	mov	ax, bx
	MulC	362
	sub	ax, bx			; tmp12
	mov	dx, cx
	add	cx, ax
	sub	dx, ax
	mov	t1, cx
	mov	t2, dx
endm

; Pass: ax, cx = terms 1, 3.  Return: as IdctOdd.

IdctOddLow macro
	mov	z12, ax			; z12 = z11 = 1
	mov	bx, ax
	add	bx, cx			; tmp7
	sub	ax, cx			; z11 - z13 = z10 + z12
	mov	z10, ax
	mov	ax, cx
	MulC	669
	xchg	ax, z10			; z10 = tmp12 - z5
	mov	cx, ax
	MulC	473
	mov	z5, ax
	add	ax, z10			; tmp12
	sub	ax, bx
	mov	t6, ax			; tmp6 = tmp12 - tmp7
	mov	ax, cx
	MulC	362			; tmp11
	sub	ax, t6
	mov	cx, ax			; tmp5 = tmp11 - tmp6
	mov	ax, z12
	MulC	277
	sub	ax, z5			; tmp10
	add	ax, cx			; tmp4 = tmp10 + tmp5
endm

; al (or ah) = limited value of bx for the output; ds:si = table

IdctLimit macro reg
	shr	bx, 5
	and	bx, 3ffh
	mov	reg, ds:[si][bx]
endm

; void jpeg_idct_ifast(j_decompress_ptr cinfo, jpeg_component_info *compptr,
;	JCOEFPTR coef_block, JSAMPARRAY output_buf, JDIMENSION output_col)

JPEG_IDCT_IFAST	proc	far	cinfo:fptr, compptr:fptr, coefBlock:fptr,
				outputBuf:fptr, outputCol:word
	uses	ds, es, si, di
ws	local	64 dup (word)
t0	local	word
t1	local	word
t2	local	word
t3	local	word
t4	local	word
t6	local	word
t7	local	word
t13	local	word
z5	local	word
z10	local	word
z12	local	word
colOff	local	word
	.enter
	;
	; Pass 1: the columns, from the coefficients to the work array.
	;
	les	bx, compptr
	les	di, es:[bx].COMPPTR_DCT_TABLE	; es:di = multipliers
	lds	si, coefBlock
	mov	colOff, 0
column:
	mov	cx, ds:[si+64]
	or	cx, ds:[si+80]
	or	cx, ds:[si+96]
	or	cx, ds:[si+112]
	mov	ax, ds:[si]
	LONG jnz fullColumn
	mov	cx, ds:[si+16]
	or	cx, ds:[si+32]
	or	cx, ds:[si+48]
	jnz	lowColumn
	MulTable ax, 0		; only the first term
	push	si
	mov	si, colOff
	mov	ws[si], ax
	mov	ws[si+16], ax
	mov	ws[si+32], ax
	mov	ws[si+48], ax
	mov	ws[si+64], ax
	mov	ws[si+80], ax
	mov	ws[si+96], ax
	mov	ws[si+112], ax
	jmp	nextColumn
lowColumn:
	MulTable ax, 0			; only terms 0...3
	mov	bx, ds:[si+32]
	MulTable bx, 32
	IdctEvenLow
	mov	ax, ds:[si+16]
	MulTable ax, 16
	mov	cx, ds:[si+48]
	MulTable cx, 48
	IdctOddLow
	jmp	storeColumn
fullColumn:
	MulTable ax, 0
	mov	cx, ds:[si+32]
	MulTable cx, 32
	mov	bx, ds:[si+64]
	MulTable bx, 64
	mov	dx, ds:[si+96]
	MulTable dx, 96
	IdctEven
	mov	ax, ds:[si+16]
	MulTable ax, 16
	mov	cx, ds:[si+48]
	MulTable cx, 48
	mov	bx, ds:[si+80]
	MulTable bx, 80
	mov	dx, ds:[si+112]
	MulTable dx, 112
	IdctOdd
storeColumn:
	push	si
	mov	si, colOff
	mov	dx, t3
	add	dx, ax
	mov	ws[si+64], dx
	mov	dx, t3
	sub	dx, ax
	mov	ws[si+48], dx
	mov	ax, t0
	mov	dx, ax
	add	ax, bx
	sub	dx, bx
	mov	ws[si], ax
	mov	ws[si+112], dx
	mov	bx, t6
	mov	ax, t1
	mov	dx, ax
	add	ax, bx
	sub	dx, bx
	mov	ws[si+16], ax
	mov	ws[si+96], dx
	mov	ax, t2
	mov	dx, ax
	add	ax, cx
	sub	dx, cx
	mov	ws[si+32], ax
	mov	ws[si+80], dx
nextColumn:
	pop	si
	add	si, 2
	add	di, 2
	add	colOff, 2
	cmp	colOff, 16
	LONG jb	column
	;
	; Pass 2: the lines, from the work array to the output lines.
	;
	lds	bx, cinfo
	lds	si, ds:[bx].CINFO_RANGE_LIMIT
	add	si, 128			; IDCT_range_limit
	clr	di			; di = offset of the line in ws
line:
	mov	cx, ws[di+8]
	or	cx, ws[di+10]
	or	cx, ws[di+12]
	or	cx, ws[di+14]
	mov	ax, ws[di]
	LONG jnz fullLine
	mov	cx, ws[di+2]
	or	cx, ws[di+4]
	or	cx, ws[di+6]
	jnz	lowLine
	mov	bx, ax			; 8 equal samples
	IdctLimit al
	mov	ah, al
	push	di
	les	bx, outputBuf
	les	di, es:[bx]
	add	di, outputCol
	cld
	stosw
	stosw
	stosw
	stosw
	jmp	nextLine
lowLine:
	mov	bx, ws[di+4]
	IdctEvenLow
	mov	ax, ws[di+2]
	mov	cx, ws[di+6]
	IdctOddLow
	jmp	storeLine
fullLine:
	mov	cx, ws[di+4]
	mov	bx, ws[di+8]
	mov	dx, ws[di+12]
	IdctEven
	mov	ax, ws[di+2]
	mov	cx, ws[di+6]
	mov	bx, ws[di+10]
	mov	dx, ws[di+14]
	IdctOdd
storeLine:
	mov	t7, bx
	mov	t4, ax
	push	di
	les	bx, outputBuf
	les	di, es:[bx]
	add	di, outputCol
	mov	bx, t0
	mov	dx, bx
	add	bx, t7
	sub	dx, t7			; dx = sample 7
	IdctLimit al
	mov	bx, t1
	add	bx, t6
	IdctLimit ah
	mov	es:[di], ax
	mov	bx, t1
	sub	bx, t6
	IdctLimit al
	mov	bx, dx
	IdctLimit ah
	mov	es:[di+6], ax
	mov	bx, t2
	mov	dx, bx
	add	bx, cx
	sub	dx, cx			; dx = sample 5
	IdctLimit al
	mov	bx, t3
	mov	cx, bx
	sub	bx, t4
	add	cx, t4			; cx = sample 4
	IdctLimit ah
	mov	es:[di+2], ax
	mov	bx, cx
	IdctLimit al
	mov	bx, dx
	IdctLimit ah
	mov	es:[di+4], ax
nextLine:
	pop	di
	add	outputBuf.offset, 4
	add	di, 16
	cmp	di, 128
	LONG jb	line
	.leave
	ret
JPEG_IDCT_IFAST	endp


;----------------------------------------------------------------------------
;		Huffman decoding (jdhuff.c)
;----------------------------------------------------------------------------
;
; The bit buffer is in dx:ax, with the next bit at the top of dx and zeros
; after the last valid bit; ch = number of valid bits.

; The place of each coefficient in the block, as a byte offset.  The 16
; entries at the end are for damaged files.

naturalOrder	word	0*2,  1*2,  8*2, 16*2,  9*2,  2*2,  3*2, 10*2
		word	17*2, 24*2, 32*2, 25*2, 18*2, 11*2,  4*2,  5*2
		word	12*2, 19*2, 26*2, 33*2, 40*2, 48*2, 41*2, 34*2
		word	27*2, 20*2, 13*2,  6*2,  7*2, 14*2, 21*2, 28*2
		word	35*2, 42*2, 49*2, 56*2, 57*2, 50*2, 43*2, 36*2
		word	29*2, 22*2, 15*2, 23*2, 30*2, 37*2, 44*2, 51*2
		word	58*2, 59*2, 52*2, 45*2, 38*2, 31*2, 39*2, 46*2
		word	53*2, 60*2, 61*2, 54*2, 47*2, 55*2, 62*2, 63*2
		word	16 dup (63*2)

; Remove cl bits from the buffer.

DropBits macro
	sub	ch, cl
	shld	dx, ax, cl
	shl	ax, cl
endm

; bx = the next cl bits (1...15) as a signed coefficient: HUFF_EXTEND

GetValue macro
	local	positive, done
	tst	dx
	js	positive
	mov	bx, -1
	shld	bx, dx, cl
	inc	bx
	jmp	done
positive:
	clr	bx
	shld	bx, dx, cl
done:
endm

; Boolean jpeg_huff_block(bitread_working_state *state, d_derived_tbl *dctbl,
;	d_derived_tbl *actbl, JCOEFPTR block, int lastDC)
; The new DC value is block[0].  FALSE: no more data (suspended).

JPEG_HUFF_BLOCK	proc	far	state:fptr, dcTbl:fptr, acTbl:fptr,
				blockPtr:fptr, lastDC:word
	uses	ds, es, si, di
	.enter
	call	HuffLoadBits
	les	di, blockPtr
	;
	; the DC coefficient
	;
	lds	si, dcTbl
	call	HuffSymbol		; bh = number of bits
	LONG jc	suspended
	mov	cl, bh
	and	cl, 15
	mov	bx, 0
	jz	haveDC
	cmp	ch, cl
	jae	haveDCBits
	call	HuffRefill
	LONG jc	suspended
haveDCBits:
	GetValue
	DropBits
haveDC:
	add	bx, lastDC
	mov	es:[di], bx
	;
	; the AC coefficients; si = 2 * index in zigzag order
	;
	lds	si, acTbl
	mov	si, 2
acLoop:
	cmp	ch, 16
	jb	acRefill
acLook:
	mov	bl, dh
	clr	bh
	add	bx, bx
	add	bx, acTbl.offset
	mov	bx, ds:[bx].DERIVED_TBL_LOOK
	tst	bl			; bl = length, bh = symbol
	jz	acSlow
	mov	cl, bl
	DropBits
acSymbol:
	mov	cl, bh
	and	cl, 15			; cl = number of bits
	jz	noValue
	mov	bl, bh			; skip bh >> 4 zeros
	shr	bl, 4
	clr	bh
	add	bx, bx
	add	si, bx
	cmp	ch, cl
	jb	acNeedBits
acBits:
	GetValue
	DropBits
	push	si
	mov	si, cs:naturalOrder[si]
	add	si, di
	mov	es:[si], bx
	pop	si
	add	si, 2
	cmp	si, 128
	jb	acLoop
done:
	call	HuffSaveBits
	mov	ax, TRUE
exit:
	.leave
	ret

noValue:
	cmp	bh, 0f0h		; 16 zeros, or the end of the block
	jne	done
	add	si, 32
	cmp	si, 128
	jb	acLoop
	jmp	done

acRefill:
	clr	cl
	call	HuffRefill
	LONG jc	suspended
	cmp	ch, 8
	jae	acLook
acSlow:
	push	si
	mov	si, acTbl.offset
	call	HuffSlow
	pop	si
	jnc	acSymbol
suspended:
	mov	ax, FALSE
	jmp	exit

acNeedBits:
	call	HuffRefill
	jnc	acBits
	jmp	suspended
JPEG_HUFF_BLOCK	endp

; Decode a symbol.  Pass: ds:si = table.  Return: bh = symbol, carry if
; suspended.  Destroys cl.

HuffSymbol proc	near
	.enter	inherit	JPEG_HUFF_BLOCK
	cmp	ch, 16
	jae	look
	clr	cl
	call	HuffRefill
	jc	exit
	cmp	ch, 8
	jb	slow
look:
	mov	bl, dh
	clr	bh
	add	bx, bx
	mov	bx, ds:[si][bx].DERIVED_TBL_LOOK
	tst	bl
	jz	slow
	mov	cl, bl
	DropBits
	clc
exit:
	.leave
	ret
slow:
	call	HuffSlow
	jmp	exit
HuffSymbol endp

; A code of more than 8 bits, or less than 8 bits left: call the C routine.
; Pass and return as above.

HuffSlow proc	near
	.enter	inherit	JPEG_HUFF_BLOCK
	push	es, di
	mov	bx, HUFF_LOOKAHEAD+1	; the code has at least 9 bits
	cmp	ch, 8
	jae	haveMin
	mov	bx, 1
haveMin:
	push	bx
	call	HuffSaveBits
	pop	ax
	pushdw	state
	les	bx, state
	pushdw	es:[bx].BS_buffer
	push	es:[bx].BS_bits
	push	ds, si			; table
	push	ax
	call	JPEG_HUFF_DECODE
	pop	es, di
	tst	ax
	stc
	js	exit
	push	ax
	call	HuffLoadBits
	pop	bx
	mov	bh, bl
	clc
exit:
	.leave
	ret
HuffSlow endp

; Get more bits.  Pass: ch < 16, cl = number of bits needed (0: as many as
; there are).  Return: carry if suspended.  Destroys bx.

HuffRefill proc	near
	.enter	inherit	JPEG_HUFF_BLOCK
	push	ds, si, es
	les	bx, state
	tst	es:[bx].BS_marker
	jnz	slow
	cmp	es:[bx].BS_bytes, 2
	jb	slow
	lds	si, es:[bx].BS_next
	mov	si, ds:[si]		; two bytes at once, if none is 0ffh
	xchg	ax, si			; (ax was 0)
	cmp	al, 0ffh
	je	slowAX
	cmp	ah, 0ffh
	je	slowAX
	sub	es:[bx].BS_bytes, 2
	add	es:[bx].BS_next.offset, 2
	xchg	al, ah
	mov	bx, ax
	mov	ax, si
	xchg	ch, cl			; cl = valid bits, ch = needed bits
	shrd	ax, bx, cl
	shr	bx, cl
	or	dx, bx
	xchg	ch, cl
	add	ch, 16
	pop	ds, si, es
	clc
	jmp	exit
slowAX:
	mov	ax, si
slow:
	pop	ds, si, es
	push	ds, es, di, si, cx
	push	cx
	call	HuffSaveBits
	pop	cx
	pushdw	state
	les	bx, state
	pushdw	es:[bx].BS_buffer
	push	es:[bx].BS_bits
	clr	ch
	push	cx
	call	JPEG_FILL_BIT_BUFFER
	pop	ds, es, di, si, cx
	cmp	ax, 1			; carry if 0
	jc	exit
	push	cx
	call	HuffLoadBits
	pop	bx
	mov	cl, bl
	clc
exit:
	.leave
	ret
HuffRefill endp

; Get the bit buffer from the state of the C code: dx:ax, ch.
; Destroys bx, cl.

HuffLoadBits proc near
	.enter	inherit	JPEG_HUFF_BLOCK
	push	es
	les	bx, state
	movdw	dxax, es:[bx].BS_buffer
	mov	ch, es:[bx].BS_bits.low
	pop	es
	mov	cl, 32
	sub	cl, ch			; cl = number of bits without meaning
checkWord:
	cmp	cl, 16
	jb	shiftBits
	mov	dx, ax
	clr	ax
	sub	cl, 16
	jmp	checkWord
shiftBits:
	shld	dx, ax, cl
	shl	ax, cl
	.leave
	ret
HuffLoadBits endp

; The opposite.  Destroys ax, bx, cx, dx.

HuffSaveBits proc near
	.enter	inherit	JPEG_HUFF_BLOCK
	mov	cl, 32
	sub	cl, ch
checkWord:
	cmp	cl, 16
	jb	shiftBits
	mov	ax, dx
	clr	dx
	sub	cl, 16
	jmp	checkWord
shiftBits:
	shrd	ax, dx, cl
	shr	dx, cl
	push	es
	les	bx, state
	movdw	es:[bx].BS_buffer, dxax
	mov	cl, ch
	clr	ch
	mov	es:[bx].BS_bits, cx
	pop	es
	.leave
	ret
HuffSaveBits endp


;----------------------------------------------------------------------------
;		color conversion (jdcolor.c, jdmerge.c)
;----------------------------------------------------------------------------

; Copy cx bytes from the line at ptrVar to a stack buffer, advance ptrVar.
; es = ss.  Destroys cx, si, di, ds.

CopyChunk macro ptrVar, buffer
	lds	si, ptrVar
	add	ptrVar.offset, cx
	lea	di, buffer
	shr	cx, 1
	rep	movsw
	adc	cx, cx
	rep	movsb
endm

; cx, dx, ax = what the chroma adds to R, G, B.  ds = table.  Destroys bx.

GetChroma macro	cbValue, crValue
	mov	bl, crValue
	clr	bh
	add	bx, bx
	mov	cx, ds:[bx].YCC_CR_R
	mov	ax, ds:[bx].YCC_CR_G_LOW
	mov	dx, ds:[bx].YCC_CR_G_HIGH
	mov	bl, cbValue
	clr	bh
	add	bx, bx
	add	ax, ds:[bx].YCC_CB_G_LOW
	adc	dx, ds:[bx].YCC_CB_G_HIGH
	mov	ax, ds:[bx].YCC_CB_B
endm

; void jpeg_ycc_rgb_row(JSAMPROW y, JSAMPROW cb, JSAMPROW cr, JSAMPROW out,
;	JDIMENSION width, word tableSegment)

JPEG_YCC_RGB_ROW proc	far	yPtr:fptr, cbPtr:fptr, crPtr:fptr,
				outPtr:fptr, rowWidth:word, tableSeg:word
	uses	ds, es, si, di
yBuf	local	PART_SIZE dup (byte)
cbBuf	local	PART_SIZE dup (byte)
crBuf	local	PART_SIZE dup (byte)
count	local	word
	.enter
	cld
chunkLoop:
	mov	ax, PART_SIZE
	cmp	ax, rowWidth
	jbe	haveCount
	mov	ax, rowWidth
	tst	ax
	LONG jz	done
haveCount:
	mov	count, ax
	sub	rowWidth, ax
	segmov	es, ss
	mov	cx, ax
	CopyChunk yPtr, yBuf
	mov	cx, ax
	CopyChunk cbPtr, cbBuf
	mov	cx, ax
	CopyChunk crPtr, crBuf
	mov	ds, tableSeg
	les	di, outPtr
	clr	si
pixel:
	GetChroma cbBuf[si], crBuf[si]
	mov	bl, yBuf[si]
	clr	bh
	add	cx, bx
	add	dx, bx
	add	bx, ax
	mov	al, ds:[bx].YCC_LIMIT
	mov	es:[di+2], al
	mov	bx, cx
	mov	al, ds:[bx].YCC_LIMIT
	mov	bx, dx
	mov	ah, ds:[bx].YCC_LIMIT
	mov	es:[di], ax
	add	di, 3
	inc	si
	cmp	si, count
	jb	pixel
	mov	outPtr.offset, di
	jmp	chunkLoop
done:
	.leave
	ret
JPEG_YCC_RGB_ROW endp

; The same arguments; one Cb and one Cr for two pixels.

JPEG_YCC_RGB_ROW2 proc	far	yPtr:fptr, cbPtr:fptr, crPtr:fptr,
				outPtr:fptr, rowWidth:word, tableSeg:word
	uses	ds, es, si, di
yBuf	local	PART_SIZE dup (byte)
cbBuf	local	PART_SIZE/2 dup (byte)
crBuf	local	PART_SIZE/2 dup (byte)
count	local	word
	.enter
	cld
chunkLoop:
	mov	ax, PART_SIZE
	cmp	ax, rowWidth
	jbe	haveCount
	mov	ax, rowWidth
	tst	ax
	LONG jz	done
haveCount:
	mov	count, ax
	sub	rowWidth, ax
	segmov	es, ss
	mov	cx, ax
	CopyChunk yPtr, yBuf
	inc	ax
	shr	ax, 1
	mov	cx, ax
	CopyChunk cbPtr, cbBuf
	mov	cx, ax
	CopyChunk crPtr, crBuf
	mov	ds, tableSeg
	les	di, outPtr
	clr	si			; si = index of the chroma sample
pixelPair:
	GetChroma cbBuf[si], crBuf[si]
	push	si
	add	si, si
	push	dx, ax
	mov	bl, yBuf[si]
	clr	bh
	add	dx, bx
	add	ax, bx
	add	bx, cx
	mov	bl, ds:[bx].YCC_LIMIT
	xchg	bx, dx
	mov	dh, ds:[bx].YCC_LIMIT
	mov	es:[di], dx
	mov	bx, ax
	mov	al, ds:[bx].YCC_LIMIT
	mov	es:[di+2], al
	add	di, 3
	pop	dx, ax
	inc	si
	cmp	si, count
	jae	endOfChunk		; odd width
	mov	bl, yBuf[si]
	clr	bh
	add	dx, bx
	add	ax, bx
	add	bx, cx
	mov	cl, ds:[bx].YCC_LIMIT
	mov	bx, dx
	mov	ch, ds:[bx].YCC_LIMIT
	mov	es:[di], cx
	mov	bx, ax
	mov	al, ds:[bx].YCC_LIMIT
	mov	es:[di+2], al
	add	di, 3
	inc	si
	cmp	si, count
	jae	endOfChunk
	pop	si
	inc	si
	jmp	pixelPair
endOfChunk:
	pop	si
	mov	outPtr.offset, di
	jmp	chunkLoop
done:
	.leave
	ret
JPEG_YCC_RGB_ROW2 endp


;----------------------------------------------------------------------------
;		enlargement of the chroma (jdsample.c)
;----------------------------------------------------------------------------

; void jpeg_fancy_h2v2_row(JSAMPROW nearPtr, JSAMPROW farPtr, JSAMPROW out,
;	JDIMENSION width)	width = number of input samples, > 2
;
; The sum of a column is 3 * nearer line + further line.  Each output sample
; is 3/4 of the nearer and 1/4 of the further column; beyond the ends the
; first and the last column repeat.

JPEG_FANCY_H2V2_ROW proc far	nearPtr:fptr, farPtr:fptr, outPtr:fptr,
				rowWidth:word
	uses	ds, es, si, di
; the samples of the further line end at an address that PART_SIZE divides
farBuf	local	2*PART_SIZE dup (byte)
bufEnd	local	word
lastSum	local	word
thisSum	local	word
	.enter
	cld
	lea	ax, farBuf
	add	ax, 2*PART_SIZE
	and	ax, not (PART_SIZE-1)
	mov	bufEnd, ax
	;
	; the sum of the first column
	;
	lds	si, nearPtr
	lodsb
	clr	ah
	mov	nearPtr.offset, si
	mov	dx, ax
	add	ax, ax
	add	dx, ax
	lds	si, farPtr
	lodsb
	mov	farPtr.offset, si
	clr	ah
	add	dx, ax
	mov	thisSum, dx
	mov	lastSum, dx
	dec	rowWidth
chunkLoop:
	mov	cx, PART_SIZE
	cmp	cx, rowWidth
	jbe	haveCount
	mov	cx, rowWidth
	jcxz	lastColumn
haveCount:
	sub	rowWidth, cx
	segmov	es, ss
	mov	di, bufEnd
	sub	di, cx
	mov	bx, di			; ss:bx = samples of the further line
	lds	si, farPtr
	add	farPtr.offset, cx
	shr	cx, 1
	rep	movsw
	adc	cx, cx
	rep	movsb
	lds	si, nearPtr
	les	di, outPtr
	mov	cx, lastSum
	mov	dx, thisSum
	push	bp
column:
	mov	al, ds:[si]
	inc	si
	clr	ah
	mov	bp, ax
	add	ax, ax
	add	ax, bp
	add	al, ss:[bx]
	adc	ah, 0			; ax = sum of the next column
	inc	bx
	mov	bp, dx
	add	bp, bp
	add	bp, dx			; bp = 3 * this column
	add	cx, bp
	add	cx, 8
	shr	cx, 4			; cl = left sample
	add	bp, ax
	add	bp, 7
	shl	bp, 4
	and	bp, 0ff00h		; right sample
	or	cx, bp
	mov	es:[di], cx
	add	di, 2
	mov	cx, dx
	mov	dx, ax
	test	bl, PART_SIZE-1
	jnz	column
	pop	bp
	mov	lastSum, cx
	mov	thisSum, dx
	mov	nearPtr.offset, si
	mov	outPtr.offset, di
	jmp	chunkLoop
lastColumn:
	les	di, outPtr
	mov	dx, thisSum
	mov	ax, dx
	add	ax, ax
	add	ax, dx
	add	ax, lastSum
	add	ax, 8
	shr	ax, 4
	shl	dx, 2
	add	dx, 7
	shr	dx, 4
	mov	ah, dl
	stosw
	.leave
	ret
JPEG_FANCY_H2V2_ROW endp

; void jpeg_fancy_h2v1_row(JSAMPROW in, JSAMPROW out, JDIMENSION width)

JPEG_FANCY_H2V1_ROW proc far	inPtr:fptr, outPtr:fptr, rowWidth:word
	uses	ds, es, si, di
	.enter
	cld
	lds	si, inPtr
	les	di, outPtr
	lodsb
	clr	ah
	mov	dx, ax			; dx = this sample
	mov	cx, ax			; cx = last sample
	dec	rowWidth
	jz	lastSample
sample:
	mov	al, ds:[si]
	inc	si
	clr	ah			; ax = next sample
	mov	bx, dx
	add	bx, bx
	add	bx, dx
	add	cx, bx
	inc	cx
	shr	cx, 2
	add	bx, ax
	add	bx, 2
	shr	bx, 2
	mov	ch, bl
	mov	es:[di], cx
	add	di, 2
	mov	cx, dx
	mov	dx, ax
	dec	rowWidth
	jnz	sample
lastSample:
	mov	ax, dx
	add	ax, ax
	add	ax, dx
	add	ax, cx
	inc	ax
	shr	ax, 2
	mov	ah, dl
	stosw
	.leave
	ret
JPEG_FANCY_H2V1_ROW endp

; void jpeg_double_row(JSAMPROW in, JSAMPROW out, JDIMENSION width)

JPEG_DOUBLE_ROW	proc	far	inPtr:fptr, outPtr:fptr, rowWidth:word
	uses	ds, es, si, di
	.enter
	cld
	lds	si, inPtr
	les	di, outPtr
	mov	cx, rowWidth
	jcxz	done
sample:
	mov	al, ds:[si]
	inc	si
	mov	ah, al
	mov	es:[di], ax
	add	di, 2
	dec	cx
	jnz	sample
done:
	.leave
	ret
JPEG_DOUBLE_ROW	endp


;----------------------------------------------------------------------------
;		dithering (jquant1.c)
;----------------------------------------------------------------------------

; One pixel.  step = 1 from left to right, -1 from right to left.
; ax = error from the last pixel * 16, cx = belowerr, dx = bpreverr,
; es:si = errors of the column before, di = offset of the output

DitherPixel macro	step, clamp, inRange
	add	ax, es:[si+2*step]
	add	ax, 8
	sar	ax, 4
	lds	bx, inPtr
	mov	bl, ds:[bx]
	clr	bh
	add	bx, ax
	mov	ax, inStep
	add	inPtr.offset, ax
	tst	bh
	jnz	clamp			; not in 0...255
inRange:
	add	bx, bx
	mov	ds, tableSeg
	mov	bx, ds:[bx]		; bl = color, bh = error
	mov	ds, outPtr.segment
	add	ds:[di], bl
	mov	al, bh
	cbw				; ax = error
	mov	bx, ax
	add	bx, bx
	add	ax, bx			; 3 * error
	add	dx, ax
	mov	es:[si], dx
	add	ax, bx			; 5 * error
	add	cx, ax
	mov	dx, cx
	mov	cx, bx
	sar	cx, 1			; 1 * error
	add	ax, bx			; 7 * error
	add	si, 2*step
	add	di, step
	dec	rowWidth
endm

; bx = -256...-1: 0, bx = 256...511: 255

ClampPixel macro	clamp, inRange
clamp:
	mov	bl, bh
	sar	bl, 7
	not	bl
	clr	bh
	jmp	inRange
endm

; void jpeg_fs_dither_row(JSAMPROW in, JSAMPROW out, FSERRPTR errors,
;	word tableSegment, JDIMENSION width, int inStep)
; The table has a word for each value from 0 to 255: the color in the low
; byte, the error (signed) in the high byte.  inStep < 0: from right to left.

JPEG_FS_DITHER_ROW proc	far	inPtr:fptr, outPtr:fptr, errPtr:fptr,
				tableSeg:word, rowWidth:word, inStep:word
	uses	ds, es, si, di
	.enter
	les	si, errPtr
	mov	di, outPtr.offset
	clr	ax
	clr	cx
	clr	dx
	tst	inStep
	js	backward
forward:
	DitherPixel 1, clampForward, inRangeForward
	jnz	forward
	jmp	done
backward:
	DitherPixel -1, clampBackward, inRangeBackward
	jnz	backward
done:
	mov	es:[si], dx
	.leave
	ret

	ClampPixel clampForward, inRangeForward
	ClampPixel clampBackward, inRangeBackward
JPEG_FS_DITHER_ROW endp

	SetDefaultConvention

JpegCoreCode	ends
