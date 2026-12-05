#####################################################################
#
# PROJECT:      PC GEOS
# MODULE:       JetDirectProbe
# FILE:         jetprobe.gp
#
# AUTHOR:       Thomas Hass
#
# REVISION HISTORY:
#       Name            Date            Description
#       ----            ----            -----------
#       Thomas Hass    12/2026         Initial version
#
# DESCRIPTION:
#       Geode definitions for the "JetDirect Probe" diagnostic
#       application. Sends one fixed TCP payload to a numeric IPv4
#       address to prove the GEOS-to-host socket path (Milestone 0 of
#       the JetDirect printer-port project).
#
#####################################################################
#
# Permanent name
#
name        jetprobe.app
#
# Long name ("EC " is prepended for the error-checking build)
#
longname    "JetDirect Probe"
#
# DB Token (manufacturer id 8 = SDK, as in the SDK sample apps)
#
tokenchars  "JPRT"
tokenid     8
#
# Usernotes
#
usernotes   ""
#
# Specify geode type
#
type        appl, process, single
#
# Specify class name for process
#
class       JetProbeProcessClass
#
# Specify application object
#
appobj      JetProbeApp
#
# Heapspace
#
heapspace   4800
#
# Import library routine definitions
#
library     geos
library     ui
library     socket
#
# Resources: list resources whose flags cannot be inferred
#
resource    AppResource     ui-object
resource    Interface       ui-object
