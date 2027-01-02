COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoSketch
FILE:		Fast/fastManager.asm

AUTHOR:		OpenCode/Thomas Hass
AI USE:		AI-generated (Claude), to be reviewed by the author

DESCRIPTION:
	Routines that run often or need 64 bits. This is an own folder,
	because mkmf makes one Esp module of each folder with .asm files,
	with this file as its source. ATTENTION: do not name the folder
	Asm, then the variable ASM of the makefile is wrong.

	ATTENTION: this needs a 386. The thread switch of the kernel keeps
	the upper halves of the registers (SUPPORT_32BIT_DATA_REGS).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

		include	stdapp.def
		SetGeosConvention
.386

CadSnapCurve		struct		; same as in snapidx.goh
    CSU_bounds		Rectangle
    CSU_isCircle	word		; from here on CadCurve, cadcurve.goh
    CSU_point		PointDWFixed
    CSU_unit		dword 2 dup (?)
    CSU_radius		sdword
    CSU_start		sdword
    CSU_length		sdword
CadSnapCurve		ends

CadAsmCode	segment	public 'CODE'

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		CadMulDiv
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Get a * b / divisor, rounded to the nearest number.

C DECLARATION:	sdword _pascal CadMulDiv(sdword a, sdword b, sdword divisor)

RETURN:		dx:ax - result. 7fffffffh with the correct sign if it is too
			large, or if the divisor is 0.
DESTROYED:	cx, es

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
global CADMULDIV:far
CADMULDIV	proc	far	a:sdword, b:sdword, divisor:sdword
	uses	bx, si
	.enter
	mov	eax, a
	mov	edx, b
	mov	ebx, divisor

	mov	ecx, eax		; bit 31 of ecx = sign of the result
	xor	ecx, edx
	xor	ecx, ebx

	; ATTENTION: Esp writes "test edx, edx" without the 32-bit prefix.
	; Use "or".
	or	eax, eax
	jns	positiveA
	neg	eax
positiveA:
	or	edx, edx
	jns	positiveB
	neg	edx
positiveB:
	or	ebx, ebx
	jns	positiveDivisor
	neg	ebx
positiveDivisor:
	mul	edx			; edx:eax = product

	mov	esi, ebx		; round: add one half of the divisor
	shr	esi, 1
	add	eax, esi
	adc	edx, 0

	cmp	edx, ebx		; this also finds the divisor 0
	jae	overflow
	div	ebx
	or	eax, eax
	jns	setSign
overflow:
	mov	eax, 7fffffffh
setSign:
	or	ecx, ecx
	jns	done
	neg	eax
done:
	mov	edx, eax		; C needs the result in dx:ax
	shr	edx, 16
	.leave
	ret
CADMULDIV	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		CadCurveScan
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find the first curve with bounds that touch a rectangle.

C DECLARATION:	word _pascal CadCurveScan(CadSnapCurve *curvesP,
				word count, Rectangle *rectP)

RETURN:		ax - position of the curve, or count
DESTROYED:	bx, cx, dx, es

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
global CADCURVESCAN:far
CADCURVESCAN	proc	far	curvesP:fptr, curveCount:word, rectP:fptr
	uses	ds, si, di
	.enter
	mov	cx, curveCount
	jcxz	done

	lds	si, rectP
	mov	ax, ds:[si].R_left
	mov	bx, ds:[si].R_top
	mov	dx, ds:[si].R_right
	mov	di, ds:[si].R_bottom
	lds	si, curvesP

scan:
	cmp	ds:[si].CSU_bounds.R_left, dx
	jg	next
	cmp	ds:[si].CSU_bounds.R_right, ax
	jl	next
	cmp	ds:[si].CSU_bounds.R_top, di
	jg	next
	cmp	ds:[si].CSU_bounds.R_bottom, bx
	jge	done
next:
	add	si, size CadSnapCurve
	dec	cx
	jnz	scan
done:
	mov	ax, curveCount
	sub	ax, cx			; cx = curves that are left
	.leave
	ret
CADCURVESCAN	endp

CadAsmCode	ends
