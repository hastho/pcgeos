# The file manager requires the token and the order of the entries.
name netdrv.lib

longname    "Network Drive Tool"
tokenchars  "FMTL"
tokenid     0

type    library, single, c-api

resource NetDrvStrings lmem read-only shared
resource NetDrvDialogs object

library geos
library ui
library ansic

export GETTHOSETOOLS
export NETDRVACTIVATED

export NetDrvConnectDialogClass
export NetDrvDisconnectDialogClass
