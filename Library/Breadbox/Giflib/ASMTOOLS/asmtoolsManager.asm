COMMENT @----------------------------------------------------------------------

PROJECT:	GIF library, GeoAccelerator Pack
FILE:		asmtoolsManager.asm

ROUTINES:
	GIFLZWDECODE		LZW decoding, until a line is complete
	GIFPACKNIBBLES	make 4-bit pixels from bytes
	GIFPACKMONO		make 1-bit pixels from bytes
	GIFPACKMASK		make the mask of a line

DESCRIPTION:
	The inner loops of the GIF import.

	The code uses the instructions of the 386, but only the 16-bit
	registers and not FS and GS, because GEOS 2 does not save the rest
	when it switches threads.

-----------------------------------------------------------------------------@

include stdapp.def
include product.def

.386

; gifLzw in gifasm.h.  Codes are stored as offsets in the table: code * 4.

GifLzw	struct
    GL_in		fptr.byte	; next byte of the codes
    GL_inLeft		word		; number of bytes there
    GL_bitBuf		dword
    GL_bitCount		word
    GL_table		fptr		; GifLzwTable, offset 0
    GL_out		fptr.byte	; next pixel, one byte each
    GL_outLeft		word		; pixels until the end of the line
    GL_pending		word		; rest of a string: offset, size
    GL_pendingSize	word
    GL_clear		word		; clear code
    GL_free		word		; next new code; 0 = after clear
    GL_max		word		; longer codes from here
    GL_old		word		; last code
    GL_codeMask		word
    GL_codeSize		byte		; number of bits of a code
    GL_initSize		byte		; the same after clear
    GL_firstPixel	byte		; of the last string
    GL_pixelMask	byte
GifLzw	ends

GifLzwEntry	struct
    GLE_prefix		word		; code of the string before
    GLE_pixel		byte		; last pixel
    GLE_unused		byte
GifLzwEntry	ends

NUM_CODES	equ	4096
TABLE_END	equ	NUM_CODES * (size GifLzwEntry)
STRING_END	equ	TABLE_END + NUM_CODES	; strings are made backwards

; results of GIFLZWDECODE
GLR_LINE	equ	0		; GL_outLeft = 0
GLR_INPUT	equ	1		; GL_inLeft = 0, more needed
GLR_END		equ	2		; end code

	SetGeosConvention

GifCoreCode	segment	public 'CODE'

global	GIFLZWDECODE:far
global	GIFPACKNIBBLES:far
global	GIFPACKMONO:far
global	GIFPACKMASK:far

; word _pascal gifLzwDecode(gifLzw *lzw)
;
; In the loop: dx:ax = bits, ch = number of bits, ds = table, es:di = pixels

GIFLZWDECODE proc	far	lzw:fptr
	uses	ds, es, si, di
inPtr		local	fptr
inLeft		local	word
outLeft		local	word
clearCode	local	word
endCode		local	word
freeCode	local	word
maxCode		local	word
oldCode		local	word
newOld		local	word
codeMask	local	word
codeSize	local	byte
firstPixel	local	byte
pixelMask	local	byte
	.enter
	lds	bx, lzw
	movdw	inPtr, ds:[bx].GL_in, ax
	mov	ax, ds:[bx].GL_inLeft
	mov	inLeft, ax
	mov	ax, ds:[bx].GL_outLeft
	mov	outLeft, ax
	mov	ax, ds:[bx].GL_clear
	mov	clearCode, ax
	add	ax, size GifLzwEntry
	mov	endCode, ax
	mov	ax, ds:[bx].GL_free
	mov	freeCode, ax
	mov	ax, ds:[bx].GL_max
	mov	maxCode, ax
	mov	ax, ds:[bx].GL_old
	mov	oldCode, ax
	mov	ax, ds:[bx].GL_codeMask
	mov	codeMask, ax
	mov	al, ds:[bx].GL_codeSize
	mov	codeSize, al
	mov	al, ds:[bx].GL_firstPixel
	mov	firstPixel, al
	mov	al, ds:[bx].GL_pixelMask
	mov	pixelMask, al
	les	di, ds:[bx].GL_out
	mov	ax, ds:[bx].GL_bitBuf.low
	mov	dx, ds:[bx].GL_bitBuf.high
	mov	ch, ds:[bx].GL_bitCount.low
	mov	si, ds:[bx].GL_pending
	push	ds:[bx].GL_pendingSize
	mov	ds, ds:[bx].GL_table.segment
	pop	bx
	tst	bx			; rest of a string?
	LONG jnz copyString

nextCode:
	mov	cl, codeSize
	cmp	ch, cl
	LONG jb	refill
	mov	bx, ax
	and	bx, codeMask
	shrd	ax, dx, cl
	shr	dx, cl
	sub	ch, cl
	shl	bx, 2			; bx = offset in the table
	cmp	bx, clearCode
	LONG je	clear
	cmp	bx, endCode
	LONG je	finished
	mov	si, STRING_END
	mov	newOld, bx
	cmp	bx, freeCode
	LONG jae notInTable
	;
	; Follow the string from the end to its first pixel.
	;
	cmp	bx, clearCode
	jb	firstByte
next:
	mov	cl, ds:[bx].GLE_pixel
	dec	si
	mov	ds:[si], cl
	mov	bx, ds:[bx].GLE_prefix
	cmp	bx, clearCode
	jae	next
firstByte:
	shr	bx, 2
	and	bl, pixelMask
	mov	firstPixel, bl
	dec	si
	mov	ds:[si], bl
	;
	; A new string: the last one and this pixel.
	;
	mov	cl, bl
	mov	bx, freeCode
	cmp	bx, TABLE_END
	jae	tableFull
	mov	ds:[bx].GLE_pixel, cl
	push	oldCode
	pop	ds:[bx].GLE_prefix
	add	bx, size GifLzwEntry
	mov	freeCode, bx
	cmp	bx, maxCode
	jb	tableFull
	cmp	codeSize, 12
	jae	tableFull
	inc	codeSize
	shl	maxCode, 1
	shl	codeMask, 1
	inc	codeMask
tableFull:
	mov	bx, newOld
	mov	oldCode, bx
	mov	bx, STRING_END
	sub	bx, si
	;
	; Copy bx bytes from si, to the end of the line at most.
	;
copyString:
	push	cx
	mov	cx, bx
	cmp	cx, outLeft
	jbe	fits
	mov	cx, outLeft
fits:
	sub	bx, cx			; bx = bytes for the next line
	sub	outLeft, cx
	cmp	cx, 16
	jae	words
	rep	movsb
copied:
	pop	cx
	cmp	outLeft, 0
	LONG jne	nextCode
	mov	cl, GLR_LINE
	jmp	exit
words:
	shr	cx, 1
	rep	movsw
	adc	cx, cx
	rep	movsb
	jmp	copied

	;
	; The string that is made only now: the last one and its first pixel.
	; A higher code is an error; the same string is as good as any.
	;
notInTable:
	mov	bx, freeCode
	tst	bx
	jz	afterClear
	mov	newOld, bx
	mov	cl, firstPixel
	dec	si
	mov	ds:[si], cl
	mov	bx, oldCode
	cmp	bx, clearCode
	LONG jae	next
	jmp	firstByte

afterClear:				; a single pixel
	mov	bx, newOld
	shr	bx, 2
	and	bl, pixelMask
	mov	firstPixel, bl
	dec	si
	mov	ds:[si], bl
	mov	bx, newOld
	cmp	bx, clearCode
	jb	haveOld
	mov	bl, firstPixel		; an error
	clr	bh
	shl	bx, 2
haveOld:
	mov	oldCode, bx
	mov	bx, endCode
	add	bx, size GifLzwEntry
	mov	freeCode, bx
	mov	bx, 1
	jmp	copyString

clear:
	mov	freeCode, 0
	shl	bx, 1
	mov	maxCode, bx
	shr	bx, 2
	dec	bx
	mov	codeMask, bx
	push	es
	les	si, lzw
	mov	cl, es:[si].GL_initSize
	pop	es
	mov	codeSize, cl
	jmp	nextCode

	;
	; Get 16 bits if there are 2 bytes.  There are 11 bits now at most.
	;
refill:
	cmp	inLeft, 1
	jb	needInput
	mov	cl, ch
	push	es
	les	si, inPtr
	mov	bx, es:[si]
	pop	es
	je	oneByte			; (flags of the comparison)
	add	inPtr.offset, 2
	sub	inLeft, 2
	add	ch, 16
	jmp	addBits
oneByte:
	clr	bh
	inc	inPtr.offset
	dec	inLeft
	add	ch, 8
addBits:
	shld	dx, bx, cl
	shl	bx, cl
	or	ax, bx
	jmp	nextCode

needInput:
	clr	bx
	mov	cl, GLR_INPUT
	jmp	exit
finished:
	clr	bx
	mov	cl, GLR_END
	;
	; bx = rest of the string at si, cl = result
	;
exit:
	push	cx
	push	bx
	lds	bx, lzw
	pop	ds:[bx].GL_pendingSize
	mov	ds:[bx].GL_pending, si
	mov	ds:[bx].GL_bitBuf.low, ax
	mov	ds:[bx].GL_bitBuf.high, dx
	mov	ds:[bx].GL_bitCount.low, ch
	mov	ax, inPtr.offset
	mov	ds:[bx].GL_in.offset, ax
	mov	ax, inLeft
	mov	ds:[bx].GL_inLeft, ax
	mov	ds:[bx].GL_out.offset, di
	mov	ax, outLeft
	mov	ds:[bx].GL_outLeft, ax
	mov	ax, freeCode
	mov	ds:[bx].GL_free, ax
	mov	ax, maxCode
	mov	ds:[bx].GL_max, ax
	mov	ax, oldCode
	mov	ds:[bx].GL_old, ax
	mov	ax, codeMask
	mov	ds:[bx].GL_codeMask, ax
	mov	al, codeSize
	mov	ds:[bx].GL_codeSize, al
	mov	al, firstPixel
	mov	ds:[bx].GL_firstPixel, al
	pop	ax
	clr	ah			; ax = result
	.leave
	ret
GIFLZWDECODE endp

; void _pascal gifPackNibbles(const byte *src, byte *dst, word count)

GIFPACKNIBBLES proc	far	src:fptr, dst:fptr, count:word
	uses	ds, es, si, di
	.enter
	lds	si, src
	les	di, dst
	mov	cx, count
	shr	cx, 1
	pushf
	jz	last
next:
	lodsw
	and	ax, 0f0fh
	shl	al, 4
	or	al, ah
	stosb
	dec	cx
	jnz	next
last:
	popf
	jnc	done
	lodsb
	shl	al, 4
	stosb
done:
	.leave
	ret
GIFPACKNIBBLES endp

; Make a bit in ah from each of cx pixels (not 0) at ds:si, 8 for each byte
; at es:di.  The instructions in the macro set the carry flag from al.

PackBits macro	toCarry, finishByte
	local	nextByte, nextBit, partial
nextByte:
	mov	bl, 8
	cmp	cx, 8
	jb	partial
nextBit:
	lodsb
	toCarry
	rcl	ah, 1
	dec	bl
	jnz	nextBit
	finishByte
	mov	es:[di], ah
	inc	di
	sub	cx, 8
	jnz	nextByte
	jmp	done
partial:
	lodsb
	toCarry
	rcl	ah, 1
	dec	bl
	loop	partial
	finishByte
	mov	cl, bl
	shl	ah, cl
	mov	es:[di], ah
endm

; void _pascal gifPackMono(const byte *src, byte *dst, word count,
;			   word invert)		; invert = 0 or 0xff

GIFPACKMONO proc	far	src:fptr, dst:fptr, count:word, invert:word
	uses	ds, es, si, di
	.enter
	lds	si, src
	les	di, dst
	mov	dx, invert
	mov	cx, count
	jcxz	done
	PackBits <shr al, 1>, <xor ah, dl>
done:
	.leave
	ret
GIFPACKMONO endp

; carry = pixel is not transparent

MaskBit macro
	sub	al, dl
	neg	al
endm

; void _pascal gifPackMask(const byte *src, byte *dst, word count,
;			   word transparent)

GIFPACKMASK proc	far	src:fptr, dst:fptr, count:word,
				transparent:word
	uses	ds, es, si, di
	.enter
	lds	si, src
	les	di, dst
	mov	dx, transparent
	mov	cx, count
	jcxz	done
	PackBits <MaskBit>, <>
done:
	.leave
	ret
GIFPACKMASK endp

GifCoreCode	ends
