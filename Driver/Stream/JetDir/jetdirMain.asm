COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	PC GEOS
MODULE:	Stream Drivers -- JetDirect driver
FILE:		jetdirMain.asm

AUTHOR:	Thomas Hass, Dec 2026

ROUTINES:
	Name			Description
	----			-----------
	JetdirectStrategy	Dispatch for all driver functions
	JetdirectOpen		Open port: parse customPortData params,
				create engine stream
	JetdirectClose		Close port
	JetdirectCommitData	Engine notify: drain buffer to the device
	JetdirectEscape...	Spooler escape codes (load options, restart)

DESCRIPTION:
	Printer port driver that raw-streams printer data to a JetDirect
	network printer over TCP (raw port 9100).  Selected by giving a
	printer's .INI category:
	    port = HPJD
	    portDriver = jetdir.geo (or jetdirec.geo in an EC build)
	    customPortData = <host>[:<port>]
	dotted-quad IPv4 only; default port 9100.

	Implementation skeleton: same shape as the file stream driver
	(filestr): we sit on top of the generic stream buffer engine
	(StreamStrategy), drain its buffer from the SNE_DATA notify,
	and hand bytes to the transport.  The transport step is still
	a no-op counter (phase P2.1); the socket work arrives in P2.2.

	Observability (readable in Swat with `sw jetdir` + `print`):
	jdOpenCount, jdCloseCount, jdCommitCount, jdCommitLo/jdCommitHi
	(total bytes drained), jdLastChunk, jdMinChunk, jdEmptyCommits,
	jdParseErr, jdBufSize, jdOptsCount,
	jdOptsLen, jdOptsCat, jdHostScratch, jdPortScratch.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include	jetdir.def

;------------------------------------------------------------------------------
;	Driver info table
;------------------------------------------------------------------------------

idata		segment

DriverTable	DriverInfoStruct	<
	JetdirectStrategy, mask DA_CHARACTER, DRIVER_TYPE_STREAM
>

ForceRef	DriverTable
idata		ends

;------------------------------------------------------------------------------
;		       MISCELLANEOUS VARIABLES
;------------------------------------------------------------------------------

idata		segment

jdArray		JetDirData NUM_JDD_ENTRIES dup (<>)

jdAllocSem	Semaphore <>			; protects allocation of unit

;	Scratch used while parsing the open parameters

jdHostScratch	byte	JETDIR_HOST_SIZE dup(0) ; parsed host text
jdHostLen	word	0			; host text length
jdPortScratch	word	JETDIR_DEFAULT_PORT	; parsed port
jdParseErr	word	0			; last parse problem
jdBufSize	word	0			; open: output buffer size, kept across
							;  JetdirectParseParams

;	Phase P2.1 observation counters (Swat `print` targets)

jdOpenCount	word	0
jdCloseCount	word	0
jdCommitCount	word	0
jdCommitLo	word	0
jdCommitHi	word	0
jdLastChunk	word	0
jdMinChunk	word	0ffffh		; smallest commit, 0ffffh = none yet
jdEmptyCommits	word	0			; commits that carried no data
jdOptsCount	word	0
jdOptsLen		word	0
jdOptsCat		byte	64 dup(0)		; last category from
						;  STREAM_ESC_LOAD_OPTIONS
jdRestartCount	word	0

idata		ends

Resident	segment	resource

DefFunction	macro	funcCode, routine
if ($-jetdirFunctions) ne funcCode
	ErrMessage <routine not in proper slot for funcCode>
endif
		nptr	routine
		endm

jetdirFunctions	label	nptr
DefFunction	DR_INIT,			JetdirectNull
DefFunction	DR_EXIT,			JetdirectNull
DefFunction	DR_SUSPEND,			JetdirectNull
DefFunction	DR_UNSUSPEND,			JetdirectNull
DefFunction	DR_STREAM_GET_DEVICE_MAP,	JetdirectCallStreamDriver
DefFunction	DR_STREAM_OPEN,			JetdirectOpen
DefFunction	DR_STREAM_CLOSE,		JetdirectClose
DefFunction	DR_STREAM_SET_NOTIFY,		JetdirectSetNotify
DefFunction	DR_STREAM_GET_ERROR,		JetdirectCallStreamDriver
DefFunction	DR_STREAM_SET_ERROR,		JetdirectCallStreamDriver
DefFunction	DR_STREAM_FLUSH,		JetdirectCallStreamDriver
DefFunction	DR_STREAM_SET_THRESHOLD,	JetdirectCallStreamDriver
DefFunction	DR_STREAM_READ,			JetdirectRead
DefFunction	DR_STREAM_READ_BYTE,		JetdirectReadByte
DefFunction	DR_STREAM_WRITE,		JetdirectWrite
DefFunction	DR_STREAM_WRITE_BYTE,		JetdirectWriteByte
DefFunction	DR_STREAM_QUERY,		JetdirectCallStreamDriver

jetdirData	sptr	dgroup

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectStrategy
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Entry point for all jetdir-driver functions

CALLED BY:	GLOBAL (spooler, via the loaded port driver strategy)
PASS:		di	= routine number (or stream escape code)
		bx	= open port number (usually)
RETURN:		depends on function; possible carry set with
			ax = STREAM_CLOSING or STREAM_CLOSED
DESTROYED:	(only what each function documents; registers saved here)

PSEUDO CODE/STRATEGY:
	Escape codes live far above the function range, so they are
	handled before the table dispatch.  STREAM_ESC_LOAD_OPTIONS
	arrives with the caller's ds:si pointing at the category
	string, so it must run before we switch ds to dgroup.

KNOWN BUGS/SIDE EFFECTS/IDEAS:

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

JetdirectStrategy proc	far
		uses	es, ds
		.enter

		cmp	di, STREAM_ESC_LOAD_OPTIONS
		jne	checkRestart
		jmp	escLoadOptions
checkRestart:
		cmp	di, STREAM_ESC_RESTART_OUTPUT
		je	escRestartOutput

		segmov	es, ds		; In case segment passed in DS
		mov	ds, cs:jetdirData

		cmp	di, DR_STREAM_QUERY
		jbe	functionRange
EC <		ERROR_AE	INVALID_FUNCTION				>
NEC <		mov	ax, STREAM_CLOSED					>
NEC <		stc							>
NEC <		jmp	exit						>
functionRange:
		cmp	di, DR_STREAM_OPEN
		jbe	notYetOpen
		cmp	ds:[jdArray][bx].JDD_engine, -1
		je	portNotOpen
notYetOpen:
		call	cs:jetdirFunctions[di]
exit:
		.leave
		ret

portNotOpen:
		mov	ax, STREAM_CLOSED
		stc
		jmp	exit

	;
	; STREAM_ESC_LOAD_OPTIONS: caller ds:si = category ASCIIZ.
	; The spooler sends this before opening the port (see
	; Library/Spool/Process/processCustom.asm:InitCustomPort).
	; We record the category for diagnostics; configuration comes
	; from the customPortData parameters at open time.
	;
escLoadOptions:
		push	si					; string
		push	ds
		pop	es					; es = string seg
		mov	ax, cs:jetdirData
		mov	ds, ax					; ds = dgroup
		pop	si					; string offset

		clr	di
optLoop:
		mov	al, es:[si]
		tst	al
		jz	optStore
		cmp	di, 63				; room in jdOptsCat
		jae	optNext
		mov	ds:[jdOptsCat][di], al
		inc	di
optNext:
		inc	si
		jmp	optLoop
optStore:
		mov	ds:[jdOptsCat][di], 0
		mov	ds:[jdOptsLen], di
		inc	ds:[jdOptsCount]
		clc
		jmp	exit

	;
	; STREAM_ESC_RESTART_OUTPUT: bx = unit, ax = non-zero if the
	; pending byte should be resent.  The spooler sends this when
	; the user chose to retry after a port error.
	;
escRestartOutput:
		mov	ax, cs:jetdirData
		mov	ds, ax					; ds = dgroup
		cmp	ds:[jdArray][bx].JDD_engine, -1
		je	portNotOpen
		inc	ds:[jdRestartCount]
		;	P2.2: clear the unit's transport error state and
		; 	re-send the pending byte when ax != 0.
		clc
		jmp	exit

JetdirectStrategy endp

global	JetdirectStrategy:far



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectNull
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Init/exit/suspend function, does nothing

CALLED BY:	DR_INIT, DR_EXIT, DR_SUSPEND, DR_UNSUSPEND

PASS:		ds	= dgroup
RETURN:		Carry clear if we're happy
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	Static per-unit data is initialized in the idata segment and
	the semaphore comes up ready, so nothing to do.

KNOWN BUGS/SIDE EFFECTS/IDEAS:

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectNull	proc	near
		clc
		ret
JetdirectNull	endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectParseParams
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
SYNOPSIS:	Check the customPortData text handed to DR_STREAM_OPEN.
CALLED BY:	JetdirectOpen
PASS:		bx	= MemHandle of the parameter block (128 bytes,
			  contents = customPortData INI value as typed)
		ds	= dgroup
RETURN:		carry clear: value accepted
			    jdHostScratch/jdHostLen, jdPortScratch filled
			    jdParseErr = JETDIR_PE_OK
		carry set: value rejected
			    jdParseErr = JETDIR_PE_* reason, host text
			    cleared, port = default.  The caller must
			    fail the open: never guess a destination.
DESTROYED:	ax, cx, dx, si, di
PSEUDO CODE/STRATEGY:
	The value is typed by a person, so it is treated as untrusted:
	    <a>.<b>.<c>.<d>[:<port>]  followed by optional blanks and NUL
	- each octet: 1..3 decimal digits, value 0..255
	- port: 1..5 decimal digits, value 1..65535; omitted -> default
	- trailing spaces and tabs are ignored, anything else is an error
	- the block need not hold a NUL; reading stops at its end
	Leading blanks were already skipped by the ini file reader.
	The spooler frees the parameter block as soon as open returns,
	so everything of interest must be copied out here.
KNOWN BUGS/SIDE EFFECTS/IDEAS:
REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

; FetchParamChar - read the next parameter character.
; Pass:		es:si	- parameter block, si = index
;		endLabel- label to jump to at the end of the text
; Return:	al	- character (0 at the end)
;		ah	- 0 after a character, non-zero at the end
;		si	- advanced past the character
; Destroys:	nothing else.  Does not use the stack.
FetchParamChar	macro	endLabel
	mov	ah, 0ffh
	cmp	si, JETDIR_PARAM_SIZE
	jae	endLabel
	mov	al, es:[si]
	inc	si
	tst	al
	jz	endLabel
	clr	ah
endm

JetdirectParseParams proc	near
		paramHandle	local	word	push 0
		val		local	word	push 0		; octet or port value
		digits		local	word	push 0		; digits in val
	.enter
	;	NOTE: bp is our frame pointer here (locals!) - never
	;	clobber it, or the locals read garbage (this cost a
	;	fatal ILLEGAL_HANDLE the first time around).
	mov	ss:[paramHandle], bx
	call	MemLock				; ax = block segment
	mov_tr	es, ax
	mov	{byte}ds:[jdHostScratch], 0
	mov	ds:[jdPortScratch], JETDIR_DEFAULT_PORT
	clr	si				; source index
	lea	di, ds:[jdHostScratch]		; destination
	clr	cx				; octet number (0..3)
	;
	; Four decimal octets, 0..255, separated by dots.
	;
octetStart:
	clr	ss:[val]
	clr	ss:[digits]
octetDigit:
	FetchParamChar	octetEnd
	cmp	al, '0'
	jb	octetEnd
	cmp	al, '9'
	ja	octetEnd
	inc	ss:[digits]
	cmp	ss:[digits], 3
	jbe	digitsOK
	jmp	octetRangeErr
digitsOK:
	mov	{byte}ds:[di], al
	inc	di
	sub	al, '0'
	mov	dl, al			; the digit
	mov	ax, ss:[val]
	mov	bx, ax
	shl	ax, 1			; val * 2
	shl	ax, 1			; val * 4
	add	ax, bx			; val * 5
	shl	ax, 1			; ax = val * 10
	add	al, dl			; + digit
	adc	ah, 0
	mov	ss:[val], ax
	jmp	octetDigit
octetEnd:
	tst	ss:[digits]
	jnz	digitsSeen
	jmp	badHostErr			; empty octet or no digits
digitsSeen:
	cmp	ss:[val], 255
	jbe	octetValOK
	jmp	octetRangeErr
octetValOK:
	inc	cx
	cmp	cx, 4
	je	hostDone
	cmp	al, '.'				; al = what ended the octet
	je	dotSeen
	jmp	badHostErr			; too few octets
dotSeen:
	mov	{byte}ds:[di], al
	inc	di
	jmp	octetStart
hostDone:
	mov	ss:[val], JETDIR_DEFAULT_PORT	; unless a port follows
	cmp	al, ':'
	je	portStart
	jmp	afterValue
	;
	; Optional ":<port>", 1..65535.
	;
portStart:
	clr	ss:[val]
	clr	ss:[digits]
portDigit:
	FetchParamChar	portEnd
	cmp	al, '0'
	jb	portEnd
	cmp	al, '9'
	ja	portEnd
	inc	ss:[digits]
	cmp	ss:[digits], 5
	jbe	portDigitsOK
	jmp	portRangeErr
portDigitsOK:
	sub	al, '0'
	mov	dl, al			; the digit
	mov	ax, ss:[val]
	mov	bx, ax
	shl	ax, 1			; val * 2
	shl	ax, 1			; val * 4
	add	ax, bx			; val * 5
	shl	ax, 1			; ax = val * 10
	add	al, dl			; + digit
	adc	ah, 0
	mov	ss:[val], ax
	jmp	portDigit
portEnd:
	tst	ss:[digits]
	jnz	portDigitsSeen
	jmp	badPortErr			; no digits after ":"
portDigitsSeen:
	tst	ss:[val]
	jnz	portNonZero
	jmp	badPortErr			; port 0
portNonZero:
	cmp	ss:[val], 65535
	jbe	portValOK
	jmp	portRangeErr
portValOK:
	;
	; al = first character after the value: blanks, then the end.
	;
afterValue:
	cmp	al, ' '
	je	skipBlanks
	cmp	al, 9				; tab
	je	skipBlanks
	jmp	checkEnd
skipBlanks:
	FetchParamChar	blankDone
	cmp	al, ' '
	je	skipBlanks
	cmp	al, 9
	je	skipBlanks
blankDone:
checkEnd:
	tst	al
	jz	endReached
	jmp	trailingErr
endReached:
	; The text must end with a NUL inside the block.  A block that
	; runs out first leaves a non-zero byte at es:[si-1].
	cmp	si, JETDIR_PARAM_SIZE
	jb	haveEnd
	cmp	{byte}es:[si-1], 0
	je	haveEnd
	jmp	noEndErr
haveEnd:
	mov	{byte}ds:[di], 0		; terminate the host text
	mov	ax, di
	sub	ax, offset jdHostScratch
	mov	ds:[jdHostLen], ax
	mov	ax, ss:[val]
	mov	ds:[jdPortScratch], ax
	mov	ds:[jdParseErr], JETDIR_PE_OK
	mov	bx, ss:[paramHandle]
	call	MemUnlock
	clc
	.leave
	ret
	;
	; Rejections.  Leave nothing half-parsed behind.
	;
octetRangeErr:
	mov	ax, JETDIR_PE_OCTET_RANGE
	jmp	parseError
badHostErr:
	mov	ax, JETDIR_PE_BAD_HOST
	jmp	parseError
portRangeErr:
	mov	ax, JETDIR_PE_PORT_RANGE
	jmp	parseError
badPortErr:
	mov	ax, JETDIR_PE_BAD_PORT
	jmp	parseError
trailingErr:
	mov	ax, JETDIR_PE_TRAILING
	jmp	parseError
noEndErr:
	mov	ax, JETDIR_PE_NO_END
parseError:
	mov	ds:[jdParseErr], ax
	mov	{byte}ds:[jdHostScratch], 0
	mov	ds:[jdHostLen], 0
	mov	ds:[jdPortScratch], JETDIR_DEFAULT_PORT
	mov	bx, ss:[paramHandle]
	call	MemUnlock
	stc
	.leave
	ret
JetdirectParseParams endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectOpen
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Open one of the jetdir ports

CALLED BY:	DR_STREAM_OPEN (JetdirectStrategy)
PASS:		ax	= StreamOpenFlags (SOF_NOBLOCK from the spooler;
			  no in-use concept yet, so ignored)
		bx	= MemHandle of the customPortData parameter block
		dx	= total size of output buffer
		ds	= dgroup
RETURN:		bx	= unit number, to use with subsequent calls
		carry set on failure with ax = StreamError
DESTROYED:	(kept local)

PSEUDO CODE/STRATEGY:
	Parse and copy the parameters into the unit slot, then mirror
	FilestrOpen: engine DR_STREAM_CREATE, SNE_DATA notify to our
	commit routine, threshold = whole buffer, no reader-side error
	notify.  The transport connect (P2.2) will slot in between
	parameter copy and engine create.

KNOWN BUGS/SIDE EFFECTS/IDEAS:
	This routine must not declare stack locals.  It passes the
	unit number in bp (the engine notify argument), while ESP
	uses bp as the frame pointer and emits a MOV SP,BP epilogue
	whenever a frame has locals -- leaving with bp = unit number
	sets sp to that unit number and returns into the TPD (fatal).
	FilestrOpen is safe for the same reason: no locals, no epilogue.
	Values that must survive JetdirectParseParams live in dgroup
	(jdBufSize), guarded by jdAllocSem.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectOpen	proc	near
		uses	si, cx, bp
		.enter

		; first check to see if we can accommodate a new stream

		PSem	ds, jdAllocSem, TRASH_AX	; avoid collisions
		mov	ds:[jdBufSize], dx		; parse clobbers dx
		clr	si				; start at first one
tryNextSlot:
		cmp	ds:[jdArray][si].JDD_engine, -1	; check for unalloc'd
		je	haveOne
		add	si, size JetDirData
		cmp	si, NUM_JDD_ENTRIES*(size JetDirData)
		jb	tryNextSlot
		jmp	noMoreRoom

		; OK, there is room at the inn.  Parse the transport
		; parameters and copy them into the unit slot.

haveOne:
		push	si
		call	JetdirectParseParams		; fills scratch fields
		pop	si
		jnc	paramsOK			; typed value rejected?
		jmp	badParams
paramsOK:
		clr	di				; scratch index
copyHost:
		lea	bx, ds:[jdHostScratch]
		add	bx, di
		mov	al, ds:[bx]
		lea	bx, ds:[jdArray]		; unit slot destination
		add	bx, si
		add	bx, offset JDD_host
		add	bx, di
		mov	ds:[bx], al
		inc	di
		cmp	di, JETDIR_HOST_SIZE
		jb	copyHost
		mov	ax, ds:[jdPortScratch]
		mov	ds:[jdArray][si].JDD_port, ax

		; allocate a new stream using the stream driver.

		mov	ax, ds:[jdBufSize]		; ax = buffer size
		call	GeodeGetProcessHandle		; bx = process handle
		clr	cx				; no fixed buffer
		mov	di, DR_STREAM_CREATE
		push	si
		call	StreamStrategy			; bx = stream token
		pop	si
		jc	streamError			; if error, clear out
		cmp	bx, -1				; paranoid: a bogus
		je	streamError			;  token is fatal later

		; store away the unit number and release the semaphore.

		mov	ds:[jdArray][si].JDD_engine, bx ; store stream handle
		VSem	ds, jdAllocSem

		; Now set up a notification so that we can write out the
		; stream buffer when it gets full.  We are the reader.

		push	si				; save our unit num
		push	dx
		mov	ax, StreamNotifyType <1,SNE_DATA,SNM_ROUTINE>
		mov	cx, cs
		mov	dx, offset JetdirectCommitData
		mov	bp, si				; pass our unit number
		mov	di, DR_STREAM_SET_NOTIFY
		call	StreamStrategy

		; now that we have setup getting notified, tell the stream
		; how often to notify us.

		mov	ax, STREAM_READ
		pop	cx				; pass buffer size as
		mov	di, DR_STREAM_SET_THRESHOLD	;  threshold
		call	StreamStrategy

		; we have no error handler.

		mov	ax, StreamNotifyType <1,SNE_ERROR,SNM_NONE>
		mov	bp, si				; pass our unit number
		mov	di, DR_STREAM_SET_NOTIFY
		call	StreamStrategy

		inc	ds:[jdOpenCount]
		pop	bx				; return our unit #

		clc					; no error here
done:
		.leave
		ret

		; no slot available.

noMoreRoom:
		mov	ax, STREAM_CANNOT_ALLOC
		; the customPortData value is not an address (see jdParseErr).
badParams:
		mov	ax, STREAM_NO_DEVICE
streamError:
		VSem	ds, jdAllocSem			; release the semaphore
		stc
		jmp	done

JetdirectOpen	endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectClose
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Close an open jetdir port.

CALLED BY:	DR_STREAM_CLOSE (JetdirectStrategy)
PASS:		ds	- dgroup
		bx	- unit number
RETURN:		nothing
DESTROYED:	ax, bx (preserved by JetdirectStrategy)

PSEUDO CODE/STRATEGY:
	P2.2 will close the socket (SocketCloseSend/SocketClose) here.

KNOWN BUGS/SIDE EFFECTS/IDEAS:

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectClose	proc	near
		uses	di, si, ax, bx, cx, dx
		.enter

		mov	si, bx
		mov	bx, ds:[jdArray][si].JDD_engine
		mov	di, DR_STREAM_DESTROY
		call	StreamStrategy

		mov	ds:[jdArray][si].JDD_engine, -1	; mark free
		inc	ds:[jdCloseCount]

		.leave
		ret
JetdirectClose endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectSetNotify
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set a notifier for the caller. Caller may only set the
		notifier for the writing side of the stream.

CALLED BY:	DR_STREAM_SET_NOTIFY
PASS:		ax	= StreamNotifyType
		bx	= unit number
		cx:dx	= address of handling routine, if SNM_ROUTINE;
			  destination of output if SNM_MESSAGE
		bp	= AX to pass if SNM_ROUTINE
RETURN:		nothing
DESTROYED:	bx (saved by JetdirectStrategy)

PSEUDO CODE/STRATEGY:

KNOWN BUGS/SIDE EFFECTS/IDEAS:

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectSetNotify proc	near
		.enter

		; we don't do no stinkin' reads

		and	ax, not mask SNT_READER
		mov	bx, ds:[jdArray][bx].JDD_engine

		; Do NOT hand the kernel a never-created stream token:
		; the strategy-wide check above is a 32-bit compare (ESP
		; flat operand size) and a word-sized -1 engine followed
		; by zeroed JDD_host bytes does not read as -1 there.
		; 16-bit register compare catches it for sure.

		cmp	bx, -1
		je	snNotOpen
		call	StreamStrategy

		.leave
		ret
snNotOpen:
		mov	ax, STREAM_CLOSED
		stc
		.leave
		ret
JetdirectSetNotify endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectCallStreamDriver
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Pass a call on to the stream driver as the writer of the
		stream.

CALLED BY:	DR_STREAM_GET_DEVICE_MAP, DR_STREAM_GET_ERROR,
		DR_STREAM_SET_ERROR, DR_STREAM_FLUSH,
		DR_STREAM_SET_THRESHOLD, DR_STREAM_QUERY
PASS:		bx	= unit number
		di	= function code
RETURN:		?
DESTROYED:	bx (saved by JetdirectStrategy)

PSEUDO CODE/STRATEGY:

KNOWN BUGS/SIDE EFFECTS/IDEAS:

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectCallStreamDriver proc	near
		.enter

		mov	ax, STREAM_WRITE
		mov	bx, ds:[jdArray][bx].JDD_engine
		cmp	bx, -1
		je	csdNotOpen
		call	StreamStrategy

		.leave
		ret
csdNotOpen:
		mov	ax, STREAM_CLOSED
		stc
		.leave
		ret
JetdirectCallStreamDriver endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectRead
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Read data from a port (ILLEGAL)

CALLED BY:	DR_STREAM_READ
PASS:		bx	= unit number
		ax	= STREAM_BLOCK/STREAM_NOBLOCK
		cx	= number of bytes to read
		ds:si	= buffer to which to read
RETURN:		cx	= number of bytes read
DESTROYED:

PSEUDO CODE/STRATEGY:

KNOWN BUGS/SIDE EFFECTS/IDEAS:

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectRead	proc	near
EC <		ERROR	CANNOT_READ_FROM_JETDIRECT_STREAM			>
NEC <		stc							>
NEC <		clr	cx						>
NEC <		ret							>
JetdirectRead	endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectReadByte
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Read a single byte from a port (ILLEGAL)

CALLED BY:	DR_STREAM_READ_BYTE
PASS:		ax	= STREAM_BLOCK/STREAM_NOBLOCK
		bx	= unit number
RETURN:		al	= byte read
DESTROYED:

PSEUDO CODE/STRATEGY:

KNOWN BUGS/SIDE EFFECTS/IDEAS:

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectReadByte proc	near
EC <		ERROR	CANNOT_READ_FROM_JETDIRECT_STREAM			>
NEC <		stc							>
NEC <		ret							>
JetdirectReadByte endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectWrite
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Write a buffer to the jetdir port.

CALLED BY:	DR_STREAM_WRITE
PASS:		ax	= STREAM_BLOCK/STREAM_NOBLOCK
		bx	= unit number
		cx	= number of bytes to write
		ds:si	= buffer from which to write (ds moved to es by
			  JetdirectStrategy)
		di	= DR_STREAM_WRITE
RETURN:		cx	= number of bytes written
DESTROYED:	bx (preserved by JetdirectStrategy)

PSEUDO CODE/STRATEGY:

KNOWN BUGS/SIDE EFFECTS/IDEAS:

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectWrite	proc	near
		.enter
		mov	bx, ds:[jdArray][bx].JDD_engine
		segmov	ds, es		; ds <- buff segment for stream driver
		call	StreamStrategy

		.leave
		ret
JetdirectWrite endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectWriteByte
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Write a byte to the jetdir port.

CALLED BY:	DR_STREAM_WRITE_BYTE
PASS:		ax	= STREAM_BLOCK/STREAM_NOBLOCK
		bx	= unit number
		cl	= byte to write
		di	= DR_STREAM_WRITE_BYTE
RETURN:		carry set if byte could not be written and STREAM_NOBLOCK
		was specified
DESTROYED:	bx (preserved by JetdirectStrategy)

PSEUDO CODE/STRATEGY:

KNOWN BUGS/SIDE EFFECTS/IDEAS:

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectWriteByte proc	near
		.enter
		mov	bx, ds:[jdArray][bx].JDD_engine
		call	StreamStrategy
		.leave
		ret
JetdirectWriteByte endp



COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectCommitData
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The stream driver is calling to empty the buffer

CALLED BY:	EXTERNAL
		StreamDriver via a write operation
PASS:		ax	- our unit number
		dx	- virtual segment of moveable StreamData
RETURN:		nothing
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	Phase P2.1: count the drained bytes (this is exactly the byte
	stream a JetDirect socket would receive) and release the
	buffer.  Phase P2.2 replaces the counting step with
	SocketSend + error reporting through DR_STREAM_SET_ERROR.

KNOWN BUGS/SIDE EFFECTS/IDEAS:
	Threshold equals the whole buffer, so no wrap handling, same
	assumption as filestr (EC-checked below).

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectCommitData		proc	far
		uses	ds, es, si, di, ax, bx, cx, dx
		.enter

		; lock down the stream

		push	dx				; save virtual seg

		push	ax				; save our unit number
		mov	bx, dx				; bx = virtual seg
		call	MemLockFixedOrMovable
		mov	ds, ax				; ds -> StreamData
		pop	si				; si = our unit number

		; gain access to our own data area

		mov	es, cs:[jetdirData]		; es -> dgroup

		; size of data in the buffer; our threshold is the whole
		; buffer so we always get the data in one piece.

		mov	cx, ds:[SD_reader].SSD_sem.Sem_value

		; The threshold is the whole buffer, so the engine hands
		; us the data in one piece (same assumption as filestr; it
		; asserts this only under ERROR_CHECK).

		; count the chunk (transport stand-in)

		inc	es:[jdCommitCount]
		mov	es:[jdLastChunk], cx
		tst	cx
		jnz	chunkSeen
		inc	es:[jdEmptyCommits]
chunkSeen:
		cmp	cx, es:[jdMinChunk]
		jae	minSeen
		mov	es:[jdMinChunk], cx
minSeen:
		add	es:[jdCommitLo], cx
		jnc	noCarry
		inc	es:[jdCommitHi]
noCarry:

		; release the buffer to the writer side.

		INT_OFF
		clr	ds:[SD_reader].SSD_sem.Sem_value	; took everything
		clr	ds:[SD_reader].SSD_data.SN_ack	; signal read
		add	ds:[SD_writer].SSD_sem.Sem_value, cx
	;
	; If anyone is lingering to close the thing, wake that person up.
	; Same note as filestr: we are always called before StreamDestroy
	; blocks on SD_closing, so the unlock cannot choke on a gone
	; stream.
	;
		test	ds:[SD_state], mask SS_LINGERING
		jz	allDataGone

		mov	ax, ds
		mov	bx, offset SD_closing
		call	ThreadWakeUpQueue
allDataGone:
		INT_ON

		pop	bx				; restore virtual seg
		call	MemUnlockFixedOrMovable		; release buffer
		.leave
		ret
JetdirectCommitData		endp


Resident	ends
