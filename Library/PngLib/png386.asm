COMMENT @----------------------------------------------------------------------

PROJECT:	PNG library, GeoAccelerator Pack
FILE:		png386.asm

ROUTINES:
	PNG_UNFILTER_386	undo the filter of one line

DESCRIPTION:
	The inner loops of the PNG import.  They give the same results as
	the C code, which is compiled if PNG_386_ASM is not defined (see
	common.h).

	The code uses the instructions of the 386, but only the 16-bit
	registers and not FS and GS, because GEOS 2 does not save the rest
	when it switches threads.

-----------------------------------------------------------------------------@

include stdapp.def
include product.def

.386

; filter types
PF_SUB		equ	1
PF_UP		equ	2
PF_AVERAGE	equ	3
PF_PAETH	equ	4

	SetGeosConvention

PngCoreCode	segment	public 'CODE'

global	PNG_UNFILTER_386:far

; void _pascal png_unfilter_386(byte *row, byte *previous, word pixelSize,
;				word size, word filter)
;
; row is behind the filter byte.  pixelSize is at least 1.  Before the first
; pixel, and in the line before the first one, all bytes are 0.

PNG_UNFILTER_386 proc	far	row:fptr, previous:fptr, pixelSize:word,
				rowSize:word, filter:word
	uses	ds, es, si, di
rowEnd	local	word
	.enter
	lds	si, row
	les	di, previous
	mov	bx, pixelSize
	mov	cx, rowSize
	cmp	bx, cx
	LONG ja	done
	mov	ax, filter
	cmp	ax, PF_SUB
	je	subFilter
	cmp	ax, PF_UP
	LONG je	upFilter
	cmp	ax, PF_AVERAGE
	LONG je	average
	cmp	ax, PF_PAETH
	LONG jne done
	;
	; Paeth: the nearest of left, up and up left to left + up - up left.
	; With low and high = the smaller and the larger one of left and up,
	; that is low if up left >= high, high if up left <= low; between
	; them, one of the two if it is at least twice as far from up left as
	; the other, else up left.  The first pixel has only up.
	;
	mov	ax, si
	add	ax, cx
	sub	ax, bx
	mov	rowEnd, ax		; end for the pixel to the left
	push	si, di
	mov	cx, bx
	call	PngAddUp
	pop	si, di
	cmp	si, rowEnd
	LONG jae done
paeth:
	mov	al, ds:[si]		; left
	mov	ah, es:[bx][di]		; up
	mov	dl, es:[di]		; up left
	inc	di
	cmp	al, ah
	jbe	ordered
	xchg	al, ah
ordered:				; al = low, ah = high
	cmp	dl, ah
	jae	addLow
	cmp	dl, al
	jbe	addHigh
	mov	dh, ah
	sub	dh, dl			; dh = high - up left
	mov	cl, dl
	sub	cl, al			; cl = up left - low
	mov	ch, cl
	shr	ch, 1
	cmp	dh, ch			; 2 * dh <= cl: low
	jbe	addLow
	shr	dh, 1
	cmp	cl, dh			; 2 * cl <= dh: high
	jbe	addHigh
	add	ds:[bx][si], dl
	inc	si
	cmp	si, rowEnd
	jb	paeth
	jmp	done
addHigh:
	mov	al, ah
addLow:
	add	ds:[bx][si], al
	inc	si
	cmp	si, rowEnd
	jb	paeth
	jmp	done

	;
	; Sub: add left.
	;
subFilter:
	sub	cx, bx
	jz	done
	cmp	bx, 3
	je	sub3
	cmp	bx, 1
	je	sub1
subNext:
	mov	al, ds:[si]
	add	ds:[bx][si], al
	inc	si
	loop	subNext
	jmp	done
sub1:
	mov	al, ds:[si]
sub1Next:
	inc	si
	add	al, ds:[si]
	mov	ds:[si], al
	loop	sub1Next
	jmp	done
sub3:					; RGB: keep the last pixel
	mov	al, ds:[si]
	mov	ah, ds:[si+1]
	mov	dl, ds:[si+2]
sub3Next:
	add	si, 3
	add	al, ds:[si]
	mov	ds:[si], al
	add	ah, ds:[si+1]
	mov	ds:[si+1], ah
	add	dl, ds:[si+2]
	mov	ds:[si+2], dl
	sub	cx, 3
	ja	sub3Next
	jmp	done

	;
	; Up: add the line before.
	;
upFilter:
	call	PngAddUp
	jmp	done

	;
	; Average: add (left + up) / 2.
	;
average:
	sub	cx, bx
	push	cx
	mov	cx, bx
	push	si, di
averageFirst:
	mov	al, es:[di]
	inc	di
	shr	al, 1
	add	ds:[si], al
	inc	si
	loop	averageFirst
	pop	si, di
	pop	cx
	jcxz	done
averageNext:
	mov	al, ds:[si]
	add	al, es:[bx][di]
	rcr	al, 1
	add	ds:[bx][si], al
	inc	si
	inc	di
	loop	averageNext
done:
	.leave
	ret
PNG_UNFILTER_386 endp

; ds:si += es:di, cx bytes (not 0).  Destroy: ax, cx, dx, si, di

PngAddUp proc	near
	shr	cx, 1
	jnc	pairs
	mov	al, es:[di]
	inc	di
	add	ds:[si], al
	inc	si
pairs:
	jcxz	done
next:
	mov	ax, es:[di]
	mov	dx, ds:[si]
	add	di, 2
	add	al, dl
	add	ah, dh
	mov	ds:[si], ax
	add	si, 2
	dec	cx
	jnz	next
done:
	ret
PngAddUp endp

PngCoreCode	ends
