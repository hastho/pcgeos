COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	PC GEOS
MODULE:		NfsProbe
FILE:		u8shift.asm

AUTHOR:		Thomas Hass, Dec 2026

DESCRIPTION:
	64-bit shift helpers that Watcom calls for "long long << n" and
	"long long >> n" (unfs4 sizes and offsets, see stdint.h). The
	AnsiC library only has the 32-bit helpers.

	In:	ax:bx:cx:dx	value (ax = high word, dx = low word)
		si		shift count
	Out:	ax:bx:cx:dx	result
	Other registers do not change.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include geos.def

U8Code	segment resource

	global	__I8LS:far
	global	__I8RS:far

__I8LS	proc	far
	push	si
	cmp	si, 64
	jb	count
	mov	si, 64
count:
	tst	si
	jz	done
shift:
	shl	dx, 1
	rcl	cx, 1
	rcl	bx, 1
	rcl	ax, 1
	dec	si
	jnz	shift
done:
	pop	si
	ret
__I8LS	endp

__I8RS	proc	far
	push	si
	cmp	si, 64
	jb	count
	mov	si, 64
count:
	tst	si
	jz	done
shift:
	sar	ax, 1
	rcr	bx, 1
	rcr	cx, 1
	rcr	dx, 1
	dec	si
	jnz	shift
done:
	pop	si
	ret
__I8RS	endp

U8Code	ends
