COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
FILE:		padriver.asm

DESCRIPTION:
	Asks the video driver for the power states of the monitor.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include	geos.def
include	heap.def
include	geode.def
include	resource.def
include	ec.def
include	driver.def
include	Internal/monPower.def

global	PAPOWERSTATES:far

PADriver	segment	resource
	SetGeosConvention

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		PAPOWERSTATES
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

C DECLARATION:	extern word _pascal PAPowerStates(void);

RETURN:		ax	- states as bits; 0: the driver does not know the
			  function, or the BIOS of the card cannot do it

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
PAPOWERSTATES	proc	far
		uses	bx, cx, dx, si, di, ds, es
		.enter
		mov	ax, GDDT_VIDEO
		call	GeodeGetDefaultDriver
		tst	ax
		jz	done
		mov	bx, ax
		call	GeodeInfoDriver			; ds:si = info block
		mov	di, DRV_ESC_QUERY_ESC
		mov	ax, VID_ESC_MONITOR_POWER
		push	si, ds
		call	ds:[si].DIS_strategy
		pop	si, ds
		cmp	ax, VID_ESC_MONITOR_POWER
		mov	ax, 0				; keep the flags
		jne	done
		mov	ax, MONITOR_POWER_QUERY
		mov	di, VID_ESC_MONITOR_POWER
		call	ds:[si].DIS_strategy
done:
		.leave
		ret
PAPOWERSTATES	endp

	SetDefaultConvention
PADriver	ends
