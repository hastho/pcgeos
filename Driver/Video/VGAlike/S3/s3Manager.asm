COMMENT }%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved


PROJECT:	PC GEOS
MODULE:		S3 screen driver
FILE:		s3Manager.asm

AUTHOR:		GeoWorks Community


REVISION HISTORY:
	Name	Date	Description
	----	----	-----------
	cx	11/2026	initial version

DESCRIPTION:
	This driver is for the 8-bit VESA modes on S3 chips, with the S3
	hardware cursor on top of the 8-bit VESA rendering.

	It is the VGA8 driver plus three S3 files.  The VGA8 sources are found
	through the .PATH in local.mk and are used as they are, so there is one
	copy of the rendering code, not two.  Where the S3 driver has to behave
	differently, the VGA8 source holds an "ifdef ACC_HW_POINTER" block, and
	only this driver defines that symbol (s3Constant.def), so VGA8 and every
	other driver built from these sources assembles exactly as before.

	What is added:

		s3HW.asm	identification, register locks, the video RAM
				reservation, the cursor registers
		s3Pointer.asm	the cursor map, and the link to the VGA8
				software pointer
		s3Engine.asm	the 2D engine, for the 86C911 up to the Trio64
		s3Admin.asm	the device set routine, and the ini options
		s3Constant.def	the hardware constants, with the source of every
				hardware value noted
		s3Variable.def	driver state
		s3.dox		the design, the register sequences and the test
				checklist

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%}

;--------------------------------------
;		Include files
;--------------------------------------

_VideoDriver		=	1
VIDEO_STACK_SIZE	equ	512	; set size of local stack

include	vidcomGeode.def			; common includes
include	initfile.def

;---------------------------------------------------------------------
;		Constants and Macros
;
;	s3Constant.def brings in vga8Constant.def, so the driver type flags,
;	the VESA structures and the cursor size are the VGA8 ones.
;---------------------------------------------------------------------

include s3Constant.def
ACC_VIRTUAL		=	TRUE		; vidcomVirtual.asm, s3Virtual.asm
VIRT_PIXEL_SHIFT	=	0
VIRT_RESERVED		=	S3_CURSOR_MAP_SIZE + S3_SCRATCH_SIZE + \
				S3_RESERVED_ALIGN
VIRT_DISPLAY_TYPE	equ	SVGA8_DISPLAY_TYPE
ACC_EXIT_RELEASE	=	TRUE		; VidExit calls AccExitRelease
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
include	s3Variable.def			; S3 state and the cursor map, and
				; through vga8Variable.def the VGA8 buffers

udata	ends


;------------------------------------------------------------------------------
;			Extended Device Info
;
;	The device names are the VGA8 ones, so the same [screen 0] device=
;	string in geos.ini selects the mode: switching between vga8.drvr and
;	s3.drvr is a matter of the driver= key alone.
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
include vga8Pointer.asm			; pointer support, with the S3 hooks
include	s3HW.asm			; S3 registers, chip check, cursor
include	s3Pointer.asm			; hardware cursor
include	s3Engine.asm			; 2D engine: fills and BitBLTs
include	s3Virtual.asm			; a screen larger than the mode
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
include	s3Admin.asm			; the device set routine, and the ini
include	vidcomExclBounds.asm		; bounds calculating code

	end
