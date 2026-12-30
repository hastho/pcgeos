COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) 2026 GeoWorks Community -- All Rights Reserved

PROJECT:	GeoAccelerator Pack
MODULE:		VESA 64K-color driver without the Basebox host interface
FILE:		vesa16Manager.asm

DESCRIPTION:
	The VGA16 driver for GEOS versions that have no hostif library.  It
	has the four modes with a standard VESA number.  All other sources
	are those of VGA16.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@

VESA16_FOUR_MODES	=	TRUE

;--------------------------------------
;		Include files
;--------------------------------------

_VideoDriver		=	1
VIDEO_STACK_SIZE	equ	512	; set size of local stack

include vidcomGeode.def			; common includes
include initfile.def

;---------------------------------------------------------------------
;		Constants and Macros
;---------------------------------------------------------------------

include vga16Constant.def
include vidcomConstant.def

include vga16Macro.def
include vidcomMacro.def

;------------------------------------------------------------------------------
;			Variables
;------------------------------------------------------------------------------
idata	segment

include vga16DevInfo.asm		; device info block
include vidcomTables.asm		; common tables
include vga16Tables.asm			; important tabular information

idata	ends


udata	segment

include vidcomVariable.def
include vga16Variable.def		; local buffer space

udata	ends


;------------------------------------------------------------------------------
;			Extended Device Info
;------------------------------------------------------------------------------

VideoDevices	segment	lmem LMEM_TYPE_GENERAL
include vga16StringTab.asm		; device names
VideoDevices	ends

;------------------------------------------------------------------------------
;			Fixed Code
;------------------------------------------------------------------------------

idata 		segment 

include vidcomEntry.asm			; entry point,jump tab
include vidcomOutput.asm		; common output routines
include vidcomChars.asm			; common character output routines
include vidcomFont.asm			; routines for building, rotating chars
;include vidcomUnder.asm		; save under routines
include vga16Under.asm			; null save under set
include vidcomUtils.asm			; utility routines
include vidcomRegion.asm		; region drawing routine
include vidcomXOR.asm			; xor region support
include vidcomInfo.asm			; device naming/setting
include vidcomEscape.asm		; support for some escape codes
include vga16Escape.asm			; support vga16 specific escape codes
include vidcomPalette.asm		; support for VidGetPixel
include vga16Output.asm			; output routines
include vga16GenChar.asm		; routines for larger characters
include vga16Utils.asm			; misc utility routines
include vga16Chars.asm			; character drawing routines
include vga16Pointer.asm		; pointer support
include vga16EscTab.asm			; escape code jump table
include vga16Palette.asm		; color palette table
include vga16Dither.asm			; dither cutoff matrix

idata		ends

;------------------------------------------------------------------------------
;			Movable Code
;------------------------------------------------------------------------------

include vidcomPolygon.asm		; polygon drawing
include vidcomLine.asm			; line drawing routine
include vidcomPutLine.asm		; line drawing routine
include vidcomRaster.asm		; raster primitive support
include vga16Raster.asm			; raster primitive support
include vga16Admin.asm			; misc admin routines
include vidcomExclBounds.asm		; bounds calculating code

	end
