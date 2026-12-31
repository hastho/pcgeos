COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
FILE:		gapower.asm

DESCRIPTION:
	Asks the video driver to set the power state of the monitor (DPMS).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include	geos.def
include	heap.def
include	geode.def
include	resource.def
include	ec.def
include	driver.def
include	Internal/monPower.def

global	GAMONITORPOWER:far

GAPower	segment	resource
	SetGeosConvention

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		GAMONITORPOWER
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

C DECLARATION:	extern word _pascal GAMonitorPower(word request);

PASS:		request	- MONITOR_POWER_QUERY or a state
RETURN:		ax	- query: states of the card as bits; 0: the driver
			  does not know the function, or the BIOS of the card
			  cannot do it

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
GAMONITORPOWER	proc	far	request:word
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
		push	si, ds, bp
		call	ds:[si].DIS_strategy
		pop	si, ds, bp
		cmp	ax, VID_ESC_MONITOR_POWER
		mov	ax, 0				; keep the flags
		jne	done
		mov	ax, ss:[request]
		mov	di, VID_ESC_MONITOR_POWER
		push	bp
		call	ds:[si].DIS_strategy
		pop	bp
done:
		.leave
		ret
GAMONITORPOWER	endp

	SetDefaultConvention
GAPower	ends
