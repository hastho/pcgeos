
COMMENT @%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

	Copyright (c) GeoWorks 1990 -- All Rights Reserved


PROJECT:	PC GEOS
MODULE:		VGA8 Video Driver
FILE:		vga8EscTab.asm

AUTHOR:		Jim DeFrisco

REVISION HISTORY:
	Name	Date	Description
	----	----	-----------
	jad	9/90	initial version


DESCRIPTION:
	This file contains the table of escape functions provided by the driver
		
	$Id: vga8EscTab.asm,v 1.1 97/04/18 11:42:00 newdeal Exp $

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%@


;----------------------------------------------------------------------------
;		Escape Function Table
;----------------------------------------------------------------------------

include	vidcomPower.asm			; power states of the monitor

ifdef	ACC_ENGINE
DefEscapeTable	3
else
DefEscapeTable	2
endif

    DefEscape	VidQEscape, 	DRV_ESC_QUERY_ESC	; query esc capability
    DefEscape	VidEscMonitorPower, VID_ESC_MONITOR_POWER	; DPMS
ifdef	ACC_ENGINE
    DefEscape	VidEscAcceleration, VID_ESC_ACCELERATION	; chip draws?
endif
