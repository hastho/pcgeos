COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
FILE:		gapower.asm

DESCRIPTION:
	Calls an escape function of the video driver (monPower.def): power
	state of the monitor, and whether the graphics chip draws.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include	geos.def
include	heap.def
include	geode.def
include	resource.def
include	ec.def
include	driver.def
include	Internal/monPower.def

global	GAVIDEOESCAPE:far

GAPower	segment	resource
	SetGeosConvention

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		GAVIDEOESCAPE
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

C DECLARATION:	extern word _pascal GAVideoEscape(word code, word request);

PASS:		code	- VID_ESC_MONITOR_POWER or VID_ESC_ACCELERATION
		request	- for the function, in ax
RETURN:		ax	- from the function; 0: the driver does not know it

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
GAVIDEOESCAPE	proc	far	code:word, request:word
		uses	bx, cx, dx, si, di, ds, es
		.enter
		mov	ax, GDDT_VIDEO
		call	GeodeGetDefaultDriver
		tst	ax
		jz	done
		mov	bx, ax
		call	GeodeInfoDriver			; ds:si = info block
		mov	di, DRV_ESC_QUERY_ESC
		mov	ax, ss:[code]
		push	si, ds, bp
		call	ds:[si].DIS_strategy
		pop	si, ds, bp
		cmp	ax, ss:[code]
		mov	ax, 0				; keep the flags
		jne	done
		mov	ax, ss:[request]
		mov	di, ss:[code]
		push	bp
		call	ds:[si].DIS_strategy
		pop	bp
done:
		.leave
		ret
GAVIDEOESCAPE	endp

	SetDefaultConvention
GAPower	ends
