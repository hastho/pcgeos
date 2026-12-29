COMMENT }%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	PC GEOS
MODULE:		ATI Mach32 screen driver, 64K colours
FILE:		m3216Manager.asm

AUTHOR:		GeoWorks Community

REVISION HISTORY:
	Name	Date	Description
	----	----	-----------
	cx	12/2026	initial version

DESCRIPTION:
	This driver is for the 16-bit VESA modes (64K colours) on ATI Mach32
	chips, as ATI's VVESA.COM gives them.  It is the VGA16 driver plus
	the Mach32 files in M32, as S316 is the VGA16 driver plus the S3
	files.  The M32 sources come from the S3 driver and keep its
	"ifdef M32_BPP16" blocks; only this driver defines M32_BPP16.

	$Id$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%}

_VideoDriver		=	1
VIDEO_STACK_SIZE	equ	512	; set size of local stack

M32_BPP16		=	TRUE	; the M32 sources: 2 bytes a pixel

;--------------------------------------
;	Include files
;--------------------------------------

include	vidcomGeode.def			; common includes
include	initfile.def

include m32Constant.def			; through it vga16Constant.def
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
include	m32Variable.def			; Mach32 state, and through it the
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
include vga16Pointer.asm		; pointer support
include	m32HW.asm			; Mach32 detection
include	m32Engine.asm			; draw engine
include	m32Pointer.asm			; hardware cursor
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
include	m32Admin.asm			; Mach32 device set, ini option
include	vidcomExclBounds.asm		; bounds calculating code

	end
