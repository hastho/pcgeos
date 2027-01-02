COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) GlobalPC 1998 -- All Rights Reserved


PROJECT:	PC GEOS
MODULE:		VGA16 Video Driver
FILE:		vga8EscTab.asm

AUTHOR:		Jim DeFrisco

REVISION HISTORY:
	Name	Date	Description
	----	----	-----------
	jad	9/90	initial version


DESCRIPTION:
	This file contains the table of escape functions provided by the driver
		
	$Id: vga16EscTab.asm,v 1.2$

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@


;----------------------------------------------------------------------------
;		Escape Function Table
;----------------------------------------------------------------------------

include	vidcomPower.asm			; power states of the monitor

ifdef	ACC_ENGINE
DefEscapeTable	4
else
DefEscapeTable	3
endif

    DefEscape	VidQEscape, 	DRV_ESC_QUERY_ESC
    				; query esc capability
    DefEscape	VidEscSetDeviceAgain,	VID_ESC_UPDATE_DEVICE
				; update device for changed display size
    DefEscape	VidEscMonitorPower,	VID_ESC_MONITOR_POWER
				; DPMS
ifdef	ACC_ENGINE
    DefEscape	VidEscAcceleration,	VID_ESC_ACCELERATION
				; does the chip draw?
endif
