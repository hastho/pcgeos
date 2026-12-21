##############################################################################
#
# PROJECT:	Preferences
# MODULE:	Prefjet (network printer module)
# FILE:		prefjet.gp
#
# DESCRIPTION:
#	Preferences module that connects an installed printer to a
#	JetDirect network printer (raw TCP, port 9100) through the
#	JetDirect port driver.
#
##############################################################################
name prefjet.lib
longname "Network Printer Module"
tokenchars "PREF"
tokenid 0
type library, single, c-api
library geos
library ui
library config
library ansic
library spool
library socket
resource BASEINTERFACE object read-only shared discardable
resource MONIKERRESOURCE lmem read-only shared
export PREFGETOPTRBOX
export PREFGETMODULEINFO
export PrefJetDialogClass
