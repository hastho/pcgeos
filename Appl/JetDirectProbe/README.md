---
kind: "readme"
topic: "JetDirectProbe app: builds, INI config (host/port/ap), trigger modes, verified outcome codes for guest->host TCP 9100 testing under Basebox"
verified: "2026-12"
keywords: ["jetprobe", "probe", "ini", "jetdirectprobe", "9100", "error codes"]
---

# JetDirectProbe - Milestone 0 TCP probe app

> This program is a tool for developers. To set up and test a network
> printer, use the module "Net Printer" in Preferences
> (`Library/Pref/Prefjet`). See `Driver/Stream/JetDir/README.md`.

Minimal PC/GEOS application that proves the GEOS -> Basebox-host TCP
path that the JetDirect port driver uses: it opens one TCP
connect, sends the 28-byte payload

    PCGEOS-JETDIRECT-PROBE-001\r\n

and closes the socket. Nothing else is sent (no PJL/IPP/LPD framing).

## Build

    ~/pcgeos-tools/aihelp.py build Appl/JetDirectProbe

Installs into `~/pcgeos/Installed/Appl/JetDirectProbe/`. Deploy to the
ensemble (GFS only sees 8-character names, so it ships as
`jetprobe.geo`):

    cp ~/pcgeos/Installed/Appl/JetDirectProbe/jetprobeec.geo \
       ~/gbuild.ec/localpc/ensemble/world/jetprobe.geo

## Listener on the host (WSL)

Basebox's HostIf TCP executes on the Basebox host stack, which is the
WSL kernel stack, so the guest reaches a WSL listener through either
`127.0.0.1` or the WSL `eth0` address (e.g. `192.168.185.202`; derive
it per session with `hostname -I`). Both were captured byte-exact.

    nc -4 -l -k 9100 > /tmp/jetdirect-capture.prn &
    printf 'JETDIRECT-TEST\r\n' | timeout 5 nc -N 127.0.0.1 9100  # self-test

Exactly one listener: two `nc` on the same port writing one file
silently clobber each other's bytes.

## Run

Interactive: launch `jetprobe.geo` from the desktop, optionally edit
Host/Port fields, press "Send test payload". The status line shows the
result code (`0` = success, otherwise the stage and the
socket error code, printed in hex with an `0x` prefix).

Headless (Swat):

    run -p jetprobe.geo
    call-patient JetProbeAutoRun   ; INI-only, prints nothing, ax = code
    read-reg ax
    restore-state
    c

`JetProbeAutoRun` is deliberately message-free (call-patient +
message-sending code is hazardous). Trigger once per boot; re-derive
process optrs with `procobj` after every restart before sending
`MSG_JETPROBE_SEND` to it.

## INI overrides (headless testing)

    [JetDirectProbe]
    host = 127.0.0.1
    port = 9100
    ap   = 1

The kernel INI is boot-cached (restart GEOS after edits) and
`geosec.ini` lines must keep CRLF endings.

## Result codes (ax / status line)

    0        success (resolve + connect + send + clean close)
    F001     invalid host text in field/INI
    F002     invalid port
    F003     SocketResolve failed
    FF00+n   SocketConnect failed, SocketError n
    FE00+n   SocketSend failed, SocketError n
    FD00+n   SocketClose failed after a good send

SocketError values (full list `CInclude/socket.goh`): 0 normal,
9 connection refused, 12 non-unique connection, 13 timed out.

Verified outcomes with the (patched) HstTCPIP driver:

- success: `0`, payload captured, connection closed
- refused port: `FF0D` (connect stage, `SE_TIMED_OUT`) within ~5 s
- unreachable address: `FF0D` after the host's own ~2 min connect
  window; repeats within one boot behave identically

## Troubleshooting / known limitations

- Basebox only reports a generic connect failure (`HIF_FAILED`), so a
  refused port surfaces as `SE_TIMED_OUT`, not `SE_CONNECTION_REFUSED`.
  `TcpipDataConnectRequest` in this checkout maps the host status to a
  proper driver error (`SDE_CONNECTION_TIMEOUT`, or
  `SDE_INSUFFICIENT_MEMORY` when the host ran out of memory); the
  original driver passed the raw host status on, which the socket
  library misread.
- `patient find hsttcpip` showing `nil` only means no app has reached
  a socket call yet; the Socket library autoloads accpnt + hsttcpip
  from the `[tcpip] driver=` INI key on the first `SocketResolve`.
- `InitFileReadStringBuffer` takes the buffer size in the low 12 bits
  of its flags argument; passing 0 leaves the buffer untouched (this
  produced spurious F001 during development).
