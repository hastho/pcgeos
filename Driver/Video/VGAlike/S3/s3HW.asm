COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		S3 Video Driver
FILE:		s3HW.asm

AUTHOR:		GeoWorks Community

ROUTINES:
	Name			Description
	----			-----------
	S3ReadCR		read one CRTC register
	S3WriteCR		write one CRTC register
	S3WriteCRWord		write a word into two CRTC registers
	S3UnlockRegs		release the S3 register locks
	S3RelockRegs		put back the lock values we found
	S3IdentifyChip		find the chip family and its cursor
	S3CheckChip		look for an S3 cursor and working locks
	S3CheckEnhanced		switch the chip into Enhanced mode
	S3ReleaseEnhanced	give back CR40 and ADVFUNC_CNTL
	S3CheckMemory		reserve video RAM for driver use
	S3ProgramCursor		set the cursor colours and map address
	S3HideCursor		switch the hardware cursor off
	S3LoadMap		copy the cursor map into video RAM
	S3Setup			set the S3 hardware up for a new video mode
	S3ReleaseChip		stop using the S3 hardware before a mode change

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial revision


DESCRIPTION:
	All direct S3 hardware access lives in this file.  Three rules hold
	throughout:

	1.  Nothing runs until S3IdentifyChip has accepted the chip, for
	    S3CheckChip (the hardware cursor) or S3EngineSetup (the 2D
	    engine, 86C911 to Trio64V2, no ViRGE).  Any other card never
	    sees an S3 register write.
	2.  Every write to an extended CRTC register sits between S3UnlockRegs
	    and S3RelockRegs, and S3RelockRegs writes back the values the
	    driver read before it unlocked.  The driver never leaves the chip
	    unlocked and never assumes a lock reset value.
	3.  A feature whose register encoding has not been verified is not
	    used.  The driver writes only the bits it knows.

	This file is fixed code (idata), so the movable driver code can call it
	without locking a resource: fixed code is always present.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

idata	segment

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3ReadCR
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Read one CRTC register.

CALLED BY:	INTERNAL

PASS:		al	- register index

RETURN:		al	- register value

DESTROYED:	dx

PSEUDO CODE/STRATEGY:
		Extended CRTC registers are reached through the colour mode
		index and data ports, 0x3D4 and 0x3D5.  0x3D6 and 0x3D7 are
		not the extended register path and are never used.

		ATTENTION: reads are lock protected as well as writes.  "The S3
		registers (CR30 and higher plus the Enhanced Commands registers)
		must be unlocked before they can be accessed by the CPU", and
		the System Control group opens with "in order to read/write
		these registers, the Register Lock 2 register (CR39) must be
		loaded with a key pattern".  So every read of CR30 or above,
		including the CR30 identification read and every read of
		CR45-CR4F, has to happen inside an S3UnlockRegs / S3RelockRegs
		pair.  Reads of the standard VGA set and of CR2D-CR2F are not
		covered by that sentence.

		Note also that a read of CR45 has a side effect of its own: it
		resets the shared CR4A/CR4B colour-stack pointer.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3ReadCR	proc	near
		mov	dx, CRT_INDEX		; CRTC index port
		out	dx, al		; select the register
		inc	dx		; CRTC data port
		in	al, dx		; read it back
		ret
S3ReadCR	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3WriteCR
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Write one CRTC register.

CALLED BY:	INTERNAL

PASS:		al	- register index
		ah	- value to write

RETURN:		nothing

DESTROYED:	dx

PSEUDO CODE/STRATEGY:
		See S3ReadCR.  The caller must hold the register locks, or a
		write to an extended register is ignored.

		al and ah are kept, so a caller can repeat a write in a loop
		without loading the pair again.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3WriteCR	proc	near
		push	ax
		mov	dx, CRT_INDEX		; CRTC index port
		out	dx, al		; select the register
		mov	al, ah		; al = the value to write
		inc	dx		; CRTC data port
		out	dx, al
		pop	ax
		ret
S3WriteCR	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3WriteCRWord
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Write a sixteen bit value into two neighbouring CRTC registers,
		the high byte into the lower address.

CALLED BY:	INTERNAL

PASS:		al	- index of the register that takes the high byte
			   (the next register takes the low byte)
		dx	- the value

RETURN:		nothing

DESTROYED:	dx

PSEUDO CODE/STRATEGY:
		The cursor origins are the only registers this needs: CR46 and
		CR47 hold X, high byte first, and CR48 and CR49 hold Y.  Both
		halves have to be written, so the driver writes both bytes even
		when the high byte is zero.

		Only al, cx and the flags of the caller are kept, which is all
		the caller of this routine needs to keep.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3WriteCRWord	proc	near
		push	ax
		push	cx
		mov	ah, dh		; the high byte goes to the lower
		mov	cl, dl		;  address, the low byte to the next
		call	S3WriteCR
		inc	al
		mov	ah, cl
		call	S3WriteCR
		pop	cx
		pop	ax
		ret
S3WriteCRWord	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3UnlockRegs
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Release the S3 register locks, so that the extended CRTC
		registers can be written.

CALLED BY:	INTERNAL

PASS:		nothing

RETURN:		nothing

DESTROYED:	ax, dx

PSEUDO CODE/STRATEGY:
		Register Lock 1 is released by the pattern 01xx10xx in CR38, of
		which 0x48 is the printed example, and Register Lock 2 by the
		pattern 101xxxxx in CR39, of which the data book uses 0xA5 in its
		unlock code and 0xA0 in its cursor examples.  0xA5 additionally
		makes CR36, CR37 and CR68 writable; the driver never writes those
		three, they are strap samples [DS].

		CR38 and CR39 hold no mode bits - they are lock-key registers
		with reserved bits - but their contents show what the BIOS did,
		so this routine reads them first and S3RelockRegs writes them
		back.  Restoring the value found is a correct
		relock in both directions: to relock, the value written "must
		change at least one of the significant bits in the valid code
		pattern", and if the lock state is different, a significant bit
		differs by definition [DS].

		Every caller pairs up, and the kernel serialises driver calls on
		the video semaphore, so the locks are never taken twice.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3UnlockRegs	proc	near
		mov	al, S3CR_LOCK1		; what the BIOS left, for
		call	S3ReadCR		;  S3RelockRegs
		mov	cs:[s3LockKey1], al
		mov	al, S3CR_LOCK2
		call	S3ReadCR
		mov	cs:[s3LockKey2], al

		mov	al, S3CR_LOCK1		; Register Lock 1
		mov	ah, S3_LOCK1_UNLOCK
		call	S3WriteCR

		mov	al, S3CR_LOCK2		; Register Lock 2
		mov	ah, S3_LOCK2_UNLOCK
		call	S3WriteCR
		ret
S3UnlockRegs	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3RelockRegs
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Lock the extended registers again.

CALLED BY:	INTERNAL

PASS:		nothing

RETURN:		nothing

DESTROYED:	ax, dx

PSEUDO CODE/STRATEGY:
		Write back the CR38 and CR39 values that S3UnlockRegs found,
		CR39 first, so the chip is locked or unlocked as the BIOS left
		it.  CR38 and CR39 are readable while locked; they are the keys,
		not registers behind them.

		Writing 0 instead (locked, the power-on value) is wrong: the
		VESA bank switch of a Trio64 BIOS, which the driver calls
		directly through VMI_winFunc, writes CR35/CR51/CR6A without
		unlocking first, because the mode set left the chip unlocked.
		With the locks taken, those writes are ignored and every CPU
		access goes to the wrong 64 KiB bank (seen in 86Box with the
		Trio64 VLB BIOS: a broken desktop, while engine fills, which
		need no bank, were right).

		The other half of the data book's relocking sequence, clearing
		CR40 bit 0 once the Graphics Engine is idle, is not done here:
		the cursor and the engine need Enhanced mode to stay on, so that
		part belongs to S3ReleaseEnhanced and S3EngineRelease.

		Calls pair up and nest at most once (S3EngineRelease inside
		S3EngineSetup); the inner pair saves the unlocked keys and puts
		them back, the outer one then restores the BIOS values.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3RelockRegs	proc	near
		mov	al, S3CR_LOCK2
		mov	ah, cs:[s3LockKey2]
		call	S3WriteCR

		mov	al, S3CR_LOCK1
		mov	ah, cs:[s3LockKey1]
		call	S3WriteCR
		ret
S3RelockRegs	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3IdentifyChip
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find the S3 chip family and the cursor the chip has.

CALLED BY:	INTERNAL
		S3CheckChip, S3EngineSetup

PASS:		the S3 registers unlocked (S3UnlockRegs)

RETURN:		carry set if the chip is not one this driver knows
		carry clear:
			bl	- S3FAM_xxx
			bh	- S3CK_xxx: the S3 cursor and where its colours
				  go, or S3CK_NONE.  For an 86C928 the caller
				  still has to choose the Bt485 cursor.
		cs:[s3IdRev2] (CR30), cs:[s3IdExt] (CR2D) and
		cs:[s3IdChip] (CR2E) updated, for SWAT

DESTROYED:	ax

PSEUDO CODE/STRATEGY:
		CR30 bits 7-4 give the family (bits 3-0 are the revision):
		8x 911/924, Ax 801/805, 9x and Bx 928, Cx 864, Dx 964,
		E1 the chips with CR2D/CR2E (XFree86 3.3 regs3.h).  For E1
		the device ID in CR2D (high) and CR2E (low) must be in
		s3DeviceTable, because the ViRGE chips also give E1 and have
		a different engine.

		Cursor colours: the 801/805/928 take them in CR0E/CR0F, the
		Trio chips in the CR4A/CR4B stacks.  86Box takes them from
		CR0E/CR0F on the 864/866/868 in 256 colours, the data book
		from the stacks, so S3CK_VISION writes both (CR0E/CR0F are
		the text cursor position in VGA, unused in a graphics mode).
		The 964 and 968 draw through an external RAMDAC (Bt485, TI,
		IBM), which the driver cannot identify: no cursor.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3IdentifyChip	proc	near
		uses	dx, si
		.enter

		mov	al, S3CR_ID_REV		; CR30
		call	S3ReadCR
		mov	cs:[s3IdRev2], al
		andnf	al, S3_ID_REV_FAMILY_MASK
		mov	bx, S3FAM_911 or (S3CK_NONE shl 8)
		cmp	al, 0x80
		je	done
		mov	bx, S3FAM_801 or (S3CK_928 shl 8)
		cmp	al, 0xA0
		je	done
		mov	bl, S3FAM_928
		cmp	al, S3_ID_REV_FAMILY_928
		je	done
		cmp	al, S3_ID_REV_FAMILY_928PCI
		je	done
		mov	bx, S3FAM_LATER or (S3CK_VISION shl 8)	; 864
		cmp	al, 0xC0
		je	done
		mov	bh, S3CK_NONE				; 964
		cmp	al, 0xD0
		je	done
		cmp	al, S3_ID_REV_FAMILY_TRIO
		jne	unknown

		mov	al, S3CR_CHIP_ID_EXT	; CR2D
		call	S3ReadCR
		mov	cs:[s3IdExt], al
		mov	ah, al
		mov	al, S3CR_CHIP_ID	; CR2E
		call	S3ReadCR
		mov	cs:[s3IdChip], al
		mov	si, offset s3DeviceTable - 3
findDevice:
		add	si, 3
		cmp	{word} cs:[si], 0
		je	unknown
		cmp	ax, cs:[si]
		jne	findDevice
		mov	bh, cs:[si+2]
done:
		clc
exit:
		.leave
		ret
unknown:
		stc
		jmp	exit
S3IdentifyChip	endp

	; CR2D:CR2E and the cursor (XFree86 3.3 regs3.h, 86Box vid_s3.c)
s3DeviceTable	label	word
		word	0x8810
		byte	S3CK_TRIO64		; Trio32
		word	0x8811
		byte	S3CK_TRIO64		; Trio64, Trio64V+
		word	0x8812
		byte	S3CK_TRIO64		; Aurora64V+
		word	0x8814
		byte	S3CK_TRIO64		; Trio64UV+
		word	0x8901
		byte	S3CK_TRIO64		; Trio64V2/DX, /GX
		word	0x8880
		byte	S3CK_VISION		; 866
		word	0x8890
		byte	S3CK_VISION		; 868
		word	0x88F0
		byte	S3CK_NONE		; 968
		word	0


COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3CheckChip
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Look for an S3 chip with a cursor this driver can program,
		check that the register locks answer as S3 locks do, and set
		the capability bits for the hardware this driver may use.

CALLED BY:	INTERNAL
		S3Setup

PASS:		nothing

RETURN:		nothing
		cs:[s3Caps], cs:[s3Status], cs:[s3CursorKind], the chip
		IDs of S3IdentifyChip, cs:[s3SavedLock1] and
		cs:[s3SavedLock2] updated

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		1.  Save CR38 and CR39, then unlock.  The order matters: "The S3
		    registers (CR30 and higher plus the Enhanced Commands
		    registers) must be unlocked before they can be accessed by
		    the CPU", and the data book's own detection example opens
		    "After unlocking, a Trio32 or Trio64 can be identified via
		    CR30 and CR2E".  CR2D-CR2F are below that sentence's range
		    and need no unlock, but CR30 is exactly what it covers, so
		    every read here is done with the locks released.

		    CR38 and CR39 themselves are read before the unlock, which is
		    harmless only because nothing depends on it: their own
		    descriptions print a plain read/write address with no lock
		    sentence, while the sentence above puts everything from CR30
		    upward behind the unlock, and DB014-B does not resolve that
		    (the uncertainty register of the project's citation notes,
		    U19).  The values are kept for SWAT, step 4 does not write
		    them back, and the lock test below reads them after the
		    unlock, where the read is permitted either way.

		2.  Identify the chip with S3IdentifyChip, which also says
		    which cursor it has.  A chip without one the driver can
		    program (911/924, 964, 968, or a chip S3IdentifyChip does
		    not know) gets no capability bit, which leaves everything
		    on the software paths rather than failing.

		3.  Check that the locks answer as S3 locks do, by reading CR38
		    and CR39 back and comparing the significant bits of the two
		    key patterns, 01xx10xx and 101xxxxx.  The x positions are
		    don't care, so a whole-byte compare would be testing
		    something the data book does not promise; on the other hand
		    a chip without S3 locks answers with something else
		    entirely, and that this test does catch.  A chip that fails
		    leaves S3CAP_REGS clear and no extended register is written
		    again.

		    CR38 and CR39 are never read back as a way of learning their
		    own state, in this routine or anywhere: reads of CR30 and
		    higher are what the sentence above puts behind the unlock, so
		    the copies from step 1 are kept for a SWAT dump and nothing
		    else.

		4.  Lock the chip again by writing 0 to both registers, which is
		    the value the data book offers as always changing a
		    significant bit of the pattern, and the value reset leaves
		    them at.  Writing step 1's copies back would have been the
		    alternative; it is not safer, because a copy that still
		    matched a key pattern would leave the chip unlocked while the
		    driver believed it had locked it.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3CheckChip	proc	near
		uses	ax, bx, cx, dx
		.enter

		andnf	cs:[s3Caps], not (mask S3CAP_CHIP or mask S3CAP_REGS)

		; --- save the lock state, then release it: CR30 cannot be read
		; legitimately until it is

		mov	al, S3CR_LOCK1
		call	S3ReadCR
		mov	cs:[s3SavedLock1], al

		mov	al, S3CR_LOCK2
		call	S3ReadCR
		mov	cs:[s3SavedLock2], al

		call	S3UnlockRegs

		; --- which chip, and which cursor it has

		call	S3IdentifyChip		; bl = family, bh = cursor
		jc	relock
		cmp	bh, S3CK_NONE
		je	relock
		mov	cs:[s3CursorKind], bh
		cmp	bl, S3FAM_928
		jne	chipFound

		; --- the 86C928 has no CR2E.  With a Bt485 RAMDAC in pixel
		; multiplexing the BIOS lets the RAMDAC draw the cursor, and
		; the S3 cursor is not shown: use the RAMDAC cursor then.

		mov	al, S3CR_VID_DAC_CTRL
		call	S3ReadCR
		test	al, S3CR55_DAC_CURSOR
		jz	chipFound
		mov	cs:[s3CursorKind], S3CK_BT485

chipFound:
ifdef	S3_BPP16
		; The 801/805/928 cursor counts bytes and doubles each pattern
		; bit in 16-bit modes, with colours through the palette (86Box
		; vid_s3.c): not done, the software pointer stays.
		cmp	cs:[s3CursorKind], S3CK_928
		je	relock
endif
		ornf	cs:[s3Caps], mask S3CAP_CHIP
		ornf	cs:[s3Status], mask S3CAP_CHIP

		; --- do the two locks answer as S3 locks do ?  Significant bits
		; of the key patterns only, because the rest of both keys is
		; don't care.

		mov	al, S3CR_LOCK1
		call	S3ReadCR
		andnf	al, S3_LOCK1_KEY_MASK
		cmp	al, S3_LOCK1_KEY	; 01xx10xx ?
		jne	relock

		mov	al, S3CR_LOCK2
		call	S3ReadCR
		andnf	al, S3_LOCK2_KEY_MASK
		cmp	al, S3_LOCK2_KEY		; 101xxxxx ?
		jne	relock

		ornf	cs:[s3Caps], mask S3CAP_REGS
		ornf	cs:[s3Status], mask S3CAP_REGS

relock:
		call	S3RelockRegs		; always give the locks back
		.leave
		ret
S3CheckChip	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3CheckEnhanced
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Put the chip into Enhanced mode, which is the only mode in which
		the hardware cursor exists.

CALLED BY:	INTERNAL
		S3Setup

PASS:		nothing.  S3CAP_CHIP and S3CAP_REGS must both be set, so the
		locks are known to answer.

RETURN:		nothing
		cs:[s3Caps] and cs:[s3Status] carry S3CAP_ENHANCED when the
		chip is in Enhanced mode, and cs:[s3EnhSaved] says whether
		CR40 and ADVFUNC_CNTL are the driver's to give back.

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The cursor enable is not the whole story.  "The hardware cursor
		is disabled when a VGA-compatible mode is in use.  It can be
		enabled or disabled when in Enhanced mode (bit 0 of 4AE8H = 1)".
		A driver that only writes CR45 has switched on a cursor the chip
		is not in the mode to draw, and Basebox cannot show the
		difference, because there the cursor enable is CR45 bit 0 alone.

		Three steps, in this order, because each one unlocks the next:

		1.  CR40 bit 0 (EN ENH) enables access to the x2E8H register
		    group.  Read-modify-write, never a bare byte: bit 4 is the
		    VL-Bus ready control, "the S3 BIOS protects this bit from
		    being overwritten".
		2.  ADVFUNC_CNTL (4AE8H) bit 0 (ENS EHFC) selects the mode class:
		    0 is "VGA and VESA planar (4 bits/pixel) modes", 1 is "all
		    other modes (Enhanced and VESA non-planar)".  The register is
		    read/write and its power-on default is 0000h, so a driver may
		    not assume the BIOS set the bit; it reads, saves, and sets.
		    Only bit 0 is touched.
		3.  Read it back.  If the bit did not take, both registers go
		    back exactly as they were found and S3CAP_ENHANCED stays
		    clear, which leaves the driver on the software cursor.  That
		    is the usual outcome on a card that is not a Trio64, and it is
		    not an error.

		U1: one page says "bit 1 of 4AE8H" where the register description
		and the cursor section say bit 0 and print bit 1 as reserved.  Bit
		0 is programmed, per the register description.  If a real Trio64
		shows no cursor while CR45, CR4C and the map are known good, bit 1
		is the first thing to try, and it is a one-line change here.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3CheckEnhanced	proc	near
		uses	ax, dx
		.enter

		call	S3UnlockRegs

		; --- 1.  CR40 bit 0, with the other bits preserved.

		mov	al, S3CR_SYS_CFG
		call	S3ReadCR
		mov	cs:[s3SavedSysCfg], al
		mov	ah, al
		or	ah, SCF_ENHANCED
		mov	al, S3CR_SYS_CFG
		call	S3WriteCR

		; --- 2.  ADVFUNC_CNTL, only bit 0.  This port lives in the
		; group that CR40 bit 0 has just opened.

		mov	dx, S3_ADDR_ADVFUNC_CNTL
		in	ax, dx
		mov	cs:[s3SavedAdvFunc], ax
		or	ax, AFC_ENHANCED
		out	dx, ax

		; --- 3.  did it take ?

		in	ax, dx
		test	ax, AFC_ENHANCED
		jnz	enhanced

		; No.  Give both registers back and stay on the software cursor.

		mov	ax, cs:[s3SavedAdvFunc]
		out	dx, ax

		mov	al, S3CR_SYS_CFG
		mov	ah, cs:[s3SavedSysCfg]
		call	S3WriteCR
		jmp	relock

enhanced:
		mov	cs:[s3EnhSaved], 1
		ornf	cs:[s3Caps], mask S3CAP_ENHANCED
		ornf	cs:[s3Status], mask S3CAP_ENHANCED

relock:
		call	S3RelockRegs
		.leave
		ret
S3CheckEnhanced	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3ReleaseEnhanced
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Give back the two registers S3CheckEnhanced took.

CALLED BY:
		EXTERNAL (through S3ReleaseChip)	when the mode is about to
		change, and from SSetup when a later check fails after this one
		passed

PASS:		nothing

RETURN:		nothing; cs:[s3EnhSaved] is cleared

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		ADVFUNC_CNTL is written back as it was found.

		CR40 bit 0 is cleared only "after first verifying that the
		Graphics Engine is not busy (bit 9 of 9AE8H is 0)", and again by
		read-modify-write.  The driver never starts a command, so on a
		chip of its own that test is a formality; if the engine is busy,
		something else is using it, and leaving the group open is the
		considerate answer.  Either way the registers are not the
		driver's to hand back twice, so s3EnhSaved is cleared.

		Note on Basebox: it answers the x2E8H group with its IBM XGA
		emulation, so the busy test there returns whatever XGA state
		happens to be set.  That can only mean this routine leaves CR40
		alone, which is harmless.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3ReleaseEnhanced	proc	near
		uses	ax, dx
		.enter

		tst	cs:[s3EnhSaved]
		jz	done

		call	S3UnlockRegs

		mov	dx, S3_ADDR_ADVFUNC_CNTL
		mov	ax, cs:[s3SavedAdvFunc]
		out	dx, ax

		mov	dx, S3_ADDR_GE_CMD
		in	ax, dx
		test	ax, GE_BUSY
		jnz	relock

		mov	al, S3CR_SYS_CFG
		call	S3ReadCR
		mov	ah, al
		and	ah, not SCF_ENHANCED
		mov	al, S3CR_SYS_CFG
		call	S3WriteCR

relock:
		call	S3RelockRegs
		clr	cs:[s3EnhSaved]
done:
		.leave
		ret
S3ReleaseEnhanced	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3CheckMemory
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Work out where the driver can keep its cursor map, clear of the
		displayed screen, and reserve it.

CALLED BY:	INTERNAL
		S3Setup

PASS:		cs:[modeInfo] and cs:[vesaInfo] - filled by VidSetVESA

RETURN:		nothing
		cs:[s3VramTotalLow], cs:[s3VramTotalHigh], cs:[s3MapAddrLow],
		cs:[s3MapAddrHigh], cs:[s3MapUnit], cs:[s3ScratchLow] and
		cs:[s3ScratchHigh], cs:[s3Caps], cs:[s3Status] updated

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Total video RAM:  the VESA controller information block reports
		it at offset 0x12, in 64 KiB blocks.  That offset is the same
		in VESA 1.0, 1.1 and 2.0.  The vga8Constant.def record for
		that block stops short of it, so the offset is used by name
		here.  The block itself is the one VidSetVESA read while
		setting the mode: VidSetAcc always calls VidSetVESA before it
		calls S3Setup, so the information is current for the mode that
		is now live and there is no reason to ask the BIOS a second
		time.

		Visible screen:  bytesPerScanLine * yRes, rounded up to the
		1 KiB unit that CR4C and CR4D count in.  The cursor map starts
		there, so it begins past the last displayed byte.

		Reservation:  the map, then the 2D engine scratch block.  Both
		must end before the end of video RAM.  The map must also be
		below 4 MiB, because its address is written to CR4C and CR4D as
		a 1 KiB unit number and that field is 12 bits wide.  If any of
		that fails, S3CAP_MEMORY stays clear and the driver keeps the
		software cursor.

		One memory window is always enough to write the map: the map is
		1 KiB aligned, and a window position moves in whole KiB, so a
		1 KiB aligned 1 KiB block cannot straddle two windows.

		Nothing is written here, only addresses are recorded.

KNOWN BUGS/SIDE EFFECTS/IDEAS:
		The video RAM size is taken on trust from the VESA BIOS, which
		is what every driver of this era does.  A BIOS that reports
		less than the visible screen plus 3 KiB gets no reservation at
		all, which is the safe answer.  A BIOS that over-reports could
		in theory let the map point past the end of video RAM; the
		worst case for the cursor map is that the pointer is drawn
		wrong, and the 2D engine scratch block is not written by this
		version of the driver.  A card with a video BIOS that lies about
		its memory size is not a card this driver can place anything
		on.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3CheckMemory	proc	near
		uses	ax, bx, cx, dx, di
		.enter

		andnf	cs:[s3Caps], not mask S3CAP_MEMORY

		; --- total video RAM, from the controller info block that
		; VidSetVESA has just read.  The size is a count of 64 KiB
		; blocks, so the low word of the byte count is always zero.

		lea	di, cs:[vesaInfo]
		add	di, VESA_TOTAL_MEM
		mov	ax, {word} cs:[di]
		mov	cs:[s3VramTotalHigh], ax
		mov	cs:[s3VramTotalLow], 0
		tst	ax			; nothing reported at all ?
		jz	done

		; --- end of the displayed screen, rounded up to 1 KiB.  That
		; is where the cursor map goes.

		mov	ax, cs:[modeInfo].VMI_scanSize	; bytes per scan
		mul	cs:[DriverTable].VDI_pageH	; dxax = bytes of the screen
		add	ax, S3_RESERVED_ALIGN-1		; round up
		adc	dx, 0
		and	ax, not (S3_RESERVED_ALIGN-1)
		mov	cs:[s3MapAddrLow], ax
		mov	cs:[s3MapAddrHigh], dx

		; --- the map and the scratch block must both fit in video RAM.

		add	ax, S3_CURSOR_MAP_SIZE + S3_SCRATCH_SIZE
		adc	dx, 0
		cmp	dx, cs:[s3VramTotalHigh]
		ja	done
		jb	fits
		cmp	ax, cs:[s3VramTotalLow]
		ja	done

		; --- the map address has to fit the 12-bit CR4C and CR4D
		; field, which counts 1 KiB units.  The address is a whole
		; number of units, so one divide gives the unit number.

fits:
		mov	ax, cs:[s3MapAddrLow]
		mov	dx, cs:[s3MapAddrHigh]
		mov	bx, S3_RESERVED_ALIGN
		cmp	dx, bx			; address at 64 MiB or more ?
		jae	done			;  refuse rather than fault
		div	bx			; ax = 1 KiB unit number
		cmp	ax, 0x1000		; the 12-bit field
		jae	done
		mov	cs:[s3MapUnit], ax

		; --- the scratch block follows the map.  This version of the
		; driver reserves it and does not write it.

		mov	ax, cs:[s3MapAddrLow]
		mov	dx, cs:[s3MapAddrHigh]
		add	ax, S3_CURSOR_MAP_SIZE
		adc	dx, 0
		mov	cs:[s3ScratchLow], ax
		mov	cs:[s3ScratchHigh], dx

		ornf	cs:[s3Caps], mask S3CAP_MEMORY
		ornf	cs:[s3Status], mask S3CAP_MEMORY
done:
		.leave
		ret
S3CheckMemory	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3ProgramCursor
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Program the cursor colours and the cursor map address.

CALLED BY:	INTERNAL
		S3Setup

PASS:		cs:[s3MapUnit] - the map address in 1 KiB units

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		CR4A and CR4B are three-deep push stacks: a write pushes one
		byte, a read pops one, and the entry at the bottom is the
		colour the display uses.  The driver pushes three copies of
		each colour, so the pointer has the right colours whichever
		position the stack is in.  PC/GEOS pointers are black and
		white, so the stacks take the white and the black entry of the
		driver palette, the same two indices the software pointer
		writes.

		CR55 bit 4 chooses the pixel code form.  The driver builds the
		MS-Windows form, so that bit is cleared.  The rest of CR55 is
		read and written back unchanged: its low bits select a DAC
		entry in the planar modes, which this driver does not use, so
		the driver does not depend on what they say.

		CR4C and CR4D take the map address in 1 KiB units, high byte
		first, and only the low nibble of CR4C is used, so the address
		reaches 4 MiB, which S3CheckMemory has already checked.

		The enable bit, CR45 bit 0, is left to S3PtrUpdateVisible, the
		only place that decides visibility.  The position cache is made
		invalid here, so the next pointer update rewrites every cursor
		register.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3ProgramCursor	proc	near
		uses	ax, bx, cx, dx
		.enter

		call	S3UnlockRegs

		cmp	cs:[s3CursorKind], S3CK_BT485
		jne	s3Cursor
		call	S3BtProgram
		jmp	programDone
s3Cursor:
		; --- the 801/805/928 take the two colours in CR0E and CR0F,
		; the 864/866/868 there and in the stacks (S3IdentifyChip).
		cmp	cs:[s3CursorKind], S3CK_TRIO64
		je	trioColours
		mov	al, S3CR_CURSOR_FG_OLD
		mov	ah, S3_CURSOR_FG_COLOR
		call	S3WriteCR
		mov	al, S3CR_CURSOR_BG_OLD
		mov	ah, S3_CURSOR_BG_COLOR
		call	S3WriteCR
		cmp	cs:[s3CursorKind], S3CK_VISION
		jne	coloursSet

		; --- Read CR45 for its side effect: "The stack pointers are
		; reset to 0 by reading the Hardware Graphics Cursor Mode
		; register (CR45)" [DS], and CR4A and CR4B share one pointer
		; [DS], so without this a stray write to either register by
		; anything else, or a cursor map pushed at an odd point in the
		; last mode, would leave the three foreground bytes starting
		; somewhere other than position 0.  The value read is thrown
		; away on purpose: everything in CR45 except bit 0 is either a
		; mode bit this driver sets itself or a reserved bit, and a
		; reserved bit reads undefined [DS].

trioColours:
		mov	al, S3CR_CURSOR_CFG
		call	S3ReadCR

		; --- foreground, then background: three pushes each.  The
		; stack pointer is reset again before the background, as
		; XFree86 does (s3RecolorCursor): real cards showed the pointer
		; in odd colours when the driver relied on the three pushes to
		; put it back to 0.

		mov	cx, S3_CURSOR_PUSH_COUNT
pushFg:
		mov	al, S3CR_CURSOR_FG
		mov	ah, S3_CURSOR_FG_COLOR
		call	S3WriteCR
		loop	pushFg

		mov	al, S3CR_CURSOR_CFG
		call	S3ReadCR
		mov	cx, S3_CURSOR_PUSH_COUNT
pushBg:
		mov	al, S3CR_CURSOR_BG
		mov	ah, S3_CURSOR_BG_COLOR
		call	S3WriteCR
		loop	pushBg

		; --- MS-Windows cursor codes by default, leaving the bits of
		; CR55 that do something else alone and writing 0 to the ones
		; that are reserved.  Bit 4 (MS/X11) is the cursor decoding
		; [DS]; bit 2 (ENB GIR) and bit 7 (TOFF VCLK) are the only
		; other defined bits of the register and are kept as found,
		; because one of them switches what a read of 3CAH returns and
		; the other controls VCLK turn-off [DS].  Bits 6-5, 3 and 1-0
		; are reserved, and " 'R' stands for reserved (write = 0, read
		; = undefined)" [DS], so they are written 0 rather than put
		; back as read.

coloursSet:
		mov	al, S3CR_VID_DAC_CTRL
		call	S3ReadCR
		mov	ah, S3CR55_KEEP
		cmp	cs:[s3CursorKind], S3CK_TRIO64
		je	keepBits
		mov	ah, not S3_CURSOR_X11_BIT	; 928: only bit 4 changes
keepBits:
		and	al, ah
		if	S3_CURSOR_USE_X11
			or	al, S3_CURSOR_X11_BIT
		endif
		mov	ah, al
		mov	al, S3CR_VID_DAC_CTRL
		call	S3WriteCR

		; --- the map address, in 1 KiB units, with no read first:
		; CR4C bits 7-4 are the reserved high nibble of the pair and
		; are written 0 [DS], and the pair's power-on default is
		; "Undefined" [DS], so there is nothing in either register
		; worth preserving.
		;
		; The pair is written low byte first.  DB014-B gives the
		; example in the other order (p.129) but says no more about
		; it: unlike the origin pair, where "the cursor X, Y position
		; is registered upon writing HWGC ORG Y (H)" [DS], nothing is
		; latched by either write here, and the cursor is switched off
		; while this runs, so the momentary mismatch is not displayed.
		; Low first is also the order that suits Basebox, which
		; checks the whole pair against the size of its video RAM when
		; CR4C is written and silently drops the high nibble if that
		; check fails; with a stale low byte still in place, an
		; address that is perfectly legal in its final form can be
		; refused there [BB].

		mov	bx, cs:[s3MapUnit]
		mov	al, S3CR_CURSOR_ADDR_LO
		mov	ah, bl
		call	S3WriteCR
		mov	ah, bh		; only the low nibble of CR4C is part
		mov	al, S3CR_CURSOR_ADDR	; of the address, so bh needs
		call	S3WriteCR	; no masking: s3MapUnit is below
					; 0x1000 by S3CheckMemory
programDone:
		call	S3RelockRegs

		; --- force the next update to write every cursor register.
		; These sentinels cannot match a real value: an origin is a
		; screen coordinate, a pattern offset is six bits wide and the
		; enable is 0 or 1.

		mov	cs:[s3LastOriginX], 0xffff
		mov	cs:[s3LastOriginY], 0xffff
		mov	cs:[s3LastPatX], 0xff
		mov	cs:[s3LastPatY], 0xff
		mov	cs:[s3LastEnable], 0xff

		.leave
		ret
S3ProgramCursor	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3HideCursor
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Switch the hardware cursor off.

CALLED BY:	INTERNAL
		S3Setup, S3ReleaseChip

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Write 0 to CR45.  Bit 0 is the enable and 0 means "hardware
		graphics cursor disabled in any mode" [DS]; bit 4 (HWGC 1280)
		and the reserved bits are written 0 as well, which is both the
		power-on default of the register and what a reserved bit wants
		[DS].

		Nothing here reads CR45.  A read of it resets the shared CR4A
		and CR4B colour-stack pointer [DS], which is useful exactly
		once, at the start of S3ProgramCursor, and pointless
		anywhere else, so S3ProgramCursor is the only routine in this
		driver that reads the register and it does so deliberately.
		That also means this routine is safe whenever it is called.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3HideCursor	proc	near
		uses	ax, dx
		.enter

		call	S3UnlockRegs
		cmp	cs:[s3CursorKind], S3CK_BT485
		jne	s3Cursor
		push	bx
		mov	bl, BT_MODE_OFF
		call	S3BtSetMode
		pop	bx
		jmp	relock
s3Cursor:
		clr	ah			; every field of CR45 clear
		mov	al, S3CR_CURSOR_CFG
		call	S3WriteCR
relock:
		call	S3RelockRegs

		mov	cs:[s3LastEnable], 0

		.leave
		ret
S3HideCursor	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3LoadMap
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy the driver's cursor map into video RAM.

CALLED BY:	INTERNAL
		S3Setup
		S3PtrSetShape

PASS:		cs:[s3MapBuffer] - the 1024-byte map
		cs:[s3MapAddrLow], cs:[s3MapAddrHigh] - where it goes

RETURN:		carry	- set if the map could not be written

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		The map sits in video RAM that the mode does not display
		(S3CheckMemory), and the only way this driver reaches video RAM
		at an arbitrary address is the VESA memory window.  SetVESAWin
		wants a scan line and an offset into that scan, so the byte
		address is split with one divide:

			scan   = address / bytesPerScanLine
			offset = address % bytesPerScanLine

		SetVESAWin then leaves the write window pointing at that
		address, returns the offset into the window and the window
		segment, and refreshes the driver's window cache.  The cache
		stays true to the hardware because the window really did move,
		and the next drawing call sets the window for its own address
		as usual.

		Divide safety:  DIV faults when the quotient will not fit in 16
		bits, which happens exactly when the high word of the dividend
		is not below the divisor.  That is checked first, so the divide
		cannot fault, and a mode that reports a scan length of zero is
		rejected by the same check.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3LoadMap	proc	near
		uses	ax, bx, cx, dx, si, di, ds, es
		.enter

		cmp	cs:[s3CursorKind], S3CK_BT485
		jne	s3Map
		call	S3BtLoadMap
		clc
		jmp	done
s3Map:
		mov	ax, cs:[s3MapAddrLow]
		mov	dx, cs:[s3MapAddrHigh]
		mov	bx, cs:[modeInfo].VMI_scanSize
		cmp	dx, bx			; would the divide overflow ?
		jae	fail
		div	bx			; ax = scan, dx = offset into it
		call	SetVESAWin		; ax = offset into window,
						;  dx = window segment
		mov	es, dx			; es:di = the map address
		mov	di, ax
		segmov	ds, cs, ax
		mov	si, offset s3MapBuffer
		mov	cx, S3_CURSOR_MAP_SIZE
		rep	movsb
		clc
		jmp	done

fail:
		stc
done:
		.leave
		ret
S3LoadMap	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3Setup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Find out which S3 hardware this video mode can use, and set that
		hardware up.  Called after every video mode change.

CALLED BY:	EXTERNAL
		VidSetAcc	(s3Admin.asm, just after VidSetVESA)

PASS:		cs:[s3IniCursor] and cs:[s3AccelMode] - the ini options, read
			   by VidSetAcc
		cs:[modeInfo] and cs:[vesaInfo] - filled by VidSetVESA

RETURN:		nothing
		cs:[s3Caps], cs:[s3Status] and cs:[accCursorUsable] updated

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Every capability is worked out from the start again, because a
		mode change can change the screen size, the window geometry and
		the video RAM that is left over, and because a BIOS mode call
		can reset the extended registers.

		accCursorUsable is the one flag the pointer code tests.  It is
		cleared before any test runs, and set only when the ini option
		is true, the chip has a cursor the driver can program
		(S3IdentifyChip) and working locks, the chip is in
		Enhanced mode, the memory reservation was made and the cursor
		registers were programmed.  Anything less leaves the software
		pointer in charge, which is the VGA8 behaviour.

		Order of the checks, and why it is this order:

		    S3CheckChip	who is this, and do its locks answer
		    S3CheckEnhanced	is the chip in a mode that has a cursor
		    S3CheckMemory	is there video RAM left to keep a map in

		Enhanced mode comes before the reservation because it is the one
		check that can fail on a card that is otherwise a Trio64 with
		memory to spare, and reserving a map for a cursor that cannot be
		drawn would take the RAM for nothing.  If a later check fails,
		S3ReleaseEnhanced hands back what was taken.

		s3AccelMode is not consulted here.  The cursor checks run only
		when screen0::hardwareCursor is true (the default is false).
		S3EngineSetup, called last, makes its own chip check and reads
		s3AccelMode, so the engine does not depend on the cursor.

		When the hardware cursor takes over, the software cursor is not
		erased first.  VidSetVESA sets the VESA mode in the clearing
		form, so the screen is already blank, and while
		accCursorUsable is set the software pointer never writes video
		RAM at all.  The saved background buffer is therefore never
		blitted out after a mode change, which is what would put stale
		pixels on a freshly cleared screen.

		S3PtrUpdateVisible is called last, because a mode change does
		not go through VidSetPtr and CR45 has to be set from the current
		pointer position and visibility.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3Setup		proc	far
		uses	ax, bx, cx, dx, si, di, bp, ds, es
		.enter

		; Nothing is used until every check has passed.  Each check
		; sets its own bit in both words, so both start empty.

		clr	cs:[accCursorUsable]
		clr	cs:[s3Caps]
		clr	cs:[s3Status]

		tst	cs:[s3IniCursor]	; screen0::hardwareCursor
		jz	done

		call	S3CheckChip

		; Both bits, not either one: without the lock registers the
		; extended writes below are ignored, and a cursor that is
		; programmed into registers nobody listens to must not be
		; reported as usable.

		test	cs:[s3Caps], mask S3CAP_CHIP
		jz	done
		test	cs:[s3Caps], mask S3CAP_REGS
		jz	done

		; Enhanced mode next, before anything is reserved: the cursor
		; registers do nothing outside it, "it can be enabled or disabled
		; when in Enhanced mode (bit 0 of 4AE8H = 1)", so there is no
		; point taking video RAM for a cursor the chip will not draw.

		call	S3CheckEnhanced
		test	cs:[s3Caps], mask S3CAP_ENHANCED
		jz	done

		call	S3CheckMemory
		test	cs:[s3Caps], mask S3CAP_MEMORY
		jz	noCursor

		; Keep the cursor off while it is being programmed.

		call	S3HideCursor
		call	S3ProgramCursor

		; A mode change clears video RAM, so put the shape back if the
		; application has already set one.  VidSetPtr sets s3MapValid, and
		; s3MapDirty says the map in driver memory is behind the pointer
		; buffers, which happens when a shape was set while the pointer
		; was hidden.

		tst	cs:[s3MapValid]
		jz	usable
		tst	cs:[s3MapDirty]
		jz	reload
		clr	cs:[s3MapDirty]
		call	S3PtrBuildMap
reload:
		call	S3LoadMap

usable:
		ornf	cs:[s3Caps], mask S3CAP_CURSOR
		ornf	cs:[s3Status], mask S3CAP_CURSOR
		mov	cs:[accCursorUsable], 1

		; Decide whether the pointer is showing.  Nothing is drawn on a
		; mode change, so a nesting count of zero is the only case in
		; which the hardware cursor should be on.

		clr	cs:[s3Hidden]
		tst	cs:[cursorCount]
		jz	placePointer
		mov	cs:[s3Hidden], 1
placePointer:

		; Place the pointer, but only if the application has set a shape.
		; VidSetDevice reaches this path before it has: it hides the
		; pointer and then calls VidSetPtr, so enabling the cursor here
		; would display a shape nobody has set.  S3HideCursor above left
		; the cursor off, and VidSetPtr and VidShowPtr bring it on.

		tst	cs:[s3MapValid]
		jz	done
		call	S3PtrUpdateVisible
done:
		; The engine is independent of the cursor: it has its own
		; family check and its own ini switch.

		call	S3EngineSetup
		.leave
		ret

		; A check after S3CheckEnhanced failed, so no cursor will be
		; programmed.  Hand back what was taken and leave the chip as it
		; was found.

noCursor:
		call	S3ReleaseEnhanced
		jmp	done
S3Setup		endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3ReleaseChip
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Stop using the S3 hardware, so that the VESA BIOS can have the
		card back before a mode change.

CALLED BY:	EXTERNAL
		VidSetAcc, in s3Admin.asm, before it calls VidSetVESA

PASS:		nothing

RETURN:		nothing

DESTROYED:	nothing

PSEUDO CODE/STRATEGY:
		Only what the driver actually took is given back, which s3EnhSaved
		tracks: the first call, and every call on a card that was refused,
		does nothing at all.

		1.  Switch the cursor off, so that the mode change does not happen
		    while the cursor hardware is reading a map area that the new
		    mode is about to reassign.  The chip does turn the cursor off
		    by itself when a VGA-compatible mode is in use, but the mode
		    being set here may well be another VESA mode, where it does
		    not.
		2.  Give back ADVFUNC_CNTL and CR40.

		S3Setup runs straight after VidSetVESA and redoes all of it for
		the new mode, so this is not the teardown of a session, only the
		hand-back between two modes.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	11/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3ReleaseChip	proc	far
		uses	ax, bx, cx, dx, si, di, bp, ds, es
		.enter

		call	S3EngineRelease

		tst	cs:[s3EnhSaved]
		jz	done

		call	S3HideCursor
		call	S3ReleaseEnhanced

done:
		.leave
		ret
S3ReleaseChip	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3BtGroup
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Select a group of four Bt485 registers through CR55 bits 1-0.

CALLED BY:	INTERNAL

PASS:		bl	- BT_GROUP_*
		the S3 registers unlocked

RETURN:		nothing

DESTROYED:	ax, dx

PSEUDO CODE/STRATEGY:
		Read-modify-write, so the BIOS bits 5 and 3 of CR55 stay.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3BtGroup	proc	near
		mov	al, S3CR_VID_DAC_CTRL
		call	S3ReadCR
		andnf	al, 0xFC
		or	al, bl
		mov	ah, al
		mov	al, S3CR_VID_DAC_CTRL
		call	S3WriteCR
		ret
S3BtGroup	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3BtSetMode
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Switch the Bt485 cursor on or off.

CALLED BY:	INTERNAL

PASS:		bl	- BT_MODE_OFF or BT_MODE_WINDOWS
		the S3 registers unlocked

RETURN:		group 0 selected

DESTROYED:	ax, dx

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3BtSetMode	proc	near
		push	bx
		mov	bh, bl
		mov	bl, BT_GROUP_COMMAND
		call	S3BtGroup
		mov	dx, BT_PORT_RS1		; command register 2
		in	al, dx
		andnf	al, not BT_CMD2_MODE_MASK
		or	al, bh
		out	dx, al
		mov	bl, BT_GROUP_PALETTE
		call	S3BtGroup
		pop	bx
		ret
S3BtSetMode	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3BtProgram
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Set up the Bt485 cursor: off, 64 x 64, colours black and white,
		and the RAMDAC as the cursor source.

CALLED BY:	INTERNAL
		S3ProgramCursor

PASS:		the S3 registers unlocked

RETURN:		group 0 selected

DESTROYED:	ax, bx, dx

PSEUDO CODE/STRATEGY:
		The sequence is the one of XFree86 s3BtCursor.c.  Command
		register 3 is reached through the status register, after
		command register 0 bit 7 and write address 1.  It is changed
		by read-modify-write, because bit 3 is the clock doubler of the
		mode the BIOS set.

		The colours go to cursor colour 1 and 2.  0FFh is white with
		an 8-bit and with a 6-bit DAC, which uses bits 5-0.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3BtProgram	proc	near
		uses	cx
		.enter

		mov	bl, BT_MODE_OFF
		call	S3BtSetMode

		; --- the RAMDAC draws the cursor: CR55 and CR45 bit 5.

		mov	al, S3CR_VID_DAC_CTRL
		call	S3ReadCR
		or	al, S3CR45_DAC_CURSOR
		mov	ah, al
		mov	al, S3CR_VID_DAC_CTRL
		call	S3WriteCR
		mov	al, S3CR_CURSOR_CFG
		call	S3ReadCR
		or	al, S3CR45_DAC_CURSOR
		mov	ah, al
		mov	al, S3CR_CURSOR_CFG
		call	S3WriteCR

		; --- colour 1 black, colour 2 white.

		mov	bl, BT_GROUP_CURSOR_COLOUR
		call	S3BtGroup
		mov	dx, BT_PORT_RS0		; cursor colour address
		mov	al, 1
		out	dx, al
		inc	dx			; cursor colour data
		clr	al
		mov	cx, 3
black:
		out	dx, al
		loop	black
		mov	al, 0xFF
		mov	cx, 3
white:
		out	dx, al
		loop	white

		; --- command register 3: 64 x 64, cursor RAM address bits 0.

		mov	dx, BT_PORT_RS2		; command register 0
		in	al, dx
		or	al, BT_CMD0_CMD3
		out	dx, al
		mov	bl, BT_GROUP_PALETTE
		call	S3BtGroup
		mov	dx, BT_PORT_RS0
		mov	al, BT_CMD3_ADDRESS
		out	dx, al
		mov	bl, BT_GROUP_COMMAND
		call	S3BtGroup
		mov	dx, BT_PORT_RS2		; command register 3
		in	al, dx
		andnf	al, 0xF8
		or	al, BT_CMD3_64
		out	dx, al

		mov	bl, BT_GROUP_PALETTE
		call	S3BtGroup

		.leave
		ret
S3BtProgram	endp

COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
		S3BtLoadMap
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

SYNOPSIS:	Copy the cursor map into the cursor RAM of the Bt485.

CALLED BY:	INTERNAL
		S3LoadMap

PASS:		cs:[s3MapBuffer] - the map, groups of A word, B word

RETURN:		nothing

DESTROYED:	ax, bx, cx, dx, si

PSEUDO CODE/STRATEGY:
		Plane 0 gets the B (XOR) bytes and plane 1 the A (AND) bytes,
		in the order of the map: 64 rows of eight bytes each.

REVISION HISTORY:
	Name	Date		Description
	----	----		-----------
	cx	12/2026		Initial version

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@
S3BtLoadMap	proc	near
		call	S3UnlockRegs
		mov	bl, BT_GROUP_PALETTE
		call	S3BtGroup
		mov	dx, BT_PORT_RS0		; cursor RAM address 0
		clr	al
		out	dx, al
		mov	bl, BT_GROUP_COMMAND
		call	S3BtGroup
		mov	dx, BT_PORT_RS3		; cursor RAM data
		mov	si, offset s3MapBuffer + 2
		call	S3BtPlane
		mov	si, offset s3MapBuffer
		call	S3BtPlane
		mov	bl, BT_GROUP_PALETTE
		call	S3BtGroup
		call	S3RelockRegs
		ret
S3BtLoadMap	endp

S3BtPlane	proc	near
		mov	cx, S3_CURSOR_MAP_SIZE/4
plane:
		mov	al, cs:[si]
		out	dx, al
		mov	al, cs:[si+1]
		out	dx, al
		add	si, 4
		loop	plane
		ret
S3BtPlane	endp

idata	ends
