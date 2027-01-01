COMMENT @----------------------------------------------------------------------

PROJECT:	zlib, GeoAccelerator Pack
FILE:		zlib386.asm

ROUTINES:
	INFLATE_FAST_386	decode literals and strings (inffast.c)
	ADLER32_386		checksum (adler32.c)

DESCRIPTION:
	The inner loops for reading compressed data.  They give the same
	results as the C code, which is compiled if ZLIB_386_ASM is not
	defined (see zlib386.h).

	The code uses the instructions of the 386, but only the 16-bit
	registers and not FS and GS, because GEOS 2 does not save the rest
	when it switches threads.

-----------------------------------------------------------------------------@

include stdapp.def
include product.def

.386

; inflate_fast_state in zlib386.h; INFFAST.c checks the size

InflateFastState	struct
    IFS_in		fptr.byte	; next byte of the input
    IFS_inLimit		word		; no new code above this offset
    IFS_out		fptr.byte	; next byte in the window
    IFS_outLimit	word		; no new code above this offset
    IFS_bitBuf		dword
    IFS_bitCount	word
    IFS_window		word		; offsets of the window
    IFS_windowEnd	word
    IFS_tableSeg	word		; segment of both tables
    IFS_litTable	word
    IFS_distTable	word
    IFS_litMask		word
    IFS_distMask	word
InflateFastState	ends

; inflate_huft in inftrees.h

InflateHuft	struct
    IH_op		byte		; operation or number of extra bits
    IH_bits		byte		; length of the code
    IH_base		word		; literal, length, distance or offset
InflateHuft	ends

IHO_VALUE	equ	16		; IH_op: length or distance
IHO_END		equ	32		; end of the block
IHO_SPECIAL	equ	64		; end or invalid code

; results of INFLATE_FAST_386
IFR_MORE	equ	0
IFR_END		equ	1
IFR_BAD_CODE	equ	2
IFR_BAD_DISTANCE equ	3

ADLER_BASE	equ	65521
ADLER_PART	equ	4096		; bytes before s2 is reduced

	SetGeosConvention

ZlibCoreCode	segment	public 'CODE'

global	INFLATE_FAST_386:far
global	ADLER32_386:far

; Remove cl bits from the bit buffer dx:ax.  ch = number of bits - 16; it is
; never negative after this, so that ax always has 16 valid bits.

DropBits macro
	local	enough
	shrd	ax, dx, cl
	shr	dx, cl
	sub	ch, cl
	jns	enough
	call	InflateRefill
enough:
endm

; bx += the next cl bits

AddExtra macro
	push	si
	mov	si, -1
	shl	si, cl
	not	si
	and	si, ax
	add	bx, si
	pop	si
endm

; unsigned _pascal inflate_fast_386(inflate_fast_state *state)
;
; The caller makes sure that there are 10 bytes of input and 258 bytes of
; space; one code needs 48 bits at most, and up to 31 bits wait in dx:ax.
;
; In the loop: ds = tables, es:di = window, si = input, ss:bp = variables

INFLATE_FAST_386 proc	far	state:fptr
	uses	ds, es, si, di
inSeg		local	word
inLimit		local	word
outLimit	local	word
winStart	local	word
winEnd		local	word
tableSeg	local	word
litTable	local	word
distTable	local	word
litMask		local	word
distMask	local	word
matchLen	local	word
	.enter
	lds	bx, state
	mov	ax, ds:[bx].IFS_in.segment
	mov	inSeg, ax
	mov	ax, ds:[bx].IFS_inLimit
	mov	inLimit, ax
	mov	ax, ds:[bx].IFS_outLimit
	mov	outLimit, ax
	mov	ax, ds:[bx].IFS_window
	mov	winStart, ax
	mov	ax, ds:[bx].IFS_windowEnd
	mov	winEnd, ax
	mov	ax, ds:[bx].IFS_tableSeg
	mov	tableSeg, ax
	mov	ax, ds:[bx].IFS_litTable
	mov	litTable, ax
	mov	ax, ds:[bx].IFS_distTable
	mov	distTable, ax
	mov	ax, ds:[bx].IFS_litMask
	mov	litMask, ax
	mov	ax, ds:[bx].IFS_distMask
	mov	distMask, ax
	les	di, ds:[bx].IFS_out
	mov	si, ds:[bx].IFS_in.offset
	mov	ax, ds:[bx].IFS_bitBuf.low
	mov	dx, ds:[bx].IFS_bitBuf.high
	mov	cx, ds:[bx].IFS_bitCount
	mov	ds, tableSeg
	;
	; Remove what is above the valid bits, and get at least 16.
	;
	mov	bx, -1
	sub	cl, 16
	mov	ch, cl			; ch = number of bits - 16
	jb	fewBits
	shl	bx, cl
	not	bx
	and	dx, bx
	jmp	nextCode
fewBits:
	add	cl, 16
	shl	bx, cl
	not	bx
	and	ax, bx
	clr	dx
	call	InflateRefill

nextCode:
	cmp	di, outLimit
	ja	stop
	cmp	si, inLimit
	ja	stop
	mov	bx, ax
	and	bx, litMask
	shl	bx, 2
	add	bx, litTable
	mov	cl, ds:[bx].IH_bits
	shrd	ax, dx, cl
	shr	dx, cl
	sub	ch, cl
	js	refillLiteral
haveLiteral:
	mov	cl, ds:[bx].IH_op
	tst	cl
	jnz	notLiteral
literal:
	mov	bl, ds:[bx].IH_base.low
	mov	es:[di], bl
	inc	di
	jmp	nextCode

refillLiteral:
	call	InflateRefill
	jmp	haveLiteral

stop:
	mov	bx, IFR_MORE
exit:
	push	bx
	mov	bl, ch
	clr	bh
	add	bx, 16			; number of bits
	mov	cx, bx
	lds	bx, state
	mov	ds:[bx].IFS_bitBuf.low, ax
	mov	ds:[bx].IFS_bitBuf.high, dx
	mov	ds:[bx].IFS_bitCount, cx
	mov	ds:[bx].IFS_in.offset, si
	mov	ds:[bx].IFS_out.offset, di
	pop	ax
	.leave
	ret

special:
	mov	bx, IFR_END
	test	cl, IHO_END
	jnz	exit
	mov	bx, IFR_BAD_CODE
	jmp	exit

	;
	; Not a literal: a length, a second table or the end.  cl = operation
	;
notLiteral:
	test	cl, IHO_VALUE
	jnz	lengthCode
	test	cl, IHO_SPECIAL
	jnz	special
	call	InflateSecondTable	; bx = new entry, its bits removed
	mov	cl, ds:[bx].IH_op
	tst	cl
	jz	literal
	jmp	notLiteral

lengthCode:
	mov	bx, ds:[bx].IH_base
	and	cl, 15
	jz	haveLength
	AddExtra
	DropBits
haveLength:
	mov	matchLen, bx
	;
	; The distance
	;
	mov	bx, ax
	and	bx, distMask
	shl	bx, 2
	add	bx, distTable
	mov	cl, ds:[bx].IH_bits
	DropBits
distance:
	mov	cl, ds:[bx].IH_op
	test	cl, IHO_VALUE
	jz	notDistance
	mov	bx, ds:[bx].IH_base
	and	cl, 15
	jz	haveDistance
	AddExtra
	DropBits
haveDistance:
	;
	; Copy matchLen bytes from bx bytes before di.
	;
	push	cx, si
	mov	cx, matchLen
	mov	si, di
	sub	si, winStart
	cmp	si, bx
	jb	aroundEnd
	mov	si, di
	sub	si, bx
	segmov	ds, es
	dec	bx
	jz	repeatByte
	shr	cx, 1
	jnc	evenLength
	movsb
evenLength:
	rep	movsw			; all right if the distance is >= 2
copied:
	pop	cx, si
	mov	ds, tableSeg
	jmp	nextCode

repeatByte:
	push	ax
	mov	al, ds:[si]
	mov	ah, al
	shr	cx, 1
	jnc	evenRepeat
	stosb
evenRepeat:
	rep	stosw
	pop	ax
	jmp	copied

aroundEnd:				; begins at the end of the window
	sub	si, bx
	neg	si			; number of bytes there
	mov	bx, si
	mov	si, winEnd
	sub	si, bx
	segmov	ds, es
	cmp	cx, bx
	jbe	lastPart
	sub	cx, bx
	xchg	cx, bx
	rep	movsb
	mov	cx, bx
	mov	si, winStart
lastPart:
	rep	movsb
	jmp	copied

notDistance:
	test	cl, IHO_SPECIAL
	jnz	badDistance
	call	InflateSecondTable
	jmp	distance
badDistance:
	mov	bx, IFR_BAD_DISTANCE
	jmp	exit
INFLATE_FAST_386 endp

; Go to the entry in a second table, and remove its bits.
; Pass: bx = entry, cl = number of bits for the index.  Return: bx
; Destroy: cl

InflateSecondTable proc	near
	push	si
	mov	si, -1
	shl	si, cl
	not	si
	and	si, ax
	add	si, ds:[bx].IH_base
	shl	si, 2
	add	bx, si
	pop	si
	mov	cl, ds:[bx].IH_bits
	DropBits
	ret
InflateSecondTable endp

; Put 16 more bits into dx:ax.  ch = number of bits - 16, negative; dx = 0
; Destroy: cl

InflateRefill proc near
	.enter	inherit	INFLATE_FAST_386
	push	bx
	mov	ds, inSeg
	mov	bx, ds:[si]
	add	si, 2
	mov	ds, tableSeg
	mov	cl, ch
	add	cl, 16
	shld	dx, bx, cl
	shl	bx, cl
	or	ax, bx
	add	ch, 16
	pop	bx
	.leave
	ret
InflateRefill endp

; uLong _pascal adler32_386(uLong adler, const Bytef *buf, uInt len)
;
; s1 is always below 65521, so 16 bits are enough for it.  In a group of 16
; bytes, the sum of the bytes and the sum of those sums fit in 16 bits too.

ADLER32_386 proc far	adler:dword, buf:fptr, len:word
	uses	ds, si, di
sum2	local	dword
part	local	word
	.enter
	lds	si, buf
	mov	di, adler.low		; di = s1
	cmp	di, ADLER_BASE
	jb	s1ok
	sub	di, ADLER_BASE
s1ok:
	mov	ax, adler.high
	mov	sum2.low, ax
	mov	sum2.high, 0
nextPart:
	mov	ax, len
	tst	ax
	LONG jz	done
	cmp	ax, ADLER_PART
	jbe	havePart
	mov	ax, ADLER_PART
havePart:
	sub	len, ax
	mov	part, ax
	sub	part, 16
	LONG jb	singles
sixteen:
	clr	ax, bx, cx
offs = 0
	rept	16
	mov	al, ds:[si+offs]
	add	bx, ax
	add	cx, bx
offs = offs+1
	endm
	add	si, 16
	mov	ax, di			; s2 += 16 * s1 + cx
	mov	dx, di
	shl	ax, 4
	shr	dx, 12
	add	ax, cx
	adc	dx, 0
	add	sum2.low, ax
	adc	sum2.high, dx
	add	di, bx			; s1 += bx
	jc	reduce
	cmp	di, ADLER_BASE
	jb	reduced
reduce:
	sub	di, ADLER_BASE
reduced:
	sub	part, 16
	LONG jae	sixteen
singles:
	mov	cx, part
	add	cx, 16
	jz	partDone
	clr	ax
single:
	lodsb
	add	di, ax
	jc	reduce1
	cmp	di, ADLER_BASE
	jb	reduced1
reduce1:
	sub	di, ADLER_BASE
reduced1:
	add	sum2.low, di
	adc	sum2.high, 0
	loop	single
partDone:
	mov	bx, ADLER_BASE		; s2 %= 65521
	clr	dx
	mov	ax, sum2.high
	div	bx
	mov	ax, sum2.low
	div	bx
	mov	sum2.low, dx
	mov	sum2.high, 0
	jmp	nextPart
done:
	mov	dx, sum2.low
	mov	ax, di
	.leave
	ret
ADLER32_386 endp

ZlibCoreCode	ends
