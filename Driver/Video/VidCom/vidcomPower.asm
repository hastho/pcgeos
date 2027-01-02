COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
MODULE:		Video drivers
FILE:		vidcomPower.asm

DESCRIPTION:
	Escape function for the power states of the monitor (DPMS).  It uses
	function 4F10h of the VESA BIOS (VBE/PM 1.0).  And one that tells
	whether the graphics chip draws.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include	Internal/monPower.def

VBE_POWER	=	0x4f10		; bl: 0 = report, 1 = set state (bh)
VBE_OK		=	0x004f


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		VidEscMonitorPower
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set the power state of the monitor, or ask for the states.

CALLED BY:	VidEscape
PASS:		ax	- MONITOR_POWER_QUERY or state
RETURN:		ax	- query: states that the card has, 0 for none
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		VidEscape does not take the semaphore of the driver, so this
		routine does: no other thread may draw during the BIOS call.

		The result of "set state" is of no use: the BIOS of the S3
		Vision864, 868, 968 and Trio64 reports an error for "on", but
		does it.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
VidEscMonitorPower	proc	near
		uses	bx, cx, dx, si, di, bp, ds, es
		.enter
		FastPSem1	cs, videoSem, MP_P1, MP_P2

		mov	cx, ax				; cx = request
		mov	dx, 0x3c4			; keep the index
		in	al, dx				;  registers: the
		push	ax				;  drawing code sets
		mov	dl, 0xce			;  some only once
		in	al, dx
		push	ax
		mov	dl, 0xd4
		in	al, dx
		push	ax
		push	cx

		clr	bx, di
		mov	es, di				; no buffer
		cmp	cx, MONITOR_POWER_QUERY
		je	callBIOS
		mov	bh, cl
		inc	bx				; bl = 1: set
callBIOS:
		mov	ax, VBE_POWER
		int	VIDEO_BIOS

		pop	cx
		cmp	cx, MONITOR_POWER_QUERY
		jne	haveResult
		clr	cx				; cx = result
		cmp	ax, VBE_OK
		jne	haveResult
		mov	cl, bh
		andnf	cl, MONITOR_POWER_STANDBY or MONITOR_POWER_SUSPEND \
				or MONITOR_POWER_OFF
haveResult:
		pop	ax
		mov	dx, 0x3d4
		out	dx, al
		pop	ax
		mov	dl, 0xce
		out	dx, al
		pop	ax
		mov	dl, 0xc4
		out	dx, al
		mov	ax, cx

		FastVSem1	cs, videoSem, MP_V1, MP_V2
		.leave
		ret

		FastPSem2	cs, videoSem, MP_P1, MP_P2
		FastVSem2	cs, videoSem, MP_V1, MP_V2
VidEscMonitorPower	endp

ifdef	ACC_ENGINE

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		VidEscAcceleration
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Tell what the graphics chip draws in the current mode.

CALLED BY:	VidEscape
PASS:		nothing
RETURN:		ax	- AEO_ bits, 0 if the CPU draws everything
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
VidEscAcceleration	proc	near
		clr	ah
		mov	al, cs:[accEngineUsable]
		ret
VidEscAcceleration	endp

endif
