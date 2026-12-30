COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	GeoAccelerator Pack
FILE:		monpower.asm

DESCRIPTION:
	Resident program that puts the monitor to sleep when there was no
	input for some time, and wakes it with the next input.  The video
	driver sets the power state (VID_ESC_MONITOR_POWER).

	The times are in the ini file, in minutes; 0 or no key: never.

	    [screen 0]
	    monitorStandby = 10
	    monitorSuspend = 20
	    monitorOff = 30

	An input monitor sees every key and mouse event.  It works like that
	in GEOS 2.01 too, where the kernel does not tell when the screen
	saver starts.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include	stdapp.def
include	initfile.def
include	timer.def
include	driver.def
include	Internal/im.def
include	Internal/videoDr.def
include	Internal/monPower.def

TICKS_PER_CHECK	=	60		; one second
SECONDS_PER_MINUTE =	60
MAX_MINUTES	=	999		; the products fit in one word
READ_INTERVAL	=	16		; read the ini file every 16 seconds

MPProcessClass	class	GenProcessClass
MSG_MP_CHECK		message
;	Timer: one second is over.

MSG_MP_WAKE		message
;	Input while the monitor sleeps.
MPProcessClass	endc

include	monpower.rdef

idata	segment

MPProcessClass	mask CLASSF_NEVER_SAVED

screenCat	char	"screen0", 0	; GEOS ignores the space of [screen 0]
standbyKey	char	"monitorStandby", 0
suspendKey	char	"monitorSuspend", 0
offKey		char	"monitorOff", 0

inputMonitor	Monitor	<>

idata	ends

udata	segment

running		byte			; the monitor is installed
states		byte			; states that the card has
curState	byte			; state of the monitor
inputSeen	byte			; input since the last check
wakeSent	byte			; MSG_MP_WAKE is on the way
idleSeconds	word			; time without input

standbyTime	word			; minutes, 0 = never
suspendTime	word
offTime		word

timerHandle	hptr
timerID		word

udata	ends

;------------------------------------------------------------------------------
;		Fixed code: the input manager calls it
;------------------------------------------------------------------------------

MPFixed	segment	resource

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MPInputRoutine
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Note that there was input.

CALLED BY:	input manager, on its thread
PASS:		al	- MonitorFlags
		di	- event type; cx, dx, bp, si - its data
		ds	- segment of inputMonitor (dgroup)
RETURN:		al	- unchanged: the event goes on
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

MPInputRoutine	proc	far
		test	al, mask MF_DATA
		jz	done

		; The system sends pointer events without a movement.

		cmp	di, MSG_IM_PTR_CHANGE
		jne	input
		test	bp, mask PI_absX or mask PI_absY
		jnz	input
		push	cx
		or	cx, dx
		pop	cx
		jz	done
input:
		mov	ds:[inputSeen], TRUE
		tst	ds:[curState]
		jz	done
		tst	ds:[wakeSent]
		jnz	done
		mov	ds:[wakeSent], TRUE
		push	ax, bx, di
		mov	bx, handle 0
		mov	ax, MSG_MP_WAKE
		mov	di, mask MF_FORCE_QUEUE
		call	ObjMessage
		pop	ax, bx, di
done:
		ret
MPInputRoutine	endp

MPFixed	ends

;------------------------------------------------------------------------------
;		Movable code
;------------------------------------------------------------------------------

MPCode	segment	resource

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MPCallDriver
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Call the escape function of the video driver.

CALLED BY:	INTERNAL
PASS:		ax	- MONITOR_POWER_QUERY or state
RETURN:		ax	- states that the card has (query); 0 if the driver
			  does not know the function
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

MPCallDriver	proc	near
		uses	bx, cx, dx, si, di, ds
		.enter
		mov	cx, ax				; cx = request
		mov	ax, GDDT_VIDEO
		call	GeodeGetDefaultDriver		; ax = driver
		tst	ax
		jz	done
		mov	bx, ax
		call	GeodeInfoDriver			; ds:si = info block
		mov	di, DRV_ESC_QUERY_ESC
		mov	ax, VID_ESC_MONITOR_POWER
		push	cx, si, ds
		call	ds:[si].DIS_strategy
		pop	cx, si, ds
		cmp	ax, VID_ESC_MONITOR_POWER
		mov	ax, 0				; keep the flags
		jne	done
		mov	ax, cx
		mov	di, VID_ESC_MONITOR_POWER
		call	ds:[si].DIS_strategy
done:
		.leave
		ret
MPCallDriver	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MPReadTimes
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Read the three times from the ini file.

CALLED BY:	INTERNAL
PASS:		ds	- dgroup
RETURN:		nothing
DESTROYED:	ax, cx, dx, si

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

MPReadTimes	proc	near
		mov	dx, offset standbyKey
		call	readOne
		mov	ds:[standbyTime], ax
		mov	dx, offset suspendKey
		call	readOne
		mov	ds:[suspendTime], ax
		mov	dx, offset offKey
		call	readOne
		mov	ds:[offTime], ax
		ret

readOne:
		mov	cx, ds				; cx:dx = key
		mov	si, offset screenCat		; ds:si = category
		clr	ax
		call	InitFileReadInteger		; ax = minutes
		jnc	haveValue
		clr	ax
haveValue:
		cmp	ax, MAX_MINUTES
		jbe	inRange
		mov	ax, MAX_MINUTES
inRange:
		retn
MPReadTimes	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MPWantedState
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find the state for the time without input.

CALLED BY:	MPCheck
PASS:		ds	- dgroup
RETURN:		al	- state; a card without it gets the next lighter one
DESTROYED:	ah, bx, cx, dx

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

MPWantedState	proc	near
		clr	cx				; cl = state
		mov	ax, ds:[standbyTime]
		mov	ch, MONITOR_POWER_STANDBY
		call	checkOne
		mov	ax, ds:[suspendTime]
		mov	ch, MONITOR_POWER_SUSPEND
		call	checkOne
		mov	ax, ds:[offTime]
		mov	ch, MONITOR_POWER_OFF
		call	checkOne
		mov	al, cl
findState:
		tst	al				; the states are bits,
		jz	done				;  the deepest highest
		test	al, ds:[states]
		jnz	done
		shr	al, 1
		jmp	findState
done:
		ret

		; ax = minutes, ch = state: cl = ch if the time is over

checkOne:
		tst	ax
		jz	notYet
		mov	bx, SECONDS_PER_MINUTE
		mul	bx
		cmp	ds:[idleSeconds], ax
		jb	notYet
		mov	cl, ch
notYet:
		retn
MPWantedState	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MPOpenApplication
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Start to watch the input, if the card can do DPMS.

CALLED BY:	MSG_GEN_PROCESS_OPEN_APPLICATION
PASS:		ds, es	- dgroup
		cx, dx, bp - for the superclass
RETURN:		nothing
DESTROYED:	ax, bx, cx, dx, si, di, bp, ds, es allowed

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

MPOpenApplication method dynamic MPProcessClass, \
					MSG_GEN_PROCESS_OPEN_APPLICATION
		mov	di, offset MPProcessClass
		call	ObjCallSuperNoLock

		segmov	ds, dgroup, ax
		mov	ax, MONITOR_POWER_QUERY
		call	MPCallDriver
		mov	ds:[states], al
		tst	al
		jz	quit

		call	MPReadTimes
		clr	ax
		mov	ds:[curState], al
		mov	ds:[wakeSent], al
		mov	ds:[idleSeconds], ax

		mov	bx, offset inputMonitor		; ds:bx = Monitor
		mov	al, ML_DRIVER
		mov	cx, segment MPInputRoutine
		mov	dx, offset MPInputRoutine
		call	ImAddMonitor

		mov	al, TIMER_EVENT_CONTINUAL
		mov	bx, handle 0
		clr	si
		mov	cx, TICKS_PER_CHECK
		mov	di, TICKS_PER_CHECK
		mov	dx, MSG_MP_CHECK
		call	TimerStart
		mov	ds:[timerHandle], bx
		mov	ds:[timerID], ax
		mov	ds:[running], TRUE
		ret

quit:
		; nothing to do with this card or driver

		mov	ax, MSG_META_QUIT
		mov	bx, handle MPApp
		mov	si, offset MPApp
		clr	di
		call	ObjMessage
		ret
MPOpenApplication endm

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MPCloseApplication
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Stop, with the monitor on.

CALLED BY:	MSG_GEN_PROCESS_CLOSE_APPLICATION
PASS:		ds, es	- dgroup
RETURN:		cx	- extra state block, from the superclass
DESTROYED:	ax, bx, cx, dx, si, di, bp, ds, es allowed

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

MPCloseApplication method dynamic MPProcessClass, \
					MSG_GEN_PROCESS_CLOSE_APPLICATION
		push	ax
		tst	ds:[running]
		jz	callSuper
		mov	ds:[running], FALSE
		mov	bx, ds:[timerHandle]
		mov	ax, ds:[timerID]
		call	TimerStop
		mov	bx, offset inputMonitor
		mov	al, mask MF_REMOVE_IMMEDIATE
		call	ImRemoveMonitor
		tst	ds:[curState]
		jz	callSuper
		mov	ds:[curState], MONITOR_POWER_ON
		mov	ax, MONITOR_POWER_ON
		call	MPCallDriver
callSuper:
		pop	ax
		mov	di, offset MPProcessClass
		GOTO	ObjCallSuperNoLock
MPCloseApplication endm

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MPCheck
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	One second is over: count it, change the state if it is time.

CALLED BY:	MSG_MP_CHECK, from the timer
PASS:		ds	- dgroup
RETURN:		nothing
DESTROYED:	ax, bx, cx, dx, si, di, bp, ds, es allowed

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

MPCheck		method dynamic MPProcessClass, MSG_MP_CHECK
		tst	ds:[running]			; an old timer event
		jz	done
		tst	ds:[inputSeen]
		jz	noInput
		mov	ds:[inputSeen], FALSE
		mov	ds:[idleSeconds], 0

		; The input can come while MPCheck switches the monitor off,
		; too early for a MSG_MP_WAKE.

		tst	ds:[curState]
		jz	done
		tst	ds:[wakeSent]
		jnz	done
		mov	ax, MONITOR_POWER_ON
		call	MPCallDriver
		mov	ds:[curState], MONITOR_POWER_ON
		ret
noInput:
		inc	ds:[idleSeconds]
		jnz	noWrap
		dec	ds:[idleSeconds]
noWrap:
		test	ds:[idleSeconds], READ_INTERVAL-1
		jnz	haveTimes
		call	MPReadTimes
haveTimes:
		call	MPWantedState			; al = state
		cmp	al, ds:[curState]
		jbe	done				; only input wakes it
		mov	ds:[curState], al
		clr	ah
		call	MPCallDriver
done:
		ret
MPCheck		endm

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MPWake
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Input while the monitor sleeps: switch it on.

CALLED BY:	MSG_MP_WAKE, from MPInputRoutine
PASS:		ds	- dgroup
RETURN:		nothing
DESTROYED:	ax, bx, cx, dx, si, di, bp, ds, es allowed

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

MPWake		method dynamic MPProcessClass, MSG_MP_WAKE
		mov	ds:[idleSeconds], 0
		mov	ax, MONITOR_POWER_ON
		call	MPCallDriver
		mov	ds:[curState], MONITOR_POWER_ON
		mov	ds:[wakeSent], FALSE
		ret
MPWake		endm

MPCode	ends
