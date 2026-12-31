COMMENT }%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		ATI Mach64 screen driver
FILE:		m64Manager.asm

AUTHOR:		GeoWorks Community

REVISION HISTORY:
	Name	Date	Description
	----	----	-----------
	cx	12/2026	initial version

DESCRIPTION:
	This driver is for the 8-bit VESA modes on ATI Mach64 chips (GX,
	CX, CT, ET, VT, GT and the Rage chips that keep the Mach64 engine),
	with the Mach64 draw engine below the hooks of the S3 driver.

	It is the VGA8 driver plus:
		m64HW.asm	finding the chip, the register window
		m64Engine.asm	the draw engine and the hooks
		m64Admin.asm	the device set routine, and the ini option
		m64Constant.def	the hardware constants, with their sources
		m64Variable.def	driver state
		m64.dox		the design and the test results

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%}

_VideoDriver		=	1
VIDEO_STACK_SIZE	equ	512	; set size of local stack

include	vidcomGeode.def			; common includes
include	initfile.def

;---------------------------------------------------------------------
;		Constants and Macros
;
;	m64Constant.def brings in vga8Constant.def, so the driver type flags,
;	the VESA structures and the cursor size are the VGA8 ones.
;---------------------------------------------------------------------

include m64Constant.def
include vidcomConstant.def

include vga8Macro.def
include vidcomMacro.def

;------------------------------------------------------------------------------
;			Variables
;------------------------------------------------------------------------------
idata	segment

include	vga8DevInfo.asm			; device info block
include	vidcomTables.asm		; common tables
include	vga8Tables.asm			; important tabular information

idata	ends


udata	segment

include vidcomVariable.def
include	m64Variable.def			; Mach64 state, and through
				; vga8Variable.def the VGA8 buffers

udata	ends


;------------------------------------------------------------------------------
;			Extended Device Info
;
;	The modes are the VGA8 ones, under ATI device names
;	(vga8StringTab.asm, ifdef ACC_DEVICE_M64).
;------------------------------------------------------------------------------

VideoDevices	segment	lmem LMEM_TYPE_GENERAL
include	vga8StringTab.asm		; device names
VideoDevices	ends

;------------------------------------------------------------------------------
;			Fixed Code
;------------------------------------------------------------------------------

idata 		segment 

include	vidcomEntry.asm			; entry point,jump tab
include	vidcomOutput.asm		; common output routines
include	vidcomChars.asm			; common character output routines
include vidcomFont.asm			; routines for building, rotating chars
include vga8Under.asm			; null save under set
include	vidcomUtils.asm			; utility routines
include	vidcomRegion.asm		; region drawing routine
include vidcomXOR.asm			; xor region support
include vidcomInfo.asm			; device naming/setting
include	vidcomEscape.asm		; support for some escape codes
include vidcomPalette.asm		; support for VidGetPixel
include	vga8Output.asm			; output routines
include	vga8GenChar.asm			; routines for larger characters
include vga8Utils.asm			; misc utility routines
include	vga8Chars.asm			; character drawing routines
include vga8Pointer.asm			; pointer support
include	m64HW.asm			; Mach64 registers and window
include	m64Engine.asm			; draw engine
include	m64Pointer.asm			; hardware cursor
include	m64Virtual.asm			; a screen larger than the mode
include	vidcomVirtual.asm		;  and its shared part
include	vga8EscTab.asm			; escape code jump table
include vga8Palette.asm			; color palette table
include vga8Dither.asm			; dither generation tables

idata		ends

;------------------------------------------------------------------------------
;			Movable Code
;------------------------------------------------------------------------------

include vidcomPolygon.asm		; polygon drawing
include	vidcomLine.asm			; line drawing routine
include	vidcomPutLine.asm		; line drawing routine
include vidcomRaster.asm		; raster primitive support
include vga8Raster.asm			; raster primitive support
include	vga8Admin.asm			; VESA test and set routines
include	vidcomVirtMode.asm		; a screen larger than the mode
include	m64Admin.asm			; the device set routine, and the ini
include	vidcomExclBounds.asm		; bounds calculating code

	end
