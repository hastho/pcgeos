# JetDirect port driver

The driver sends print jobs to a network printer that accepts raw data on a
TCP port (JetDirect, AppSocket, "raw port 9100"). It works with the spooler
of GEOS 6.0 without changes.

GEOS does the printing: the printer must understand the language of the
selected printer driver, for example PCL. The JetDirect driver does not
convert the data.

## Install

| File | Folder |
|---|---|
| `jetdir.geo` | `SYSTEM` |
| `prefjet.geo` | `SYSTEM\PREF` |

GEOS needs a working TCP/IP connection. Basebox uses its Host TCP/IP driver.
A real PC needs a packet driver and the TCP/IP settings of GEOS.

## Set up a printer

1. Give the printer a fixed IP address.
2. Open Preferences, Printer. Install a printer with the printer driver that
   matches your device. Select any free port, for example LPT1.
3. Open Preferences, Net Printer. Select the printer, type the address and
   choose "Connect". Add the port only if it is not 9100, for example
   `192.168.1.50:9101`.
4. Choose "Test". It opens and closes a connection and prints nothing.

After "Connect", the list shows the address after the name of the printer, for
example `HP LaserJet III on LPT1  (192.168.1.50)`. "Remove" gives the printer its previous port again.

The Printer module of GEOS 6.0 deletes the network settings when you edit the
printer there. "Net Printer" then shows "(settings lost)". Choose
"Connect" again.

## Settings in GEOS.INI

"Net Printer" writes these keys into the category of the printer:

    port = CUSTOM
    portDriver = JetDirect Port Driver
    customPortData = 192.168.1.50:9100

In the EC version the name is `EC JetDirect Port Driver`. The category
`[JetDirect]` holds a copy of the settings for the repair.

The address is an IPv4 address in numbers. Host names are not possible.

## Limits

- Data go only from GEOS to the printer. The driver does not read the status
  of the printer, for example "paper out". If the printer stops to take data,
  the spooler shows its error dialog: "OK" continues, "Cancel" ends the job.
- The data are not encrypted. Use the driver only in your own network.
- The driver can have 4 connections at the same time. But print one job after
  the other: when a network job and a FILE job of the same document ran at the
  same time, some text had the wrong color in both printouts. The cause is not
  known.

## Test without a printer

Set the address of a PC and store one job there:

    nc -l 9100 > job.prn

Print the same document with a printer on the port FILE. The two files must be
identical.

## For developers

The product build puts both files into the system. They are in the product
file list `Tools/build/product/bbxensem/bbxensem.filetree`.

To build only the two files, run `pmake` in these folders. Each call makes the
EC version and the NC version:

    Installed/Driver/Stream/JetDir
    Installed/Library/Pref/Prefjet

Swat finds the symbol files in `Installed` without help. The spooler loads the
driver when a job starts and frees it after the job, so the driver is not in
memory between jobs. The important routines are in `jetdirMain.asm`:

| Routine | Task |
|---|---|
| `JetdirectLoadOptions` | read the address from `customPortData` |
| `JetdirectOpenPort` | connect to the printer |
| `JetdirectSendBuffer` | send the data of the stream and report send errors to the spooler |
| `JetdirectClosePort` | close the connection, or discard the data when the user cancels the job |
