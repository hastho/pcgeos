COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		Video Drivers
FILE:		vidcomMonitor.asm

ROUTINES:
	Name			Description
	----			-----------
	MonitorTestMode		check a mode against the monitor limits
	MonitorMeasure		measure the line rate and the field rate
	MonitorReadKey		read one of the limits from the ini file
	MonitorCheck		compare a rate with a list of ranges
	MonitorNumber		read one number of the list

DESCRIPTION:
	The monitor limits of the ini file, for the VESA drivers:

	    [screen 0]
	    horizSync = 30-50			line rate in kHz
	    vertRefresh = 50-90			field rate in Hz

	A value is a range, a single rate, or a list of them separated by
	commas ("31.5, 35.5, 48-57"), as in the XF86Config file of XFree86.
	One decimal digit is used.  Rates within 1% of a limit are accepted.

	A VESA BIOS before VBE 3.0 has one mode number for a resolution and a
	colour depth, chooses the timing itself and does not report it.  So
	the device test sets the mode, measures the timing and restores the
	old mode.  If the monitor cannot show the mode, the device is
	reported as not present, and the UI starts the plain VGA driver.  The
	monitor gets the wrong timing for the time of the measurement,
	about 0.1 s.  A mode which has no timing slow enough for the monitor
	(monitorFloor) is refused without setting it.

	Preferences tests devices too, while a video driver shows the screen.
	Then only monitorFloor is checked, and the next start measures.

	Without the two keys nothing is measured.

	The file is included in the VideoMisc resource of the VGA8 and VGA16
	drivers and of the accelerated drivers made from them.  The VGA16
	sources define MONITOR_BPP16.  ss is dgroup.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

monitorCategory	char	"screen0",0
monitorHorizKey	char	"horizSync",0
monitorVertKey	char	"vertRefresh",0

MONITOR_VALUE_SIZE	=	80		; longest ini value
MONITOR_LINES		=	100		; lines in one measurement
MONITOR_RUNS		=	3		; measurements of each rate

MONITOR_STATUS_PORT	=	3dah		; VGA input status 1
MONITOR_BLANK		=	1		;  no pixels: blanking
MONITOR_VSYNC		=	8		;  vertical retrace
MONITOR_TIMER_DATA	=	42h		; timer channel 2
MONITOR_TIMER_CTRL	=	43h
MONITOR_SPEAKER_PORT	=	61h		; bit 0: gate of channel 2

	; modes with a known lowest line rate
monitorModes	label	word
ifdef MONITOR_BPP16
		word	VM_1280x1K_16, VM_1Kx768_16, VM_800x600_16, VM_640x480_16
else
		word	VM_1280x1K_8, VM_1Kx768_8, VM_800x600_8, VM_640x480_8
endif
	; the lowest line rate in use for the mode, in 0.1 kHz: 1280x1024 and
	; 1024x768 interlaced, 800x600 at 56 Hz, 640x480 at 60 Hz.
monitorFloor	label	word
		word	460, 355, 351, 314
MONITOR_TABLE_SIZE	=	8		; bytes in each table


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MonitorTestMode
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Check a mode against the monitor limits of the ini file.

CALLED BY:	VidTestVESA
PASS:		ss:[vesaMode]	- mode, supported by the card
		es:di		- buffer of MONITOR_VALUE_SIZE bytes
RETURN:		carry set	- the monitor cannot show the mode
		carry clear	- it can, or there is no limit, or the
				  timing could not be measured
DESTROYED:	ax, the buffer

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
MonitorTestMode	proc	near
		uses	bx, cx, dx, si, bp
		.enter

		; refuse a mode that is too fast in every timing

		mov	dx, offset monitorHorizKey
		call	MonitorReadKey		; es:di = value
		jc	noHorizKey
		clr	ax
		call	MonitorCheck		; dx = highest rate allowed
		tst	dx
		jz	testLive		; no number in the value
		mov	ax, ss:[vesaMode]
		clr	bx
findFloor:
		cmp	ax, cs:[monitorModes][bx]
		je	checkFloor
		add	bx, 2
		cmp	bx, MONITOR_TABLE_SIZE
		jb	findFloor
		jmp	testLive
checkFloor:
		cmp	dx, cs:[monitorFloor][bx]
		jb	done			; carry set: refused
		jmp	testLive
noHorizKey:
		mov	dx, offset monitorVertKey
		call	MonitorReadKey
		cmc
		jnc	done			; no limits
testLive:
		; the screen is in use: do not change the mode

		mov	ax, GDDT_VIDEO
		call	GeodeGetDefaultDriver	; ax = driver, 0 at startup
		tst	ax			; clears carry
		jnz	done

		mov	ah, GET_VMODE
		int	VIDEO_BIOS
		push	ax, di, es		; al = old mode
		mov	ax, VESA_BIOS_EXT shl 8 or VESA_SET_MODE
		mov	bx, ss:[vesaMode]
		int	VIDEO_BIOS
		call	MonitorMeasure		; ax = line rate, cx = field
		pop	bx, di, es		;  rate, carry = no result
		pushf
		push	ax, cx, di, es
		mov	al, bl
		mov	ah, SET_VMODE
		int	VIDEO_BIOS
		pop	ax, cx, di, es
		popf
		cmc
		jnc	done			; no result: accept the mode

		mov	dx, offset monitorHorizKey
		call	MonitorReadKey
		jc	checkVert
		call	MonitorCheck
		jc	done			; refused
checkVert:
		mov	dx, offset monitorVertKey
		call	MonitorReadKey
		cmc
		jnc	done			; no limit
		mov	ax, cx
		call	MonitorCheck
done:
		.leave
		ret
MonitorTestMode	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MonitorMeasure
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Measure the timing of the current mode.

CALLED BY:	MonitorTestMode
PASS:		nothing
RETURN:		carry clear	- ax = line rate in 0.1 kHz
				  cx = field rate in 0.1 Hz
		carry set	- no result
DESTROYED:	ax, cx

PSEUDO CODE/STRATEGY:
		Input status 1 and timer channel 2 work on every VGA and
		every PC, so no chip register is read.  The field rate is the
		shortest of MONITOR_RUNS times between two retraces: one can
		be missed just after the mode change (interlaced S3 modes in
		86Box).  The line rate comes from the
		blanking bit: MONITOR_RUNS times MONITOR_LINES displayed
		lines after the retrace.  A slow machine can miss a short
		blanking, which makes a run longer, so the shortest run counts.
		In an interlaced mode this gives the true line rate too.

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		Interrupts are off for about seven fields.  A sound on
		channel 2 stops.


%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
MonitorMeasure	proc	near
		uses	bx, dx, si, di
runs		local	word
fieldTime	local	word
lineCount	local	word
speaker		local	byte
		.enter
		pushf
		cli

		; timer channel 2: count down once from 0xffff, speaker off

		in	al, MONITOR_SPEAKER_PORT
		mov	ss:[speaker], al
		andnf	al, 0xfc
		ornf	al, 1
		out	MONITOR_SPEAKER_PORT, al
		mov	al, 0xb0		; channel 2, two bytes, mode 0
		out	MONITOR_TIMER_CTRL, al
		mov	al, 0xff
		out	MONITOR_TIMER_DATA, al
		out	MONITOR_TIMER_DATA, al

		; the time from one retrace to the next

		mov	dx, MONITOR_STATUS_PORT
		mov	ss:[runs], MONITOR_RUNS
		mov	ss:[fieldTime], 0xffff		; shortest field
		mov	ax, MONITOR_VSYNC shl 8		; wait for bit clear
		call	MonitorWait
		jc	fail
		mov	ax, MONITOR_VSYNC shl 8 or MONITOR_VSYNC
		call	MonitorWait			; wait for bit set
		jc	fail
		call	MonitorReadTimer
		mov	bx, ax				; bx = start of field
fieldLoop:
		mov	ax, MONITOR_VSYNC shl 8
		call	MonitorWait
		jc	fail
		mov	ax, MONITOR_VSYNC shl 8 or MONITOR_VSYNC
		call	MonitorWait
		jc	fail
		call	MonitorReadTimer
		xchg	bx, ax				; ax = old start
		sub	ax, bx				; it counts down
		cmp	ax, ss:[fieldTime]
		jae	nextField
		mov	ss:[fieldTime], ax
nextField:
		dec	ss:[runs]
		jnz	fieldLoop
		mov	ax, MONITOR_VSYNC shl 8
		call	MonitorWait
		jc	fail

		; count the displayed lines of one field

		clr	bx
countLoop:
		clr	cx				; time limit
countBlank:
		in	al, dx
		test	al, MONITOR_VSYNC
		jnz	haveCount
		test	al, MONITOR_BLANK
		loopz	countBlank
		jz	fail
countLine:
		in	al, dx
		test	al, MONITOR_VSYNC
		jnz	haveCount
		test	al, MONITOR_BLANK
		loopnz	countLine
		jnz	fail
		inc	bx
		jmp	countLoop
haveCount:
		mov	ss:[lineCount], bx
		mov	ax, MONITOR_VSYNC shl 8
		call	MonitorWait
		jc	fail

		; to the start of the first displayed line

		mov	ax, MONITOR_BLANK shl 8 or MONITOR_BLANK
		call	MonitorWait
		jc	fail
		mov	ax, MONITOR_BLANK shl 8
		call	MonitorWait
		jc	fail

		mov	ss:[runs], MONITOR_RUNS
		mov	di, 0xffff			; di = shortest run
		call	MonitorReadTimer
		mov	si, ax				; si = start of the run
runLoop:
		mov	bx, MONITOR_LINES
lineLoop:
		clr	cx				; time limit
waitBlank:
		in	al, dx
		test	al, MONITOR_BLANK
		loopz	waitBlank
		jz	fail
waitLine:
		in	al, dx
		test	al, MONITOR_BLANK
		loopnz	waitLine
		jnz	fail
		dec	bx
		jnz	lineLoop
		call	MonitorReadTimer
		xchg	si, ax				; ax = old start
		sub	ax, si				; ax = time of the run
		cmp	ax, di
		jae	nextRun
		mov	di, ax
nextRun:
		dec	ss:[runs]
		jnz	runLoop

		mov	al, ss:[speaker]
		out	MONITOR_SPEAKER_PORT, al
		popf

		; The timer runs at 1193182 Hz.  Refuse times that no mode
		; has; this also keeps the divisions in range.

		cmp	di, 500				; over 238 kHz
		jb	noResult
		cmp	ss:[fieldTime], 1000		; over 1193 Hz
		jb	noResult
		mov	dx, 0xb6
		mov	ax, 0x10ac			; 11931820
		div	ss:[fieldTime]
		mov	cx, ax				; cx = 0.1 Hz
		mov	dx, 0x12
		mov	ax, 0x34de			; 1193182: 100 lines
		div	di				; ax = 0.1 kHz

		; The displayed lines times the field rate is the lowest
		; possible line rate; real modes are 5% to 30% above it.
		; Twice as much is an error of the blanking bit (the Mach32
		; of 86Box shows all lines in half of the field).

		mov	si, ax				; si = line rate
		mov	ax, ss:[lineCount]
		mul	cx
		mov	bx, 1000
		cmp	dx, bx
		jae	keepRate			; no such rate
		div	bx				; ax = lowest line rate
		mov	bx, ax
		shr	bx, 1
		add	ax, bx
		shr	bx, 1
		add	ax, bx				; 1.75 times
		cmp	si, ax
		jb	keepRate
		shr	si, 1
keepRate:
		mov	ax, si
		clc
		jmp	done
fail:
		mov	al, ss:[speaker]
		out	MONITOR_SPEAKER_PORT, al
		popf
noResult:
		stc
done:
		.leave
		ret
MonitorMeasure	endp

	; Wait until (status and ah) is al.  Carry set: it did not happen.
	; PASS: dx = status port.  DESTROYED: al, cx, si, di
MonitorWait	proc	near
		mov	si, 4				; 4 * 65536 reads
		push	bx
		mov	bl, al
		clr	cx
waitLoop:
		in	al, dx
		andnf	al, ah
		cmp	al, bl
		je	done				; carry is clear
		loop	waitLoop
		dec	si
		jnz	waitLoop
		stc
done:
		pop	bx
		ret
MonitorWait	endp

	; RETURN: ax = value of timer channel 2
MonitorReadTimer proc	near
		mov	al, 0x80			; latch channel 2
		out	MONITOR_TIMER_CTRL, al
		in	al, MONITOR_TIMER_DATA
		mov	ah, al
		in	al, MONITOR_TIMER_DATA
		xchg	al, ah
		ret
MonitorReadTimer endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MonitorReadKey
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Read one of the monitor limits.

CALLED BY:	MonitorTestMode
PASS:		dx		- offset of the key string in cs
		es:di		- buffer
RETURN:		carry clear	- buffer filled
		carry set	- key not found
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
MonitorReadKey	proc	near
		uses	ax, bx, cx, dx, si, bp, ds
		.enter
		mov	cx, cs
		mov	ds, cx
		mov	si, offset monitorCategory
		mov	bp, MONITOR_VALUE_SIZE
		call	InitFileReadString
		.leave
		ret
MonitorReadKey	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MonitorCheck
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Compare a rate with a list of ranges.

CALLED BY:	MonitorTestMode
PASS:		es:di		- list, null-terminated
		ax		- rate, in tenths
RETURN:		carry set	- rate is in none of the ranges
		carry clear	- it is in one, or the list has no number
		dx		- highest rate of the list, 0 if no number
DESTROYED:	nothing

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
MonitorCheck	proc	near
		uses	ax, bx, cx, si, di, bp
		.enter
		mov	si, ax			; si = rate
		clr	dx, bp			; bp = 1: in a range
rangeLoop:
		call	MonitorNumber
		jc	endOfList
		mov	bx, ax			; bx = low end
findDash:
		mov	cl, es:[di]		; a dash before the next number
		cmp	cl, '-'			;  or comma: a range
		je	range
		tst	cl
		jz	haveRange
		cmp	cl, ','
		je	haveRange
		cmp	cl, '0'
		jb	skipChar
		cmp	cl, '9'
		jbe	haveRange
skipChar:
		inc	di
		jmp	findDash
range:
		call	MonitorNumber
		jnc	haveRange
		mov	ax, bx			; nothing after the dash
haveRange:
		; ax = high end.  Add 1% at both ends.

		push	ax
		mov	cl, 100
		div	cl
		clr	ah
		pop	cx
		add	cx, ax			; cx = high end
		mov	ax, bx
		push	cx
		mov	cl, 100
		div	cl
		pop	cx
		clr	ah
		sub	bx, ax			; bx = low end

		cmp	cx, dx
		jbe	notHighest
		mov	dx, cx
notHighest:
		cmp	si, bx
		jb	rangeLoop
		cmp	si, cx
		ja	rangeLoop
		mov	bp, 1
		jmp	rangeLoop
endOfList:
		tst	dx			; clears carry
		jz	done
		tst	bp
		jnz	done
		stc
done:
		.leave
		ret
MonitorCheck	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		MonitorNumber
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Read the next number of a list.

CALLED BY:	MonitorCheck
PASS:		es:di		- text, null-terminated
RETURN:		carry clear	- ax = number in tenths, at most 25500
				  es:di = after the number
		carry set	- no number, es:di = the null
DESTROYED:	ax

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
MonitorNumber	proc	near
		uses	bx, cx, dx
		.enter
		mov	cx, 10
findDigit:
		mov	bl, es:[di]
		tst	bl
		stc
		jz	done
		inc	di
		sub	bl, '0'
		cmp	bl, 9
		ja	findDigit
		clr	ax
		clr	bh
digitLoop:
		mul	cx
		add	ax, bx
		cmp	ax, 2550		; also keeps the products in
		jbe	inRange			;  one word
		mov	ax, 2550
inRange:
		mov	bl, es:[di]
		sub	bl, '0'
		cmp	bl, 9
		ja	endOfInt
		inc	di
		jmp	digitLoop
endOfInt:
		mul	cx			; to tenths
		cmp	{byte} es:[di], '.'
		jne	ok
		inc	di
		mov	bl, es:[di]
		sub	bl, '0'
		cmp	bl, 9
		ja	ok
		add	ax, bx
skipDigits:
		inc	di			; only one decimal is used
		mov	bl, es:[di]
		sub	bl, '0'
		cmp	bl, 9
		jbe	skipDigits
ok:
		clc
done:
		.leave
		ret
MonitorNumber	endp
