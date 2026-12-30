COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
FILE:		garetrace.asm

DESCRIPTION:
	Waits for the vertical retrace, so that the monitor does not show
	a step of the logo half done.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include	geos.def
include	heap.def
include	geode.def
include	resource.def
include	ec.def

.ioenable

GA_STATUS_PORT	=	3dah		; VGA input status 1
GA_VSYNC	=	8		;  vertical retrace
GA_MAX_READS	=	60000		; a read takes about 1 us or less on
					;  the ISA bus: at least one picture

global	GAWAITRETRACE:far

GARetrace	segment	resource
	SetGeosConvention

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		GAWAITRETRACE
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

C DECLARATION:	extern Boolean _pascal GAWaitRetrace(void);

RETURN:		ax	- TRUE: a retrace has just begun
			  FALSE: none came, do not ask again

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
GAWAITRETRACE	proc	far
		uses	cx, dx
		.enter
		mov	dx, GA_STATUS_PORT
		mov	cx, GA_MAX_READS
inside:						; one that is half over
		in	al, dx			;  is too short
		test	al, GA_VSYNC
		loopnz	inside
		jnz	none
		mov	cx, GA_MAX_READS
outside:
		in	al, dx
		test	al, GA_VSYNC
		loopz	outside
		jz	none
		mov	ax, TRUE
done:
		.leave
		ret
none:
		clr	ax
		jmp	done
GAWAITRETRACE	endp

	SetDefaultConvention
GARetrace	ends
