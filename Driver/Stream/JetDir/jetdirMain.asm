COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

PROJECT:	PC GEOS
MODULE:		Stream Drivers -- JetDirect driver
FILE:		jetdirMain.asm

AUTHOR:		Thomas Hass, Dec 2026

ROUTINES:
	Name			Description
	----			-----------
	JetdirectStrategy	Entry point of the driver
	JetdirectCommitData	The stream buffer is full or will be closed

	JetdirectLoadOptions	Read the address from the .INI file
	JetdirectOpenPort	Connect to the printer and make the stream
	JetdirectClosePort	Close the stream and the connection
	JetdirectSendBuffer	Send the contents of the stream buffer

DESCRIPTION:
	Port driver for the spooler.  It sends the data of a printer driver
	without changes to a network printer (raw TCP, usually port 9100).
	The category of the printer in the .INI file contains:
	    port = CUSTOM
	    portDriver = JetDirect Port Driver
	    customPortData = <IPv4 address>[:<port>]
	The long name in an EC system is "EC JetDirect Port Driver".

	The driver reads customPortData itself when the spooler tells it the
	category (STREAM_ESC_LOAD_OPTIONS).  The spooler passes this key with
	DR_STREAM_OPEN too, but it expects binary data in hexadecimal digits
	there.  Thus the address can be plain text, and the driver does not
	need changes in the spooler.

	The structure is that of the file stream driver (filestr): the data
	go into a buffer of the stream driver, which calls us when the
	buffer is full.  All calls to the socket library are made on the
	thread that prints.

	If the printer does not take the data, the printing thread reports an
	error to the spooler and waits.  The user selects in the dialog of the
	spooler to try again (STREAM_ESC_RESTART_OUTPUT) or to cancel
	(DR_STREAM_CLOSE with STREAM_DISCARD).  Both come from another thread,
	and the spooler has its queue locked during the call.  Thus they only
	store the answer and wake up the printing thread.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

include	jetdir.def

;------------------------------------------------------------------------------
;	Driver info table
;------------------------------------------------------------------------------

idata		segment

DriverTable	DriverInfoStruct	<
	JetdirectStrategy, mask DA_CHARACTER, DRIVER_TYPE_STREAM
>

ForceRef	DriverTable

;------------------------------------------------------------------------------
;		       MISCELLANEOUS VARIABLES
;------------------------------------------------------------------------------

jdArray		JetDirData NUM_JDD_ENTRIES dup (<>)

jdTargets	JetDirTarget NUM_JDD_ENTRIES dup (<>)
jdNextTarget	word	0			; offset of the oldest entry

jdAllocSem	Semaphore <>			; protects the search in jdArray
						;  and jdTargets

jdDomain	char	"TCPIP", 0
jdAddressKey	char	"customPortData", 0

if	ERROR_CHECK
;	For tests with Swat ("print jetdir::jdByteCount")
jdOpenCount	word	0
jdCloseCount	word	0
jdSendErrors	word	0
jdLastError	word	0			; SocketExtendedError
jdByteCount	dword	0			; bytes sent to the printer
endif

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
DefFunction	DR_STREAM_GET_DEVICE_MAP,	JetdirectGetDeviceMap
DefFunction	DR_STREAM_OPEN,			JetdirectOpen
DefFunction	DR_STREAM_CLOSE,		JetdirectClose
DefFunction	DR_STREAM_SET_NOTIFY,		JetdirectSetNotify
DefFunction	DR_STREAM_GET_ERROR,		JetdirectCallStreamDriver
DefFunction	DR_STREAM_SET_ERROR,		JetdirectCallStreamDriver
DefFunction	DR_STREAM_FLUSH,		JetdirectCallStreamDriver
DefFunction	DR_STREAM_SET_THRESHOLD,	JetdirectCallStreamDriver
DefFunction	DR_STREAM_READ,			JetdirectRead
DefFunction	DR_STREAM_READ_BYTE,		JetdirectRead
DefFunction	DR_STREAM_WRITE,		JetdirectWrite
DefFunction	DR_STREAM_WRITE_BYTE,		JetdirectWriteByte
DefFunction	DR_STREAM_QUERY,		JetdirectCallStreamDriver

jetdirData	sptr	dgroup

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectStrategy
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Entry point for all functions of the driver

CALLED BY:	GLOBAL (spooler, printer drivers)
PASS:		di	= StreamFunction or StreamEscapeCode
		bx	= unit number (usually)
RETURN:		depends on the function; possible carry set with
			ax = STREAM_CLOSED
DESTROYED:	depends on the function

PSEUDO CODE/STRATEGY:
	STREAM_ESC_LOAD_OPTIONS: ds:si is the category of the printer.
	STREAM_ESC_RESTART_OUTPUT: the user selected to try again.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectStrategy proc	far
		uses	es, ds
		.enter

		segmov	es, ds			; in case segment passed in DS
		mov	ds, cs:[jetdirData]

		cmp	di, STREAM_ESC_LOAD_OPTIONS
		je	loadOptions

		cmp	di, STREAM_ESC_RESTART_OUTPUT
		je	checkUnit

		cmp	di, DR_STREAM_QUERY
EC <		ERROR_A	INVALID_FUNCTION				>
NEC <		ja	notOpen						>

		cmp	di, DR_STREAM_OPEN
		jbe	callFunction
checkUnit:
EC <		cmp	bx, NUM_JDD_ENTRIES * (size JetDirData)		>
EC <		ERROR_AE JETDIR_BAD_UNIT				>
		cmp	ds:[jdArray][bx].JDD_engine, JETDIR_UNIT_FREE
		je	notOpen
		cmp	di, STREAM_ESC_RESTART_OUTPUT
		je	restart
callFunction:
		call	cs:[jetdirFunctions][di]
exit:
		.leave
		ret

notOpen:
		mov	ax, STREAM_CLOSED
		stc
		jmp	exit

restart:
		call	JetdirectRestart
		jmp	exit

loadOptions:
		call	JetdirectLoadOptions
		jmp	exit
JetdirectStrategy endp

global	JetdirectStrategy:far


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectNull
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Do nothing

CALLED BY:	DR_INIT, DR_EXIT, DR_SUSPEND, DR_UNSUSPEND
PASS:		nothing
RETURN:		carry clear
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	None.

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
		JetdirectGetDeviceMap
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	There are no numbered devices

CALLED BY:	DR_STREAM_GET_DEVICE_MAP
PASS:		nothing
RETURN:		ax	= 0
		carry clear
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	None.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectGetDeviceMap	proc	near
		clr	ax			; (clears carry)
		ret
JetdirectGetDeviceMap	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectOpen, JetdirectClose
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Call the routines in the movable resource

CALLED BY:	DR_STREAM_OPEN, DR_STREAM_CLOSE
PASS:		see JetdirectOpenPort, JetdirectClosePort
RETURN:		see JetdirectOpenPort, JetdirectClosePort
DESTROYED:	see JetdirectOpenPort, JetdirectClosePort

PSEUDO CODE/STRATEGY:
	None.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectOpen	proc	near
		call	JetdirectOpenPort
		ret
JetdirectOpen	endp

JetdirectClose	proc	near
		call	JetdirectClosePort
		ret
JetdirectClose	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectRestart
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The user wants to send the data again after an error

CALLED BY:	STREAM_ESC_RESTART_OUTPUT
PASS:		ds	= dgroup
		bx	= unit number
RETURN:		carry set if it is not possible (connection is lost)
DESTROYED:	ax

PSEUDO CODE/STRATEGY:
	Runs on the process thread of the spooler.  Must not block.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectRestart proc	near
		tst	ds:[jdArray][bx].JDD_lost
		jnz	lost
		cmp	ds:[jdArray][bx].JDD_state, JDS_WAITING
		jne	done				; nobody waits
		mov	ds:[jdArray][bx].JDD_state, JDS_RETRY
		push	bx
		mov	bx, ds:[jdArray][bx].JDD_sem
		call	ThreadVSem
		pop	bx
done:
		clc
		ret
lost:
		mov	ax, STREAM_CLOSED
		stc
		ret
JetdirectRestart endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectSetNotify
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set a notifier for the writing side of the stream

CALLED BY:	DR_STREAM_SET_NOTIFY
PASS:		ds	= dgroup
		ax	= StreamNotifyType
		bx	= unit number
		cx:dx	= routine (SNM_ROUTINE) or object (SNM_MESSAGE)
		bp	= data for the routine, or message
RETURN:		nothing
DESTROYED:	ax

PSEUDO CODE/STRATEGY:
	The reading side belongs to this driver.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectSetNotify proc	near
		uses	bx
		.enter

		and	ax, not mask SNT_READER
		mov	bx, ds:[jdArray][bx].JDD_engine
		call	StreamStrategy

		.leave
		ret
JetdirectSetNotify endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectCallStreamDriver
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Call the stream driver as the writer of the stream

CALLED BY:	DR_STREAM_GET_ERROR, DR_STREAM_SET_ERROR,
		DR_STREAM_FLUSH, DR_STREAM_SET_THRESHOLD,
		DR_STREAM_QUERY
PASS:		ds	= dgroup
		bx	= unit number
		di	= StreamFunction
RETURN:		depends on the function
DESTROYED:	depends on the function

PSEUDO CODE/STRATEGY:
	None.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectCallStreamDriver proc	near
		uses	bx
		.enter

		mov	ax, STREAM_WRITE
		mov	bx, ds:[jdArray][bx].JDD_engine
		call	StreamStrategy

		.leave
		ret
JetdirectCallStreamDriver endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectRead
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Read from the port (not permitted)

CALLED BY:	DR_STREAM_READ, DR_STREAM_READ_BYTE
PASS:		nothing
RETURN:		carry set
		cx	= 0
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	None.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectRead	proc	near
EC <		ERROR	CANNOT_READ_FROM_JETDIRECT_STREAM		>
NEC <		clr	cx						>
NEC <		stc							>
NEC <		ret							>
JetdirectRead	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectWrite
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Write data to the port

CALLED BY:	DR_STREAM_WRITE
PASS:		ax	= STREAM_BLOCK/STREAM_NOBLOCK
		bx	= unit number
		cx	= number of bytes
		es:si	= data (ds at the call of the driver)
		di	= DR_STREAM_WRITE
RETURN:		cx	= number of bytes written
		carry set on error: ax = StreamError
DESTROYED:	ds

PSEUDO CODE/STRATEGY:
	None.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectWrite	proc	near
		uses	bx
		.enter

		mov	bx, ds:[jdArray][bx].JDD_engine
		segmov	ds, es
		call	StreamStrategy

		.leave
		ret
JetdirectWrite endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectWriteByte
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Write one byte to the port

CALLED BY:	DR_STREAM_WRITE_BYTE
PASS:		ax	= STREAM_BLOCK/STREAM_NOBLOCK
		bx	= unit number
		cl	= byte
		di	= DR_STREAM_WRITE_BYTE
RETURN:		carry set on error: ax = StreamError
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	None.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectWriteByte proc	near
		uses	bx
		.enter

		mov	bx, ds:[jdArray][bx].JDD_engine
		call	StreamStrategy

		.leave
		ret
JetdirectWriteByte endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectCommitData
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	The stream buffer is full, or the stream will be closed

CALLED BY:	EXTERNAL (stream driver, SNE_DATA)
PASS:		dx	= stream token
RETURN:		carry clear
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	The stream driver calls this address directly.  Thus it must be in
	fixed memory.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectCommitData	proc	far
		call	JetdirectSendBuffer
		ret
JetdirectCommitData	endp

Resident	ends



JetdirectCode	segment	resource

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectLoadOptions
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Read the address of the printer from the .INI file

CALLED BY:	STREAM_ESC_LOAD_OPTIONS
PASS:		es:si	= category of the printer
		ds	= dgroup
RETURN:		carry clear
DESTROYED:	ax

PSEUDO CODE/STRATEGY:
	The spooler calls this one time for each job, on the thread that then
	opens the port.  There is no unit number yet: store the address for
	the thread.  The entry stays after DR_STREAM_OPEN, because the user
	can try again.  The oldest entry is used if the thread has none.

	An address that is not correct is stored with port 0.  Then
	DR_STREAM_OPEN returns the error.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectLoadOptions proc	far
		uses	bx, cx, dx, si, di, bp, ds, es
textBuf		local	JETDIR_PARAM_SIZE dup (char)
		.enter

		segxchg	ds, es				; ds:si = category
		push	es				; save dgroup
		mov	cx, es
		mov	dx, offset jdAddressKey		; cx:dx = key
		segmov	es, ss
		lea	di, ss:[textBuf]		; es:di = buffer
		push	bp
		mov	bp, JETDIR_PARAM_SIZE
		call	InitFileReadString
		pop	bp
		pop	es				; es = dgroup
		jc	badAddress

		segmov	ds, ss
		lea	si, ss:[textBuf]
		call	JetdirectParseAddress		; cxdx = IP, ax = port
		jnc	haveAddress
badAddress:
		clr	ax				; port 0: error
haveAddress:
		segmov	ds, es				; ds = dgroup
		PSem	ds, jdAllocSem
		call	JetdirectFindTarget		; di = entry
		jnc	store
		mov	di, ds:[jdNextTarget]
		mov	si, di
		add	si, size JetDirTarget
		cmp	si, NUM_JDD_ENTRIES * (size JetDirTarget)
		jb	haveNext
		clr	si
haveNext:
		mov	ds:[jdNextTarget], si
store:
		mov	{word} ds:[jdTargets][di].JDT_ipAddr[0], cx
		mov	{word} ds:[jdTargets][di].JDT_ipAddr[2], dx
		mov	ds:[jdTargets][di].JDT_port, ax
		mov	ax, ss:[TPD_threadHandle]
		mov	ds:[jdTargets][di].JDT_thread, ax
		VSem	ds, jdAllocSem, TRASH_AX_BX

		clc
		.leave
		ret
JetdirectLoadOptions endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectFindTarget
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find the address that was stored for this thread

CALLED BY:	JetdirectLoadOptions, JetdirectOpenPort
PASS:		ds	= dgroup
		jdAllocSem is held
RETURN:		carry clear: di = offset in jdTargets
		carry set: not found, di destroyed
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	None.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectFindTarget proc	near
		uses	ax
		.enter

		mov	ax, ss:[TPD_threadHandle]
		clr	di
checkEntry:
		cmp	ds:[jdTargets][di].JDT_thread, ax
		je	done				; (carry clear)
		add	di, size JetDirTarget
		cmp	di, NUM_JDD_ENTRIES * (size JetDirTarget)
		jb	checkEntry
		stc
done:
		.leave
		ret
JetdirectFindTarget endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectParseAddress
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Read the address of the printer

CALLED BY:	JetdirectLoadOptions
PASS:		ds:si	= text (customPortData), JETDIR_PARAM_SIZE bytes or less
			  with a 0 at the end
RETURN:		carry clear:
			cx, dx	= IP address in network order
			ax	= TCP port
		carry set: no correct address
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	A person types this text.  It must be
	    <a>.<b>.<c>.<d>[:<port>]
	and can have spaces and tabs at the end.  Anything else is an error:
	never guess the destination of a document.
	Addresses that cannot be a printer (0.x.x.x, 224.0.0.0 and above) are
	errors too.  The EC version of the TCP/IP driver stops GEOS for them.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectParseAddress proc	near
		uses	bx, si, di
ipAddr		local	4 dup (byte)
		.enter

		clr	di				; di = index of octet
nextOctet:
		mov	cx, 255				; highest value
		mov	bl, 3				; highest number of digits
		call	JetdirectParseNumber		; ax = value, dl = next char
		jc	error
		mov	ss:[ipAddr][di], al
		inc	di
		cmp	di, 4
		je	checkAddr
		cmp	dl, '.'
		je	nextOctet
		jmp	error

checkAddr:
		mov	al, ss:[ipAddr][0]
		tst	al
		jz	error
		cmp	al, 224
		jae	error

		mov	ax, JETDIR_DEFAULT_PORT
		cmp	dl, ':'
		jne	checkEnd
		mov	cx, 65535
		mov	bl, 5
		call	JetdirectParseNumber
		jc	error
		tst	ax
		jz	error
checkEnd:
		tst	dl
		jz	success				; (carry clear)
		cmp	dl, ' '
		je	skipBlank
		cmp	dl, 9				; tab
		jne	error
skipBlank:
		mov	dl, ds:[si]
		inc	si
		jmp	checkEnd

success:
		mov	cx, {word} ss:[ipAddr][0]
		mov	dx, {word} ss:[ipAddr][2]
		clc
		jmp	done
error:
		stc
done:
		.leave
		ret
JetdirectParseAddress endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectParseNumber
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Read a decimal number

CALLED BY:	JetdirectParseAddress
PASS:		ds:si	= text
		cx	= highest value
		bl	= highest number of digits
RETURN:		carry clear:
			ax	= value
			dl	= character after the number
			ds:si	= after that character
		carry set: no number, or too large
DESTROYED:	bh

PSEUDO CODE/STRATEGY:
	None.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectParseNumber proc	near
		clr	ax
		mov	bh, bl				; bh = digits left
nextChar:
		mov	dl, ds:[si]
		inc	si
		cmp	dl, '0'
		jb	endOfNumber
		cmp	dl, '9'
		ja	endOfNumber

		tst	bh
		jz	error
		dec	bh

		push	dx
		mov	dx, 10
		mul	dx				; carry set if > 65535
		pop	dx
		jc	error
		sub	dl, '0'
		add	al, dl
		adc	ah, 0
		jc	error
		cmp	ax, cx
		jbe	nextChar
error:
		stc
		ret

endOfNumber:
		cmp	bh, bl				; no digits?
		je	error
		clc
		ret
JetdirectParseNumber endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectOpenPort
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Connect to the printer and make the stream

CALLED BY:	DR_STREAM_OPEN, through JetdirectOpen
PASS:		dx	= size of the output buffer
		ds	= dgroup
RETURN:		carry clear: bx = unit number
		carry set: ax = StreamError, bx destroyed
DESTROYED:	ax

PSEUDO CODE/STRATEGY:
	Blocks until the printer accepts the connection, or for
	JETDIR_CONNECT_TIMEOUT.  jdAllocSem is not held during that time, so
	that jobs for other printers can start.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectOpenPort proc	far
		uses	cx, dx, si, di, bp
bufSize		local	word	push	dx
		.enter

	;
	; Get the address, and reserve an entry.
	;
		PSem	ds, jdAllocSem, TRASH_AX_BX
		clr	ax				; no address: port 0
		call	JetdirectFindTarget		; di = entry
		jc	haveAddress
		mov	cx, {word} ds:[jdTargets][di].JDT_ipAddr[0]
		mov	dx, {word} ds:[jdTargets][di].JDT_ipAddr[2]
		mov	ax, ds:[jdTargets][di].JDT_port
haveAddress:
		clr	si
checkEntry:
		cmp	ds:[jdArray][si].JDD_engine, JETDIR_UNIT_FREE
		je	haveEntry
		add	si, size JetDirData
		cmp	si, NUM_JDD_ENTRIES * (size JetDirData)
		jb	checkEntry
		jmp	entryDone
haveEntry:
		mov	ds:[jdArray][si].JDD_engine, JETDIR_UNIT_OPENING
entryDone:
		push	ax
		VSem	ds, jdAllocSem, TRASH_AX_BX
		pop	ax
		mov	di, STREAM_CANNOT_ALLOC
		cmp	si, NUM_JDD_ENTRIES * (size JetDirData)
		LONG je	errorInDI
		mov	di, STREAM_NO_DEVICE
		tst	ax
		LONG jz	freeEntry

	;
	; Connect to the printer.
	;
		mov	ds:[jdArray][si].JDD_state, JDS_RUNNING
		mov	ds:[jdArray][si].JDD_lost, FALSE
		call	JetdirectConnect		; bx = socket
		mov	di, STREAM_NO_DEVICE
		jc	freeEntry
		mov	ds:[jdArray][si].JDD_socket, bx

	;
	; Make the stream.
	;
		mov	ax, ss:[bufSize]
		call	GeodeGetProcessHandle		; bx = owner
		clr	cx				; movable buffer
		mov	di, DR_STREAM_CREATE
		call	StreamStrategy			; bx = stream token
		mov	di, ax
		jc	closeSocket

		push	bx
		mov	ax, ss:[TPD_threadHandle]
		mov	ds:[jdArray][si].JDD_thread, ax
		clr	bx
		call	ThreadAllocSem
		mov	ds:[jdArray][si].JDD_sem, bx
		pop	bx
		mov	ds:[jdArray][si].JDD_engine, bx

	;
	; We are the reader.  Call us when the buffer is full.
	;
		push	bp
		mov	ax, StreamNotifyType <1, SNE_DATA, SNM_ROUTINE>
		mov	cx, segment JetdirectCommitData
		mov	dx, offset JetdirectCommitData
		mov	bp, si				; data for the routine
		mov	di, DR_STREAM_SET_NOTIFY
		call	StreamStrategy
		pop	bp

		mov	ax, STREAM_READ
		mov	cx, ss:[bufSize]
		mov	di, DR_STREAM_SET_THRESHOLD
		call	StreamStrategy

EC <		inc	ds:[jdOpenCount]				>
		mov	bx, si				; bx = unit number
		clc
done:
		.leave
		ret

closeSocket:
		mov	bx, ds:[jdArray][si].JDD_socket
		call	SocketClose
freeEntry:
		mov	ds:[jdArray][si].JDD_engine, JETDIR_UNIT_FREE
errorInDI:
		mov	ax, di
		stc
		jmp	done
JetdirectOpenPort endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectConnect
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Connect to the printer

CALLED BY:	JetdirectOpenPort
PASS:		cx, dx	= IP address in network order
		ax	= TCP port
		ds	= dgroup
RETURN:		carry clear: bx = socket
		carry set: no connection, bx destroyed
DESTROYED:	ax

PSEUDO CODE/STRATEGY:
	The thread of the spooler has only a small stack.  Borrow space before
	the local variables are made.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectConnect proc	near
		uses	di
		.enter

		mov	di, JETDIR_STACK_SPACE
		call	ThreadBorrowStackSpace
		push	di
		call	JetdirectConnectLow
		pop	di
		call	ThreadReturnStackSpace		; (preserves flags)

		.leave
		ret
JetdirectConnect endp

JetdirectConnectLow proc near
		uses	cx, dx
address		local	JetDirAddress
		.enter

		mov	ss:[address].JDA_socket.SA_port.SP_port, ax
		mov	ss:[address].JDA_socket.SA_port.SP_manuf, \
				MANUFACTURER_ID_SOCKET_16BIT_PORT
		mov	ss:[address].JDA_socket.SA_domain.segment, ds
		mov	ss:[address].JDA_socket.SA_domain.offset, offset jdDomain
		mov	ss:[address].JDA_socket.SA_domainSize, \
				(size jdDomain) - 1
		mov	ss:[address].JDA_socket.SA_addressSize, \
				size TcpAccPntResolvedAddress
		mov	ss:[address].JDA_tcp.TAPRA_linkSize, \
				(size LinkType) + (size LinkID)
		mov	ss:[address].JDA_tcp.TAPRA_linkType, LT_ID
		mov	ss:[address].JDA_tcp.TAPRA_accPntID, JETDIR_ACCESS_POINT
		mov	{word} ss:[address].JDA_tcp.TAPRA_ipAddr[0], cx
		mov	{word} ss:[address].JDA_tcp.TAPRA_ipAddr[2], dx

		mov	al, SDT_STREAM
		call	SocketCreate			; bx = socket
		jc	done

		mov	cx, ss
		lea	dx, ss:[address]
		push	bp
		mov	bp, JETDIR_CONNECT_TIMEOUT
		call	SocketConnect			; ax = error
		pop	bp
		jnc	done

EC <		mov	ds:[jdLastError], ax				>
		call	SocketClose
		stc
done:
		.leave
		ret
JetdirectConnectLow endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectClosePort
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Close the port, or cancel the job

CALLED BY:	DR_STREAM_CLOSE, through JetdirectClose
PASS:		ax	= STREAM_LINGER/STREAM_DISCARD
		bx	= unit number
		ds	= dgroup
RETURN:		carry clear
DESTROYED:	ax

PSEUDO CODE/STRATEGY:
	STREAM_DISCARD from another thread than the one that opened the port
	means that the user canceled the job.  The printing thread can wait in
	JetdirectSendBuffer, or send data at this moment.  Only tell it to
	discard the data.  It finds the error of the job later and then closes
	the port itself.
	
	Otherwise destroy the stream.  With STREAM_LINGER the stream driver
	first calls JetdirectCommitData for the remaining data.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectClosePort proc	far
		uses	bx, cx, dx, si, di
		.enter

		mov	si, bx
CheckHack <STREAM_DISCARD eq 0>
		tst	ax
		jnz	closePort
		mov	cx, ss:[TPD_threadHandle]
		cmp	cx, ds:[jdArray][si].JDD_thread
		je	closePort

	;
	; Canceled by the user.
	;
		mov	al, JDS_CANCELED
		xchg	al, ds:[jdArray][si].JDD_state
		cmp	al, JDS_WAITING
		jne	done
		mov	bx, ds:[jdArray][si].JDD_sem
		call	ThreadVSem
		jmp	done

closePort:
		mov	bx, ds:[jdArray][si].JDD_engine
		mov	di, DR_STREAM_DESTROY
		call	StreamStrategy

		mov	bx, ds:[jdArray][si].JDD_socket
		call	SocketClose

		mov	bx, ds:[jdArray][si].JDD_sem
		call	ThreadFreeSem

EC <		inc	ds:[jdCloseCount]				>
		mov	ds:[jdArray][si].JDD_engine, JETDIR_UNIT_FREE
done:
		clc
		.leave
		ret
JetdirectClosePort endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectSendBuffer
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Send the contents of the stream buffer to the printer

CALLED BY:	JetdirectCommitData
PASS:		dx	= stream token
RETURN:		carry clear
DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
	Get the unit number from the stream, not from ax.  If one byte is
	left when the stream is closed, the threshold is one, and the stream
	driver passes that byte in al and the unit number in cx.  In that case
	carry clear means that the stream driver must not remove the byte.

	Send the data in one piece, or in two if they go over the end of the
	buffer.  Remove each piece from the buffer only after it was sent.
	Thus a new attempt continues at the correct position.
	
	If the data cannot be sent, report the error to the writer (the
	spooler) and wait for the answer.  This works also if the stream is
	closed at this time: the thread that closes it is the one that waits
	here.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectSendBuffer proc	far
		uses	ax, bx, cx, dx, si, di, ds, es
		.enter

		push	dx
		mov	bx, dx
		call	MemLockFixedOrMovable
		mov	ds, ax				; ds = StreamData
		mov	ax, segment dgroup
		mov	es, ax
		mov	si, ds:[SD_reader].SSD_data.SN_data	; si = unit number
sendNext:
	;
	; cx = number of bytes in one piece.
	;
		mov	cx, ds:[SD_reader].SSD_sem.Sem_value
		cmp	cx, 0
		jle	allSent
		mov	dx, ds:[SD_reader].SSD_ptr	; ds:dx = data
		mov	ax, ds:[SD_max]
		sub	ax, dx
		cmp	cx, ax
		jbe	haveSize
		mov	cx, ax
haveSize:
		cmp	es:[jdArray][si].JDD_state, JDS_CANCELED
		je	removeData
		call	JetdirectSend			; ax = error
		jc	sendError
removeData:
		INT_OFF
		add	dx, cx
		cmp	dx, ds:[SD_max]
		jb	havePtr
		mov	dx, offset SD_data
havePtr:
		mov	ds:[SD_reader].SSD_ptr, dx
		sub	ds:[SD_reader].SSD_sem.Sem_value, cx
		add	ds:[SD_writer].SSD_sem.Sem_value, cx
		INT_ON
		jmp	sendNext

sendError:
		call	JetdirectWaitForAnswer
		jmp	sendNext

allSent:
		clr	ds:[SD_reader].SSD_data.SN_ack	; permit the next call
	;
	; Wake up the thread that closes the stream.  It is the current thread,
	; which blocks on the queue after this call: the queue remembers that
	; it was woken up.  (The file stream driver does the same.)
	;
		INT_OFF
		test	ds:[SD_state], mask SS_LINGERING
		jz	done
		mov	ax, ds
		mov	bx, offset SD_closing
		call	ThreadWakeUpQueue
done:
		INT_ON

		pop	bx
		call	MemUnlockFixedOrMovable
		clc
		.leave
		ret
JetdirectSendBuffer endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectSend
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Send data to the printer

CALLED BY:	JetdirectSendBuffer
PASS:		ds:dx	= data
		cx	= number of bytes
		si	= unit number
		es	= dgroup
RETURN:		carry set if the data were not sent:
			ax	= SocketExtendedError
DESTROYED:	ax

PSEUDO CODE/STRATEGY:
	The spooler reads the stack of its thread when it handles an error.
	Return the borrowed stack before the error is reported.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectSend	proc	near
		uses	bx, si, di
		.enter

		mov	bx, es:[jdArray][si].JDD_socket
		mov	si, dx
		mov	di, JETDIR_STACK_SPACE
		call	ThreadBorrowStackSpace
		push	di
		clr	ax				; no SocketSendFlags
		call	SocketSend			; ax = error
		pop	di
		call	ThreadReturnStackSpace		; (preserves flags)

if	ERROR_CHECK
		jc	failed
		add	es:[jdByteCount].low, cx
		adc	es:[jdByteCount].high, 0	; (clears carry)
		jmp	done
failed:
		inc	es:[jdSendErrors]		; (preserves carry)
		mov	es:[jdLastError], ax
done:
endif
		.leave
		ret
JetdirectSend	endp


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		JetdirectWaitForAnswer
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Report a transmission error and wait for the user

CALLED BY:	JetdirectSendBuffer
PASS:		ax	= SocketExtendedError
		si	= unit number
		ds	= StreamData
		es	= dgroup
RETURN:		JDD_state: JDS_CANCELED, or anything else to try again
DESTROYED:	ax, bx, cx, di

PSEUDO CODE/STRATEGY:
	With SE_TIMED_OUT and SE_OUT_OF_MEMORY the socket library did not
	take the data.  The connection is good, for example if the printer has
	no paper.  After all other errors the connection is lost.  The printer
	has a part of the document, and a new connection cannot continue it.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	Thomas Hass 12/2026	Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
JetdirectWaitForAnswer proc near
		.enter

		mov	cx, PERROR_NETWORK_ERR		; offers to try again
		cmp	al, SE_TIMED_OUT
		je	haveError
		cmp	al, SE_OUT_OF_MEMORY
		je	haveError
		mov	es:[jdArray][si].JDD_lost, TRUE
		mov	cx, PERROR_FATAL		; job is canceled
haveError:
	;
	; Without a notifier nobody would answer.
	;
		mov	al, JDS_CANCELED
		cmp	ds:[SD_writer].SSD_error.SN_type, SNM_NONE
		je	setState
	;
	; Keep the state if the user canceled the job before this error.
	;
		mov	al, JDS_WAITING
		xchg	al, es:[jdArray][si].JDD_state
		cmp	al, JDS_CANCELED
		je	setState

		mov	bx, es:[jdArray][si].JDD_engine
		mov	ax, STREAM_READ			; tell the other side
		mov	di, DR_STREAM_SET_ERROR
		call	StreamStrategy

		mov	bx, es:[jdArray][si].JDD_sem
		call	ThreadPSem
		jmp	done
setState:
		mov	es:[jdArray][si].JDD_state, al
done:
		.leave
		ret
JetdirectWaitForAnswer endp

JetdirectCode	ends
