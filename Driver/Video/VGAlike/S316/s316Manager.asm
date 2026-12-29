COMMENT }%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		S3 screen driver, 64K colours
FILE:		s316Manager.asm

AUTHOR:		GeoWorks Community

REVISION HISTORY:
	Name	Date	Description
	----	----	-----------
	cx	12/2026	initial version

DESCRIPTION:
	This driver is for the 16-bit VESA modes (64K colours) on S3 chips
	from the 86C801 on.  It is the VGA16 driver plus the S3 files of the
	256-colour S3 driver, in the same way as that driver is the VGA8
	driver plus the S3 files (S3/s3Manager.asm).  There is one copy of
	every source: the VGA16 sources hold "ifdef ACC_ENGINE" and "ifdef
	ACC_HW_POINTER" blocks, and the S3 sources hold "ifdef S3_BPP16"
	blocks where a pixel is two bytes.  Only this driver defines
	S3_BPP16.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%}

_VideoDriver		=	1
VIDEO_STACK_SIZE	equ	512	; set size of local stack

S3_BPP16		=	TRUE	; the S3 sources: 2 bytes a pixel

;--------------------------------------
;	Include files
;--------------------------------------

include	vidcomGeode.def			; common includes
include	initfile.def

include s3Constant.def			; through it vga16Constant.def
include vidcomConstant.def
include vga16Macro.def
include vidcomMacro.def

;------------------------------------------------------------------------------
;		Data
;------------------------------------------------------------------------------

idata	segment
include	vga16DevInfo.asm		; device info block
include	vidcomTables.asm		; common tables
include	vga16Tables.asm			; important tabular information
idata	ends

udata	segment
include vidcomVariable.def
include	s3Variable.def			; S3 state, and through it the
					; VGA16 variables
udata	ends

;------------------------------------------------------------------------------
;		Device names
;------------------------------------------------------------------------------

VideoDevices	segment	lmem LMEM_TYPE_GENERAL
include	vga16StringTab.asm		; device names
VideoDevices	ends

;------------------------------------------------------------------------------
;		Fixed code
;------------------------------------------------------------------------------

idata 		segment
include	vidcomEntry.asm			; entry point,jump tab
include	vidcomOutput.asm		; common output routines
include	vidcomChars.asm			; common character output routines
include vidcomFont.asm			; routines for building, rotating chars
include vga16Under.asm			; null save under set
include	vidcomUtils.asm			; utility routines
include	vidcomRegion.asm		; region drawing routine
include vidcomXOR.asm			; xor region support
include vidcomInfo.asm			; device naming/setting
include	vidcomEscape.asm		; support for some escape codes
include	vga16Escape.asm			; support vga16 specific escape codes
include vidcomPalette.asm		; support for VidGetPixel
include	vga16Output.asm			; output routines
include	vga16GenChar.asm		; routines for larger characters
include vga16Utils.asm			; misc utility routines
include	vga16Chars.asm			; character drawing routines
include vga16Pointer.asm		; pointer support, with the S3 hooks
include	s3HW.asm			; S3 registers, chip check, cursor
include	s3Pointer.asm			; hardware cursor
include	s3Engine.asm			; 2D engine
include	vga16EscTab.asm			; escape code jump table
include vga16Palette.asm		; color palette table
include vga16Dither.asm			; dither cutoff matrix
idata		ends

;------------------------------------------------------------------------------
;		Movable code
;------------------------------------------------------------------------------

include vidcomPolygon.asm		; polygon drawing
include	vidcomLine.asm			; line drawing routine
include	vidcomPutLine.asm		; line drawing routine
include	vidcomRaster.asm		; raster primitive support
include	vga16Raster.asm			; raster primitive support
include	vga16Admin.asm			; misc admin routines
include	s3Admin.asm			; S3 device set, ini options
include	vidcomExclBounds.asm		; bounds calculating code

	end
