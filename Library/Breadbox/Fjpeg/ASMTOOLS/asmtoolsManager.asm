COMMENT @----------------------------------------------------------------------

PROJECT:	FJPEG library, GeoAccelerator Pack
FILE:		asmtoolsManager.asm

DESCRIPTION:
	The inner loops of the decoder.  The code is that of the IJGJPEG
	library; only the offsets in the C structures are different.

-----------------------------------------------------------------------------@

include stdapp.def
include product.def

; offsets in the C structures, checked in decode.c
COMPPTR_DCT_TABLE	equ	42	; jpeg_component_info.dct_table
CINFO_RANGE_LIMIT	equ	368	; jpeg_decompress_struct.sample_range_limit
HUFF_LOOKAHEAD		equ	8

include ../Ijgjpeg/ASMTOOLS/jpeg386.asm
